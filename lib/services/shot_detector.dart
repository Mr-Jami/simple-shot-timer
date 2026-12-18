// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:async';
import 'dart:typed_data';

import '../models/calibration_shot.dart';
import '../utils/fft.dart';
import 'audio_service.dart';
import 'beep_onset_detector.dart';
import 'biquad.dart';
import 'ios_audio_session.dart';
import 'pcm_source.dart';
import 'timer_ports.dart';

/// Streams PCM samples from the microphone and emits detection events
/// (timestamps in ms, read from the supplied [Stopwatch]) whenever a peak
/// exceeding the configured threshold is observed, subject to a minimum
/// inter-shot interval (echo filter) and an initial blanking window.
///
/// A narrow notch filter at [AudioService.beepFrequencyHz] is applied to the
/// PCM stream before peak detection, so the start/par beep itself does not
/// register as a shot and — more importantly — a shot fired during the beep
/// still does.
class ShotDetector implements ShotSource {
  ShotDetector({required PcmSource source, required MicPermission permission})
    : _source = source,
      _permission = permission;

  static const int sampleRate = 44100;
  static const int _bytesPerSample = 2; // pcm16

  /// Approximate Android `AudioRecord` chunk delivery delay. Chunks arrive in
  /// our handler this many ms after their last sample was actually captured,
  /// so we subtract it when computing a shot's clock-relative timestamp.
  static const int _assumedDeliveryDelayMs = 100;

  final PcmSource _source;
  final MicPermission _permission;
  final StreamController<int> _events = StreamController<int>.broadcast();
  final StreamController<CalibrationShot> _calibrationEvents =
      StreamController<CalibrationShot>.broadcast();
  final StreamController<int> _beepOnsetEvents =
      StreamController<int>.broadcast();
  StreamSubscription<Uint8List>? _sub;

  /// Listens for the audible onset of the start/par beep (issue #18). One-shot
  /// per [armBeepDetection]; runs on the raw signal so the beep notch doesn't
  /// hide what we're trying to hear.
  BeepOnsetDetector? _beepOnset;
  bool _beepWatchArmed = false;

  /// Bumped whenever a start path (re)enters measurement mode, invalidating
  /// any deferred default-mode restore scheduled by an earlier [stop].
  int _sessionEpoch = 0;

  /// Stream of shots captured while in calibration mode. Empty during live
  /// runs and mic monitoring.
  Stream<CalibrationShot> get calibrationEvents => _calibrationEvents.stream;

  bool _calibrationMode = false;
  double _calibrationThreshold = 0.10;
  int _lastCalibrationShotMs = -1 << 30;
  static const int _calibrationEchoMs = 300;
  static const int _calibrationFftWindow = 2048;
  // Cascade a notch at the fundamental + 2nd/3rd harmonics. Phone speakers
  // distort loud tones into harmonic content (4.65 kHz, 6.97 kHz) that would
  // otherwise sail past a single notch at 2.3 kHz and register as shots.
  // Q≈8 gives each notch ~290 Hz bandwidth — wide enough to absorb the
  // beep's envelope sidelobes and a few-Hz speaker drift, narrow enough that
  // a broadband gunshot loses only ~2% of its band-summed energy.
  final List<Biquad> _beepNotches = List<Biquad>.unmodifiable([
    for (final mult in const [1, 2, 3])
      Biquad.notch(
        sampleRate: sampleRate.toDouble(),
        frequencyHz: (AudioService.beepFrequencyHz * mult).toDouble(),
        q: 8,
      ),
  ]);

  // Bandpass cascade (HPF + LPF) configured per-run from settings. Null
  // when the user disables the frequency-band filter.
  Biquad? _highpass;
  Biquad? _lowpass;

  Stopwatch? _clock;
  int _blankingUntilMs = 0;
  int _echoFilterMs = 80;
  int _lastShotMs = -1 << 30;
  double _threshold = 0.5;
  double _lastPeak = 0;

