## Why

ash_sdui is an engine and a framework. It builds screens from a resource on its own, and a product tunes and extends them without touching the package. Most extension points exist already:

- a host component replaces a built-in one with the same name (`lib/ash_sdui/registry.ex:157-158`, built-in then override);
- `AshSDUI.LayoutRecipe` recipes (`lib/ash_sdui/layout_recipe.ex`);
- runtime recipe overrides (`lib/ash_sdui/runtime/recipe_overrides.ex`);
- layouts stored in the database (`lib/ash_sdui/layout/persistence.ex`).

What is missing is an order between these points and a contract that keeps extensions working when the package is upgraded.

- `source: :any` reads the code-registered layout first (`lib/ash_sdui/layout.ex:17`), so a stored layout with the same name never overrides it. A tenant cannot customise a generated screen.
- A component's contract is a name with a version and a fragment (`lib/ash_sdui/component.ex:36-52`). Nothing checks that a replacement accepts what the built-in accepted.

## What Changes

- **Six rungs, lowest first.** A product takes the lowest rung that is enough. Docs and `usage-rules.md` state this ladder:
  1. data: a tenant layout in the database;
  2. declaration: `ui_view` and `ui_field`;
  3. a point edit by node id;
  4. its own recipe;
  5. its own component;
  6. its own page in the shell.
- **A tenant layout wins over code.** The order becomes «tenant layout → code layout». If a stored tree fails validation (an unknown component, a removed field), the screen is built from the code layout and the error is logged for the administrator. A person never loses a screen to someone else's setting.
- **The component contract has a props schema.** A props schema joins the name and fragment (shared with `screen-document/FR-2`). `AshSDUI.Test` runs a product's replacement against the built-in's fixtures. A new major of a built-in does not break a replacement of the old major: it keeps working until the product moves.
- **Second-consumer rule.** A component is born in a product as an extension. When a second product needs it, it moves into ash_sdui unchanged, because it already follows the contract.
- **A snapshot of the extension surface.** Behaviour modules, built-in component names and their schemas go into an API snapshot. A change to the snapshot shows in review, and products learn of it before upgrading.

## Mobile first

Every rung reaches the installed app, because every rung produces the same layout tree that the screen document is built from. A product's own component carries a `fallback:` to a built-in contract, so an app version that does not know it still draws the screen. Rung 6 (own page) has no document form: in the app it shows as a link that opens the web page, and the docs say so.

## Non-Goals

- A visual layout editor. Tenant layouts are stored data, edited by any tool.
- Plugins loaded at runtime.

## Capabilities

### New Capabilities

- `extension`: the extension ladder, tenant-over-code layout resolution, the component contract and the surface snapshot.

## Impact

- **Order:** after `key-the-layout-cache-by-tenant`, which must be in place before tenant layouts are served.
- Changed: `lib/ash_sdui/layout.ex`, `lib/ash_sdui/component.ex`, `lib/ash_sdui/registry.ex`. New: the API snapshot file and its check.
