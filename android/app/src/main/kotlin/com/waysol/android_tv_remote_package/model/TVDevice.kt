package com.waysol.android_tv_remote_package.model

data class TVDevice(
    val name: String,
    val hostname: String,
    val ipAddress: String,
    val port: Int,
    val pairingPort: Int = port,
    val controlPort: Int = 6466,
    val source: String = "android_tv_remote"
)
