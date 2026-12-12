## Why

New capabilities should not land on a package that lives on five branches and is expensive to test.

- The code is split across `harden/wave-2` (0.4.0), `gap/availability-and-data-action`, `fix/recipe-field-narrowing`, `spike/grid` and `spike/order`. The first consumer is pinned to the commit `integrate/sdui 3c3a5f8`, not to a tag.
- The registry discovers components by walking every module of every loaded application (`lib/ash_sdui/registry.ex:122`, `Application.spec(:modules)`). In the consumer's suite that is about 10.8k modules and about 500 MB per test VM.
- Components carry DaisyUI classes inline (`lib/ash_sdui/components/record_list.ex:51`, `class="table"`; 25 such lines across six components), so a product cannot restyle without replacing components.
- `AshSDUI.I18n` already routes built-in strings through the `ash_sdui` Gettext domain (`lib/ash_sdui/i18n.ex:5`), and `priv/gettext/ru` exists. A field label is `label:`, a Gettext `label_key:`, or else the titlecased name (`lib/ash_sdui/resource/info.ex:102-118`); the attribute's `description` is never used.
- Every product writes its own LiveView per resource. `use AshSDUI.LiveResource` (`lib/ash_sdui/live_resource.ex:15`) is per module, and there is no router macro.
- There is `AGENTS.md` but no `usage-rules.md`, and the README describes a `ui_attribute` the DSL does not have.

## What Changes

- **One line of versions.** Merge `harden/wave-2`, `gap/availability-and-data-action` and `fix/recipe-field-narrowing` into `main`. Close `spike/grid` and `spike/order`, keeping only the tree and grid work for the special views. Consumers pin a tag.
- **A registry without a scan.** A Spark transformer registers each resource's views and each `use AshSDUI.Component` module at compile time into `:persistent_term`, the way `register_component.ex` already does for resources. The `Application.spec(:modules)` walk goes.
- **A theme through tokens.** An `AshSDUI.Theme` behaviour, `class_for(node_kind, variant)`, holds every class string. The default theme is today's DaisyUI. Colours, spacing and fonts are CSS variables, so the cheapest restyle needs no Elixir.
- **Labels from the resource.** Field labels come from `ui_field label:` or `label_key:`, then the attribute's `description`, then the titlecased name. Russian ships complete in `priv/gettext/ru`.
- **One LiveView for all views.** A router macro `ash_sdui_routes "/app", domains: [...]` mounts one LiveView that finds the resource and view from the path. A product keeps its own LiveView for screens the DSL does not cover.
- **Published with rules.** Hex release with `usage-rules.md`, and reference docs generated from the Spark DSL (`mix spark.cheat_sheets`).

## Mobile first

The router macro serves the same paths to the responsive web shell (`lay-out-the-web-for-phones`) and, through `AshSDUI.Plug.Screen`, to installed apps. Theme tokens are the only place a width class may change spacing or type size.

## Non-Goals

- New components or recipes. This change only consolidates.
- Replacing DaisyUI as the default look.

## Capabilities

### New Capabilities

- `registry`: compile-time registration of components and views.
- `theme`: class and token lookup for every component.
- `routing`: one LiveView and router macro for all declared views.

## Impact

- **Order:** first. Every other change lands on the merged `main`.
- Done when the first consumer's suite passes on a tag cut from `main`, a test VM stays under 150 MB, and no component holds a user-facing string outside Gettext or a class outside the theme.
- Changed: `lib/ash_sdui/registry.ex`, every module under `lib/ash_sdui/components/`, `lib/ash_sdui/i18n.ex`. New: `lib/ash_sdui/theme.ex`, `lib/ash_sdui/router.ex`, `usage-rules.md`.
