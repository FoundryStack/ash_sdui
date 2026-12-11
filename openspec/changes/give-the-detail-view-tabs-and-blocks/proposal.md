## Why

The record card is the second most used screen in a business application. It has a header with the number and status, transition buttons, and tabs such as Main, Lines, Files, Discussion and History. Today the detail view is a flat grid of fields: `RecordDetail` is 35 lines that render one `<dl>` (`lib/ash_sdui/components/record_detail.ex:19`). There are no tabs, no sections, no related lists and no blocks that come from resource extensions. `ActivityFeed` renders an append-only feed (`lib/ash_sdui/components/activity_feed.ex:3`), but nothing connects it to a record's history.

## What Changes

- **Tabs and sections.** The `:detail` recipe gets `tab` and `section`. A tab loads its data the first time it is opened, not with the card. `badge:` shows an aggregate on the tab, such as a line count or open remarks.
- **Related lists are journals.** `tab :lines, related: :lines` renders the related resource's journal (`grow-the-collection-into-a-journal`), filtered by the parent, with its filters, totals and export. There is no separate «table on a card» component.
- **Blocks from extensions.** An `AshSDUI.CardBlock` behaviour (`applies?/1`, `render/2`). A resource with `AshPaperTrail` gets a History tab on its own, and attachments and discussion appear the same way when the resource has those extensions. A product adds its own block with `tab :x, block: MyBlock` and removes one with `hide_tab :history`.
- **Live updates without overwriting input.** The card subscribes to Ash notifications (`Ash.Notifier.PubSub`). When another person changes the record, the view refreshes. An open form is never overwritten: a bar above it says «Record changed — reload?».
- **Print forms.** `print :act, form: MyModule` adds a print button to the header. The product's module produces the file, and the package only calls it.

## Mobile first

At `compact` the header shrinks to a single sticky line with the number and status, and the tabs become a horizontally scrollable segmented bar under it. Sections are collapsible groups. Related lists are list rows that open their own card. Card blocks declare a compact rendering, and a block without one shows a «Open on a larger screen» row instead of a broken layout. In the screen document, each tab is a node with `lazy: true` and an intent that loads it, so an installed app fetches a tab only when it is opened.

## Non-Goals

- A print engine. The product brings one.
- Editing inside the History tab.

## Capabilities

### New Capabilities

- `card`: tabbed detail views, related journals, extension blocks, live refresh and print hooks.

## Impact

- **Order:** after `grow-the-collection-into-a-journal` (related lists) and `build-forms-from-actions` (forms on the card).
- Done when a card with five tabs is declared fully in the DSL.
- Changed: `lib/ash_sdui/components/record_detail.ex`, `lib/ash_sdui/recipes/generic_resource.ex`, `lib/ash_sdui/resource/dsl.ex`. New: `lib/ash_sdui/card_block.ex`.