  // Diagnostics: surfaced via getters to drive the mic-test screen.
  int _chunksReceived = 0;
  int _lastChunkBytes = 0;
  double _maxPeakEver = 0;
  String? _lastError;

  // Rolling buffer + FFT scratch for dominant-frequency analysis. Only filled
  // in monitoring mode; the live detection path skips this work.
  static const int _fftSize = 4096;
  final Float64List _fftBuffer = Float64List(_fftSize);
  int _fftWritePos = 0;
  bool _fftBufferFull = false;
  bool _measureFrequency = false;
  double? _lastDominantFreqHz;
  double _lastDominantFreqStrength = 0;

  @override
  Stream<int> get events => _events.stream;

  /// Emits the clock-relative timestamp (ms) at which the start/par beep became
  /// audible, once per armed beep. Consumed by the timer to anchor `t=0` to the
  /// audible beep instead of the playback request.
  @override
  Stream<int> get beepOnsetEvents => _beepOnsetEvents.stream;

  /// Arms one-shot beep-onset detection. Call immediately before playing a
  /// start/par beep; the next sustained burst of beep-frequency energy in the
  /// mic stream is timestamped and emitted on [beepOnsetEvents].
  @override
  void armBeepDetection() {
    _beepOnset ??= BeepOnsetDetector(
      sampleRate: sampleRate.toDouble(),
      frequencyHz: AudioService.beepFrequencyHz.toDouble(),
    );
    _beepOnset!.reset();
    _beepWatchArmed = true;
  }

  /// Stops listening for a beep onset (e.g. on timeout) without emitting.
  @override
  void cancelBeepDetection() {
    _beepWatchArmed = false;
  }

  /// Most recent normalized peak amplitude observed (0..1).
  /// Useful for driving a live VU-style level meter in the UI.
  @override
  double get lastPeak => _lastPeak;
  double get currentThreshold => _threshold;

  int get chunksReceived => _chunksReceived;
  int get lastChunkBytes => _lastChunkBytes;
  double get maxPeakEver => _maxPeakEver;
  String? get lastError => _lastError;

  /// Dominant mic frequency in Hz observed during monitoring, or null if the
  /// signal is currently too quiet to estimate. Always null during a live run.
  double? get lastDominantFreqHz => _lastDominantFreqHz;

  /// Normalized strength of the FFT peak (0..1). Useful for the UI to grey
  /// out the frequency readout when the mic is quiet.
  double get lastDominantFreqStrength => _lastDominantFreqStrength;

  bool get isRunning => _sub != null;

  // Serialize device transitions, not the recording itself. A close requested
  // during a permission prompt must finish before the next page can start.
  Future<void>? _transition;
  Object? _owner;

  Future<void> _claim(Object? owner, Future<void> Function() start) =>
      _enqueue(() async {
        await start();
        _owner = owner;
      });

  // Queue immediately, but only release a claim that actually succeeded.
  Future<void> release(Object owner) => _enqueue(() async {
    if (identical(_owner, owner)) await _stop();
  });

  Future<void> _enqueue(Future<void> Function() action) {
    final previous = _transition;
    Future<void> run() async {
      if (previous != null) {
        try {
          await previous;
        } catch (_) {
          // The original caller receives the failure. Cleanup must still run.
        }
      }
      await action();
    }

    late final Future<void> operation;
    operation = run().whenComplete(() {
      if (identical(_transition, operation)) _transition = null;
    });
    return _transition = operation;
  }

  @override
  Future<bool> hasPermission() => _permission.hasPermission();

  Future<Stream<Uint8List>> _startPcmStream() async {
    final session = await _source.start();
    if (session.sampleRateHz != sampleRate) {
      final message =
          'Unsupported PCM rate: ${session.sampleRateHz} Hz; expected $sampleRate Hz';
      try {
        await _source.stop();
      } catch (error) {
        throw StateError('$message; stopping capture also failed: $error');
      }
      throw StateError(message);
    }
    return session.chunks.map((chunk) => chunk.pcm16le);
  }

