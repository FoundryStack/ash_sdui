# HANDBACK lane/sduidaisy-1211 (ash_sdui)
Head: 7cd6b44 "Add ash_sdui_daisyui: daisyUI 5 renderer kit for AshSDUI" (on origin/main c20b796; not pushed).
Draft: daisyui-renderer-kit, ash_sdui_daisyui/docs/draft.md. FRs DUI-FR-1..9: package and sparse dep (1), all daisyUI 5 components in the catalog (2), function components (3), SDUI nodes "DaisyUI.<Name>@v1" (4), kit claims the semantic node names by registry precedence 10 (5), LiveResource renders through the registry (6), theme only via daisyUI vars (7), one derived render test per component (8), gallery, /daisyui and Storybook page (9).
Practices: one source of truth (AshSDUIDaisyUI.Catalog), derive over declare (facade, SDUI modules, values, tests, gallery come from the catalog), remove over toggle (no flag; remove the dep and core renders), hermetic tests (nothing started, string renders).
Core changes: AshSDUI.Registry precedence and module_for/2; IntentBar/RecordList/RecordForm/StatusBadge helpers made public; EmptyState now has an SDUI name. No semantic node renamed.
What a product writes now: nothing for generated screens. Templates: `alias AshSDUIDaisyUI.Components, as: DaisyUI` then `<DaisyUI.button color="primary">`. Layouts: Builder.node("DaisyUI.Card@v1", ...). Restyle by theme only.
Product deps: {:ash_sdui, git: ..., override: true} plus {:ash_sdui_daisyui, git: ..., sparse: "ash_sdui_daisyui"}. The override is needed because a sparse checkout lacks the kit's `path: ".."`.
Not claimed by the kit: SelectionBar, StreamList, GenericView (they keep core rendering). Calendar uses Cally markup, so the app loads the Cally script.
Gates: `lagrange-lane-run ash_sdui precommit --wait 7000` exit 2, run twice: "no /home/gate/.config/lagrange/lane-gate-ash_sdui.env; ash_sdui has no lane-gate seats on this host".
So NOTHING is compiled or tested. mix here goes to seats, so local mix is off too. Only check run: every touched .ex/.exs parses (Code.string_to_quoted).
Risk: HEEx and compile warnings, formatter diffs and test failures are unverified. Expect a fix pass once ash_sdui seats exist.
Demo: examples/sdui_demo now depends on the kit, so kit rendering takes over demo semantic nodes. Demo tests keep hard-coded /Users/... paths and look outside the gate.
ash_sdui_daisyui/mix.lock is a copy of the root lock (it could not be resolved here).
Ask: converge the loop host so ash_sdui has lane-gate seats, then rerun precommit and the kit tests (cd ash_sdui_daisyui && mix test).
