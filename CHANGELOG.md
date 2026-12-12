# Changelog

## Unreleased

### Added

- Derived screens (`docs/explanation/derived_screens.md`). With no UI module,
  AshSDUI derives fields, query, views, intents, pickers, and nested forms from
  Ash introspection (FR-DS-1, FR-DS-3..FR-DS-7).
- `AshSDUI.Declaration`: the effective declaration, built as derived, then
  recipes, then declared `sdui` metadata, merged per key (FR-DS-2). Each entity
  records its `source`.
- `AshSDUI.Recipe` and `config :ash_sdui, recipes: [...]`: patterns matched by Ash
  extension or predicate that add, change, or remove declaration entities
  (FR-DS-9).
- `AshSDUI.Routes.ash_sdui_routes/2`: one router line mounts one catch-all route
  served by `AshSDUI.Shell`, with `except:`, `ui:`, `presentation:`,
  `presentations:`, `components:`, `flows:`, and `live:` (FR-DS-11, FR-DS-12).
- `AshSDUI.Shell`: one LiveView per tab. The URL is a stack of layers bound
  through Ash relationships (child collections, to-one records, picker layers).
  Navigation is `push_patch`, and unchanged layers are reused, including unsaved
  form state. Emits `[:ash_sdui, :shell, :navigate]` (FR-DS-14..FR-DS-19).
- `AshSDUI.Components.LayerStack` presentations: `:stack`, `:panes`, `:drawer`,
  `:miller`, `:panorama` (FR-DS-17).
- Derived navigation: `AshSDUI.Shell.Navigation` menu and breadcrumbs,
  `AshSDUI.Paths` compile-checked path helpers, `AshSDUI.Shell.Docs` screen
  tables, and `AshSDUI.ScreenTest` generated mount tests (FR-DS-20..FR-DS-23).
- Flows as data: derived "create based on" intents with query-param prefill,
  the built-in `AshSDUI.Recipe.StateMachine`, declared `AshSDUI.Flow` wizards,
  and registered component layers (FR-DS-24..FR-DS-27).
- `ui_intent` `visible_when: {:record, field, values}`.
- `AshSDUI.Query` `scope` (a fixed filter that survives query updates) and the
  `:scope`, `:screen_paths`, and `:screen_target` view options.
- `{:screen, mode}` intent targets and the `:base_path` view option (FR-DS-10).
- Policy-aware intents: on resources with `Ash.Policy.Authorizer`, intents whose
  action the actor cannot run are left out of the resolved view (FR-DS-8).
- `ui_intent` options `action:` and `hidden:`.
- Row and toolbar `{:ash_action, name}` intents for update, destroy, and generic
  actions without required input now run in place, then refresh the view
  (FR-DS-13).
- `config :ash_sdui, gettext_backend:` as the app-wide fallback for label
  lookups.

### Changed

- `AshSDUI.Resource.Info` entity readers return the effective declaration. A UI
  module now merges over the derived declaration instead of replacing it: derived
  fields, intents, and views appear unless declared `hidden: true` (fields,
  intents) or dropped by a recipe.
- `ui_field` `order`, `hidden`, `filter?`, `sortable?`, and `badge?`, `ui_intent`
  `style` and `requires_actor?`, and `ui_nested_form` `order` and
  `collapsed_by_default?` no longer have DSL defaults, so "unset" can fall
  through to derived values. Merged entities still default to `0`, `false`, and
  `:secondary`.
- Generated detail screens render `:row` intents (edit, delete) in their toolbar,
  and a screen no longer shows an intent that links to itself.
- `AshSDUI.Components.IntentBar` accepts a list for `placement`.
- Generated nested forms no longer show the child's foreign key to its parent.
- The generated `delete` event passes actor and tenant to `Ash.destroy/2`, and
  on a detail screen navigates back to the index.
