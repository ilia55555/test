package com.motioncontrol.app

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.SystemClock
import android.util.Log
import android.widget.Toast
import androidx.lifecycle.LifecycleService

/**
 * Foreground service that owns the camera, so tracking continues while a game is in front.
 * It must be started while the app is visible; Android gives no camera access otherwise.
 */
class TrackingService : LifecycleService() {
    private var tracker: Tracker? = null
    private var trackingBody = false
    lateinit var engine: Engine
        private set
    var frame: Frame? = null
        private set

    override fun onCreate() {
        super.onCreate()
        Store.load(this)
        engine = newEngine()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        super.onStartCommand(intent, flags, startId)
        if (intent?.action == ACTION_STOP) {
            stopSelf()
            return START_NOT_STICKY
        }
        try {
            if (Build.VERSION.SDK_INT >= 30) {
                startForeground(1, notification(), ServiceInfo.FOREGROUND_SERVICE_TYPE_CAMERA)
            } else {
                startForeground(1, notification())
            }
        } catch (e: Exception) {
            Log.e("TrackingService", "foreground", e)
            fail("اجرای سرویس دوربین ممکن نشد: ${e.message}")
            return START_NOT_STICKY
        }
        if (tracker == null) startTracker()
        instance = this
        onChange?.invoke()
        ControlService.instance?.attach(this)
        return START_NOT_STICKY
    }

    /** Picks up edits to the active profile. */
    fun reload() {
        engine = newEngine()
        if (needsBody() != trackingBody) {
            restartTracker()
        }
    }

    /** Picks up changed tracking settings. */
    fun restartTracker() {
        tracker?.stop()
        startTracker()
    }

    private fun startTracker() {
        trackingBody = needsBody()
        tracker = Tracker(this, trackingBody, { f, bitmap ->
            frame = f
            engine.onFrame(f, SystemClock.uptimeMillis())
            ControlService.instance?.onFrame(f, bitmap)
        }, ::fail).also { it.start(this) }
    }

    /** Body tracking costs a second model per frame, so it only runs for profiles that use it. */
    private fun needsBody(): Boolean {
        val p = Store.active
        fun isBody(id: String?) = Store.gestures.any { it.id == id && it.side == Side.BODY }
        return p.cursor.enabled && p.cursor.pointer == Pointer.HEAD || p.bindings.any { isBody(it.gestureId) } ||
            p.controls.any { c ->
                if (c.type == ControlType.JOYSTICK || c.type == ControlType.LOOK) c.pointer == Pointer.HEAD else isBody(c.gestureId)
            }
    }

    private fun newEngine() = Store.active.let { p ->
        Engine(p.controls.map { it.copy() }, Store.gestures.toList(), p.cursor.copy(), p.bindings.toList()) {
            ControlService.instance?.perform(it)
        }
    }

    private fun fail(message: String) {
        Toast.makeText(this, message, Toast.LENGTH_LONG).show()
        stopSelf()
    }

    override fun onDestroy() {
        if (instance === this) instance = null
        ControlService.instance?.detach()
        tracker?.stop()
        super.onDestroy()
        onChange?.invoke()
    }

    private fun notification(): Notification {
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(CHANNEL, getString(R.string.app_name), NotificationManager.IMPORTANCE_LOW)
        )
        val open = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE)
        val stop = PendingIntent.getService(
            this, 1, Intent(this, TrackingService::class.java).setAction(ACTION_STOP), PendingIntent.FLAG_IMMUTABLE
        )
        return Notification.Builder(this, CHANNEL)
            .setSmallIcon(android.R.drawable.ic_menu_camera)
            .setContentTitle("تشخیص حرکت روشن است")
            .setContentIntent(open)
            .addAction(Notification.Action.Builder(null, "خاموش کردن", stop).build())
            .setOngoing(true)
            .build()
    }

    companion object {
        private const val CHANNEL = "tracking"
        private const val ACTION_STOP = "stop"
        var instance: TrackingService? = null
            private set
        /** Lets the open screen follow the service being switched on and off. */
        var onChange: (() -> Unit)? = null

        fun start(c: Context) { c.startForegroundService(Intent(c, TrackingService::class.java)) }
        fun stop(c: Context) { c.stopService(Intent(c, TrackingService::class.java)) }
    }
}
