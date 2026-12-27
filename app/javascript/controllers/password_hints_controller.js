import { Controller } from "@hotwired/stimulus"

// Marks the password rules as fulfilled while typing. Only a hint: the server
// decides whether a password is valid.
export default class extends Controller {
  static targets = ["input", "rule"]

  connect() {
    this.check()
  }

  check() {
    const value = this.inputTarget.value
    const rules = {
      length: value.length >= 12,
      uppercase: /\p{Lu}/u.test(value),
      digit: /\p{Nd}/u.test(value),
      special: /[^\p{L}\p{Nd}\s]/u.test(value)
    }
    this.ruleTargets.forEach((element) => {
      element.dataset.met = String(Boolean(rules[element.dataset.rule]))
    })
  }
}
