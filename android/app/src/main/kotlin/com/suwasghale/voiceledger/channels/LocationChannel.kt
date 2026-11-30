package com.suwasghale.voiceledger.channels

import android.Manifest
import android.app.Activity
import android.location.Location
import android.location.LocationListener
import android.location.LocationManager
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * "Where am I?" for saving an expense's location, using Android's own
 * LocationManager (GPS and network), so no Google Play services library
 * or `geolocator` package is needed.
 *
 * getCurrent answers with {lat, lng, accuracy} or null:
 * 1. a recent fix (less than 2 minutes old) is returned straight away;
 * 2. otherwise we ask the providers for ONE new fix and stop listening as
 *    soon as it arrives;
 * 3. after [timeoutMs] we give up and return the last known fix (or null),
 *    so saving an expense is never blocked by a slow GPS.
 *
 * Reference: https://developer.android.com/reference/android/location/LocationManager
 */
class LocationChannel(
    private val activity: Activity,
    private val permissions: PermissionHelper,
) : MethodChannel.MethodCallHandler {

    private val locationPermissions = arrayOf(
        Manifest.permission.ACCESS_FINE_LOCATION,
        Manifest.permission.ACCESS_COARSE_LOCATION,
    )

    /** Connects the channel. Called from MainActivity. */
    fun register(messenger: BinaryMessenger) {
        MethodChannel(messenger, NAME).setMethodCallHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "hasPermission" -> result.success(hasPermission())
            "requestPermission" -> permissions.requestAny(locationPermissions) { result.success(it) }
            "getCurrent" -> getCurrent(call.argument<Int>("timeoutMs") ?: 8000, result)
            else -> result.notImplemented()
        }
    }

    private fun hasPermission() = locationPermissions.any { permissions.isGranted(it) }

    private fun toMap(l: Location) = mapOf(
        "lat" to l.latitude,
        "lng" to l.longitude,
        "accuracy" to l.accuracy.toDouble(),
    )

    private fun getCurrent(timeoutMs: Int, result: MethodChannel.Result) {
        if (!hasPermission()) {
            result.success(null)
            return
        }
        val manager = activity.getSystemService(LocationManager::class.java)
        val providers = listOf(LocationManager.NETWORK_PROVIDER, LocationManager.GPS_PROVIDER)
            .filter { manager.isProviderEnabled(it) }
        if (providers.isEmpty()) {
            result.success(null) // location is switched off on the phone
            return
        }
        try {
            val lastKnown = providers.mapNotNull { manager.getLastKnownLocation(it) }
                .maxByOrNull { it.time }
            if (lastKnown != null && System.currentTimeMillis() - lastKnown.time < 2 * 60_000) {
                result.success(toMap(lastKnown))
                return
            }

            val handler = Handler(Looper.getMainLooper())
            var answered = false
            val listener = object : LocationListener {
                override fun onLocationChanged(location: Location) {
                    if (answered) return
                    answered = true
                    manager.removeUpdates(this)
                    handler.removeCallbacksAndMessages(null)
                    result.success(toMap(location))
                }

                // On Android 8–10 these are NOT default methods yet, so they
                // must exist or the app crashes on the test phone (API 26).
                @Deprecated("Deprecated in Java")
                override fun onStatusChanged(provider: String?, status: Int, extras: Bundle?) {}
                override fun onProviderEnabled(provider: String) {}
                override fun onProviderDisabled(provider: String) {}
            }
            providers.forEach {
                manager.requestLocationUpdates(it, 0L, 0f, listener, Looper.getMainLooper())
            }
            handler.postDelayed({
                if (!answered) {
                    answered = true
                    manager.removeUpdates(listener)
                    result.success(lastKnown?.let(::toMap))
                }
            }, timeoutMs.toLong())
        } catch (e: SecurityException) {
            result.success(null) // permission was taken away meanwhile
        }
    }

    companion object {
        /** Must match lib/services/location_service.dart. */
        const val NAME = "com.suwasghale.voiceledger/location"
    }
}
