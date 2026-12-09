package com.trackly.trackly

import android.content.Context
import android.os.Handler
import android.os.Looper
import androidx.concurrent.futures.CallbackToFutureAdapter
import androidx.work.ListenableWorker
import androidx.work.WorkerParameters
import com.google.common.util.concurrent.ListenableFuture
import io.flutter.FlutterInjector
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

class BackgroundScanWorker(
    appContext: Context,
    workerParams: WorkerParameters,
) : ListenableWorker(appContext, workerParams) {

    override fun startWork(): ListenableFuture<Result> {
        return CallbackToFutureAdapter.getFuture { completer ->
            val mainHandler = Handler(Looper.getMainLooper())
            mainHandler.post {
                var engine: FlutterEngine? = null
                var settled = false

                fun finishWorker(result: Result) {
                    if (settled) return
                    settled = true
                    try {
                        engine?.destroy()
                    } catch (_: Exception) {
                    }
                    completer.set(result)
                }

                try {
                    val loader = FlutterInjector.instance().flutterLoader()
                    loader.startInitialization(applicationContext)
                    loader.ensureInitializationComplete(applicationContext, null)

                    engine = FlutterEngine(applicationContext)
                    val messenger = engine.dartExecutor.binaryMessenger

                    MethodChannel(messenger, "trackly/background_sync")
                        .setMethodCallHandler { call, res ->
                            when (call.method) {
                                "showUpdateNotification" -> {
                                    val title =
                                        call.argument<String>("title") ?: "Trackly Job Update"
                                    val body = call.argument<String>("body") ?: ""
                                    TracklyNotificationHelper.showUpdateNotification(
                                        applicationContext,
                                        title,
                                        body,
                                    )
                                    res.success(null)
                                }
                                "schedulePeriodicScan", "requestNotificationPermission" -> {
                                    res.success(null)
                                }
                                else -> res.notImplemented()
                            }
                        }

                    MethodChannel(messenger, "trackly/background_worker")
                        .setMethodCallHandler { call, res ->
                            if (call.method == "finish") {
                                res.success(null)
                                val ok = call.argument<Boolean>("ok") ?: true
                                finishWorker(if (ok) Result.success() else Result.retry())
                            } else {
                                res.notImplemented()
                            }
                        }

                    // Safety timeout so background WorkManager jobs never hang indefinitely.
                    mainHandler.postDelayed({
                        finishWorker(Result.success())
                    }, 90_000L)

                    val entrypoint = DartExecutor.DartEntrypoint(
                        loader.findAppBundlePath(),
                        "backgroundScanMain",
                    )
                    engine.dartExecutor.executeDartEntrypoint(entrypoint)
                } catch (_: Exception) {
                    finishWorker(Result.retry())
                }
            }
            "TracklyBackgroundScanWorker"
        }
    }
}
