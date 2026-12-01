package com.fastflow.transfer

import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageInstaller
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.provider.MediaStore
import android.provider.OpenableColumns
import android.provider.Settings
import androidx.core.content.ContextCompat
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileNotFoundException
import java.io.InputStream
import java.lang.ref.WeakReference
import java.util.Collections
import java.util.Locale
import java.util.UUID
import java.util.concurrent.ExecutorService
import java.util.concurrent.atomic.AtomicBoolean
import java.util.zip.ZipFile
import java.util.zip.ZipInputStream

/**
 * Installs verified received single `.apk` files and split-APK bundle
 * directories via Android's [PackageInstaller.Session].
 */
internal class SplitApkInstaller(
    activity: Activity,
    private val appContext: Context,
    private val ioExecutor: ExecutorService,
    private val mainHandler: Handler,
) {
    private val activityRef = WeakReference(activity)
    private val activeReceivers = Collections.synchronizedSet(mutableSetOf<BroadcastReceiver>())
    @Volatile
    private var disposed = false

    fun installApkPackage(path: String?, result: MethodChannel.Result) {
        if (path.isNullOrBlank()) {
            result.error("invalid_arguments", "path is required.", null)
            return
        }
        val source = validateSource(path)
        if (source == null) {
            result.error("invalid_apk_source", "Only received BeamLocal APK files can be installed.", null)
            return
        }
        if (!appContext.packageManager.canRequestPackageInstalls()) {
            launchUnknownSourcesSettings()
            result.success(mapOf("status" to "permission_required", "message" to null))
            return
        }

        val completed = AtomicBoolean(false)
        ioExecutor.execute {
            if (disposed) {
                finish(result, completed, "cancelled", null)
                return@execute
            }
            var session: PackageInstaller.Session? = null
            var sessionOwned = false
            var registeredReceiver: BroadcastReceiver? = null
            try {
                val incompatibleMessage = findAbiMismatchMessage(source)
                if (incompatibleMessage != null) {
                    finish(result, completed, "incompatible_abi", incompatibleMessage)
                    return@execute
                }

                val installer = appContext.packageManager.packageInstaller
                val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
                val sessionId = installer.createSession(params)
                session = installer.openSession(sessionId)
                sessionOwned = true

                when (source) {
                    is InstallSource.Files -> writeApkFiles(session, source.apkFiles)
                    is InstallSource.MediaUri -> writeMediaUri(session, source.uri)
                }

                val action = "${appContext.packageName}.INSTALL_COMMIT_${UUID.randomUUID()}"
                lateinit var receiver: BroadcastReceiver
                receiver = object : BroadcastReceiver() {
                    override fun onReceive(context: Context?, intent: Intent?) {
                        if (intent == null) return
                        val status = intent.getIntExtra(
                            PackageInstaller.EXTRA_STATUS,
                            PackageInstaller.STATUS_FAILURE,
                        )
                        if (status == PackageInstaller.STATUS_PENDING_USER_ACTION) {
                            val confirmIntent = parcelableIntent(intent)
                            if (confirmIntent == null || !launchExternalIntent(confirmIntent)) {
                                unregisterReceiverSafe(receiver)
                                finish(result, completed, "failed", "Could not open the Android installer dialog.")
                            }
                            return
                        }
                        unregisterReceiverSafe(receiver)
                        val message = intent.getStringExtra(PackageInstaller.EXTRA_STATUS_MESSAGE)
                        when (status) {
                            PackageInstaller.STATUS_SUCCESS ->
                                finish(result, completed, "installed", null)
                            PackageInstaller.STATUS_FAILURE_ABORTED ->
                                finish(result, completed, "cancelled", message)
                            PackageInstaller.STATUS_FAILURE_INCOMPATIBLE ->
                                finish(result, completed, "incompatible_abi", message)
                            else ->
                                finish(result, completed, "failed", message)
                        }
                    }
                }
                if (disposed) {
                    runCatching { session.abandon() }
                    runCatching { session.close() }
                    finish(result, completed, "cancelled", null)
                    return@execute
                }
                registeredReceiver = receiver
                activeReceivers.add(receiver)
                ContextCompat.registerReceiver(
                    appContext,
                    receiver,
                    IntentFilter(action),
                    ContextCompat.RECEIVER_NOT_EXPORTED,
                )

                val callbackIntent = Intent(action).setPackage(appContext.packageName)
                val pendingFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
                } else {
                    PendingIntent.FLAG_UPDATE_CURRENT
                }
                val senderIntent = PendingIntent.getBroadcast(
                    appContext,
                    sessionId,
                    callbackIntent,
                    pendingFlags,
                )
                session.commit(senderIntent.intentSender)
                sessionOwned = false
                session.close()
            } catch (error: Exception) {
                registeredReceiver?.let { unregisterReceiverSafe(it) }
                if (sessionOwned) runCatching { session?.abandon() }
                runCatching { session?.close() }
                finish(result, completed, "failed", error.message)
            }
        }
    }

    fun dispose() {
        disposed = true
        val snapshot = synchronized(activeReceivers) { activeReceivers.toList() }
        snapshot.forEach { unregisterReceiverSafe(it) }
    }

    private fun validateSource(path: String): InstallSource? {
        val receiveRoot = File(appContext.filesDir, "received").canonicalFile
        val bundlesRoot = File(receiveRoot, "bundles").canonicalFile
        val parsed = runCatching { Uri.parse(path) }.getOrNull()
        if (parsed != null && parsed.scheme == "content") {
            return if (parsed.authority == MediaStore.AUTHORITY) InstallSource.MediaUri(parsed) else null
        }
        val candidate = runCatching { File(path).canonicalFile }.getOrNull() ?: return null
        if (candidate.isDirectory) {
            if (!candidate.path.startsWith(bundlesRoot.path + File.separator)) return null
            val apks = candidate.listFiles()
                ?.asSequence()
                ?.filter {
                    it.isFile &&
                        it.canRead() &&
                        it.name.lowercase(Locale.ROOT).endsWith(".apk")
                }
                ?.sortedBy { it.name.lowercase(Locale.ROOT) }
                ?.toList()
                .orEmpty()
            return if (apks.isEmpty()) null else InstallSource.Files(apks)
        }
        if (candidate.isFile &&
            candidate.canRead() &&
            candidate.path.startsWith(receiveRoot.path + File.separator) &&
            candidate.name.lowercase(Locale.ROOT).endsWith(".apk")) {
            return InstallSource.Files(listOf(candidate))
        }
        return null
    }

    private fun findAbiMismatchMessage(source: InstallSource): String? {
        val declaredAbis = LinkedHashSet<String>()
        when (source) {
            is InstallSource.Files -> {
                for (apk in source.apkFiles) {
                    ZipFile(apk).use { zip ->
                        val entries = zip.entries()
                        while (entries.hasMoreElements()) {
                            extractAbiFromEntryName(entries.nextElement().name)?.let(declaredAbis::add)
                        }
                    }
                }
            }
            is InstallSource.MediaUri -> {
                val stream = appContext.contentResolver.openInputStream(source.uri)
                    ?: throw FileNotFoundException("The received APK URI could not be read.")
                stream.buffered().use { raw ->
                    ZipInputStream(raw).use { zip ->
                        while (true) {
                            val entry = zip.nextEntry ?: break
                            extractAbiFromEntryName(entry.name)?.let(declaredAbis::add)
                            zip.closeEntry()
                        }
                    }
                }
            }
        }
        if (declaredAbis.isEmpty()) return null
        val supported = Build.SUPPORTED_ABIS.toSet()
        if (declaredAbis.any { it in supported }) return null
        return "App ABIs (${declaredAbis.joinToString()}) do not match device (${Build.SUPPORTED_ABIS.joinToString()})."
    }

    private fun extractAbiFromEntryName(name: String): String? {
        if (!name.startsWith("lib/") || name.endsWith('/')) return null
        val rest = name.removePrefix("lib/")
        val slashIndex = rest.indexOf('/')
        if (slashIndex <= 0) return null
        val abi = rest.substring(0, slashIndex)
        return abi.takeIf { it.isNotBlank() }
    }

    private fun writeApkFiles(session: PackageInstaller.Session, apkFiles: List<File>) {
        for ((index, apkFile) in apkFiles.withIndex()) {
            val splitName = "${index.toString().padStart(3, '0')}_${apkFile.name}"
            val size = apkFile.length().takeIf { it > 0L } ?: -1L
            session.openWrite(splitName, 0L, size).use { output ->
                apkFile.inputStream().buffered().use { input ->
                    copyStream(input, output)
                }
                session.fsync(output)
            }
        }
    }

    private fun writeMediaUri(session: PackageInstaller.Session, uri: Uri) {
        val size = queryMediaSize(uri)
        val input = appContext.contentResolver.openInputStream(uri)
            ?: throw FileNotFoundException("The received APK URI could not be opened.")
        session.openWrite("000_package.apk", 0L, size).use { output ->
            input.buffered().use { source ->
                copyStream(source, output)
            }
            session.fsync(output)
        }
    }

    private fun queryMediaSize(uri: Uri): Long {
        return runCatching {
            appContext.contentResolver.query(uri, arrayOf(OpenableColumns.SIZE), null, null, null)?.use { cursor ->
                if (!cursor.moveToFirst()) return@use -1L
                val index = cursor.getColumnIndex(OpenableColumns.SIZE)
                if (index >= 0 && !cursor.isNull(index)) cursor.getLong(index) else -1L
            } ?: -1L
        }.getOrDefault(-1L)
    }

    private fun copyStream(input: InputStream, output: java.io.OutputStream) {
        val buffer = ByteArray(64 * 1024)
        while (true) {
            val read = input.read(buffer)
            if (read < 0) break
            output.write(buffer, 0, read)
        }
        output.flush()
    }

    private fun launchUnknownSourcesSettings() {
        val intent = Intent(
            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
            Uri.parse("package:${appContext.packageName}"),
        )
        launchExternalIntent(intent)
    }

    private fun launchExternalIntent(intent: Intent): Boolean {
        val activity = activityRef.get()?.takeIf { !it.isFinishing && !it.isDestroyed }
        return runCatching {
            if (activity != null) {
                activity.startActivity(intent)
            } else {
                appContext.startActivity(Intent(intent).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            }
            true
        }.getOrDefault(false)
    }

    private fun parcelableIntent(container: Intent): Intent? {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            container.getParcelableExtra(PackageInstaller.EXTRA_INTENT, Intent::class.java)
        } else {
            @Suppress("DEPRECATION")
            container.getParcelableExtra(PackageInstaller.EXTRA_INTENT)
        }
    }

    private fun unregisterReceiverSafe(receiver: BroadcastReceiver) {
        if (!activeReceivers.remove(receiver)) return
        runCatching { appContext.unregisterReceiver(receiver) }
    }

    private fun finish(
        callback: MethodChannel.Result,
        completed: AtomicBoolean,
        status: String,
        message: String?,
    ) {
        if (!completed.compareAndSet(false, true)) return
        mainHandler.post {
            runCatching {
                callback.success(mapOf("status" to status, "message" to message))
            }
        }
    }

    private sealed interface InstallSource {
        data class Files(val apkFiles: List<File>) : InstallSource
        data class MediaUri(val uri: Uri) : InstallSource
    }
}
