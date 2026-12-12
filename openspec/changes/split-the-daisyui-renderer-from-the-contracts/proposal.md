## Why

Mobile first splits each component in two:

- **A contract:** `RecordList@v1`, with its props schema, data fragment and fallback chain.
- **A renderer** that draws it.

The React Native client draws the same contracts with its own code (`serve-a-screen-as-a-versioned-document`). The LiveView renderer on DaisyUI is therefore one renderer among several. Today it sits inside the engine:

- 15 built-in components with their DaisyUI markup live under `lib/ash_sdui/components/`, next to `SDUIRoot`, the engine's render loop.
- The engine calls built-in components by module and writes DaisyUI classes itself (`lib/ash_sdui/live_resource/render.ex:19`, `:77`, `:113`, `:137`).
- Components are found by scanning every loaded module (`lib/ash_sdui/registry.ex:118-124`), so «which renderer draws `RecordList@v1`» has no declared answer.
- Storybook support is part of the engine (`lib/ash_sdui/storybook.ex:1-20`).

A product that wants a different look must override components one by one inside the engine's namespace, or fork the whole package. A second web look, such as plain Tailwind or a product's own design system, has nowhere to go.

## What Changes

- **Two packages.**
  - `ash_sdui` keeps the DSL, screen resolution, layouts, recipes, the JSON document, component contracts with their schemas, negotiation, intents, the channel, and a LiveView root that draws each node through the renderer registered for its contract. It carries no CSS class.
  - `ash_sdui_daisyui` holds the 15 LiveView components on DaisyUI, the mapping from theme tokens to DaisyUI themes, and the storybook.
  - The React Native renderer is the same idea on the client: an npm package implementing the same contracts.
- **Renderers are declared, not scanned.** A product names its renderer modules in config: `renderers: [AshSDUI.DaisyUI, MyApp.UI.Renderers]`. Later entries win per contract. Missing contracts are reported at boot with the list of what is not drawn, and fall back through the contract's `fallback:` chain like on a client.
- **A ladder for changing the look,** cheapest first:
  1. Theme tokens: colours, radii, density, per tenant if needed. They are data, defined in `stabilize-on-one-line-of-versions`, and map to DaisyUI themes on the web and to a theme object in React Native.
  2. One renderer for one contract: the product registers its own `RecordList@v1`. The conformance fixtures (`screen-document/FR-7`) check it like the built-in one.
  3. Eject: `mix ash_sdui.daisyui.eject RecordList` copies the component's source into the product, the way `phx.new` puts `core_components.ex` into an app. From then on the product owns it and kit upgrades no longer reach it. The surface snapshot shows which contracts a product has ejected.
  4. A whole kit of the product's own. It is allowed, and the same fixtures check it.
- **Composition inside the kit.** Components are small, take slots, pass `rest` attributes through, and merge a caller's `class` over the kit's with `tw_merge`, so a product adjusts one spacing without ejecting. Composition stays at the component level. A product does not assemble screens by hand, because then phones and older app versions stop receiving them.
- **One set of examples.** Storybook stories are generated from the conformance fixtures, so the web stories, the React Native stories and the tests show the same cases.
- **The engine stays clean.** A check fails on any CSS class string under `ash_sdui/lib`, apart from the `data-sdui-*` attributes the root writes.

## Non-Goals

- A third package of headless primitives. The engine's renderer contract is the headless layer. A separate package waits for a second web kit.
- Changing what the built-in components look like. The move keeps their markup; `lay-out-the-web-for-phones` changes it.
- Native Swift or Kotlin renderers. They come later on the same contracts.

## Capabilities

### New Capabilities

- `renderers`: renderer registration per contract, the eject task, and the class-free engine check.

### Modified Capabilities

- `screen-document`: the LiveView root draws through registered renderers.

## Impact

- **Order:** after `stabilize-on-one-line-of-versions` (theme tokens, registry without scanning) and together with `serve-a-screen-as-a-versioned-document`, where props schemas appear. `lay-out-the-web-for-phones` then lands in `ash_sdui_daisyui`.
- Moved: `lib/ash_sdui/components/*` except `sdui_root.ex`, and `lib/ash_sdui/storybook.ex`, into `ash_sdui_daisyui`.
- Changed: `lib/ash_sdui/live_resource/render.ex` (draws through the registry), `lib/ash_sdui/registry.ex` (declared renderers), `lib/ash_sdui/components/sdui_root.ex`.
- New: `mix ash_sdui.daisyui.eject`, a boot report of undrawn contracts, and the class-string check.
- Products add `ash_sdui_daisyui` to their deps and to `renderers:`. A product that only overrode a few components keeps the overrides as registered renderers.
- Versions: `ash_sdui_daisyui` pins `ash_sdui ~>` on the minor version, and contract versions in the manifest carry compatibility across packages.
