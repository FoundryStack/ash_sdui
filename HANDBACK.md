<<<<<<< HEAD
# HANDBACK sduiauto-1211 (ash_sdui, branch lane/sduiauto-1211, not pushed)
Head: this handback on 579845d; lane: 29fc0e7 derivation, 81436a6 design rev 2, c56f3fe shell/layers/navigation/flows, then gate fixes 5a3a678, 4f7f04b, 32a5d51, 579845d.
Draft: docs/explanation/derived_screens.md "Derived Screens" rev 2. Practices: one source of truth, derive over declare, remove over toggle, data over code, hermetic tests, measure don't claim. It covers router alternatives (one shell route chosen; "no router" rejected because push_patch and auth need a route) and 5 worked examples (order->payment->invoice flow, lines + product picker, folder tree, register drill-down, dashboard).
FR ids: FR-DS-1..13 derive/merge/recipes/policies (11, 12 revised). FR-DS-14 shell · 15 path grammar · 16 layer reuse + telemetry · 17 presentations · 18 child layers · 19 pickers · 20 AshSDUI.Paths · 21 menu/breadcrumbs · 22 Shell.Docs · 23 ScreenTest · 24 based-on · 25 Recipe.StateMachine · 26 AshSDUI.Flow · 27 component layers · 28 benchmark. Deferred D1..D7 (bulk, AshArchival, inline has_many, action-input forms, tree, many_to_many, wire diff).
What a product writes now: `ash_sdui_routes MyApp.Shop` in an auth scope: one router line, nothing per ordinary screen. Optional: `use AshSDUI.Paths, router:` (links), `use AshSDUI.ScreenTest, router:` (tests), a UI module only for differences, one recipe per repeated pattern, `flows:`/`components:`/`presentation:`.
Removed, not toggled: AshSDUI.ResourceLive and the 4 routes per call.
Benchmark (gate seat): every step a patch in one LiveView; loaded per step 1,1,1,1,0,0 (back loads nothing); bytes 5021..8335. Recorded in docs/plan.md.
Gates (lagrange-lane-run ash_sdui ... --wait 7000):
- precommit -> exit 1: the seat compiled the package, then "The task precommit could not be found" (ash_sdui has no precommit alias). Lane warnings from that compile are fixed in 5a3a678.
- mix:test -> exit 2 ("the spec names no HEAD"); files:test -> exit 2 (directories not accepted). The full run is therefore 9 files: batches over all 25 test files.
- full run at 579845d: 8 batches exit 0; layout_persistence+layout+live_resource exit 2 (1 test timed out at 60 s in a render; cause unconfirmed, the gate host was at its CPU-pressure bound that hour). Reruns: live_resource_test alone exit 0 (11 passed); the same batch exit 0 (29 passed).
- totals: 219 tests, all green on the last run of each batch.
Risk: the state machine recipe was tested against a stand-in DSL only; forms (new/edit, picker pick) are not exercised because ash_phoenix is not a dependency of the package.
=======
# HANDBACK lane/sduidaisy-1211 (ash_sdui)
Head: fix-pass commits 78f6741, e0a238c, be90b49 on 7cd6b44 (kit) over origin/main c20b796; not pushed.
Draft: daisyui-renderer-kit, ash_sdui_daisyui/docs/draft.md. DUI-FR-1..9: package and sparse dep (1), every daisyUI 5 component in the catalog (2), function components (3), SDUI nodes "DaisyUI.<Name>@v1" (4), the kit takes over semantic node names at registry precedence 10 (5), LiveResource renders through the registry (6), theme only via daisyUI vars (7), one derived render test per component (8), gallery, /daisyui and Storybook page (9).
Practices: one source of truth (AshSDUIDaisyUI.Catalog; one shared ETS reset helper), derive over declare (facade, nodes, tests and gallery come from the catalog), remove over toggle (no flag: remove the dep and core renders), hermetic tests (nothing started; ETS reset waits for the table owner to stop).
What a product writes now: nothing for generated screens. Templates: `alias AshSDUIDaisyUI.Components, as: DaisyUI` then `<DaisyUI.button color="primary">`. Layouts: Builder.node("DaisyUI.Card@v1", ...). Restyle by theme only.
Product deps: {:ash_sdui, git: ..., override: true} plus {:ash_sdui_daisyui, git: ..., sparse: "ash_sdui_daisyui"}.
Fix pass: added root `mix precommit` (compile and test with warnings as errors, format check, kit tests on the root deps) and a .formatter.exs; the tree is now formatted.
Core warnings fixed: unused requires and dead clauses removed. Behavior change: `enabled_when`/`loading_when` set to true/false now means the literal boolean, not a binding named true/false.
Test fixes: Ash 3.24 generates an `input/2` that always fails on resources with no actions, so those fixtures get a generic :noop action. form_test was flaky because ETS stop returns before the table is gone; reset_ets/1 waits.
Kit bug fixed: `table` leaked its data `rows` into HTML attributes, because `rows` is also a textarea attribute.
Gates: `lagrange-lane-run ash_sdui precommit --wait 7000` runs 1-4 exit 1,1,1,2 (no alias; warnings; fixture PK; flaky test and kit deps path). Run 5 exit 0: core 150/150, kit 78/78.
Gates: `lagrange-lane-run ash_sdui files:ash_sdui_daisyui/test/{catalog,semantic,theme}_test.exs` exit 2 (table bug), then covered green by precommit run 5. prepush=skipped (train).
Not covered: examples/sdui_demo tests (they use hard-coded /Users/... paths; outside the gate). Their Ets.stop calls are unchanged.
Not claimed by the kit: SelectionBar, StreamList, GenericView keep core rendering. Calendar uses Cally markup, so the app loads the Cally script.
Ask: consider bumping ash past 3.40 (it fixes the input/2 issue upstream), then the :noop fixture actions can go.
>>>>>>> origin/lane/sduidaisy-1211
