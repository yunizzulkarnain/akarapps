package com.akarapps.hub

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.os.SystemClock
import android.view.View
import android.widget.RemoteViews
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
class SolatWidgetProvider : AkarWidgetProvider() {

    // JSON keys in prayer order, with the names shown in the widget.
    private val keys = listOf("fajr", "dhuhr", "asr", "maghrib", "isha")
    // English defaults; the app sends names in its language ("names" in the JSON).
    private val defaultNames = listOf("Fajr", "Dhuhr", "Asr", "Maghrib", "Isha")
    private val nameIds = listOf(R.id.name_0, R.id.name_1, R.id.name_2, R.id.name_3, R.id.name_4)
    private val timeIds = listOf(R.id.time_0, R.id.time_1, R.id.time_2, R.id.time_3, R.id.time_4)
    private val cellIds = listOf(R.id.cell_0, R.id.cell_1, R.id.cell_2, R.id.cell_3, R.id.cell_4)

    /** Purple pill with white text for the highlighted prayer; plain for the rest. */
    private fun paintCell(context: Context, views: RemoteViews, i: Int, on: Boolean) {
        val bg = if (on) R.drawable.widget_cell_highlight else 0
        views.setInt(cellIds[i], "setBackgroundResource", bg)
        val name = if (on) R.color.widget_on_highlight else R.color.widget_text_dim
        val time = if (on) R.color.widget_on_highlight else R.color.widget_text
        views.setTextColor(nameIds[i], context.getColor(name))
        views.setTextColor(timeIds[i], context.getColor(time))
    }

    override fun buildViews(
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
        openOnTap(context, views, R.id.widget_root, "akarapps://solat")

        try {
            val json = JSONObject(data.getString("solat_json", null) ?: return noData(views, compact))
            val days = json.getJSONArray("days")
            val now = System.currentTimeMillis()
            val ok = if (compact) fillCompact(context, views, json, days, now) else fillLarge(context, views, json, days, now)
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
    private fun fillCompact(context: Context, views: RemoteViews, json: JSONObject, days: JSONArray, now: Long): Boolean {
        setNames(views, json)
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
            paintCell(context, views, i, i == current)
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
    private fun fillLarge(context: Context, views: RemoteViews, json: JSONObject, days: JSONArray, now: Long): Boolean {
        setNames(views, json)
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
            paintCell(context, views, i, i == nextIndex)
        }
        views.setViewVisibility(R.id.times_row, View.VISIBLE)
        views.setTextViewText(R.id.header, json.optString("place", json.getString("zone")) + " · " + day.optString("hijriText", ""))
        views.setTextViewText(R.id.next_name, namesOf(json)[nextIndex])
        views.setTextViewText(R.id.next_time, SimpleDateFormat("HH:mm", Locale.US).format(nextMillis))

        // Chronometer counts down by itself; it needs a time on the "since boot" clock.
        val base = SystemClock.elapsedRealtime() + (nextMillis - now)
        views.setChronometer(R.id.countdown, base, json.optString("inFormat", "in %s"), true)
        views.setChronometerCountDown(R.id.countdown, true)
        views.setViewVisibility(R.id.countdown, View.VISIBLE)
        return true
    }

    /** Prayer names in the app's language, or English if the app sent none. */
    private fun namesOf(json: JSONObject): List<String> {
        val arr = json.optJSONArray("names") ?: return defaultNames
        if (arr.length() != 5) return defaultNames
        return List(5) { arr.optString(it, defaultNames[it]) }
    }

    /** Writes the five prayer names under the times. */
    private fun setNames(views: RemoteViews, json: JSONObject) {
        val names = namesOf(json)
        for (i in nameIds.indices) views.setTextViewText(nameIds[i], names[i])
    }

    /** Shown before the app has saved any data, or if the data is out of date. */
    private fun noData(views: RemoteViews, compact: Boolean): RemoteViews {
        if (compact) {
            views.setViewVisibility(R.id.message, View.VISIBLE)
            views.setViewVisibility(R.id.top_line, View.GONE)
            views.setViewVisibility(R.id.times_row, View.GONE)
            return views
        }
        views.setTextViewText(R.id.header, "Prayer Times")
        views.setTextViewText(R.id.next_name, "Open app")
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
