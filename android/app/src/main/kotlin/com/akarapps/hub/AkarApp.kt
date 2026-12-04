package com.akarapps.hub

import android.app.ActivityManager
import android.app.Application
import android.app.ApplicationExitInfo
import android.content.Context
import android.os.Build
import java.io.File
import java.io.PrintWriter
import java.io.StringWriter

/**
 * Our own small crash catcher (works next to Firebase Crashlytics).
 *
 * Runs whenever Android starts the app process: the app itself, a widget
 * update, a prayer alarm. Any Java/Kotlin crash is written to
 * files/crashes/<time>.txt before the app dies. Next time Flutter starts,
 * [CrashStore.collect] hands these (plus Android's own record of crashes and
 * "app not responding" freezes) to lib/app/crash_report.dart, which uploads
 * them to the Worker.
 */
class AkarApp : Application() {
    override fun onCreate() {
        super.onCreate()
        val previous = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, error ->
            try {
                CrashStore.save(this, "java", "thread: ${thread.name}\n" + stackText(error))
            } catch (_: Throwable) {
            }
            previous?.uncaughtException(thread, error)
        }
    }

    private fun stackText(error: Throwable): String {
        val out = StringWriter()
        error.printStackTrace(PrintWriter(out))
        return out.toString()
    }
}

object CrashStore {
    private const val PREFS = "akar_crash"
    private const val LAST_EXIT = "last_exit_time"
    private const val BACKFILL = "native_backfill_v1"

    private fun dir(context: Context) = File(context.filesDir, "crashes").apply { mkdirs() }

    fun save(context: Context, kind: String, text: String) {
        val now = System.currentTimeMillis()
        File(dir(context), "$now-$kind.txt").writeText(text.take(30000))
    }

    /** All crashes not handed over yet; removes them from the phone. */
    fun collect(context: Context): List<Map<String, Any>> {
        val out = mutableListOf<Map<String, Any>>()
        for (f in dir(context).listFiles().orEmpty().sortedBy { it.name }.takeLast(30)) {
            val parts = f.nameWithoutExtension.split("-", limit = 2)
            out.add(
                mapOf(
                    "time" to (parts[0].toLongOrNull() ?: f.lastModified()),
                    "kind" to parts.getOrElse(1) { "java" },
                    "text" to f.readText(),
                ),
            )
        }
        dir(context).listFiles()?.forEach { it.delete() }
        out.addAll(exitReasons(context))
        return out
    }

    /** Android's own list of how the app ended (Android 11+). */
    private fun exitReasons(context: Context): List<Map<String, Any>> {
        if (Build.VERSION.SDK_INT < 30) return emptyList()
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val since = prefs.getLong(LAST_EXIT, 0L)
        val am = context.getSystemService(ActivityManager::class.java) ?: return emptyList()
        val list = try {
            am.getHistoricalProcessExitReasons(null, 0, 20)
        } catch (_: Throwable) {
            return emptyList()
        }
        val out = mutableListOf<Map<String, Any>>()
        var newest = since
        // Once: send native crashes of the last 3 days again, now with their
        // details (earlier versions sent only "crash").
        val backfill = since != 0L && !prefs.getBoolean(BACKFILL, false)
        val backfillFrom = System.currentTimeMillis() - 3 * 86_400_000L
        for (e in list) {
            val again = backfill && e.reason == ApplicationExitInfo.REASON_CRASH_NATIVE &&
                e.timestamp > backfillFrom
            if (e.timestamp <= since && !again) continue
            if (e.timestamp > newest) newest = e.timestamp
            val kind = when (e.reason) {
                ApplicationExitInfo.REASON_CRASH -> "exit-java"
                ApplicationExitInfo.REASON_CRASH_NATIVE -> "exit-native"
                ApplicationExitInfo.REASON_ANR -> "exit-anr"
                ApplicationExitInfo.REASON_INITIALIZATION_FAILURE -> "exit-init"
                else -> continue
            }
            val sb = StringBuilder()
            sb.append("process: ${e.processName}\n")
            sb.append("description: ${e.description}\n")
            sb.append("importance: ${e.importance}  status: ${e.status}\n")
            // Native crashes come with a "tombstone" (binary, Android 12+):
            // its readable parts name the library and function that failed.
            if (e.reason == ApplicationExitInfo.REASON_CRASH_NATIVE) {
                try {
                    e.traceInputStream?.use { sb.append(readableParts(it.readBytes())) }
                } catch (_: Throwable) {
                }
            }
            // Freezes come with the stack of every thread (text).
            if (e.reason == ApplicationExitInfo.REASON_ANR) {
                try {
                    e.traceInputStream?.bufferedReader()?.use { sb.append(it.readText().take(25000)) }
                } catch (_: Throwable) {
                }
            }
            out.add(mapOf("time" to e.timestamp, "kind" to kind, "text" to sb.toString()))
        }
        // First run: only remember where we are, don't send old history.
        prefs.edit()
            .putLong(LAST_EXIT, if (since == 0L) System.currentTimeMillis() else newest)
            .putBoolean(BACKFILL, true)
            .apply()
        return if (since == 0L) emptyList() else out
    }

    /** Runs of readable text in a binary tombstone: library names, function
     *  names, the signal. Frames come first; capped to keep reports small. */
    private fun readableParts(bytes: ByteArray): String {
        val parts = mutableListOf<String>()
        val cur = StringBuilder()
        fun flush() {
            if (cur.length >= 5) parts.add(cur.toString())
            cur.setLength(0)
        }
        for (b in bytes) {
            val c = b.toInt() and 0xff
            if (c in 32..126) cur.append(c.toChar()) else flush()
        }
        flush()
        val useful = parts.filter {
            it.contains(".so") || it.contains("SIG") || it.contains("abort") ||
                it.contains("Abort") || it.startsWith("_Z") || it.contains("::") ||
                it.contains("fault") || it.contains("Cause")
        }
        return "\n--- tombstone ---\n" + useful.distinct().take(120).joinToString("\n").take(20000)
    }
}
