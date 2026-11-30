package com.suwasghale.voiceledger

import com.suwasghale.voiceledger.channels.ShareChannel
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

/**
 * The single Android screen that hosts the whole Flutter app.
 *
 * configureFlutterEngine() runs once when the Flutter engine starts; this
 * is where we connect our own Kotlin code (platform channels) so Dart can
 * call it. More channels are added in later phases (speech, sensors…).
 */
class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        ShareChannel(this).register(messenger)
    }
}
