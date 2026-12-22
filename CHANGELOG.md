# Changelog

## Unreleased

### Lists

- `ui_query ..., search_action: {:search, :query}` searches a list through a read
  action (FR-DS-55): the typed string is the action's argument, the action orders
  and limits the rows, filters still apply. A derived list takes a read `:search`
  with one string argument by itself. `AshSDUI.Query.searchable?/1` tells a list
  with a search box.

### Generated forms

- A select in a nested form row keeps the value the saved row holds when
  `option_filter` or the option limit leaves it out (FR-DS-56); other rows are
  not offered it. The value was dropped, so saving the form cleared the link.
- Shell forms have a stable LiveView recovery id scoped to the route, tenant
  and actor. An explicit host id still wins. Recovery runs form validation,
  never an automatic submission.
- Fieldsets keep the LiveView slot change metadata so validated inputs
  reach the browser even when the field definitions stay the same.
- The daisyUI renderer forwards the form id, and passes the resolved Phoenix
  input and class to custom field components just like the core renderer.

### Breaking changes

- An intent without a record (a toolbar or collection intent, or one given the
  resource module) is no longer always available. Its `available_when`
  function or MFA runs with `nil` as the record, and an `{:ash_action, action}`
  target is checked against the actor's policies on `{resource, action}` with
  the context's actor and tenant. Keyword rules still need a record and are
  skipped. Rules that read the record must accept `nil`.
- Declarations in extension mode (the `sdui` section on the Ash resource) are
  now verified like standalone UI modules: unknown action names, unknown
  `ui_field` names and action buttons no policy may apply to fail to compile.
- A resource's public aggregates and calculations are now derived list and card columns, and
  its no-input update and destroy actions derived bulk actions; a list with bulk actions draws
  row selection boxes. `ash_sdui_bulk_result` gains `refused` (FR-DS-52, FR-DS-54).

### Added

- Derived lists of a growing table: paging by key when the read action allows keyset (and
  `config :ash, :default_page_type, :keyset` when it also allows offset), with the cursor in
  the URL and next and first page as plain links (FR-DS-51); public aggregates and calculations
  as columns, sortable where the data layer can sort by them (FR-DS-52);
  `ui_query ..., totals: [field: :sum]`, a totals row aggregated in the data layer over the
  filtered rows, not the page (FR-DS-53); bulk actions derived from the resource's no-input
  update and destroy actions, row selection boxes, buttons shown by `Ash.can?`, and a summary
  naming each refused row with its reason (FR-DS-54).
- Derived forms and record presses work without scripts: the `:new` and `:edit` form and
  every `{:ash_action, _}` or dispatched intent press is a `<form method="post">` on the
  screen's own address with the CSRF token, `_event` and its values as hidden fields; with a
  socket LiveView submits the same form through `phx-submit`. `ash_sdui_routes/2` adds a
  `post` route that renders the same shell statically and runs the same `handle_event/3`
  under the same actor and policies: a done event or a navigation answers 303 See Other with
  the flash, a form with errors comes back with its typed values, and an intent with a
  confirm or arguments answers its dialog, which posts again (RESHER change 271, items 21-22).
- `AshSDUI.NativeEvents`: a `components:` module of the shell that declares its events
  (`native_events/0`) takes them by POST without scripts; the shell calls its
  `handle_native_event/3` with the screen's socket (same actor, tenant and record) and
  answers 303 with the flash, or draws the screen for `{:invalid, socket}`. Other events
  run nothing (RESHER change 271, item 24).
- List sort headers and the show-archived toggle are links with `sort=` and `archived=` in
  the address, so they work without scripts; with a socket they patch.
  `AshSDUI.Components.RecordList.sort_path/2` and `archived_path/1` give an application's
  own header the same addresses, from `AshSDUI.Query.next_sort/3` (a field sorted ascending
  sorts descending next, also when the default sort names it). The row selection box already
  posts with the bulk form by its `form` attribute (RESHER change 271, item 25).
- The bulk summary names the refused rows: each entry of `refused` in
  `ash_sdui_bulk_result` carries the row's `name` (`AshSDUI.Form.record_label/2`: its
  `name`, `title`, `label`, `username` or `email`, else its key), and the flash lists the
  first five as "name: reason", then "and N more" (RESHER change 270, 152 design row 20).
