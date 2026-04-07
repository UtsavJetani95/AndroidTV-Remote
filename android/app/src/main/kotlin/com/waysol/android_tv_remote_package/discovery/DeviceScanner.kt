package com.waysol.android_tv_remote_package.discovery

import android.content.Context
import android.net.nsd.NsdManager
import android.net.nsd.NsdServiceInfo
import com.waysol.android_tv_remote_package.model.TVDevice
import com.waysol.android_tv_remote_package.util.Constants
import com.waysol.android_tv_remote_package.util.Logger
import kotlinx.coroutines.*
import java.util.concurrent.CopyOnWriteArrayList

class DeviceScanner(
    private val context: Context,
    private val nsdManager: NsdManager
) {

    private val discoveredDevices = CopyOnWriteArrayList<TVDevice>()
    private val discoveryListeners = mutableMapOf<String, NsdManager.DiscoveryListener>()
    private val scope = CoroutineScope(Dispatchers.Default + Job())
    private val callbacks = mutableListOf<(List<TVDevice>) -> Unit>()
    private val serviceSources = mapOf(
        Constants.MDNS_SERVICE_TYPE to "android_tv_remote",
        Constants.GOOGLE_CAST_SERVICE_TYPE to "google_cast"
    )

    fun startDiscovery(
        timeout: Long = 10000,
        onDiscoveryComplete: (List<TVDevice>) -> Unit = {}
    ) {
        stopDiscovery()
        discoveredDevices.clear()
        callbacks.clear()
        callbacks.add(onDiscoveryComplete)

        try {
            serviceSources.keys.forEach { serviceType ->
                val discoveryListener = createDiscoveryListener(serviceType)
                discoveryListeners[serviceType] = discoveryListener
                nsdManager.discoverServices(
                    serviceType,
                    NsdManager.PROTOCOL_DNS_SD,
                    discoveryListener
                )
            }

            scope.launch {
                delay(timeout)
                stopDiscovery()
            }
        } catch (e: Exception) {
            Logger.e(Constants.TAG_DISCOVERY, "Discovery error: ${e.message}", e)
        }
    }

    private fun createDiscoveryListener(serviceType: String): NsdManager.DiscoveryListener {
        return object : NsdManager.DiscoveryListener {
            override fun onDiscoveryStarted(discoveredType: String) {
                Logger.d(Constants.TAG_DISCOVERY, "Discovery started for $discoveredType")
            }

            override fun onServiceFound(serviceInfo: NsdServiceInfo) {
                Logger.d(
                    Constants.TAG_DISCOVERY,
                    "Service found: ${serviceInfo.serviceName} (${serviceInfo.serviceType})"
                )
                resolveService(serviceInfo, serviceType)
            }

            override fun onServiceLost(serviceInfo: NsdServiceInfo) {
                Logger.d(Constants.TAG_DISCOVERY, "Service lost: ${serviceInfo.serviceName}")
                discoveredDevices.removeAll { it.hostname == serviceInfo.serviceName }
                notifyCallbacks()
            }

            override fun onDiscoveryStopped(discoveredType: String) {
                Logger.d(Constants.TAG_DISCOVERY, "Discovery stopped for $discoveredType")
                discoveryListeners.remove(serviceType)
                notifyCallbacks()
            }

            override fun onStartDiscoveryFailed(discoveredType: String, errorCode: Int) {
                Logger.e(
                    Constants.TAG_DISCOVERY,
                    "Discovery failed for $discoveredType: $errorCode"
                )
                discoveryListeners.remove(serviceType)
                notifyCallbacks()
            }

            override fun onStopDiscoveryFailed(discoveredType: String, errorCode: Int) {
                Logger.e(
                    Constants.TAG_DISCOVERY,
                    "Stop discovery failed for $discoveredType: $errorCode"
                )
                discoveryListeners.remove(serviceType)
                notifyCallbacks()
            }
        }
    }

    private fun resolveService(serviceInfo: NsdServiceInfo, serviceType: String) {
        val source = serviceSources[serviceType] ?: "android_tv_remote"
        val resolveListener = object : NsdManager.ResolveListener {
            override fun onResolveFailed(serviceInfo: NsdServiceInfo, errorCode: Int) {
                Logger.e(Constants.TAG_DISCOVERY, "Resolve failed: $errorCode")
            }

            override fun onServiceResolved(serviceInfo: NsdServiceInfo) {
                Logger.d(Constants.TAG_DISCOVERY, "Service resolved: ${serviceInfo.serviceName}")

                val device = TVDevice(
                    name = serviceInfo.serviceName.split(".")[0],
                    hostname = serviceInfo.serviceName,
                    ipAddress = serviceInfo.host.hostAddress ?: return,
                    port = Constants.PORT_PAIRING,
                    pairingPort = Constants.PORT_PAIRING,
                    controlPort = Constants.PORT_CONTROL,
                    source = source
                )

                val existingIndex =
                    discoveredDevices.indexOfFirst { it.ipAddress == device.ipAddress }
                if (existingIndex == -1) {
                    discoveredDevices.add(device)
                    notifyCallbacks()
                } else if (
                    discoveredDevices[existingIndex].source != "android_tv_remote" &&
                    device.source == "android_tv_remote"
                ) {
                    discoveredDevices[existingIndex] = device
                    notifyCallbacks()
                }
            }
        }

        try {
            nsdManager.resolveService(serviceInfo, resolveListener)
        } catch (e: Exception) {
            Logger.e(Constants.TAG_DISCOVERY, "Resolve error: ${e.message}")
        }
    }

    fun stopDiscovery() {
        try {
            val listeners = discoveryListeners.toMap()
            discoveryListeners.clear()
            listeners.forEach { (_, listener) ->
                try {
                    nsdManager.stopServiceDiscovery(listener)
                } catch (e: Exception) {
                    Logger.e(Constants.TAG_DISCOVERY, "Stop error: ${e.message}")
                }
            }
            notifyCallbacks()
        } catch (e: Exception) {
            Logger.e(Constants.TAG_DISCOVERY, "Stop error: ${e.message}")
        }
    }

    fun getDiscoveredDevices(): List<TVDevice> = discoveredDevices.toList()

    private fun notifyCallbacks() {
        callbacks.forEach { it(discoveredDevices.toList()) }
    }

    fun destroy() {
        stopDiscovery()
        scope.cancel()
        callbacks.clear()
    }

    companion object {
        private const val TAG = "DeviceScanner"
    }
}
