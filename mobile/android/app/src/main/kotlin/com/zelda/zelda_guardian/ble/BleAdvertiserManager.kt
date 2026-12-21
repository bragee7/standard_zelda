package com.zelda.zelda_guardian.ble

import android.bluetooth.BluetoothAdapter
import android.bluetooth.BluetoothManager
import android.bluetooth.le.AdvertiseCallback
import android.bluetooth.le.AdvertiseData
import android.bluetooth.le.AdvertiseSettings
import android.bluetooth.le.BluetoothLeAdvertiser
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.os.ParcelUuid
import android.util.Log

/**
 * Rotating legacy advertisement of the currently held packets. One
 * advertisement at a time (hardware limit), rotating every 2.5s so a
 * phone carrying several packets eventually offers each of them.
 * Advertisement bytes: 16-bit alias UUID + service data
 * [sosHash6][packetHash6][prevHash6][flags][hop] - hashes only.
 */
class BleAdvertiserManager(private val context: Context) {
    companion object {
        private const val TAG = "BleAdvertiser"
        private const val ROTATE_MS = 2500L
    }

    private val handler = Handler(Looper.getMainLooper())
    private var advertiser: BluetoothLeAdvertiser? = null
    private var callback: AdvertiseCallback? = null
    private var packets: List<BlePacketTransport.NavPacket> = emptyList()
    private var index = 0
    private var running = false
    private var advertising = false

    private val rotateRunnable = object : Runnable {
        override fun run() {
            if (!running) return
            advertiseNext()
            handler.postDelayed(this, ROTATE_MS)
        }
    }

    @Synchronized
    fun start() {
        if (running) return
        running = true
        val manager = context.getSystemService(Context.BLUETOOTH_SERVICE) as? BluetoothManager
        advertiser = manager?.adapter?.bluetoothLeAdvertiser
        if (advertiser == null) {
            Log.w(TAG, "BLE advertiser unavailable on this device")
            BleRelayBridge.reportState("error", "BLE advertising unsupported")
            return
        }
        handler.post(rotateRunnable)
    }

    @Synchronized
    fun stop() {
        running = false
        handler.removeCallbacks(rotateRunnable)
        stopCurrentAdvertisement()
    }

    @Synchronized
    fun setPackets(newPackets: List<BlePacketTransport.NavPacket>) {
        packets = newPackets
        if (index >= packets.size) index = 0
    }

    @Synchronized
    fun currentPackets(): List<BlePacketTransport.NavPacket> = packets

    @Synchronized
    private fun advertiseNext() {
        if (!running) return
        val adv = advertiser ?: return
        if (packets.isEmpty()) {
            stopCurrentAdvertisement()
            return
        }
        if (index >= packets.size) index = 0
        val packet = packets[index]
        index = (index + 1) % packets.size
        stopCurrentAdvertisement()
        try {
            val settings = AdvertiseSettings.Builder()
                .setAdvertiseMode(AdvertiseSettings.ADVERTISE_MODE_BALANCED)
                .setConnectable(true)
                .setTimeout(0)
                .setTxPowerLevel(AdvertiseSettings.ADVERTISE_TX_POWER_MEDIUM)
                .build()
            val data = AdvertiseData.Builder()
                .addServiceUuid(ParcelUuid(BlePacketTransport.ADV_UUID))
                .addServiceData(
                    ParcelUuid(BlePacketTransport.ADV_UUID),
                    BlePacketTransport.advertisementData(packet),
                )
                .build()
            val cb = object : AdvertiseCallback() {
                override fun onStartSuccess(settingsInEffect: AdvertiseSettings?) {
                    advertising = true
                }

                override fun onStartFailure(errorCode: Int) {
                    advertising = false
                    Log.w(TAG, "advertise failed code=$errorCode")
                }
            }
            callback = cb
            adv.startAdvertising(settings, data, cb)
        } catch (e: SecurityException) {
            Log.w(TAG, "advertise permission denied", e)
            BleRelayBridge.reportState("permissionDenied", e.message)
            stop()
        } catch (e: Exception) {
            Log.w(TAG, "advertise failed", e)
        }
    }

    @Synchronized
    private fun stopCurrentAdvertisement() {
        val cb = callback ?: return
        try {
            advertiser?.stopAdvertising(cb)
        } catch (_: Exception) {
        }
        callback = null
        advertising = false
    }

    fun isAdvertising(): Boolean = advertising
}
