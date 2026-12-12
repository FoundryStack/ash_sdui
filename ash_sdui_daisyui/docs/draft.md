# Draft: daisyui-renderer-kit

Owner request (2026-12-11): the RESHER UI kit is built on `ash_sdui_daisyui`
and supports every daisyUI component out of the box.

## Practices applied

- **One source of truth.** `AshSDUIDaisyUI.Catalog` holds one row per
  component: category, base class, literal modifier classes, example. Nothing
  else lists components.
- **Derive over declare.** From each row the kit derives the function
  component facade, the SDUI module and its registry name, the modifier values
  (`"primary"` from `btn-primary`), the docs, one render test, and one gallery
  tile. Adding a row adds all of them.
- **Remove over toggle.** No "use kit" flag. The kit claims core node names by
  registry precedence; removing the dependency removes the claim and core
  rendering returns.
- **Hermetic tests.** Kit tests start nothing, render to strings, and read only
  the catalog and the kit source; no endpoint, database, or network.
- **Behavior in core, markup in the kit.** Intent visibility, status variants,
  list query state, and form fields stay in public core functions; kit
  renderers call them instead of copying them.

## Requirements

| Id | Requirement | Proof |
| --- | --- | --- |
| DUI-FR-1 | `ash_sdui_daisyui/` is a separate mix package depending on `{:ash_sdui, path: ".."}`; apps take it by git with `sparse: "ash_sdui_daisyui"` and declare `ash_sdui` with `override: true`. | `mix.exs`, README |
| DUI-FR-2 | The catalog lists every daisyUI 5 component (actions, data display, navigation, feedback, data input, layout, mockups). | `CatalogTest` "covers every daisyUI 5 component" |
| DUI-FR-3 | Every catalog component is a Phoenix function component on `AshSDUIDaisyUI.Components`. | `CatalogTest` facade equality per entry |
| DUI-FR-4 | Every catalog component is an SDUI component registered in `AshSDUI.Registry` as `"DaisyUI.<Name>@v1"`; node props become component props, child nodes render into the body or the part their region names. | `CatalogTest` per entry, SDUI card tree test |
| DUI-FR-5 | Semantic nodes get daisyUI rendering from kit components without renaming: the kit claims `AshSDUI.<Node>@v1` with precedence 10; core works without the kit. | `SemanticTest`, core `RegistryTest` precedence tests |
| DUI-FR-6 | Generated `AshSDUI.LiveResource` screens render semantic nodes through the registry (`AshSDUI.Registry.module_for/2`). | `AshSDUI.LiveResource.Render` |
| DUI-FR-7 | Theming only through daisyUI CSS variables: no literal colors in kit source; inline styles only for daisyUI component variables (`--value`) or a hero background image. | `ThemeTest` |
| DUI-FR-8 | One render test per registered component, derived from the catalog. | `CatalogTest` |
| DUI-FR-9 | A gallery page lists every component; demo route `/daisyui`, Storybook page `components/daisyui_catalog`. | `CatalogTest` gallery test, `SduiDemoWeb.Live.DaisyUILiveTest` |

## Decisions

- Toggle-like modifiers (`btn-active`, `modal-open`, ...) live under `mode`,
  not `state`: SDUI nodes receive the runtime `state`, and modifier lookup
  ignores non-scalar values.
- Kit components declare no `attr`s: the catalog is the contract, defaults are
  applied in `AshSDUIDaisyUI.Helpers.prepare/3`, and the same function renders
  from HEEx and from `SDUIRoot` (which calls `render/1` directly).
- `SelectionBar`, `StreamList`, and `GenericView` keep core rendering for now.
- Calendar renders Cally markup (`cally`); the app loads the Cally script.
