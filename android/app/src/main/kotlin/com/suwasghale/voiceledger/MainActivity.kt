package com.suwasghale.voiceledger

import android.content.Intent
import com.suwasghale.voiceledger.channels.AccelerometerChannel
import com.suwasghale.voiceledger.channels.AppChannel
import com.suwasghale.voiceledger.channels.LocationChannel
import com.suwasghale.voiceledger.channels.PermissionHelper
import com.suwasghale.voiceledger.channels.ShareChannel
import com.suwasghale.voiceledger.channels.SpeechChannel
import com.suwasghale.voiceledger.reminder.ReminderChannel
import com.suwasghale.voiceledger.widget.WidgetChannel
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

/**
 * The single Android screen that hosts the whole Flutter app.
 *
 * configureFlutterEngine() runs once when the Flutter engine starts; this
 * is where we connect our own Kotlin code (platform channels) so Dart can
 * call it.
 */
class MainActivity : FlutterActivity() {
    private lateinit var permissions: PermissionHelper
    private var speech: SpeechChannel? = null
    private var accelerometer: AccelerometerChannel? = null
    private val ledger = LedgerChannel(this)
    private val app = AppChannel(this)

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        permissions = PermissionHelper(this)
        ShareChannel(this).register(messenger)
        speech = SpeechChannel(this, permissions).also { it.register(messenger) }
        accelerometer = AccelerometerChannel(this).also { it.register(messenger) }
        LocationChannel(this, permissions).register(messenger)
        ReminderChannel(this, permissions).register(messenger)
        WidgetChannel(this).register(messenger)
        ledger.register(messenger)
        app.register(messenger)
        // Was the app started by the reminder notification or the widget's mic?
        app.handleIntent(intent, appRunning = false)
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (!ledger.handle(requestCode, resultCode, data)) super.onActivityResult(requestCode, resultCode, data)
    }

    /** The app was already open and a notification tap brought it back. */
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        app.handleIntent(intent, appRunning = true)
    }

    /** Android delivers the answer of a permission dialog here. */
    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        this.permissions.onRequestPermissionsResult(requestCode, grantResults)
    }

    /** Release the microphone and the sensor when the app is closed. */
    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        speech?.destroy()
        accelerometer?.stop()
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
