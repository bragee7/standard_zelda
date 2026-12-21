package com.zelda.zelda_guardian.ble

import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothGattServer
import android.bluetooth.BluetoothGattServerCallback
import android.bluetooth.BluetoothGattService
import android.bluetooth.BluetoothManager
import android.bluetooth.BluetoothProfile
import android.content.Context
import android.os.Handler
import android.os.Looper
import java.util.UUID

/**
 * GATT server: advertises the [BlePacketTransport] service and streams one
 * packet per peer request. The client drives the exchange:
 *   read META -> write CTRL "WANT:<packetHashHex>:<mtu>" -> receive DATA
 *   framed notifications -> write CTRL "DONE" when assembled.
 */
class BleGattServerManager(
    private val context: Context,
    private val packetProvider: () -> List<BlePacketTransport.NavPacket>,
    private val onTransportAck: (sosId: String, packetId: String) -> Unit,
) {
    @Volatile private var server: BluetoothGattServer? = null
    @Volatile private var currentPacket: BlePacketTransport.NavPacket? = null
    @Volatile private var streaming = false

    private val handler = Handler(Looper.getMainLooper())

    private val callback = object : BluetoothGattServerCallback() {
        override fun onConnectionStateChange(device: BluetoothDevice?, status: Int, newState: Int) {
            if (newState == BluetoothProfile.STATE_DISCONNECTED) {
                streaming = false
            }
        }

        override fun onCharacteristicReadRequest(
            device: BluetoothDevice?,
            requestId: Int,
            offset: Int,
            characteristic: BluetoothGattCharacteristic?,
        ) {
            val srv = server ?: return
            val chr = characteristic ?: return
            val value: ByteArray = when (chr.uuid) {
                BlePacketTransport.META_UUID ->
                    currentPacket?.metaValue?.toByteArray(Charsets.UTF_8) ?: ByteArray(0)
                else -> ByteArray(0)
            }
            try {
                val slice = if (offset in 0..value.size) {
                    value.copyOfRange(offset, value.size)
                } else {
                    ByteArray(0)
                }
                srv.sendResponse(device, requestId, BluetoothGatt.GATT_SUCCESS, offset, slice)
            } catch (e: SecurityException) {
                // Permission revoked mid-session; nothing to send.
            }
        }

        override fun onCharacteristicWriteRequest(
            device: BluetoothDevice?,
            requestId: Int,
            characteristic: BluetoothGattCharacteristic?,
            preparedWrite: Boolean,
            responseNeeded: Boolean,
            offset: Int,
            value: ByteArray?,
        ) {
            val srv = server ?: return
            val chr = characteristic ?: return
            if (responseNeeded) {
                try {
                    srv.sendResponse(device, requestId, BluetoothGatt.GATT_SUCCESS, offset, value)
                } catch (e: SecurityException) {
                    return
                }
            }
            if (chr.uuid != BlePacketTransport.CTRL_UUID || value == null) return
            handleControl(device, String(value, Charsets.UTF_8))
        }

        override fun onDescriptorWriteRequest(
            device: BluetoothDevice?,
            requestId: Int,
            descriptor: android.bluetooth.BluetoothGattDescriptor?,
            preparedWrite: Boolean,
            responseNeeded: Boolean,
            offset: Int,
            value: ByteArray?,
        ) {
            if (responseNeeded) {
                try {
                    server?.sendResponse(device, requestId, BluetoothGatt.GATT_SUCCESS, offset, value)
                } catch (e: SecurityException) {
                    // ignore
                }
            }
        }
    }

    fun open() {
        if (server != null) return
        val manager = context.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager ?: return
        val adapter = manager.adapter ?: return
        if (!adapter.isEnabled) return
        val gattServer = try {
            manager.openGattServer(context, callback)
        } catch (e: SecurityException) {
            BleRelayBridge.reportState("permissionDenied", "GATT server open denied")
            null
        } ?: return

        val service = BluetoothGattService(BlePacketTransport.SERVICE_UUID, BluetoothGattService.SERVICE_TYPE_PRIMARY)

        val meta = BluetoothGattCharacteristic(
            BlePacketTransport.META_UUID,
            BluetoothGattCharacteristic.PROPERTY_READ,
            BluetoothGattCharacteristic.PERMISSION_READ,
        )

        val data = BluetoothGattCharacteristic(
            BlePacketTransport.DATA_UUID,
            BluetoothGattCharacteristic.PROPERTY_NOTIFY,
            BluetoothGattCharacteristic.PERMISSION_READ,
        )
        val cccd = android.bluetooth.BluetoothGattDescriptor(
            BlePacketTransport.CCCD_UUID,
            BluetoothGattCharacteristic.PERMISSION_READ or BluetoothGattCharacteristic.PERMISSION_WRITE,
        )
        data.addDescriptor(cccd)

        val ctrl = BluetoothGattCharacteristic(
            BlePacketTransport.CTRL_UUID,
            BluetoothGattCharacteristic.PROPERTY_WRITE,
            BluetoothGattCharacteristic.PERMISSION_WRITE,
        )

        service.addCharacteristic(meta)
        service.addCharacteristic(data)
        service.addCharacteristic(ctrl)

        try {
            gattServer.addService(service)
        } catch (e: SecurityException) {
            BleRelayBridge.reportState("permissionDenied", "GATT addService denied")
            return
        }
        server = gattServer
    }

    fun close() {
        streaming = false
        handler.removeCallbacksAndMessages(null)
        try {
            server?.close()
        } catch (e: Exception) {
            // Already closed.
        }
        server = null
        currentPacket = null
    }

    private fun handleControl(device: BluetoothDevice?, text: String) {
        when {
            text.startsWith("WANT:") -> {
                val parts = text.split(":")
                val wantHash = parts.getOrNull(1) ?: return
                val mtu = parts.getOrNull(2)?.toIntOrNull() ?: BlePacketTransport.DEFAULT_MTU
                val packets = packetProvider()
                val pkt = packets.firstOrNull { it.packetHashHex.equals(wantHash, ignoreCase = true) }
                    ?: packets.firstOrNull()
                    ?: return
                currentPacket = pkt
                streamTo(device, pkt, mtu)
            }
            text == "DONE" -> {
                val pkt = currentPacket ?: return
                onTransportAck(pkt.sosId, pkt.packetId)
            }
        }
    }

    private fun streamTo(device: BluetoothDevice?, pkt: BlePacketTransport.NavPacket, mtu: Int) {
        val srv = server ?: return
        val dev = device ?: return
        if (streaming) return
        streaming = true

        val service = srv.getService(BlePacketTransport.SERVICE_UUID) ?: run {
            streaming = false
            return
        }
        val dataChr = service.getCharacteristic(BlePacketTransport.DATA_UUID) ?: run {
            streaming = false
            return
        }

        val payload = pkt.packetBytes
        val chunkSize = (mtu - 3 - BlePacketTransport.FRAME_HEADER).coerceIn(16, 512)
        val total = (payload.size + chunkSize - 1) / chunkSize
        var seq = 0
        val step = object : Runnable {
            override fun run() {
                if (!streaming || seq >= total) {
                    streaming = false
                    return
                }
                val from = seq * chunkSize
                val to = minOf(payload.size, from + chunkSize)
                val chunk = payload.copyOfRange(from, to)
                val frame = BlePacketTransport.frame(seq, total, chunk)
                @Suppress("DEPRECATION")
                dataChr.value = frame
                try {
                    srv.notifyCharacteristicChanged(dev, dataChr, false)
                } catch (e: SecurityException) {
                    streaming = false
                    return
                }
                seq++
                if (seq < total) {
                    handler.postDelayed(this, STREAM_DELAY_MS)
                } else {
                    streaming = false
                }
            }
        }
        handler.post(step)
    }

    companion object {
        private const val STREAM_DELAY_MS = 25L
    }
}
