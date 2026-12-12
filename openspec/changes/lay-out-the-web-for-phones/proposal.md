## Why

Mobile first applies to the web too. People open the web app on a phone, from a link in a notification or when the installed app is not on the device. Today the LiveView screens assume a desktop.

- Three components have any breakpoint at all (`lib/ash_sdui/components/record_list.ex:140`, `record_detail.ex:19`, `metric_grid.ex:20`). Everything else is laid out for one width.
- The index view is a horizontally scrolling table (`lib/ash_sdui/components/record_list.ex:50-51`, `overflow-x-auto` around `<table class="table">`). On a phone, a person scrolls sideways to find the status of a row.
- Intents render as a row of buttons in `IntentBar`. Nothing collapses them into a bottom bar or an overflow menu, and several actions rely on hover styles.
- `serve-a-screen-as-a-versioned-document` gives recipes width classes (`screen-document/FR-4`). Nothing yet makes the LiveView shell, navigation and components follow them.

## What Changes

- **The web reads the width class.** The LiveView shell reports the viewport's width class (`compact` < 600 px, `medium` < 840 px, `expanded`) on connect and when it crosses a boundary, into `context.device.width_class`. Recipes then lay out the same regions the installed app gets. CSS container queries handle widths between server round trips, so a resize never waits on the server.
- **A mobile shell.** At `compact` the navigation becomes a bottom tab bar with at most five destinations and a «More» sheet. The page header is a single line with back, title and one action. Side panels open as full-screen sheets.
- **Lists instead of tables.** At `compact` a collection renders as list rows: title, status badge, two secondary fields chosen by region priority, and a tap target for the whole row. Tables return at `medium`.
- **Thumb-reachable actions.** At `compact` intents go into a sticky bottom bar: the primary intent, and an overflow sheet with the rest. Destructive intents never sit in the primary slot.
- **Touch-sized and hover-free.** Interactive targets are at least 44 by 44 px. No control appears only on hover, and every hover affordance has a tap equivalent. Form inputs use the matching mobile keyboard (`inputmode`, `autocomplete`), and date and file inputs use the native pickers.
- **Device inputs on the web.** The `PhotoCapture`, `CodeScanner`, `Location` and `Signature` fallbacks use the browser's camera capture (`accept="image/*" capture`), the geolocation API and a drawn signature where the browser allows. They fall back to plain inputs where it does not.
- **Checked like any other output.** The golden screen snapshots render each built-in recipe at all three width classes. A browser test at 375 px checks that no page scrolls sideways and that every target is at least 44 px.

## Non-Goals

- An offline web app or service worker. Offline work is for the installed app (`native-runtime`).
- A separate mobile site or separate templates. One set of components adapts by width class.

## Capabilities

### New Capabilities

- `responsive-web`: width classes, the mobile shell and touch rules for LiveView rendering.

## Impact

- **Order:** after `stabilize-on-one-line-of-versions`, because it needs the theme tokens, and together with `serve-a-screen-as-a-versioned-document`, which defines the width classes.
- If `split-the-daisyui-renderer-from-the-contracts` lands first, the component changes land in `ash_sdui_daisyui`.
- Changed: every component under `lib/ash_sdui/components/`, `lib/ash_sdui/live_resource.ex` (viewport hook), and the default theme.
- New: a small LiveView hook in `priv/static` that reports width-class changes.
