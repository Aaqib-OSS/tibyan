package app.tibyan.tibyan

import org.junit.Assert.assertEquals
import org.junit.Test

/** Every permission request has its own code, or one answer reaches the wrong asker. */
class PermissionRequestCodesTest {
    @Test
    fun eachPermissionRequestHasItsOwnCode() {
        val codes = listOf(
            MainActivity.SAVE_REQUEST,
            PrayerNative.LOCATION_REQUEST,
            StudyVoice.REQUEST,
        )
        assertEquals(codes.size, codes.toSet().size)
    }
}
