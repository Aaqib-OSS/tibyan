package app.tibyan.tibyan

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.PowerManager

/**
 * «صحة الأذان»: what keeps the adhan from sounding on time or showing over
 * the lock screen. Read by the app on open and resume, and here after a
 * reboot or an app update, when a notice is posted at once (at most one a
 * day) if the reader had the adhan on.
 */
object AdhanHealth {
    /** The checks, each true when fine. */
    data class Report(
        val notifications: Boolean,
        val channel: Boolean,
        val exact: Boolean,
        val fullScreen: Boolean,
        val battery: Boolean,
    ) {
        fun toMap(): Map<String, Boolean> = mapOf(
            "notifications" to notifications,
            "channel" to channel,
            "exact" to exact,
            "fullScreen" to fullScreen,
            "battery" to battery,
        )
    }

    /** The checks that stop the adhan, in the order they are fixed. */
    fun blocking(r: Report): List<String> = buildList {
        if (!r.notifications) add("notifications")
        if (!r.exact) add("exact")
        if (!r.channel) add("channel")
        if (!r.fullScreen) add("fullScreen")
    }

    /**
     * Whether to post the notice: notifications must be allowed (else
     * nothing can show), something else must be broken, and none was
     * posted today.
     */
    fun shouldNotify(r: Report, lastDay: String?, today: String): Boolean =
        r.notifications && blocking(r).isNotEmpty() && lastDay != today

    private const val PREFS = "tibyan_adhan_health"
    private const val LAST = "lastNoticeDay"
    private const val CHANNEL = "app.tibyan.adhan_health"
    const val NOTICE_ID = 7801

    fun read(ctx: Context): Report {
        val nm = ctx.getSystemService(NotificationManager::class.java)
        val notifications = nm.areNotificationsEnabled()
        val channel = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            // Not made yet (no adhan so far): made at full importance.
            val ch = nm.getNotificationChannel(AdhanService.CHANNEL)
            ch == null || ch.importance >= NotificationManager.IMPORTANCE_HIGH
        } else {
            true
        }
        val battery = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            ctx.getSystemService(PowerManager::class.java)
                .isIgnoringBatteryOptimizations(ctx.packageName) &&
                // «مقيّد» (background restricted) also holds alarms back.
                (Build.VERSION.SDK_INT < Build.VERSION_CODES.P ||
                    !ctx.getSystemService(android.app.ActivityManager::class.java)
                        .isBackgroundRestricted)
        } else {
            true
        }
        return Report(
            notifications = notifications,
            channel = channel,
            exact = AdhanAlarms.canExact(ctx),
            fullScreen = AdhanService.fullScreenAllowed(ctx, nm),
            battery = battery,
        )
    }

    private fun today(): String {
        val c = java.util.Calendar.getInstance()
        return "${c.get(java.util.Calendar.YEAR)}-${c.get(java.util.Calendar.DAY_OF_YEAR)}"
    }

    /** Posts «الأذان يحتاج إذنًا» when [shouldNotify]; true when posted. */
    fun notifyIfDue(ctx: Context): Boolean {
        val r = read(ctx)
        val prefs = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val day = today()
        if (!shouldNotify(r, prefs.getString(LAST, null), day)) return false
        val res = ctx.inAppLanguage()
        val nm = ctx.getSystemService(NotificationManager::class.java)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            nm.createNotificationChannel(
                NotificationChannel(
                    CHANNEL,
                    res.getString(R.string.adhan_health_channel),
                    NotificationManager.IMPORTANCE_DEFAULT,
                ),
            )
        }
        val open = PendingIntent.getActivity(
            ctx,
            NOTICE_ID,
            Intent(ctx, MainActivity::class.java)
                .setFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val b = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(ctx, CHANNEL)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(ctx)
        }
        val body = res.getString(
            when (blocking(r).first()) {
                "exact" -> R.string.adhan_health_exact
                "channel" -> R.string.adhan_health_channel_off
                else -> R.string.adhan_health_full_screen
            },
        )
        nm.notify(
            NOTICE_ID,
            b.setSmallIcon(R.drawable.ic_stat_tibyan)
                .setContentTitle(res.getString(R.string.adhan_health_title))
                .setContentText(body)
                .setStyle(Notification.BigTextStyle().bigText(body))
                .setContentIntent(open)
                .setAutoCancel(true)
                .build(),
        )
        prefs.edit().putString(LAST, day).apply()
        return true
    }

    /** After a reboot or an update: only for a reader with the adhan on. */
    fun checkAfterUpdate(ctx: Context) {
        if (!AdhanAlarms.hasAlerts(ctx)) return
        try {
            notifyIfDue(ctx)
        } catch (_: Exception) {}
    }
}
