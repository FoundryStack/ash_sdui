# Changelog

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

### Fixed

- The delete event passes the screen's actor and tenant.
- The library compiles without warnings.
- Tests wait for the ETS table owner to exit, removing a flaky race.
