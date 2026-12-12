## Why

The buttons on a screen should be what this record can do now and what this person may do. A button shown should always work. Today intents are declared one by one beside the action, and their visibility is a declared atom.

- `visible_when` is an atom and `enabled_when` a term (`lib/ash_sdui/intent.ex:40-41`), evaluated while rendering (`lib/ash_sdui/components/intent_bar.ex:173`). Nothing asks Ash whether the actor may run the action: there is no `Ash.can?` call in `lib/` on this line of versions. The check exists only on an unmerged branch.
- Bulk actions run synchronously in the LiveView process (`lib/ash_sdui/live_resource/bulk_actions.ex:78-79`). A large selection blocks the screen, and one failing record fails the whole run.
- Tests and end-to-end scripts find buttons by their text.
- `docs/plan.md` defers the life cycle of asynchronous intents.

## What Changes

- **Transitions as intents.** `actions: :transitions` reads the record's `available_transitions` calculation: target status, label, and whether input is needed. Each button passes `Ash.can?` with the target status in its arguments, so rights on a transition edge that are stored in the database hide the button with no code. The journal's Create button passes the same check on `:create`.
- **Input on a transition.** A transition with required arguments, such as a rejection reason or an act file, opens a form built from those arguments under the rules of `build-forms-from-actions`.
- **Stable attributes.** Each intent renders `data-action="<resource>.transition:<status>"`. Tests and end-to-end scripts use it, not the button text.
- **Bulk actions that never fail everyone.** `async: true` runs `Ash.bulk_update` with strategy `[:atomic, :stream]` in an Oban job, and progress arrives through PubSub. Records the action does not apply to are skipped, not failed: the person sees «applied to 47, skipped 3» and the reason for each.
- **Life cycle of an async intent.** `pending → running → done | failed`, shown in a shared task tray. The same tray shows exports from the journal.
- **Optimistic actions.** Quick actions, such as ticking a checklist item, take `optimistic: true` through `live_optimistic`. The screen changes at once and rolls back if the server refuses.
- **Confirmation only for the irreversible.** `confirm_when` takes a condition of the same shape as `visible_when`.

## Mobile first

At `compact` transitions sit in the bottom bar: the most likely next transition is primary, and the rest go in the overflow sheet. A transition that needs input opens a full-screen form. The task tray is a badge in the header that opens a sheet. In the screen document these are `native-runtime/FR-1` intents with `visible` and `enabled` already evaluated by the same function. A transition's `offline` defaults to `forbid`, and a product opts in per transition.

## Non-Goals

- Defining the status engine. It lives in the domain, and this change reads `available_transitions`.
- Undo of completed bulk runs.

## Capabilities

### New Capabilities

- `intents`: intents derived from transitions and rights, async bulk runs, the task tray and optimistic actions.

## Impact

- **Order:** after the domain's status engine provides `available_transitions`, and after `run-intents-and-bindings-over-a-channel`, whose shared intent evaluation this extends.
- Done when changing a transition right in the database hides the button without a deploy, and a bulk run reports its skipped records.
- Changed: `lib/ash_sdui/intent.ex`, `lib/ash_sdui/components/intent_bar.ex`, `lib/ash_sdui/live_resource/bulk_actions.ex`, `lib/ash_sdui/live_resource/intent_dispatch.ex`.
