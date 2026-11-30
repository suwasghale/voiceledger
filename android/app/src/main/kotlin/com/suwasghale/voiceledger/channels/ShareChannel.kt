package com.suwasghale.voiceledger.channels

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Intent
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Native side of the "share" platform channel.
 *
 * Dart calls `invokeMethod("shareText", {"text": ..., "subject": ...})` on
 * the channel named [NAME]; Flutter delivers the call here, and we open
 * Android's own share sheet with an ACTION_SEND intent – the same sheet
 * every Android app uses (WhatsApp, Viber, SMS, e-mail…).
 *
 * Written by hand instead of using the `share_plus` package.
 * Intent reference: https://developer.android.com/training/sharing/send
 */
class ShareChannel(private val activity: Activity) : MethodChannel.MethodCallHandler {

    /** Connects this handler to the channel. Called from MainActivity. */
    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, NAME).setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "shareText" -> shareText(call, result)
            else -> result.notImplemented() // Dart gets a MissingPluginException
        }
    }

    private fun shareText(call: MethodCall, result: MethodChannel.Result) {
        val text = call.argument<String>("text")
        if (text.isNullOrBlank()) {
            // Arrives in Dart as a PlatformException with this code.
            result.error("BAD_ARGUMENTS", "'text' is required", null)
            return
        }
        val send = Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_TEXT, text)
            call.argument<String>("subject")?.let { putExtra(Intent.EXTRA_SUBJECT, it) }
        }
        try {
            // createChooser always shows the share sheet, even if the user
            // once picked a default app.
            activity.startActivity(Intent.createChooser(send, call.argument<String>("title") ?: "Share"))
            result.success(true)
        } catch (e: ActivityNotFoundException) {
            result.error("NO_APP", "No app can share text", e.message)
        }
    }

    companion object {
        /** Must be exactly the same string as in lib/services/share_service.dart. */
        const val NAME = "com.suwasghale.voiceledger/share"
    }
}
