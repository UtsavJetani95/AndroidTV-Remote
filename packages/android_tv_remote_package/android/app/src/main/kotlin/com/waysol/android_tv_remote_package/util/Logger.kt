package com.waysol.android_tv_remote_package.util

import android.util.Log

object Logger {
    var debugEnabled = true

    fun d(tag: String, message: String) {
        if (debugEnabled) {
            Log.d(tag, message)
        }
    }

    fun d(tag: String, message: String, throwable: Throwable) {
        if (debugEnabled) {
            Log.d(tag, message, throwable)
        }
    }

    fun i(tag: String, message: String) {
        Log.i(tag, message)
    }

    fun i(tag: String, message: String, throwable: Throwable) {
        Log.i(tag, message, throwable)
    }

    fun w(tag: String, message: String) {
        Log.w(tag, message)
    }

    fun w(tag: String, message: String, throwable: Throwable) {
        Log.w(tag, message, throwable)
    }

    fun e(tag: String, message: String) {
        Log.e(tag, message)
    }

    fun e(tag: String, message: String, throwable: Throwable) {
        Log.e(tag, message, throwable)
    }

    fun wtf(tag: String, message: String) {
        Log.wtf(tag, message)
    }

    fun wtf(tag: String, message: String, throwable: Throwable) {
        Log.wtf(tag, message, throwable)
    }
}