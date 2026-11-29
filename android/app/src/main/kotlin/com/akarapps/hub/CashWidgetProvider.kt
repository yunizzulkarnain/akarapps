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
 * AkarCash quick-add widget (default 4x1).
 *
 * Left: today's spending and this month's total (tap = open AkarCash).
 * Right: three buttons for the most used categories + a "+" button.
 * Each button opens the "new entry" screen with that category already chosen,
 * so you only type the amount and press Simpan.
 *
 * JSON under "cash_json" (written by lib/features/cash/services/cash_widget_sync.dart):
 * { "date": "2026-11-29", "month": "2026-11",
 *   "todayText": "RM 30.50", "monthText": "This month RM 9,269.13",
 *   "todayLabel": "Spent today", "addLabel": "Add", "monthZeroText": "This month RM 0.00",
 *   "quick": [ { "id": "ab12...", "emoji": "🍛", "label": "Makan" }, ... ] }
 */
class CashWidgetProvider : AkarWidgetProvider() {

    private val cellIds = listOf(R.id.q_0, R.id.q_1, R.id.q_2)
    private val emojiIds = listOf(R.id.q_emoji_0, R.id.q_emoji_1, R.id.q_emoji_2)
    private val labelIds = listOf(R.id.q_label_0, R.id.q_label_1, R.id.q_label_2)

    override fun buildViews(
        context: Context,
        manager: AppWidgetManager,
        widgetId: Int,
        data: SharedPreferences,
    ): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.cash_widget)
        openOnTap(context, views, R.id.summary, "akarapps://cash")
        openOnTap(context, views, R.id.q_add, "akarapps://cash/add")

        try {
            val raw = data.getString("cash_json", null)
            if (raw == null) {
                // Nothing saved yet: the app has never been opened.
                views.setTextViewText(R.id.today, "Open app")
                for (cell in cellIds) views.setViewVisibility(cell, View.GONE)
                return views
            }
            val json = JSONObject(raw)
            val now = System.currentTimeMillis()
            val today = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(now)
            val month = SimpleDateFormat("yyyy-MM", Locale.US).format(now)

            // Saved on an earlier day: nothing spent yet today (as far as we know).
            views.setTextViewText(
                R.id.today,
                if (json.optString("date") == today) json.optString("todayText") else "RM 0.00",
            )
            views.setTextViewText(
                R.id.month,
                if (json.optString("month") == month) json.optString("monthText") else json.optString("monthZeroText", "This month RM 0.00"),
            )

            // Fixed labels in the app's language (English in the layout file).
            views.setTextViewText(R.id.today_label, json.optString("todayLabel", "Spent today"))
            views.setTextViewText(R.id.add_label, json.optString("addLabel", "Add"))

            val quick = json.optJSONArray("quick")
            for (i in cellIds.indices) {
                val q = quick?.optJSONObject(i)
                if (q == null) {
                    views.setViewVisibility(cellIds[i], View.GONE)
                    continue
                }
                views.setViewVisibility(cellIds[i], View.VISIBLE)
                views.setTextViewText(emojiIds[i], q.optString("emoji"))
                views.setTextViewText(labelIds[i], q.optString("label"))
                openOnTap(context, views, cellIds[i], "akarapps://cash/add?cat=" + q.optString("id"))
            }
        } catch (e: Exception) {
            views.setTextViewText(R.id.today, "Open app") // bad data: never crash
        }
        return views
    }
}
