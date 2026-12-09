package ca.bunker41.magpie.bridge

import org.junit.Assert.assertEquals
import org.junit.Test

class PrintComponentTest {
    @Test
    fun `the print job is named after the page, else Magpie`() {
        assertEquals("Shopping list", PrintComponent.jobName("  Shopping list "))
        assertEquals("Magpie", PrintComponent.jobName(" "))
        assertEquals("Magpie", PrintComponent.jobName(null))
    }
}
