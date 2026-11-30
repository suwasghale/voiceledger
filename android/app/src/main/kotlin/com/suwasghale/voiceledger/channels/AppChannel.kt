package com.suwasghale.voiceledger.channels

import android.content.Intent
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * Tells Dart *why* the app was opened, e.g. "voice" when the user tapped
 * the daily reminder (and, in Phase 12, the home-screen widget's mic).
 *
 * Two directions on one MethodChannel:
 * - Dart → Kotlin: `getInitialAction` (the app was started BY the tap);
 * - Kotlin → Dart: `onAction` (the app was already running and the tap
 *   brought it to the front – Android calls MainActivity.onNewIntent).
 */
class AppChannel {
    private var channel: MethodChannel? = null
    private var pendingAction: String? = null

    /** Connects the channel. Called from MainActivity. */
    fun register(messenger: BinaryMessenger) {
        channel = MethodChannel(messenger, NAME).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "getInitialAction" -> {
                        result.success(pendingAction)
                        pendingAction = null // deliver only once
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }

    /** Reads the action from an Intent; [appRunning] = Dart is already up. */
    fun handleIntent(intent: Intent?, appRunning: Boolean) {
        val action = intent?.getStringExtra(EXTRA_ACTION) ?: return
        intent.removeExtra(EXTRA_ACTION) // so a rotation does not repeat it
        if (appRunning) {
            channel?.invokeMethod("onAction", action) // Kotlin calls Dart
        } else {
            pendingAction = action
        }
    }

    companion object {
        /** Must match lib/services/launch_actions.dart. */
        const val NAME = "com.suwasghale.voiceledger/app"

        /** Intent extra that carries the action. */
        const val EXTRA_ACTION = "voiceledger_action"
    }
}
