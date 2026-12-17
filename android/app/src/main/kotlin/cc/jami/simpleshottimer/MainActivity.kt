// SPDX-License-Identifier: GPL-3.0-only
// Copyright (C) 2026 Tareq Jami (Jami IT)
// Additional terms under GPLv3 section 7 apply; see NOTICE.

package cc.jami.simpleshottimer

import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.net.Uri
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var clipAudio: ClipAudioChannel? = null
    private var clipFiles: ClipFilesChannel? = null
    private var clipExport: ClipExportChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        // A drill link that started the app stays in the activity's intent,
        // and Android hands the same intent over again when it rebuilds the
        // activity: after the process was killed in the background, or from
        // Recents. That link was shown the first time (issue #92).
        val shownBefore = savedInstanceState != null ||
            (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0
        takeLink(intent, drop = shownBefore)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        takeLink(intent, drop = false)
        super.onNewIntent(intent)
    }

    /**
     * Puts a link that [LinkActivity] passed on where Flutter looks for
     * one: in the intent's address. Flutter reads it when it starts and
     * with every new intent, so this runs before either. The address comes
     * from the extra alone: an intent without one ends up with no address.
     */
    private fun takeLink(intent: Intent, drop: Boolean) {
        val link = intent.getStringExtra(EXTRA_LINK)
        intent.removeExtra(EXTRA_LINK)
        intent.data = if (drop || link == null) null else Uri.parse(link)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val clipChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "cc.jami.simpleshottimer/clip_audio")
        clipChannel.setMethodCallHandler(ClipAudioChannel(clipChannel).also { clipAudio = it })
        val filesChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "cc.jami.simpleshottimer/clip_files")
        filesChannel.setMethodCallHandler(ClipFilesChannel(this, filesChannel).also { clipFiles = it })
        val exportChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "cc.jami.simpleshottimer/clip_export")
        exportChannel.setMethodCallHandler(ClipExportChannel(applicationContext, exportChannel).also { clipExport = it })
        // The beep plays on the media stream (see AudioService). A muted or
        // zeroed stream means a silent start signal, so the Dart side asks
        // before every string and shows a one-line notice if needed.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "cc.jami.simpleshottimer/volume")
            .setMethodCallHandler { call, result ->
                val audio = getSystemService(Context.AUDIO_SERVICE) as AudioManager
                when (call.method) {
                    "isMediaAudible" -> {
                        val muted = audio.isStreamMute(AudioManager.STREAM_MUSIC)
                        val volume = audio.getStreamVolume(AudioManager.STREAM_MUSIC)
                        result.success(!muted && volume > 0)
                    }
                    "showVolumePanel" -> {
                        audio.adjustStreamVolume(
                            AudioManager.STREAM_MUSIC,
                            AudioManager.ADJUST_SAME,
                            AudioManager.FLAG_SHOW_UI
                        )
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (clipFiles?.onActivityResult(requestCode, resultCode, data) == true) return
        super.onActivityResult(requestCode, resultCode, data)
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        clipAudio?.dispose()
        clipAudio = null
        clipFiles?.dispose()
        clipFiles = null
        clipExport?.dispose()
        clipExport = null
        super.cleanUpFlutterEngine(flutterEngine)
    }

    companion object {
        /** A link to a shared drill, as [LinkActivity] received it. */
        const val EXTRA_LINK = "cc.jami.simpleshottimer.LINK"
    }
}
