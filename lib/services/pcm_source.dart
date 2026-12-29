// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

import 'dart:typed_data';

class PcmChunk {
  const PcmChunk({required this.pcm16le, required this.firstFrameIndex});

  /// Mono, signed 16-bit little-endian PCM bytes.
  final Uint8List pcm16le;

  /// Zero-based position of this chunk's first frame in the capture session.
  /// A source with capture-side frame positions can indicate gaps by jumping
  /// forward. A bytes-only source can only count the frames it receives.
  final int firstFrameIndex;
}

class PcmSession {
  const PcmSession({required this.sampleRateHz, required this.chunks});

  /// The delivered sample rate in Hz, fixed for this session.
  final int sampleRateHz;

  /// Delivers audio to a single listener and reports errors after startup.
  /// An error does not itself signal completion. When the stream closes,
  /// this session will deliver no more chunks.
  final Stream<PcmChunk> chunks;
}

abstract interface class PcmSource {
  /// Starts a fresh capture session. The future completes with an error if
  /// capture cannot start.
  Future<PcmSession> start();

  /// Stops capture. Once this completes, [start] can open a fresh session.
  Future<void> stop();

  /// Releases the source's resources. It cannot be started again afterward.
  Future<void> dispose();
}

abstract interface class MicPermission {
  /// Checks microphone permission, requesting it if needed.
  Future<bool> hasPermission();
}

/// Thrown by a capture that needs the microphone and is not allowed to use
/// it, so a screen can tell this from any other failed start.
class MicPermissionDenied implements Exception {
  const MicPermissionDenied();

  @override
  String toString() => 'Microphone permission denied';
}
