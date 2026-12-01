package com.fastflow.transfer

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.MediaStore
import android.webkit.MimeTypeMap
import androidx.core.content.FileProvider
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileNotFoundException
import java.util.Locale

/** Opens received files via validated MediaStore content:// URIs or FileProvider. */
internal class LocalFileOpener(private val appContext: Context) {
    fun openLocalFile(
        path: String?,
        chooserTitle: String?,
        result: MethodChannel.Result,
    ) {
        if (path.isNullOrBlank()) {
            result.error("invalid_arguments", "path is required.", null)
            return
        }
        val title = chooserTitle?.takeIf { it.isNotBlank() } ?: "Open received file"
        try {
            val parsed = Uri.parse(path)
            if (parsed.scheme == "content") {
                if (parsed.authority != MediaStore.AUTHORITY) {
                    result.error("invalid_file", "Only received BeamLocal files can be opened.", null)
                    return
                }
                val descriptor = appContext.contentResolver.openFileDescriptor(parsed, "r")
                    ?: throw FileNotFoundException("The received file is no longer available.")
                descriptor.close()
                val mime = appContext.contentResolver.getType(parsed) ?: "application/octet-stream"
                launchViewer(parsed, mime, title)
                result.success(true)
                return
            }

            val file = File(path).canonicalFile
            val receivedDirectory = File(appContext.filesDir, "received").canonicalFile
            if (!file.isFile || !file.path.startsWith(receivedDirectory.path + File.separator)) {
                result.error("invalid_file", "Only received BeamLocal files can be opened.", null)
                return
            }
            val uri = FileProvider.getUriForFile(
                appContext,
                "${appContext.packageName}.fastflow.fileprovider",
                file,
            )
            val mime = MimeTypeMap.getSingleton()
                .getMimeTypeFromExtension(file.extension.lowercase(Locale.ROOT)) ?: "application/octet-stream"
            launchViewer(uri, mime, title)
            result.success(true)
        } catch (error: Exception) {
            result.error("open_file_failed", error.message, null)
        }
    }

    private fun launchViewer(uri: Uri, mime: String, chooserTitle: String) {
        val intent = Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, mime)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        appContext.startActivity(
            Intent.createChooser(intent, chooserTitle).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
        )
    }
}