  /// Starts the mic stream in calibration mode: bypass the notch + bandpass,
  /// use a permissive [minPeak] threshold, and emit one [CalibrationShot] per
  /// captured impulse on [calibrationEvents]. Each event carries the impulse's
  /// peak amplitude and its 10–90% spectral band, computed via FFT on a
  /// window centred on the peak.
  Future<void> startCalibration({double minPeak = 0.10, Object? owner}) =>
      _claim(owner, () => _startCalibration(minPeak: minPeak));

  Future<void> _startCalibration({double minPeak = 0.10}) async {
    if (isRunning) throw StateError('Microphone is already in use');
    if (!await hasPermission()) {
      _lastError = 'permission denied';
      throw StateError('Microphone permission denied');
    }
    _calibrationMode = true;
    _calibrationThreshold = minPeak.clamp(0.0, 1.0);
    _lastCalibrationShotMs = -1 << 30;
    _blankingUntilMs = 1 << 30; // calibration never emits live shot events
    _lastPeak = 0;
    _chunksReceived = 0;
    _lastChunkBytes = 0;
    _maxPeakEver = 0;
    _lastError = null;
    _fftWritePos = 0;
    _fftBufferFull = false;
    _lastDominantFreqHz = null;
    _lastDominantFreqStrength = 0;
    _measureFrequency = false;
    _configureBandpass(enabled: false, lowHz: 0, highHz: 0);
    _clock = Stopwatch()..start();
    _sessionEpoch++; // cancel any deferred restore from a previous stop()
    await IosAudioSession.useMeasurementMode();
    _lastError = IosAudioSession.lastError;
    try {
      final stream = await _startPcmStream();
      _sub = stream.listen(
        _onChunk,
        onError: (Object e, StackTrace st) {
          _lastError = 'stream error: $e';
        },
      );
    } catch (e) {
      _lastError = 'startStream threw: $e';
      // Don't leave the session in measurement mode when no stream started.
      await IosAudioSession.useDefaultMode();
      rethrow;
    }
  }

  void _configureBandpass({
    required bool enabled,
    required int lowHz,
    required int highHz,
  }) {
    if (!enabled || highHz <= lowHz) {
      _highpass = null;
      _lowpass = null;
      return;
    }
    _highpass = Biquad.highpass(
      sampleRate: sampleRate.toDouble(),
      cutoffHz: lowHz.toDouble(),
    );
    _lowpass = Biquad.lowpass(
      sampleRate: sampleRate.toDouble(),
      cutoffHz: highHz.toDouble(),
    );
  }

  /// Starts the mic stream in "monitor only" mode: peaks are tracked into
  /// [lastPeak] but no events are emitted. Used by the mic test in Settings.
  Future<void> startMonitoring({
    Object? owner,
    bool bandFilterEnabled = false,
    int bandLowHz = 0,
    int bandHighHz = 0,
  }) => _claim(
    owner,
    () => _startMonitoring(
      bandFilterEnabled: bandFilterEnabled,
      bandLowHz: bandLowHz,
      bandHighHz: bandHighHz,
    ),
  );

