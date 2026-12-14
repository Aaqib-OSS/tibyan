package app.tibyan.tibyan

import app.tibyan.tibyan.SettingsLinks.Link
import org.junit.Assert.assertEquals
import org.junit.Test

class SettingsLinksTest {
    private fun actions(link: Link, sdk: Int) = SettingsLinks.pages(link, sdk, "adhan").map { it.action }

    @Test
    fun batteryTriesTheAppBatteryPageThenTheDetailsPage() {
        assertEquals(
            listOf(SettingsLinks.POWER_USAGE_DETAIL, SettingsLinks.APP_DETAILS),
            actions(Link.BATTERY, 34),
        )
    }

    @Test
    fun everyLinkEndsWithTheDetailsPage() {
        for (link in Link.values()) {
            for (sdk in listOf(24, 26, 31, 34, 35)) {
                assertEquals(SettingsLinks.APP_DETAILS, actions(link, sdk).last())
            }
        }
    }

    @Test
    fun deepPagesOnlyWhereTheSystemHasThem() {
        assertEquals(listOf(SettingsLinks.APP_DETAILS), actions(Link.EXACT, 30))
        assertEquals(SettingsLinks.EXACT_ALARM, actions(Link.EXACT, 31).first())
        assertEquals(SettingsLinks.APP_NOTIFICATIONS, actions(Link.FULL_SCREEN, 33).first())
        assertEquals(SettingsLinks.FULL_SCREEN, actions(Link.FULL_SCREEN, 34).first())
        assertEquals(SettingsLinks.CHANNEL_NOTIFICATIONS, actions(Link.CHANNEL, 34).first())
    }

    @Test
    fun picksTheFirstPageThatResolvesElseTheLast() {
        val pages = SettingsLinks.pages(Link.BATTERY, 34)
        assertEquals(pages[0], SettingsLinks.first(pages) { true })
        // The battery page is missing (Samsung, Xiaomi…): the details page.
        assertEquals(pages[1], SettingsLinks.first(pages) { it.action != SettingsLinks.POWER_USAGE_DETAIL })
        assertEquals(pages.last(), SettingsLinks.first(pages) { false })
    }

    @Test
    fun channelPageCarriesTheChannel() {
        val page = SettingsLinks.pages(Link.CHANNEL, 34, "adhan").first()
        assertEquals("adhan", page.extras[SettingsLinks.EXTRA_CHANNEL])
    }
}
