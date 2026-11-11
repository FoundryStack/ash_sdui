import "phoenix_html"
import {Socket} from "phoenix"
import {LiveSocket} from "phoenix_live_view"
import {AshSDUIGrid} from "../../../../priv/static/ash_sdui_grid.js"

let Hooks = {AshSDUIGrid}

Hooks.AshSDUILineItemsKeys = {
  mounted() {
    this.el.addEventListener("keydown", (event) => this.keydown(event))
    this.el.addEventListener("paste", (event) => this.paste(event))
  },
  updated() { this.focusPending() },
  keydown(event) {
    const cell = event.target
    const col = cell.dataset && cell.dataset.col
    if (!col) return
    const row = Number(cell.closest("tr").dataset.row)
    if ((event.ctrlKey || event.metaKey) && event.key.toLowerCase() === "z") {
      event.preventDefault()
      this.pushEvent("line_items_undo", {line_items: this.el.dataset.lineItems})
    } else if (event.key === "Enter" || (event.key === "ArrowDown" && cell.tagName !== "SELECT")) {
      event.preventDefault()
      this.move(row + 1, col)
    } else if (event.key === "ArrowUp" && cell.tagName !== "SELECT") {
      event.preventDefault()
      this.move(row - 1, col)
    } else if (event.key === "ArrowLeft" && this.atEdge(cell, "start")) {
      this.moveColumn(event, cell, -1)
    } else if (event.key === "ArrowRight" && this.atEdge(cell, "end")) {
      this.moveColumn(event, cell, 1)
    }
  },
  paste(event) {
    const cell = event.target
    const text = event.clipboardData && event.clipboardData.getData("text/plain")
    if (!cell.dataset || !cell.dataset.col || !text || !/[\t\n]/.test(text)) return
    event.preventDefault()
    this.pushEvent("line_items_paste_cells", {
      line_items: this.el.dataset.lineItems,
      index: cell.closest("tr").dataset.row,
      col: cell.dataset.col,
      text
    })
  },
  atEdge(cell, edge) {
    if (cell.selectionStart == null) return true
    const position = edge === "start" ? 0 : cell.value.length
    return cell.selectionStart === position && cell.selectionEnd === position
  },
  moveColumn(event, cell, step) {
    const cells = Array.from(cell.closest("tr").querySelectorAll("[data-col]:not([readonly])"))
    const next = cells[cells.indexOf(cell) + step]
    if (next) { event.preventDefault(); next.focus() }
  },
  move(index, col) {
    this.pending = {index, col}
    this.focusPending()
  },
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