  Future<void> _startMonitoring({
    bool bandFilterEnabled = false,
    int bandLowHz = 0,
    int bandHighHz = 0,
  }) async {
    if (isRunning) throw StateError('Microphone is already in use');
    if (!await hasPermission()) {
      _lastError = 'permission denied';
      throw StateError('Microphone permission denied');
    }
    _threshold = double.infinity;
    _blankingUntilMs = 1 << 30;
    _lastPeak = 0;
    _chunksReceived = 0;
    _lastChunkBytes = 0;
    _maxPeakEver = 0;
    _lastError = null;
    for (final n in _beepNotches) {
      n.reset();
    }
    _configureBandpass(
      enabled: bandFilterEnabled,
      lowHz: bandLowHz,
      highHz: bandHighHz,
    );
    _measureFrequency = true;
    _calibrationMode = false;
    _fftWritePos = 0;
    _fftBufferFull = false;
    _lastDominantFreqHz = null;
    _lastDominantFreqStrength = 0;
    _clock = Stopwatch()..start();
    _sessionEpoch++; // cancel any deferred restore from a previous stop()
    await IosAudioSession.useMeasurementMode();
    _lastError = IosAudioSession.lastError;
    try {
      final stream = await _startPcmStream();
      _sub = stream.listen(
        _onChunk,
        onError: (Object e, StackTrace st) {
          _lastError = 'stream error: $e';
        },
        onDone: () {
          _lastError = '${_lastError ?? ''} [stream done]';
        },
      );
    } catch (e) {
      _lastError = 'startStream threw: $e';
      // Don't leave the session in measurement mode when no stream started.
      await IosAudioSession.useDefaultMode();
      rethrow;
    }
  }

  @override
  Future<void> start({
    required Stopwatch clock,
    required double threshold,
    required int echoFilterMs,
    int blankingMs = 0,
    bool bandFilterEnabled = false,
    int bandLowHz = 0,
    int bandHighHz = 0,
  }) => _enqueue(
    () => _start(
      clock: clock,
      threshold: threshold,
      echoFilterMs: echoFilterMs,
      blankingMs: blankingMs,
      bandFilterEnabled: bandFilterEnabled,
      bandLowHz: bandLowHz,
      bandHighHz: bandHighHz,
    ),
  );

  Future<void> _start({
    required Stopwatch clock,
    required double threshold,
    required int echoFilterMs,
    int blankingMs = 0,
    bool bandFilterEnabled = false,
    int bandLowHz = 0,
    int bandHighHz = 0,
  }) async {
    if (isRunning) throw StateError('Microphone is already in use');
    if (!await hasPermission()) {
      throw StateError('Microphone permission denied');
    }
    _clock = clock;
    _threshold = threshold.clamp(0.0, 1.0);
    _echoFilterMs = echoFilterMs;
    _blankingUntilMs = clock.elapsedMilliseconds + blankingMs;
    _lastShotMs = -1 << 30;
    _lastPeak = 0;
    _chunksReceived = 0;
    _lastChunkBytes = 0;
    _maxPeakEver = 0;
    _lastError = null;
    for (final n in _beepNotches) {
      n.reset();
    }
    _configureBandpass(
      enabled: bandFilterEnabled,
      lowHz: bandLowHz,
      highHz: bandHighHz,
    );
    _measureFrequency = false;
    _calibrationMode = false;

    _sessionEpoch++; // cancel any deferred restore from a previous stop()
    await IosAudioSession.useMeasurementMode();
    _lastError = IosAudioSession.lastError;
    try {
      final stream = await _startPcmStream();
      _sub = stream.listen(_onChunk, onError: _events.addError);
    } catch (e) {
      _lastError = 'startStream threw: $e';
      // Don't leave the session in measurement mode when no stream started.
      await IosAudioSession.useDefaultMode();
      rethrow;
    }
  }

