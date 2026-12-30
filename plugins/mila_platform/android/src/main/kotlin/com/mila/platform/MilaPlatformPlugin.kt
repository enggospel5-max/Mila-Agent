package com.mila.platform

import android.Manifest
import android.app.Activity
import android.app.AlarmManager
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.ContactsContract
import android.provider.Settings
import io.flutter.embedding.engine.plugins.FlutterPlugin
import io.flutter.embedding.engine.plugins.activity.ActivityAware
import io.flutter.embedding.engine.plugins.activity.ActivityPluginBinding
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.PluginRegistry

/**
 * Android capability adapter only. All visible app and floating UI stays in Dart.
 */
class MilaPlatformPlugin : FlutterPlugin, MethodChannel.MethodCallHandler,
    ActivityAware, PluginRegistry.RequestPermissionsResultListener {
    companion object {
        private const val CHANNEL = "mila_platform"
        private const val REQUEST_NOTIFICATIONS = 7401
    }

    private var appContext: Context? = null
    private var activity: Activity? = null
    private var channel: MethodChannel? = null
    private var pendingNotificationResult: MethodChannel.Result? = null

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
            "performSystemAction" -> performSystemAction(call, result)
            "getPermissionStatus" -> getPermissionStatus(result)
            "openSystemSettings" -> openSystemSettings(call, result)
            "requestNotificationsPermission" -> requestNotificationsPermission(result)
            "moveHostToBack" -> moveHostToBack(result)
            else -> result.notImplemented()
        }
    }

    private fun performSystemAction(call: MethodCall, result: MethodChannel.Result) {
        val context = appContext
        if (context == null) {
            result.error("PLATFORM_UNAVAILABLE", "Mila's Android bridge is unavailable.", null)
            return
        }

        val action = call.argument<String>("action")?.trim()?.lowercase().orEmpty()
        val target = call.argument<String>("target")?.trim().orEmpty()
        val packageName = call.argument<String>("packageName")?.trim().orEmpty()
        try {
            val intent = when (action) {
                "openurl" -> {
                    val uri = Uri.parse(target)
                    val scheme = uri.scheme?.lowercase().orEmpty()
                    if (scheme !in setOf("http", "https", "mailto")) {
                        result.error("UNSUPPORTED_URL", "Only web and email links can be opened by this action.", null)
                        return
                    }
                    Intent(Intent.ACTION_VIEW, uri)
                }
                "searchweb" -> {
                    if (target.isEmpty()) {
                        result.error("EMPTY_QUERY", "Enter text to search for.", null)
                        return
                    }
                    val encoded = java.net.URLEncoder.encode(target, "UTF-8")
                    Intent(Intent.ACTION_VIEW, Uri.parse("https://www.google.com/search?q=$encoded"))
                }
                "opendialer" -> {
                    val uri = if (target.isEmpty()) Uri.parse("tel:")
                        else Uri.fromParts("tel", target, null)
                    Intent(Intent.ACTION_DIAL, uri)
                }
                "opencontacts" ->
                    Intent(Intent.ACTION_VIEW, ContactsContract.Contacts.CONTENT_URI)
                "openappsettings" -> {
                    val selectedPackage = if (packageName.isEmpty()) context.packageName else packageName
                    if (selectedPackage != context.packageName &&
                        context.packageManager.getLaunchIntentForPackage(selectedPackage) == null) {
                        result.error("APP_NOT_AVAILABLE", "That app is not installed or cannot be opened.", null)
                        return
                    }
                    Intent(
                        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.parse("package:$selectedPackage")
                    )
                }
                else -> {
                    result.error("UNKNOWN_ACTION", "Unsupported system action: $action", null)
                    return
                }
            }.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)

            if (intent.resolveActivity(context.packageManager) == null) {
                result.error("NO_HANDLER", "Android has no app available for this action.", null)
                return
            }
            context.startActivity(intent)
            result.success(true)
        } catch (error: Exception) {
            result.error(
                "SYSTEM_ACTION_FAILED",
                error.message ?: "Android could not complete this action.",
                null
            )
        }
    }

    private fun getPermissionStatus(result: MethodChannel.Result) {
        val context = appContext
        if (context == null) {
            result.error("PLATFORM_UNAVAILABLE", "Mila's Android bridge is unavailable.", null)
            return
        }
        try {
            val power = context.getSystemService(Context.POWER_SERVICE) as PowerManager
            val notifications = context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val alarms = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val batteryUnrestricted = Build.VERSION.SDK_INT < Build.VERSION_CODES.M ||
                power.isIgnoringBatteryOptimizations(context.packageName)
            val notificationsAllowed = Build.VERSION.SDK_INT < 33 ||
                (context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED &&
                    notifications.areNotificationsEnabled())
            val exactAlarmsAllowed = Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
                alarms.canScheduleExactAlarms()
            result.success(mapOf(
                "overlayEnabled" to (Build.VERSION.SDK_INT < Build.VERSION_CODES.M ||
                    Settings.canDrawOverlays(context)),
                "batteryUnrestricted" to batteryUnrestricted,
                "notificationsAllowed" to notificationsAllowed,
                "exactAlarmsAllowed" to exactAlarmsAllowed,
                "manufacturer" to Build.MANUFACTURER.lowercase(),
                "sdkInt" to Build.VERSION.SDK_INT,
                "packageName" to context.packageName
            ))
        } catch (error: Exception) {
            result.error("PERMISSION_STATUS_FAILED", error.message ?: "Android could not check permission status.", null)
        }
    }

    private fun openSystemSettings(call: MethodCall, result: MethodChannel.Result) {
        val context = appContext
        if (context == null) {
            result.error("PLATFORM_UNAVAILABLE", "Mila's Android bridge is unavailable.", null)
            return
        }
        val screen = call.argument<String>("screen")?.lowercase().orEmpty()
        val packageUri = Uri.parse("package:" + context.packageName)
        try {
            val intent = when (screen) {
                "overlay", "display_over_other_apps" ->
                    Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, packageUri)
                "accessibility" -> Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)
                "battery" -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, packageUri)
                } else {
                    Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, packageUri)
                }
                "battery_list" -> Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                "notifications" -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(
                        Settings.EXTRA_APP_PACKAGE, context.packageName
                    )
                } else {
                    Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, packageUri)
                }
                "exact_alarms" -> if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM, packageUri)
                } else {
                    Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, packageUri)
                }
                "autostart" -> if (Build.MANUFACTURER.equals("Xiaomi", true) ||
                    Build.MANUFACTURER.equals("Redmi", true) ||
                    Build.MANUFACTURER.equals("Poco", true)) {
                    Intent("miui.intent.action.OP_AUTO_START")
                } else {
                    Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, packageUri)
                }
                "application", "app" ->
                    Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, packageUri)
                else -> Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, packageUri)
            }.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)

            if (intent.resolveActivity(context.packageManager) == null) {
                val fallback = Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, packageUri)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                context.startActivity(fallback)
            } else {
                context.startActivity(intent)
            }
            result.success(true)
        } catch (error: Exception) {
            result.error("SETTINGS_OPEN_FAILED", error.message ?: "Android could not open that settings page.", null)
        }
    }

    private fun requestNotificationsPermission(result: MethodChannel.Result) {
        val context = appContext
        if (context == null) {
            result.error("PLATFORM_UNAVAILABLE", "Mila's Android bridge is unavailable.", null)
            return
        }
        if (Build.VERSION.SDK_INT < 33 ||
            context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED) {
            result.success(true)
            return
        }
        val host = activity
        if (host == null) {
            result.error("NO_ACTIVITY", "Open Mila's setup screen to grant notification permission.", null)
            return
        }
        if (pendingNotificationResult != null) {
            result.error("PERMISSION_REQUEST_ACTIVE", "A notification permission request is already open.", null)
            return
        }
        pendingNotificationResult = result
        host.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), REQUEST_NOTIFICATIONS)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ): Boolean {
        if (requestCode != REQUEST_NOTIFICATIONS) return false
        pendingNotificationResult?.success(
            grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED
        )
        pendingNotificationResult = null
        return true
    }

    private fun moveHostToBack(result: MethodChannel.Result) {
        val host = activity
        if (host == null) {
            result.error("NO_ACTIVITY", "Mila's setup activity is no longer attached.", null)
            return
        }
        result.success(host.moveTaskToBack(true))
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

    override fun onAttachedToActivity(binding: ActivityPluginBinding) {
        activity = binding.activity
        binding.addRequestPermissionsResultListener(this)
    }

    override fun onDetachedFromActivityForConfigChanges() {
        activity = null
    }

    override fun onReattachedToActivityForConfigChanges(binding: ActivityPluginBinding) {
        onAttachedToActivity(binding)
    }

    override fun onDetachedFromActivity() {
        activity = null
    }

    override fun onDetachedFromEngine(binding: FlutterPlugin.FlutterPluginBinding) {
        channel?.setMethodCallHandler(null)
        channel = null
        activity = null
        appContext = null
        pendingNotificationResult = null
    }
}
