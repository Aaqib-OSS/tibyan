package app.tibyan.tibyan

import android.appwidget.AppWidgetManager
import android.content.Context
import android.os.Bundle
import android.content.SharedPreferences
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

/**
 * Today's khatma portion and the verse it starts at. The app writes an
 * entry for each of the coming days (`portion_yyyy-MM-dd`, `ref_…`, `uri_…`),
 * so the widget shows the right day without the app being opened. A tap
 * opens the app on the portion's first page.
 */
class KhatmaWidgetProvider : AsyncWidgetProvider() {
  override fun onUpdate(
      context: Context,
      appWidgetManager: AppWidgetManager,
      appWidgetIds: IntArray,
      widgetData: SharedPreferences,
  ) {
    val today = SimpleDateFormat("yyyy-MM-dd", Locale.US).format(Date())
    val title = widgetData.getString("title", null)
    val portion = widgetData.getString("portion_$today", null)
    val reference = widgetData.getString("ref_$today", null)
    val uri = widgetData.getString("uri_$today", null)
    val idle = widgetData.getString("idle", null)

    val share = widgetData.getString("share_$today", null)?.toFloatOrNull()
    val ar = (widgetData.getString("lang", null) ?: "ar").startsWith("ar")
    for (id in appWidgetIds) {
      val open =
          HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse(uri ?: "tibyan://khatma"))
      val look =
          WidgetLooks.build(
              context,
              widgetData,
              appWidgetManager,
              id,
              "khatma",
              mapOf(
                  "portion" to (portion ?: idle ?: context.inAppLanguage(widgetData).getString(R.string.khatma_widget_open)),
                  "day" to (widgetData.getString("dayof_$today", null)?.takeIf { it.isNotEmpty() } ?: reference),
                  "bar" to share?.let { "${it / 100f}" },
                  "ring" to share?.let { "${it / 100f}" },
                  "pct" to share?.let { percent(it, ar) },
              ),
          ) { if (it == WidgetLooks.Shape.small) R.layout.wl_foot_full else R.layout.wl_foot_end }
      if (look != null) {
        look.views.setOnClickPendingIntent(R.id.wl_main, open)
        if (look.shape == WidgetLooks.Shape.medium) look.views.setOnClickPendingIntent(R.id.wl_main2, open)
        look.views.setOnClickPendingIntent(R.id.wl_button, open)
        appWidgetManager.updateAppWidget(id, look.views)
        continue
      }
      val views = RemoteViews(context.packageName, R.layout.khatma_widget)
      views.applyDirection(R.id.khatma_root, widgetData)
      views.setTextViewText(
          R.id.khatma_title,
          title ?: context.inAppLanguage(widgetData).getString(R.string.khatma_widget_label),
      )
      views.setTextViewText(
          R.id.khatma_portion,
          portion ?: idle ?: context.inAppLanguage(widgetData).getString(R.string.khatma_widget_open),
      )
      if (reference.isNullOrEmpty()) {
        views.setViewVisibility(R.id.khatma_reference, View.GONE)
      } else {
        views.setViewVisibility(R.id.khatma_reference, View.VISIBLE)
        views.setTextViewText(R.id.khatma_reference, reference)
      }
      val launch =
          HomeWidgetLaunchIntent.getActivity(
              context,
              MainActivity::class.java,
              Uri.parse(uri ?: "tibyan://khatma"),
          )
      views.setOnClickPendingIntent(R.id.khatma_root, launch)
      appWidgetManager.updateAppWidget(id, views)
    }
  }

  /** The khatma's [share] (0 … 100) as the star shows it: «٤٨٪» or «48%». */
  private fun percent(share: Float, ar: Boolean): String {
    val n = share.coerceIn(0f, 100f).toInt().toString()
    return if (ar) n.map { (0x0660 + (it - '0')).toChar() }.joinToString("") + "٪" else "$n%"
  }

  override fun onAppWidgetOptionsChanged(
      context: Context,
      appWidgetManager: AppWidgetManager,
      appWidgetId: Int,
      newOptions: Bundle,
  ) = redraw(context, this, intArrayOf(appWidgetId))
}
