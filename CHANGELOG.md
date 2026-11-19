# Changelog

## Unreleased

### Breaking changes

- An intent without a record (a toolbar or collection intent, or one given the
  resource module) is no longer always available. Its `available_when`
  function or MFA runs with `nil` as the record, and an `{:ash_action, action}`
  target is checked against the actor's policies on `{resource, action}` with
  the context's actor and tenant. Keyword rules still need a record and are
  skipped. Rules that read the record must accept `nil`.

### Added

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
