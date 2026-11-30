package com.suwasghale.voiceledger.channels

import android.app.Activity
import android.content.pm.PackageManager

/**
 * Asks Android for "dangerous" permissions at runtime (microphone,
 * location, camera…) and calls back with the answer.
 *
 * Since Android 6, being listed in AndroidManifest.xml is not enough: the
 * user must also tap "Allow" in a system dialog. The answer arrives later in
 * MainActivity.onRequestPermissionsResult(), which forwards it here; we match
 * it to the waiting callback with the request code.
 *
 * Uses the plain Activity API (available from API 23; our minSdk is 26), so
 * no extra AndroidX dependency is needed.
 * Reference: https://developer.android.com/training/permissions/requesting
 */
class PermissionHelper(private val activity: Activity) {
    private var nextRequestCode = 4200
    private val waiting = mutableMapOf<Int, (Boolean) -> Unit>()

    /** True when the user has already allowed [permission]. */
    fun isGranted(permission: String): Boolean =
        activity.checkSelfPermission(permission) == PackageManager.PERMISSION_GRANTED

    /** Shows the system dialog (if needed) and calls [onResult] with the answer. */
    fun request(permission: String, onResult: (Boolean) -> Unit) =
        requestAny(arrayOf(permission), onResult)

    /**
     * Asks for several related permissions in ONE dialog and answers true if
     * at least one was granted. Used for location: Android 12+ lets the user
     * choose "precise" (FINE) or "approximate" (COARSE); either is fine for us.
     */
    fun requestAny(permissions: Array<String>, onResult: (Boolean) -> Unit) {
        if (permissions.any { isGranted(it) }) {
            onResult(true)
            return
        }
        val code = nextRequestCode++
        waiting[code] = onResult
        activity.requestPermissions(permissions, code)
    }

    /** Called from MainActivity; returns true if the result was ours. */
    fun onRequestPermissionsResult(requestCode: Int, grantResults: IntArray): Boolean {
        val callback = waiting.remove(requestCode) ?: return false
        callback(grantResults.any { it == PackageManager.PERMISSION_GRANTED })
        return true
    }
}
