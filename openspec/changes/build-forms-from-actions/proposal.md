## Why

Business forms have 10 to 30 fields in sections, reference pickers over thousands of rows, cascades, conditional fields, files and line items. The generated form covers simple inputs.

- A reference renders as a `<select>` over preloaded options (`lib/ash_sdui/components/field_input.ex:84-92`). This does not scale past a few dozen rows and loads them all on mount.
- `ui_field` has no section, no dependency between fields and no file widget. Conditional fields exist only on an unmerged branch.
- `ui_nested_form` exists (`lib/ash_sdui/components/nested_form.ex`) but has no table layout, no reordering and no column totals.

## What Changes

- **The form comes from the action.** Fields are the action's arguments and accepted attributes, so each action has its own form. This is today's rule, kept and stated.
- **Server-searched reference picker.** `belongs_to` defaults to a combobox that searches on the server and loads 20 rows at a time. Its source is the referenced resource's read action (`options_action`), so policies and tenancy apply on their own. `widget: :tree_select` covers hierarchies.
- **Cascades.** `depends_on: [:branch_id]` passes the parent field's value into the `options_action` argument and clears the dependent field when the parent changes.
- **Conditional fields as data.** `visible_when` and `required_when` take the shape of an Ash filter input (`[kind: :unplanned]`, `[amount: [greater_than: 0]]`). The server evaluates them on validate and again in the action, so a hidden field cannot be bypassed.
- **Sections.** `section` groups fields under a heading. The default order is the order of accepted attributes.
- **Files.** `widget: :upload` uses LiveView `allow_upload`. Storage goes through an `AshSDUI.Storage` behaviour (`put/3`, `url/2`) that the product implements.
- **Line items as a table.** `ui_nested_form layout: :table` edits document lines as a table, with add, remove, reorder and column totals.
- **Defaults and hints** come from the attribute's `default` and `description`, and `ui_field` overrides them.
- **No input is lost.** Ash errors map onto fields, line items included. Errors without a field show above the form. A failed submit keeps everything the person typed.

## Mobile first

At `compact` a form is one column. Each section is a collapsible group, and the submit button sits in the bottom bar. The reference picker and the tree picker open as full-screen search sheets. Line items render as cards, one per line, with an «Add line» button, instead of a table. Each input uses the matching mobile keyboard. In the screen document, a form node carries its fields with their JSON Schema, `visible_when` and `required_when` as data, and options as a paged intent. An installed app validates the same rules locally while offline, and the server checks them again.

## Non-Goals

- Client-side business rules beyond the declared conditions.
- A file storage implementation. The product provides one.

## Capabilities

### New Capabilities

- `forms`: action-derived forms with reference pickers, cascades, conditions, sections, files and line items.

## Impact

- **Order:** after `grow-the-collection-into-a-journal`, because the reference picker reuses its search and paging.
- Done when a form with a cascade, a conditional field, files and line items is declared fully in the DSL.
- Changed: `lib/ash_sdui/components/field_input.ex`, `record_form.ex`, `nested_form.ex`, `lib/ash_sdui/form.ex`, `lib/ash_sdui/resource/dsl.ex`. New: `lib/ash_sdui/storage.ex`.
