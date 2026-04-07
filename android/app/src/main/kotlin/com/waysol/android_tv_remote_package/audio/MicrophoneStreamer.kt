package com.waysol.android_tv_remote_package.audio

import android.Manifest
import android.content.Context
import android.content.pm.PackageManager
import android.media.AudioFormat
import android.media.AudioRecord
import android.media.MediaRecorder
import androidx.core.content.ContextCompat
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.cancel
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlin.math.max

class MicrophoneStreamer(
    private val context: Context,
) {
    companion object {
        const val sampleRateHz = 8000
        private const val channelMask = AudioFormat.CHANNEL_IN_MONO
        private const val encoding = AudioFormat.ENCODING_PCM_16BIT
        private const val minChunkBytes = 8 * 1024
    }

    private val scope = CoroutineScope(Dispatchers.IO + Job())
    private var audioRecord: AudioRecord? = null
    private var recordJob: Job? = null

    @Volatile
    private var streaming = false

    fun start(
        onChunk: (ByteArray) -> Unit,
        onError: (String) -> Unit,
    ): Boolean {
        if (streaming) {
            return true
        }

        if (ContextCompat.checkSelfPermission(context, Manifest.permission.RECORD_AUDIO) !=
            PackageManager.PERMISSION_GRANTED
        ) {
            onError("Microphone permission is missing.")
            return false
        }

        val minBufferSize = AudioRecord.getMinBufferSize(sampleRateHz, channelMask, encoding)
        if (minBufferSize <= 0) {
            onError("Unable to initialize the microphone.")
            return false
        }

        val bufferSize = max(minBufferSize, minChunkBytes)
        val recorder = AudioRecord(
            MediaRecorder.AudioSource.MIC,
            sampleRateHz,
            channelMask,
            encoding,
            bufferSize,
        )

        if (recorder.state != AudioRecord.STATE_INITIALIZED) {
            recorder.release()
            onError("Microphone recorder failed to initialize.")
            return false
        }

        return try {
            recorder.startRecording()
            audioRecord = recorder
            streaming = true
            recordJob = scope.launch {
                val readBuffer = ByteArray(bufferSize)
                while (isActive && streaming) {
                    val bytesRead = recorder.read(readBuffer, 0, readBuffer.size)
                    when {
                        bytesRead > 0 -> onChunk(readBuffer.copyOf(bytesRead))
                        bytesRead < 0 -> {
                            onError("Microphone read failed: $bytesRead")
                            stop()
                        }
                    }
                }
            }
            true
        } catch (error: IllegalStateException) {
            recorder.release()
            onError(error.message ?: "Unable to start microphone recording.")
            false
        }
    }

    fun stop() {
        streaming = false
        recordJob?.cancel()
        recordJob = null
        val recorder = audioRecord
        audioRecord = null
        if (recorder != null) {
            try {
                recorder.stop()
            } catch (_: IllegalStateException) {
                // Recorder may already be stopped.
            }
            recorder.release()
        }
    }

    fun destroy() {
        stop()
        scope.cancel()
    }
}