- Offset paging works without scripts and says when it replaces paging by key: Previous
  and Next are links with `offset=` (`RecordList.offset_path/2`), and a list that pages by
  key but is sorted by an aggregate or a calculation (`AshSDUI.Query.offset_paged?/1`)
  says beside its pager that pages count rows by position (FR-DS-51, RESHER change 270,
  152 design row 17). The daisyUI kit's pager is unchanged.
- `config :ash_sdui, :control_attrs, {mod, fun}`: attributes on every press and form
  (`AshSDUI.Components.Native.attrs/1`), for example `live_optimistic` hooks.
- ash_sdui_daisyui: IntentBar and RecordForm draw the same native forms (`url`, `id`).
- Bulk actions work without scripts: the checked rows post with the action's name to the
  same `bulk_action` event, a confirm is a second step on the page.

- `view :name, report: [action: :generic_action, tabs:, refresh_on:, refresh_messages:, throttle:]`:
  a report over a generic action instead of a read of the resource. The action gets the URL
  filters (its public arguments, drawn by `Form.action_fields/3`), the active tab, the cursor,
  the actor and the tenant, and returns `%{rows: [...], next: cursor}`; paging is by cursor.
  Tabs show by the read right on other resources; PubSub topics of other resources re-read the
  report on the same page, at most once per `throttle` (FR-DS-46 to FR-DS-49).
- `view ..., lines: [[...], [...]]`: a list row drawn on several table rows, for example a
  debit and a credit line (FR-DS-50).
- `ui_field ..., warning: :calc`: an attribute or calculation's text shows beside the
  field on the card, in the list and in the form (a write warning, not a refusal).
- `view :index, reorder: [action:, fixed:]`: move up and move down controls on list
  rows run a generic action with the new order; a `fixed` row keeps its place.
- Generic Ash actions (arguments, no `accept` or `changes`) open the intent
  dialog: `AshSDUI.Form.action_fields/3` returns their arguments.
- `config :ash_sdui, :formatter`: an application module formats card and list
  values, with the field's `format:` hint (`:money`) as an argument.
- `config :ash_sdui, :field_components`: application-wide form inputs by
  relationship, widget or type; a field's own `field_component:` wins.
- Derived screens draw the runtime banner, selection bar and intent dialog
  through the registry like the other semantic blocks, so a host override of
  a built-in name applies there; layout-tree screens draw the intent dialog.
- ash_sdui_daisyui: IntentBar controls carry `data-action` and
  `data-disabled-reason` like the core bar, link buttons keep their extra
  attributes, and an action intent asks in its dialog, not by `data-confirm`.
- `ui_section` and `ui_tab`: card and form fields in titled sections, card
  tabs in `?tab=`, and a `related:` tab listing a relationship's rows with the
  screen intents it names.
- `config :ash_sdui, :detail_sections`: card blocks registered by extension
  module or by a function of the resource, drawn after the record detail.
- `ui_query ..., archived: [read_action:, field:, toggle:]`: a show-archived
  toggle for an archival resource's list; on, the list reads through
  `read_action` (`?archived=true`) and archived rows are muted.
- View option `tree: [parent:, expanded: :roots | :all]`: a list drawn as a tree
  with indented rows and a toggle per parent; expanded rows live in the URL
  (`?expanded=`), and a search or filter reads flat.
- `ui_transitions only:, except:, placement:, style:` in the `sdui` section: the
  state machine transitions a screen offers and where; they count as declared,
  so a declared document keeps them under `intents :declared`.
- `intents :declared` in the `sdui` section: a declared UI module shows only the
  intents it declares; a name-only `ui_intent(:name)` keeps a derived or recipe
  intent with its shape. The default `:all` keeps the merge.
- Shell texts through gettext: the shell's own texts are `ash_sdui` msgids
  (translated in `ru`), titles and descriptions in `screens:` and `areas:` go
  through the application backend's `"default"` domain (`AshSDUI.I18n.app/1`),
  and the shell sets the session locale at mount.
- `use AshSDUI.ScreenTest, buttons: [seed:, denied_session:, inputs:]`: derived
  button tests by `data-action` (runs its action by Ash telemetry, absent without
  the right, disabled with a reason when unavailable), with the helpers in
  `AshSDUI.ScreenTest.Buttons` (`cases/1`, `find/2`, `press/4`,
  `actions_called/2`, `with_unavailable/4`).
