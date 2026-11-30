package com.suwasghale.voiceledger.channels

import android.content.Context
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel

/**
 * Streams the phone's ACCELEROMETER to Dart through an EventChannel.
 *
 * The sensor only runs while Dart is listening: onListen() registers it,
 * onCancel() unregisters it, so it costs no battery when shake-to-log is off
 * or the app is in the background.
 *
 * Each event is a list [x, y, z, timeMs]: acceleration in m/s² on the three
 * axes (gravity included, so a phone lying still shows about 9.8 on one
 * axis) and the sensor time in milliseconds. The shake *logic* lives in
 * Dart (lib/utils/shake_detector.dart) where it is easy to unit-test.
 *
 * Written by hand instead of using the `sensors_plus` package.
 * Reference: https://developer.android.com/develop/sensors-and-location/sensors/sensors_motion
 */
class AccelerometerChannel(context: Context) : EventChannel.StreamHandler, SensorEventListener {
    private val sensors = context.getSystemService(Context.SENSOR_SERVICE) as SensorManager
    private val accelerometer: Sensor? = sensors.getDefaultSensor(Sensor.TYPE_ACCELEROMETER)
    private var sink: EventChannel.EventSink? = null

    /** Connects the channel. Called from MainActivity. */
    fun register(messenger: BinaryMessenger) {
        EventChannel(messenger, NAME).setStreamHandler(this)
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) {
        val sensor = accelerometer
        if (sensor == null) {
            events.error("NO_SENSOR", "This device has no accelerometer", null)
            return
        }
        sink = events
        // SENSOR_DELAY_GAME ≈ 50 readings per second: fast enough to see a
        // shake, slow enough to be cheap.
        sensors.registerListener(this, sensor, SensorManager.SENSOR_DELAY_GAME)
    }

    override fun onCancel(arguments: Any?) = stop()

    /** Stops the sensor (also called when the app closes). */
    fun stop() {
        sensors.unregisterListener(this)
        sink = null
    }

    override fun onSensorChanged(event: SensorEvent) {
        sink?.success(
            listOf(
                event.values[0].toDouble(),
                event.values[1].toDouble(),
                event.values[2].toDouble(),
                event.timestamp / 1_000_000, // nanoseconds → milliseconds
            ),
        )
    }

    override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}

    companion object {
        /** Must match lib/services/accelerometer_service.dart. */
        const val NAME = "com.suwasghale.voiceledger/accelerometer"
    }
}
