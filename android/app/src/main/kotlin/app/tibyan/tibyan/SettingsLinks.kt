package app.tibyan.tibyan

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Build

/**
 * The system pages the app sends the reader to, deepest first: each link
 * lists the pages to try, and the first one this phone can open is used
 * (the app's details page last, which every phone has).
 *
 * Pure data, so the order is tested without a device.
 */
object SettingsLinks {
    /** One page: an action, the app's package as data or extra, extras. */
    data class Page(
        val action: String,
        val packageData: Boolean = false,
        val packageExtra: Boolean = false,
        val extras: Map<String, String> = emptyMap(),
    )

    const val APP_DETAILS = "android.settings.APPLICATION_DETAILS_SETTINGS"
    const val POWER_USAGE_DETAIL = "android.settings.VIEW_ADVANCED_POWER_USAGE_DETAIL"
    const val EXACT_ALARM = "android.settings.REQUEST_SCHEDULE_EXACT_ALARM"
    const val FULL_SCREEN = "android.settings.MANAGE_APP_USE_FULL_SCREEN_INTENT"
    const val APP_NOTIFICATIONS = "android.settings.APP_NOTIFICATION_SETTINGS"
    const val CHANNEL_NOTIFICATIONS = "android.settings.CHANNEL_NOTIFICATION_SETTINGS"
    const val EXTRA_CHANNEL = "android.provider.extra.CHANNEL_ID"

    private val details = Page(APP_DETAILS, packageData = true)

    enum class Link { APP, BATTERY, EXACT, FULL_SCREEN, NOTIFICATIONS, CHANNEL }

    /** The pages to try for [link] on Android [sdk], deepest first. */
    fun pages(link: Link, sdk: Int, channel: String = ""): List<Page> = when (link) {
        // «App battery usage» (AOSP, Pixel, Motorola); no
        // REQUEST_IGNORE_BATTERY_OPTIMIZATIONS (Play policy).
        Link.BATTERY -> listOf(Page(POWER_USAGE_DETAIL, packageData = true), details)
        Link.EXACT -> (if (sdk >= 31) listOf(Page(EXACT_ALARM, packageData = true)) else emptyList()) +
            details
        Link.FULL_SCREEN -> (if (sdk >= 34) listOf(Page(FULL_SCREEN, packageData = true)) else emptyList()) +
            notificationPages(sdk)
        Link.NOTIFICATIONS -> notificationPages(sdk)
        Link.CHANNEL ->
            (if (sdk >= 26) {
                listOf(
                    Page(
                        CHANNEL_NOTIFICATIONS,
                        packageExtra = true,
                        extras = mapOf(EXTRA_CHANNEL to channel),
                    ),
                )
            } else {
                emptyList()
            }) + notificationPages(sdk)
        // Location, microphone and camera have no page of their own: the
        // app's details page, where «Permissions» is.
        Link.APP -> listOf(details)
    }

    private fun notificationPages(sdk: Int) =
        (if (sdk >= 26) listOf(Page(APP_NOTIFICATIONS, packageExtra = true)) else emptyList()) +
            details

    /** The first of [pages] that [opens]; the last one when none does. */
    fun <T> first(pages: List<T>, opens: (T) -> Boolean): T =
        pages.firstOrNull(opens) ?: pages.last()

    fun intent(page: Page, pkg: String): Intent = Intent(page.action).apply {
        if (page.packageData) data = Uri.fromParts("package", pkg, null)
        if (page.packageExtra) putExtra("android.provider.extra.APP_PACKAGE", pkg)
        for ((k, v) in page.extras) putExtra(k, v)
        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
    }

    /**
     * Opens the deepest page of [link] the phone resolves; false when even
     * the app's details page failed to open.
     */
    fun open(activity: Activity, link: Link, channel: String = ""): Boolean {
        val pkg = activity.packageName
        val pm = activity.packageManager
        val all = pages(link, Build.VERSION.SDK_INT, channel)
        // Where package visibility hides the settings app, nothing
        // resolves: every page is tried in order.
        val start = all.indexOf(first(all) { intent(it, pkg).resolveActivity(pm) != null })
            .takeIf { all.any { p -> intent(p, pkg).resolveActivity(pm) != null } } ?: 0
        for (p in all.drop(start)) {
            try {
                activity.startActivity(intent(p, pkg))
                return true
            } catch (_: Exception) {
                // Resolved but refused (an OEM's private page): the next.
            }
        }
        return false
    }
}
