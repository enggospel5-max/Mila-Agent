package com.mila.agent

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Path
import android.graphics.PixelFormat
import android.graphics.Rect
import android.hardware.display.DisplayManager
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import android.view.Display
import android.view.Gravity
import android.view.WindowManager
import android.view.accessibility.AccessibilityEvent
import android.view.accessibility.AccessibilityNodeInfo
import android.widget.Toast
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterView
import io.flutter.embedding.android.TransparencyMode
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.util.Base64

class MilaAccessibilityService : AccessibilityService() {
    companion object {
        @Volatile
        var current: MilaAccessibilityService? = null
            private set
    }

    private data class NodeMatch(
        val path: List<Int>,
        val bounds: Rect,
        val node: AccessibilityNodeInfo,
        val depth: Int,
    )

    private var overlayEngine: FlutterEngine? = null
    private var overlayView: FlutterView? = null
    private var overlayParams: WindowManager.LayoutParams? = null
    private var overlayIsPicker = false
    private var activeTaskId: String? = null
    private val mainHandler = Handler(Looper.getMainLooper())

    private val windowManager: WindowManager
        get() = getSystemService(WINDOW_SERVICE) as WindowManager

    override fun onServiceConnected() {
        super.onServiceConnected()
        current = this
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {
        // The active accessibility window is queried on demand to avoid retaining screen content.
    }

    override fun onInterrupt() = Unit

    override fun onDestroy() {
        removeFlutterOverlay()
        if (current === this) current = null
        super.onDestroy()
    }

    fun handleBridgeCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "getLaunchableApps" -> result.success(getLaunchableApps())
            "launchApp" -> launchApp(call.argument<String>("packageName"), result)
            "getVisibleNodes" -> result.success(getVisibleNodes())
            "performNodeAction" -> result.success(performNodeAction(call))
            "dispatchGesture" -> result.success(dispatchGesture(call))
            "globalAction" -> result.success(performGlobalAction(call.argument<String>("action") ?: "back"))
            "captureScreen" -> captureScreen(result)
            "startPicker" -> {
                showFlutterOverlay("pickerMain", picker = true)
                result.success(true)
            }
            "startFloatingController" -> {
                activeTaskId = call.argument<String>("taskId")
                showFlutterOverlay("floatingMain", picker = false)
                result.success(true)
            }
            "stopFloatingController", "closeOverlay" -> {
                removeFlutterOverlay()
                result.success(true)
            }
            "completePicker" -> {
                val selection = call.arguments as? Map<*, *>
                if (selection == null) {
                    result.error("BAD_SELECTION", "Picker result is missing.", null)
                } else {
                    completePicker(selection)
                    result.success(true)
                }
            }
            "cancelPicker" -> {
                removeFlutterOverlay()
                returnToMila()
                result.success(true)
            }
            "pickNodeAt" -> {
                val x = call.argument<Double>("x") ?: 0.0
                val y = call.argument<Double>("y") ?: 0.0
                result.success(pickNodeAt(x, y))
            }
            "overlayContext" -> result.success(mapOf("taskId" to activeTaskId))
            "moveOverlay" -> {
                moveOverlay(
                    call.argument<Double>("dx") ?: 0.0,
                    call.argument<Double>("dy") ?: 0.0,
                )
                result.success(true)
            }
            "resizeOverlay" -> {
                resizeOverlay(call.argument<Boolean>("collapsed") ?: false)
                result.success(true)
            }
            else -> result.notImplemented()
        }
    }

    private fun getLaunchableApps(): List<Map<String, String>> {
        val intent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        val matches = packageManager.queryIntentActivities(intent, 0)
        return matches
            .mapNotNull { resolve ->
                val activity = resolve.activityInfo ?: return@mapNotNull null
                val label = resolve.loadLabel(packageManager)?.toString()?.trim().orEmpty()
                if (label.isEmpty()) return@mapNotNull null
                mapOf(
                    "label" to label,
                    "packageName" to activity.packageName,
                )
            }
            .distinctBy { it["packageName"] }
            .sortedBy { it["label"]?.lowercase() }
    }

    private fun launchApp(packageName: String?, result: MethodChannel.Result) {
        if (packageName.isNullOrBlank()) {
            result.error("MISSING_PACKAGE", "Choose an app first.", null)
            return
        }
        val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
        if (launchIntent == null) {
            result.error("APP_NOT_FOUND", "This app cannot be launched.", null)
            return
        }
        launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        startActivity(launchIntent)
        result.success(true)
    }

    private fun getVisibleNodes(): List<Map<String, Any?>> {
        val root = rootInActiveWindow ?: return emptyList()
        val output = mutableListOf<Map<String, Any?>>()
        collectNodes(root, emptyList(), 0, output)
        return output
    }

    private fun collectNodes(
        node: AccessibilityNodeInfo,
        path: List<Int>,
        depth: Int,
        output: MutableList<Map<String, Any?>>,
    ) {
        if (output.size >= 650 || depth > 18) return
        val text = node.text?.toString().orEmpty()
        val description = node.contentDescription?.toString().orEmpty()
        if (text.isNotBlank() || description.isNotBlank() || node.isClickable || node.isEditable) {
            val bounds = Rect()
            node.getBoundsInScreen(bounds)
            output.add(
                mapOf(
                    "text" to text,
                    "description" to description,
                    "viewId" to node.viewIdResourceName,
                    "role" to node.className?.toString().orEmpty(),
                    "packageName" to node.packageName?.toString().orEmpty(),
                    "clickable" to node.isClickable,
                    "editable" to node.isEditable,
                    "scrollable" to node.isScrollable,
                    "selected" to node.isSelected,
                    "bounds" to rectToLogicalMap(bounds),
                    "nodePath" to path,
                ),
            )
        }
        for (index in 0 until node.childCount) {
            val child = node.getChild(index) ?: continue
            collectNodes(child, path + index, depth + 1, output)
        }
    }

    private fun pickNodeAt(logicalX: Double, logicalY: Double): Map<String, Any?>? {
        val root = rootInActiveWindow ?: return null
        val density = resources.displayMetrics.density.coerceAtLeast(1f)
        val px = (logicalX * density).toInt()
        val py = (logicalY * density).toInt()
        val match = findNodeAt(root, px, py, emptyList(), 0) ?: return null
        val node = match.node
        val text = node.text?.toString().orEmpty()
        val description = node.contentDescription?.toString().orEmpty()
        val label = when {
            description.isNotBlank() -> description
            text.isNotBlank() -> text
            !node.viewIdResourceName.isNullOrBlank() -> node.viewIdResourceName!!.substringAfterLast('/')
            else -> node.className?.toString()?.substringAfterLast('.') ?: "Selected element"
        }
        return mapOf(
            "label" to label.take(70),
            "packageName" to node.packageName?.toString().orEmpty(),
            "text" to text,
            "viewId" to node.viewIdResourceName,
            "role" to node.className?.toString().orEmpty(),
            "bounds" to rectToLogicalMap(match.bounds),
            "nodePath" to match.path,
            "isVisual" to false,
        )
    }

    private fun findNodeAt(
        node: AccessibilityNodeInfo,
        x: Int,
        y: Int,
        path: List<Int>,
        depth: Int,
    ): NodeMatch? {
        if (depth > 20) return null
        val bounds = Rect()
        node.getBoundsInScreen(bounds)
        if (!bounds.contains(x, y)) return null

        var best: NodeMatch? = null
        for (index in 0 until node.childCount) {
            val child = node.getChild(index) ?: continue
            val candidate = findNodeAt(child, x, y, path + index, depth + 1)
            if (candidate != null && (best == null || candidate.bounds.width() * candidate.bounds.height() <
                    best.bounds.width() * best.bounds.height())) {
                best = candidate
            }
        }
        if (best != null) return best
        return NodeMatch(path, bounds, node, depth)
    }

    private fun rectToLogicalMap(rect: Rect): Map<String, Double> {
        val density = resources.displayMetrics.density.coerceAtLeast(1f)
        return mapOf(
            "left" to rect.left / density,
            "top" to rect.top / density,
            "right" to rect.right / density,
            "bottom" to rect.bottom / density,
        )
    }

    private fun performNodeAction(call: MethodCall): Boolean {
        val path = call.argument<List<Int>>("path") ?: emptyList()
        val action = call.argument<String>("action") ?: "click"
        val target = call.argument<Map<*, *>>("target")
        val root = rootInActiveWindow
        val pathNode = if (root != null && path.isNotEmpty()) findByPath(root, path) else null
        val node = when {
            pathNode != null && matchesSavedTarget(pathNode, target) -> pathNode
            root != null -> findBySemanticIdentity(root, target) ?: pathNode
            else -> pathNode
        }

        val hasSemanticIdentity = target?.let {
            !((it["packageName"] as? String).isNullOrBlank()) ||
                !((it["viewId"] as? String).isNullOrBlank()) ||
                !((it["text"] as? String).isNullOrBlank())
        } ?: false

        if (node == null && hasSemanticIdentity) {
            // A semantic target disappeared. Do not tap its old screen position.
            return false
        }

        if (node != null) {
            when (action) {
                "click" -> if (node.performAction(AccessibilityNodeInfo.ACTION_CLICK)) return true
                "doubleClick" -> {
                    val first = node.performAction(AccessibilityNodeInfo.ACTION_CLICK)
                    if (first) {
                        mainHandler.postDelayed({
                            val freshRoot = rootInActiveWindow
                            val fresh = freshRoot?.let {
                                findNodeBySemanticIdentity(it, target)
                                    ?: if (path.isNotEmpty()) findByPath(it, path) else null
                            }
                            fresh?.performAction(AccessibilityNodeInfo.ACTION_CLICK)
                        }, 130)
                        return true
                    }
                }
                "longClick" -> if (node.performAction(AccessibilityNodeInfo.ACTION_LONG_CLICK)) return true
                "scrollForward" -> if (node.performAction(AccessibilityNodeInfo.ACTION_SCROLL_FORWARD)) return true
                "scrollBackward" -> if (node.performAction(AccessibilityNodeInfo.ACTION_SCROLL_BACKWARD)) return true
                "setText" -> {
                    val value = call.argument<String>("text") ?: ""
                    val arguments = Bundle().apply {
                        putCharSequence(AccessibilityNodeInfo.ACTION_ARGUMENT_SET_TEXT_CHARSEQUENCE, value)
                    }
                    if (node.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, arguments)) return true
                    node.performAction(AccessibilityNodeInfo.ACTION_FOCUS)
                    return node.performAction(AccessibilityNodeInfo.ACTION_SET_TEXT, arguments)
                }
            }
        }

        // Visual-area targets have no semantic node; exposed elements that do not
        // support an accessibility action may also use their selected bounds.
        val rawBounds = call.argument<Map<*, *>>("bounds")
        if (rawBounds != null) {
            val left = (rawBounds["left"] as? Number)?.toDouble() ?: 0.0
            val top = (rawBounds["top"] as? Number)?.toDouble() ?: 0.0
            val right = (rawBounds["right"] as? Number)?.toDouble() ?: 0.0
            val bottom = (rawBounds["bottom"] as? Number)?.toDouble() ?: 0.0
            val x = (left + right) / 2
            val y = (top + bottom) / 2
            val hold = if (action == "longClick") 700L else 70L
            return dispatchNormalizedGesture(x, y, x, y, hold)
        }
        return false
    }

    private fun matchesSavedTarget(node: AccessibilityNodeInfo, target: Map<*, *>?): Boolean {
        if (target == null) return true
        val expectedPackage = target["packageName"] as? String ?: ""
        val expectedViewId = target["viewId"] as? String ?: ""
        val expectedText = target["text"] as? String ?: ""
        val expectedLabel = target["label"] as? String ?: ""
        val expectedRole = target["role"] as? String ?: ""

        val actualPackage = node.packageName?.toString().orEmpty()
        val actualViewId = node.viewIdResourceName.orEmpty()
        val actualText = node.text?.toString().orEmpty()
        val actualDescription = node.contentDescription?.toString().orEmpty()
        val actualRole = node.className?.toString().orEmpty()

        if (expectedPackage.isNotBlank() && actualPackage != expectedPackage) return false
        if (expectedViewId.isNotBlank()) return actualViewId == expectedViewId
        if (expectedText.isNotBlank()) return actualText == expectedText
        if (expectedLabel.isNotBlank() && actualDescription.isNotBlank()) {
            return actualDescription == expectedLabel
        }
        return expectedRole.isBlank() || actualRole == expectedRole
    }

    private fun findNodeBySemanticIdentity(
        root: AccessibilityNodeInfo,
        target: Map<*, *>?,
    ): AccessibilityNodeInfo? {
        if (target == null) return null
        val expectedPackage = target["packageName"] as? String ?: ""
        val expectedViewId = target["viewId"] as? String ?: ""
        val expectedText = target["text"] as? String ?: ""
        val expectedLabel = target["label"] as? String ?: ""
        if (expectedViewId.isBlank() && expectedText.isBlank() && expectedLabel.isBlank()) {
            return null
        }

        var bestNode: AccessibilityNodeInfo? = null
        var bestScore = 0

        fun visit(node: AccessibilityNodeInfo, depth: Int) {
            if (depth > 22) return
            val packageName = node.packageName?.toString().orEmpty()
            if (expectedPackage.isBlank() || packageName == expectedPackage) {
                val viewId = node.viewIdResourceName.orEmpty()
                val text = node.text?.toString().orEmpty()
                val description = node.contentDescription?.toString().orEmpty()
                var score = 0
                if (expectedViewId.isNotBlank() && viewId == expectedViewId) score += 8
                if (expectedText.isNotBlank() && text == expectedText) score += 6
                if (expectedLabel.isNotBlank() && description == expectedLabel) score += 6
                if (score > bestScore) {
                    bestScore = score
                    bestNode = node
                }
            }
            for (index in 0 until node.childCount) {
                val child = node.getChild(index) ?: continue
                visit(child, depth + 1)
            }
        }

        visit(root, 0)
        return bestNode
    }

    private fun findByPath(root: AccessibilityNodeInfo, path: List<Int>): AccessibilityNodeInfo? {
        var node = root
        for (index in path) {
            if (index !in 0 until node.childCount) return null
            node = node.getChild(index) ?: return null
        }
        return node
    }

    private fun dispatchGesture(call: MethodCall): Boolean {
        val start = call.argument<List<Double>>("start") ?: return false
        val end = call.argument<List<Double>>("end") ?: return false
        if (start.size < 2 || end.size < 2) return false
        val duration = (call.argument<Int>("durationMs") ?: 250).toLong().coerceIn(60L, 10000L)
        return dispatchNormalizedGesture(start[0], start[1], end[0], end[1], duration)
    }

    private fun dispatchNormalizedGesture(
        startX: Double,
        startY: Double,
        endX: Double,
        endY: Double,
        duration: Long,
    ): Boolean {
        val metrics = resources.displayMetrics
        val width = metrics.widthPixels.toFloat()
        val height = metrics.heightPixels.toFloat()
        val path = Path().apply {
            moveTo((startX.coerceIn(0.0, 1.0) * width), (startY.coerceIn(0.0, 1.0) * height))
            lineTo((endX.coerceIn(0.0, 1.0) * width), (endY.coerceIn(0.0, 1.0) * height))
        }
        val gesture = GestureDescription.Builder()
            .addStroke(GestureDescription.StrokeDescription(path, 0, duration))
            .build()
        return dispatchGesture(gesture, null, null)
    }

    private fun captureScreen(result: MethodChannel.Result) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
            result.error("SCREENSHOT_UNAVAILABLE", "Visual capture requires Android 11 or later.", null)
            return
        }
        takeScreenshot(Display.DEFAULT_DISPLAY, mainExecutor, object : TakeScreenshotCallback {
            override fun onSuccess(screenshot: ScreenshotResult) {
                try {
                    val hardwareBuffer = screenshot.hardwareBuffer
                    val hardwareBitmap = Bitmap.wrapHardwareBuffer(hardwareBuffer, screenshot.colorSpace)
                    hardwareBuffer.close()
                    val bitmap = hardwareBitmap?.copy(Bitmap.Config.ARGB_8888, false)
                    hardwareBitmap?.recycle()
                    if (bitmap == null) {
                        result.error("SCREENSHOT_FAILED", "Android did not provide a screen frame.", null)
                        return
                    }
                    val bytes = ByteArrayOutputStream()
                    bitmap.compress(Bitmap.CompressFormat.PNG, 100, bytes)
                    bitmap.recycle()
                    val encoded = Base64.getEncoder().encodeToString(bytes.toByteArray())
                    result.success(encoded)
                } catch (error: Exception) {
                    result.error("SCREENSHOT_FAILED", error.message, null)
                }
            }

            override fun onFailure(errorCode: Int) {
                result.error("SCREENSHOT_BLOCKED", "The target app did not allow screen capture (code $errorCode).", null)
            }
        })
    }

    private fun showFlutterOverlay(entryPoint: String, picker: Boolean) {
        removeFlutterOverlay()
        try {
            val loader = FlutterInjector.instance().flutterLoader()
            if (!loader.initialized()) {
                loader.startInitialization(this)
                loader.ensureInitializationComplete(this, null)
            }

            val engine = FlutterEngine(this)
            val accessibilityChannel = MethodChannel(
                engine.dartExecutor.binaryMessenger,
                "mila/accessibility",
            )
            accessibilityChannel.setMethodCallHandler { call, result ->
                handleBridgeCall(call, result)
            }

            engine.dartExecutor.executeDartEntrypoint(
                DartExecutor.DartEntrypoint(loader.findAppBundlePath(), entryPoint),
            )

            val view = FlutterView(this, TransparencyMode.transparent)
            view.setBackgroundColor(android.graphics.Color.TRANSPARENT)
            view.attachToFlutterEngine(engine)

            val params = WindowManager.LayoutParams(
                if (picker) WindowManager.LayoutParams.MATCH_PARENT else dp(286),
                if (picker) WindowManager.LayoutParams.MATCH_PARENT else dp(300),
                WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                    WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS or
                    WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL,
                PixelFormat.TRANSLUCENT,
            ).apply {
                gravity = Gravity.TOP or Gravity.START
                x = dp(12)
                y = dp(110)
            }

            overlayEngine = engine
            overlayView = view
            overlayParams = params
            overlayIsPicker = picker
            windowManager.addView(view, params)
            engine.lifecycleChannel.appIsResumed()
        } catch (error: Exception) {
            removeFlutterOverlay()
            Toast.makeText(this, "Mila overlay could not start: ${error.message}", Toast.LENGTH_LONG).show()
        }
    }

    private fun moveOverlay(dx: Double, dy: Double) {
        val view = overlayView ?: return
        val params = overlayParams ?: return
        val density = resources.displayMetrics.density
        params.x = (params.x + dx * density).toInt()
        params.y = (params.y + dy * density).toInt()
        try {
            windowManager.updateViewLayout(view, params)
        } catch (_: Exception) {
            // The view may have been removed during a rapid close gesture.
        }
    }

    private fun resizeOverlay(collapsed: Boolean) {
        if (overlayIsPicker) return
        val view = overlayView ?: return
        val params = overlayParams ?: return
        params.width = dp(if (collapsed) 68 else 286)
        params.height = dp(if (collapsed) 68 else 300)
        try {
            windowManager.updateViewLayout(view, params)
        } catch (_: Exception) {
            // Ignore a close/resize race.
        }
    }

    private fun removeFlutterOverlay() {
        val view = overlayView
        if (view != null) {
            try {
                windowManager.removeView(view)
            } catch (_: Exception) {
                // The system can detach accessibility overlays when the service is disabled.
            }
            try {
                view.detachFromFlutterEngine()
            } catch (_: Exception) {
                // FlutterView may already have detached with its window.
            }
        }
        overlayView = null
        overlayParams = null
        overlayEngine?.lifecycleChannel?.appIsPaused()
        overlayEngine?.destroy()
        overlayEngine = null
        overlayIsPicker = false
    }

    private fun completePicker(selection: Map<*, *>) {
        val serialized = JSONObject(selection).toString()
        getSharedPreferences("mila_agent_native", MODE_PRIVATE)
            .edit()
            .putString("pending_picker_result", serialized)
            .apply()
        removeFlutterOverlay()
        returnToMila()
    }

    private fun returnToMila() {
        val intent = Intent(this, MainActivity::class.java).apply {
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        }
        startActivity(intent)
    }

    private fun dp(value: Int): Int =
        (value * resources.displayMetrics.density).toInt()

    private fun performGlobalAction(action: String): Boolean = when (action) {
        "back" -> performGlobalAction(GLOBAL_ACTION_BACK)
        "home" -> performGlobalAction(GLOBAL_ACTION_HOME)
        "recents" -> performGlobalAction(GLOBAL_ACTION_RECENTS)
        "notifications" -> performGlobalAction(GLOBAL_ACTION_NOTIFICATIONS)
        else -> false
    }
}
