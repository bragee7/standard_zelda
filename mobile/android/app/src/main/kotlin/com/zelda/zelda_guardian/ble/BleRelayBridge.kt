package com.zelda.zelda_guardian.ble

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodChannel

/**
 * Holds the Dart-side MethodChannel so background managers can report
 * events (packet received, transport ack, state changes) without holding
 * an Activity reference. All invokes are posted to the main thread -
 * MethodChannel is not thread-safe for direct calls.
 */
object BleRelayBridge {
    @Volatile
    var channel: MethodChannel? = null

    private val mainHandler = Handler(Looper.getMainLooper())

    fun invoke(method: String, arguments: Any?) {
        val ch = channel ?: return
        mainHandler.post {
            try {
                ch.invokeMethod(method, arguments)
            } catch (_: Exception) {
                // Dart side may be tearing down; the next syncNative fixes state.
            }
        }
    }

    fun reportState(state: String, message: String? = null) {
        val args = mutableMapOf<String, Any?>("state" to state)
        if (message != null) args["message"] = message
        invoke("onStateChanged", args)
    }
}
