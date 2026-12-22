import { Controller } from "@hotwired/stimulus"

// New-ticket page: shows the sidebar tips that fit the chosen request
// type (TicketsHelper::TICKET_TIPS). Types without their own set use "it".
export default class extends Controller {
  static targets = ["set"]

  update(event) {
    const groups = this.setTargets.map((set) => set.dataset.group)
    const group = groups.includes(event.target.value) ? event.target.value : "it"
    this.setTargets.forEach((set) => { set.hidden = set.dataset.group !== group })
  }
}
