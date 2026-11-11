import "phoenix_html"
import {Socket} from "phoenix"
import {LiveSocket} from "phoenix_live_view"

let Hooks = {}

Hooks.AshSDUILineItemsKeys = {
  mounted() {
    this.el.addEventListener("keydown", (event) => {
      const col = event.target.dataset && event.target.dataset.col
      if (event.key !== "Enter" || !col) return
      event.preventDefault()
      const row = event.target.closest("tr")
      this.pending = {index: Number(row.dataset.row) + 1, col}
      this.focusPending()
    })
  },
  updated() { this.focusPending() },
  focusPending() {
    if (!this.pending) return
    const {index, col} = this.pending
    const next = this.el.querySelector(`tr[data-row="${index}"] [data-col="${col}"]`)
    if (next) { next.focus(); this.pending = null }
  }
}
let csrfToken = document.querySelector("meta[name='csrf-token']").getAttribute("content")
let liveSocket = new LiveSocket("/live", Socket, {params: {_csrf_token: csrfToken}, hooks: Hooks})

window.liveSocket = liveSocket
liveSocket.connect()
