package com.arduel.game

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.*
import android.view.MotionEvent
import android.view.View
import kotlin.math.*

/** Opponent geometry in view pixels. */
data class Target(val head: PointF, val headR: Float, val body: RectF, val bones: List<Pair<PointF, PointF>>)

/** Floating "-20" style numbers. */
class Popup(val text: String, val x: Float, val y: Float, val color: Int, val born: Long)

/** All game HUD drawing + touch controls. */
@SuppressLint("ViewConstructor")
class HudView(context: Context, private val g: GameActivity) : View(context) {
    private val dp = resources.displayMetrics.density
    private val p = Paint(Paint.ANTI_ALIAS_FLAG)
    private val txt = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.WHITE; typeface = Typeface.DEFAULT_BOLD; setShadowLayer(6f, 0f, 2f, Color.BLACK) }
    val fireBtn = RectF(); val reloadBtn = RectF(); val exitBtn = RectF(); val scanBtn = RectF(); val startBtn = RectF()
    private val teamBtn = arrayOf(RectF(), RectF()); private val renameBtn = arrayOf(RectF(), RectF())
    private val chips = java.util.concurrent.CopyOnWriteArrayList<Pair<Int, RectF>>()
    private var firePointer = -1
    private val rnd = java.util.Random()
    private val cracks = ArrayList<Path>()

    override fun onSizeChanged(w: Int, h: Int, ow: Int, oh: Int) {
        val r = 48 * dp
        fireBtn.set(w / 2f - r, h - 44 * dp - 2 * r, w / 2f + r, h - 44 * dp)
        reloadBtn.set(fireBtn.right + 22 * dp, fireBtn.centerY() - 30 * dp, fireBtn.right + 82 * dp, fireBtn.centerY() + 30 * dp)
        scanBtn.set(w / 2f - 130 * dp, h - 190 * dp, w / 2f + 130 * dp, h - 130 * dp)
        startBtn.set(w / 2f - 130 * dp, h - 115 * dp, w / 2f + 130 * dp, h - 55 * dp)
        exitBtn.set(14 * dp, 40 * dp, 58 * dp, 84 * dp)
    }

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(e: MotionEvent): Boolean {
        val i = e.actionIndex; val x = e.getX(i); val y = e.getY(i)
        when (e.actionMasked) {
            MotionEvent.ACTION_DOWN, MotionEvent.ACTION_POINTER_DOWN -> when {
                exitBtn.contains(x, y) -> g.finish()
                !g.playing -> when {
                    scanBtn.contains(x, y) -> if (g.scanTargetId >= 0) g.startScan(g.scanTargetId)
                    startBtn.contains(x, y) -> g.pressReady()
                    teamBtn[0].contains(x, y) -> g.chooseTeam(0)
                    teamBtn[1].contains(x, y) -> g.chooseTeam(1)
                    renameBtn[0].contains(x, y) -> g.renameTeam(0)
                    renameBtn[1].contains(x, y) -> g.renameTeam(1)
                    else -> chips.firstOrNull { it.second.contains(x, y) }?.let { g.scanTargetId = it.first }
                }
                fireBtn.contains(x, y) -> { firePointer = e.getPointerId(i); g.triggerDown = true }
                reloadBtn.contains(x, y) -> g.requestReload()
            }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_POINTER_UP, MotionEvent.ACTION_CANCEL ->
                if (e.getPointerId(i) == firePointer || e.actionMasked == MotionEvent.ACTION_CANCEL) { firePointer = -1; g.triggerDown = false }
        }
        return true
    }

    fun onHurt() {
        cracks.clear()
        val cx = width * (0.2f + rnd.nextFloat() * 0.6f); val cy = height * (0.25f + rnd.nextFloat() * 0.5f)
        repeat(9) {
            val path = Path().apply { moveTo(cx, cy) }
            var x = cx; var y = cy; val a = rnd.nextFloat() * 6.28f
            repeat(5) { k -> val len = (30 + rnd.nextFloat() * 60) * dp; val aa = a + (rnd.nextFloat() - .5f) * .8f; x += cos(aa) * len; y += sin(aa) * len; path.lineTo(x, y) }
            cracks += path
        }
    }

    override fun onDraw(c: Canvas) {
        val now = System.currentTimeMillis()
        val w = width.toFloat(); val h = height.toFloat(); val cx = w / 2; val cy = h / 2
        val recoil = ((120 - (now - g.lastShot)).coerceAtLeast(0) / 120f)

        // --- opponent highlight
        g.target?.takeIf { !g.playing || g.enemyConfirmed }?.let { t ->
            val hit = now - g.hitTime < 180
            p.style = Paint.Style.STROKE; p.strokeWidth = 3 * dp; p.strokeCap = Paint.Cap.ROUND
            p.color = if (hit) Color.WHITE else Color.argb(170, 255, 60, 60)
            if (!g.playing) for ((a, b) in t.bones) c.drawLine(a.x, a.y, b.x, b.y, p)
            p.color = if (hit) Color.WHITE else Color.argb(200, 255, 200, 40)
            if (!g.playing) c.drawCircle(t.head.x, t.head.y, t.headR, p)
            // corner brackets around body
            val r = RectF(t.body); val k = min(r.width(), r.height()) * .18f
            p.color = if (g.aimOnEnemy) Color.rgb(255, 60, 60) else Color.argb(150, 255, 255, 255); p.strokeWidth = 2.5f * dp
            if (!g.playing) for ((x, y, sx, sy) in listOf(arrayOf(r.left, r.top, 1f, 1f), arrayOf(r.right, r.top, -1f, 1f), arrayOf(r.left, r.bottom, 1f, -1f), arrayOf(r.right, r.bottom, -1f, -1f)))
                { c.drawLine(x, y, x + k * sx, y, p); c.drawLine(x, y, x, y + k * sy, p) }
            if (!g.playing) return@let
            // HP bar over head
            val bw = 90 * dp; val by = t.head.y - t.headR - 26 * dp
            p.style = Paint.Style.FILL; p.color = Color.argb(160, 0, 0, 0); c.drawRoundRect(t.head.x - bw / 2 - 2 * dp, by - 2 * dp, t.head.x + bw / 2 + 2 * dp, by + 10 * dp, 6 * dp, 6 * dp, p)
            p.color = Color.rgb(255, 70, 70); c.drawRoundRect(t.head.x - bw / 2, by, t.head.x - bw / 2 + bw * (g.targetPlayer()?.hp ?: 0) / 100f, by + 8 * dp, 4 * dp, 4 * dp, p)
            txt.textSize = 13 * dp; txt.textAlign = Paint.Align.CENTER; c.drawText("${g.targetPlayer()?.name ?: ""} · ${g.distanceM.toInt()}m", t.head.x, by - 6 * dp, txt)
        }

        // --- tracers (my shot: from gun muzzle to crosshair)
        val since = now - g.lastShot
        if (since < 90) {
            val mx = w * .62f; val my = h * .80f + recoil * 20 * dp
            p.shader = LinearGradient(mx, my, cx, cy, Color.argb(0, 255, 230, 120), Color.argb(230, 255, 240, 160), Shader.TileMode.CLAMP)
            p.strokeWidth = 4 * dp; p.style = Paint.Style.STROKE; c.drawLine(mx, my, cx, cy, p); p.shader = null
            // impact sparks
            p.color = Color.argb(220, 255, 220, 120); p.strokeWidth = 2 * dp
            repeat(6) { val a = it * 1.047f + since * .01f; val l = (8 + since * .25f) * dp; c.drawLine(cx + cos(a) * l * .4f, cy + sin(a) * l * .4f, cx + cos(a) * l, cy + sin(a) * l, p) }
        }

        // --- gun
        drawGun(c, w, h, recoil, since)

        // --- crosshair
        val spread = (6 + recoil * 14) * dp
        val chColor = when { now - g.hitTime < 200 -> if (g.lastHead) Color.rgb(255, 210, 0) else Color.WHITE; g.aimOnEnemy -> Color.rgb(255, 50, 50); else -> Color.WHITE }
        p.style = Paint.Style.STROKE; p.strokeWidth = 2.5f * dp; p.color = Color.argb(140, 0, 0, 0)
        for (s in 0..1) {
            if (s == 1) { p.strokeWidth = 1.8f * dp; p.color = chColor }
            val L = 10 * dp
            c.drawLine(cx - spread - L, cy, cx - spread, cy, p); c.drawLine(cx + spread, cy, cx + spread + L, cy, p)
            c.drawLine(cx, cy - spread - L, cx, cy - spread, p); c.drawLine(cx, cy + spread, cx, cy + spread + L, p)
        }
        p.style = Paint.Style.FILL; c.drawCircle(cx, cy, 2 * dp, p)
        // hit marker X
        if (now - g.hitTime < 220) {
            p.style = Paint.Style.STROKE; p.strokeWidth = 3 * dp; p.color = if (g.lastHead) Color.rgb(255, 210, 0) else Color.WHITE
            val a = 9 * dp; val b = 20 * dp
            for ((sx, sy) in listOf(1 to 1, -1 to 1, 1 to -1, -1 to -1)) c.drawLine(cx + a * sx, cy + a * sy, cx + b * sx, cy + b * sy, p)
        }

        // --- damage popups
        g.popups.removeAll { now - it.born > 900 }
        for (pp in g.popups) {
            val t = (now - pp.born) / 900f
            txt.textSize = (26 + 10 * (1 - t)) * dp; txt.color = pp.color; txt.alpha = (255 * (1 - t)).toInt(); txt.textAlign = Paint.Align.CENTER
            c.drawText(pp.text, pp.x + 30 * dp * t, pp.y - 70 * dp * t, txt)
        }
        txt.alpha = 255; txt.color = Color.WHITE

        // --- incoming-damage direction arrows
        for (d in g.damageDirs) {
            val life = 1f - (now - d.born) / 1500f; if (life <= 0f) continue
            val rel = Math.toRadians(((d.bearing - g.azimuth + 540f) % 360f - 180f).toDouble()).toFloat()
            val rad = min(w, h) * .36f
            c.save(); c.translate(cx, cy); c.rotate(Math.toDegrees(rel.toDouble()).toFloat())
            p.style = Paint.Style.FILL; p.color = Color.argb((230 * life).toInt(), 255, 40, 40)
            c.drawPath(Path().apply { moveTo(0f, -rad - 34 * dp); lineTo(22 * dp, -rad); lineTo(-22 * dp, -rad); close() }, p)
            p.style = Paint.Style.STROKE; p.strokeWidth = 6 * dp; p.color = Color.argb((160 * life).toInt(), 255, 40, 40)
            c.drawArc(RectF(-rad, -rad, rad, rad), -110f, 40f, false, p)
            c.restore()
        }
        // quick red flash
        val fl = ((180 - (now - g.hurtTime)).coerceAtLeast(0) / 180f)
        if (fl > 0) { p.style = Paint.Style.FILL; p.color = Color.argb((90 * fl).toInt(), 255, 0, 0); c.drawRect(0f, 0f, w, h, p) }
        // --- hurt effects: red vignette + cracks
        val hurt = ((600 - (now - g.hurtTime)).coerceAtLeast(0) / 600f)
        if (hurt > 0) {
            p.style = Paint.Style.FILL
            p.shader = RadialGradient(cx, cy, max(w, h) * .7f, intArrayOf(Color.TRANSPARENT, Color.argb((200 * hurt).toInt(), 200, 0, 0)), floatArrayOf(.45f, 1f), Shader.TileMode.CLAMP)
            c.drawRect(0f, 0f, w, h, p); p.shader = null
            p.style = Paint.Style.STROKE; p.strokeWidth = 1.5f * dp; p.color = Color.argb((230 * hurt).toInt(), 255, 255, 255)
            for (path in cracks) c.drawPath(path, p)
        }
        val low = g.hp in 1..30
        if (low) { p.style = Paint.Style.FILL; p.shader = RadialGradient(cx, cy, max(w, h) * .7f, intArrayOf(Color.TRANSPARENT, Color.argb((70 + 50 * sin(now / 180.0)).toInt(), 160, 0, 0)), floatArrayOf(.55f, 1f), Shader.TileMode.CLAMP); c.drawRect(0f, 0f, w, h, p); p.shader = null }
        // enemy fired indicator
        if (now - g.enemyShotTime < 250) { p.style = Paint.Style.STROKE; p.strokeWidth = 6 * dp; p.color = Color.argb(120, 255, 120, 0); c.drawRect(3 * dp, 3 * dp, w - 3 * dp, h - 3 * dp, p) }

        drawTopBar(c, w, now)
        if (g.playing) drawControls(c, now) else drawScan(c, w, h, now)

        // --- big center messages
        val msg = g.centerMessage(now)
        if (msg != null) {
            p.style = Paint.Style.FILL; p.color = Color.argb(150, 0, 0, 0); c.drawRect(0f, cy - 70 * dp, w, cy + 50 * dp, p)
            txt.textAlign = Paint.Align.CENTER; txt.textSize = 30 * dp; c.drawText(msg.first, cx, cy - 15 * dp, txt)
            txt.textSize = 16 * dp; txt.color = Color.rgb(200, 210, 235); c.drawText(msg.second, cx, cy + 20 * dp, txt); txt.color = Color.WHITE
        }
        postInvalidateOnAnimation()
    }

    private fun drawTopBar(c: Canvas, w: Float, now: Long) {
        p.style = Paint.Style.FILL
        p.shader = LinearGradient(0f, 0f, 0f, 130 * dp, Color.argb(190, 0, 0, 0), Color.TRANSPARENT, Shader.TileMode.CLAMP)
        c.drawRect(0f, 0f, w, 130 * dp, p); p.shader = null
        // team score
        val tc = GameActivity.TEAM_COLORS
        txt.textAlign = Paint.Align.CENTER; txt.textSize = 30 * dp
        txt.color = tc[0]; c.drawText("${g.teamScore(0)}", w / 2 - 40 * dp, 72 * dp, txt)
        txt.color = Color.WHITE; c.drawText(":", w / 2, 70 * dp, txt)
        txt.color = tc[1]; c.drawText("${g.teamScore(1)}", w / 2 + 40 * dp, 72 * dp, txt)
        txt.textSize = 12 * dp
        txt.color = tc[0]; c.drawText(g.hub.teamNames[0].take(14), w / 2 - 70 * dp, 92 * dp, txt)
        txt.color = tc[1]; c.drawText(g.hub.teamNames[1].take(14), w / 2 + 70 * dp, 92 * dp, txt)
        txt.color = Color.rgb(200, 210, 235); c.drawText(g.statusLine(), w / 2, 114 * dp, txt); txt.color = Color.WHITE
        // kill feed (top-right)
        txt.textAlign = Paint.Align.RIGHT; txt.textSize = 12 * dp
        g.feed.forEachIndexed { i, f -> txt.color = f.color; c.drawText(f.text, w - 12 * dp, 150 * dp + i * 18 * dp, txt) }
        txt.color = Color.WHITE
        // exit
        p.color = Color.argb(150, 20, 25, 45); c.drawRoundRect(exitBtn, 12 * dp, 12 * dp, p)
        p.style = Paint.Style.STROKE; p.strokeWidth = 2.5f * dp; p.color = Color.WHITE
        val e = exitBtn; val m = 14 * dp
        c.drawLine(e.left + m, e.top + m, e.right - m, e.bottom - m, p); c.drawLine(e.right - m, e.top + m, e.left + m, e.bottom - m, p)
    }

    private fun drawControls(c: Canvas, now: Long) {
        // HP (bottom-left)
        val bx = 24 * dp; val by = height - 40 * dp; val bw = 160 * dp
        txt.textAlign = Paint.Align.LEFT; txt.textSize = 22 * dp; c.drawText("✚ ${g.hp}", bx, by - 14 * dp, txt)
        p.style = Paint.Style.FILL; p.color = Color.argb(150, 0, 0, 0); c.drawRoundRect(bx, by, bx + bw, by + 12 * dp, 6 * dp, 6 * dp, p)
        p.color = if (g.hp > 30) Color.rgb(60, 230, 120) else Color.rgb(255, 70, 70)
        c.drawRoundRect(bx, by, bx + bw * g.hp / 100f, by + 12 * dp, 6 * dp, 6 * dp, p)

        // ammo (bottom-right above buttons)
        txt.textAlign = Paint.Align.RIGHT; txt.textSize = 30 * dp
        val reloading = now < g.reloadUntil
        c.drawText(if (reloading) "…" else "${g.ammo}", fireBtn.right - 40 * dp, fireBtn.top - 22 * dp, txt)
        txt.textSize = 15 * dp; txt.color = Color.LTGRAY; c.drawText("/ ${GameActivity.MAG}", fireBtn.right, fireBtn.top - 22 * dp, txt); txt.color = Color.WHITE
        // bullet pips
        p.style = Paint.Style.FILL
        for (i in 0 until GameActivity.MAG) { p.color = if (i < g.ammo && !reloading) Color.rgb(255, 200, 60) else Color.argb(90, 255, 255, 255); val x = fireBtn.right - i * 9 * dp; c.drawRoundRect(x - 5 * dp, fireBtn.top - 14 * dp, x, fireBtn.top - 4 * dp, 2 * dp, 2 * dp, p) }

        // fire buttons
        for (b in listOf(fireBtn)) {
            val pressed = g.triggerDown
            p.style = Paint.Style.FILL
            p.shader = RadialGradient(b.centerX(), b.centerY(), b.width() / 2, Color.argb(if (pressed) 240 else 190, 255, 70, 60), Color.argb(if (pressed) 240 else 190, 150, 10, 20), Shader.TileMode.CLAMP)
            c.drawOval(b, p); p.shader = null
            p.style = Paint.Style.STROKE; p.strokeWidth = 3 * dp; p.color = Color.argb(220, 255, 255, 255); c.drawOval(b, p)
            // bullet icon
            val s = b.width() / 100f; val x0 = b.centerX(); val y0 = b.centerY()
            p.style = Paint.Style.FILL; p.color = Color.WHITE
            val path = Path().apply { moveTo(x0, y0 - 26 * s); quadTo(x0 + 11 * s, y0 - 14 * s, x0 + 10 * s, y0 - 4 * s); lineTo(x0 + 10 * s, y0 + 22 * s); lineTo(x0 - 10 * s, y0 + 22 * s); lineTo(x0 - 10 * s, y0 - 4 * s); quadTo(x0 - 11 * s, y0 - 14 * s, x0, y0 - 26 * s) }
            c.drawPath(path, p); p.color = Color.argb(200, 150, 10, 20); c.drawRect(x0 - 10 * s, y0 + 2 * s, x0 + 10 * s, y0 + 6 * s, p)
        }
        // reload button with progress ring
        p.style = Paint.Style.FILL; p.color = Color.argb(170, 20, 25, 45); c.drawOval(reloadBtn, p)
        p.style = Paint.Style.STROKE; p.strokeWidth = 3 * dp; p.color = Color.argb(200, 255, 255, 255); c.drawOval(reloadBtn, p)
        if (reloading) {
            val f = 1 - (g.reloadUntil - now) / GameActivity.RELOAD_MS.toFloat()
            p.color = Color.rgb(255, 200, 60); p.strokeWidth = 4 * dp; c.drawArc(reloadBtn, -90f, 360 * f, false, p)
        }
        val r = RectF(reloadBtn).apply { inset(18 * dp, 18 * dp) }
        p.color = Color.WHITE; p.strokeWidth = 3 * dp; c.drawArc(r, 30f, 280f, false, p)
        val ax = r.centerX() + r.width() / 2 * cos(Math.toRadians(30.0)).toFloat(); val ay = r.centerY() + r.height() / 2 * sin(Math.toRadians(30.0)).toFloat()
        p.style = Paint.Style.FILL; c.drawPath(Path().apply { moveTo(ax + 6 * dp, ay - 2 * dp); lineTo(ax - 4 * dp, ay - 4 * dp); lineTo(ax + 2 * dp, ay + 6 * dp); close() }, p)
    }

    private fun button(c: Canvas, r: RectF, label: String, color: Int, enabled: Boolean) {
        p.style = Paint.Style.FILL; p.color = if (enabled) color else Color.argb(150, 70, 75, 90)
        c.drawRoundRect(r, r.height() / 2, r.height() / 2, p)
        txt.textAlign = Paint.Align.CENTER; txt.textSize = 18 * dp; c.drawText(label, r.centerX(), r.centerY() + 6 * dp, txt)
    }

    /** Pre-game layer: teams, scan every enemy, then ready. */
    private fun drawScan(c: Canvas, w: Float, h: Float, now: Long) {
        val cx = w / 2
        val tc = GameActivity.TEAM_COLORS
        // team panels
        val top = 130 * dp; val pw = (w - 36 * dp) / 2
        for (t in 0..1) {
            val x0 = 12 * dp + t * (pw + 12 * dp)
            val members = g.hub.players.values.filter { it.team == t }.sortedBy { it.id }
            val ph = 70 * dp + members.size * 20 * dp
            val r = RectF(x0, top, x0 + pw, top + ph); teamBtn[t].set(r)
            val mine = g.myTeam == t
            p.style = Paint.Style.FILL; p.color = Color.argb(if (mine) 200 else 140, 15, 20, 38); c.drawRoundRect(r, 14 * dp, 14 * dp, p)
            p.style = Paint.Style.STROKE; p.strokeWidth = (if (mine) 3f else 1.5f) * dp; p.color = tc[t]; c.drawRoundRect(r, 14 * dp, 14 * dp, p)
            txt.textAlign = Paint.Align.CENTER; txt.textSize = 16 * dp; txt.color = tc[t]
            c.drawText(g.hub.teamNames[t].take(14), r.centerX(), top + 26 * dp, txt)
            renameBtn[t].set(r.right - 40 * dp, top + 4 * dp, r.right - 4 * dp, top + 36 * dp)
            txt.textSize = 15 * dp; txt.color = Color.WHITE; c.drawText("✏", renameBtn[t].centerX(), renameBtn[t].centerY() + 6 * dp, txt)
            txt.textSize = 13 * dp
            members.forEachIndexed { i, m -> c.drawText((if (m.ready) "✔ " else "") + m.name + if (m.id == g.hub.myId) " (شما)" else "", r.centerX(), top + 50 * dp + i * 20 * dp, txt) }
            txt.color = Color.rgb(170, 180, 205); c.drawText(if (mine) "تیم شما" else "لمس = پیوستن", r.centerX(), r.bottom - 8 * dp, txt); txt.color = Color.WHITE
        }
        // enemy chips
        val enemies = g.enemies
        var y = top + 70 * dp + g.hub.players.size.coerceAtLeast(1) * 20 * dp + 14 * dp
        chips.clear()
        if (g.scanTargetId !in enemies.map { it.id }) g.scanTargetId = enemies.firstOrNull { !g.signatures.containsKey(it.id) }?.id ?: enemies.firstOrNull()?.id ?: -1
        txt.textAlign = Paint.Align.CENTER; txt.textSize = 14 * dp
        c.drawText(if (enemies.isEmpty()) "هنوز دشمنی در تیم مقابل نیست" else "دشمنان (برای اسکن انتخاب کنید):", cx, y, txt)
        y += 10 * dp
        var x = 12 * dp
        for (e in enemies) {
            val label = (if (g.signatures.containsKey(e.id)) "✔ " else "◯ ") + e.name
            txt.textSize = 14 * dp; val tw = txt.measureText(label) + 24 * dp
            if (x + tw > w - 12 * dp) { x = 12 * dp; y += 40 * dp }
            val r = RectF(x, y, x + tw, y + 34 * dp); chips += e.id to r
            p.style = Paint.Style.FILL; p.color = if (e.id == g.scanTargetId) tc[e.team] else Color.argb(160, 30, 35, 55); c.drawRoundRect(r, 17 * dp, 17 * dp, p)
            c.drawText(label, r.centerX(), r.centerY() + 5 * dp, txt)
            x += tw + 8 * dp
        }
        // scanning frame
        if (g.scanning) {
            val fr = RectF(cx - w * .3f, h * .42f, cx + w * .3f, h - 210 * dp)
            p.style = Paint.Style.STROKE; p.strokeWidth = 3 * dp; p.color = Color.rgb(25, 200, 255); c.drawRoundRect(fr, 16 * dp, 16 * dp, p)
            val ly = fr.top + fr.height() * ((now % 1400) / 1400f)
            p.style = Paint.Style.FILL; p.shader = LinearGradient(0f, ly - 30 * dp, 0f, ly, Color.TRANSPARENT, Color.argb(200, 25, 200, 255), Shader.TileMode.CLAMP)
            c.drawRect(fr.left, ly - 30 * dp, fr.right, ly, p); p.shader = null
            p.style = Paint.Style.STROKE; p.strokeWidth = 6 * dp
            c.drawArc(RectF(cx - 30 * dp, fr.bottom - 70 * dp, cx + 30 * dp, fr.bottom - 10 * dp), -90f, 360f * g.scanProgress, false, p)
            txt.textSize = 16 * dp; c.drawText(if (g.target == null) "بدن کامل ${g.hub.players[g.scanTargetId]?.name ?: ""} را در کادر بگیرید" else "در حال اسکن ${g.hub.players[g.scanTargetId]?.name ?: ""}…", cx, fr.top - 10 * dp, txt)
        }
        val tName = g.hub.players[g.scanTargetId]?.name ?: ""
        button(c, scanBtn, if (g.scanning) "در حال اسکن…" else if (g.signatures.containsKey(g.scanTargetId)) "🔁 اسکن دوباره $tName" else "📷 اسکن $tName", Color.rgb(25, 140, 255), !g.scanning && g.scanTargetId >= 0)
        val ready = g.hub.me?.ready == true
        button(c, startBtn, if (ready) "منتظر بقیه بازیکنان…" else if (!g.allScanned) "اول همه دشمنان را اسکن کنید" else "✔ آماده‌ام", Color.rgb(30, 170, 90), g.allScanned && !ready)
    }

    private fun drawGun(c: Canvas, w: Float, h: Float, recoil: Float, since: Long) {
        val bob = sin(System.currentTimeMillis() / 400.0).toFloat() * 3 * dp
        c.save()
        c.translate(w * .62f, h * .80f + recoil * 26 * dp + bob)
        c.rotate(-8f - recoil * 10f)
        val s = dp
        // muzzle flash
        if (since < 70) {
            p.style = Paint.Style.FILL
            p.shader = RadialGradient(0f, -10 * s, 46 * s, intArrayOf(Color.argb(255, 255, 255, 220), Color.argb(220, 255, 180, 40), Color.TRANSPARENT), floatArrayOf(0f, .4f, 1f), Shader.TileMode.CLAMP)
            val fl = Path(); for (i in 0 until 10) { val a = i * PI.toFloat() / 5; val r = if (i % 2 == 0) 46 * s else 18 * s; val x = cos(a) * r; val y = -10 * s + sin(a) * r; if (i == 0) fl.moveTo(x, y) else fl.lineTo(x, y) }
            fl.close(); c.drawPath(fl, p); p.shader = null
        }
        p.style = Paint.Style.FILL
        // barrel + slide
        p.shader = LinearGradient(-14 * s, 0f, 14 * s, 0f, intArrayOf(Color.rgb(40, 44, 52), Color.rgb(95, 102, 115), Color.rgb(30, 33, 40)), null, Shader.TileMode.CLAMP)
        c.drawRoundRect(-14 * s, 0f, 14 * s, 150 * s, 6 * s, 6 * s, p)
        p.shader = LinearGradient(-22 * s, 0f, 22 * s, 0f, intArrayOf(Color.rgb(25, 28, 34), Color.rgb(70, 76, 88), Color.rgb(20, 22, 28)), null, Shader.TileMode.CLAMP)
        c.drawRoundRect(-22 * s, 40 * s, 22 * s, 230 * s, 10 * s, 10 * s, p)
        p.shader = null
        // sights + details
        p.color = Color.rgb(15, 16, 20); c.drawRect(-3 * s, -6 * s, 3 * s, 6 * s, p)
        p.color = Color.rgb(255, 90, 60); c.drawCircle(0f, 0f, 2 * s, p)
        p.color = Color.argb(90, 255, 255, 255); for (i in 0 until 6) c.drawRect(-18 * s, (150 + i * 9) * s, 18 * s, (152 + i * 9) * s, p)
        p.color = Color.rgb(25, 200, 255); c.drawRect(-22 * s, 120 * s, -18 * s, 140 * s, p)
        c.restore()
    }
}
