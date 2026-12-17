package app.tibyan.tibyan

import app.tibyan.tibyan.AdhanPolicy.Playback
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class AdhanPolicyTest {
    @Test
    fun completedBeforeCueOmitsOnlySalawatFromTheQueue() {
        val adhan = "/adhan/short.m4a"
        val salawat = "/extras/salawat_minshawi.m4a"
        val dua = "/extras/dua_shaarawy.m4a"
        for (queue in listOf(listOf(adhan, dua, salawat), listOf(adhan, salawat, dua))) {
            assertEquals(listOf(adhan, dua), AdhanPolicy.withoutPlayedSalawat(queue, true))
            assertEquals(queue, AdhanPolicy.withoutPlayedSalawat(queue, false))
        }
    }

    @Test
    fun aCallAlwaysGetsASilentNotice() {
        for (choice in listOf("notify", "short", "full", null)) {
            assertEquals(Playback.SILENT_NOTICE, AdhanPolicy.decide(true, true, choice))
            assertEquals(Playback.SILENT_NOTICE, AdhanPolicy.decide(true, false, choice))
            assertEquals(Playback.SILENT_NOTICE, AdhanPolicy.decide(true, false, choice, manual = true))
        }
    }

    @Test
    fun inUseFollowsTheChoice() {
        assertEquals(Playback.NOTICE, AdhanPolicy.decide(false, true, "notify"))
        assertEquals(Playback.NOTICE, AdhanPolicy.decide(false, true, null))
        assertEquals(Playback.SHORT, AdhanPolicy.decide(false, true, "short"))
        assertEquals(Playback.FULL, AdhanPolicy.decide(false, true, "full"))
        assertEquals(Playback.FULL, AdhanPolicy.decide(false, true, "notify", manual = true))
    }

    @Test
    fun idlePlaysInFull() {
        for (choice in listOf("notify", "short", "full")) {
            assertEquals(Playback.FULL, AdhanPolicy.decide(false, false, choice))
        }
    }

    @Test
    fun aStopHoldsForTwoMinutesUnlessAskedFor() {
        val stop = 1_000_000L
        assertTrue(AdhanPolicy.heldByStop(stop, stop + 1_000, manual = false))
        assertTrue(AdhanPolicy.heldByStop(stop, stop + 119_000, manual = false))
        assertFalse(AdhanPolicy.heldByStop(stop, stop + 121_000, manual = false))
        assertFalse(AdhanPolicy.heldByStop(stop, stop + 1_000, manual = true))
        assertFalse(AdhanPolicy.heldByStop(0, stop, manual = false))
    }

    @Test
    fun stoppingTheSalawatNeverHoldsTheAdhan() {
        val stop = 1_000_000L
        // The adhan right after a stopped salawat plays.
        assertFalse(AdhanPolicy.heldByStop(stop, stop + 1_000, false, stoppedQuiet = true, incomingQuiet = false))
        // Another salawat is still held.
        assertTrue(AdhanPolicy.heldByStop(stop, stop + 1_000, false, stoppedQuiet = true, incomingQuiet = true))
        // A stopped adhan still holds a duplicate adhan.
        assertTrue(AdhanPolicy.heldByStop(stop, stop + 1_000, false, stoppedQuiet = false, incomingQuiet = false))
    }

    @Test
    fun aLateSalawatNeverCutsIntoTheAdhan() {
        val at = 5_000_000L
        // On time, nothing playing: plays.
        assertFalse(AdhanPolicy.dropQuiet(true, adhanPlaying = false, scheduledAt = at, now = at + 1_000))
        // Late beyond the grace: dropped.
        assertTrue(AdhanPolicy.dropQuiet(true, adhanPlaying = false, scheduledAt = at, now = at + 21_000))
        // An adhan plays: dropped, the adhan goes on.
        assertTrue(AdhanPolicy.dropQuiet(true, adhanPlaying = true, scheduledAt = at, now = at))
        // An adhan is never dropped, however late or whatever plays.
        assertFalse(AdhanPolicy.dropQuiet(false, adhanPlaying = true, scheduledAt = at, now = at + 600_000))
    }

    @Test
    fun anAlertFiresOnceEvenAfterAReschedule() {
        val log = AdhanPolicy.FiredLog(null)
        assertTrue(log.record(500L, 1_000L))
        // Saved and read back (the receiver runs in a new process).
        val again = AdhanPolicy.FiredLog(log.toJson())
        assertTrue(again.has(500L))
        assertFalse(again.record(500L, 2_000L))
        assertTrue(again.record(600L, 2_000L))
    }

    @Test
    fun firedAlertsAreForgottenAfterADay() {
        val log = AdhanPolicy.FiredLog(null)
        log.record(500L, 0L)
        log.prune(AdhanPolicy.FIRED_KEEP_MS + 1)
        assertFalse(log.has(500L))
        assertFalse(AdhanPolicy.FiredLog("not json").has(1L))
    }

    @Test
    fun aRefusedFocusStillSoundsFromAndroid15() {
        // Android 15+ refuses focus to an alarm-woken app with the screen off.
        assertTrue(AdhanPolicy.soundsWithoutFocus(35))
        assertTrue(AdhanPolicy.soundsWithoutFocus(36))
        assertFalse(AdhanPolicy.soundsWithoutFocus(34))
    }
}
