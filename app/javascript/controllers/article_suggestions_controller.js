import { Controller } from "@hotwired/stimulus"

// On the new-ticket form: as the person types a summary/details, ask the
// server for matching Help Center articles (ArticlesController#suggest)
// and show them beside the form. The response is server-rendered,
// escaped HTML, so it's inserted as-is.
export default class extends Controller {
  static targets = ["input", "results"]
  static values = { url: String }

  connect() {
    this.lastQuery = ""
  }

  disconnect() {
    clearTimeout(this.timer)
    this.abort?.abort()
  }

  changed() {
    clearTimeout(this.timer)
    this.timer = setTimeout(() => this.fetch(), 400)
  }

  async fetch() {
    const query = this.inputTargets.map((el) => el.value).join(" ").trim()
    if (query === this.lastQuery) return
    this.lastQuery = query

    if (query.length < 8) {
      this.resultsTarget.innerHTML = ""
      return
    }

    this.abort?.abort()
    this.abort = new AbortController()
    try {
      // POST, not a query string, so ticket text stays out of URLs/logs.
      const body = new FormData()
      body.append("q", query.slice(0, 500))
      const token = document.querySelector('meta[name="csrf-token"]')?.content
      const response = await fetch(this.urlValue, {
        method: "POST",
        body,
        headers: { Accept: "text/html", "X-CSRF-Token": token },
        credentials: "same-origin",
        signal: this.abort.signal,
      })
      if (response.ok) this.resultsTarget.innerHTML = await response.text()
    } catch (error) {
      if (error.name !== "AbortError") console.warn("Article suggestions unavailable", error)
    }
  }
}
