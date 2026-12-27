package com.arduel.game

import android.content.Context
import android.net.wifi.WifiManager
import java.net.DatagramPacket
import java.net.DatagramSocket
import java.net.InetAddress
import java.net.InetSocketAddress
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

/**
 * Peer-to-peer UDP link. The host binds GAME_PORT and learns the client address from JOIN;
 * the client sends JOIN to the host. Messages are short text lines.
 */
class Net(context: Context, private val isHost: Boolean, hostIp: String?, private val myName: String,
          private val onMessage: (String) -> Unit) {
    private val socket = if (isHost) DatagramSocket(null).apply { reuseAddress = true; bind(InetSocketAddress(GAME_PORT)) } else DatagramSocket()
    @Volatile var peer: InetSocketAddress? = hostIp?.let { InetSocketAddress(InetAddress.getByName(it), GAME_PORT) }
    @Volatile var peerName: String = ""
    @Volatile var connected = false
    @Volatile var lastHeard = 0L
    @Volatile private var running = true
    private val wifi = context.applicationContext.getSystemService(Context.WIFI_SERVICE) as WifiManager

    init {
        thread(isDaemon = true, name = "net-rx") {
            val buf = ByteArray(1024)
            while (running) {
                try {
                    val p = DatagramPacket(buf, buf.size)
                    socket.receive(p)
                    val msg = String(p.data, 0, p.length)
                    lastHeard = System.currentTimeMillis()
                    when {
                        msg.startsWith("JOIN ") && isHost -> {
                            peer = InetSocketAddress(p.address, p.port); peerName = msg.removePrefix("JOIN "); connected = true
                            send("WELCOME $myName")
                        }
                        msg.startsWith("WELCOME ") -> { peerName = msg.removePrefix("WELCOME "); connected = true }
                        else -> onMessage(msg)
                    }
                } catch (_: Exception) { }
            }
        }
        thread(isDaemon = true, name = "net-hello") {
            val bc = try { DatagramSocket().apply { broadcast = true } } catch (_: Exception) { null }
            while (running) {
                if (!connected) {
                    if (isHost) bc?.let { s ->
                        val d = "ARDUEL_HOST $myName".toByteArray()
                        for (addr in broadcastAddresses()) try { s.send(DatagramPacket(d, d.size, addr, DISCOVERY_PORT)) } catch (_: Exception) { }
                    } else send("JOIN $myName")
                } else if (System.currentTimeMillis() - lastHeard > 5000) connected = false
                Thread.sleep(700)
            }
            bc?.close()
        }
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

    fun send(msg: String) {
        val to = peer ?: return
        thread(isDaemon = true) { try { val d = msg.toByteArray(); socket.send(DatagramPacket(d, d.size, to)) } catch (_: Exception) { } }
    }

    fun close() { running = false; socket.close() }
}
