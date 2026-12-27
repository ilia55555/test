package com.motioncontrol.app

import android.Manifest
import android.app.AlertDialog
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.view.View
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.Switch
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.activity.result.ActivityResultLauncher
import androidx.activity.result.contract.ActivityResultContracts

class MainActivity : ComponentActivity() {
    private lateinit var content: LinearLayout
    private val permissions: ActivityResultLauncher<Array<String>> = registerForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) { result ->
        if (result[Manifest.permission.CAMERA] == false && !shouldShowRequestPermissionRationale(Manifest.permission.CAMERA)) {
            openAppInfo() // refused for good; only the settings page can grant it now
        }
        build()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        Store.load(this)
        content = column(16)
        setContentView(ScrollView(this).apply { addView(content) })
    }

    override fun onResume() {
        super.onResume()
        build()
    }

    private val hasCamera get() = checkSelfPermission(Manifest.permission.CAMERA) == PackageManager.PERMISSION_GRANTED

    private fun build(): Unit = with(content) {
        removeAllViews()
        full(text(getString(R.string.app_name), 24f))

        val service = ControlService.instance
        if (!hasCamera) step("۱. اجازهٔ دوربین", "برای دیدن حرکت‌های شما. تصویر از گوشی خارج نمی‌شود.", "دادن اجازه") { askCamera() }
        if (service == null) {
            step(
                "۲. سرویس دسترس‌پذیری",
                "برای لمس صفحه به‌جای شما. در فهرست، «${getString(R.string.app_name)}» را روشن کنید. اگر خاکستری بود، در " +
                    "صفحهٔ اطلاعات برنامه از منوی سه‌نقطه «Allow restricted settings» را بزنید و دوباره امتحان کنید.",
                "باز کردن تنظیمات"
            ) { startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)) }
            full(button("صفحهٔ اطلاعات برنامه") { openAppInfo() })
        }
        if (hasCamera && service != null) {
            full(button("▶ شروع", ACCENT) {
                TrackingService.start(context)
                Toast.makeText(context, "بازی را باز کنید و در منوی شناور ▶ را بزنید", Toast.LENGTH_LONG).show()
            }, 8)
            full(button("خاموش کردن") { TrackingService.stop(context) })
            full(button("ویرایش جای دکمه‌ها") { service.openEditor() })
        }
        full(button("ثبت و تنظیم حرکت‌ها") {
            if (hasCamera) startActivity(Intent(context, RecordActivity::class.java)) else askCamera()
        })

        full(text("پروفایل‌ها", 18f), 16)
        for (p in Store.profiles.toList()) {
            val row = row()
            row.weighted(button(p.name, if (p.id == Store.activeId) ACCENT else CHIP) {
                Store.activeId = p.id
                changed()
            })
            row.addView(button("نام") { askName(p.name) { p.name = it; changed() } })
            if (Store.profiles.size > 1) row.addView(button("حذف", DANGER) { confirmDelete(p) })
            full(row)
        }
        full(button("+ پروفایل جدید") {
            askName("") {
                val p = Profile(Store.newId(), it, mutableListOf())
                Store.profiles += p
                Store.activeId = p.id
                changed()
            }
        })

        full(text("تنظیمات", 18f), 16)
        toggle("نمایش دکمه‌ها هنگام بازی", Store.showControls) { Store.showControls = it }
        toggle("جابه‌جایی دست چپ و راست (اگر برعکس تشخیص داد)", Store.swapHands) { Store.swapHands = it }
        toggle("پردازش با GPU (اگر اپ بسته شد خاموش کنید)", Store.useGpu) { Store.useGpu = it }
        full(text("دو گزینهٔ آخر بعد از خاموش و شروع دوباره اعمال می‌شوند.", 13f))
    }

    private fun LinearLayout.step(title: String, body: String, action: String, onClick: () -> Unit) {
        val card = column(12).apply { background = rounded(CARD) }
        card.full(text(title, 17f))
        card.full(text(body, 14f))
        card.full(button(action, ACCENT, onClick))
        full(card, 8)
    }

    private fun LinearLayout.toggle(title: String, value: Boolean, set: (Boolean) -> Unit) = full(Switch(context).apply {
        text = title
        layoutDirection = View.LAYOUT_DIRECTION_RTL
        isChecked = value
        dp(8).let { setPadding(it, it, it, it) }
        setOnCheckedChangeListener { _, on -> set(on); Store.save(context) }
    })

    private fun changed() {
        Store.save(this)
        TrackingService.instance?.reload()
        build()
    }

    private fun askCamera() = permissions.launch(
        if (Build.VERSION.SDK_INT >= 33) arrayOf(Manifest.permission.CAMERA, Manifest.permission.POST_NOTIFICATIONS)
        else arrayOf(Manifest.permission.CAMERA)
    )

    private fun openAppInfo() =
        startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null)))

    private fun askName(current: String, onName: (String) -> Unit) {
        val input = EditText(this).apply { setText(current); setSingleLine() }
        AlertDialog.Builder(this).setTitle("نام پروفایل").setView(input)
            .setPositiveButton("تأیید") { _, _ -> input.text.toString().trim().takeIf { it.isNotEmpty() }?.let(onName) }
            .setNegativeButton("انصراف", null).show()
    }

    private fun confirmDelete(p: Profile) {
        AlertDialog.Builder(this).setMessage("پروفایل «${p.name}» حذف شود؟")
            .setPositiveButton("حذف") { _, _ ->
                Store.profiles.remove(p)
                if (Store.activeId == p.id) Store.activeId = Store.profiles[0].id
                changed()
            }
            .setNegativeButton("انصراف", null).show()
    }
}
