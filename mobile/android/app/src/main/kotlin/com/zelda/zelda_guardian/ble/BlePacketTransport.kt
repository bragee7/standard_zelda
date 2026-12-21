package com.zelda.zelda_guardian.ble

import org.json.JSONObject
import java.security.MessageDigest
import java.util.UUID

/**
 * Wire constants and framing for the BLE relay transport.
 *
 * GATT service (128-bit): 9c2e5a10-...-1001 with META(1002, read),
 * DATA(1003, notify), CTRL(1004, write).
 *
 * Advertisement uses a 16-bit alias UUID (0xFF5A) + 20-byte service data
 * `[sosHash6][packetHash6][prevHash6][flags][hop]` because a 128-bit
 * service UUID in a legacy advertisement leaves no room for the hashes
 * (3 + 18 + 22 > 31 bytes). Clients connect after seeing the alias, then
 * discover the real GATT service. Advertisements carry hashes only -
 * never sos_id, GPS, or identity in plaintext.
 */
object BlePacketTransport {
    val SERVICE_UUID: UUID = UUID.fromString("9c2e5a10-7b3d-4e21-9a6f-3d5c8b2a1001")
    val META_UUID: UUID = UUID.fromString("9c2e5a10-7b3d-4e21-9a6f-3d5c8b2a1002")
    val DATA_UUID: UUID = UUID.fromString("9c2e5a10-7b3d-4e21-9a6f-3d5c8b2a1003")
    val CTRL_UUID: UUID = UUID.fromString("9c2e5a10-7b3d-4e21-9a6f-3d5c8b2a1004")
    val CCCD_UUID: UUID = UUID.fromString("00002902-0000-1000-8000-00805f9b34fb")
    val ADV_UUID: UUID = UUID.fromString("0000ff5a-0000-1000-8000-00805f9b34fb")

    const val FRAME_HEADER = 4
    const val DEFAULT_MTU = 23

    data class NavPacket(
        val sosId: String,
        val packetId: String,
        val sosHashHex: String,
        val packetHashHex: String,
        val prevHopHashHex: String,
        val hopCount: Int,
        val delivered: Boolean,
        val packetJson: String,
    ) {
        val packetBytes: ByteArray get() = packetJson.toByteArray(Charsets.UTF_8)
        val sha256Hex: String get() = sha256HexOf(packetBytes)
        val expiresAtMs: Long get() = expiresAtMsFromJson(packetJson)
        val metaValue: String
            get() = "v1|$sosId|$packetId|$hopCount|${packetBytes.size}|$sha256Hex|$prevHopHashHex|$expiresAtMs"
    }

    data class MetaInfo(
        val sosId: String,
        val packetId: String,
        val hopCount: Int,
        val totalLen: Int,
        val sha256Hex: String,
        val prevHashHex: String,
        val expiresAtMs: Long,
    )

    data class ChunkFrame(val seq: Int, val total: Int, val data: ByteArray)

    fun sha256HexOf(bytes: ByteArray): String {
        val digest = MessageDigest.getInstance("SHA-256").digest(bytes)
        return digest.joinToString("") { "%02x".format(it) }
    }

    fun hash6FromHex(hex: String): ByteArray {
        val out = ByteArray(6)
        if (hex.isEmpty()) return out
        var i = 0
        while (i < 6 && i * 2 + 1 < hex.length) {
            val hi = Character.digit(hex[i * 2], 16)
            val lo = Character.digit(hex[i * 2 + 1], 16)
            if (hi < 0 || lo < 0) break
            out[i] = ((hi shl 4) or lo).toByte()
            i++
        }
        return out
    }

    fun bytesToHex(bytes: ByteArray): String =
        bytes.joinToString("") { "%02x".format(it) }

    fun expiresAtMsFromJson(json: String): Long {
        return try {
            val iso = JSONObject(json).optString("expires_at", "")
            if (iso.isEmpty()) return Long.MAX_VALUE
            // ISO-8601 UTC from Dart toIso8601String(), e.g. 2026-12-20T10:00:00.000Z
            val fmt = java.text.SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS'Z'", java.util.Locale.US)
            fmt.timeZone = java.util.TimeZone.getTimeZone("UTC")
            fmt.parse(iso)?.time ?: Long.MAX_VALUE
        } catch (_: Exception) {
            Long.MAX_VALUE
        }
    }

    fun parseMeta(value: String): MetaInfo? {
        val parts = value.split("|")
        if (parts.size < 8 || parts[0] != "v1") return null
        return MetaInfo(
            sosId = parts[1],
            packetId = parts[2],
            hopCount = parts[3].toIntOrNull() ?: 0,
            totalLen = parts[4].toIntOrNull() ?: -1,
            sha256Hex = parts[5],
            prevHashHex = parts[6],
            expiresAtMs = parts[7].toLongOrNull() ?: Long.MAX_VALUE,
        )
    }

    fun frame(seq: Int, total: Int, chunk: ByteArray): ByteArray {
        val out = ByteArray(FRAME_HEADER + chunk.size)
        out[0] = (seq shr 8).toByte()
        out[1] = seq.toByte()
        out[2] = (total shr 8).toByte()
        out[3] = total.toByte()
        chunk.copyInto(out, FRAME_HEADER)
        return out
    }

    fun unframe(bytes: ByteArray): ChunkFrame? {
        if (bytes.size < FRAME_HEADER) return null
        val seq = ((bytes[0].toInt() and 0xFF) shl 8) or (bytes[1].toInt() and 0xFF)
        val total = ((bytes[2].toInt() and 0xFF) shl 8) or (bytes[3].toInt() and 0xFF)
        if (total <= 0 || seq >= total) return null
        return ChunkFrame(seq, total, bytes.copyOfRange(FRAME_HEADER, bytes.size))
    }

    fun advertisementData(packet: NavPacket): ByteArray {
        val out = ByteArray(20)
        hash6FromHex(packet.sosHashHex).copyInto(out, 0)
        hash6FromHex(packet.packetHashHex).copyInto(out, 6)
        hash6FromHex(packet.prevHopHashHex).copyInto(out, 12)
        out[18] = (if (packet.delivered) 1 else 0).toByte()
        out[19] = packet.hopCount.coerceIn(0, 255).toByte()
        return out
    }

    @Suppress("UNCHECKED_CAST")
    fun navPacketFromArg(arg: Map<*, *>): NavPacket? {
        val sosId = arg["sosId"]?.toString() ?: return null
        val packetId = arg["packetId"]?.toString() ?: return null
        val json = arg["packetJson"]?.toString() ?: return null
        if (sosId.isEmpty() || packetId.isEmpty() || json.isEmpty()) return null
        return NavPacket(
            sosId = sosId,
            packetId = packetId,
            sosHashHex = arg["sosHashHex"]?.toString() ?: "",
            packetHashHex = arg["packetHashHex"]?.toString() ?: "",
            prevHopHashHex = arg["prevHopHashHex"]?.toString() ?: "",
            hopCount = (arg["hopCount"] as? Number)?.toInt() ?: 0,
            delivered = arg["delivered"] as? Boolean ?: false,
            packetJson = json,
        )
    }
}
