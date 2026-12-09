package ca.bunker41.magpie.scanner

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ScanDebouncerTest {
    @Test
    fun `the same code within 1_5 s is ignored`() {
        val debouncer = ScanDebouncer()
        assertTrue(debouncer.accept("4006381333931", 10_000))
        assertFalse(debouncer.accept("4006381333931", 10_001))
        assertFalse(debouncer.accept("4006381333931", 11_499))
    }

    @Test
    fun `the same code is accepted again once 1_5 s have passed since it was accepted`() {
        val debouncer = ScanDebouncer()
        assertTrue(debouncer.accept("A", 0))
        assertFalse(debouncer.accept("A", 1_000)) // ignored reads don't extend the window
        assertTrue(debouncer.accept("A", 1_500))
        assertFalse(debouncer.accept("A", 2_999))
        assertTrue(debouncer.accept("A", 3_000))
    }

    @Test
    fun `different codes are never suppressed`() {
        val debouncer = ScanDebouncer()
        assertTrue(debouncer.accept("A", 0))
        assertTrue(debouncer.accept("B", 10))
        assertTrue(debouncer.accept("C", 20))
    }

    @Test
    fun `alternating codes in the same frame stream are each counted once per window`() {
        val debouncer = ScanDebouncer()
        val accepted = mutableListOf<String>()
        // Two labels in view; ML Kit reports them alternately every ~100 ms for 1.4 s.
        for (t in 0L until 1_400L step 100) {
            val code = if ((t / 100) % 2 == 0L) "A" else "B"
            if (debouncer.accept(code, t)) accepted += code
        }
        assertEquals(listOf("A", "B"), accepted)
    }

    @Test
    fun `custom window and reset`() {
        val debouncer = ScanDebouncer(windowMs = 100)
        assertTrue(debouncer.accept("A", 0))
        assertFalse(debouncer.accept("A", 99))
        debouncer.reset()
        assertTrue(debouncer.accept("A", 99))
    }

    @Test
    fun `tracking many distinct codes stays correct after pruning`() {
        val debouncer = ScanDebouncer()
        repeat(200) { assertTrue(debouncer.accept("code$it", it.toLong())) }
        assertFalse(debouncer.accept("code199", 300))
        assertTrue(debouncer.accept("code0", 1_600))
    }
}
