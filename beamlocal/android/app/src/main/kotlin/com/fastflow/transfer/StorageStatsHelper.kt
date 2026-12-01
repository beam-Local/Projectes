package com.fastflow.transfer

import android.os.Environment
import android.os.Handler
import android.os.StatFs
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ExecutorService

/** Computes total and available device storage bytes off the UI thread. */
internal class StorageStatsHelper(
    private val ioExecutor: ExecutorService,
    private val mainHandler: Handler,
) {
    fun getStorageOverview(result: MethodChannel.Result) {
        try {
            ioExecutor.execute {
                try {
                    val stats = StatFs(Environment.getDataDirectory().absolutePath)
                    val total = stats.totalBytes.coerceAtLeast(0L)
                    val available = stats.availableBytes.coerceIn(0L, total)
                    mainHandler.post {
                        runCatching {
                            result.success(
                                mapOf(
                                    "totalBytes" to total,
                                    "availableBytes" to available,
                                ),
                            )
                        }
                    }
                } catch (error: Exception) {
                    mainHandler.post {
                        runCatching {
                            result.error("storage_stats_failed", error.message, null)
                        }
                    }
                }
            }
        } catch (error: Exception) {
            runCatching {
                result.error("storage_stats_failed", error.message, null)
            }
        }
    }
}