  void _onChunk(Uint8List bytes) {
    _chunksReceived++;
    _lastChunkBytes = bytes.lengthInBytes;
    final clock = _clock;
    if (clock == null) return;
    final chunkArrivalMs = clock.elapsedMilliseconds;

    final sampleCount = bytes.lengthInBytes ~/ _bytesPerSample;
    if (sampleCount == 0) return;
    // Copy into an aligned Int16List to avoid any byte-alignment issues that
    // can occur when the underlying buffer has a non-zero or odd offset.
    final samples = Int16List(sampleCount);
    final bd = ByteData.sublistView(bytes);
    for (var i = 0; i < sampleCount; i++) {
      samples[i] = bd.getInt16(i * 2, Endian.little);
    }
    if (_calibrationMode) {
      _processCalibrationChunk(samples, chunkArrivalMs);
      return;
    }
    // Listen for the beep onset on the RAW signal, before the notch below
    // strips the beep frequency we're keying on. One-shot per arm.
    if (_beepWatchArmed) {
      final onsetIdx = _beepOnset!.process(samples);
      if (onsetIdx >= 0) {
        _beepWatchArmed = false;
        // Same time-localisation as a shot: back out the chunk delivery delay
        // and the samples between the onset and the chunk's end.
        final tailMs = ((sampleCount - onsetIdx) * 1000) ~/ sampleRate;
        _beepOnsetEvents.add(chunkArrivalMs - _assumedDeliveryDelayMs - tailMs);
      }
    }
    if (_measureFrequency) _updateDominantFrequency(samples);
    for (final n in _beepNotches) {
      n.processInt16InPlace(samples);
    }
    _highpass?.processInt16InPlace(samples);
    _lowpass?.processInt16InPlace(samples);

    var peak = 0;
    var peakIdx = 0;
    for (var i = 0; i < samples.length; i++) {
      final v = samples[i];
      final abs = v < 0 ? -v : v;
      if (abs > peak) {
        peak = abs;
        peakIdx = i;
      }
    }
    final normalized = peak / 32767.0;
    _lastPeak = normalized;
    if (normalized > _maxPeakEver) _maxPeakEver = normalized;

    if (chunkArrivalMs < _blankingUntilMs) return;
    if (normalized < _threshold) return;

    // Locate the peak in time: chunk last-sample-captured time is
    // chunkArrivalMs - delivery_delay; peak captured time is that minus
    // (samples after the peak) / sampleRate.
    final tailMs = ((sampleCount - peakIdx) * 1000) ~/ sampleRate;
    final shotMs = chunkArrivalMs - _assumedDeliveryDelayMs - tailMs;

    if (shotMs - _lastShotMs < _echoFilterMs) return;
    if (shotMs < _blankingUntilMs) return;

    _lastShotMs = shotMs;
    _events.add(shotMs);
  }

  void _updateDominantFrequency(Int16List samples) {
    // Append into the rolling buffer; when it wraps once we have enough data
    // for an FFT and can start emitting readings.
    for (var i = 0; i < samples.length; i++) {
      _fftBuffer[_fftWritePos] = samples[i] / 32768.0;
      _fftWritePos++;
      if (_fftWritePos >= _fftSize) {
        _fftWritePos = 0;
        _fftBufferFull = true;
      }
    }
    if (!_fftBufferFull) return;

    // Linearize the ring buffer into a fresh chronologically-ordered view —
    // the FFT windowing in peakFrequencyHz assumes samples[0] is the oldest.
    final linear = Float64List(_fftSize);
    final tail = _fftSize - _fftWritePos;
    linear.setRange(0, tail, _fftBuffer, _fftWritePos);
    linear.setRange(tail, _fftSize, _fftBuffer, 0);

    // Don't bother running the FFT when the room is silent — protects the
    // peak picker from latching onto noise floor fluctuations.
    var sumSq = 0.0;
    for (var i = 0; i < _fftSize; i++) {
      sumSq += linear[i] * linear[i];
    }
    final rms = sumSq > 0 ? (sumSq / _fftSize) : 0.0;
    if (rms < 1e-5) {
      _lastDominantFreqStrength = 0;
      return;
    }
    _lastDominantFreqStrength = rms.clamp(0.0, 1.0);
    _lastDominantFreqHz = peakFrequencyHz(
      samples: linear,
      sampleRate: sampleRate.toDouble(),
    );
  }

