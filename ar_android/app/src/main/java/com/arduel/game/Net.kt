package com.arduel.game

import android.content.Context
import android.net.wifi.WifiManager
import java.net.DatagramPacket
import java.net.DatagramSocket
import java.net.InetAddress
import java.net.InetSocketAddress
import java.net.SocketAddress
import java.util.concurrent.ConcurrentHashMap
import kotlin.concurrent.thread

const val GAME_PORT = 47800
const val DISCOVERY_PORT = 47801

/** Finds hosts that broadcast "ARDUEL_HOST <name>" on the Wi-Fi network. */
class Discovery(context: Context, private val onHost: (name: String, ip: String) -> Unit) {
    private val lock = (context.applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager)
        .createMulticastLock("arduel").apply { setReferenceCounted(false) }
    @Volatile private var running = false
    private var socket: DatagramSocket? = null

    fun start() {
        running = true; lock.acquire()
        thread(isDaemon = true) {
            try {
                val s = DatagramSocket(null).apply { reuseAddress = true; broadcast = true; bind(InetSocketAddress(DISCOVERY_PORT)) }
                socket = s
                val buf = ByteArray(256)
                while (running) {
                    val p = DatagramPacket(buf, buf.size)
                    s.receive(p)
                    val msg = String(p.data, 0, p.length)
                    if (msg.startsWith("ARDUEL_HOST ")) onHost(msg.removePrefix("ARDUEL_HOST "), p.address.hostAddress ?: continue)
                }
            } catch (_: Exception) { }
        }
    }

    fun stop() { running = false; socket?.close(); if (lock.isHeld) lock.release() }
}

class Player(val id: Int, @Volatile var name: String, @Volatile var team: Int) {
    @Volatile var ready = false
    @Volatile var hp = 100
    @Volatile var armed = false
    @Volatile var azimuth = 0f
    @Volatile var lastSeen = System.currentTimeMillis()
    @Volatile var kills = 0
    @Volatile var deaths = 0
    @Volatile var addr: SocketAddress? = null
}

/**
 * Star network over UDP: the host (id 0) is the hub, clients talk only to the host and the host
 * relays every game message to all other clients. Messages are "<fromId> <TYPE> args…".
 */
