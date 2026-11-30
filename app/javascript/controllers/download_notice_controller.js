import { Controller } from "@hotwired/stimulus"

// Export links: a file download leaves the page as it was, so say it started
// ("Your Excel file is downloading…") with an ordinary toast.
export default class extends Controller {
  static values = { message: String }

  show() {
    const flash = document.getElementById("flash")
    if (!flash || !this.messageValue) return
    const toast = document.createElement("div")
    toast.className = "toast pointer-events-auto flex items-start gap-3 max-w-md w-full sm:w-auto rounded-xl bg-raised shadow-pop px-4 py-3 text-[14px]"
    toast.dataset.controller = "toast"
    toast.dataset.toastTimeoutValue = "5000"
    const text = document.createElement("p")
    text.className = "flex-1"
    text.dataset.toastMessage = ""
    text.textContent = this.messageValue
    toast.append(text)
    flash.append(toast)
  }
}
