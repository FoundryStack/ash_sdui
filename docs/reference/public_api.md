# Public API Map

This document lists the public package surface for `ash_sdui`.

## Preferred authoring path

Prefer these layers in order:

0. no code: `ash_sdui_routes/2` over derived declarations, plus app recipes
1. `AshSDUI.LiveResource`
2. `view/2`, `ui_field/2`, `ui_nested_form/2`, `ui_intent/2`, `ui_query/2`, and `ui_binding/2`
3. `ash_sdui_view_opts/4`
4. `recipe_overrides`
5. custom recipe modules
6. custom `render/1` or full custom LiveViews

Prefer these APIs:

- `AshSDUI.Layout.Builder.resource/2`
- `AshSDUI.Layout.Builder.resources/3`
- `AshSDUI.Layout.fetch/2`
- `AshSDUI.Layout.register/2`
- `AshSDUI.Layout.save/3`
- `AshSDUI.Layout.publish/2`
- `AshSDUI.LiveScreen.assign_layout/3`
- `AshSDUI.Form.fields/2`
- `AshSDUI.Form.nested_forms/2`

Compatibility-only path:

- `AshSDUI.Layout.Persistence`

## Core modules

| Module | Purpose |
| --- | --- |
| `AshSDUI.Routes` | `ash_sdui_routes/2` router macro, route slugs and paths for derived screens |
| `AshSDUI.Shell` | The one shell LiveView behind `ash_sdui_routes/2`: URL as a stack of layers, `push_patch` navigation |
| `AshSDUI.Shell.Path` | Pure parser of shell paths into `AshSDUI.Shell.Layer`s (`parse/2`, `back_path/1`, `children/2`, `pickers/2`) |
| `AshSDUI.Shell.Navigation` | Derived menu (`menu/2`, `sections/2`) and `breadcrumbs/1` |
| `AshSDUI.Shell.Docs` | `markdown/1`: screen tables rendered from a routes config |
| `AshSDUI.Components.LayerStack` | Renders a layer stack as `:stack`, `:panes`, `:drawer`, `:miller`, or `:panorama` |
| `AshSDUI.Paths` | `use AshSDUI.Paths, router:` compile-checked path helpers for served screens; `configs/1` |
| `AshSDUI.ScreenTest` | `use AshSDUI.ScreenTest, router:` derived mount tests; `visit/3`, `patch/3`, `render/2`, `live_view_for/2` |
| `AshSDUI.Flow` | Declared flows (wizards) as data: `use AshSDUI.Flow, name:, steps:` |
| `AshSDUI.Recipe.StateMachine` | Built-in recipe: state badge and transition intents for `state_machine` resources |
| `AshSDUI.Declaration` | Effective UI declaration: derived, then recipes, then declared metadata |
| `AshSDUI.Declaration.Derive` | Derivation rules from Ash introspection |
| `AshSDUI.Recipe` | Behaviour for declaration recipes matched by Ash extension or predicate |
| `AshSDUI.LiveResource` | Generated and semi-generated runtime host |
| `AshSDUI.View` | Resolved screen metadata and normalized UI model |
| `AshSDUI.Binding` | Binding planning, loading, subscriptions, and live updates |
| `AshSDUI.Intent` | Declarative action normalization and command envelopes |
| `AshSDUI.Layout` | Public API for registered and stored layout trees |
| `AshSDUI.Layout.Builder` | Preferred builder for layout authoring |
| `AshSDUI.LiveScreen` | Helper for assigning ephemeral runtime layouts |
| `AshSDUI.Form` | Metadata-driven form field introspection |
| `AshSDUI.Components.NestedForm` | Recursive renderer for generated nested relationship forms |
| `AshSDUI.Components.Native` | Controls that work without scripts: `press/1` and `fields/1` draw a POST form on the screen's own address (CSRF, `_event`, hidden values) that LiveView also submits through `phx-submit`; `config :ash_sdui, :control_attrs, {mod, fun}` adds attributes (for example `live_optimistic`) to every press and form |
| `AshSDUI.NativeEvents` | Behaviour for a `components:` module of the shell: `native_events/0` lists the events its own controls POST without scripts, `handle_native_event/3` runs one on the screen's socket and returns `{:noreply, socket}` (303 with the flash) or `{:invalid, socket}` (the screen drawn with its errors); undeclared events run nothing |
| `AshSDUI.Components.SDUIRoot` | Runtime bridge for layout-rendered components |
| `AshSDUI.Grid` | Grid and pivot recipe spec: tree rows, runtime columns, cell edit, drag and drop, item actions, commands, all mapped to Ash actions |
| `AshSDUI.Components.Grid` | `AshSDUI.Grid@v1` node; its `GridLive` component owns grid state and events (JS hook `AshSDUIGrid` in `priv/static/ash_sdui_grid.js`) |
| `AshSDUI.Storybook` | Storybook integration for generated views and SDUI trees |
| `AshSDUI.Registry` | Component name to module lookup, with precedence for renderer kits |

