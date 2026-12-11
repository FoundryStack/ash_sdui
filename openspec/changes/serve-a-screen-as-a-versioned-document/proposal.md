## Why

Products built on ash_sdui are mobile first: a field engineer inspects, photographs and signs off on a phone, often on a weak network. Today only a LiveView page can draw an ash_sdui screen.

- `AshSDUI.Components.SDUIRoot` renders `AshSDUI.Renderer.TreeNode` straight to HEEx (`lib/ash_sdui/components/sdui_root.ex:36-60`). The tree never leaves the server.
- A component's contract is its name with a version and a data fragment (`lib/ash_sdui/component.ex:36-52`). There is no props schema a client could generate types from, and no answer for a client that does not know the component.
- An installed app stays on its version for months. The server must keep serving it while components evolve, which is the usual server-driven UI practice: the client states what it supports, and the server simplifies or leaves out the rest.

## What Changes

- **A screen is a document** (`screen-document/FR-1`). `AshSDUI.Document.build/2` turns a resolved view or layout into a JSON-encodable map: `schema`, `screen`, a `root` node tree, `intents` and `bindings`. Each node carries its component as `Name@vN`, its props and its data. Data is loaded on the server through each component's fragment with the request's actor and tenant, so the client knows nothing about Ash.
- **Every contract is published as a schema** (`screen-document/FR-2`). A component declares `props:` as a schema next to its `fragment:`. `mix ash_sdui.schema` writes a JSON Schema for the document and for each component, plus TypeScript types, and `--check` fails when they are stale.
- **The client says what it can draw** (`screen-document/FR-3`). A client manifest names the `schema` major it reads and the component majors it draws. For each node the server picks the component if supported, else the first supported entry of the component's declared `fallback:` chain, else leaves the node out. A node marked `required: true` that cannot be drawn turns the screen into `UpdateRequired@v1`, which every client draws from its first release. Each fallback and omission emits telemetry.
- **Built-in recipes are mobile first** (`screen-document/FR-4`). At width class `compact` the generic recipes lay out one column in region order, show list rows instead of tables, and put intents in a bottom bar: the primary intent and an overflow. Wider classes add columns. The width class comes from `context.device`, which LiveView fills from the viewport, so the web gets the same layouts.
- **A screen is served over HTTP** (`screen-document/FR-5`). `AshSDUI.Plug.Screen` answers `GET <mount>/screens/:screen` with the document, an `ETag` over its bytes, and `304` on a matching `If-None-Match`. The product's pipeline sets the actor and tenant, and authorization stays in Ash.
- **Device inputs have contracts** (`screen-document/FR-6`). `PhotoCapture@v1`, `CodeScanner@v1`, `Location@v1` and `Signature@v1` are built-in contracts, each with a web fallback (file input, typed code, address field, typed name).
- **Any client can prove it draws correctly** (`screen-document/FR-7`). `mix ash_sdui.schema` also writes conformance fixtures: documents, each with the outcome a client must produce. The React Native client runs them now, and a later Swift or Kotlin client runs the same files.

## Capabilities

### New Capabilities

- `screen-document`: the document a client draws, its schema, negotiation with the client and delivery over HTTP.

## Impact

- **Order:** `key-the-layout-cache-by-tenant` lands first, because documents are built from cached per-tenant layouts.
- New: `lib/ash_sdui/document.ex`, `lib/ash_sdui/document/negotiation.ex`, `lib/ash_sdui/plug/screen.ex`, `lib/mix/tasks/ash_sdui.schema.ex`, `priv/schema/`.
- Changed: `lib/ash_sdui/component.ex` (`props:`, `fallback:`, `required:`), `lib/ash_sdui/registry.ex` (contract metadata), `lib/ash_sdui/recipes/generic_resource.ex` (width classes).
- LiveView keeps rendering `TreeNode`. A conformance test asserts that the document and the LiveView render show the same nodes for each built-in recipe, so the two paths cannot drift.
- **Clients:** the owner chose React Native with Expo first (2026-12-08). Native Swift and Kotlin come later and are not built now. The protocol is kept client-agnostic for them: JSON Schema is the source, TypeScript is generated from it, and conformance fixtures are shared (`design.md`).
