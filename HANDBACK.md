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
- full run at 579845d: 8 batches exit 0; layout_persistence+layout+live_resource exit 2 (1 timeout at 60 s in a render, host CPU pressure over its bound). Reruns: live_resource_test alone exit 0 (11 passed); the same batch exit 0 (29 passed).
- totals: 219 tests, all green on the last run of each batch.
Risk: the state machine recipe was tested against a stand-in DSL only; forms (new/edit, picker pick) are not exercised because ash_phoenix is not a dependency of the package.
