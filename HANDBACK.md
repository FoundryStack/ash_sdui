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
