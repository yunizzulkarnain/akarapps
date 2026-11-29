package com.akarapps.hub

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.os.Bundle
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetPlugin
import es.antonborri.home_widget.HomeWidgetProvider

/**
 * Shared base for all AkarApps home screen widgets.
 *
 * A module's widget only writes [buildViews]: "given the saved data, draw me".
 * This class handles the rest:
 *  - redraw on every update and when the user resizes the widget,
 *  - [openOnTap]: make a part of the widget open the app at a link
 *    such as akarapps://cash/add?cat=abc (Flutter's main.dart reads it).
 *
 * The data comes from Flutter via the home_widget plugin. Each module uses
 * its own key (e.g. "solat_json", "cash_json").
 */
abstract class AkarWidgetProvider : HomeWidgetProvider() {

    /** Draw one widget. Must never throw: show a "buka app" text instead. */
    abstract fun buildViews(
        context: Context,
        manager: AppWidgetManager,
        widgetId: Int,
        data: SharedPreferences,
    ): RemoteViews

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

    // Resized: redraw so the layout fits the new size.
    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        val data = HomeWidgetPlugin.getData(context)
        appWidgetManager.updateAppWidget(appWidgetId, buildViews(context, appWidgetManager, appWidgetId, data))
    }

    /** Tapping [viewId] opens AkarApps with [link]. */
    protected fun openOnTap(context: Context, views: RemoteViews, viewId: Int, link: String) {
        views.setOnClickPendingIntent(
            viewId,
            HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse(link)),
        )
    }
}
