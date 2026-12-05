package com.akarapps.hub

import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // lib/app/crash_report.dart: fetch saved crashes to upload.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "akarapps/crash")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "collect" -> try {
                        result.success(CrashStore.collect(applicationContext))
                    } catch (e: Throwable) {
                        result.error("crash", e.toString(), null)
                    }
                    "device" -> result.success("${Build.MANUFACTURER} ${Build.MODEL} Android ${Build.VERSION.RELEASE}")
                    // Settings > Diagnostics: crash on purpose to check the reports.
                    "testJavaCrash" -> {
                        result.success(null)
                        android.os.Handler(mainLooper).post {
                            throw RuntimeException("Test Android crash from Settings")
                        }
                    }
                    "testNativeCrash" -> {
                        result.success(null)
                        // SIGSEGV (11) to ourselves: what a C/C++ memory error
                        // raises; caught by Crashlytics NDK and Android.
                        android.os.Handler(mainLooper).postDelayed({
                            android.os.Process.sendSignal(android.os.Process.myPid(), 11)
                        }, 200)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
