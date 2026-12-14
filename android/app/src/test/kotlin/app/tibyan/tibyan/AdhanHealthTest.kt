package app.tibyan.tibyan

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class AdhanHealthTest {
    private fun r(
        notifications: Boolean = true,
        channel: Boolean = true,
        exact: Boolean = true,
        fullScreen: Boolean = true,
        battery: Boolean = true,
    ) = AdhanHealth.Report(notifications, channel, exact, fullScreen, battery)

    @Test
    fun allFineBlocksNothing() {
        assertEquals(emptyList<String>(), AdhanHealth.blocking(r(battery = false)))
    }

    @Test
    fun blockingInFixOrder() {
        assertEquals(
            listOf("exact", "channel", "fullScreen"),
            AdhanHealth.blocking(r(exact = false, channel = false, fullScreen = false)),
        )
        assertEquals("notifications", AdhanHealth.blocking(r(notifications = false, exact = false)).first())
    }

    @Test
    fun noticeOncePerDayAndOnlyWhenItCanShow() {
        assertTrue(AdhanHealth.shouldNotify(r(exact = false), null, "2026-345"))
        assertFalse(AdhanHealth.shouldNotify(r(exact = false), "2026-345", "2026-345"))
        assertTrue(AdhanHealth.shouldNotify(r(exact = false), "2026-344", "2026-345"))
        assertFalse(AdhanHealth.shouldNotify(r(notifications = false, exact = false), null, "2026-345"))
        assertFalse(AdhanHealth.shouldNotify(r(battery = false), null, "2026-345"))
    }
}