  void _processCalibrationChunk(Int16List samples, int chunkArrivalMs) {
    // Always fill the ring buffer first so the spectral window has up-to-date
    // context regardless of whether this chunk crosses the threshold.
    for (var i = 0; i < samples.length; i++) {
      _fftBuffer[_fftWritePos] = samples[i] / 32768.0;
      _fftWritePos++;
      if (_fftWritePos >= _fftSize) {
        _fftWritePos = 0;
        _fftBufferFull = true;
      }
    }

    // Find this chunk's peak.
    var peak = 0;
    var peakIdx = 0;
    for (var i = 0; i < samples.length; i++) {
      final v = samples[i];
      final abs = v < 0 ? -v : v;
      if (abs > peak) {
        peak = abs;
        peakIdx = i;
      }
    }
    final normalized = peak / 32767.0;
    _lastPeak = normalized;
    if (normalized > _maxPeakEver) _maxPeakEver = normalized;

    if (normalized < _calibrationThreshold) return;
    if (!_fftBufferFull) return;

    // Calibration-specific echo filter, in chunk-arrival time (the absolute
    // timestamps don't matter for the user-facing flow).
    if (chunkArrivalMs - _lastCalibrationShotMs < _calibrationEchoMs) return;
    _lastCalibrationShotMs = chunkArrivalMs;

    // Linearise the ring buffer into chronological order.
    final linear = Float64List(_fftSize);
    final tail = _fftSize - _fftWritePos;
    linear.setRange(0, tail, _fftBuffer, _fftWritePos);
    linear.setRange(tail, _fftSize, _fftBuffer, 0);

    // Position the peak in the linearised buffer: the chunk we just wrote
    // occupies the last `samples.length` slots, so the peak lives at offset
    // (_fftSize - samples.length + peakIdx).
    final peakLogical = _fftSize - samples.length + peakIdx;
    final windowStart = peakLogical - _calibrationFftWindow ~/ 2;

    final window = Float64List(_calibrationFftWindow);
    for (var i = 0; i < _calibrationFftWindow; i++) {
      final src = windowStart + i;
      window[i] = (src < 0 || src >= _fftSize) ? 0.0 : linear[src];
    }

    final band = spectralBand(
      samples: window,
      sampleRate: sampleRate.toDouble(),
    );
    if (band == null) return;
    _calibrationEvents.add(
      CalibrationShot(
        peakAmplitude: normalized,
        lowEdgeHz: band.lowEdgeHz,
        highEdgeHz: band.highEdgeHz,
        dominantHz: band.dominantHz,
      ),
    );
  }

  /// Suppresses shot events until the clock reaches `now + additionalMs`.
  /// Call right before playing a beep so the beep itself (and a short echo
  /// tail) does not register as a detected shot.
  void extendBlankingForMs(int additionalMs) {
    final clock = _clock;
    if (clock == null) return;
    final until = clock.elapsedMilliseconds + additionalMs;
    if (until > _blankingUntilMs) _blankingUntilMs = until;
  }

  @override
  Future<void> stop() => _enqueue(_stop);

  Future<void> _stop() async {
    await _sub?.cancel();
    _sub = null;
    _owner = null;
    await _source.stop();
    // Defer the mode restore past the longest beep: switching the session
    // mode reroutes audio, which would audibly clip a par beep still sounding
    // when the run stops. The epoch guard drops the restore if a start path
    // re-entered measurement mode in the meantime.
    final epoch = ++_sessionEpoch;
    unawaited(
      Future<void>.delayed(
        const Duration(milliseconds: AudioService.parBeepDurationMs),
        () {
          if (epoch == _sessionEpoch) IosAudioSession.useDefaultMode();
        },
      ),
    );
    _clock = null;
    _calibrationMode = false;
    _beepWatchArmed = false;
  }

  Future<void> dispose() async {
    await stop();
    await _events.close();
    await _calibrationEvents.close();
    await _beepOnsetEvents.close();
    await _source.dispose();
  }
}
