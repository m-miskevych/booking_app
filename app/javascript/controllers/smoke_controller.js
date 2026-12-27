import { Controller } from "@hotwired/stimulus"

// Temporary controller for the step 1 smoke test. Step 3 removes it.
export default class extends Controller {
  static values = { readyText: String }

  connect() {
    this.element.textContent = this.readyTextValue
    this.element.dataset.smokeConnected = "true"
  }
}
