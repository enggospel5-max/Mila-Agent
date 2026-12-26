package com.mila.agent

import android.content.ActivityNotFoundException
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Flutter launcher with one Android-owned system share-sheet capability.
 * All product UI, state, tasks and automation execution remain in Dart.
 */
class MainActivity : FlutterActivity() {
    companion object {
        private const val PLATFORM_CHANNEL = "mila.agent/platform"
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            PLATFORM_CHANNEL
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "shareText" -> {
                    val text = call.argument<String>("text")
                    if (text.isNullOrBlank()) {
                        result.error("EMPTY_TEXT", "There is no text to share.", null)
                        return@setMethodCallHandler
                    }

                    val sendIntent = Intent(Intent.ACTION_SEND).apply {
                        type = "text/plain"
                        putExtra(Intent.EXTRA_TEXT, text)
                    }
                    try {
                        startActivity(Intent.createChooser(sendIntent, "Share with"))
                        result.success(true)
                    } catch (_: ActivityNotFoundException) {
                        result.error("NO_SHARE_TARGET", "No app can share this text.", null)
                    } catch (error: Exception) {
                        result.error(
                            "SHARE_FAILED",
                            error.message ?: "Android could not open the share sheet.",
                            null
                        )
                    }
                }
                else -> result.notImplemented()
            }
        }
    }
}
