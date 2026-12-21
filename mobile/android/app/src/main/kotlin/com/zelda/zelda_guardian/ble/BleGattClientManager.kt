package com.zelda.zelda_guardian.ble

import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCallback
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothProfile
import android.content.Context
import android.os.Handler
import android.os.Looper

/**
 * GATT client: downloads ONE packet from a nearby relay.
 * connect (LE) -> discover -> requestMtu(247) -> subscribe DATA -> write
 * CTRL WANT:<packetHashHex>:<mtu> -> read META -> collect framed DATA
 * notifications -> assemble -> SHA-256 vs META -> write DONE.
 * Legacy callback overloads only (new-API overloads delegate to these).
 */
class BleGattClientManager(
    private val context: Context,
    private val onPacketReceived: (packetJson: String) -> Unit,
    private val onTransferDone: (success: Boolean) -> Unit,
) {
    @Volatile private var gatt: BluetoothGatt? = null
    @Volatile private var busy = false
    @Volatile private var meta: BlePacketTransport.MetaInfo? = null
    @Volatile private var expectedTotal = -1
    private val chunks = HashMap<Int, ByteArray>()

    private val handler = Handler(Looper.getMainLooper())

    private val timeoutRunnable = Runnable {
        if (busy) {
            finish(false)
        }
    }

    private val callback = object : BluetoothGattCallback() {
        override fun onConnectionStateChange(g: BluetoothGatt?, status: Int, newState: Int) {
            val gg = g ?: return
            try {
                when (newState) {
                    BluetoothProfile.STATE_CONNECTED -> {
                        try {
                            gg.discoverServices()
                        } catch (e: SecurityException) {
                            finish(false)
                        }
                    }
                    BluetoothProfile.STATE_DISCONNECTED -> finish(false)
                }
            } catch (e: Exception) {
                finish(false)
            }
        }

        override fun onServicesDiscovered(g: BluetoothGatt?, status: Int) {
            val gg = g ?: return
            if (status != BluetoothGatt.GATT_SUCCESS) {
                finish(false)
                return
            }
            try {
                // Sequential sequencing matters on many stacks: MTU first,
                // then subscribe + META read, then WANT (from onCharacteristicRead).
                gg.requestMtu(TARGET_MTU)
            } catch (e: SecurityException) {
                finish(false)
            }
        }

        override fun onMtuChanged(g: BluetoothGatt?, mtu: Int, status: Int) {
            val gg = g ?: return
            currentMtu = mtu.coerceIn(BlePacketTransport.DEFAULT_MTU, TARGET_MTU)
            subscribeData(gg)
        }

        override fun onCharacteristicChanged(
            g: BluetoothGatt?,
            characteristic: BluetoothGattCharacteristic?,
        ) {
            val chr = characteristic ?: return
            if (chr.uuid != BlePacketTransport.DATA_UUID) return
            @Suppress("DEPRECATION")
            val value = chr.value ?: return
            val frame = BlePacketTransport.unframe(value) ?: return
            chunks[frame.seq] = frame.data
            if (expectedTotal in 1..Int.MAX_VALUE) {
                maybeFinish(frame.total)
            }
        }

        override fun onCharacteristicRead(
            g: BluetoothGatt?,
            characteristic: BluetoothGattCharacteristic?,
            status: Int,
        ) {
            val gg = g ?: return
            val chr = characteristic ?: return
            if (chr.uuid == BlePacketTransport.META_UUID && status == BluetoothGatt.GATT_SUCCESS) {
                @Suppress("DEPRECATION")
                val raw = chr.value?.toString(Charsets.UTF_8) ?: return
                meta = BlePacketTransport.parseMeta(raw)
            }
            // Continue: kick the transfer regardless (META read is best-effort).
            sendWant(gg)
        }

        override fun onCharacteristicWrite(
            g: BluetoothGatt?,
            characteristic: BluetoothGattCharacteristic?,
            status: Int,
        ) {
            // No-op: progress is driven by DATA notifications + timeout.
        }
    }

    @Volatile private var currentMtu: Int = BlePacketTransport.DEFAULT_MTU
    @Volatile private var wantPacketHashHex: String = ""

    fun download(device: BluetoothDevice, packetHashHex: String) {
        if (busy) return
        busy = true
        wantPacketHashHex = packetHashHex
        meta = null
        expectedTotal = -1
        chunks.clear()
        currentMtu = BlePacketTransport.DEFAULT_MTU
        handler.postDelayed(timeoutRunnable, TRANSFER_TIMEOUT_MS)
        val gg = try {
            device.connectGatt(context, false, callback, BluetoothDevice.TRANSPORT_LE)
        } catch (e: Exception) {
            busy = false
            handler.removeCallbacks(timeoutRunnable)
            onTransferDone(false)
            null
        } ?: return
        gatt = gg
    }

    fun cancel() {
        if (busy) finish(false)
    }

    fun isBusy(): Boolean = busy

    private fun subscribeData(gg: BluetoothGatt) {
        val service = gg.getService(BlePacketTransport.SERVICE_UUID) ?: return finish(false)
        val data = service.getCharacteristic(BlePacketTransport.DATA_UUID) ?: return finish(false)
        try {
            gg.setCharacteristicNotification(data, true)
            val cccd = data.getDescriptor(BlePacketTransport.CCCD_UUID)
            if (cccd != null) {
                @Suppress("DEPRECATION")
                cccd.value = android.bluetooth.BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE
                gg.writeDescriptor(cccd)
            }
            // Read META (best-effort validation), then WANT is sent from
            // onCharacteristicRead; if META read is unavailable, timeout path
            // still completes via onMtuChanged/sendWant below.
            val metaChr = service.getCharacteristic(BlePacketTransport.META_UUID)
            if (metaChr != null) {
                gg.readCharacteristic(metaChr)
            } else {
                sendWant(gg)
            }
        } catch (e: SecurityException) {
            finish(false)
        }
    }

    private fun sendWant(gg: BluetoothGatt) {
        if (!busy) return
        val service = gg.getService(BlePacketTransport.SERVICE_UUID) ?: return finish(false)
        val ctrl = service.getCharacteristic(BlePacketTransport.CTRL_UUID) ?: return finish(false)
        val text = "WANT:$wantPacketHashHex:$currentMtu"
        try {
            @Suppress("DEPRECATION")
            ctrl.value = text.toByteArray(Charsets.UTF_8)
            gg.writeCharacteristic(ctrl)
        } catch (e: SecurityException) {
            finish(false)
        }
    }

    private fun maybeFinish(total: Int) {
        if (!busy) return
        if (total < 1) return
        expectedTotal = total
        if (chunks.size < total) return
        for (i in 0 until total) {
            if (!chunks.containsKey(i)) return
        }
        val out = java.io.ByteArrayOutputStream()
        for (i in 0 until total) {
            out.write(chunks[i]!!)
        }
        val bytes = out.toByteArray()
        val m = meta
        val shaOk = if (m != null && m.sha256Hex.isNotEmpty()) {
            BlePacketTransport.sha256HexOf(bytes).equals(m.sha256Hex, ignoreCase = true)
        } else {
            true // META absent: Dart re-validates fully.
        }
        if (!shaOk) {
            finish(false)
            return
        }
        // Tell the server we have it before reporting locally.
        sendDone()
        val json = String(bytes, Charsets.UTF_8)
        try {
            onPacketReceived(json)
        } catch (e: Exception) {
            // Dart side error must not crash the transfer.
        }
        finish(true)
    }

    private fun sendDone() {
        val gg = gatt ?: return
        val service = gg.getService(BlePacketTransport.SERVICE_UUID) ?: return
        val ctrl = service.getCharacteristic(BlePacketTransport.CTRL_UUID) ?: return
        try {
            @Suppress("DEPRECATION")
            ctrl.value = "DONE".toByteArray(Charsets.UTF_8)
            gg.writeCharacteristic(ctrl)
        } catch (e: Exception) {
            // Peer may already be gone; Dart retention covers it.
        }
    }

    private fun finish(success: Boolean) {
        if (!busy && gatt == null) return
        busy = false
        handler.removeCallbacks(timeoutRunnable)
        try {
            gatt?.disconnect()
        } catch (e: Exception) {
            // ignore
        }
        try {
            gatt?.close()
        } catch (e: Exception) {
            // ignore
        }
        gatt = null
        chunks.clear()
        expectedTotal = -1
        meta = null
        onTransferDone(success)
    }

    companion object {
        private const val TARGET_MTU = 247
        private const val TRANSFER_TIMEOUT_MS = 30_000L
    }
}
