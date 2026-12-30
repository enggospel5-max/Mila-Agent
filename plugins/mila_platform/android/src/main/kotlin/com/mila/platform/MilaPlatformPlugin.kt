package com.mila.platform

import android.accessibilityservice.AccessibilityService
import android.graphics.Bitmap
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.view.Display
import android.view.accessibility.AccessibilityWindowInfo
import android.content.Context
import android.content.Intent
import io.flutter.embedding.engine.plugins.FlutterPlugin
import java.io.ByteArrayOutputStream
import java.util.concurrent.Executor
import java.util.concurrent.Executors
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Android capability adapter only. Mila's UI, task state, action selection and
 * execution flow remain in Flutter/Dart.
 */
class MilaPlatformPlugin : FlutterPlugin, MethodChannel.MethodCallHandler {
    companion object {
        private const val CHANNEL = "mila_platform"
    }

    private var appContext: Context? = null
    private var channel: MethodChannel? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private val screenshotWorker = Executors.newSingleThreadExecutor()

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        appContext = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, CHANNEL).also {
            it.setMethodCallHandler(this)
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "shareText" -> shareText(call, result)
            "isAccessibilityScreenshotSupported" -> result.success(
                Build.VERSION.SDK_INT >= Build.VERSION_CODES.R && accessibilityService() != null
            )
            "takeAccessibilityScreenshot" -> takeAccessibilityScreenshot(result)
            "getLaunchableApps" -> getLaunchableApps(result)
            "launchApp" -> launchApp(call, result)
            else -> result.notImplemented()
        }
    }


    /**
     * Resolve the singleton owned by flutter_accessibility_service. That plugin
     * already owns the user's single enabled AccessibilityService; this adapter
     * adds the public Android screenshot API without registering a duplicate
     * service or asking for MediaProjection.
     */
    private fun accessibilityService(): AccessibilityService? {
        return try {
            val serviceClass = Class.forName(
                "slayer.accessibility.service.flutter_accessibility_service.AccessibilityListener"
            )
            val instanceField = serviceClass.getDeclaredField("instance")
            instanceField.isAccessible = true
            instanceField.get(null) as? AccessibilityService
        } catch (_: Throwable) {
            null
        }
    }

    private fun takeAccessibilityScreenshot(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
            result.error(
                "ACCESSIBILITY_SCREENSHOT_UNSUPPORTED",
                "Accessibility screenshots require Android 11 or newer.",
                null
            )
            return
        }
        val service = accessibilityService()
        if (service == null) {
            result.error(
                "ACCESSIBILITY_NOT_CONNECTED",
                "Mila Accessibility is not connected.",
                null
            )
            return
        }

        val callbackExecutor = Executor { command -> mainHandler.post(command) }
        val callback = object : AccessibilityService.TakeScreenshotCallback {
            override fun onSuccess(screenshot: AccessibilityService.ScreenshotResult) {
                encodeScreenshot(screenshot, result)
            }

            override fun onFailure(errorCode: Int) {
                result.error(
                    "ACCESSIBILITY_SCREENSHOT_FAILED",
                    "Android Accessibility screenshot failed (code $errorCode).",
                    errorCode
                )
            }
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            val targetWindowId = try {
                service.windows.firstOrNull { window ->
                    window.type == AccessibilityWindowInfo.TYPE_APPLICATION &&
                        (window.isActive || window.isFocused) &&
                        window.root?.packageName?.toString() != service.packageName
                }?.id
            } catch (_: Throwable) {
                null
            }
            if (targetWindowId != null) {
                val windowCallback = object : AccessibilityService.TakeScreenshotCallback {
                    override fun onSuccess(screenshot: AccessibilityService.ScreenshotResult) {
                        encodeScreenshot(screenshot, result)
                    }

                    override fun onFailure(errorCode: Int) {
                        // The active application window may not expose a window capture;
                        // fall back to the AccessibilityService display capture API.
                        service.takeScreenshot(Display.DEFAULT_DISPLAY, callbackExecutor, callback)
                    }
                }
                service.takeScreenshotOfWindow(targetWindowId, callbackExecutor, windowCallback)
                return
            }
        }
        service.takeScreenshot(Display.DEFAULT_DISPLAY, callbackExecutor, callback)
    }

    private fun encodeScreenshot(
        screenshot: AccessibilityService.ScreenshotResult,
        result: MethodChannel.Result
    ) {
        screenshotWorker.execute {
            var hardwareBitmap: Bitmap? = null
            var bitmap: Bitmap? = null
            try {
                val hardwareBuffer = screenshot.hardwareBuffer
                hardwareBitmap = Bitmap.wrapHardwareBuffer(hardwareBuffer, screenshot.colorSpace)
                    ?: throw IllegalStateException("Android returned an empty screenshot.")
                bitmap = hardwareBitmap.copy(Bitmap.Config.ARGB_8888, false)
                    ?: throw IllegalStateException("Could not convert the screenshot.")
                val output = ByteArrayOutputStream()
                if (!bitmap.compress(Bitmap.CompressFormat.JPEG, 92, output)) {
                    throw IllegalStateException("Could not encode the screenshot.")
                }
                val bytes = output.toByteArray()
                mainHandler.post { result.success(bytes) }
            } catch (error: Throwable) {
                val message = error.message ?: "Could not read the Accessibility screenshot."
                mainHandler.post {
                    result.error("ACCESSIBILITY_SCREENSHOT_ENCODING_FAILED", message, null)
                }
            } finally {
                bitmap?.recycle()
                hardwareBitmap?.recycle()
                try {
                    screenshot.hardwareBuffer.close()
                } catch (_: Throwable) {
                }
            }
        }
    }

    private fun getLaunchableApps(result: MethodChannel.Result) {
        val context = appContext
        if (context == null) {
            result.error("PLATFORM_UNAVAILABLE", "Mila's Android bridge is unavailable.", null)
            return
        }
        try {
            val packageManager = context.packageManager
            val launcherIntent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
            val applications = packageManager.queryIntentActivities(launcherIntent, 0)
                .mapNotNull { info ->
                    val activity = info.activityInfo ?: return@mapNotNull null
                    if (activity.packageName == context.packageName) return@mapNotNull null
                    mapOf(
                        "package" to activity.packageName,
                        "label" to info.loadLabel(packageManager).toString()
                    )
                }
                .distinctBy { it["package"] }
                .sortedBy { it["label"].toString().lowercase() }
            result.success(applications)
        } catch (error: Exception) {
            result.error("APP_LIST_FAILED", error.message ?: "Could not read installed apps.", null)
        }
    }

    private fun launchApp(call: MethodCall, result: MethodChannel.Result) {
        val context = appContext
        val packageName = call.argument<String>("package")?.trim().orEmpty()
        if (context == null || packageName.isEmpty()) {
            result.error("INVALID_APP", "Choose an installed app first.", null)
            return
        }
        try {
            val launchIntent = context.packageManager.getLaunchIntentForPackage(packageName)
            if (launchIntent == null) {
                result.error("APP_NOT_LAUNCHABLE", "This app does not expose a launch screen.", packageName)
                return
            }
            launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            context.startActivity(launchIntent)
            result.success(null)
        } catch (error: Exception) {
            result.error("APP_LAUNCH_FAILED", error.message ?: "Android could not launch this app.", packageName)
        }
    }

    private fun shareText(call: MethodCall, result: MethodChannel.Result) {
        val context = appContext
        val text = call.argument<String>("text")?.trim().orEmpty()
        if (context == null) {
            result.error("PLATFORM_UNAVAILABLE", "Mila's Android bridge is unavailable.", null)
            return
        }
        if (text.isEmpty()) {
            result.error("EMPTY_SHARE", "There is no text to share.", null)
            return
        }

        try {
            val sendIntent = Intent(Intent.ACTION_SEND).apply {
                type = "text/plain"
                putExtra(Intent.EXTRA_TEXT, text)
                call.argument<String>("subject")?.takeIf { it.isNotBlank() }?.let {
                    putExtra(Intent.EXTRA_SUBJECT, it)
                }
            }
            val title = call.argument<String>("title")?.takeIf { it.isNotBlank() } ?: "Share"
            val chooser = Intent.createChooser(sendIntent, title).apply {
                addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            }
            context.startActivity(chooser)
            result.success(null)
        } catch (error: Exception) {
            result.error(
                "SHARE_FAILED",
                error.message ?: "Android could not open the sharing sheet.",
                null
            )
        }
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
        channel = null
        appContext = null
    }
}
