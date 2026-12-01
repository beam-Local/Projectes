package com.fastflow.transfer

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.net.Uri
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileNotFoundException
import java.util.concurrent.Executors

/** Thin Android MethodChannel router for BeamLocal's native platform services. */
class FastFlowNativeBridge(activity: Activity) : MethodChannel.MethodCallHandler {
    companion object {
        const val CHANNEL_NAME = "com.fastflow.transfer/engine"
        const val DOCUMENT_PICK_REQUEST_CODE = DocumentPickerHelper.REQUEST_CODE
    }

    private val appContext: Context = activity.applicationContext
    private val mainHandler = Handler(Looper.getMainLooper())
    private val ioExecutor = Executors.newFixedThreadPool(3)

    private val installedAppsHelper = InstalledAppsHelper(appContext, ioExecutor, mainHandler)
    private val documentPickerHelper = DocumentPickerHelper(activity)
    private val mediaStorePublisher = MediaStorePublisher(appContext, ioExecutor, mainHandler)
    private val storageStatsHelper = StorageStatsHelper(ioExecutor, mainHandler)
    private val localFileOpener = LocalFileOpener(appContext)
    private val splitApkInstaller = SplitApkInstaller(activity, appContext, ioExecutor, mainHandler)

    private var channel: MethodChannel? = null
    @Volatile
    private var disposed = false

    fun register(engine: FlutterEngine) {
        channel = MethodChannel(engine.dartExecutor.binaryMessenger, CHANNEL_NAME).also {
            it.setMethodCallHandler(this)
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (disposed) {
            runCatching { result.error("bridge_disposed", "The native bridge is no longer active.", null) }
            return
        }
        try {
            when (call.method) {
                "openContentUriFd" -> {
                    val value = call.argument<String>("uri")
                    if (value.isNullOrBlank()) {
                        result.error("invalid_arguments", "uri is required.", null)
                    } else {
                        openContentUriFd(value, result)
                    }
                }
                "getInstalledApps" -> installedAppsHelper.getInstalledApps(result)
                "pickDocuments" -> documentPickerHelper.pickDocuments(result)
                "getBatteryPercentage" -> getBatteryPercentage(result)
                "indexReceivedMediaFile" -> mediaStorePublisher.indexReceivedMediaFile(call, result)
                "getStorageOverview" -> storageStatsHelper.getStorageOverview(result)
                "getReceiveDirectory" -> {
                    val directory = File(appContext.filesDir, "received")
                    if (directory.mkdirs() || directory.isDirectory) result.success(directory.absolutePath)
                    else result.error("storage_unavailable", "Could not create the receive directory.", null)
                }
                "openLocalFile" -> localFileOpener.openLocalFile(
                    call.argument<String>("path"),
                    call.argument<String>("chooserTitle"),
                    result,
                )
                "installApkPackage" -> splitApkInstaller.installApkPackage(
                    call.argument<String>("path"),
                    result,
                )
                else -> result.notImplemented()
            }
        } catch (error: SecurityException) {
            result.error("permission_denied", "The requested operation is no longer permitted.", null)
        } catch (error: Exception) {
            result.error("native_operation_failed", "The requested operation could not be completed.", null)
        }
    }

    private fun getBatteryPercentage(result: MethodChannel.Result) {
        try {
            val battery = appContext.registerReceiver(null, IntentFilter(Intent.ACTION_BATTERY_CHANGED))
            val level = battery?.getIntExtra("level", -1) ?: -1
            val scale = battery?.getIntExtra("scale", -1) ?: -1
            if (level < 0 || scale <= 0) {
                result.error("battery_unavailable", "Battery percentage is unavailable.", null)
            } else {
                result.success((level * 100 / scale).coerceIn(0, 100))
            }
        } catch (error: Exception) {
            runCatching { result.error("battery_unavailable", error.message, null) }
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        documentPickerHelper.onActivityResult(requestCode, resultCode, data)
    }

    private fun openContentUriFd(uriString: String, result: MethodChannel.Result) {
        var descriptor: ParcelFileDescriptor? = null
        var detachedFd = -1
        try {
            val uri = Uri.parse(uriString)
            if (uri.scheme != "content") {
                result.error("invalid_uri", "A content:// SAF URI is required.", null)
                return
            }
            descriptor = appContext.contentResolver.openFileDescriptor(uri, "r")
                ?: throw FileNotFoundException("No file descriptor was returned for this URI.")
            detachedFd = descriptor.detachFd()
            result.success(detachedFd)
            detachedFd = -1
        } catch (error: SecurityException) {
            runCatching { result.error("uri_permission_denied", error.message, null) }
        } catch (error: FileNotFoundException) {
            runCatching { result.error("uri_not_found", error.message, null) }
        } catch (error: Exception) {
            runCatching { result.error("uri_open_failed", error.message, null) }
        } finally {
            if (detachedFd >= 0) {
                try {
                    ParcelFileDescriptor.adoptFd(detachedFd).close()
                } catch (_: Exception) {
                    // The framework may already have taken ownership of the descriptor.
                }
            }
            try {
                descriptor?.close()
            } catch (_: Exception) {
                // detachFd transfers ownership; closing the now-detached wrapper is safe.
            }
        }
    }

    fun dispose() {
        disposed = true
        channel?.setMethodCallHandler(null)
        channel = null
        documentPickerHelper.cancelPendingOnDispose()
        splitApkInstaller.dispose()
        // Let a gallery copy that is already running (or queued) finish.
        ioExecutor.shutdown()
    }
}
