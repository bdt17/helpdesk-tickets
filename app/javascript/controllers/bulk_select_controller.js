import { Controller } from "@hotwired/stimulus"

// Ticket and lead list bulk bar (on the #bulk-form element). The row checkboxes sit
// in the table, outside this element, and join the form with form="...",
// so changes are picked up at the document level.
export default class extends Controller {
  static targets = ["count", "submit"]

  connect() {
    this.onChange = this.onChange.bind(this)
    document.addEventListener("change", this.onChange)
    this.refresh()
  }

  disconnect() {
    document.removeEventListener("change", this.onChange)
  }

  get rows() {
    return Array.from(document.querySelectorAll(`input.bulk-row[form="${this.element.id}"]`))
  }

  onChange(event) {
    const input = event.target
    if (input.form !== this.element) return
    if (input.classList.contains("bulk-all")) this.rows.forEach((row) => { row.checked = input.checked })
    this.refresh()
  }

  refresh() {
    const selected = this.rows.filter((row) => row.checked).length
    this.countTarget.textContent = selected
    this.submitTarget.disabled = selected === 0
    const all = document.querySelector(`input.bulk-all[form="${this.element.id}"]`)
    if (all) {
      all.checked = selected > 0 && selected === this.rows.length
      all.indeterminate = selected > 0 && selected < this.rows.length
    }
  }
}
