package ca.bunker41.magpie.web

import ca.bunker41.magpie.web.WebCamera.Answer
import ca.bunker41.magpie.web.WebCamera.VIDEO_CAPTURE
import org.junit.Assert.assertEquals
import org.junit.Test

class WebCameraTest {
    private val app = "https://magpieinventory.com"

    private fun answer(
        origin: String? = "$app/",
        resources: List<String> = listOf(VIDEO_CAPTURE),
        granted: Boolean = false,
        explain: Boolean = false,
    ) = WebCamera.answer(origin, app, resources, granted, explain)

    @Test
    fun `Magpie's pages get the camera once the app has the permission`() {
        assertEquals(Answer.GRANT, answer(granted = true))
        assertEquals(Answer.GRANT, answer(origin = "https://MagpieInventory.com", granted = true))
    }

    @Test
    fun `without the permission it's asked for, with the reason first once it's been turned down`() {
        assertEquals(Answer.ASK, answer())
        assertEquals(Answer.EXPLAIN_THEN_ASK, answer(explain = true))
    }

    @Test
    fun `another origin never gets the camera, even with the permission`() {
        assertEquals(Answer.DENY, answer(origin = "https://attacker.example/", granted = true))
        assertEquals(Answer.DENY, answer(origin = "http://magpieinventory.com/", granted = true))
        assertEquals(Answer.DENY, answer(origin = "https://magpieinventory.com:8443/", granted = true))
        assertEquals(Answer.DENY, answer(origin = null, granted = true))
    }

    @Test
    fun `anything but the camera alone is left to Hotwire`() {
        assertEquals(Answer.NOT_CAMERA, answer(resources = listOf("android.webkit.resource.AUDIO_CAPTURE")))
        assertEquals(Answer.NOT_CAMERA, answer(resources = listOf(VIDEO_CAPTURE, "android.webkit.resource.AUDIO_CAPTURE")))
        assertEquals(Answer.NOT_CAMERA, answer(resources = emptyList()))
    }

    @Test
    fun `the debug build's own host and port count as Magpie's`() {
        assertEquals(Answer.GRANT, WebCamera.answer("http://10.0.2.2:3000/", "http://10.0.2.2:3000", listOf(VIDEO_CAPTURE), true, false))
        assertEquals(Answer.DENY, WebCamera.answer("http://10.0.2.2:3001/", "http://10.0.2.2:3000", listOf(VIDEO_CAPTURE), true, false))
    }
}