## Main functions

### `AshSDUI.Layout`

| Function | Purpose |
| --- | --- |
| `fetch/2` | Return a named layout definition from registered or stored sources |
| `register/2` | Register a code-authored layout by name |
| `save/3` | Persist a layout tree through `AshSDUI.UINode` or a compatible resource |
| `publish/2` | Mark stored layout nodes as published |
| `load_nodes/2` | Return stored node records for a layout name |

### `AshSDUI.Layout.Builder`

| Function | Purpose |
| --- | --- |
| `resource/2` | Build a node from a UI module or annotated resource |
| `resources/3` | Build one node per record from a UI module or annotated resource |
| `node/2` | Build a generic layout node |
| `register/2` | Register a built layout and return the layout name |
| `to_tree/1` | Convert a layout definition node into a renderable tree node |

### `AshSDUI.Routes`

| Function | Purpose |
| --- | --- |
| `ash_sdui_routes/2` | Mount the shell for a domain or resource list behind one catch-all route (`except:`, `ui:`, `presentation:`, `presentations:`, `components:`, `flows:`, `live:`); its `post` twin runs a form or press sent without scripts through the same `handle_event/3` and answers 303 See Other, or the page with the form errors or the open dialog |
| `slug/1` | Route slug of a resource (`MyApp.Blog.BlogPost` -> `"blog_posts"`) |
| `base_path/1` | Default screen base path (`"/blog_posts"`) |
| `screen_path/2` | Path pattern of a screen mode under a base path |
| `served_resources/1` | Resources a route config serves |
| `resolve/2` | Resource for a slug in a route config |

### `AshSDUI.Declaration`

| Function | Purpose |
| --- | --- |
| `for_module/1` | Cached effective declaration of a resource or UI module |
| `build/2` | Uncached build with explicit `recipes:` and `gettext_backend:` |
| `configured_recipes/0` | Recipes from `config :ash_sdui, recipes: [...]` |
| `put_field/3`, `put_intent/3`, `put_view/3`, `put_query/3`, `put_nested_form/3` | Recipe helpers that add or merge entities |
| `drop_field/2`, `drop_intent/2`, `drop_view/2` | Recipe helpers that remove entities |
| `get/3` | Named entity lookup |

### `AshSDUI.Recipe`

| Callback | Purpose |
| --- | --- |
| `match?/1` | Whether the recipe applies to a resource (default: `extensions:` given to `use`) |
| `contribute/2` | Return the declaration with the recipe's changes |

### `AshSDUI.Resource.Info`

`views/1`, `view/2`, `ui_fields/1`, `ui_field/2`, `ui_intents/1`,
`ui_nested_forms/1`, `ui_nested_form/2`, `ui_bindings/1`, and `ui_queries/1`
return the effective declaration, not only the declared `sdui` entities.
`declaration/1` returns the whole `AshSDUI.Declaration`.

### `AshSDUI.LiveScreen`

| Function | Purpose |
| --- | --- |
| `assign_layout/3` | Register, evict, render, and assign an ephemeral layout |

### `AshSDUI.Registry`

| Function | Purpose |
| --- | --- |
| `lookup/1` | Return the entry that owns a component name |
| `module_for/2` | Return the owning module, or a default when no module claims the name |

A module that exports `__ash_sdui_precedence__/0` claims its name over
lower-precedence modules whatever the load order (core modules are `0`). The
`ash_sdui_daisyui` kit claims the semantic node names (`AshSDUI.RecordList@v1`,
`AshSDUI.RecordForm@v1`, ...) with precedence `10`; removing the dependency
returns core rendering. Generated `AshSDUI.LiveResource` screens render their
semantic nodes through `module_for/2`, so they follow the same rule as layouts.

