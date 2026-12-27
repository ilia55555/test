package com.arduel.game

import android.content.Intent
import android.graphics.Color
import android.graphics.Typeface
import android.os.Bundle
import android.text.InputType
import android.view.Gravity
import android.widget.Button
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import androidx.appcompat.app.AppCompatActivity

class MainActivity : AppCompatActivity() {
    private lateinit var hostsBox: LinearLayout
    private lateinit var nameEdit: EditText
    private var discovery: Discovery? = null
    private val found = linkedMapOf<String, String>()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val dp = resources.displayMetrics.density
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL; setPadding((24 * dp).toInt(), (48 * dp).toInt(), (24 * dp).toInt(), (24 * dp).toInt())
            setBackgroundColor(Color.rgb(12, 16, 30))
        }
        fun title(t: String, size: Float, color: Int = Color.WHITE) = TextView(this).apply {
            text = t; textSize = size; setTextColor(color); gravity = Gravity.CENTER; setPadding(0, (8 * dp).toInt(), 0, (8 * dp).toInt())
        }
        fun bigButton(t: String, color: Int, on: () -> Unit) = Button(this).apply {
            text = t; textSize = 18f; setTextColor(Color.WHITE); setBackgroundColor(color); isAllCaps = false
            setOnClickListener { on() }
            layoutParams = LinearLayout.LayoutParams(-1, (60 * dp).toInt()).apply { topMargin = (12 * dp).toInt() }
        }
        root.addView(title("🎯 AR Duel", 34f).apply { setTypeface(typeface, Typeface.BOLD) })
        root.addView(title("بازی تفنگی واقعیت افزوده دو نفره روی یک وای‌فای", 14f, Color.rgb(160, 175, 210)))
        nameEdit = EditText(this).apply {
            hint = "نام شما"; setText(getPreferences(MODE_PRIVATE).getString("name", "بازیکن ${(10..99).random()}"))
            setTextColor(Color.WHITE); setHintTextColor(Color.GRAY); gravity = Gravity.CENTER
        }
        root.addView(nameEdit)
        root.addView(bigButton("ساخت بازی (میزبان)", Color.rgb(25, 150, 255)) { start(true, null) })
        root.addView(title("بازی‌های پیدا شده در شبکه:", 15f, Color.rgb(160, 175, 210)).apply { setPadding(0, (24 * dp).toInt(), 0, 0) })
        hostsBox = LinearLayout(this).apply { orientation = LinearLayout.VERTICAL }
        root.addView(hostsBox)
        root.addView(title("در حال جستجو…", 13f, Color.GRAY).also { it.tag = "searching" })
        val ipEdit = EditText(this).apply {
            hint = "یا IP میزبان را وارد کنید"; inputType = InputType.TYPE_CLASS_PHONE
            setTextColor(Color.WHITE); setHintTextColor(Color.GRAY); gravity = Gravity.CENTER
        }
        root.addView(ipEdit)
        root.addView(bigButton("اتصال با IP", Color.rgb(80, 90, 130)) { ipEdit.text.toString().trim().takeIf { it.isNotEmpty() }?.let { start(false, it) } })
        root.addView(title(
            "راهنما:\n۱. هر دو گوشی به یک وای‌فای (یا هات‌اسپات یکی از گوشی‌ها) وصل شوند.\n" +
            "۲. یک نفر «ساخت بازی» را بزند و بقیه (هر تعداد) از لیست به بازی بپیوندند و تیم انتخاب کنند.\n" +
            "۳. حریف را در کادر دوربین بگیرید؛ بدنش به‌طور خودکار شناسایی می‌شود.\n" +
            "۴. از هم فاصله بگیرید، علامت وسط صفحه را روی سر یا بدن حریف ببرید و شلیک کنید!", 13f, Color.rgb(190, 200, 225)
        ).apply { gravity = Gravity.START; setPadding(0, (24 * dp).toInt(), 0, 0) })
        setContentView(ScrollView(this).apply { addView(root); setBackgroundColor(Color.rgb(12, 16, 30)) })
    }

    private fun start(host: Boolean, ip: String?) {
        val name = nameEdit.text.toString().trim().ifEmpty { "بازیکن" }
        getPreferences(MODE_PRIVATE).edit().putString("name", name).apply()
        startActivity(Intent(this, GameActivity::class.java).putExtra("host", host).putExtra("ip", ip).putExtra("name", name))
    }

    override fun onResume() {
        super.onResume()
        found.clear(); hostsBox.removeAllViews()
        discovery = Discovery(this) { name, ip ->
            runOnUiThread {
                if (found.put(ip, name) == null) {
                    hostsBox.addView(Button(this).apply {
                        text = "▶ پیوستن به $name  ($ip)"; isAllCaps = false; textSize = 16f
                        setTextColor(Color.WHITE); setBackgroundColor(Color.rgb(40, 170, 100))
                        setOnClickListener { start(false, ip) }
                    })
                }
            }
        }.also { it.start() }
    }

    override fun onPause() { super.onPause(); discovery?.stop(); discovery = null }
}
