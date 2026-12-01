package com.fastflow.transfer

import android.app.Activity
import android.bluetooth.BluetoothAdapter
import android.content.Context
import android.content.Intent
import android.net.wifi.WifiManager
import android.os.Build
import android.provider.Settings
import com.google.android.gms.common.api.ResolvableApiException
import com.google.android.gms.location.LocationRequest
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.LocationSettingsRequest
import com.google.android.gms.location.Priority
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private lateinit var nativeBridge: FastFlowNativeBridge
    private lateinit var nearby: FastFlowNearby
    private var pendingRadioResult: MethodChannel.Result? = null

    private companion object {
        const val REQUEST_ENABLE_BLUETOOTH = 0xF20A
        const val REQUEST_ENABLE_LOCATION = 0xF20B
        const val REQUEST_WIFI_PANEL = 0xF20C
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        nativeBridge = FastFlowNativeBridge(this).also { it.register(flutterEngine) }
        nearby = FastFlowNearby(this).also { it.register(flutterEngine) }

        // "Run in background": same as pressing Home, the transfer keeps going.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.fastflow.transfer/app")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "moveToBackground" -> result.success(moveTaskToBack(true))
                    "isWifiEnabled" -> result.success(isWifiEnabled())
                    "openSettings" -> result.success(openSettings(call.arguments as? String))
                    "enableRadio" -> enableRadio(call.arguments as? String, result)
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * Asks Android to switch "wifi", "location" or "bluetooth" on and answers
     * true when it is on afterwards. Android does not let apps flip these
     * silently: Bluetooth and Location show a one-tap system confirmation, and
     * Wi-Fi shows a small panel with the Wi-Fi switch (Android 10+).
     */
    private fun enableRadio(page: String?, result: MethodChannel.Result) {
        if (pendingRadioResult != null) {
            result.success(false)
            return
        }
        pendingRadioResult = result
        when (page) {
            "bluetooth" ->
                startForRadioResult(Intent(BluetoothAdapter.ACTION_REQUEST_ENABLE), REQUEST_ENABLE_BLUETOOTH)
            "wifi" -> {
                val action =
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) Settings.Panel.ACTION_INTERNET_CONNECTIVITY
                    else Settings.ACTION_WIFI_SETTINGS
                startForRadioResult(Intent(action), REQUEST_WIFI_PANEL)
            }
            "location" -> requestLocationOn()
            else -> finishRadio(false)
        }
    }

    private fun startForRadioResult(intent: Intent, requestCode: Int) {
        try {
            startActivityForResult(intent, requestCode)
        } catch (_: Exception) {
            finishRadio(false)
        }
    }

    /** Shows Google's "turn on device location" dialog (one tap, like Maps). */
    private fun requestLocationOn() {
        val request = LocationRequest.Builder(Priority.PRIORITY_LOW_POWER, 60_000L).build()
        val settings = LocationSettingsRequest.Builder()
            .addLocationRequest(request)
            .setAlwaysShow(true)
            .build()
        LocationServices.getSettingsClient(this)
            .checkLocationSettings(settings)
            .addOnSuccessListener { finishRadio(true) }
            .addOnFailureListener { error ->
                if (error is ResolvableApiException) {
                    try {
                        error.startResolutionForResult(this, REQUEST_ENABLE_LOCATION)
                    } catch (_: Exception) {
                        finishRadio(false)
                    }
                } else {
                    openSettings("location")
                    finishRadio(false)
                }
            }
    }

    private fun finishRadio(enabled: Boolean) {
        val result = pendingRadioResult
        pendingRadioResult = null
        if (result != null) runCatching { result.success(enabled) }
    }

    /** Opens the Android settings page for "wifi", "location" or "bluetooth". */
    private fun openSettings(page: String?): Boolean {
        val action = when (page) {
            "wifi" -> Settings.ACTION_WIFI_SETTINGS
            "location" -> Settings.ACTION_LOCATION_SOURCE_SETTINGS
            "bluetooth" -> Settings.ACTION_BLUETOOTH_SETTINGS
            else -> return false
        }
        return try {
            startActivity(Intent(action))
            true
        } catch (_: Exception) {
            false
        }
    }

    /** True when Wi-Fi is on, or when Android does not let us know. */
    private fun isWifiEnabled(): Boolean =
        try {
            val wifi = applicationContext.getSystemService(Context.WIFI_SERVICE) as? WifiManager
            wifi?.isWifiEnabled ?: true
        } catch (_: Exception) {
            true
        }

    @Deprecated("Deprecated Android result callback retained for the system document picker.")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        when (requestCode) {
            REQUEST_ENABLE_BLUETOOTH, REQUEST_ENABLE_LOCATION ->
                finishRadio(resultCode == Activity.RESULT_OK)
            REQUEST_WIFI_PANEL -> finishRadio(isWifiEnabled())
            else ->
                if (::nativeBridge.isInitialized) {
                    nativeBridge.onActivityResult(requestCode, resultCode, data)
                }
        }
    }

    override fun onDestroy() {
        finishRadio(false)
        if (::nativeBridge.isInitialized) nativeBridge.dispose()
        if (::nearby.isInitialized) nearby.dispose()
        super.onDestroy()
    }
}
