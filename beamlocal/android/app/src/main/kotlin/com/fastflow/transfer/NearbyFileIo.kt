package com.fastflow.transfer

import android.content.Context
import android.net.Uri
import android.os.Handler
import android.os.ParcelFileDescriptor
import com.google.android.gms.nearby.connection.Payload
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileNotFoundException
import java.io.FileOutputStream
import java.io.IOException
import java.security.MessageDigest
import java.util.concurrent.ExecutorService

/**
 * Handles Nearby file I/O off the UI thread: opening path/content:// sources,
 * computing SHA-256 digests, copying received staging payloads, and cleanup.
 */
internal class NearbyFileIo(
    private val context: Context,
    private val io: ExecutorService,
    private val mainHandler: Handler,
) {
    companion object {
        const val BUFFER_SIZE = 256 * 1024
    }

    /** Opens a file given as a plain path or as a content:// address. */
    fun openSource(source: String): ParcelFileDescriptor {
        return if (source.startsWith("content://")) {
            context.contentResolver.openFileDescriptor(Uri.parse(source), "r")
                ?: throw FileNotFoundException("Cannot open the file.")
        } else {
            ParcelFileDescriptor.open(File(source), ParcelFileDescriptor.MODE_READ_ONLY)
        }
    }

    /** Reads the whole file once to get its size and SHA-256, away from the UI thread. */
    fun prepareFile(
        source: String,
        isDisposed: () -> Boolean,
        result: MethodChannel.Result,
    ) {
        io.execute {
            try {
                val digest = MessageDigest.getInstance("SHA-256")
                var size = 0L
                ParcelFileDescriptor.AutoCloseInputStream(openSource(source)).use { input ->
                    val buffer = ByteArray(BUFFER_SIZE)
                    while (true) {
                        val read = input.read(buffer)
                        if (read < 0) break
                        digest.update(buffer, 0, read)
                        size += read
                    }
                }
                val reply = mapOf("size" to size, "sha256" to hex(digest.digest()))
                mainHandler.post { if (!isDisposed()) result.success(reply) }
            } catch (error: Exception) {
                mainHandler.post {
                    if (!isDisposed()) {
                        result.error("prepare_failed", error.message ?: "Could not read the file.", null)
                    }
                }
            }
        }
    }

    /**
     * The file arrived in Nearby's own staging area. Copy it once into the
     * app's receive folder as `<payloadId>.part`, computing the SHA-256 on the
     * way, then delete the staging copy. Dart renames the `.part` file after
     * it has compared the SHA-256 with the sender's.
     */
    fun copyReceivedFile(
        pid: Long,
        endpointId: String,
        file: Payload.File,
        onComplete: (Long) -> Unit,
        emit: (Map<String, Any?>) -> Unit,
    ) {
        io.execute {
            try {
                val directory = File(context.filesDir, "received")
                if (!directory.isDirectory && !directory.mkdirs()) {
                    throw IOException("Could not create the receive folder.")
                }
                val target = File(directory, "$pid.part")
                val digest = MessageDigest.getInstance("SHA-256")
                var size = 0L
                ParcelFileDescriptor.AutoCloseInputStream(file.asParcelFileDescriptor()).use { input ->
                    FileOutputStream(target).use { output ->
                        val buffer = ByteArray(BUFFER_SIZE)
                        while (true) {
                            val read = input.read(buffer)
                            if (read < 0) break
                            digest.update(buffer, 0, read)
                            output.write(buffer, 0, read)
                            size += read
                        }
                    }
                }
                deleteStaging(file)
                onComplete(pid)
                emit(
                    mapOf(
                        "type" to "fileReady",
                        "pid" to pid,
                        "id" to endpointId,
                        "path" to target.absolutePath,
                        "sha256" to hex(digest.digest()),
                        "size" to size,
                    ),
                )
            } catch (error: IOException) {
                onComplete(pid)
                File(File(context.filesDir, "received"), "$pid.part").delete()
                val message = error.message ?: ""
                emit(
                    mapOf(
                        "type" to "fileCopyFailed",
                        "pid" to pid,
                        "reason" to if (message.contains("ENOSPC")) "storage" else "io",
                    ),
                )
            }
        }
    }

    fun deleteStaging(file: Payload.File) {
        try {
            val uri = file.asUri()
            if (uri != null) {
                context.contentResolver.delete(uri, null, null)
            } else {
                @Suppress("DEPRECATION")
                file.asJavaFile()?.delete()
            }
        } catch (ignored: Exception) {
            // The copy already succeeded; a leftover staging file is harmless.
        }
    }

    fun hex(bytes: ByteArray?): String =
        bytes?.joinToString("") { "%02x".format(it) } ?: ""
}
