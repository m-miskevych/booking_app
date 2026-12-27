import { Controller } from "@hotwired/stimulus"

// Shows the computed end of a session (start + 60 minutes) in the trainer booking
// form. Display only: the server computes the stored end. No text lives here.
export default class extends Controller {
  static targets = ["start", "output"]

  connect() {
    this.update()
  }

  update() {
    const match = /^(\d{2}):(\d{2})$/.exec(this.startTarget.value)
    if (!match) {
      this.outputTarget.textContent = ""
      return
    }
    const total = Number(match[1]) * 60 + Number(match[2]) + 60
    const hours = String(Math.floor(total / 60) % 24).padStart(2, "0")
    const minutes = String(total % 60).padStart(2, "0")
    this.outputTarget.textContent = `${hours}:${minutes}`
  }
}
