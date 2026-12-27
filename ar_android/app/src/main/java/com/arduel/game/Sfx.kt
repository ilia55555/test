package com.arduel.game

import android.content.Context
import android.media.AudioAttributes
import android.media.SoundPool
import java.io.File
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.PI
import kotlin.math.exp
import kotlin.math.sin
import kotlin.random.Random

/** Synthesised game sounds (no asset files needed). */
class Sfx(context: Context) {
    private val pool = SoundPool.Builder().setMaxStreams(8)
        .setAudioAttributes(AudioAttributes.Builder().setUsage(AudioAttributes.USAGE_GAME).setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION).build()).build()
    private val rate = 44100
    private val dir = File(context.cacheDir, "sfx").apply { mkdirs() }

    val shot = load("shot", 0.32) { t, r ->
        val noise = (r.nextFloat() * 2 - 1) * exp(-t * 22)
        val thump = sin(2 * PI * (70 + 120 * exp(-t * 30)) * t) * exp(-t * 14)
        (noise * 0.75 + thump * 0.9).coerceIn(-1.0, 1.0)
    }
    val farShot = load("far", 0.35) { t, r -> ((r.nextFloat() * 2 - 1) * exp(-t * 16) * 0.35 + sin(2 * PI * 60 * t) * exp(-t * 10) * 0.4) }
    val hit = load("hit", 0.08) { t, _ -> sin(2 * PI * 1900 * t) * exp(-t * 45) }
    val head = load("head", 0.22) { t, _ -> (sin(2 * PI * 2400 * t) * exp(-t * 30) + if (t > 0.08) sin(2 * PI * 3200 * t) * exp(-(t - 0.08) * 30) else 0.0) * 0.7 }
    val hurt = load("hurt", 0.3) { t, r -> (sin(2 * PI * 55 * t) * 0.9 + (r.nextFloat() * 2 - 1) * 0.2) * exp(-t * 12) }
    val empty = load("empty", 0.05) { t, _ -> if (t < 0.008) 0.8 else 0.0 }
    val reload = load("reload", 0.6) { t, r -> listOf(0.0, 0.25, 0.45).sumOf { s -> if (t >= s && t < s + 0.03) (r.nextFloat() * 2 - 1) * exp(-(t - s) * 120) else 0.0 } }
    val kill = load("kill", 0.6) { t, _ -> listOf(660.0, 880.0, 1320.0).withIndex().sumOf { (i, f) -> val s = i * 0.12; if (t >= s) sin(2 * PI * f * t) * exp(-(t - s) * 8) * 0.35 else 0.0 } }

    private fun load(name: String, seconds: Double, fn: (Double, Random) -> Double): Int {
        val n = (rate * seconds).toInt(); val r = Random(name.hashCode())
        val pcm = ByteBuffer.allocate(44 + n * 2).order(ByteOrder.LITTLE_ENDIAN)
        pcm.put("RIFF".toByteArray()).putInt(36 + n * 2).put("WAVEfmt ".toByteArray()).putInt(16).putShort(1).putShort(1)
            .putInt(rate).putInt(rate * 2).putShort(2).putShort(16).put("data".toByteArray()).putInt(n * 2)
        for (i in 0 until n) pcm.putShort((fn(i.toDouble() / rate, r).coerceIn(-1.0, 1.0) * 32000).toInt().toShort())
        val f = File(dir, "$name.wav"); f.writeBytes(pcm.array())
        return pool.load(f.path, 1)
    }

    fun play(id: Int, vol: Float = 1f, pitch: Float = 1f) { pool.play(id, vol, vol, 1, 0, pitch) }
    fun release() = pool.release()
}
