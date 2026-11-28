package com.akarapps.solat

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.os.Bundle
import android.os.SystemClock
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale

/**
 * Draws the home screen widget.
 *
 * The Flutter app does the hard work (download, cache) and saves a JSON
 * string under "solat_json" with today's and the coming days' times.
 * This class only reads that JSON, finds the next prayer, and fills the layout.
 * Default size 5x1 uses solat_widget_row.xml; 2+ rows high uses solat_widget.xml.
 *
 * JSON shape (written by lib/services/widget_sync.dart):
 * { "zone": "SGR01",
 *   "days": [ { "date": "2026-11-28", "hijriText": "18 Jamadilawal 1448",
 *               "fajr": "05:48", "dhuhr": "13:00", "asr": "16:20",
 *               "maghrib": "18:58", "isha": "20:09" }, ... ] }
 */
class SolatWidgetProvider : HomeWidgetProvider() {

    // JSON keys in prayer order, with the names shown in the widget.
    private val keys = listOf("fajr", "dhuhr", "asr", "maghrib", "isha")
    private val names = listOf("Subuh", "Zohor", "Asar", "Maghrib", "Isyak")
    private val timeIds = listOf(R.id.time_0, R.id.time_1, R.id.time_2, R.id.time_3, R.id.time_4)
    private val cellIds = listOf(R.id.cell_0, R.id.cell_1, R.id.cell_2, R.id.cell_3, R.id.cell_4)
    // Per-cell countdowns, only in the 1-row layout.
    private val cdIds = listOf(R.id.cd_0, R.id.cd_1, R.id.cd_2, R.id.cd_3, R.id.cd_4)

    // Called on each update (app push, scheduled time, every 30 min).
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        for (id in appWidgetIds) {
            appWidgetManager.updateAppWidget(id, buildViews(context, appWidgetManager, id, widgetData))
        }
    }

    // Called when the user resizes the widget: redraw so small/large layout is right.
    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        // Same storage file the home_widget plugin writes to.
        val data = context.getSharedPreferences("HomeWidgetPreferences", Context.MODE_PRIVATE)
        appWidgetManager.updateAppWidget(appWidgetId, buildViews(context, appWidgetManager, appWidgetId, data))
    }

    private fun buildViews(
        context: Context,
        manager: AppWidgetManager,
        widgetId: Int,
        data: SharedPreferences,
    ): RemoteViews {
        // 1 row high (default 5x1) -> compact row. 2+ rows -> bigger layout.
        // Both layouts share the cell_/name_/time_ ids; the rest exists in only one.
        val minHeight = manager.getAppWidgetOptions(widgetId)
            .getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 40)
        val compact = minHeight < 100
        val views = RemoteViews(
            context.packageName,
            if (compact) R.layout.solat_widget_row else R.layout.solat_widget,
        )

        // Tapping anywhere opens the app.
        views.setOnClickPendingIntent(
            R.id.widget_root,
            HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java),
        )

        try {
            val json = JSONObject(data.getString("solat_json", null) ?: return noData(views, compact))
            val days = json.getJSONArray("days")
            val now = System.currentTimeMillis()
            // 1. Find the next prayer after now. After Isyak this is tomorrow's
            //    Subuh, so the widget then shows tomorrow's times.
            var day: JSONObject? = null // the day the next prayer is on
            var nextIndex = -1 // 0 = Subuh ... 4 = Isyak
            var nextMillis = 0L
            outer@ for (d in 0 until days.length()) {
                val candidate = days.getJSONObject(d)
                for (i in keys.indices) {
                    val t = toMillis(candidate.getString("date"), candidate.getString(keys[i]))
                    if (t > now) {
                        day = candidate
                        nextIndex = i
                        nextMillis = t
                        break@outer
                    }
                }
            }
            // No future prayer in the saved data: it is out of date, app must refresh.
            if (day == null) return noData(views, compact)

            // 2. Fill the five times and highlight the next one.
            for (i in keys.indices) {
                views.setTextViewText(timeIds[i], day.getString(keys[i]))
                val bg = if (i == nextIndex) R.drawable.widget_cell_highlight else 0
                views.setInt(cellIds[i], "setBackgroundResource", bg)
            }
            views.setViewVisibility(R.id.times_row, View.VISIBLE)

            // 3. Countdown. Chronometer needs a time on the "since boot" clock.
            val base = SystemClock.elapsedRealtime() + (nextMillis - now)
            if (compact) {
                // Compact: small countdown under the next prayer's time only.
                for (i in cdIds.indices) {
                    if (i == nextIndex) {
                        views.setChronometer(cdIds[i], base, "%s", true)
                        views.setChronometerCountDown(cdIds[i], true)
                        views.setViewVisibility(cdIds[i], View.VISIBLE)
                    } else {
                        views.setViewVisibility(cdIds[i], View.GONE)
                    }
                }
                views.setViewVisibility(R.id.message, View.GONE)
            } else {
                // Bigger layout: header, next prayer name + time, countdown.
                views.setTextViewText(
                    R.id.header,
                    json.getString("zone") + " · " + day.optString("hijriText", ""),
                )
                views.setTextViewText(R.id.next_name, names[nextIndex])
                views.setTextViewText(
                    R.id.next_time,
                    SimpleDateFormat("HH:mm", Locale.US).format(nextMillis),
                )
                views.setChronometer(R.id.countdown, base, "dalam %s", true)
                views.setChronometerCountDown(R.id.countdown, true)
                views.setViewVisibility(R.id.countdown, View.VISIBLE)
            }
        } catch (e: Exception) {
            return noData(views, compact) // bad JSON: show the fallback text, never crash
        }
        return views
    }

    /** Shown before the app has saved any data, or if the data is out of date. */
    private fun noData(views: RemoteViews, compact: Boolean): RemoteViews {
        if (compact) {
            views.setViewVisibility(R.id.message, View.VISIBLE)
            views.setViewVisibility(R.id.times_row, View.GONE)
            return views
        }
        views.setTextViewText(R.id.header, "Waktu Solat")
        views.setTextViewText(R.id.next_name, "Buka app")
        views.setTextViewText(R.id.next_time, "")
        views.setViewVisibility(R.id.countdown, View.GONE)
        views.setViewVisibility(R.id.times_row, View.GONE)
        return views
    }

    /** "2026-11-28" + "16:20" -> epoch millis in the phone's time zone. */
    private fun toMillis(date: String, hhmm: String): Long {
        val d = date.split("-")
        val t = hhmm.split(":")
        val cal = Calendar.getInstance()
        cal.set(d[0].toInt(), d[1].toInt() - 1, d[2].toInt(), t[0].toInt(), t[1].toInt(), 0)
        cal.set(Calendar.MILLISECOND, 0)
        return cal.timeInMillis
    }
}
