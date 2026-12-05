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
    private const val BACKFILL = "native_backfill_v3"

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
        // Once: send native crashes of the last 7 days again, now with their
        // details (earlier versions sent only "crash").
        val backfill = since != 0L && !prefs.getBoolean(BACKFILL, false)
        val backfillFrom = System.currentTimeMillis() - 7 * 86_400_000L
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
                // Killed by a signal without a crash record (e.g. a signal
                // sent to the app, like the SIGABRT test), or by the system
                // for using too much, or because something it needs died.
                ApplicationExitInfo.REASON_SIGNALED -> "exit-signal"
                ApplicationExitInfo.REASON_EXCESSIVE_RESOURCE_USAGE -> "exit-resources"
                ApplicationExitInfo.REASON_DEPENDENCY_DIED -> "exit-dependency"
                ApplicationExitInfo.REASON_OTHER -> "exit-other"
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
                    e.traceInputStream?.use { sb.append(Tombstone.describe(it.readBytes())) }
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
}

/**
 * Reads Android's native crash record (a "tombstone", protobuf format,
 * Android 12+) without a protobuf library: the signal, the cause, and the
 * crashing thread's frames (library, function, offset).
 * Field numbers from AOSP system/core/debuggerd/proto/tombstone.proto.
 */
object Tombstone {
    private class Reader(val b: ByteArray, var pos: Int = 0, val end: Int = b.size) {
        fun more() = pos < end
        fun varint(): Long {
            var r = 0L
            var shift = 0
            while (pos < end) {
                val x = b[pos++].toInt() and 0xff
                r = r or ((x and 0x7f).toLong() shl shift)
                if (x < 0x80) break
                shift += 7
            }
            return r
        }
        /** (field number, wire type) */
        fun tag(): Pair<Int, Int> {
            val t = varint()
            return Pair((t ushr 3).toInt(), (t and 7).toInt())
        }
        fun bytes(): Reader {
            val n = varint().toInt()
            val r = Reader(b, pos, minOf(end, pos + n))
            pos = minOf(end, pos + n)
            return r
        }
        fun string(): String {
            val r = bytes()
            return String(b, r.pos, r.end - r.pos, Charsets.UTF_8)
        }
        fun skip(wire: Int) {
            when (wire) {
                0 -> varint()
                1 -> pos += 8
                2 -> bytes()
                5 -> pos += 4
                else -> pos = end
            }
        }
    }

    fun describe(bytes: ByteArray): String {
        return try {
            parse(bytes)
        } catch (t: Throwable) {
            "\n(tombstone not readable: $t)"
        }
    }

    private fun parse(bytes: ByteArray): String {
        val r = Reader(bytes)
        var tid = -1L
        val out = StringBuilder("\n--- tombstone ---\n")
        val threads = mutableMapOf<Long, Reader>()
        while (r.more()) {
            val (f, w) = r.tag()
            when {
                f == 6 && w == 0 -> tid = r.varint()
                f == 11 && w == 2 -> { // Signal
                    val s = r.bytes()
                    var name = ""; var code = ""; var addr = 0L
                    while (s.more()) {
                        val (sf, sw) = s.tag()
                        when {
                            sf == 2 && sw == 2 -> name = s.string()
                            sf == 4 && sw == 2 -> code = s.string()
                            sf == 9 && sw == 0 -> addr = s.varint()
                            else -> s.skip(sw)
                        }
                    }
                    out.append("signal: $name $code fault addr 0x${java.lang.Long.toHexString(addr)}\n")
                }
                f == 14 && w == 2 -> out.append("abort: ${r.string().take(500)}\n")
                f == 15 && w == 2 -> { // Cause
                    val c = r.bytes()
                    while (c.more()) {
                        val (cf, cw) = c.tag()
                        if (cf == 1 && cw == 2) out.append("cause: ${c.string()}\n") else c.skip(cw)
                    }
                }
                f == 16 && w == 2 -> { // map<uint32, Thread>
                    val m = r.bytes()
                    var key = -1L
                    var value: Reader? = null
                    while (m.more()) {
                        val (mf, mw) = m.tag()
                        when {
                            mf == 1 && mw == 0 -> key = m.varint()
                            mf == 2 && mw == 2 -> value = m.bytes()
                            else -> m.skip(mw)
                        }
                    }
                    if (value != null) threads[key] = value
                }
                else -> r.skip(w)
            }
        }
        val t = threads[tid] ?: return out.append("(crashing thread $tid not found)").toString()
        var frameNo = 0
        while (t.more()) {
            val (f, w) = t.tag()
            when {
                f == 2 && w == 2 -> out.append("thread: ${t.string()} ($tid)\n")
                // current_backtrace = 4 (5 is memory_dump).
                f == 4 && w == 2 && frameNo < 40 -> { // BacktraceFrame
                    val fr = t.bytes()
                    var relPc = 0L; var fn = ""; var off = 0L; var file = ""; var build = ""
                    while (fr.more()) {
                        val (ff, fw) = fr.tag()
                        when {
                            ff == 1 && fw == 0 -> relPc = fr.varint()
                            ff == 4 && fw == 2 -> fn = fr.string()
                            ff == 5 && fw == 0 -> off = fr.varint()
                            ff == 6 && fw == 2 -> file = fr.string()
                            ff == 8 && fw == 2 -> build = fr.string()
                            else -> fr.skip(fw)
                        }
                    }
                    out.append("#${frameNo.toString().padStart(2, '0')} pc 0x${java.lang.Long.toHexString(relPc)} ")
                        .append(file.substringAfterLast('/'))
                    if (fn.isNotEmpty()) out.append(" ($fn+$off)")
                    if (build.isNotEmpty() && frameNo < 3) out.append(" [build $build]")
                    out.append('\n')
                    frameNo++
                }
                else -> t.skip(w)
            }
        }
        return out.toString()
    }
}
