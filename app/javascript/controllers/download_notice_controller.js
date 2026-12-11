import { Controller } from "@hotwired/stimulus"
import { toast } from "lib/toast"

// Export links: a file download leaves the page as it was, so say it started
// ("Your Excel file is downloading…") with an ordinary toast.
export default class extends Controller {
  static values = { message: String }

  show() {
    toast(this.messageValue)
  }
}
