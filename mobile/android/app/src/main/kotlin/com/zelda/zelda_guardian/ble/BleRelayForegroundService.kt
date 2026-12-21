package com.zelda.zelda_guardian.ble

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import androidx.core.app.NotificationCompat

/**
 * Connected-device foreground service hosting the BLE relay transport
 * (advertise + scan + GATT server/client). Mirrors PowerGuardService's
 * lifecycle discipline (START_STICKY, stopWithTask=false, restart from
 * onTaskRemoved) but uses foregroundServiceType=connectedDevice, which
 * Android 14 requires for Bluetooth work.
 *
 * NOTE: a foreground service does NOT guarantee survival after force-stop,
 * with Bluetooth off, or under aggressive OEM battery killers (MIUI etc.).
 * Relay retention + dedupe in Dart/SQLite carry reliability; this service
 * is best-effort epidemic transport.
 */
class BleRelayForegroundService : Service() {

    private var advertiser: BleAdvertiserManager? = null
    private var scanner: BleScannerManager? = null
    private var gattServer: BleGattServerManager? = null
    private var gattClient: BleGattClientManager? = null

    @Volatile private var currentPackets: List<BlePacketTransport.NavPacket> = emptyList()
    @Volatile private var ownHashHex: String = ""

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        markInstance(this)
        createNotificationChannel()

        val adv = BleAdvertiserManager(this)
        val client = BleGattClientManager(
            context = this,
            onPacketReceived = { packetJson ->
                BleRelayBridge.invoke("onPacketReceived", mapOf("packetJson" to packetJson))
            },
            onTransferDone = { _ ->
                scanner?.setPaused(false)
            },
        )
        val srv = BleGattServerManager(
            context = this,
            packetProvider = { adv.currentPackets().ifEmpty { currentPackets } },
            onTransportAck = { sosId, packetId ->
                BleRelayBridge.invoke(
                    "onTransportAck",
                    mapOf("sosId" to sosId, "packetId" to packetId),
                )
            },
        )
        val scan = BleScannerManager(this) { device, packetHashHex, _ ->
            if (!client.isBusy()) {
                scanner?.setPaused(true)
                client.download(device, packetHashHex)
            }
        }

        advertiser = adv
        scanner = scan
        gattServer = srv
        gattClient = client

        // Apply any packet set that arrived before onCreate ran.
        val pending = pendingPackets
        if (pending != null) {
            currentPackets = pending.first
            ownHashHex = pending.second
            adv.setPackets(pending.first)
            scan.seenState = BleScannerManager.SeenState(
                seenSosHashes = pending.first.map { it.sosHashHex.lowercase() }.toSet(),
                ownSosHashes = pending.first.filter { !it.delivered }.map { it.sosHashHex.lowercase() }.toSet(),
                ownHashHex = pending.second.lowercase(),
            )
            pendingPackets = null
        }

