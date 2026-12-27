package com.motioncontrol.app

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Matrix
import android.hardware.display.DisplayManager
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.util.Log
import android.util.Size
import android.view.Display
import androidx.camera.core.CameraSelector
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageProxy
import androidx.camera.core.resolutionselector.ResolutionSelector
import androidx.camera.core.resolutionselector.ResolutionStrategy
import androidx.camera.lifecycle.ProcessCameraProvider
import androidx.core.content.ContextCompat
import androidx.lifecycle.LifecycleOwner
import com.google.mediapipe.framework.image.BitmapImageBuilder
import com.google.mediapipe.framework.image.MPImage
import com.google.mediapipe.tasks.components.containers.NormalizedLandmark
import com.google.mediapipe.tasks.core.BaseOptions
import com.google.mediapipe.tasks.core.Delegate
import com.google.mediapipe.tasks.vision.core.RunningMode
import com.google.mediapipe.tasks.vision.handlandmarker.HandLandmarker
import com.google.mediapipe.tasks.vision.poselandmarker.PoseLandmarker
import java.util.concurrent.Executors

/** Front camera -> MediaPipe -> [Frame]s on the main thread. */
class Tracker(
    private val context: Context,
    private val withBody: Boolean,
    private val onFrame: (Frame, Bitmap) -> Unit,
    private val onError: (String) -> Unit,
) {
    private val swapHands = Store.swapHands
    private val useGpu = Store.useGpu
    private val main = Handler(Looper.getMainLooper())
    private val worker = Executors.newSingleThreadExecutor()
    private var provider: ProcessCameraProvider? = null
    private var analysis: ImageAnalysis? = null
    private var stopped = false

    // Only touched on [worker]: GPU models must run on the thread that created them.
    private var hands: HandLandmarker? = null
    private var pose: PoseLandmarker? = null
    private var lastTime = 0L
    private var failed = false

    fun start(owner: LifecycleOwner) {
        val future = ProcessCameraProvider.getInstance(context)
        future.addListener({
            if (stopped) return@addListener
            try {
                val display = context.getSystemService(DisplayManager::class.java).getDisplay(Display.DEFAULT_DISPLAY)
                val a = ImageAnalysis.Builder()
                    .setResolutionSelector(
                        ResolutionSelector.Builder().setResolutionStrategy(
                            ResolutionStrategy(Size(640, 480), ResolutionStrategy.FALLBACK_RULE_CLOSEST_HIGHER_THEN_LOWER)
                        ).build()
                    )
                    .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
                    .setOutputImageFormat(ImageAnalysis.OUTPUT_IMAGE_FORMAT_RGBA_8888)
                    .setTargetRotation(display.rotation)
                    .build()
                a.setAnalyzer(worker) { image ->
                    // The game may rotate the screen after tracking has started.
                    val rotation = display.rotation
                    main.post { if (!stopped && a.targetRotation != rotation) a.targetRotation = rotation }
                    image.use { process(it) }
                }
                val p = future.get()
                p.unbindAll()
                p.bindToLifecycle(owner, CameraSelector.DEFAULT_FRONT_CAMERA, a)
                provider = p
                analysis = a
            } catch (e: Exception) {
                Log.e(TAG, "camera", e)
                onError("دوربین جلو باز نشد: ${e.message}")
            }
        }, ContextCompat.getMainExecutor(context))
    }

    fun stop() {
        stopped = true
        analysis?.let { it.clearAnalyzer(); provider?.unbind(it) }
        worker.execute {
            hands?.close()
            pose?.close()
        }
        worker.shutdown()
    }

    private fun process(image: ImageProxy) {
        if (failed) return
        try {
            if (hands == null) createModels()
            val m = Matrix().apply {
                postRotate(image.imageInfo.rotationDegrees.toFloat())
                postScale(-1f, 1f) // mirror, so that moving right is right on the screen
            }
            val raw = image.toBitmap()
            val bitmap = Bitmap.createBitmap(raw, 0, 0, raw.width, raw.height, m, true)
            val time = maxOf(lastTime + 1, SystemClock.uptimeMillis())
            lastTime = time
            val mp = BitmapImageBuilder(bitmap).build()
            val frame = detect(mp, time, bitmap.width.toFloat() / bitmap.height)
            main.post { if (!stopped) onFrame(frame, bitmap) }
        } catch (e: Exception) {
            Log.e(TAG, "tracking", e)
            failed = true
            main.post { if (!stopped) onError("تشخیص حرکت متوقف شد: ${e.message}") }
        }
    }

    private fun detect(mp: MPImage, time: Long, aspect: Float): Frame {
        val result = hands!!.detectForVideo(mp, time)
        var left: Track? = null
        var right: Track? = null
        val found = result.landmarks().mapIndexed { i, l ->
            // The model labels hands for a mirrored image, which is what it gets.
            val isRight = (result.handedness()[i][0].categoryName() == "Right") != swapHands
            isRight to Track.hand(flatten(l, aspect))
        }
        if (found.size == 2 && found[0].first == found[1].first) {
            // Both got the same label; in a mirrored image the right hand is normally on the right.
            val sorted = found.sortedBy { it.second.ax }
            left = sorted[0].second
            right = sorted[1].second
        } else {
            for ((isRight, t) in found) if (isRight) right = t else left = t
        }
        val body = pose?.detectForVideo(mp, time)?.landmarks()?.firstOrNull()?.let { l ->
            Track.body(flatten(l, aspect), FloatArray(l.size) { l[it].visibility().orElse(0f) })
        }
        return Frame(time, left, right, body)
    }

    private fun flatten(l: List<NormalizedLandmark>, aspect: Float) = FloatArray(l.size * 3) {
        val p = l[it / 3]
        when (it % 3) {
            0 -> p.x() * aspect
            1 -> p.y()
            else -> p.z() * aspect
        }
    }

    private fun createModels() {
        if (useGpu) {
            try {
                createModels(Delegate.GPU)
                return
            } catch (e: Exception) {
                Log.w(TAG, "GPU not usable, falling back to CPU", e)
                hands?.close()
                hands = null
            }
        }
        createModels(Delegate.CPU)
    }

    private fun createModels(delegate: Delegate) {
        fun base(asset: String) = BaseOptions.builder().setModelAssetPath(asset).setDelegate(delegate).build()
        hands = HandLandmarker.createFromOptions(
            context, HandLandmarker.HandLandmarkerOptions.builder()
                .setBaseOptions(base("hand_landmarker.task")).setRunningMode(RunningMode.VIDEO).setNumHands(2).build()
        )
        if (withBody) pose = PoseLandmarker.createFromOptions(
            context, PoseLandmarker.PoseLandmarkerOptions.builder()
                .setBaseOptions(base("pose_landmarker_lite.task")).setRunningMode(RunningMode.VIDEO).build()
        )
    }

    private companion object { const val TAG = "Tracker" }
}
