## Why

Some screens are neither a journal nor a card: a manager's dashboard, a task board, a hierarchy, a map of sites, a schedule. Today the package has `MetricGrid` for figures (`lib/ash_sdui/components/metric_grid.ex:20`) and nothing for charts, boards, maps or timelines. Tree and grid work sits on the `spike/grid` and `spike/order` branches.

## What Changes

Five recipes read through Ash actions and write through intents (`derive-intents-from-transitions-and-rights`). They are delivered on demand, **dashboard first**, and each of the others when a screen that needs it is migrated.

| Recipe | DSL | Data and actions | LiveView rendering |
|---|---|---|---|
| `:dashboard` | `widget :kpi`, `widget :chart, kind: :bar` | a resource over an SQL view, or aggregates; the journal's period and scope filters | ECharts hook |
| `:board` | `group_by: :status, move: :transition` | dragging a card runs the transition; columns it cannot reach are greyed by `available_transitions` | SortableJS hook |
| `:tree` | `parent: :parent_id` | children load on expand; a filter shows a match with its ancestors | none |
| `:map` | `geometry: :location, color_by: :status` | tapping a point opens the card in a side panel | Leaflet hook |
| `:timeline` | `start: :starts_on, finish: :due_on, lane: :site` | moving a bar runs `:reschedule` | vis-timeline hook |

- **Escape hatch.** `ui_view :hub, component: MyLiveComponent` places a product's own LiveComponent in the shared shell, with navigation, rights and theme. It is for one-off screens where a DSL would not pay off.
- JavaScript stays inside LiveView hooks shipped in `priv/static`.

## Mobile first

A JavaScript library is a LiveView rendering detail, never part of the contract. In the screen document, each special view is a component contract carrying data: series for a chart, columns and cards for a board, nodes for a tree, features for a map, bars for a timeline. An installed app draws them with its own components. Each recipe declares its `compact` rendering and its `fallback:` chain:

- A dashboard is a single column of KPI cards, with charts full width below.
- A board shows one column at a time, with swipe between columns. Moving a card uses a «Move to…» sheet, not drag.
- A tree is drill-down lists with a breadcrumb.
- A map is full screen with a bottom sheet for the selected point, and the list view is one tap away.
- A timeline falls back to `List@v1` grouped by lane, ordered by start, at `compact` and for clients that cannot draw `Timeline`.

## Non-Goals

- A Gantt chart with critical path and baselines. It is the largest new component and waits for a confirmed need.
- An editor for dashboards. Dashboards are declared.

## Capabilities

### New Capabilities

- `special-views`: dashboard, board, tree, map and timeline recipes, and the hub escape hatch.

## Impact

- **Order:** after `derive-intents-from-transitions-and-rights`. `:dashboard` first.
- New: `lib/ash_sdui/recipes/{dashboard,board,tree,map,timeline}.ex`, hooks in `priv/static`. Taken from `spike/grid`: the tree and grid code only.
