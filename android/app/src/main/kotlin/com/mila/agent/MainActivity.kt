package com.mila.agent

import android.content.ComponentName
import android.content.Intent
import android.provider.Settings
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.text.TextUtils
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var milaChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        milaChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "mila/accessibility")
        milaChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "isAccessibilityEnabled" -> result.success(isServiceEnabled())
                "openAccessibilitySettings" -> {
                    startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                    result.success(null)
                }
                "hasOverlayPermission" -> result.success(isServiceEnabled())
                "requestOverlayPermission" -> {
                    if (android.os.Build.VERSION.SDK_INT >= 23 && !Settings.canDrawOverlays(this)) {
                        startActivity(
                            Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION)
                                .setData(android.net.Uri.parse("package:$packageName"))
                        )
                    } else {
                        startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                    }
                    result.success(null)
                }
                else -> {
                    val service = MilaAccessibilityService.current
                    if (service == null) {
                        result.error("ACCESSIBILITY_DISABLED", "Enable Mila Agent in Android Accessibility settings.", null)
                    } else {
                        service.handleBridgeCall(call, result)
                    }
                }
            }
        }
    }

    override fun onResume() {
        super.onResume()
        Handler(Looper.getMainLooper()).postDelayed({
            val preferences = getSharedPreferences("mila_agent_native", MODE_PRIVATE)
            val pending = preferences.getString("pending_picker_result", null)
            if (pending != null) {
                preferences.edit().remove("pending_picker_result").apply()
                milaChannel?.invokeMethod("pickerResult", pending)
            }
        }, 180)
    }

    private fun isServiceEnabled(): Boolean {
        val expected = ComponentName(this, MilaAccessibilityService::class.java)
        val enabled = Settings.Secure.getString(
            contentResolver,
            Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES
        ) ?: return false
        val splitter = TextUtils.SimpleStringSplitter(':')
        splitter.setString(enabled)
        while (splitter.hasNext()) {
            if (ComponentName.unflattenFromString(splitter.next()) == expected) return true
        }
        return false
    }
}
