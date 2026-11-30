import { Controller } from "@hotwired/stimulus"

export default class extends Controller {
  static targets = ["previews"]

  previewPhotos(event) {
    if (!this.hasPreviewsTarget) return
    this.previewsTarget.innerHTML = ""
    Array.from(event.target.files || []).slice(0, 10).forEach(file => {
      const img = document.createElement("img")
      img.src = URL.createObjectURL(file)
      img.alt = ""
      img.className = "size-16 rounded-lg object-cover"
      img.onload = () => URL.revokeObjectURL(img.src)
      this.previewsTarget.appendChild(img)
    })
  }
}