- `ash_sdui_routes ..., areas: [...], area_state: {mod, fun}`: menu areas as data
  (order, title, description, empty areas) and a state per actor (`:ok`,
  `:hidden`, `{:locked, note}`); every area has a page at `/_area/KEY`, and a
  locked area's screens show it instead. A `layout:` function now receives the
  menu in `@ash_sdui_menu`; sections carry `key`, `path`, `description` and `state`.
- Compile-time verifiers: `ui_field` names a field or action argument; an action
  button has a policy that may apply to it (`AshSDUI.Policies`,
  `config :ash_sdui, require_policies: true` for resources without an
  authorizer). `AshSDUI.ScreenTest` tests the buttons of every served screen.
- `ash_sdui_routes ..., screens: %{Resource => [path:, title:, area:, key:]}`:
  screen metadata as data over what is derived. Menu sections are areas
  (default: the domain); `AshSDUI.Routes.conflicts/1` reports keys and paths
  claimed twice, `AshSDUI.Paths` refuses them and `AshSDUI.ScreenTest` tests them.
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
- `ui_intent ... forbidden: :hide | :disable` sets how a policy denial is
  shown, separately from `unavailable:`, which stays the answer to
  `available_when`. `config :ash_sdui, :forbidden` sets the default; without
  either, a policy denial follows `unavailable:` as before.
- `AshSDUI.Intent` carries the `resource` and `ui` it was resolved from, so
  `AshSDUI.Intent.availability(intent, nil, context)` knows which resource to
  ask.
- `AshSDUI.Components.IntentBar` controls carry `data-action`: `"<prefix>.<intent>"`
  when the UI module's `sdui` block sets `action_prefix "<prefix>"`, else
  `"sdui:<intent>"`. `AshSDUI.Intent.data_action/2` returns the same value for
  custom intent components.

### Changed

- IntentBar intent presses are `type="submit"` buttons in a `phx-submit="intent"` form with
  hidden `intent` and `id` fields instead of `phx-click="intent"` with `phx-value-*`; the
  intent dialog's cancel is a `phx-submit="intent_cancel"` form. `AshSDUI.ScreenTest.Buttons.press/4`
  presses both shapes. The derived delete (`{:event, "delete"}`, confirmed in the browser),
  nested form rows, line items, bulk actions and list query controls still need scripts.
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

### Fixed

- A declared intent with a new `target:` no longer keeps the lower layer's
  `action`: a declared `{:event, _}` over a derived action is not dropped by that
  action's policies, and `{:ash_action, a}` runs and checks `a`.
- A derived card or list no longer crashes on a `:map` or array attribute: maps
  render as `key: value` pairs, arrays as a comma-separated list.

## 0.4.0

### Breaking changes

- `AshSDUI.Layout` functions take `actor:`, `tenant:` and `authorize?:` and pass
  them to every read, create, publish and destroy of stored nodes. Callers that
  relied on unauthorized access must pass them or `authorize?: false`.
- A `{:pubsub, ...}` binding without `event:` reacts only to
  `{:ash_sdui_event, binding_name, payload}`. Give each binding an `event:` or
  broadcast tagged messages.
- A live update of a resource-backed binding no longer merges the raw payload
  into the screen. The payload names records, which are read again through Ash
  with the screen's actor, tenant, read action and loads; unreadable records are
  dropped.
- `AshSDUI.Query.from_params/2` caps `limit` at `config :ash_sdui,
  :max_query_limit` (default 100).
- Select options load at most `config :ash_sdui, :option_limit` records (default
  50), and relationship options load on the connected render only, so the dead
  render shows an empty select.
- A failed option load no longer raises `ArgumentError`; the field shows a
  message instead.
- `ash_paper_trail` is optional. Add `{:ash_paper_trail, "~> 0.5"}` to keep
  `AshSDUI.UINode.Version` and the version history of built-in layout nodes.
- `ui_intent` with `enabled_when: true` now renders enabled; it used to render
  disabled.
- A failed view refresh keeps the last view, marks it offline and flashes
  "Could not refresh view." instead of "Refreshed view.".
- An intent with an `{:ash_action, action}` target on an Ash record renders
  disabled, with the policy descriptions as its reason, when the actor's
  policies forbid the action.
- `AshSDUI.Grid.permission/3` returns `{:disabled, reason}` instead of
  `{:forbidden, reason}`. `AshSDUI.Grid.reason/1` now delegates to
  `AshSDUI.Availability.reason/1`: errors that are not Ash errors with a
  message read "Something went wrong. Please try again." and are logged, and an
  unknown grid action reads "This action is not available.".
