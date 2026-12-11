package com.trackly.trackly

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import android.view.WindowManager
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "trackly/wakelock",
        ).setMethodCallHandler { call, result ->
            if (call.method == "setKeepScreenOn") {
                val enabled = call.argument<Boolean>("enabled") ?: false
                runOnUiThread {
                    if (enabled) {
                        window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    } else {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
                    }
                }
                result.success(null)
            } else {
                result.notImplemented()
            }
        }

        // Back on the Jobs tab sends Trackly to the background (like Home)
        // instead of closing it, so it reopens exactly where the user was.
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "trackly/app",
        ).setMethodCallHandler { call, result ->
            if (call.method == "moveToBack") {
                moveTaskToBack(true)
                result.success(null)
            } else {
                result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "trackly/signin_keepalive",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "start" -> {
                    try {
                        SignInKeepAliveService.start(applicationContext)
                    } catch (_: Exception) {
                    }
                    result.success(null)
                }
                "stop" -> {
                    SignInKeepAliveService.stop(applicationContext)
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "trackly/background_sync",
        ).setMethodCallHandler { call, result ->
            when (call.method) {
                "schedulePeriodicScan" -> {
                    val enabled = call.argument<Boolean>("enabled") ?: false
                    val intervalMinutes = call.argument<Int>("intervalMinutes") ?: 30
                    TracklyNotificationHelper.schedulePeriodicScan(
                        applicationContext,
                        enabled,
                        intervalMinutes,
                    )
                    result.success(null)
                }
                "requestNotificationPermission" -> {
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        val granted = ContextCompat.checkSelfPermission(
                            this,
                            Manifest.permission.POST_NOTIFICATIONS,
                        ) == PackageManager.PERMISSION_GRANTED
                        if (!granted) {
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                1001,
                            )
                        }
                    }
                    result.success(null)
                }
                "showUpdateNotification" -> {
                    val title = call.argument<String>("title") ?: "Trackly Job Update"
                    val body = call.argument<String>("body") ?: ""
                    TracklyNotificationHelper.showUpdateNotification(
                        applicationContext,
                        title,
                        body,
                    )
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }
}
