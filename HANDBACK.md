# HANDBACK lane/sdtrain-1211 (ash_sdui train)
Head: this handback on 38c035f; gates ran on 38c035f. Base origin/main c20b796.
Merged: 6d448e6 origin/lane/sduiauto-1211 (481b4d1, derivation + shell; clean), 6d2c893 origin/lane/sduidaisy-1211 (80c07b3, daisyUI kit).
Conflicts: intent_bar.ex keeps the kit's public resolve_intents/1, label/1, loading_text/2 plus the shell's list placements and {:record, field, values} visibility; resource/info.ex blank line. registry.ex merged clean: kit precedence 10 wins whatever the load order.
Kit renders the shell: shell layers go through LiveResource.Render.semantic_node -> Registry.module_for, so kit modules draw top and ancestor layers. New ash_sdui_daisyui/test/shell_test.exs proves both (panes presentation, card detail + kit record list).
Fixes after merge: simple_sat test-only dep (policy fixtures need a SAT solver); unused import/alias removed; mix format over sduiauto code; kit tests compile with consolidate_protocols off.
Fix: shell/routes/benchmark tests now use TestHelper.reset_ets/1, which also waits until the ETS table name is free (cause of :table_not_found and empty index records on the seat).
Gates: `lagrange-lane-run ash_sdui precommit --wait 7000` runs 1-8 exit 1,1,3,1,1,1,2,0 (SAT+import; format; ETS race; format x2; warnings; ETS race; green). Run 9 exit 0: core 222/222, kit 80/80.
Gates: `files:` kit catalog+semantic+theme exit 0 (78/78); kit shell_test exit 0 (2/2). Debug run of kit shell_test alone exit 0. prepush=skipped (train).
RESHER deps: {:ash_sdui, git: "https://github.com/FoundryStack/ash_sdui.git", branch: "lane/sdtrain-1211", override: true}
RESHER deps: {:ash_sdui_daisyui, git: "https://github.com/FoundryStack/ash_sdui.git", branch: "lane/sdtrain-1211", sparse: "ash_sdui_daisyui"}
RESHER router (inside an authenticated scope with pipe_through): `import AshSDUI.Routes` then `ash_sdui_routes MyApp.Domain` (options: ui:, presentation:, flows:, components:, except:).
RESHER config: no Elixir config needed (kit is found by registry discovery). app.css: `@source "../../deps/ash_sdui_daisyui/lib/**/*.ex";` and `@plugin "daisyui"`; load the Cally script only if calendar is used.
Not covered: examples/sdui_demo tests (hard-coded paths, outside the gate); forms in the shell (ash_phoenix not a package dep).
Ask: bump ash past 3.40 (fixes input/2; 3.38's ETS TableManager also awaits init on start), then the :noop fixture actions and maybe the table-name wait can go.
