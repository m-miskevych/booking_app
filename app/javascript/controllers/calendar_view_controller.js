import { Controller } from "@hotwired/stimulus"
import { Turbo } from "@hotwired/turbo-rails"

// Trainer calendar opened without a valid `view`: the server renders the day view,
// and on screens of 768 px or more this controller switches to the week view
// without an extra history entry. A valid `view` is never changed here.
export default class extends Controller {
  static values = { weekUrl: String }

  // `data-calendar-view-state` records the decision: kept, stayed or switching.
  connect() {
    if (this.element.dataset.viewChosen !== "false") return this.record("kept")
    if (!window.matchMedia("(min-width: 768px)").matches) return this.record("stayed")

    this.record("switching")
    Turbo.visit(this.weekUrlValue, { action: "replace" })
  }

  record(state) {
    this.element.dataset.calendarViewState = state
  }
}