        startForegroundWithType()
        srv.open()
        adv.start()
        scan.start()
        BleRelayBridge.reportState("running", "BLE relay service running")
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        startForegroundWithType()
        return START_STICKY
    }

    override fun onTaskRemoved(rootIntent: Intent?) {
        super.onTaskRemoved(rootIntent)
        // Same restart discipline as PowerGuardService.
        try {
            val restart = Intent(this, BleRelayForegroundService::class.java)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                startForegroundService(restart)
            } else {
                startService(restart)
            }
        } catch (e: Exception) {
            // OEM may block background FGS starts; Dart bootstrap re-starts
            // the service whenever the app is opened.
        }
    }

    override fun onDestroy() {
        markInstance(null)
        try { advertiser?.stop() } catch (e: Exception) { /* ignore */ }
        try { scanner?.stop() } catch (e: Exception) { /* ignore */ }
        try { gattClient?.cancel() } catch (e: Exception) { /* ignore */ }
        try { gattServer?.close() } catch (e: Exception) { /* ignore */ }
        advertiser = null
        scanner = null
        gattClient = null
        gattServer = null
        super.onDestroy()
    }

    /** Called from MainActivity when Dart syncs the packet set. */
    fun applyPackets(packets: List<BlePacketTransport.NavPacket>, ownHash: String) {
        currentPackets = packets
        ownHashHex = ownHash
        advertiser?.setPackets(packets)
        scanner?.seenState = BleScannerManager.SeenState(
            seenSosHashes = packets.map { it.sosHashHex.lowercase() }.toSet(),
            ownSosHashes = packets.filter { !it.delivered }.map { it.sosHashHex.lowercase() }.toSet(),
            ownHashHex = ownHash.lowercase(),
        )
        persistSeen(packets)
    }

    fun requestStatusNow() {
        val clientBusy = gattClient?.isBusy() == true
        val advOn = advertiser?.isAdvertising() == true
        BleRelayBridge.invoke(
            "onStateChanged",
            mapOf(
                "state" to if (clientBusy) "scanning" else "running",
                "message" to "advertising=$advOn transferring=$clientBusy packets=${currentPackets.size}",
            ),
        )
    }

    private fun persistSeen(packets: List<BlePacketTransport.NavPacket>) {
        try {
            val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val sos = packets.joinToString(",") { it.sosHashHex }
            val pkt = packets.joinToString(",") { it.packetHashHex }
            prefs.edit()
                .putString(KEY_SEEN_SOS, sos)
                .putString(KEY_SEEN_PACKETS, pkt)
                .putString(KEY_OWN_HASH, ownHashHex)
                .apply()
        } catch (e: Exception) {
            // Persistence is a hint; Dart store is authoritative.
        }
    }

    private fun startForegroundWithType() {
        val notification = buildNotification()
        try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                startForeground(NOTIF_ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE)
            } else {
                startForeground(NOTIF_ID, notification)
            }
        } catch (e: Exception) {
            try {
                startForeground(NOTIF_ID, notification)
            } catch (e2: Exception) {
                // If the system refuses, managers still run while process lives.
            }
        }
    }

    private fun buildNotification(): Notification {
        val launch = packageManager.getLaunchIntentForPackage(packageName)
        val piFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        val pi = launch?.let {
            PendingIntent.getActivity(this, 0, it, piFlags)
        }
        val builder = NotificationCompat.Builder(this, CHANNEL_ID)
            .setSmallIcon(android.R.drawable.stat_sys_data_bluetooth)
            .setContentTitle("ZELDA BLE relay")
            .setContentText("Nearby phones can forward your SOS to police when you have no signal")
            .setOngoing(true)
            .setOnlyAlertOnce(true)
        if (pi != null) {
            builder.setContentIntent(pi)
        }
        return builder.build()
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(NotificationManager::class.java) ?: return
            if (manager.getNotificationChannel(CHANNEL_ID) == null) {
                val channel = NotificationChannel(
                    CHANNEL_ID,
                    "ZELDA BLE relay",
                    NotificationManager.IMPORTANCE_LOW,
                )
                channel.description = "Keeps emergency relay transport running in the background"
                manager.createNotificationChannel(channel)
            }
        }
    }

    companion object {
        const val CHANNEL_ID = "zelda_ble_relay"
        private const val NOTIF_ID = 260
        private const val PREFS_NAME = "ble_relay_seen"
        private const val KEY_SEEN_SOS = "ble_seen_sos"
        private const val KEY_SEEN_PACKETS = "ble_seen_packets"
        private const val KEY_OWN_HASH = "ble_own_hash"

        @Volatile private var instance: BleRelayForegroundService? = null

        // Packet set received via MethodChannel before the service finished
        // starting; applied in onCreate.
        @Volatile private var pendingPackets: Pair<List<BlePacketTransport.NavPacket>, String>? = null

        fun startRelay(context: Context) {
            val intent = Intent(context, BleRelayForegroundService::class.java)
            try {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    context.startForegroundService(intent)
                } else {
                    context.startService(intent)
                }
            } catch (e: Exception) {
                BleRelayBridge.reportState("error", "startForegroundService blocked: ${e.message}")
            }
        }

        fun stopRelay(context: Context) {
            try {
                context.stopService(Intent(context, BleRelayForegroundService::class.java))
            } catch (e: Exception) {
                // ignore
            }
        }

        fun setPackets(packets: List<BlePacketTransport.NavPacket>, ownHashHex: String) {
            val svc = instance
            if (svc != null) {
                svc.applyPackets(packets, ownHashHex)
            } else {
                // Service not up yet (startForegroundService is async):
                // stash and apply from onCreate; also (re)start it so the
                // pending set is consumed promptly.
                pendingPackets = Pair(packets, ownHashHex)
            }
        }

        fun requestStatus() {
            instance?.requestStatusNow()
                ?: BleRelayBridge.reportState("error", "BLE relay service not running")
        }

        private fun markInstance(svc: BleRelayForegroundService?) {
            instance = svc
        }
    }
}
