# HANDBACK sduiauto-1211 (ash_sdui, branch lane/sduiauto-1211, not pushed)
Head: 29fc0e7 "Derive ordinary screens from Ash resources", then this handback commit.
Design draft: docs/explanation/derived_screens.md ("Derived Screens"). Practices named there: one source of truth, derive over declare, remove over toggle, hermetic tests.
FR ids: FR-DS-1 derive · FR-DS-2 merge · FR-DS-3 fields/labels · FR-DS-4 query · FR-DS-5 views · FR-DS-6 intents · FR-DS-7 pickers/nested · FR-DS-8 policies · FR-DS-9 recipes · FR-DS-10 {:screen, mode} · FR-DS-11 ResourceLive · FR-DS-12 ash_sdui_routes · FR-DS-13 in-place actions. Deferred: FR-DS-D1..D5 (bulk, StateMachine/Archival recipes, has_many on show, input forms, tree).
New API: AshSDUI.Declaration (+ Derive), AshSDUI.Recipe, AshSDUI.Routes.ash_sdui_routes/2, AshSDUI.ResourceLive, ui_intent action:/hidden:, config :ash_sdui recipes:/gettext_backend:.
What a product writes now: `ash_sdui_routes MyApp.Blog` in a router scope and nothing else per ordinary screen. A UI module states only what differs (ui_field :body, widget: :textarea). Repeated patterns go into one recipe in config. Unique screens use `live: [{Res, :index, MyLive}]`.
Breaking: a UI module now merges over the derived declaration (derived intents/views appear unless hidden: true), and DSL defaults for order/hidden/filter?/sortable?/badge?/style/requires_actor? moved into the merge. CHANGELOG.md documents it.
Tests first: test/ash_sdui/declaration_test.exs, derived_view_test.exs, routes_test.exs over test/support/fixtures/derived.ex. view_test.exs updated for the merge.
Docs: README quickstart, AGENTS.md ladder rung 0, authoring_model, public_api (snapshot), plan.md ledger, demo /derived routes + README row.
Gates (all unrun: this host has no ash_sdui lane-gate seats):
- lagrange-lane-run ash_sdui files:<3 new tests> --wait 7000 -> exit 2 ("ash_sdui has no lane-gate seats on this host")
- lagrange-lane-run ash_sdui precommit --wait 7000 -> exit 2 (same)
- mix (the shim routes to the same seats) -> exit 2. No local build, by host policy. Only checked: every changed .ex/.exs parses (elixir Code.string_to_quoted).
Risk: the code has never compiled or run. Converge ash_sdui seats, then run precommit and the full suite before merging.
