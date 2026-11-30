package com.suwasghale.voiceledger.reminder

import android.Manifest
import android.app.Activity
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import com.suwasghale.voiceledger.MainActivity
import com.suwasghale.voiceledger.R
import com.suwasghale.voiceledger.channels.AppChannel
import com.suwasghale.voiceledger.channels.PermissionHelper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.Calendar

/**
 * Daily "Did you log today's spending?" reminder.
 *
 * - [ReminderScheduler] sets a repeating ALARM with AlarmManager. Android
 *   wakes our [ReminderReceiver] at that time every day, even when the app
 *   is closed.
 * - [ReminderReceiver] shows a NOTIFICATION; tapping it opens the app with
 *   the action "voice", which opens voice capture.
 * - [BootReceiver]: alarms are forgotten when the phone restarts, so we set
 *   it again after boot (the time is saved in Android SharedPreferences).
 *
 * Written by hand instead of `flutter_local_notifications`.
 * References: https://developer.android.com/develop/background-work/services/alarms/schedule
 *             https://developer.android.com/develop/ui/views/notifications/build-notification
 */
object ReminderScheduler {
    private const val PREFS = "voiceledger_reminder"

    private fun alarmIntent(context: Context): PendingIntent = PendingIntent.getBroadcast(
        context,
        0,
        Intent(context, ReminderReceiver::class.java),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )

    /** Next time it is [hour]:[minute] – today if still ahead, else tomorrow. */
    private fun nextTrigger(hour: Int, minute: Int): Long {
        val c = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, hour)
            set(Calendar.MINUTE, minute)
            set(Calendar.SECOND, 0)
            set(Calendar.MILLISECOND, 0)
        }
        if (c.timeInMillis <= System.currentTimeMillis()) c.add(Calendar.DAY_OF_YEAR, 1)
        return c.timeInMillis
    }

    /** Sets (or moves) the daily alarm and remembers the time. */
    fun schedule(context: Context, hour: Int, minute: Int) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .putInt("hour", hour).putInt("minute", minute).apply()
        val alarms = context.getSystemService(AlarmManager::class.java)
        // "Inexact" lets Android group alarms to save battery (may be a few
        // minutes late) and needs no special exact-alarm permission.
        alarms.setInexactRepeating(
            AlarmManager.RTC_WAKEUP,
            nextTrigger(hour, minute),
            AlarmManager.INTERVAL_DAY,
            alarmIntent(context),
        )
    }

    /** Removes the alarm. */
    fun cancel(context: Context) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().clear().apply()
        context.getSystemService(AlarmManager::class.java).cancel(alarmIntent(context))
    }

    /** After a reboot: set the alarm again if one was saved. */
    fun restore(context: Context) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        if (!prefs.contains("hour")) return
        schedule(context, prefs.getInt("hour", 20), prefs.getInt("minute", 0))
    }
}

/** Receives the alarm and shows the notification. */
class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) = show(context)

    companion object {
        private const val CHANNEL_ID = "daily_reminder"
        private const val NOTIFICATION_ID = 1001

        /** Builds and shows the reminder notification. */
        fun show(context: Context) {
            if (Build.VERSION.SDK_INT >= 33 &&
                context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
                PackageManager.PERMISSION_GRANTED
            ) {
                return // user said no to notifications
            }
            val manager = context.getSystemService(NotificationManager::class.java)
            // Android 8+ needs a channel; users can tune it in system settings.
            manager.createNotificationChannel(
                NotificationChannel(CHANNEL_ID, "Daily reminder", NotificationManager.IMPORTANCE_DEFAULT)
                    .apply { description = "A daily nudge to log your spending" },
            )
            val open = PendingIntent.getActivity(
                context,
                1,
                Intent(context, MainActivity::class.java)
                    .putExtra(AppChannel.EXTRA_ACTION, "voice")
                    .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP),
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            val notification = Notification.Builder(context, CHANNEL_ID)
                .setSmallIcon(R.drawable.ic_stat_mic)
                .setContentTitle("Did you log today's spending?")
                .setContentText("Tap and say it – it takes two seconds.")
                .setContentIntent(open)
                .setAutoCancel(true)
                .build()
            manager.notify(NOTIFICATION_ID, notification)
        }
    }
}

/** Puts the alarm back after the phone restarts. */
class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == Intent.ACTION_BOOT_COMPLETED) ReminderScheduler.restore(context)
    }
}

/** MethodChannel for Dart: requestPermission, schedule, cancel, showNow. */
class ReminderChannel(
    private val activity: Activity,
    private val permissions: PermissionHelper,
) : MethodChannel.MethodCallHandler {

    /** Connects the channel. Called from MainActivity. */
    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, NAME).setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            // Notifications need a runtime permission only on Android 13+.
            "requestPermission" ->
                if (Build.VERSION.SDK_INT >= 33) {
                    permissions.request(Manifest.permission.POST_NOTIFICATIONS) { result.success(it) }
                } else {
                    result.success(true)
                }
            "schedule" -> {
                ReminderScheduler.schedule(
                    activity,
                    call.argument<Int>("hour") ?: 20,
                    call.argument<Int>("minute") ?: 0,
                )
                result.success(null)
            }
            "cancel" -> {
                ReminderScheduler.cancel(activity)
                result.success(null)
            }
            "showNow" -> { // "Send a test reminder" in Settings
                ReminderReceiver.show(activity)
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    companion object {
        /** Must match lib/services/reminder_service.dart. */
        const val NAME = "com.suwasghale.voiceledger/reminder"
    }
}
