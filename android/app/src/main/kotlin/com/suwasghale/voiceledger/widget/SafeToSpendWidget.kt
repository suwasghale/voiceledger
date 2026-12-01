package com.suwasghale.voiceledger.widget

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.view.View
import android.widget.RemoteViews
import com.suwasghale.voiceledger.MainActivity
import com.suwasghale.voiceledger.R
import com.suwasghale.voiceledger.channels.AppChannel
import java.time.LocalDate

/**
 * The "Safe to spend today" home-screen widget.
 *
 * A widget is drawn by the *launcher* (another app), so we describe it with
 * [RemoteViews] instead of Flutter widgets. The numbers come from Dart
 * through [WidgetChannel] and are saved in SharedPreferences, so the
 * widget still shows them when VoiceLedger is closed.
 *
 * https://developer.android.com/develop/ui/views/appwidgets/overview
 */
class SafeToSpendWidget : AppWidgetProvider() {

    /** Android asks for a fresh look: when added, and every 30 minutes. */
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        val views = render(context)
        for (id in ids) manager.updateAppWidget(id, views)
    }

    companion object {
        private const val PREFS = "voiceledger_widget"

        /** Saves what Dart sent and redraws every VoiceLedger widget. */
        fun save(context: Context, data: Map<String, Any?>) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
                .putString("title", data["title"] as? String)
                .putString("amount", data["amount"] as? String)
                .putString("subtitle", data["subtitle"] as? String)
                .putInt("progress", (data["progress"] as? Number)?.toInt() ?: 0)
                .putString("level", data["level"] as? String)
                .putString("day", data["day"] as? String)
                .apply()
            refreshAll(context)
        }

        /** Number of VoiceLedger widgets on the home screen. */
        fun count(context: Context): Int = AppWidgetManager.getInstance(context)
            .getAppWidgetIds(ComponentName(context, SafeToSpendWidget::class.java)).size

        /** Redraws all our widgets with the saved values. */
        fun refreshAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, SafeToSpendWidget::class.java))
            if (ids.isNotEmpty()) manager.updateAppWidget(ids, render(context))
        }

        /** Builds the widget's views from the saved values. */
        fun render(context: Context): RemoteViews {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val views = RemoteViews(context.packageName, R.layout.widget_safe_to_spend)
            val amount = prefs.getString("amount", null)

            if (amount == null) {
                // The app has not sent anything yet.
                views.setTextViewText(R.id.widget_title, "VoiceLedger")
                views.setTextViewText(R.id.widget_amount, "—")
                views.setTextViewText(R.id.widget_subtitle, "Open the app once to show your budget")
                views.setViewVisibility(R.id.widget_progress, View.GONE)
            } else {
                views.setTextViewText(R.id.widget_title, prefs.getString("title", ""))
                views.setTextViewText(R.id.widget_amount, amount)
                // "Safe to spend" changes every day: never show an old
                // number as if it were today's.
                val fresh = prefs.getString("day", null) == LocalDate.now().toString()
                views.setTextViewText(
                    R.id.widget_subtitle,
                    if (fresh) prefs.getString("subtitle", "") else "From an earlier day – tap to update",
                )
                val level = prefs.getString("level", "ok")
                views.setViewVisibility(
                    R.id.widget_progress,
                    if (level == "none") View.GONE else View.VISIBLE,
                )
                views.setProgressBar(R.id.widget_progress, 100, prefs.getInt("progress", 0), false)
                val colour = when (level) {
                    "over" -> R.color.widget_over
                    "warning" -> R.color.widget_warning
                    "none" -> R.color.widget_text
                    else -> R.color.widget_ok
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    // Android 12+: pass the colour *resource*, so the launcher
                    // picks the light or dark version itself when the phone
                    // switches theme.
                    views.setColorStateList(R.id.widget_amount, "setTextColor", colour)
                } else {
                    views.setTextColor(R.id.widget_amount, context.getColor(colour))
                }
            }

            // Tap the card: open the app. Tap the mic: open voice capture
            // (the same "voice" launch action as the reminder notification).
            views.setOnClickPendingIntent(R.id.widget_root, openApp(context, null, 3))
            views.setOnClickPendingIntent(R.id.widget_mic, openApp(context, "voice", 4))
            return views
        }

        private fun openApp(context: Context, action: String?, requestCode: Int): PendingIntent {
            val intent = Intent(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            if (action != null) intent.putExtra(AppChannel.EXTRA_ACTION, action)
            // A different requestCode per button, or Android would treat the
            // two PendingIntents as one and both buttons would do the same.
            return PendingIntent.getActivity(
                context,
                requestCode,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }
    }
}
