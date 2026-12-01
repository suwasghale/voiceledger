package com.suwasghale.voiceledger.widget

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Platform channel between Dart and the home-screen widget.
 *
 * * `update(map)`: Dart sends the finished texts (it already calculates
 *   "Safe to spend today"); we save them and redraw the widget.
 * * `requestPin()`: asks the launcher to add the widget to the home screen
 *   (Android 8+, when the launcher supports it). Returns false when it
 *   cannot, so the app can explain how to add it by hand.
 * * `count()`: how many of our widgets are on the home screen.
 */
class WidgetChannel(private val activity: Activity) : MethodChannel.MethodCallHandler {

    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, NAME).setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "update" -> {
                val data = call.arguments as? Map<*, *>
                if (data == null) {
                    result.error("BAD_ARGS", "Expected a map", null)
                    return
                }
                SafeToSpendWidget.save(activity, data.entries.associate { it.key.toString() to it.value })
                result.success(null)
            }
            "requestPin" -> {
                val manager = activity.getSystemService(AppWidgetManager::class.java)
                if (manager == null || !manager.isRequestPinAppWidgetSupported) {
                    result.success(false)
                } else {
                    // The launcher shows its own "Add to home screen?" dialog.
                    result.success(
                        manager.requestPinAppWidget(
                            ComponentName(activity, SafeToSpendWidget::class.java),
                            null,
                            null,
                        ),
                    )
                }
            }
            "count" -> result.success(SafeToSpendWidget.count(activity))
            else -> result.notImplemented()
        }
    }

    companion object {
        const val NAME = "com.suwasghale.voiceledger/widget"
    }
}
