package ca.bunker41.magpie.bridge

import android.util.Log
import ca.bunker41.magpie.bridge.BridgeJson.string
import ca.bunker41.magpie.haptics.Haptics
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination

/** `haptics` bridge component: web -> native "feedback" { style: "success" | "error" | "light" }. */
class HapticsComponent(
    name: String,
    private val delegate: BridgeDelegate<HotwireDestination>,
) : BridgeComponent<HotwireDestination>(name, delegate) {

    override fun onReceive(message: Message) {
        if (message.event != "feedback") {
            Log.w("HapticsComponent", "Unknown event '${message.event}'")
            return
        }
        val fragment = delegate.destination.fragment
        val context = fragment.context ?: return
        val style = Haptics.styleOf(BridgeJson.objectOf(message.jsonData).string("style"))
        Haptics.perform(context, fragment.view, style)
    }
}
