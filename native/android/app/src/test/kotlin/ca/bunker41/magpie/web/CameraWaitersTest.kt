package ca.bunker41.magpie.web

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class CameraWaitersTest {
    @Test
    fun `a request made while the dialog is up joins it, and both get the answer`() {
        val waiters = CameraWaiters()
        val answers = mutableListOf<String>()
        assertTrue("the first asks", waiters.add { answers += "first $it" })
        assertFalse("the second joins", waiters.add { answers += "second $it" })
        waiters.answer(true)
        assertEquals(listOf("first true", "second true"), answers)
    }

    @Test
    fun `each waiter is answered once, and the next request asks again`() {
        val waiters = CameraWaiters()
        var answers = 0
        waiters.add { answers++ }
        waiters.answer(false)
        waiters.answer(true)
        assertEquals(1, answers)
        assertTrue(waiters.add { answers++ })
    }
}
