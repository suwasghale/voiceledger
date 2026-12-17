package com.suwasghale.voiceledger.channels

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.provider.Settings
import android.speech.RecognitionListener
import android.speech.RecognizerIntent
import android.speech.SpeechRecognizer
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Speech-to-text with Android's built-in SpeechRecognizer, exposed to Dart
 * through TWO platform channels:
 *
 * - a **MethodChannel** ([METHODS]) for commands that get one answer:
 *   isAvailable, hasPermission, requestPermission, start, stop, cancel,
 *   openAppSettings;
 * - an **EventChannel** ([EVENTS]) for the *stream* of things that happen
 *   while the user speaks: ready, level (loudness), partial text, final text,
 *   error. Dart listens to it like any other Stream.
 *
 * Each event is a Map such as {"type": "partial", "text": "paid 850 for"},
 * which Flutter converts to a Dart Map automatically.
 *
 * Written by hand instead of using the `speech_to_text` package.
 * References:
 * https://developer.android.com/reference/android/speech/SpeechRecognizer
 * https://docs.flutter.dev/platform-integration/platform-channels
 */
class SpeechChannel(
    private val activity: Activity,
    private val permissions: PermissionHelper,
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler, RecognitionListener {

    private var recognizer: SpeechRecognizer? = null
    private var events: EventChannel.EventSink? = null

    /** Connects both channels. Called from MainActivity. */
    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, METHODS).setMethodCallHandler(this)
        EventChannel(messenger, EVENTS).setStreamHandler(this)
    }

    // ---------------------------------------------- EventChannel.StreamHandler

    /** Dart started listening to the event stream. */
    override fun onListen(arguments: Any?, sink: EventChannel.EventSink) {
        events = sink
    }

    /** Dart stopped listening. */
    override fun onCancel(arguments: Any?) {
        events = null
    }

    // ---------------------------------------------------------- MethodChannel

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isAvailable" -> result.success(SpeechRecognizer.isRecognitionAvailable(activity))
            "hasPermission" -> result.success(permissions.isGranted(Manifest.permission.RECORD_AUDIO))
            "requestPermission" ->
                permissions.request(Manifest.permission.RECORD_AUDIO) { granted -> result.success(granted) }
            "start" -> start(call.argument<String>("locale") ?: "en-IN", result)
            "stop" -> {
                recognizer?.stopListening() // finish now and deliver final results
                result.success(null)
            }
            "cancel" -> {
                destroy()
                result.success(null)
            }
            "openAppSettings" -> {
                // Opens this app's page in Android Settings, where a
                // permanently denied permission can be switched on again.
                activity.startActivity(
                    Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                        .setData(Uri.fromParts("package", activity.packageName, null)),
                )
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    private fun start(locale: String, result: MethodChannel.Result) {
        if (!permissions.isGranted(Manifest.permission.RECORD_AUDIO)) {
            result.error("PERMISSION_DENIED", "Microphone permission is required", null)
            return
        }
        destroy() // never run two recognizers at once
        val r = SpeechRecognizer.createSpeechRecognizer(activity)
        r.setRecognitionListener(this)
        recognizer = r

        val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
            putExtra(RecognizerIntent.EXTRA_LANGUAGE_MODEL, RecognizerIntent.LANGUAGE_MODEL_FREE_FORM)
            putExtra(RecognizerIntent.EXTRA_LANGUAGE, locale)
            putExtra(RecognizerIntent.EXTRA_PARTIAL_RESULTS, true) // live text while speaking
            putExtra(RecognizerIntent.EXTRA_MAX_RESULTS, 1)
            putExtra(RecognizerIntent.EXTRA_CALLING_PACKAGE, activity.packageName)
        }
        r.startListening(intent)
        result.success(null)
    }

    /** Frees the recognizer (microphone). Also called when the app closes. */
    fun destroy() {
        recognizer?.destroy()
        recognizer = null
    }

    private fun send(type: String, extra: Map<String, Any?> = emptyMap()) {
        events?.success(mapOf("type" to type) + extra)
    }

    private fun bestText(bundle: Bundle?): String? =
        bundle?.getStringArrayList(SpeechRecognizer.RESULTS_RECOGNITION)?.firstOrNull()

    // ----------------------------------------------------- RecognitionListener
    // Android calls these on the main thread while the user speaks.

    override fun onReadyForSpeech(params: Bundle?) = send("ready")

    override fun onBeginningOfSpeech() = send("begin")

    /** Loudness in dB (about -2 … 10), used to animate the mic button. */
    override fun onRmsChanged(rmsdB: Float) = send("level", mapOf("rms" to rmsdB.toDouble()))

    override fun onBufferReceived(buffer: ByteArray?) {}

    override fun onEndOfSpeech() = send("speechEnd")

    override fun onPartialResults(partialResults: Bundle?) {
        val text = bestText(partialResults)
        if (!text.isNullOrBlank()) send("partial", mapOf("text" to text))
    }

    override fun onResults(results: Bundle?) {
        send("final", mapOf("text" to (bestText(results) ?: "")))
        destroy()
    }

    override fun onError(error: Int) {
        send("error", mapOf("code" to errorCode(error)))
        destroy()
    }

    override fun onEvent(eventType: Int, params: Bundle?) {}

    /** Turns Android's number codes into readable names for Dart. */
    private fun errorCode(error: Int): String = when (error) {
        SpeechRecognizer.ERROR_LANGUAGE_NOT_SUPPORTED, SpeechRecognizer.ERROR_LANGUAGE_UNAVAILABLE -> "language"
        SpeechRecognizer.ERROR_NO_MATCH -> "no_match"
        SpeechRecognizer.ERROR_SPEECH_TIMEOUT -> "speech_timeout"
        SpeechRecognizer.ERROR_NETWORK, SpeechRecognizer.ERROR_NETWORK_TIMEOUT -> "network"
        SpeechRecognizer.ERROR_AUDIO -> "audio"
        SpeechRecognizer.ERROR_INSUFFICIENT_PERMISSIONS -> "permissions"
        SpeechRecognizer.ERROR_RECOGNIZER_BUSY -> "busy"
        SpeechRecognizer.ERROR_SERVER -> "server"
        SpeechRecognizer.ERROR_CLIENT -> "client"
        else -> "unknown_$error"
    }

    companion object {
        /** Must match the names in lib/services/speech_service.dart. */
        const val METHODS = "com.suwasghale.voiceledger/speech"
        const val EVENTS = "com.suwasghale.voiceledger/speech/events"
    }
}
