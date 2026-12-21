package com.zelda.zelda_guardian.ble

import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothManager
import android.bluetooth.le.BluetoothLeScanner
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanFilter
import android.bluetooth.le.ScanResult
import android.bluetooth.le.ScanSettings
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.ParcelUuid
import android.util.Log

/**
 * Duty-cycled BLE scanner: 8s on / 4s off while idle (battery), pausable
 * during an active GATT transfer. Reports unseen, non-delivered,
 * non-self packets to [onCandidate]; the service decides whether to
 * download now (one transfer at a time).
 */
class BleScannerManager(
    private val context: Context,
    private val onCandidate: (device: BluetoothDevice, packetHashHex: String, sosHashHex: String) -> Unit,
) {
    companion object {
        private const val TAG = "BleScanner"
        private const val SCAN_ON_MS = 8000L
        private const val SCAN_OFF_MS = 4000L
    }

    data class SeenState(
        val seenSosHashes: Set<String>,
        val ownSosHashes: Set<String>,
        val ownHashHex: String,
    )

    @Volatile
    var seenState: SeenState = SeenState(emptySet(), emptySet(), "")

    private val handler = Handler(Looper.getMainLooper())
    private var scanner: BluetoothLeScanner? = null
    private var running = false
    private var scanning = false
    private var paused = false

    private val scanCallback = object : ScanCallback() {
        override fun onScanResult(callbackType: Int, result: ScanResult?) {
            val r = result ?: return
            try {
                handleResult(r)
            } catch (e: SecurityException) {
                Log.w(TAG, "scan result permission denied", e)
                BleRelayBridge.reportState("permissionDenied", e.message)
                stop()
            } catch (_: Exception) {
            }
        }

        override fun onScanFailed(errorCode: Int) {
            Log.w(TAG, "scan failed code=$errorCode")
            scanning = false
        }
    }

    private val cycleRunnable = object : Runnable {
        override fun run() {
            if (!running) return
            if (paused) {
                stopScanNow()
                handler.postDelayed(this, SCAN_OFF_MS)
                return
            }
            if (!scanning) {
                startScanNow()
                handler.postDelayed(this, SCAN_ON_MS)
            } else {
                stopScanNow()
                handler.postDelayed(this, SCAN_OFF_MS)
            }
        }
    }

    @Synchronized
    fun start() {
        if (running) return
        running = true
        val manager = context.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
        val adapter: BluetoothAdapter? = manager?.adapter
        if (adapter == null || !adapter.isEnabled) {
            BleRelayBridge.reportState("bluetoothOff", "Bluetooth is off")
            return
        }
        scanner = adapter.bluetoothLeScanner
        if (scanner == null) {
            BleRelayBridge.reportState("error", "BLE scanner unavailable")
            return
        }
        handler.post(cycleRunnable)
    }

    @Synchronized
    fun stop() {
        running = false
        handler.removeCallbacks(cycleRunnable)
        stopScanNow()
    }

    fun setPaused(value: Boolean) {
        paused = value
        if (value) {
            // Stop promptly so the radio is free for the transfer.
            handler.post { stopScanNow() }
        }
    }

    private fun startScanNow() {
        val leScanner = scanner ?: return
        try {
            val filter = ScanFilter.Builder()
                .setServiceUuid(ParcelUuid(BlePacketTransport.ADV_UUID))
                .build()
            val settings = ScanSettings.Builder()
                .setScanMode(ScanSettings.SCAN_MODE_LOW_POWER)
                .build()
            leScanner.startScan(listOf(filter), settings, scanCallback)
            scanning = true
            BleRelayBridge.reportState("scanning")
        } catch (e: SecurityException) {
            BleRelayBridge.reportState("permissionDenied", e.message)
        } catch (e: Exception) {
            Log.w(TAG, "startScan failed", e)
        }
    }

    private fun stopScanNow() {
        try {
            scanner?.stopScan(scanCallback)
        } catch (_: Exception) {
        }
        scanning = false
    }

    private fun handleResult(result: ScanResult) {
        val record = result.scanRecord ?: return
        val data = record.getServiceData(ParcelUuid(BlePacketTransport.ADV_UUID)) ?: return
        if (data.size < 20) return
        val sosHashHex = BlePacketTransport.bytesToHex(data.copyOfRange(0, 6))
        val packetHashHex = BlePacketTransport.bytesToHex(data.copyOfRange(6, 12))
        val prevHashHex = BlePacketTransport.bytesToHex(data.copyOfRange(12, 18))
        val flags = data[18].toInt() and 0xFF
        val delivered = (flags and 0x01) != 0
        if (delivered) return // gossip only; never download a delivered packet
        val seen = seenState
        if (seen.ownSosHashes.contains(sosHashHex)) return // we already carry it
        if (seen.seenSosHashes.contains(sosHashHex)) return // dedupe
        if (seen.ownHashHex.isNotEmpty() && seen.ownHashHex == prevHashHex) return // handed back to us
        onCandidate(result.device, packetHashHex, sosHashHex)
    }
}
