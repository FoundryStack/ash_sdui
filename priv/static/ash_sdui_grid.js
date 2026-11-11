// Hook of AshSDUI.Components.Grid: cell edit clicks, drag and drop of items
// between cells, and the rendered row window that follows scrolling.
const cellOf = (el) => {
  const cell = el.dataset.cell
  const at = cell.indexOf("|")
  return {row_id: cell.slice(0, at), column_id: cell.slice(at + 1)}
}

export const AshSDUIGrid = {
  mounted() {
    this.el.addEventListener("click", (e) => {
      const button = e.target.closest("[data-editable]")
      const cell = button && button.closest("[data-cell]")
      if (cell) this.pushEventTo(this.el, "edit", {cell: cell.dataset.cell})
    })
    this.el.addEventListener("dragstart", (e) => {
      const item = e.target.closest("[data-grid-item]")
      if (!item || item.getAttribute("draggable") !== "true") return
      e.dataTransfer.setData("text/plain", item.dataset.gridItem)
      e.dataTransfer.effectAllowed = "move"
    })
    this.el.addEventListener("dragover", (e) => {
      const cell = e.target.closest("[data-grid-drop]")
      if (!cell) return
      e.preventDefault()
      cell.classList.add("outline", "outline-2", "outline-primary")
    })
    this.el.addEventListener("dragleave", (e) => {
      const cell = e.target.closest("[data-grid-drop]")
      if (cell) cell.classList.remove("outline", "outline-2", "outline-primary")
    })
    this.el.addEventListener("drop", (e) => {
      const cell = e.target.closest("[data-grid-drop]")
      if (!cell) return
      e.preventDefault()
      cell.classList.remove("outline", "outline-2", "outline-primary")
      const itemId = e.dataTransfer.getData("text/plain")
      if (!itemId) return
      this.pushEventTo(this.el, "move", {item_id: itemId, ...cellOf(cell)})
    })
    this.scroller = this.el.querySelector("[data-grid-scroll]")
    this.onScroll = () => {
      if (this.frame) return
      this.frame = requestAnimationFrame(() => {
        this.frame = null
        this.follow()
      })
    }
    if (this.scroller) this.scroller.addEventListener("scroll", this.onScroll, {passive: true})
  },
  follow() {
    const size = Number(this.el.dataset.window)
    const height = Number(this.el.dataset.rowHeight)
    if (!size || !height) return
    const quarter = Math.floor(size / 4)
    const first = Math.floor(this.scroller.scrollTop / height)
    const offset = Math.max(0, first - quarter)
    if (Math.abs(offset - Number(this.el.dataset.offset)) < quarter) return
    this.el.dataset.offset = offset
    this.pushEventTo(this.el, "window", {offset})
  },
  destroyed() {
    if (this.scroller) this.scroller.removeEventListener("scroll", this.onScroll)
  },
}
