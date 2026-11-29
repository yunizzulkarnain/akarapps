package com.akarapps.hub

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.os.Bundle
import android.os.SystemClock
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONArray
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
 * Default size 5x1 (solat_widget_row.xml) highlights the current prayer period.
 * 2+ rows high (solat_widget.xml) shows the next prayer with a countdown.
 *
 * JSON shape (written by lib/services/widget_sync.dart):
 * { "zone": "SGR01", "place": "Kajang",
 *   "days": [ { "date": "2026-11-28", "dateText": "Sabtu, 28 November 2026",
 *               "hijriText": "18 Jamadilakhir 1448",
 *               "fajr": "05:48", "syuruk": "06:55", "dhuhr": "13:00", "asr": "16:20",
 *               "maghrib": "18:58", "isha": "20:09" }, ... ] }
 */
class SolatWidgetProvider : HomeWidgetProvider() {

    // JSON keys in prayer order, with the names shown in the widget.
    private val keys = listOf("fajr", "dhuhr", "asr", "maghrib", "isha")
    private val names = listOf("Subuh", "Zohor", "Asar", "Maghrib", "Isyak")
    private val timeIds = listOf(R.id.time_0, R.id.time_1, R.id.time_2, R.id.time_3, R.id.time_4)
    private val cellIds = listOf(R.id.cell_0, R.id.cell_1, R.id.cell_2, R.id.cell_3, R.id.cell_4)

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

        // Tapping anywhere opens AkarApps straight on the Solat module.
        views.setOnClickPendingIntent(
            R.id.widget_root,
            HomeWidgetLaunchIntent.getActivity(
                context,
                MainActivity::class.java,
                Uri.parse("akarapps://solat"),
            ),
        )

        try {
            val json = JSONObject(data.getString("solat_json", null) ?: return noData(views, compact))
            val days = json.getJSONArray("days")
            val now = System.currentTimeMillis()
            val ok = if (compact) fillCompact(views, json, days, now) else fillLarge(views, json, days, now)
            if (!ok) return noData(views, compact) // saved data out of date: app must refresh
        } catch (e: Exception) {
            return noData(views, compact) // bad JSON: show the fallback text, never crash
        }
        return views
    }

    /**
     * 5x1: today's five times, with the CURRENT prayer period highlighted.
     *  - Subuh until Syuruk, then Zohor (the next prayer) from Syuruk on.
     *  - Zohor until Asar, Asar until Maghrib, Maghrib until Isyak.
     *  - Isyak until the next Subuh, so also after midnight.
     */
    private fun fillCompact(views: RemoteViews, json: JSONObject, days: JSONArray, now: Long): Boolean {
        val todayText = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(now)
        var found: JSONObject? = null
        for (d in 0 until days.length()) {
            if (days.getJSONObject(d).getString("date") == todayText) found = days.getJSONObject(d)
        }
        val today: JSONObject = found ?: return false

        fun at(key: String) = toMillis(todayText, today.getString(key))

        // Index of the period to highlight: 0 = Subuh ... 4 = Isyak.
        val current = when {
            now < at("fajr") -> 4 // after midnight, before Subuh: still Isyak
            now < at("syuruk") -> 0
            now < at("asr") -> 1 // from Syuruk: Zohor is next, so highlight it
            now < at("maghrib") -> 2
            now < at("isha") -> 3
            else -> 4
        }
        for (i in keys.indices) {
            views.setTextViewText(timeIds[i], today.getString(keys[i]))
            val bg = if (i == current) R.drawable.widget_cell_highlight else 0
            views.setInt(cellIds[i], "setBackgroundResource", bg)
        }
        views.setTextViewText(R.id.header, json.optString("place", json.getString("zone")) + " · " + today.optString("dateText", todayText))
        views.setViewVisibility(R.id.message, View.GONE)
        views.setViewVisibility(R.id.top_line, View.VISIBLE)
        views.setViewVisibility(R.id.times_row, View.VISIBLE)
        return true
    }

    /**
     * 2+ rows: zone + Hijri date, the NEXT prayer with a countdown, and the five
     * times with the next one highlighted. After Isyak it shows tomorrow.
     */
    private fun fillLarge(views: RemoteViews, json: JSONObject, days: JSONArray, now: Long): Boolean {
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
        if (day == null) return false

        for (i in keys.indices) {
            views.setTextViewText(timeIds[i], day.getString(keys[i]))
            val bg = if (i == nextIndex) R.drawable.widget_cell_highlight else 0
            views.setInt(cellIds[i], "setBackgroundResource", bg)
        }
        views.setViewVisibility(R.id.times_row, View.VISIBLE)
        views.setTextViewText(R.id.header, json.optString("place", json.getString("zone")) + " · " + day.optString("hijriText", ""))
        views.setTextViewText(R.id.next_name, names[nextIndex])
        views.setTextViewText(R.id.next_time, SimpleDateFormat("HH:mm", Locale.US).format(nextMillis))

        // Chronometer counts down by itself; it needs a time on the "since boot" clock.
        val base = SystemClock.elapsedRealtime() + (nextMillis - now)
        views.setChronometer(R.id.countdown, base, "dalam %s", true)
        views.setChronometerCountDown(R.id.countdown, true)
        views.setViewVisibility(R.id.countdown, View.VISIBLE)
        return true
    }

    /** Shown before the app has saved any data, or if the data is out of date. */
    private fun noData(views: RemoteViews, compact: Boolean): RemoteViews {
        if (compact) {
            views.setViewVisibility(R.id.message, View.VISIBLE)
            views.setViewVisibility(R.id.top_line, View.GONE)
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
