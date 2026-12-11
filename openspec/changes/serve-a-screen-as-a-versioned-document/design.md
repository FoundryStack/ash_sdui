## Context

ash_sdui resolves a screen into `AshSDUI.View` and a layout tree, then renders the tree in LiveView. Mobile first adds a second kind of client, an installed app, which is drawn by code the server does not control and cannot update on deploy.

## Decisions

### The server sends data with the screen

Each node carries the result of its component's fragment. The alternative, where the client fetches data through AshJsonApi or GraphQL, would put Ash's resource model and policies on every client. With data inside the document, the client is a renderer and nothing else, and authorization runs once, on the server.

### The document shape

```json
{
  "schema": "ash_sdui/1",
  "screen": {"id": "case.show", "title": "Claim 2026-114", "version": "9f2c…"},
  "root": {
    "id": "n1", "component": "Card@v1", "region": "main",
    "props": {"title": "Claim 2026-114"},
    "data": {"status": "open", "author": "…"},
    "children": []
  },
  "intents": [],
  "bindings": []
}
```

- `schema` changes major only when an old client could misread the document. New optional fields do not bump it.
- `screen.version` is a hash of the document. It is the ETag and the client's cache key.
- Node ids are stable across builds of the same layout, so a later patch (`run-intents-and-bindings-over-a-channel`) can name a node.

### Negotiation by manifest

The client sends `x-sdui-client: <app id>/<app version>; schema=1; manifest=<sha256>`. On the first request for a hash it also sends the manifest body: `{"components": {"Card": [1], "Timeline": [1, 2]}}`. The server keeps manifests by hash. Headers stay small, and the server can answer «which app versions draw `Gantt@v2`» from what it has seen.

Resolution for each node:

1. The component's major is in the manifest → keep it.
2. Otherwise walk the component's `fallback:` chain, for example `Gantt@v1 → Timeline@v1 → List@v1`, and take the first supported entry. Its props are built by the fallback's declared `from/1` mapping.
3. Otherwise leave the node out. Its children go with it.
4. A node declared `required: true` that reaches step 3 replaces the whole screen with `UpdateRequired@v1`, carrying the store link the product configures.

A request with no manifest is treated as the LiveView renderer: every registered component is supported.

### Width classes, not breakpoints in recipes

Recipes know three width classes, `compact` (< 600 dp), `medium` and `expanded`, matching the classes native platforms use. A recipe orders regions by priority, and a renderer lays them out by class. The web reads the class from the viewport on connect and on resize.

### Client technology: React Native first, native later

Decided by the owner on 2026-12-08: the first client is **React Native with Expo**. Native Swift and Kotlin clients come later and are not built now, but the protocol must not stand in their way.

- React Native gives one codebase for iOS and Android. Its TypeScript types come from `mix ash_sdui.schema`, and maintained Expo modules cover the camera, code scanning, location, offline storage and push.
- **JSON Schema is the source of truth, not TypeScript.** `priv/schema/` holds JSON Schema, and TypeScript is generated from it. A Swift or Kotlin client generates its types from the same files with a standard JSON Schema generator. ash_sdui adds no Swift or Kotlin generator until such a client exists.
- **Nothing in the document is specific to one client.** There are no JavaScript expressions, style objects or hook names in props, only data. Layout is expressed as regions, priorities and width classes, never as CSS or React Native styles.
- **Conformance fixtures any client can run** (`screen-document/FR-7`). Fixtures are documents, each with the outcome a correct client must produce, written next to the schema. The React Native client runs them in its test suite now, and a native client runs the same files later. This is what lets a second client be added without asking the server team what the first one does.
- Device inputs are contracts with a value schema (`screen-document/FR-6`), not calls to Expo modules. A native client meets the same contract with platform APIs.

## Risks

- **Two renderers drift.** LiveView and native draw the same contract differently. Mitigation: the conformance test in the proposal, and component fixtures (P7 of the proposals doc) run against both.
- **Large documents on weak networks.** Mitigation: ETag and `304`, gzip, and paginated list data (`next` cursors in a list node's data) instead of whole collections.
- **A fallback hides a real need to update.** Mitigation: downgrade telemetry, counted by app version, and `required: true` on nodes whose absence would mislead.
