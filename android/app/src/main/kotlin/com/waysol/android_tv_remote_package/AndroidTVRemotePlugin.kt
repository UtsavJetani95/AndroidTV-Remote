package com.waysol.android_tv_remote_package

import android.content.Context
import android.net.nsd.NsdManager
import android.os.Handler
import android.os.Looper
import android.util.Log
import com.waysol.android_tv_remote_package.audio.MicrophoneStreamer
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import com.waysol.android_tv_remote_package.cert.CertificateGenerator
import com.waysol.android_tv_remote_package.cert.CertificateManager
import com.waysol.android_tv_remote_package.connection.TLSManager
import com.waysol.android_tv_remote_package.discovery.DeviceScanner
import com.waysol.android_tv_remote_package.pairing.PairingManager
import com.waysol.android_tv_remote_package.pairing.PairingStatus
import com.waysol.android_tv_remote_package.remote.RemoteController
import com.waysol.android_tv_remote_package.util.Constants
import com.waysol.android_tv_remote_package.util.Logger
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.cancel
class AndroidTVRemotePlugin(
    private val context: Context
) {

    companion object {
        private const val CHANNEL = "com.waysol.android_tv_remote_package/method"
        private const val EVENT_CHANNEL = "com.waysol.android_tv_remote_package/event"
        private const val TAG = "AndroidTVRemote"
    }

    private lateinit var methodChannel: MethodChannel
    private lateinit var eventChannel: EventChannel
    private val scope = CoroutineScope(Dispatchers.Default + Job())
    private val mainHandler = Handler(Looper.getMainLooper())

    // Service instances
    private var certificateGenerator: CertificateGenerator? = null
    private var certificateManager: CertificateManager? = null
    private var deviceScanner: DeviceScanner? = null
    private var tlsManager: TLSManager? = null
    private var controlTlsManager: TLSManager? = null
    private var pairingManager: PairingManager? = null
    private var remoteController: RemoteController? = null
    private var microphoneStreamer: MicrophoneStreamer? = null
    private var audioEventSink: EventChannel.EventSink? = null
    private var connectedHost: String? = null
    private var certificatePath: String? = null
    private var certificatePassword: String = ""

    fun setupChannel(flutterEngine: FlutterEngine) {
        methodChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            CHANNEL
        )

        eventChannel = EventChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            EVENT_CHANNEL
        )

        methodChannel.setMethodCallHandler { call, result ->
            handleMethodCall(call.method, call.arguments, result)
        }

        eventChannel.setStreamHandler(object : EventChannel.StreamHandler {
            override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                audioEventSink = events
            }

            override fun onCancel(arguments: Any?) {
                audioEventSink = null
            }
        })
    }

    private fun handleMethodCall(
        method: String,
        arguments: Any?,
        result: MethodChannel.Result
    ) {
        when (method) {
            "generateCertificates" -> generateCertificates(result)
            "startDiscovery" -> startDiscovery(result)
            "connect" -> connect(arguments as Map<String, Any>, result)
            "startPairing" -> startPairing(result)
            "sendPin" -> sendPin(arguments as String, result)
            "sendCommand" -> sendCommand(arguments as Map<String, Any>, result)
            "sendText" -> sendText(arguments as String, result)
            "startAudioStream" -> startAudioStream(result)
            "stopAudioStream" -> stopAudioStream(result)
            "disconnect" -> disconnect(result)
            else -> result.notImplemented()
        }
    }

    private fun generateCertificates(result: MethodChannel.Result) {
        try {
            certificateGenerator = CertificateGenerator()
            val certResult = certificateGenerator!!.generateCertificates(context)

            if (certResult.success) {
                certificateManager = CertificateManager(context)
                result.success(mapOf(
                    "success" to true,
                    "derPath" to certResult.derPath,
                    "pkcs12Path" to certResult.pkcs12Path,
                    "password" to Constants.CERT_PASSWORD
                ))
            } else {
                result.error("CERT_ERROR", certResult.error, null)
            }
        } catch (e: Exception) {
            result.error("CERT_ERROR", e.message, null)
        }
    }

    private fun startDiscovery(result: MethodChannel.Result) {
        try {
            val nsdManager = context.getSystemService(Context.NSD_SERVICE) as NsdManager
            deviceScanner = DeviceScanner(context, nsdManager)

            deviceScanner?.startDiscovery(timeout = 10000) { devices ->
                val deviceList = devices.map {
                    mapOf(
                        "name" to it.name,
                        "ipAddress" to it.ipAddress,
                        "port" to it.port,
                        "pairingPort" to it.pairingPort,
                        "controlPort" to it.controlPort,
                        "source" to it.source,
                        "hostname" to it.hostname
                    )
                }
                invokeMethodOnMainThread("devicesDiscovered", deviceList)
            }

            result.success(mapOf("success" to true))
        } catch (e: Exception) {
            Log.e(TAG, "Discovery error: ${e.message}")
            result.error("DISCOVERY_ERROR", e.message, null)
        }
    }

    private fun connect(arguments: Map<String, Any>, result: MethodChannel.Result) {
        try {
            val host = arguments["host"] as String
            val requestedPort = arguments["port"] as Int
            connectedHost = host
            certificatePath = arguments["pkcs12Path"] as String
            certificatePassword = arguments["password"] as? String ?: ""

            val sslContext = certificateManager?.createSSLContext(
                pkcs12Path = certificatePath!!,
                password = certificatePassword
            ) ?: throw Exception("SSL context creation failed")

            tlsManager = TLSManager(sslContext)
            val candidatePorts = linkedSetOf(Constants.PORT_PAIRING, requestedPort)

            val connected = candidatePorts.any { candidatePort ->
                candidatePort > 0 && (tlsManager?.connect(host, candidatePort) == true)
            }

            if (!connected) {
                result.error("CONNECTION_ERROR", "Failed to establish TLS connection", null)
                return
            }

            pairingManager = PairingManager(tlsManager!!)
            result.success(mapOf("success" to true))
        } catch (e: Exception) {
            result.error("CONNECTION_ERROR", e.message, null)
        }
    }

    private fun startPairing(result: MethodChannel.Result) {
        try {
            pairingManager?.startPairing(
                onStatusChange = { status ->
                    if (status == PairingStatus.SUCCESS) {
                        val controlConnected = establishControlConnection()
                        invokeMethodOnMainThread(
                            "pairingStatusChanged",
                            if (controlConnected) PairingStatus.SUCCESS.name else PairingStatus.FAILED.name
                        )
                    } else {
                        invokeMethodOnMainThread("pairingStatusChanged", status.name)
                    }
                },
                onPinDisplay = { pin ->
                    invokeMethodOnMainThread("pinReceived", pin)
                }
            )
            result.success(mapOf("success" to true))
        } catch (e: Exception) {
            result.error("PAIRING_ERROR", e.message, null)
        }
    }

    private fun invokeMethodOnMainThread(method: String, arguments: Any?) {
        if (Looper.myLooper() == Looper.getMainLooper()) {
            methodChannel.invokeMethod(method, arguments)
            return
        }
        mainHandler.post {
            methodChannel.invokeMethod(method, arguments)
        }
    }

    private fun sendPin(pin: String, result: MethodChannel.Result) {
        try {
            if (pairingManager?.sendPin(pin) == true) {
                result.success(mapOf("success" to true))
            } else {
                result.error("PAIRING_ERROR", "Failed to send PIN", null)
            }
        } catch (e: Exception) {
            result.error("PAIRING_ERROR", e.message, null)
        }
    }

    private fun establishControlConnection(): Boolean {
        return try {
            val host = connectedHost ?: return false
            val pkcs12Path = certificatePath ?: return false
            val sslContext = certificateManager?.createSSLContext(
                pkcs12Path = pkcs12Path,
                password = certificatePassword
            ) ?: return false

            controlTlsManager?.disconnect()
            controlTlsManager = TLSManager(sslContext)
            val connected = controlTlsManager?.connect(host, Constants.PORT_CONTROL) == true
            if (connected) {
                remoteController?.destroy()
                remoteController = RemoteController(controlTlsManager!!)
            }
            connected
        } catch (e: Exception) {
            false
        }
    }

    private fun sendCommand(arguments: Map<String, Any>, result: MethodChannel.Result) {
        try {
            val command = arguments["command"] as String
            val success = when (command) {
                "dpad_up" -> remoteController?.sendDpadUp() ?: false
                "dpad_down" -> remoteController?.sendDpadDown() ?: false
                "dpad_left" -> remoteController?.sendDpadLeft() ?: false
                "dpad_right" -> remoteController?.sendDpadRight() ?: false
                "dpad_center" -> remoteController?.sendDpadCenter() ?: false
                "enter" -> remoteController?.sendEnter() ?: false
                "home" -> remoteController?.sendHome() ?: false
                "back" -> remoteController?.sendBack() ?: false
                "menu" -> remoteController?.sendMenu() ?: false
                "play_pause" -> remoteController?.sendPlayPause() ?: false
                "play" -> remoteController?.sendPlay() ?: false
                "pause" -> remoteController?.sendPause() ?: false
                "next" -> remoteController?.sendNext() ?: false
                "previous" -> remoteController?.sendPrevious() ?: false
                "volume_up" -> remoteController?.sendVolumeUp() ?: false
                "volume_down" -> remoteController?.sendVolumeDown() ?: false
                "volume_mute" -> remoteController?.sendVolumeMute() ?: false
                "channel_up" -> remoteController?.sendChannelUp() ?: false
                "channel_down" -> remoteController?.sendChannelDown() ?: false
                "power" -> remoteController?.sendPower() ?: false
                "guide" -> remoteController?.sendGuide() ?: false
                "search" -> remoteController?.sendSearch() ?: false
                "voice_assist" -> remoteController?.sendVoiceAssist() ?: false
                else -> false
            }
            result.success(mapOf("success" to success))
        } catch (e: Exception) {
            result.error("COMMAND_ERROR", e.message, null)
        }
    }

    private fun sendText(text: String, result: MethodChannel.Result) {
        try {
            val success = remoteController?.sendText(text) ?: false
            result.success(mapOf("success" to success))
        } catch (e: Exception) {
            result.error("COMMAND_ERROR", e.message, null)
        }
    }

    private fun startAudioStream(result: MethodChannel.Result) {
        try {
            val streamer = microphoneStreamer ?: MicrophoneStreamer(context).also {
                microphoneStreamer = it
            }
            val success = streamer.start(
                onChunk = { chunk ->
                    mainHandler.post {
                        audioEventSink?.success(chunk)
                    }
                },
                onError = { message ->
                    mainHandler.post {
                        audioEventSink?.error("AUDIO_STREAM_ERROR", message, null)
                    }
                }
            )
            result.success(mapOf("success" to success))
        } catch (e: Exception) {
            result.error("AUDIO_STREAM_ERROR", e.message, null)
        }
    }

    private fun stopAudioStream(result: MethodChannel.Result) {
        try {
            microphoneStreamer?.stop()
            result.success(mapOf("success" to true))
        } catch (e: Exception) {
            result.error("AUDIO_STREAM_ERROR", e.message, null)
        }
    }

    private fun disconnect(result: MethodChannel.Result) {
        try {
            deviceScanner?.stopDiscovery()
            deviceScanner?.destroy()
            microphoneStreamer?.stop()
            tlsManager?.disconnect()
            controlTlsManager?.disconnect()
            pairingManager?.destroy()
            remoteController?.destroy()

            deviceScanner = null
            tlsManager = null
            controlTlsManager = null
            pairingManager = null
            remoteController = null
            audioEventSink = null
            connectedHost = null
            certificatePath = null
            certificatePassword = ""

            result.success(mapOf("success" to true))
        } catch (e: Exception) {
            result.error("DISCONNECT_ERROR", e.message, null)
        }
    }

    fun destroy() {
        try {
            disconnect(object : MethodChannel.Result {
                override fun success(result: Any?) {}
                override fun error(errorCode: String, errorMessage: String?, errorDetails: Any?) {}
                override fun notImplemented() {}
            })
            microphoneStreamer?.destroy()
            microphoneStreamer = null
            scope.cancel()
            Logger.d(Constants.TAG_PLUGIN, "Plugin destroyed")

        }
        catch (e: Exception) {
            Logger.e(Constants.TAG_PLUGIN, "Destroy error: ${e.message}", e)
        }
    }
}