- `ui_intent ... visible_when: true` always shows the intent and `false` hides
  it; both used to be read as a binding name.
- Action dialog fields whose argument shares a name with an attribute take
  `required`, type and widget from the argument.
- `AshSDUI.Form.base_errors/2` translates through `AshSDUI.I18n` by default and
  returns plain messages: a forbidden action reads "You are not allowed to do
  that." (was "You are not allowed to perform this action."), a stale record
  "Changed by someone else: reload the form", and an unexpected error
  "Something went wrong. Please try again." with the detail logged.
- `AshSDUI.Components.RecordForm` shows form-level errors from
  `AshSDUI.Form.base_errors/2`, or from a `form_errors` attr when given; the
  previous built-in form-level error list is gone.
- `form?: true` fields the action does not accept render read-only instead of
  being dropped.
- The runtime banner shows "Not saved. Check the highlighted fields." or
  "Something went wrong. Try again." instead of the raw error reason.
- The demo depends on `ash_paper_trail` explicitly.

### Added

- `ui_bulk_action` runs an update or destroy action over the selected records
  through `Ash.bulk_update/4` or `Ash.bulk_destroy/4` with the screen's actor
  and tenant, asks for confirmation, reports how many succeeded and why the rest
  failed, and keeps only the failed records selected.
- Server-side option search: a select with more options than the limit renders
  a search box that filters options by label. The current value stays
  selectable.
- Select options load once per mount and are reused by `handle_params` and
  refreshes of the same view.
- Built-in strings go through `config :ash_sdui, :gettext, MyAppWeb.Gettext`
  (domain `"ash_sdui"`, English fallback) and follow `context.locale`;
  `label_key` uses the same backend. Ships `priv/gettext/ash_sdui.pot` and a
  Russian translation.
- Views read records through their declared `read_action`, and bindings load
  the calculations and aggregates among the shown fields.
- Forbidden and unloaded values render as markers instead of crashing.
- Forms show a form-level error area; forbidden actions and mount failures show
  plain messages and log the detail.
- Generated create forms mount without bindings and load record-independent
  bindings.
- Hosts can set the generated form's id and param name.
- Select options are derived from `Ash.Type.Enum` and `one_of` attributes.
- A `.formatter.exs` for the library and its examples.
- Action intents: `ui_intent ... target: {:ash_action, action}` opens a dialog
  with the action's arguments and accepted attributes, asks for confirmation
  and runs the action with the screen's actor and tenant.
- `available_when` (keyword list, `{mod, fun}`, `{mod, fun, args}`, 2-arity
  function or boolean) gates an intent by record state, with
  `unavailable_reason` and `unavailable: :hide`.
- `AshSDUI.Availability` is the one check behind greyed actions: an intent's
  record-state rule, then the actor's policies; grid item actions and commands
  use the same policy check. Disabled controls render through
  `AshSDUI.Components.Unavailable.tip/1` with `data-tip` and
  `data-disabled-reason`.
- Line items: `ui_nested_form ... style: :line_items` renders an editable table
  with computed columns and totals, row selection, bulk edit and delete,
  keyboard entry, cell undo and tab-separated paste.
- Field rules on `ui_field`: `visible_when`, `editable_when` and
  `required_when`; inputs render read-only where a rule says so.
- Optimistic locking: `view ... optimistic_lock: :version` or
  `[version:, by:, at:]` rejects a stale submit with who changed the record and
  when.
- Presence: with `presence:` and `pubsub_server:` on `use AshSDUI.LiveResource`,
  a show or edit view shows who else has the record open.
- Saving an edit view without `return_to` reloads its bindings.
- A date widget, and option hydration for nested form fields.
- Grid recipe (`AshSDUI.Grid`, `AshSDUI.Components.Grid`): a declarative
  row/column grid with cell edit, drag and drop, item actions, commands, row and
  column totals (`convert:` switches totals between currencies), collapse and a
  scrolled row window. A view declares it with `grid:` in the sdui DSL.
- Russian translations for the line items, action dialog, grid, presence and
  optimistic lock strings.
- Demo: a sales order screen, and budgeting and treasury screens on the grid
  recipe.

### Fixed

- The delete event passes the screen's actor and tenant.
- The library compiles without warnings.
- Tests wait for the ETS table owner to exit, removing a flaky race.
