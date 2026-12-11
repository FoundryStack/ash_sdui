## Why

With many extensions, the engine needs three more properties: upgrades that break nothing, observability, and data protection. Today:

- A stored layout is never migrated. When a component changes shape, a saved tree breaks at render.
- An unknown component renders a placeholder (`lib/ash_sdui/components/sdui_root.ex:195-199`), but an exception inside a component takes down the whole LiveView, and nothing is logged about either.
- There is no `:telemetry` call anywhere in `lib/`. No one can see which extensions are slow, or which are unused and can be removed.
- Nothing explains which rung produced a node, so debugging a customised screen means reading code.
- Nothing bounds a screen's node count or query cost.

The layout cache key is handled separately in `key-the-layout-cache-by-tenant`.

## What Changes

- **Migrations of stored layouts.** A new component version declares `migrate` from the old one. A stored tree is upgraded on read and by a background job. If a migration fails, the screen is built from the code layout and the error is logged.
- **Slots before replacement.** A recipe declares named slots (`card.sidebar`, `toolbar.extra`), and a product puts its widget in one. Full replacement is for when slots and options are not enough.
- **A failing node is isolated.** An exception in a component gives a placeholder in that node's place, a telemetry event and an error log entry. The rest of the screen keeps working. The existing placeholder for an unknown component also logs.
- **Telemetry and a census.** `:telemetry` events for render and load, per component and recipe. A census shows which products and tenants use which replacements, edits and versions.
- **A deprecation policy.** `@deprecated` on a component version warns at the product's compile time. A version is removed only after N releases, and only when the census shows zero uses.
- **Explain a screen.** In development, `AshSDUI.explain/2` and a highlight overlay show which rung produced each node: tenant layout, recipe, edit or replacement.
- **Golden screen snapshots.** A product test captures the tree of each `ui_view`. A package upgrade shows the screen diff in review, and Storybook adds a visual comparison.
- **A layout never widens access.** Data still goes through Ash with the actor and field policies. A layout is validated against allowed components and fields when it is saved. Each change is written to the audit log and can be rolled back to any version.
- **Screen budgets.** A limit on node count and query cost per screen, checked in CI and warned about in the layout editor.

## Mobile first

The census counts installed app versions next to tenants, from the client manifests (`screen-document/FR-3`). A component version is not removed while an app version that the server still serves draws it. Golden snapshots are taken at each width class and include the screen document, so the web and the app are reviewed from the same diff. Budgets are tighter at `compact`, where a weak network pays for every node.

## Non-Goals

- A metrics backend. Telemetry is emitted, and the product decides where it goes.
- Automatic removal of deprecated versions.

## Capabilities

### New Capabilities

- `engine-quality`: layout migrations, slots, node fault isolation, telemetry and census, deprecation, explain, golden snapshots, layout validation and screen budgets.

## Impact

- **Order:** node fault isolation and layout validation come before tenant layouts (`let-a-product-extend-the-engine`). Slots and golden snapshots come before a product's first recipe. Telemetry, the census and deprecation come before the first removal of a component version.
- Changed: `lib/ash_sdui/components/sdui_root.ex`, `lib/ash_sdui/renderer.ex`, `lib/ash_sdui/layout.ex`, `lib/ash_sdui/layout_recipe.ex`. New: `lib/ash_sdui/explain.ex`, `lib/ash_sdui/telemetry.ex`.
