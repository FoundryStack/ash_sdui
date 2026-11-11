import "phoenix_html"
import {Socket} from "phoenix"
import {LiveSocket} from "phoenix_live_view"
import {AshSDUIGrid} from "../../../../priv/static/ash_sdui_grid.js"

let Hooks = {AshSDUIGrid}
let csrfToken = document.querySelector("meta[name='csrf-token']").getAttribute("content")
let liveSocket = new LiveSocket("/live", Socket, {params: {_csrf_token: csrfToken}, hooks: Hooks})

window.liveSocket = liveSocket
liveSocket.connect()
