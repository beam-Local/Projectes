package com.fastflow.transfer

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.os.Handler
import android.os.Looper
import android.os.ParcelFileDescriptor
import androidx.core.content.ContextCompat
import com.google.android.gms.nearby.Nearby
import com.google.android.gms.nearby.connection.AdvertisingOptions
import com.google.android.gms.nearby.connection.ConnectionInfo
import com.google.android.gms.nearby.connection.ConnectionLifecycleCallback
import com.google.android.gms.nearby.connection.ConnectionResolution
import com.google.android.gms.nearby.connection.ConnectionsClient
import com.google.android.gms.nearby.connection.ConnectionsStatusCodes
import com.google.android.gms.nearby.connection.DiscoveredEndpointInfo
import com.google.android.gms.nearby.connection.DiscoveryOptions
import com.google.android.gms.nearby.connection.EndpointDiscoveryCallback
import com.google.android.gms.nearby.connection.Payload
import com.google.android.gms.nearby.connection.PayloadCallback
import com.google.android.gms.nearby.connection.PayloadTransferUpdate
import com.google.android.gms.nearby.connection.Strategy
import com.google.android.gms.tasks.Task
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.ConcurrentHashMap
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

/**
 * BeamLocal's own layer on Google Nearby Connections (play-services-nearby).
 *
 * Dart talks to it through [METHOD_CHANNEL] (calls) and [EVENT_CHANNEL]
 * (events). Every event is a map with a "type" key. File reads, SHA-256
 * hashing, and disk copies are delegated to [NearbyFileIo].
 */
