// A toast from script, the same as the server's (shared/_flash, toast_controller.js reads it out): for something said
// on the spot, like a file starting to download or a scan that couldn't go where the cursor was.
export function toast(message, { alert = false, timeout = 5000 } = {}) {
  const flash = document.getElementById("flash")
  if (!flash || !message) return null
  const element = document.createElement("div")
  element.className = "toast pointer-events-auto flex items-start gap-3 max-w-md w-full sm:w-auto rounded-xl bg-raised shadow-pop px-4 py-3 text-[14px]"
  element.dataset.controller = "toast"
  element.dataset.toastKindValue = alert ? "alert" : "notice"
  element.dataset.toastTimeoutValue = String(timeout)
  const text = document.createElement("p")
  text.className = "flex-1"
  text.dataset.toastMessage = ""
  text.textContent = message
  element.append(text)
  flash.append(element)
  return element
}
