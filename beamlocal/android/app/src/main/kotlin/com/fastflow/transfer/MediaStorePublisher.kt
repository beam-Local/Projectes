package com.fastflow.transfer

import android.content.ContentValues
import android.content.Context
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.provider.MediaStore
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileNotFoundException
import java.security.MessageDigest
import java.util.Locale
import java.util.concurrent.ExecutorService

/** Publishes verified received files to Android MediaStore public collections. */
internal class MediaStorePublisher(
    private val appContext: Context,
    private val ioExecutor: ExecutorService,
    private val mainHandler: Handler,
) {
    fun indexReceivedMediaFile(call: MethodCall, result: MethodChannel.Result) {
        val path = call.argument<String>("path")
        val expectedSha256 = call.argument<String>("sha256")
        val publishedName = call.argument<String>("fileName")
        if (path.isNullOrBlank() ||
            expectedSha256?.matches(Regex("^[0-9a-f]{64}$")) != true ||
            publishedName.isNullOrBlank() ||
            publishedName.length > 255 ||
            publishedName == "." || publishedName == ".." ||
            publishedName.contains('/') ||
            publishedName.contains('\\') ||
            publishedName.contains('\u0000')) {
            result.error("invalid_arguments", "A verified received file is required.", null)
            return
        }
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) {
            result.error("public_storage_unsupported", "This Android version cannot safely publish received files.", null)
            return
        }
        try {
            val file = File(path).canonicalFile
            val receiveRoot = File(appContext.filesDir, "received").canonicalFile
            if (!file.isFile || !file.path.startsWith(receiveRoot.path + File.separator)) {
                result.error("invalid_media_file", "The verified received file is unavailable.", null)
                return
            }
            val extension = publishedName.substringAfterLast('.', "").lowercase(Locale.ROOT)
            val media = when (extension) {
                "jpg", "jpeg" -> Triple(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, "image/jpeg", "Pictures/BeamLocal")
                "png" -> Triple(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, "image/png", "Pictures/BeamLocal")
                "webp" -> Triple(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, "image/webp", "Pictures/BeamLocal")
                "heic" -> Triple(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, "image/heic", "Pictures/BeamLocal")
                "heif" -> Triple(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, "image/heif", "Pictures/BeamLocal")
                "gif" -> Triple(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, "image/gif", "Pictures/BeamLocal")
                "bmp" -> Triple(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, "image/bmp", "Pictures/BeamLocal")
                "mp4" -> Triple(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, "video/mp4", "Movies/BeamLocal")
                "mov" -> Triple(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, "video/quicktime", "Movies/BeamLocal")
                "mkv" -> Triple(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, "video/x-matroska", "Movies/BeamLocal")
                "webm" -> Triple(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, "video/webm", "Movies/BeamLocal")
                "avi" -> Triple(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, "video/x-msvideo", "Movies/BeamLocal")
                "3gp" -> Triple(MediaStore.Video.Media.EXTERNAL_CONTENT_URI, "video/3gpp", "Movies/BeamLocal")
                "mp3" -> Triple(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, "audio/mpeg", "Music/BeamLocal")
                "m4a" -> Triple(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, "audio/mp4", "Music/BeamLocal")
                "wav" -> Triple(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, "audio/wav", "Music/BeamLocal")
                "aac" -> Triple(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, "audio/aac", "Music/BeamLocal")
                "ogg" -> Triple(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, "audio/ogg", "Music/BeamLocal")
                "opus" -> Triple(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, "audio/opus", "Music/BeamLocal")
                "flac" -> Triple(MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, "audio/flac", "Music/BeamLocal")
                else -> Triple(MediaStore.Downloads.EXTERNAL_CONTENT_URI,
                    if (extension == "apk") "application/vnd.android.package-archive" else "application/octet-stream",
                    "Download/BeamLocal")
            }
            ioExecutor.execute {
                var mediaUri: Uri? = null
                try {
                    val relativePath = media.third.trimEnd('/') + "/"
                    val existing = appContext.contentResolver.query(
                        media.first,
                        arrayOf(MediaStore.MediaColumns._ID),
                        "${MediaStore.MediaColumns.RELATIVE_PATH}=? AND ${MediaStore.MediaColumns.DISPLAY_NAME}=?",
                        arrayOf(relativePath, publishedName),
                        null,
                    )
                    existing?.use { cursor ->
                        val idColumn = cursor.getColumnIndexOrThrow(MediaStore.MediaColumns._ID)
                        while (cursor.moveToNext()) {
                            val existingUri = Uri.withAppendedPath(media.first, cursor.getLong(idColumn).toString())
                            if (sha256OfMediaUri(existingUri) == expectedSha256) {
                                runCatching { file.delete() }
                                mainHandler.post { runCatching { result.success(existingUri.toString()) } }
                                return@execute
                            }
                        }
                    }
                    val values = ContentValues().apply {
                        put(MediaStore.MediaColumns.DISPLAY_NAME, publishedName)
                        put(MediaStore.MediaColumns.MIME_TYPE, media.second)
                        put(MediaStore.MediaColumns.RELATIVE_PATH, relativePath)
                        put(MediaStore.MediaColumns.IS_PENDING, 1)
                    }
                    val insertedUri = appContext.contentResolver.insert(media.first, values)
                        ?: throw IllegalStateException("MediaStore did not create a destination.")
                    mediaUri = insertedUri
                    val output = appContext.contentResolver.openOutputStream(insertedUri, "w")
                        ?: throw FileNotFoundException("MediaStore destination could not be opened.")
                    val copiedDigest = MessageDigest.getInstance("SHA-256")
                    file.inputStream().buffered().use { input ->
                        output.buffered().use { sink ->
                            val buffer = ByteArray(64 * 1024)
                            while (true) {
                                val count = input.read(buffer)
                                if (count < 0) break
                                copiedDigest.update(buffer, 0, count)
                                sink.write(buffer, 0, count)
                            }
                            sink.flush()
                        }
                    }
                    val actualSha256 = copiedDigest.digest().joinToString("") {
                        "%02x".format(Locale.ROOT, it.toInt() and 0xff)
                    }
                    if (actualSha256 != expectedSha256) {
                        throw SecurityException("Published file digest does not match the verified transfer.")
                    }
                    val published = ContentValues().apply {
                        put(MediaStore.MediaColumns.IS_PENDING, 0)
                    }
                    if (appContext.contentResolver.update(insertedUri, published, null, null) != 1) {
                        throw IllegalStateException("MediaStore did not commit the received file.")
                    }
                    runCatching { file.delete() }
                    mainHandler.post { runCatching { result.success(insertedUri.toString()) } }
                } catch (error: Exception) {
                    mediaUri?.let { runCatching { appContext.contentResolver.delete(it, null, null) } }
                    mainHandler.post {
                        runCatching { result.error("media_publish_failed", "The verified file could not be committed to shared storage.", null) }
                    }
                }
            }
        } catch (error: Exception) {
            runCatching {
                result.error(
                    "media_publish_failed",
                    "The verified file could not be prepared for shared storage.",
                    null,
                )
            }
        }
    }

    private fun sha256OfMediaUri(uri: Uri): String? {
        return try {
            val digest = MessageDigest.getInstance("SHA-256")
            val input = appContext.contentResolver.openInputStream(uri) ?: return null
            input.buffered().use { source ->
                val buffer = ByteArray(64 * 1024)
                while (true) {
                    val count = source.read(buffer)
                    if (count < 0) break
                    digest.update(buffer, 0, count)
                }
            }
            digest.digest().joinToString("") {
                "%02x".format(Locale.ROOT, it.toInt() and 0xff)
            }
        } catch (_: Exception) {
            null
        }
    }
}
