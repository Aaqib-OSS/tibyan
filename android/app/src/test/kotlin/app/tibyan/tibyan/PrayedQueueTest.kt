package app.tibyan.tibyan

import org.json.JSONArray
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Test

class PrayedQueueTest {
    @Test
    fun aMarkIsAddedOnce() {
        var q = PrayedQueue.add(null, "2026-12-12", "fajr")
        q = PrayedQueue.add(q, "2026-12-12", "fajr")
        q = PrayedQueue.add(q, "2026-12-12", "dhuhr")
        val a = JSONArray(q)
        assertEquals(2, a.length())
        assertEquals("dhuhr", a.getJSONObject(1).getString("prayer"))
    }

    @Test
    fun aBrokenQueueStartsAgain() {
        assertEquals(1, JSONArray(PrayedQueue.add("{oops", "2026-12-12", "asr")).length())
    }

    @Test
    fun onlyAsksStillToComeAreArmed() {
        val asks = JSONArray()
            .put(JSONObject().put("id", 9700).put("at", 1000L))
            .put(JSONObject().put("id", 9701).put("at", 3000L))
            .toString()
        assertEquals(listOf(9701), PrayedQueue.future(asks, 2000L).map { it.getInt("id") })
        assertEquals(emptyList<Any>(), PrayedQueue.future(null, 0))
    }
}