Semantic behavior shared by every renderer stays public on the core modules:
`AshSDUI.Components.IntentBar.resolve_intents/1`, `label/1`, `loading_text/2`;
`AshSDUI.Components.RecordList.list_state/1` and its sort/pagination helpers (`sort_path/2`, `archived_path/1`, `page_path/2` and `offset_path/2` give the addresses of links that work without scripts; `AshSDUI.Query.offset_paged?/1` tells a keyset list that pages by offset);
`AshSDUI.Components.RecordForm.resolve_fields/1`;
`AshSDUI.Components.StatusBadge.resolve/1`.

### `AshSDUI.Form`

| Function | Purpose |
| --- | --- |
| `fields/2` | Return ordered generated-form field metadata for an action |
| `nested_forms/2` | Return ordered generated nested-form metadata for an action |
| `record_label/2` | A record's name in messages (`name`, `title`, `label`, `username`, `email`, else its key) |

## Metadata sources

Use resource metadata as the source of truth:

- `view/2`
- `ui_field/2`
- `ui_nested_form/2`
- `ui_intent/2`
- `ui_query/2`
- `ui_binding/2`

Generated forms should use `widget:` when a field should render `:textarea`,
`:email`, `:select`, `:multiselect`, or another non-default input. Relationship
selectors may also declare `relationship:`, `option_label:`, `option_value:`,
`prompt:`, `read_action:`, `option_filter:`, and `option_sort:`.

Generated nested relationship forms should use `ui_nested_form/2`. Supported
metadata includes:

- `relationship`
- `label` / `label_key`
- `style`
- `allow_add?`
- `allow_remove?`
- `allow_sort?`
- `collapsed_by_default?`
- `interaction_mode`

## Binding source families

Supported `ui_binding` source families:

- `{:resource, resource}`
- `{:relationship, relationship}`
- `{:assign, key}`
- `{:context, key}`
- `{:runtime, key}`
- `{:selection}`
- `{:subject}`
- `{:event, key}`
- `{:poll, source, interval: ms}`
- `{:pubsub, topic, ...}`
- `{:stream, source, ...}`
- `{:actor}`
- `{:tenant}`

## Refresh modes

Supported normalized refresh modes:

- `:manual`
- `:params`
- `:subscription`
- `{:interval, ms}`

## Update strategies

Supported normalized update strategies:

- `:replace`
- `:append`
- `:prepend`
- `:merge`
- `:remove`

## Intent target families

Supported `ui_intent` target families:

- `{:screen, mode}` (resolved by `AshSDUI.View.resolve/3` into `{:navigate, path}` from `:base_path`)
- `{:navigate, path}`
- `{:patch, path}`
- `{:event, event}`
- `{:ash_action, action}`
- `{:refresh, binding_or_view}`
- `{:select, operation}`
- `{:workflow, event}`
- `{:custom, module, function}`

Supported behavioral metadata:

- `hidden` (removes a derived or recipe intent)
- `action` (backing Ash action; used for policy-based availability)
- `visible_when`
- `enabled_when`
- `loading_when`
- `refreshes`
- `available_when`, `unavailable`, `unavailable_reason`: a rule, and how its
  denial is shown (`:disable` with the reason, or `:hide`)
- `forbidden`: how a denial by the actor's policies is shown (`:disable` or
  `:hide`); default `config :ash_sdui, :forbidden`, then `unavailable`

Intent controls rendered by `AshSDUI.Components.IntentBar` carry a stable
`data-action` for tests and tooling: `"<prefix>.<intent>"` when the UI module
sets `action_prefix` in its `sdui` block, else `"sdui:<intent>"`. Custom intent
components get the same value from `AshSDUI.Intent.data_action/2`.

## Runtime contract fields

Shared runtime values:

- `view`
- `bindings`
- `state`
- `context`

`state` currently carries:

- `query`
- `params`
- `selected`
- `loading`
- `pending`
- `optimistic`
- `offline`
- `errors`
- `refresh`
- `workflow`
- `assigns`

`AshSDUI.LiveResource` treats several of those fields as part of the default UX
contract, not as app-managed bookkeeping. In particular:

- `pending` tracks in-flight saves, deletes, refreshes, and intent dispatches
- `optimistic` stores best-effort optimistic payload metadata per operation
- `offline` marks stale-data fallback when a refresh fails after first render
- `errors` keeps the latest runtime failures available to the rendered surface

Node-level runtime metadata:

- `binding`
- `refresh`
- `variant`
- `state_key`

`AshSDUI.Components.SDUIRoot` injects component-facing runtime assigns:

- `binding_name`
- `bound_value`
- `refresh_meta`
- `state_key`
- `state_slice`
- `node_refresh`
- `node_variant`
