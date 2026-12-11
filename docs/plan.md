# AshSDUI Roadmap and Status

This document is a status-aware roadmap, not a bootstrap plan.

The early scaffolding work is done. The package, demo app, Storybook, runtime
contracts, and regression tests already exist. Current work should treat this
document as a ledger of what has shipped, what remains intentionally deferred,
and what future slices should build on.

## History

AshSDUI has moved through three major implementation phases:

1. Foundation
   - component registry
   - layout builder and renderer
   - persisted layouts through `AshSDUI.Layout` and `AshSDUI.UINode`
   - generated view metadata via `view`, `ui_field`, `ui_query`,
     `ui_binding`, and `ui_intent`
2. Runtime expansion
   - `AshSDUI.View` as the normalized UI contract
   - `AshSDUI.LiveResource` as the generic host
   - shared runtime values: `view`, `bindings`, `state`, `context`
   - richer intent metadata and refresh-aware runtime state
3. Live and hybrid runtime
   - streaming and PubSub-backed bindings
   - selection state
   - workflow state
   - generic live-aware components
   - hybrid layout metadata with node `binding`, `refresh`, `variant`,
     and `state_key`

## Implemented

### Runtime model

- `AshSDUI.View` resolves metadata and runtime state into one inspectable struct
- `AshSDUI.View.State` carries query, params, selection, loading, refresh,
  workflow, and extra assigns
- `AshSDUI.Binding` supports snapshot, poll, PubSub, and stream-style sources
- `AshSDUI.Intent` normalizes built-in and custom targets into command envelopes
- `AshSDUI.LiveResource` owns loading, refresh, subscriptions, selection,
  workflow, and generated event handling

### Layout model

- code-authored layouts through `AshSDUI.Layout.Builder`
- persisted layouts through `AshSDUI.Layout.save/3`, `fetch/2`, and `publish/2`
- ephemeral runtime layouts through `AshSDUI.LiveScreen.assign_layout/3`
- node-level runtime metadata:
  - `binding`
  - `refresh`
  - `variant`
  - `state_key`

### Demo proof surface

The following routes and Storybook leaves are part of the accepted proof map:

- `/posts/generated`
- `/live/feed`
- `/live/metrics`
- `/live/selection`
- `/live/workflow`
- `/live/hybrid`
- layout persistence and management demos
- `/derived/*` derived screens (no UI module, no LiveView)

See `/Users/maxsvargal/Documents/Projects/foundry/packages/ash_sdui/examples/sdui_demo/README.md`
for the current coverage matrix.

### Derived screens (2026-12-11, draft)

Design: `docs/explanation/derived_screens.md`. Shipped as FR-DS-1..FR-DS-13:
derivation from Ash introspection, merge of recipes and declared metadata over
it, `AshSDUI.Recipe`, `{:screen, mode}` targets, policy-aware intents,
`ash_sdui_routes/2`, and in-place no-input actions.

Second revision (same day, FR-DS-14..FR-DS-28): `AshSDUI.Shell` behind one
catch-all route (replaces `AshSDUI.ResourceLive` and the per-resource routes),
URLs as stacks of relationship-bound layers with reuse, presentations, derived
menu/breadcrumbs/path helpers/docs/screen tests, based-on and state machine
flows, declared `AshSDUI.Flow` wizards, and registered component layers.
Benchmark: `test/ash_sdui/shell_benchmark_test.exs` prints patch?, loaded,
reused, depth, and rendered bytes per step. Measured 2026-12-12 on a gate seat
(fixture shop, script orders -> order -> lines -> line -> product -> back ->
back): every step stayed in the shell LiveView (patch, no remount). Loaded per
step was 1,1,1,1,0,0, reused 0,1,1,2,2,1, and rendered bytes
5021,7206,6998,8335,6998,5021. The wire diff is not measured yet (FR-DS-D7).

## Deferred or Partial

These areas are intentionally not described as complete:

### Derived screens follow-ups

- FR-DS-D1 bulk intents (selection-scoped update/destroy)
- FR-DS-D2 built-in AshStateMachine and AshArchival recipes, once those packages
  are in the test matrix
- FR-DS-D3 has_many lists on detail screens
- FR-DS-D4 action-input forms for intents whose action needs arguments
- FR-DS-D5 tree list recipe
- FR-DS-D6 many_to_many child layers
- FR-DS-D7 wire-diff payload measurement through a running endpoint

### Query extensions

Current support:

- search
- field filters
- sorting
- default sort
- offset pagination

Future work:

- range filters
- cursor pagination
- richer grouped filters
- stronger multi-sort ergonomics

### Async lifecycle

Current support:

- declarative `loading_when`
- runtime `state.loading`

Still partial:

- automatic async intent lifecycle orchestration
- uniform loading semantics across all intent classes

### Workflow DSL

Current support:

- view/workflow metadata
- runtime workflow state
- workflow-targeted intents

Still deferred:

- a dedicated `ui_workflow` DSL

### Selection DSL

Current support:

- runtime `state.selected`
- selection-oriented intents
- selected-record hydration conveniences in `LiveResource`

Still deferred:

- a dedicated `ui_selection` DSL

### Fine-grained rendering guarantees

Node metadata is available to components now, but AshSDUI does not yet promise:

- separate LiveView processes per node
- full node-level render isolation
- a partial-process rendering model

## Active Direction

Near-term work should focus on stabilization and clarity rather than another
large redesign:

1. keep the runtime contract stable and well documented
2. tighten tests around documented behavior
3. extend query and async semantics incrementally
4. add new generic live-aware components only when they prove reusable runtime
   primitives

## Source of Truth

For current behavior, start with:

1. `/Users/maxsvargal/Documents/Projects/foundry/packages/ash_sdui/README.md`
2. `/Users/maxsvargal/Documents/Projects/foundry/packages/ash_sdui/docs/reference/runtime_contract.md`
3. `/Users/maxsvargal/Documents/Projects/foundry/packages/ash_sdui/docs/explanation/runtime_model.md`

Treat this roadmap and older greenfield planning language as status context, not
as the main behavioral spec.
