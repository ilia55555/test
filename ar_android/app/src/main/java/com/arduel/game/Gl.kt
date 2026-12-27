package com.arduel.game

import android.opengl.GLES11Ext
import android.opengl.GLES20.*
import com.google.ar.core.Coordinates2d
import com.google.ar.core.Frame
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.FloatBuffer
import kotlin.math.cos
import kotlin.math.sin

fun floats(a: FloatArray): FloatBuffer =
    ByteBuffer.allocateDirect(a.size * 4).order(ByteOrder.nativeOrder()).asFloatBuffer().apply { put(a); position(0) }

fun program(vs: String, fs: String): Int {
    fun sh(type: Int, src: String) = glCreateShader(type).also { glShaderSource(it, src); glCompileShader(it) }
    return glCreateProgram().also { glAttachShader(it, sh(GL_VERTEX_SHADER, vs)); glAttachShader(it, sh(GL_FRAGMENT_SHADER, fs)); glLinkProgram(it) }
}

/** Draws the ARCore camera image behind everything. */
class Background {
    var textureId = 0; private set
    private var prog = 0
    private val ndc = floats(floatArrayOf(-1f, -1f, 1f, -1f, -1f, 1f, 1f, 1f))
    private val uv = floats(FloatArray(8))

    fun init() {
        val t = IntArray(1); glGenTextures(1, t, 0); textureId = t[0]
        glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, textureId)
        glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GL_TEXTURE_WRAP_S, GL_CLAMP_TO_EDGE)
        glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GL_TEXTURE_WRAP_T, GL_CLAMP_TO_EDGE)
        glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GL_TEXTURE_MIN_FILTER, GL_LINEAR)
        glTexParameteri(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, GL_TEXTURE_MAG_FILTER, GL_LINEAR)
        prog = program(
            "attribute vec2 p; attribute vec2 t; varying vec2 v; void main(){ v=t; gl_Position=vec4(p,0.0,1.0); }",
            "#extension GL_OES_EGL_image_external : require\nprecision mediump float; varying vec2 v; uniform samplerExternalOES s; void main(){ gl_FragColor=texture2D(s,v); }"
        )
    }

    fun draw(frame: Frame) {
        if (frame.hasDisplayGeometryChanged())
            frame.transformCoordinates2d(Coordinates2d.OPENGL_NORMALIZED_DEVICE_COORDINATES, ndc, Coordinates2d.TEXTURE_NORMALIZED, uv)
        if (frame.timestamp == 0L) return
        glDisable(GL_DEPTH_TEST); glDepthMask(false)
        glUseProgram(prog)
        glActiveTexture(GL_TEXTURE0); glBindTexture(GLES11Ext.GL_TEXTURE_EXTERNAL_OES, textureId)
        val p = glGetAttribLocation(prog, "p"); val t = glGetAttribLocation(prog, "t")
        ndc.position(0); uv.position(0)
        glVertexAttribPointer(p, 2, GL_FLOAT, false, 0, ndc); glEnableVertexAttribArray(p)
        glVertexAttribPointer(t, 2, GL_FLOAT, false, 0, uv); glEnableVertexAttribArray(t)
        glDrawArrays(GL_TRIANGLE_STRIP, 0, 4)
        glDisableVertexAttribArray(p); glDisableVertexAttribArray(t)
        glDepthMask(true); glEnable(GL_DEPTH_TEST)
    }
}

/** A triangle mesh with interleaved position + normal. */
class Mesh(data: FloatArray) {
    private val buf = floats(data)
    private val count = data.size / 6

    fun draw(prog: Int) {
        val p = glGetAttribLocation(prog, "p"); val n = glGetAttribLocation(prog, "n")
        buf.position(0); glVertexAttribPointer(p, 3, GL_FLOAT, false, 24, buf); glEnableVertexAttribArray(p)
        buf.position(3); glVertexAttribPointer(n, 3, GL_FLOAT, false, 24, buf); glEnableVertexAttribArray(n)
        glDrawArrays(GL_TRIANGLES, 0, count)
        glDisableVertexAttribArray(p); glDisableVertexAttribArray(n)
    }