class FastFlowNearby(activity: Activity) :
    MethodChannel.MethodCallHandler,
    EventChannel.StreamHandler {

    companion object {
        const val METHOD_CHANNEL = "com.fastflow.transfer/nearby"
        const val EVENT_CHANNEL = "com.fastflow.transfer/nearby_events"
    }

    private val context: Context = activity.applicationContext
    private val mainHandler = Handler(Looper.getMainLooper())
    private val io: ExecutorService = Executors.newFixedThreadPool(2)
    private val fileIo = NearbyFileIo(context, io, mainHandler)

    private val clientLazy = lazy { Nearby.getConnectionsClient(context) }
    private val client: ConnectionsClient
        get() = clientLazy.value

    private var sink: EventChannel.EventSink? = null

    @Volatile
    private var disposed = false

    /** Files being received, by payload id, until they are copied. */
    private val incomingFiles = ConcurrentHashMap<Long, Payload.File>()

    /** Files being sent, by payload id. The descriptor stays open until the end. */
    private val outgoing = ConcurrentHashMap<Long, ParcelFileDescriptor>()

    fun register(engine: FlutterEngine) {
        MethodChannel(engine.dartExecutor.binaryMessenger, METHOD_CHANNEL)
            .setMethodCallHandler(this)
        EventChannel(engine.dartExecutor.binaryMessenger, EVENT_CHANNEL)
            .setStreamHandler(this)
    }

    fun dispose() {
        disposed = true
        runCatching { context.stopService(Intent(context, TransferForegroundService::class.java)) }
        if (clientLazy.isInitialized()) {
            runCatching { client.stopAllEndpoints() }
        }
        outgoing.values.forEach { runCatching { it.close() } }
        outgoing.clear()
        incomingFiles.clear()
        io.shutdown()
        sink = null
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        sink = events
    }

    override fun onCancel(arguments: Any?) {
        sink = null
    }

    private fun emit(event: Map<String, Any?>) {
        if (disposed) return
        if (Looper.myLooper() == Looper.getMainLooper()) {
            sink?.success(event)
        } else {
            mainHandler.post { if (!disposed) sink?.success(event) }
        }
    }

    // ---------------------------------------------------------------------
    // Calls from Dart
    // ---------------------------------------------------------------------

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        if (disposed) {
            result.error("disposed", "The Nearby engine is no longer active.", null)
            return
        }
        try {
            when (call.method) {
                "startAdvertising" -> startAdvertising(call, result)
                "stopAdvertising" -> {
                    client.stopAdvertising()
                    result.success(null)
                }
                "startDiscovery" -> startDiscovery(call, result)
                "stopDiscovery" -> {
                    client.stopDiscovery()
                    result.success(null)
                }
                "requestConnection" -> requestConnection(call, result)
                "acceptConnection" -> acceptConnection(call, result)
                "rejectConnection" -> rejectConnection(call, result)
                "disconnect" -> {
                    val endpointId = call.argument<String>("endpointId")
                    if (endpointId != null) client.disconnectFromEndpoint(endpointId)
                    result.success(null)
                }
                "stopAll" -> {
                    client.stopAllEndpoints()
                    clearTransfers()
                    result.success(null)
                }
                "sendBytes" -> sendBytes(call, result)
                "prepareFile" -> {
                    val source = call.argument<String>("source") ?: return invalid(result, "source")
                    fileIo.prepareFile(source, { disposed }, result)
                }
                "sendFile" -> sendFile(call, result)
                "startForeground" -> {
                    launchTransferService(call)
                    result.success(null)
                }
                "stopForeground" -> {
                    context.stopService(Intent(context, TransferForegroundService::class.java))
                    result.success(null)
                }
                "cancelPayload" -> {
                    val payloadId = call.argument<Number>("payloadId")?.toLong()
                    if (payloadId != null) client.cancelPayload(payloadId)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        } catch (error: Exception) {
            result.error("nearby_error", error.message ?: error.javaClass.simpleName, null)
        }
    }

    private fun Task<Void>.finish(result: MethodChannel.Result) {
        addOnSuccessListener { result.success(null) }
        addOnFailureListener {
            result.error("nearby_error", it.message ?: "Nearby Connections failed.", null)
        }
    }

    private fun invalid(result: MethodChannel.Result, name: String) {
        result.error("invalid_arguments", "$name is required.", null)
    }

    private fun startAdvertising(call: MethodCall, result: MethodChannel.Result) {
        val name = call.argument<String>("name") ?: return invalid(result, "name")
        val serviceId = call.argument<String>("serviceId") ?: return invalid(result, "serviceId")
        val options = AdvertisingOptions.Builder()
            .setStrategy(Strategy.P2P_POINT_TO_POINT)
            .build()
        client.startAdvertising(name, serviceId, lifecycle, options).finish(result)
    }

    private fun startDiscovery(call: MethodCall, result: MethodChannel.Result) {
        val serviceId = call.argument<String>("serviceId") ?: return invalid(result, "serviceId")
        val options = DiscoveryOptions.Builder()
            .setStrategy(Strategy.P2P_POINT_TO_POINT)
            .build()
        client.startDiscovery(serviceId, discovery, options).finish(result)
    }

    private fun requestConnection(call: MethodCall, result: MethodChannel.Result) {
        val name = call.argument<String>("name") ?: return invalid(result, "name")
        val endpointId = call.argument<String>("endpointId") ?: return invalid(result, "endpointId")
        client.requestConnection(name, endpointId, lifecycle).finish(result)
    }

    private fun acceptConnection(call: MethodCall, result: MethodChannel.Result) {
        val endpointId = call.argument<String>("endpointId") ?: return invalid(result, "endpointId")
        client.acceptConnection(endpointId, payloads).finish(result)
    }

    private fun rejectConnection(call: MethodCall, result: MethodChannel.Result) {
        val endpointId = call.argument<String>("endpointId") ?: return invalid(result, "endpointId")
        client.rejectConnection(endpointId).finish(result)
    }

    private fun sendBytes(call: MethodCall, result: MethodChannel.Result) {
        val endpointId = call.argument<String>("endpointId") ?: return invalid(result, "endpointId")
        val bytes = call.argument<ByteArray>("bytes") ?: return invalid(result, "bytes")
        val payload = Payload.fromBytes(bytes)
        client.sendPayload(endpointId, payload)
            .addOnSuccessListener { result.success(payload.id) }
            .addOnFailureListener {
                result.error("nearby_error", it.message ?: "Could not send the message.", null)
            }
    }

    /**
     * Starts the foreground service, or updates its notification when it is
     * already running. Must be called while the app is visible.
     */
    private fun launchTransferService(call: MethodCall) {
        val intent = Intent(context, TransferForegroundService::class.java)
            .putExtra(TransferForegroundService.EXTRA_TITLE, call.argument<String>("title") ?: "BeamLocal")
            .putExtra(TransferForegroundService.EXTRA_TEXT, call.argument<String>("text") ?: "")
            .putExtra(TransferForegroundService.EXTRA_PROGRESS, call.argument<Int>("progress") ?: -1)
            .putExtra(TransferForegroundService.EXTRA_SENDING, call.argument<Boolean>("sending") ?: true)
            .putExtra(
                TransferForegroundService.EXTRA_CHANNEL_NAME,
                call.argument<String>("channelName") ?: "Transfers",
            )
        ContextCompat.startForegroundService(context, intent)
    }

    private fun sendFile(call: MethodCall, result: MethodChannel.Result) {
        val endpointId = call.argument<String>("endpointId") ?: return invalid(result, "endpointId")
        val source = call.argument<String>("source") ?: return invalid(result, "source")
        val descriptor = fileIo.openSource(source)
        val payload = Payload.fromFile(descriptor)
        // Registered before sending so no early update can be missed.
        outgoing[payload.id] = descriptor
        client.sendPayload(endpointId, payload)
            .addOnSuccessListener { result.success(payload.id) }
            .addOnFailureListener {
                closeOutgoing(payload.id)
                result.error("nearby_error", it.message ?: "Could not send the file.", null)
            }
    }

    // ---------------------------------------------------------------------
    // Nearby callbacks
    // ---------------------------------------------------------------------

    private val lifecycle = object : ConnectionLifecycleCallback() {
        override fun onConnectionInitiated(endpointId: String, info: ConnectionInfo) {
            emit(
                mapOf(
                    "type" to "connectionInitiated",
                    "id" to endpointId,
                    "name" to info.endpointName,
                    "digits" to info.authenticationDigits,
                    "rawToken" to fileIo.hex(info.rawAuthenticationToken),
                    "incoming" to info.isIncomingConnection,
                ),
            )
        }

        override fun onConnectionResult(endpointId: String, resolution: ConnectionResolution) {
            val code = resolution.status.statusCode
            val status = when (code) {
                ConnectionsStatusCodes.STATUS_OK -> "connected"
                ConnectionsStatusCodes.STATUS_CONNECTION_REJECTED -> "rejected"
                else -> "error"
            }
            emit(
                mapOf(
                    "type" to "connectionResult",
                    "id" to endpointId,
                    "status" to status,
                    "code" to code,
                ),
            )
        }

        override fun onDisconnected(endpointId: String) {
            emit(mapOf("type" to "disconnected", "id" to endpointId))
        }
    }

    private val discovery = object : EndpointDiscoveryCallback() {
        override fun onEndpointFound(endpointId: String, info: DiscoveredEndpointInfo) {
            emit(
                mapOf(
                    "type" to "endpointFound",
                    "id" to endpointId,
                    "name" to info.endpointName,
                    "serviceId" to info.serviceId,
                ),
            )
        }

        override fun onEndpointLost(endpointId: String) {
            emit(mapOf("type" to "endpointLost", "id" to endpointId))
        }
    }

    private val payloads = object : PayloadCallback() {
        override fun onPayloadReceived(endpointId: String, payload: Payload) {
            when (payload.type) {
                Payload.Type.BYTES -> emit(
                    mapOf(
                        "type" to "bytes",
                        "id" to endpointId,
                        "bytes" to (payload.asBytes() ?: ByteArray(0)),
                    ),
                )
                Payload.Type.FILE -> {
                    val file = payload.asFile() ?: return
                    incomingFiles[payload.id] = file
                    emit(
                        mapOf(
                            "type" to "fileAnnounced",
                            "pid" to payload.id,
                            "id" to endpointId,
                        ),
                    )
                }
                else -> client.cancelPayload(payload.id)
            }
        }

        override fun onPayloadTransferUpdate(endpointId: String, update: PayloadTransferUpdate) {
            handleUpdate(endpointId, update)
        }
    }

    private fun handleUpdate(endpointId: String, update: PayloadTransferUpdate) {
        val pid = update.payloadId
        val isOutgoing = outgoing.containsKey(pid)
        val isIncoming = incomingFiles.containsKey(pid)
        if (!isOutgoing && !isIncoming) return // a small bytes message
        when (update.status) {
            PayloadTransferUpdate.Status.IN_PROGRESS -> emit(
                mapOf(
                    "type" to "progress",
                    "pid" to pid,
                    "id" to endpointId,
                    "transferred" to update.bytesTransferred,
                    "total" to update.totalBytes,
                    "incoming" to isIncoming,
                ),
            )
            PayloadTransferUpdate.Status.SUCCESS -> {
                // Make sure the screens see 100% even if no last progress update arrived.
                emit(
                    mapOf(
                        "type" to "progress",
                        "pid" to pid,
                        "id" to endpointId,
                        "transferred" to update.totalBytes,
                        "total" to update.totalBytes,
                        "incoming" to isIncoming,
                    ),
                )
                if (isOutgoing) {
                    closeOutgoing(pid)
                    emit(mapOf("type" to "sendDone", "pid" to pid, "status" to "success"))
                } else {
                    val file = incomingFiles[pid] ?: return
                    fileIo.copyReceivedFile(
                        pid = pid,
                        endpointId = endpointId,
                        file = file,
                        onComplete = { incomingFiles.remove(it) },
                        emit = ::emit,
                    )
                }
            }
            PayloadTransferUpdate.Status.FAILURE,
            PayloadTransferUpdate.Status.CANCELED -> {
                val status =
                    if (update.status == PayloadTransferUpdate.Status.CANCELED) "canceled" else "failure"
                if (isOutgoing) {
                    closeOutgoing(pid)
                    emit(mapOf("type" to "sendDone", "pid" to pid, "status" to status))
                } else {
                    incomingFiles.remove(pid)?.let { fileIo.deleteStaging(it) }
                    emit(mapOf("type" to "receiveFailed", "pid" to pid, "status" to status))
                }
            }
        }
    }

    // ---------------------------------------------------------------------
    // Helpers
    // ---------------------------------------------------------------------

    private fun closeOutgoing(pid: Long) {
        outgoing.remove(pid)?.let { runCatching { it.close() } }
    }

    private fun clearTransfers() {
        outgoing.values.forEach { runCatching { it.close() } }
        outgoing.clear()
        incomingFiles.clear()
    }
}
