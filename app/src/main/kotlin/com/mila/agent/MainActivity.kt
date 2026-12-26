package com.mila.agent

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Flutter launcher with Android system share and web-link intents.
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
                "openUrl" -> {
                    val rawUrl = call.argument<String>("url")
                    val uri = runCatching { Uri.parse(rawUrl ?: "") }.getOrNull()
                    if (uri == null || uri.scheme?.lowercase() !in setOf("http", "https")) {
                        result.error("INVALID_URL", "Only web links can be opened.", null)
                        return@setMethodCallHandler
                    }
                    try {
                        val viewIntent = Intent(Intent.ACTION_VIEW, uri).apply {
                            addCategory(Intent.CATEGORY_BROWSABLE)
                        }
                        startActivity(viewIntent)
                        result.success(true)
                    } catch (_: ActivityNotFoundException) {
                        result.error("NO_BROWSER", "No app can open this link.", null)
                    } catch (error: Exception) {
                        result.error(
                            "OPEN_URL_FAILED",
                            error.message ?: "Android could not open this link.",
                            null
                        )
                    }
                }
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
