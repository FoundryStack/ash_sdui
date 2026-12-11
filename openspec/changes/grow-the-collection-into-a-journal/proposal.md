## Why

The journal is the main screen of a business application: filters, sorting, totals, saved views and export over large tables. The `:collection` view covers simple CRUD only.

- Paging is offset-only with no total. A limit from params is capped by `:max_query_limit` (`lib/ash_sdui/query.ex:9`, offset at `:27`).
- Sorting takes declared `sort_fields`, and search is `contains` across listed fields. Filters are equality on text and a date range (`lib/ash_sdui/query.ex:18-46`).
- There are no saved views, no per-person column choice, no totals over the whole selection, no export and no archive switch.
- In the first consumer's frontend, the list screens make up most of 119k lines of page code, and its backend has about 80 list endpoints.

## What Changes

- **Filters come from types.** A date or time attribute gets a range with presets. `belongs_to` gets a searchable reference picker, an enum or status gets a multi-select, a number gets a range, and a tree relation gets a tree picker. Only exceptions are declared. Filter state becomes an `Ash.Query.filter_input` map, so policies and field policies apply with no extra code.
- **Keyset and counted paging.** `page(after:)` for large journals and offset for short ones, with `count: :exact | :estimate | false`. The estimate comes from `pg_class.reltuples` when an exact count would take longer than 200 ms.
- **Sorting by several columns** through `Ash.Query.sort_input`, including aggregates and calculations marked sortable.
- **Full-text search.** `search` names a calculation or a generated `tsvector` column with a GIN index. Today's `contains` stays as the fallback.
- **State in the URL.** Filters, sort and page live in query parameters, so a link to a selection can be sent and Back works.
- **Saved views and columns.** The package creates no tables. It defines an `AshSDUI.Preferences` behaviour (`load/2`, `save/3`), and `mix ash_sdui.gen.preferences` generates an Ash resource in the product for personal and shared views (filter, columns, order, widths).
- **Totals over the selection.** `summary` computes an aggregate over the whole filtered selection in one query, not over the page.
- **Archive switch.** `archived: :toggle` switches the read to an action without the `ash_archival` base filter.
- **Export of what is on screen.** Export uses the same filters, visible columns and policies as the screen. Up to 5,000 rows are built at once. Larger exports run as an Oban job through `Ash.stream!`, and the file link arrives as a notification.
- **Only what is shown.** `Ash.Query.select` loads visible columns only, loads only the relations shown, and rows render through LiveView streams.

## Mobile first

At `compact` a journal is a list of rows (`lay-out-the-web-for-phones`). Filters open in a full-screen sheet with the active ones shown as removable chips above the list. Sorting is a single choice in that sheet. Paging is infinite scroll over the keyset cursor. In the screen document, a journal node carries its rows, the `next` cursor, the active filters and the totals as data. Filter and sort changes are intents, so an installed app pages and filters without knowing Ash.

## Non-Goals

- A new recipe. `:collection` grows instead.
- Tables created by the package. Preferences live in the product.

## Capabilities

### New Capabilities

- `journal`: filtering, paging, sorting, search, saved views, totals and export of a collection view.

## Impact

- **Order:** after `stabilize-on-one-line-of-versions`. It comes before the forms, the card and the special views, which reuse its filters and paging.
- Done when a journal of 100k rows exports in the background without memory growth, and two consumers' journals run with no LiveView of their own.
- Changed: `lib/ash_sdui/query.ex`, `lib/ash_sdui/components/record_list.ex`, `lib/ash_sdui/live_resource/query_patch.ex`. New: `lib/ash_sdui/preferences.ex`, `lib/mix/tasks/ash_sdui.gen.preferences.ex`, the export worker.