    companion object {
        /** Unit cube centred on the origin (side 1). */
        fun box(): Mesh {
            val out = ArrayList<Float>()
            val faces = arrayOf(
                floatArrayOf(1f, 0f, 0f), floatArrayOf(-1f, 0f, 0f), floatArrayOf(0f, 1f, 0f),
                floatArrayOf(0f, -1f, 0f), floatArrayOf(0f, 0f, 1f), floatArrayOf(0f, 0f, -1f)
            )
            for (n in faces) {
                val u = if (n[1] != 0f) floatArrayOf(1f, 0f, 0f) else floatArrayOf(0f, 1f, 0f)
                val v = floatArrayOf(n[1] * u[2] - n[2] * u[1], n[2] * u[0] - n[0] * u[2], n[0] * u[1] - n[1] * u[0])
                fun corner(a: Float, b: Float) = FloatArray(3) { n[it] * .5f + u[it] * a + v[it] * b }
                val c = listOf(corner(-.5f, -.5f), corner(.5f, -.5f), corner(.5f, .5f), corner(-.5f, .5f))
                for (i in intArrayOf(0, 1, 2, 0, 2, 3)) { out += c[i].toList(); out += n.toList() }
            }
            return Mesh(out.toFloatArray())
        }

        /** Unit sphere (radius 1). */
        fun sphere(seg: Int = 24): Mesh {
            val out = ArrayList<Float>()
            fun pt(i: Int, j: Int): FloatArray {
                val th = Math.PI * i / seg; val ph = 2 * Math.PI * j / seg
                return floatArrayOf((sin(th) * cos(ph)).toFloat(), cos(th).toFloat(), (sin(th) * sin(ph)).toFloat())
            }
            for (i in 0 until seg) for (j in 0 until seg) {
                val a = pt(i, j); val b = pt(i + 1, j); val c = pt(i + 1, j + 1); val d = pt(i, j + 1)
                for (q in listOf(a, b, c, a, c, d)) { out += q.toList(); out += q.toList() }
            }
            return Mesh(out.toFloatArray())
        }

        /** Vertical cylinder, radius 1, from y=0 to y=1. */
        fun cylinder(seg: Int = 24): Mesh {
            val out = ArrayList<Float>()
            for (j in 0 until seg) {
                val a0 = 2 * Math.PI * j / seg; val a1 = 2 * Math.PI * (j + 1) / seg
                val x0 = cos(a0).toFloat(); val z0 = sin(a0).toFloat(); val x1 = cos(a1).toFloat(); val z1 = sin(a1).toFloat()
                val side = listOf(floatArrayOf(x0, 0f, z0), floatArrayOf(x1, 0f, z1), floatArrayOf(x1, 1f, z1), floatArrayOf(x0, 0f, z0), floatArrayOf(x1, 1f, z1), floatArrayOf(x0, 1f, z0))
                for (q in side) { out += q.toList(); out += listOf(q[0], 0f, q[2]) }
                for ((y, ny) in listOf(0f to -1f, 1f to 1f)) for (q in listOf(floatArrayOf(0f, y, 0f), floatArrayOf(x0, y, z0), floatArrayOf(x1, y, z1))) { out += q.toList(); out += listOf(0f, ny, 0f) }
            }
            return Mesh(out.toFloatArray())
        }
    }
}

/** Simple lit, coloured shader. */
class Shader {
    var prog = 0; private set
    fun init() {
        prog = program(
            "uniform mat4 mvp; uniform mat4 model; attribute vec3 p; attribute vec3 n; varying vec3 vn;" +
                "void main(){ vn=normalize((model*vec4(n,0.0)).xyz); gl_Position=mvp*vec4(p,1.0); }",
            "precision mediump float; uniform vec4 color; uniform float glow; varying vec3 vn;" +
                "void main(){ float l=max(dot(normalize(vn),normalize(vec3(0.4,1.0,0.6))),0.0)*0.65+0.35; gl_FragColor=vec4(mix(color.rgb*l,color.rgb,glow),color.a); }"
        )
    }
}
