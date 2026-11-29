package com.akarapps.hub

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.view.View
import android.widget.RemoteViews
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Locale

/**
 * AkarKeluarga widget (default 4x1): the next family birthday or wedding
 * anniversary with a day countdown, and the one after it. Tap = open
 * AkarKeluarga.
 *
 * JSON under "keluarga_json" (written by
 * lib/features/keluarga/services/keluarga_widget_sync.dart):
 * { "title": "Next birthday", "today": "Today!", "tomorrow": "Tomorrow",
 *   "inDays": "In %d days", "daysWord": "days", "turns": "turns %d",
 *   "married": "%d years married", "then": "Then", "empty": "Add birth dates...",
 *   "events": [ { "date": "2026-12-09", "name": "Salmah", "years": 68,
 *                 "kind": "birthday" | "anniversary" }, ... ] }   (soonest first)
 *
 * The countdown is worked out here from the dates, so it stays right
 * between app opens. Events already passed are skipped.
 */
class KeluargaWidgetProvider : AkarWidgetProvider() {

    override fun buildViews(
        context: Context,
        manager: AppWidgetManager,
        widgetId: Int,
        data: SharedPreferences,
    ): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.keluarga_widget)
        openOnTap(context, views, R.id.widget_root, "akarapps://keluarga")

        try {
            val raw = data.getString("keluarga_json", null)
            if (raw == null) {
                showEmpty(views, "Open AkarKeluarga") // app never opened
                return views
            }
            val json = JSONObject(raw)
            views.setTextViewText(R.id.title, json.optString("title", "Next birthday"))

            // Keep only events from today on, with how many days are left.
            val fmt = SimpleDateFormat("yyyy-MM-dd", Locale.US)
            val todayMs = fmt.parse(fmt.format(System.currentTimeMillis()))!!.time
            val upcoming = mutableListOf<Pair<JSONObject, Int>>()
            val events = json.optJSONArray("events")
            for (i in 0 until (events?.length() ?: 0)) {
                val e = events!!.getJSONObject(i)
                val dayMs = fmt.parse(e.optString("date"))?.time ?: continue
                // Round: days are not always 24 h long (daylight saving).
                val days = Math.round((dayMs - todayMs) / 86_400_000.0).toInt()
                if (days >= 0) upcoming.add(e to days)
            }
            if (upcoming.isEmpty()) {
                showEmpty(views, json.optString("empty", "Add birth dates in AkarKeluarga"))
                return views
            }

            val (first, days) = upcoming[0]
            views.setViewVisibility(R.id.name, View.VISIBLE)
            views.setTextViewText(R.id.icon, if (first.optString("kind") == "anniversary") "💞" else "🎂")
            views.setTextViewText(R.id.name, first.optString("name"))
            val whenText = when (days) {
                0 -> json.optString("today", "Today!")
                1 -> json.optString("tomorrow", "Tomorrow")
                else -> json.optString("inDays", "In %d days").replace("%d", days.toString())
            }
            views.setTextViewText(R.id.detail, whenText + " · " + yearsText(json, first))
            views.setTextViewText(R.id.days, days.toString())
            views.setTextViewText(R.id.days_label, json.optString("daysWord", "days"))
            views.setViewVisibility(R.id.days_box, View.VISIBLE)

            // The next one after it, in one short line.
            if (upcoming.size > 1) {
                val (second, days2) = upcoming[1]
                val then = json.optString("then", "Then")
                views.setTextViewText(R.id.next, "$then: ${second.optString("name")} · $days2 ${json.optString("daysWord", "days")}")
                views.setViewVisibility(R.id.next, View.VISIBLE)
            } else {
                views.setViewVisibility(R.id.next, View.GONE)
            }
        } catch (e: Exception) {
            showEmpty(views, "Open AkarKeluarga") // bad data: never crash
        }
        return views
    }

    /** "turns 68" or "40 years married". */
    private fun yearsText(json: JSONObject, e: JSONObject): String {
        val key = if (e.optString("kind") == "anniversary") "married" else "turns"
        val fallback = if (key == "married") "%d years married" else "turns %d"
        return json.optString(key, fallback).replace("%d", e.optInt("years").toString())
    }

    private fun showEmpty(views: RemoteViews, text: String) {
        views.setTextViewText(R.id.icon, "🎂")
        views.setViewVisibility(R.id.name, View.GONE)
        views.setTextViewText(R.id.detail, text)
        views.setViewVisibility(R.id.days_box, View.GONE)
        views.setViewVisibility(R.id.next, View.GONE)
    }
}
