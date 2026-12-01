package com.fastflow.transfer

import android.content.Context
import android.content.pm.ApplicationInfo
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.drawable.Drawable
import android.os.Handler
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.util.Locale
import java.util.concurrent.ExecutorService

/** Queries user-installed non-system APKs and renders their launcher icons. */
internal class InstalledAppsHelper(
    private val appContext: Context,
    private val ioExecutor: ExecutorService,
    private val mainHandler: Handler,
) {
    fun getInstalledApps(result: MethodChannel.Result) {
        ioExecutor.execute {
            try {
                val packageManager = appContext.packageManager
                @Suppress("DEPRECATION")
                val apps = packageManager.getInstalledApplications(PackageManager.GET_META_DATA)
                    .asSequence()
                    .filter { info ->
                        info.packageName != appContext.packageName &&
                            (info.flags and ApplicationInfo.FLAG_SYSTEM) == 0
                    }
                    .mapNotNull { info ->
                        val apkPath = info.sourceDir ?: return@mapNotNull null
                        val apkFile = File(apkPath)
                        if (!apkFile.isFile || !apkFile.canRead()) return@mapNotNull null
                        val splitFiles = info.splitSourceDirs
                            .orEmpty()
                            .asSequence()
                            .distinct()
                            .filter { it != apkPath }
                            .map(::File)
                            .filter { it.isFile && it.canRead() }
                            .toList()
                        val totalApkSize = apkFile.length() + splitFiles.sumOf { it.length() }
                        val iconBytes = runCatching {
                            drawableToPng(packageManager.getApplicationIcon(info))
                        }.getOrNull() ?: ByteArray(0)
                        mapOf<String, Any>(
                            "appName" to (packageManager.getApplicationLabel(info).toString().ifBlank { info.packageName }),
                            "packageName" to info.packageName,
                            "apkPath" to apkPath,
                            "apkSize" to totalApkSize,
                            "splitApkCount" to splitFiles.size,
                            "splitApkPaths" to splitFiles.map { it.absolutePath },
                            "iconBytes" to iconBytes,
                        )
                    }
                    .sortedBy { it["appName"].toString().lowercase(Locale.ROOT) }
                    .toList()
                mainHandler.post { result.success(apps) }
            } catch (error: Exception) {
                mainHandler.post { result.error("installed_apps_failed", error.message, null) }
            }
        }
    }

    private fun drawableToPng(drawable: Drawable): ByteArray {
        val side = 96
        val bitmap = Bitmap.createBitmap(side, side, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        drawable.setBounds(0, 0, side, side)
        drawable.draw(canvas)
        return ByteArrayOutputStream().use { output ->
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, output)
            bitmap.recycle()
            output.toByteArray()
        }
    }
}
