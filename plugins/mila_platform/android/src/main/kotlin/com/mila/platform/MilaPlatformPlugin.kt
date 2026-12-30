package com.mila.platform

import android.content.Context
import android.content.Intent
import io.flutter.embedding.engine.plugins.FlutterPlugin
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

    override fun onAttachedToEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        appContext = binding.applicationContext
        channel = MethodChannel(binding.binaryMessenger, CHANNEL).also {
            it.setMethodCallHandler(this)
        }
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "shareText" -> shareText(call, result)
            "getLaunchableApps" -> getLaunchableApps(result)
            "launchApp" -> launchApp(call, result)
            else -> result.notImplemented()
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
            val apps = packageManager.queryIntentActivities(launcherIntent, 0)
                .mapNotNull { resolved ->
                    val packageName = resolved.activityInfo?.packageName ?: return@mapNotNull null
                    if (packageName == context.packageName) return@mapNotNull null
                    val label = resolved.loadLabel(packageManager).toString().trim()
                    if (label.isEmpty()) return@mapNotNull null
                    mapOf("package" to packageName, "label" to label)
                }
                .distinctBy { it["package"] }
                .sortedBy { (it["label"] as String).lowercase() }
            result.success(apps)
        } catch (error: Exception) {
            result.error("APP_LIST_FAILED", error.message ?: "Android could not read the installed app list.", null)
        }
    }

    private fun launchApp(call: MethodCall, result: MethodChannel.Result) {
        val context = appContext
        val packageName = call.argument<String>("packageName")?.trim().orEmpty()
        if (context == null) {
            result.error("PLATFORM_UNAVAILABLE", "Mila's Android bridge is unavailable.", null)
            return
        }
        if (packageName.isEmpty()) {
            result.error("INVALID_PACKAGE", "Choose an installed app first.", null)
            return
        }
        try {
            val packageManager = context.packageManager
            val launcherIntent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
            val isLaunchable = packageManager.queryIntentActivities(launcherIntent, 0).any {
                it.activityInfo?.packageName == packageName
            }
            if (!isLaunchable) {
                result.error("APP_NOT_AVAILABLE", "That app is no longer available to launch.", null)
                return
            }
            val launchIntent = packageManager.getLaunchIntentForPackage(packageName)
            if (launchIntent == null) {
                result.error("APP_NOT_LAUNCHABLE", "Android did not provide a launch activity for that app.", null)
                return
            }
            launchIntent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            context.startActivity(launchIntent)
            result.success(true)
        } catch (error: Exception) {
            result.error("APP_LAUNCH_FAILED", error.message ?: "Android could not open the selected app.", null)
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
