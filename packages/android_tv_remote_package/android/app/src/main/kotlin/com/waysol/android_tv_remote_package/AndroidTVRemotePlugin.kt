package com.waysol.android_tv_remote_package

import android.content.Context
import android.net.nsd.NsdManager
import android.util.Log
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.EventChannel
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
        private const val CHANNEL = "com..waysol.android_tv_remote_package/method"
        private const val EVENT_CHANNEL = "com..waysol.android_tv_remote_package/event"
        private const val TAG = "AndroidTVRemote"
    }

    private lateinit var methodChannel: MethodChannel
    private lateinit var eventChannel: EventChannel
    private val scope = CoroutineScope(Dispatchers.Default + Job())

    // Service instances
    private var certificateGenerator: CertificateGenerator? = null
    private var certificateManager: CertificateManager? = null
    private var deviceScanner: DeviceScanner? = null
    private var tlsManager: TLSManager? = null
    private var pairingManager: PairingManager? = null
    private var remoteController: RemoteController? = null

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
                // Setup event listeners
            }

            override fun onCancel(arguments: Any?) {
                // Cancel event listeners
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
                    "pkcs12Path" to certResult.pkcs12Path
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
                        "hostname" to it.hostname
                    )
                }
                methodChannel.invokeMethod("devicesDiscovered", deviceList)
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
            val port = arguments["port"] as Int

            val sslContext = certificateManager?.createSSLContext(
                pkcs12Path = arguments["pkcs12Path"] as String,
                password = arguments["password"] as? String ?: ""
            ) ?: throw Exception("SSL context creation failed")

            tlsManager = TLSManager(sslContext)

            if (tlsManager?.connect(host, port) == true) {
                pairingManager = PairingManager(tlsManager!!)
                result.success(mapOf("success" to true))
            } else {
                result.error("CONNECTION_ERROR", "Failed to establish TLS connection", null)
            }
        } catch (e: Exception) {
            result.error("CONNECTION_ERROR", e.message, null)
        }
    }

    private fun startPairing(result: MethodChannel.Result) {
        try {
            pairingManager?.startPairing(
                onStatusChange = { status ->
                    methodChannel.invokeMethod("pairingStatusChanged", status.name)
                },
                onPinDisplay = { pin ->
                    methodChannel.invokeMethod("pinReceived", pin)
                }
            )
            result.success(mapOf("success" to true))
        } catch (e: Exception) {
            result.error("PAIRING_ERROR", e.message, null)
        }
    }

    private fun sendPin(pin: String, result: MethodChannel.Result) {
        try {
            if (pairingManager?.sendPin(pin) == true) {
                remoteController = RemoteController(tlsManager!!)
                result.success(mapOf("success" to true))
            } else {
                result.error("PAIRING_ERROR", "Failed to send PIN", null)
            }
        } catch (e: Exception) {
            result.error("PAIRING_ERROR", e.message, null)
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
                "home" -> remoteController?.sendHome() ?: false
                "back" -> remoteController?.sendBack() ?: false
                "play_pause" -> remoteController?.sendPlayPause() ?: false
                "volume_up" -> remoteController?.sendVolumeUp() ?: false
                "volume_down" -> remoteController?.sendVolumeDown() ?: false
                else -> false
            }
            result.success(mapOf("success" to success))
        } catch (e: Exception) {
            result.error("COMMAND_ERROR", e.message, null)
        }
    }

    private fun disconnect(result: MethodChannel.Result) {
        try {
            deviceScanner?.stopDiscovery()
            deviceScanner?.destroy()
            tlsManager?.disconnect()
            pairingManager?.destroy()
            remoteController?.destroy()

            deviceScanner = null
            tlsManager = null
            pairingManager = null
            remoteController = null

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
            scope.cancel()
            Logger.d(Constants.TAG_PLUGIN, "Plugin destroyed")

        }
        catch (e: Exception) {
            Logger.e(Constants.TAG_PLUGIN, "Destroy error: ${e.message}", e)
        }
    }
}
