import { Controller } from "@hotwired/stimulus"

// Shows or hides the typed password. Text comes from the server (data-* values).
export default class extends Controller {
  static targets = ["input", "button"]
  static values = { showText: String, hideText: String }

  toggle() {
    const reveal = this.inputTarget.type === "password"
    this.inputTarget.type = reveal ? "text" : "password"
    this.buttonTarget.textContent = reveal ? this.hideTextValue : this.showTextValue
    this.buttonTarget.setAttribute("aria-pressed", String(reveal))
  }
}
