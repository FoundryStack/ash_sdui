// Drag and drop for AshSDUI.Components.Grid: drop an item on a cell, the grid
// pushes "move" to its LiveComponent, which runs the declared Ash action.
export const AshSDUIGrid = {
  mounted() {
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
      this.pushEventTo(this.el, "move", {
        item_id: itemId,
        row_id: cell.dataset.rowId,
        column_id: cell.dataset.columnId,
      })
    })
  },
}
