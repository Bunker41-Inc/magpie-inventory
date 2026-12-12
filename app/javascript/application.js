// Configure your import map in config/importmap.rb. Read more: https://github.com/rails/importmap-rails
import "@hotwired/turbo-rails"
import "controllers"
import { setupPWA } from "lib/pwa"
import { setupAccessibility } from "lib/accessibility"
import { setupNativeInPlace } from "lib/native_in_place"
import { setupLongSelects } from "lib/long_selects"
import { setupPress } from "lib/press"

setupPWA()
setupAccessibility()
setupNativeInPlace()
setupLongSelects()
setupPress()

// <html data-theme> is the account's Appearance setting. Turbo swaps the body
// on each visit but keeps <html>, so carry the new page's theme over; otherwise
// a change shows only after a full reload (in the native apps, a relaunch).
document.addEventListener("turbo:before-render", ({ detail }) => {
  const theme = detail.newBody.ownerDocument?.documentElement?.getAttribute("data-theme")
  if (theme !== null && theme !== undefined) document.documentElement.setAttribute("data-theme", theme)
})
