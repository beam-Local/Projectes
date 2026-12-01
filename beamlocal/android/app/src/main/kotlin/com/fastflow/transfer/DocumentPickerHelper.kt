package com.fastflow.transfer

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.provider.OpenableColumns
import io.flutter.plugin.common.MethodChannel

/** Handles Android system document picking (SAF) and result resolution. */
internal class DocumentPickerHelper(private val activity: Activity) {
    companion object {
        const val REQUEST_CODE = 0xF10E
    }

    private val appContext: Context = activity.applicationContext
    private var pendingDocumentResult: MethodChannel.Result? = null

    fun pickDocuments(result: MethodChannel.Result) {
        if (pendingDocumentResult != null) {
            result.error("picker_busy", "A document picker is already open.", null)
            return
        }
        pendingDocumentResult = result
        try {
            val intent = Intent(Intent.ACTION_OPEN_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = "*/*"
                putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
            }
            @Suppress("DEPRECATION")
            activity.startActivityForResult(intent, REQUEST_CODE)
        } catch (error: Exception) {
            pendingDocumentResult = null
            result.error("document_picker_failed", error.message, null)
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != REQUEST_CODE) return
        val result = pendingDocumentResult ?: return
        pendingDocumentResult = null
        if (resultCode != Activity.RESULT_OK || data == null) {
            result.success(emptyList<Map<String, Any>>())
            return
        }

        val uris = buildList {
            data.clipData?.let { clip ->
                for (index in 0 until clip.itemCount) clip.getItemAt(index).uri?.let(::add)
            }
            if (isEmpty()) data.data?.let(::add)
        }.distinct()
        try {
            val rows = uris.mapNotNull { uri ->
                runCatching {
                    val takeFlags = data.flags and (Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_WRITE_URI_PERMISSION)
                    if (takeFlags and Intent.FLAG_GRANT_READ_URI_PERMISSION != 0) {
                        runCatching { appContext.contentResolver.takePersistableUriPermission(uri, takeFlags) }
                    }
                    var displayName = uri.lastPathSegment ?: "document"
                    var size = 0L
                    appContext.contentResolver.query(uri, null, null, null, null)?.use { cursor ->
                        val nameIndex = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                        val sizeIndex = cursor.getColumnIndex(OpenableColumns.SIZE)
                        if (cursor.moveToFirst()) {
                            if (nameIndex >= 0) displayName = cursor.getString(nameIndex) ?: displayName
                            if (sizeIndex >= 0 && !cursor.isNull(sizeIndex)) size = cursor.getLong(sizeIndex)
                        }
                    }
                    if (size <= 0L) {
                        appContext.contentResolver.openFileDescriptor(uri, "r")?.use { descriptor ->
                            if (descriptor.statSize >= 0L) size = descriptor.statSize
                        }
                    }
                    mapOf<String, Any>(
                        "uri" to uri.toString(),
                        "name" to displayName,
                        "size" to size,
                        "mimeType" to (appContext.contentResolver.getType(uri) ?: "application/octet-stream"),
                    )
                }.getOrNull()
            }
            result.success(rows)
        } catch (error: Exception) {
            result.error("document_query_failed", error.message, null)
        }
    }

    fun cancelPendingOnDispose() {
        runCatching { pendingDocumentResult?.error("bridge_disposed", "The native bridge was disposed.", null) }
        pendingDocumentResult = null
    }
}
