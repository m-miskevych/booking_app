import { Controller } from "@hotwired/stimulus"

// Asks for confirmation before a form is submitted. The text comes from the server
// (data attribute); the server still decides whether the action is allowed.
export default class extends Controller {
  static values = { message: String }

  ask(event) {
    if (!window.confirm(this.messageValue)) {
      event.preventDefault()
    }
  }
}