class Hub(context: Context, val isHost: Boolean, hostIp: String?, myName: String,
          private val onMessage: (from: Int, parts: List<String>) -> Unit, private val onRoster: () -> Unit) {
    private val socket = if (isHost) DatagramSocket(null).apply { reuseAddress = true; bind(InetSocketAddress(GAME_PORT)) } else DatagramSocket()
    private val hostAddr: SocketAddress? = hostIp?.let { InetSocketAddress(InetAddress.getByName(it), GAME_PORT) }
    private val wifi = context.applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager
    val players = ConcurrentHashMap<Int, Player>()
    val teamNames = arrayOf("تیم آبی", "تیم قرمز")
    @Volatile var myId = if (isHost) 0 else -1
    @Volatile var started = false
    @Volatile private var lastFromHost = 0L
    @Volatile private var running = true
    private var nextId = 1
    private val myNameInit = myName

    val me: Player? get() = players[myId]
    val connected: Boolean get() = if (isHost) players.size > 1 else myId >= 0 && System.currentTimeMillis() - lastFromHost < 5000

    init {
        if (isHost) players[0] = Player(0, myName, 0)
        thread(isDaemon = true, name = "net-rx") { rxLoop() }
        thread(isDaemon = true, name = "net-hello") { helloLoop() }
    }

    private fun rxLoop() {
        val buf = ByteArray(4096)
        while (running) {
            try {
                val p = DatagramPacket(buf, buf.size)
                socket.receive(p)
                handle(String(p.data, 0, p.length), p.socketAddress)
            } catch (_: Exception) { }
        }
    }

    private fun handle(msg: String, from: SocketAddress) {
        if (isHost) {
            if (msg.startsWith("JOIN ")) {
                val existing = players.values.firstOrNull { it.addr == from }
                val pl = existing ?: Player(nextId++, msg.removePrefix("JOIN ").take(16), smallerTeam()).also { it.addr = from; players[it.id] = it }
                pl.lastSeen = System.currentTimeMillis()
                raw("WELCOME ${pl.id}", from); broadcastRoster(); return
            }
            val parts = msg.split(' ')
            val id = parts.firstOrNull()?.toIntOrNull() ?: return
            val pl = players[id] ?: return
            pl.addr = from; pl.lastSeen = System.currentTimeMillis()
            if (!applyControl(id, parts.drop(1))) {
                for (o in players.values) if (o.id != 0 && o.id != id) o.addr?.let { raw(msg, it) }
                onMessage(id, parts.drop(1))
            }
        } else {
            lastFromHost = System.currentTimeMillis()
            when {
                msg.startsWith("WELCOME ") -> { myId = msg.removePrefix("WELCOME ").trim().toIntOrNull() ?: -1 }
                msg.startsWith("ROSTER\n") -> parseRoster(msg)
                else -> {
                    val parts = msg.split(' ')
                    val id = parts.firstOrNull()?.toIntOrNull() ?: return
                    players[id]?.lastSeen = System.currentTimeMillis()
                    onMessage(id, parts.drop(1))
                }
            }
        }
    }

    /** Lobby/roster messages handled by the host. Returns true when consumed. */
    private fun applyControl(id: Int, p: List<String>): Boolean {
        val pl = players[id] ?: return true
        when (p.firstOrNull()) {
            "TEAM" -> { if (!started) { pl.team = p.getOrNull(1)?.toIntOrNull()?.coerceIn(0, 1) ?: pl.team; pl.ready = false }; broadcastRoster() }
            "TN" -> { val t = p.getOrNull(1)?.toIntOrNull()?.coerceIn(0, 1) ?: return true; teamNames[t] = p.drop(2).joinToString(" ").take(20).ifBlank { teamNames[t] }; broadcastRoster() }
            "R" -> { pl.ready = true; broadcastRoster(); maybeStart() }
            "BYE" -> { players.remove(id); broadcastRoster() }
            else -> return false
        }
        return true
    }

    private fun maybeStart() {
        if (started || players.size < 2 || players.values.any { !it.ready }) return
        if (players.values.map { it.team }.distinct().size < 2) return
        started = true; send("GO"); broadcastRoster()
    }

    private fun smallerTeam() = if (players.values.count { it.team == 0 } <= players.values.count { it.team == 1 }) 0 else 1

    private fun rosterText() = buildString {
        append("ROSTER\n"); append("T\t${teamNames[0]}\t${teamNames[1]}\t${if (started) 1 else 0}\n")
        for (p in players.values) append("P\t${p.id}\t${p.name}\t${p.team}\t${if (p.ready) 1 else 0}\n")
    }

    private fun parseRoster(msg: String) {
        val seen = HashSet<Int>()
        for (line in msg.lines().drop(1)) {
            val f = line.split('\t')
            when (f[0]) {
                "T" -> if (f.size >= 4) { teamNames[0] = f[1]; teamNames[1] = f[2]; started = f[3] == "1" }
                "P" -> if (f.size >= 5) {
                    val id = f[1].toIntOrNull() ?: continue; seen += id
                    val pl = players.getOrPut(id) { Player(id, f[2], 0) }
                    pl.name = f[2]; pl.team = f[3].toIntOrNull() ?: 0; pl.ready = f[4] == "1"
                }
            }
        }
        players.keys.retainAll(seen)
        onRoster()
    }

    fun broadcastRoster() {
        val r = rosterText()
        for (o in players.values) if (o.id != 0) o.addr?.let { raw(r, it) }
        onRoster()
    }

    private fun helloLoop() {
        val bc = try { DatagramSocket().apply { broadcast = true } } catch (_: Exception) { null }
        var n = 0
        while (running) {
            val now = System.currentTimeMillis()
            if (isHost) {
                if (!started) bc?.let { s ->
                    val d = "ARDUEL_HOST $myNameInit".toByteArray()
                    for (a in broadcastAddresses()) try { s.send(DatagramPacket(d, d.size, a, DISCOVERY_PORT)) } catch (_: Exception) { }
                }
                val gone = players.values.filter { it.id != 0 && now - it.lastSeen > 7000 }
                if (gone.isNotEmpty()) { gone.forEach { players.remove(it.id) }; broadcastRoster() }
                if (++n % 3 == 0) broadcastRoster()
            } else if (myId < 0 || now - lastFromHost > 4000) hostAddr?.let { raw("JOIN $myNameInit", it) }
            try { Thread.sleep(700) } catch (_: InterruptedException) { }
        }
        bc?.close()
    }

    private fun broadcastAddresses(): List<InetAddress> {
        val list = mutableListOf(InetAddress.getByName("255.255.255.255"))
        try {
            val d = wifi.dhcpInfo
            if (d != null && d.ipAddress != 0) {
                val b = (d.ipAddress and d.netmask) or d.netmask.inv()
                list += InetAddress.getByAddress(ByteArray(4) { (b shr (it * 8)).toByte() })
            }
        } catch (_: Exception) { }
        return list
    }

    private fun raw(msg: String, to: SocketAddress) {
        thread(isDaemon = true) { try { val d = msg.toByteArray(); socket.send(DatagramPacket(d, d.size, to)) } catch (_: Exception) { } }
    }

    /** Sends a game/control message from me to everyone (via the host). */
    fun send(msg: String) {
        if (myId < 0) return
        val line = "$myId $msg"
        if (isHost) {
            if (applyControl(0, msg.split(' '))) return
            for (o in players.values) if (o.id != 0) o.addr?.let { raw(line, it) }
        } else hostAddr?.let { raw(line, it) }
    }

    fun close() { send("BYE"); running = false; try { Thread.sleep(50) } catch (_: Exception) { }; socket.close() }
}
