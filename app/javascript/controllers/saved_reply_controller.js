import { Controller } from "@hotwired/stimulus"

// Staff ticket page: picking a saved reply (SavedReply) puts its text into
// the comment box - appended after anything already typed - so it can be
// edited before posting. Reply texts arrive as a JSON object of id => body.
export default class extends Controller {
  static targets = ["body"]
  static values = { replies: Object }

  insert(event) {
    const text = this.repliesValue[event.target.value]
    if (!text) return

    const box = this.bodyTarget
    box.value = box.value.trim() ? `${box.value.trimEnd()}\n\n${text}` : text
    event.target.value = ""
    box.focus()
    box.setSelectionRange(box.value.length, box.value.length)
  }
}
