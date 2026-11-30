package app.tibyan.tibyan

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.net.Uri
import android.os.Bundle
import android.os.SystemClock
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import org.json.JSONArray

/**
 * «الصلاة القادمة»: the next prayer and a countdown to its adhan. The app
 * writes the coming days' prayers at the reader's city
 * (prayer_widget_feed.dart: `pt_days`, `pt_<day>` = [{k, n, t, s}],
 * `pt_adhan`, `pt_setup`). The widget picks the next one by the clock and
 * shows the adhan screen's scene before it (`wl_prayer_<shape>_<k>`,
 * widget_art.dart buildPrayerArt, the same in every look); the system runs
 * the countdown (a Chronometer over the picture), and an alarm draws it
 * again as each prayer comes.
 */
class PrayerWidgetProvider : AsyncWidgetProvider() {
  private class Prayer(val kind: String, val name: String, val at: Long, val shown: String)

  private fun prayers(data: SharedPreferences): List<Prayer> {
    val out = mutableListOf<Prayer>()
    for (day in (data.getString("pt_days", null) ?: "").split(",").filter { it.isNotEmpty() }) {
      val raw = data.getString("pt_$day", null) ?: continue
      try {
        val list = JSONArray(raw)
        for (i in 0 until list.length()) {
          val p = list.getJSONObject(i)
          out += Prayer(p.optString("k", "isha"), p.optString("n"), p.optLong("t"), p.optString("s"))
        }
      } catch (_: Exception) {
        // A day written by another version: skipped.
      }
    }
    return out.sortedBy { it.at }
  }

  override fun onUpdate(
      context: Context,
      appWidgetManager: AppWidgetManager,
      appWidgetIds: IntArray,
      widgetData: SharedPreferences,
  ) {
    val now = System.currentTimeMillis()
    val coming = prayers(widgetData).filter { it.at > now }
    val next = coming.firstOrNull()
    val name =
        next?.name
            ?: widgetData.getString("pt_setup", null)
            ?: context.inAppLanguage(widgetData).getString(R.string.prayer_widget_setup)
    val adhan = next?.let { (widgetData.getString("pt_adhan", null) ?: "%@").replace("%@", it.shown) }
    // The names bold, as on the home card.
    val rest = coming.drop(1).take(2).joinToString("   ") { "**${it.name}** ${it.shown}" }
    // The scene before the next prayer; without a city, the night's.
    val scene = next?.kind ?: "isha"
    val open =
        HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("tibyan://prayer?homeWidget"))

    for (id in appWidgetIds) {
      val look =
          WidgetLooks.build(
              context,
              widgetData,
              appWidgetManager,
              id,
              "prayer",
              mapOf("prayer" to name, "adhan" to adhan, "rest" to rest),
              look = scene,
          ) { if (it == WidgetLooks.Shape.medium) R.layout.wl_prayer_medium else R.layout.wl_prayer_small }
      val views: RemoteViews
      val timer: Int
      if (look != null) {
        views = look.views
        timer = R.id.wl_timer
        views.setOnClickPendingIntent(R.id.wl_root, open)
        views.setOnClickPendingIntent(R.id.wl_main, open)
        // The countdown: the slot's colour, and its size (a share of the
        // picture's height) at the size the picture is shown.
        WidgetLooks.slotStyle(widgetData, appWidgetManager, id, "prayer", "countdown", scene)?.let { (color, size) ->
          val o = appWidgetManager.getAppWidgetOptions(id)
          val h = o.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 0).toFloat()
          val w = o.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0).toFloat()
          val aspect = if (look.shape == WidgetLooks.Shape.medium) 364f / 170f else 1f
          val shown = minOf(h, w / aspect).takeIf { it > 0f } ?: 110f
          views.setTextColor(timer, color)
          views.setTextViewTextSize(timer, TypedValue.COMPLEX_UNIT_DIP, size * shown)
        }
      } else {
        views = RemoteViews(context.packageName, R.layout.prayer_widget)
        timer = R.id.prayer_timer
        views.setTextViewText(R.id.prayer_name, name)
        views.setOnClickPendingIntent(R.id.prayer_root, open)
      }
      if (next != null) {
        views.setViewVisibility(timer, View.VISIBLE)
        views.setChronometer(timer, SystemClock.elapsedRealtime() + (next.at - now), null, true)
        views.setChronometerCountDown(timer, true)
      } else {
        views.setViewVisibility(timer, View.GONE)
      }
      appWidgetManager.updateAppWidget(id, views)
    }
    next?.let { schedule(context, it.at) }
  }

  /** Draws the widgets again just after [at], the next adhan. */
  private fun schedule(context: Context, at: Long) {
    val ids =
        AppWidgetManager.getInstance(context)
            .getAppWidgetIds(ComponentName(context, PrayerWidgetProvider::class.java))
    if (ids.isEmpty()) return
    val intent =
        Intent(context, PrayerWidgetProvider::class.java).apply {
          action = AppWidgetManager.ACTION_APPWIDGET_UPDATE
          putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids)
        }
    val pending =
        PendingIntent.getBroadcast(
            context,
            NEXT_PRAYER_REQUEST,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    // Not exact: the countdown shows the time meanwhile; a minute late is fine.
    context.getSystemService(AlarmManager::class.java)?.set(AlarmManager.RTC, at + 2_000, pending)
  }

  // Resized: the nearer picture for the new size.
  override fun onAppWidgetOptionsChanged(
      context: Context,
      appWidgetManager: AppWidgetManager,
      appWidgetId: Int,
      newOptions: Bundle,
  ) = redraw(context, this, intArrayOf(appWidgetId))

  companion object {
    const val NEXT_PRAYER_REQUEST = 7311
  }
}
