## Why

An interface should hold no rights of its own: it should ask Ash policies. Values should be formatted the same way everywhere, and a product should change how a type is drawn in one place. Today:

- A forbidden field renders as the word «Hidden» (`lib/ash_sdui/components/field_value.ex:42`), which tells the person the field exists.
- Formatting is `to_string/1` for anything not special-cased, and dates use a fixed `"%Y-%m-%d %H:%M"` (`lib/ash_sdui/components/field_value.ex:45-48`). There is no locale and no money or duration formatting.
- The verifier checks only intent and bulk action names (`lib/ash_sdui/resource/verifiers/verify_action_names.ex:5-13`). A `ui_field`, filter or column naming a missing attribute fails at runtime.
- There is no test kit for products. The first consumer writes about 1.6k lines of screen tests per resource by hand.
- Components carry six ARIA or keyboard attributes in total.

## What Changes

- **Hidden by policy.** A field forbidden by `field_policies` is not rendered in the journal, form, card or export. A menu item and a view show when `Ash.can?` allows their read action. The result is cached for the LiveView's life and cleared on a role change event.
- **Type-to-component map for the whole app.** The product declares a module, `use AshSDUI.Registry`, mapping Ash types to components (for example `Money` to its own amount input). It applies to generated and declared views alike.
- **One formatter.** An `AshSDUI.Format` behaviour, `format(value, type, constraints, locale)`, for dates, money, durations and statuses. A status is a badge whose label and colour come from the status row in the database, so statuses are data.
- **Names checked at compile time.** A Spark verifier rejects `ui_field`, `filter`, `columns`, `depends_on` and `visible_when` that name a missing attribute, argument, relationship or calculation.
- **`AshSDUI.Test` for products.** `render_view(resource, view, actor)`, `apply_filter/2`, `click_intent(view, "<resource>.transition:<status>")`. Derived tests render every view for every fixture role and check that an intent is hidden where `Ash.can?` forbids it.
- **Accessibility.** Keyboard navigation through journal rows (arrows, Enter opens the card), and ARIA roles on tables, tabs and dialogs.

## Mobile first

Formatting is applied on the server, so the screen document carries both the raw value and the formatted string, and an installed app shows the same text as the web. A product's type-to-component map is part of the manifest negotiation: a custom component has a `fallback:` to the built-in one. The derived tests run each view at `compact` and `expanded`. Accessibility covers screen readers on phones as well: every tap target has a label, and the reading order follows region priority.

## Non-Goals

- A rights model inside the interface. Policies stay in Ash.
- Number and date formats outside what `Cldr` or the product's formatter provides.

## Capabilities

### New Capabilities

- `access-and-format`: policy-driven visibility, the type-to-component map, formatting, compile-time name checks, the product test kit and accessibility.

## Impact

- **Order:** the type map, the formatter and the name checks land with the journal. The test kit lands with the forms and the card.
- Changed: `lib/ash_sdui/components/field_value.ex`, `lib/ash_sdui/components/status_badge.ex`, `lib/ash_sdui/resource/verifiers/`. New: `lib/ash_sdui/format.ex`, `lib/ash_sdui/test.ex`.
