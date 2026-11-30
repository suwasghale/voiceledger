package com.suwasghale.voiceledger.channels

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * General app-level calls between Dart and Android.
 *
 * Launch actions – tells Dart *why* the app was opened, e.g. "voice" when
 * the user tapped the daily reminder (and, in Phase 12, the widget's mic):
 * - Dart → Kotlin: `getInitialAction` (the app was started BY the tap);
 * - Kotlin → Dart: `onAction` (the app was already running and the tap
 *   brought it to the front – Android calls MainActivity.onNewIntent).
 *
 * Maps:
 * - `hasMapsKey`: is a Google Maps API key built into the app?
 * - `openMap`: shows a place in the phone's maps app with a `geo:` link –
 *   works without any API key.
 */
class AppChannel(private val activity: Activity) {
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
                    "hasMapsKey" -> result.success(hasMapsKey())
                    "openMap" -> openMap(
                        call.argument<Double>("lat") ?: 0.0,
                        call.argument<Double>("lng") ?: 0.0,
                        call.argument<String>("label") ?: "",
                        result,
                    )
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

    /** True when AndroidManifest.xml got a non-empty Maps key at build time. */
    @Suppress("DEPRECATION") // the flags-as-Int overload is fine for API 26+
    private fun hasMapsKey(): Boolean {
        val info = activity.packageManager.getApplicationInfo(
            activity.packageName,
            PackageManager.GET_META_DATA,
        )
        return !info.metaData?.getString("com.google.android.geo.API_KEY").isNullOrBlank()
    }

    /** geo:lat,lng?q=lat,lng(label) – opens Google Maps (or any maps app). */
    private fun openMap(lat: Double, lng: Double, label: String, result: MethodChannel.Result) {
        val uri = Uri.parse("geo:$lat,$lng?q=$lat,$lng(${Uri.encode(label)})")
        try {
            activity.startActivity(Intent(Intent.ACTION_VIEW, uri))
            result.success(true)
        } catch (e: ActivityNotFoundException) {
            result.error("NO_MAPS_APP", "No maps app installed", null)
        }
    }

    companion object {
        /** Must match lib/services/launch_actions.dart and map_service.dart. */
        const val NAME = "com.suwasghale.voiceledger/app"

        /** Intent extra that carries the action. */
        const val EXTRA_ACTION = "voiceledger_action"
    }
}
