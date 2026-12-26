package com.flutter.device_screenshot

import android.app.Activity
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.PixelFormat
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.media.Image
import android.media.ImageReader
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.DisplayMetrics
import android.view.Display
import android.view.WindowManager
import androidx.core.content.ContextCompat
import com.flutter.device_screenshot.src.MediaProjectionService
import com.flutter.device_screenshot.src.MediaProjectionSession
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry
import java.io.File
import java.io.FileOutputStream
import java.util.concurrent.atomic.AtomicBoolean

/**
 * MediaProjection capability adapter.
 *
 * The Flutter/Dart runtime owns when capture is requested, how frames are
 * consumed, and all recognition/selection behavior. This plugin only handles
 * Android's consent screen, media-projection foreground service and frame API.
 */
class DeviceScreenshotPlugin : FlutterPlugin,
    MethodChannel.MethodCallHandler,
    ActivityAware,
    PluginRegistry.ActivityResultListener {

    companion object {
        private const val CHANNEL = "device_screenshot"
        private const val REQUEST_MEDIA_PROJECTION = 145758
        private const val CAPTURE_TIMEOUT_MS = 7000L
    }

    private var appContext: Context? = null
    private var activity: Activity? = null
    private var activityBinding: ActivityPluginBinding? = null
    private var channel: MethodChannel? = null
    private var projectionManager: MediaProjectionManager? = null

    private val mainHandler = Handler(Looper.getMainLooper())
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var pendingPermissionTimeout: Runnable? = null
    private var pendingCaptureResult: MethodChannel.Result? = null
    private var pendingCaptureTimeout: Runnable? = null

    private var mediaProjection: MediaProjection? = null
    private var projectionCallback: MediaProjection.Callback? = null
    private var imageReader: ImageReader? = null
    private var virtualDisplay: VirtualDisplay? = null
    private var captureInProgress = AtomicBoolean(false)

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        appContext = binding.applicationContext
        projectionManager = appContext?.getSystemService(
            Context.MEDIA_PROJECTION_SERVICE
        ) as? MediaProjectionManager
        channel = MethodChannel(binding.binaryMessenger, CHANNEL).also {
            it.setMethodCallHandler(this)
        }
        MediaProjectionSession.onReady = { projection ->
            mainHandler.post { handleProjectionReady(projection) }
        }
        MediaProjectionSession.onError = { message ->
            mainHandler.post { completePermissionError("SCREEN_CAPTURE_START_FAILED", message) }
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "checkMediaProjectionService" -> {
                result.success(mediaProjection != null && virtualDisplay != null)
            }

            "requestMediaProjection" -> requestMediaProjection(result)

            "stopMediaProjectionService" -> {
                stopCaptureSession()
                result.success(null)
            }

            "takeScreenshot" -> captureScreen(result)

            else -> result.notImplemented()
        }
    }

    private fun requestMediaProjection(result: MethodChannel.Result) {
        if (mediaProjection != null && virtualDisplay != null) {
            result.success(true)
            return
        }
        val currentActivity = activity
        val manager = projectionManager
        if (currentActivity == null || manager == null) {
            result.error(
                "ACTIVITY_UNAVAILABLE",
                "Open Mila before requesting screen access.",
                null
            )
            return
        }
        if (pendingPermissionResult != null) {
            result.error(
                "REQUEST_IN_PROGRESS",
                "A screen-access request is already open.",
                null
            )
            return
        }

        pendingPermissionResult = result
        try {
            currentActivity.startActivityForResult(
                manager.createScreenCaptureIntent(),
                REQUEST_MEDIA_PROJECTION
            )
        } catch (error: Exception) {
            pendingPermissionResult = null
            result.error(
                "SCREEN_CAPTURE_UNAVAILABLE",
                error.message ?: "Android could not open screen access.",
                null
            )
        }
    }

    override fun onActivityResult(
        requestCode: Int,
        resultCode: Int,
        data: Intent?
    ): Boolean {
        if (requestCode != REQUEST_MEDIA_PROJECTION) return false

        if (resultCode != Activity.RESULT_OK || data == null) {
            pendingPermissionResult?.success(false)
            pendingPermissionResult = null
            return true
        }

        try {
            startProjectionForegroundService(resultCode, data)
            val timeout = Runnable {
                completePermissionError(
                    "SCREEN_CAPTURE_START_FAILED",
                    "Android did not start screen access."
                )
            }
            pendingPermissionTimeout = timeout
            mainHandler.postDelayed(timeout, 15000L)
        } catch (error: Exception) {
            completePermissionError(
                "SCREEN_CAPTURE_START_FAILED",
                error.message ?: "Mila could not start screen access."
            )
        }
        return true
    }

    private fun startProjectionForegroundService(resultCode: Int, resultData: Intent) {
        val context = appContext
            ?: throw IllegalStateException("Mila is not attached to Android.")
        val intent = Intent(context, MediaProjectionService::class.java).apply {
            action = MediaProjectionService.ACTION_START_SERVICE
            putExtra(MediaProjectionService.EXTRA_RESULT_CODE, resultCode)
            putExtra(MediaProjectionService.EXTRA_RESULT_DATA, resultData)
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            ContextCompat.startForegroundService(context, intent)
        } else {
            context.startService(intent)
        }
    }

    private fun handleProjectionReady(projection: MediaProjection) {
        if (pendingPermissionResult == null) {
            try {
                projection.stop()
            } catch (_: Exception) {
            }
            return
        }
        try {
            mediaProjection = projection
            val callback = object : MediaProjection.Callback() {
                override fun onStop() {
                    MediaProjectionSession.clearProjection(projection)
                    releaseCaptureResources(stopProjection = false)
                }
            }
            projectionCallback = callback
            projection.registerCallback(callback, mainHandler)
            createCaptureSurface(projection)

            pendingPermissionTimeout?.let(mainHandler::removeCallbacks)
            pendingPermissionTimeout = null
            val result = pendingPermissionResult
            pendingPermissionResult = null
            result?.success(true)
        } catch (error: Exception) {
            completePermissionError(
                "SCREEN_CAPTURE_START_FAILED",
                error.message ?: "Mila could not prepare the screen capture."
            )
            releaseCaptureResources(stopProjection = true)
        }
    }

    private fun completePermissionError(code: String, message: String) {
        pendingPermissionTimeout?.let(mainHandler::removeCallbacks)
        pendingPermissionTimeout = null
        val result = pendingPermissionResult
        pendingPermissionResult = null
        result?.error(code, message, null)
        val context = appContext
        if (context != null && mediaProjection == null) {
            context.stopService(Intent(context, MediaProjectionService::class.java))
        }
    }

    @Suppress("DEPRECATION")
    private fun createCaptureSurface(projection: MediaProjection) {
        val context = appContext
            ?: throw IllegalStateException("Mila is not attached to Android.")
        val windowManager = context.getSystemService(Context.WINDOW_SERVICE) as WindowManager
        val display = windowManager.defaultDisplay
        val metrics = DisplayMetrics()
        display.getRealMetrics(metrics)

        val width = metrics.widthPixels.coerceAtLeast(1)
        val height = metrics.heightPixels.coerceAtLeast(1)
        val density = metrics.densityDpi.coerceAtLeast(1)

        val reader = ImageReader.newInstance(
            width,
            height,
            PixelFormat.RGBA_8888,
            3
        )
        val displayHandle = projection.createVirtualDisplay(
            "MilaScreenCapture",
            width,
            height,
            density,
            DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR,
            reader.surface,
            null,
            mainHandler
        ) ?: run {
            reader.close()
            throw IllegalStateException("Android could not start the screen capture surface.")
        }

        imageReader = reader
        virtualDisplay = displayHandle
    }

    private fun captureScreen(result: MethodChannel.Result) {
        if (mediaProjection == null || virtualDisplay == null || imageReader == null) {
            result.error(
                "SCREEN_ACCESS_REQUIRED",
                "Enable screen access before selecting or recognising screen content.",
                null
            )
            return
        }
        if (!captureInProgress.compareAndSet(false, true)) {
            result.error(
                "CAPTURE_IN_PROGRESS",
                "A screen frame is already being captured.",
                null
            )
            return
        }

        pendingCaptureResult = result
        val timeout = Runnable {
            completeCaptureError(
                "SCREEN_CAPTURE_TIMEOUT",
                "Android did not return a screen frame."
            )
        }
        pendingCaptureTimeout = timeout
        mainHandler.postDelayed(timeout, CAPTURE_TIMEOUT_MS)

        try {
            imageReader?.setOnImageAvailableListener({ reader ->
                if (pendingCaptureResult == null) return@setOnImageAvailableListener
                var image: Image? = null
                var bitmap: Bitmap? = null
                var output: Bitmap? = null
                try {
                    image = reader.acquireLatestImage()
                    if (image == null) return@setOnImageAvailableListener
                    bitmap = image.toBitmap()
                    output = if (bitmap.width == image.width && bitmap.height == image.height) {
                        bitmap
                    } else {
                        Bitmap.createBitmap(bitmap, 0, 0, image.width, image.height)
                    }

                    val context = appContext
                        ?: throw IllegalStateException("Mila is not attached to Android.")
                    val file = File.createTempFile("mila-screen-", ".png", context.cacheDir)
                    FileOutputStream(file).use { stream ->
                        if (!output.compress(Bitmap.CompressFormat.PNG, 100, stream)) {
                            throw IllegalStateException("The screen frame could not be saved.")
                        }
                        stream.flush()
                    }
                    completeCaptureSuccess(Uri.fromFile(file).path)
                } catch (error: Exception) {
                    completeCaptureError(
                        "SCREEN_CAPTURE_FAILED",
                        error.message ?: "Mila could not read the screen frame."
                    )
                } finally {
                    image?.close()
                    if (output != null && output !== bitmap) output.recycle()
                    bitmap?.recycle()
                    reader.setOnImageAvailableListener(null, null)
                }
            }, mainHandler)
        } catch (error: Exception) {
            completeCaptureError(
                "SCREEN_CAPTURE_FAILED",
                error.message ?: "Mila could not capture this screen."
            )
        }
    }

    private fun completeCaptureSuccess(path: String) {
        val result = pendingCaptureResult ?: return
        pendingCaptureResult = null
        pendingCaptureTimeout?.let(mainHandler::removeCallbacks)
        pendingCaptureTimeout = null
        captureInProgress.set(false)
        result.success(path)
    }

    private fun completeCaptureError(code: String, message: String) {
        val result = pendingCaptureResult ?: return
        pendingCaptureResult = null
        pendingCaptureTimeout?.let(mainHandler::removeCallbacks)
        pendingCaptureTimeout = null
        captureInProgress.set(false)
        imageReader?.setOnImageAvailableListener(null, null)
        result.error(code, message, null)
    }

    private fun Image.toBitmap(): Bitmap {
        val plane = planes.firstOrNull()
            ?: throw IllegalStateException("Android returned an empty screen frame.")
        val buffer = plane.buffer
        val pixelStride = plane.pixelStride
        val rowStride = plane.rowStride
        val rowPadding = rowStride - pixelStride * width
        val paddedWidth = width + rowPadding / pixelStride
        val padded = Bitmap.createBitmap(
            paddedWidth,
            height,
            Bitmap.Config.ARGB_8888
        )
        buffer.rewind()
        padded.copyPixelsFromBuffer(buffer)
        val cropped = Bitmap.createBitmap(padded, 0, 0, width, height)
        if (cropped !== padded) padded.recycle()
        return cropped
    }

    private fun stopCaptureSession() {
        releaseCaptureResources(stopProjection = true)
    }

    private fun releaseCaptureResources(stopProjection: Boolean) {
        pendingCaptureTimeout?.let(mainHandler::removeCallbacks)
        pendingCaptureTimeout = null
        pendingCaptureResult?.let {
            it.error(
                "SCREEN_ACCESS_ENDED",
                "Screen access ended before the frame was captured.",
                null
            )
        }
        pendingCaptureResult = null
        pendingPermissionTimeout?.let(mainHandler::removeCallbacks)
        pendingPermissionTimeout = null
        captureInProgress.set(false)

        imageReader?.setOnImageAvailableListener(null, null)
        virtualDisplay?.release()
        virtualDisplay = null
        imageReader?.close()
        imageReader = null

        val projection = mediaProjection
        val callback = projectionCallback
        mediaProjection = null
        projectionCallback = null
        MediaProjectionSession.clearProjection(projection)
        if (projection != null && callback != null) {
            try {
                projection.unregisterCallback(callback)
            } catch (_: Exception) {
            }
        }
        if (stopProjection && projection != null) {
            try {
                projection.stop()
            } catch (_: Exception) {
            }
        }

        val context = appContext
        if (context != null) {
            try {
                context.stopService(
                    Intent(context, MediaProjectionService::class.java)
                        .setAction(MediaProjectionService.ACTION_STOP_SERVICE)
                )
            } catch (_: Exception) {
            }
        }
    }

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activityBinding = binding
        activity = binding.activity
        binding.addActivityResultListener(this)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activityBinding?.removeActivityResultListener(this)
        activityBinding = null
        activity = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        onAttachedToActivity(binding)
    }

    override fun onDetachedFromActivity() {
        activityBinding?.removeActivityResultListener(this)
        activityBinding = null
        activity = null
        completePermissionError(
            "ACTIVITY_UNAVAILABLE",
            "Mila closed before screen access was approved."
        )
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        stopCaptureSession()
        pendingPermissionTimeout?.let(mainHandler::removeCallbacks)
        pendingPermissionTimeout = null
        pendingPermissionResult?.success(false)
        pendingPermissionResult = null
        MediaProjectionSession.onReady = null
        MediaProjectionSession.onError = null
        channel?.setMethodCallHandler(null)
        channel = null
        appContext = null
        projectionManager = null
    }
}
