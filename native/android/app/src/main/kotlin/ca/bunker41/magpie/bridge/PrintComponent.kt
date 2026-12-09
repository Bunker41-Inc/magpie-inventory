package ca.bunker41.magpie.bridge

import android.print.PrintAttributes
import android.print.PrintManager
import android.util.Log
import ca.bunker41.magpie.bridge.BridgeJson.string
import dev.hotwire.core.bridge.BridgeComponent
import dev.hotwire.core.bridge.BridgeDelegate
import dev.hotwire.core.bridge.Message
import dev.hotwire.navigation.destinations.HotwireDestination

/**
 * `print` bridge component: web -> native "print" { title }. The system print dialog for the page
 * on screen (docs/NATIVE.md), as the iPhone app's PrintComponent: window.print() does nothing in
 * the app's web view. The page's print styles apply, as when printing from a browser.
 */
class PrintComponent(
    name: String,
    private val delegate: BridgeDelegate<HotwireDestination>,
) : BridgeComponent<HotwireDestination>(name, delegate) {

    override fun onReceive(message: Message) {
        if (message.event != "print") {
            Log.w("PrintComponent", "Unknown event '${message.event}'")
            return
        }
        val title = BridgeJson.objectOf(message.jsonData).string("title")
        val fragment = delegate.destination.fragment
        fragment.view?.post {
            val context = fragment.context ?: return@post
            val webView = delegate.destination.navigator.session.webView
            val name = jobName(title)
            context.getSystemService(PrintManager::class.java)
                ?.print(name, webView.createPrintDocumentAdapter(name), PrintAttributes.Builder().build())
        }
    }

    companion object {
        /** The name the print job goes by in the print queue: the page's title, else "Magpie". */
        fun jobName(title: String?): String = title?.trim().takeUnless { it.isNullOrEmpty() } ?: "Magpie"
    }
}
