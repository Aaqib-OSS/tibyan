package app.tibyan.tibyan

import org.junit.Assert.assertEquals
import org.junit.Test

class AdhanToneTest {
    @Test
    fun toneEndKeepsTheScene() {
        assertEquals("tone", AdhanPolicy.endedEvent(false, endedOnTone = true))
    }

    @Test
    fun adhanEndClosesAsBefore() {
        assertEquals(false, AdhanPolicy.endedEvent(false, endedOnTone = false))
        assertEquals(true, AdhanPolicy.endedEvent(true, endedOnTone = false))
        assertEquals(true, AdhanPolicy.endedEvent(true, endedOnTone = true))
    }
}
