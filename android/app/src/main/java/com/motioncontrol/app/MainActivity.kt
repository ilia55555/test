package com.motioncontrol.app

import android.Manifest
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.Gravity
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.contract.ActivityResultContracts

class MainActivity : ComponentActivity() {
    private enum class Tab(val title: String, val icon: Icon) {
        HOME("خانه", Icon.HOME), GESTURES("حرکت‌ها", Icon.HAND), SETTINGS("تنظیمات", Icon.TUNE)
    }

    private var tab = Tab.HOME
    private lateinit var content: LinearLayout
    private lateinit var scroll: ScrollView
    private lateinit var bar: LinearLayout
    private val permissions: ActivityResultLauncher<Array<String>> =
        registerForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { result ->
            if (result[Manifest.permission.CAMERA] == false && !shouldShowRequestPermissionRationale(Manifest.permission.CAMERA)) {
                openAppInfo() // refused for good; only the settings page can grant it now
            }
            build()
        }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        Store.load(this)
        content = column(16)
        scroll = ScrollView(this).apply { addView(content) }
        bar = row().apply { setBackgroundColor(CARD) }
        val root = column()
        root.setBackgroundColor(BACKGROUND)
        root.addView(scroll, LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f))
        root.full(bar)
        setContentView(root)
    }

    override fun onResume() {
        super.onResume()
        TrackingService.onChange = ::build
        build()
    }

    override fun onPause() {
        TrackingService.onChange = null
        super.onPause()
    }

    private val hasCamera get() = checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED

    private fun build() {
        bar.removeAllViews()
        for (t in Tab.entries) {
            val color = if (t == tab) ACCENT else MUTED
            bar.weighted(column(8).apply {
                gravity = Gravity.CENTER
                addView(ImageView(context).apply { setImageDrawable(icon(t.icon, color)) })
                full(text(t.title, 12f, color).apply { gravity = Gravity.CENTER }, 2)
                setOnClickListener { tab = t; scroll.scrollTo(0, 0); build() }
            })
        }
        content.removeAllViews()
        when (tab) {
            Tab.HOME -> content.home()
            Tab.GESTURES -> content.gestures()
            Tab.SETTINGS -> content.settings()
        }
    }

    /** Applies and saves a change to the active profile. */
    private fun changed() {
        Store.save(this)
        TrackingService.instance?.reload()
        ControlService.instance?.profileChanged()
        build()
    }

    // ---- home ----

    private fun LinearLayout.home() {
        full(text(getString(R.string.app_name), 26f, bold = true).apply { setPadding(dp(6), dp(8), dp(6), dp(12)) })
        power()
        val p = Store.active
        section("حالت استفاده") {
            for (q in Store.profiles) item(
                q.name, summary(q), if (q === p) ACCENT else Color.WHITE,
                end = iconButton(Icon.EDIT, "تغییر نام یا حذف") { editProfile(q) },
            ) { Store.activeId = q.id; changed() }
            item("+ حالت جدید", color = MUTED) {
                askName("نام حالت جدید", "") {
                    val new = Store.everydayPreset().apply { name = it }
                    Store.profiles += new
                    Store.activeId = new.id
                    changed()
                }
            }
        }
        section("نشانگر روی صفحه") {
            toggle("نشانگر (مثل موس)", "با حرکت دست جابه‌جا می‌شود و کلیک همان‌جا انجام می‌شود", p.cursor.enabled) {
                p.cursor.enabled = it
                changed()
            }
            if (p.cursor.enabled) {
                choices("نشانگر با چه چیزی حرکت کند", Pointer.entries, p.cursor.pointer, { it.title }) { p.cursor.pointer = it; changed() }
                slider("سرعت نشانگر", 0.4f, 2.5f, p.cursor.speed) {
                    p.cursor.speed = it
                    Store.save(context)
                    TrackingService.instance?.reload()
                }
                toggle("کلیک با مکث", "اگر نشانگر کمی ثابت بماند، خودش کلیک می‌کند", p.cursor.dwell) { p.cursor.dwell = it; changed() }
            }
        }
        section("هر حرکت چه می‌کند") {
            for (b in p.bindings) item(
                Store.gestureTitle(b.gestureId), lead = thumb(b.gestureId), caption =
                    if (b.action.needsCursor && !p.cursor.enabled) "${b.action.title} (نشانگر خاموش است و کار نمی‌کند)" else b.action.title,
                end = iconButton(Icon.CLOSE, "حذف") { p.bindings.remove(b); changed() },
            ) { pickAction(b.action) { b.action = it; changed() } }
            item("+ افزودن", "یک حرکت انتخاب کنید و بگویید چه کاری انجام دهد", ACCENT) {
                pickGesture(null, ::openRecorder) { g -> pickAction(null) { p.bindings += Binding(Store.newId(), g, it); changed() } }
            }
        }
        section("دکمه‌های ثابت روی صفحه") {
            item("ویرایش دکمه‌ها", "برای بازی: هر حرکت یک نقطهٔ ثابت صفحه را لمس می‌کند. تعداد: ${p.controls.size.fa()}") {
                ControlService.instance?.openEditor() ?: toast("اول سرویس دسترس‌پذیری را روشن کنید")
            }
        }
    }

    private fun summary(p: Profile) = listOfNotNull(
        "نشانگر".takeIf { p.cursor.enabled },
        "${p.bindings.size.fa()} حرکت".takeIf { p.bindings.isNotEmpty() },
        "${p.controls.size.fa()} دکمهٔ ثابت".takeIf { p.controls.isNotEmpty() },
    ).joinToString("، ").ifEmpty { "خالی" }

    /** The on/off card, or whichever permission is still missing. */
    private fun LinearLayout.power() {
        val card = column(20).apply { background = rounded(CARD, 24) }
        val on = TrackingService.instance != null
        fun say(title: String, body: String) {
            card.full(text(title, 19f, bold = true))
            card.full(text(body, 14f, MUTED), 6)
        }
        when {
            !hasCamera -> {
                say("قدم ۱ از ۲: دوربین", "برای دیدن حرکت‌های شما لازم است. تصویر از گوشی خارج نمی‌شود.")
                card.full(button("دادن اجازه", ACCENT) { askCamera() }, 16)
            }
            ControlService.instance == null -> {
                say(
                    "قدم ۲ از ۲: دسترس‌پذیری",
                    "برای لمس صفحه به‌جای شما. در فهرست، «${getString(R.string.app_name)}» را روشن کنید. اگر خاکستری بود، در صفحهٔ " +
                        "اطلاعات برنامه از منوی سه‌نقطه «Allow restricted settings» را بزنید."
                )
                card.full(button("باز کردن تنظیمات", ACCENT) { startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)) }, 16)
                card.full(button("اطلاعات برنامه") { openAppInfo() }, 8)
            }
            on -> {
                say("روشن است", "می‌توانید از اپ خارج شوید. منوی شناور و تصویر شما روی صفحه می‌ماند.")
                card.full(button("خاموش کردن") { TrackingService.stop(context) }, 16)
            }
            else -> {
                say("آماده است", "بعد از روشن شدن، دست را یک ثانیه جلوی دوربین در حالت راحت نگه دارید.")
                card.full(button("روشن کردن", ACCENT) { TrackingService.start(context) }, 16)
            }
        }
        full(card)
    }

    private fun editProfile(p: Profile) = sheet(p.name) { close ->
        item("تغییر نام") { close(); askName("نام حالت", p.name) { p.name = it; changed() } }
        if (Store.profiles.size > 1) item("حذف این حالت", "تنظیماتش هم پاک می‌شود", DANGER) {
            close()
            Store.profiles.remove(p)
            if (Store.activeId == p.id) Store.activeId = Store.profiles[0].id
            changed()
        }
    }

    // ---- gestures ----

    private fun LinearLayout.gestures() {
        full(text("حرکت‌ها", 26f, bold = true).apply { setPadding(dp(6), dp(8), dp(6), dp(12)) })
        val actions = row()
        actions.weighted(button("ضبط با دوربین", ACCENT, ::openRecorder))
        actions.addView(LinearLayout(context), LinearLayout.LayoutParams(dp(8), 1))
        actions.weighted(button("ساخت با نقاط") { createByPoints() })
        full(actions)
        section("حرکت‌های من") {
            if (Store.gestures.isEmpty()) item("هنوز چیزی ضبط نشده", "حرکت‌های آمادهٔ پایین بدون ضبط کار می‌کنند")
            for (g in Store.gestures) {
                val used = Store.usages(g.id)
                item(
                    g.name,
                    "${g.side.title}، ${if (g.isMotion) "حرکت" else "حالت ثابت"} · " +
                        if (used.isEmpty()) "به کاری وصل نیست" else used.joinToString("، ") { it.substringAfter(": ") },
                    lead = thumb(g),
                ) { editGesture(g) }
            }
        }
        section("حرکت‌های آماده (هر دو دست)") { for (b in BuiltIn.entries) item(b.title) }
    }

    private fun createByPoints() = sheet("برای کدام عضو؟") { close ->
        for (side in Side.entries) item(side.title) {
            close()
            editPoints(Templates.create(side, ""), isNew = true) {
                Store.gestures += it
                changed()
                editGesture(it)
            }
        }
    }

    private fun editGesture(g: Gesture) = sheet(g.name) { close ->
        preview(g)
        full(text("${g.side.title} · ${if (g.isMotion) "حرکت (در حال پخش)" else "حالت ثابت"}", 13f, MUTED).apply {
            setPadding(dp(6), dp(8), dp(6), 0)
        })
        section("کاربرد") {
            val used = Store.usages(g.id)
            if (used.isEmpty()) item("به هیچ کاری وصل نیست", color = MUTED)
            used.forEach { item(it) }
            item("+ وصل کردن به یک کار در «${Store.active.name}»", color = ACCENT) {
                close()
                pickAction(null) {
                    Store.active.bindings += Binding(Store.newId(), g.id, it)
                    if (it.needsCursor) Store.active.cursor.enabled = true
                    changed()
                }
            }
        }
        section("تنظیم") {
            slider("آسان‌گیری در تشخیص", 0.1f, 0.6f, g.tolerance) {
                g.tolerance = it
                Store.save(context)
                TrackingService.instance?.reload()
            }
            item("تغییر نام") { close(); askName("نام حرکت", g.name) { g.name = it; changed() } }
            if (g.isMotion) item("ویرایش نقاط", "فقط برای حالت ثابت؛ حرکت را دوباره ضبط کنید", MUTED)
            else item("ویرایش نقاط") { close(); editPoints(g, isNew = false) { changed() } }
            item("حذف", "از همهٔ حالت‌ها هم برداشته می‌شود", DANGER) {
                close()
                Store.deleteGesture(g)
                Store.photo(context, g.id).delete()
                changed()
            }
        }
    }

    private fun openRecorder() {
        if (hasCamera) startActivity(Intent(this, RecordActivity::class.java)) else askCamera()
    }

    // ---- settings ----

    private fun LinearLayout.settings() {
        full(text("تنظیمات", 26f, bold = true).apply { setPadding(dp(6), dp(8), dp(6), 0) })
        fun restart() { Store.save(context); TrackingService.instance?.restartTracker() }
        section("نمایش") {
            toggle("باکس تصویر خودم", "روی همهٔ برنامه‌ها. با کشیدن جابه‌جا و با ضربه بزرگ و کوچک می‌شود", Store.showCamera) {
                Store.showCamera = it
                Store.save(context)
                ControlService.instance?.refreshCamera()
            }
            toggle("نمایش دکمه‌های ثابت", "دایرهٔ دکمه‌ها هنگام بازی دیده شود", Store.showControls) { Store.showControls = it; Store.save(context) }
        }
        section("تشخیص") {
            toggle("جابه‌جایی چپ و راست", "فقط اگر دست‌ها برعکس تشخیص داده شدند", Store.swapHands) { Store.swapHands = it; restart() }
            toggle("پردازش با GPU", "سریع‌تر است؛ اگر اپ بسته شد خاموش کنید", Store.useGpu) { Store.useGpu = it; restart() }
        }
    }

    private fun toast(s: String) = Toast.makeText(this, s, Toast.LENGTH_LONG).show()

    private fun askCamera() = permissions.launch(
        if (Build.VERSION.SDK_INT >= 33) arrayOf(Manifest.permission.CAMERA, Manifest.permission.POST_NOTIFICATIONS)
        else arrayOf(Manifest.permission.CAMERA)
    )

    private fun openAppInfo() =
        startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null)))
}
