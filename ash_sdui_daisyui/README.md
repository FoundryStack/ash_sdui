# ash_sdui_daisyui

The daisyUI 5 renderer kit for [AshSDUI](../README.md). Every daisyUI component
is a Phoenix function component **and** an SDUI node any layout can name. The
semantic nodes ash_sdui emits (`RecordList`, `RecordForm`, `RecordDetail`,
`IntentBar`, `EmptyState`, `StatusBadge`, `MetricGrid`, `ActivityFeed`) render
through these components once the kit is a dependency. Core keeps working
without it.

## Install

The kit lives in the ash_sdui repo. Depend on it by git with `sparse:` and
declare `ash_sdui` from the same repo yourself: a sparse checkout holds only
the kit directory, so the kit's own `{:ash_sdui, path: ".."}` must be
overridden.

```elixir
def deps do
  [
    {:ash_sdui, git: "https://github.com/FoundryStack/ash_sdui.git", override: true},
    {:ash_sdui_daisyui,
     git: "https://github.com/FoundryStack/ash_sdui.git", sparse: "ash_sdui_daisyui"}
  ]
end
```

Let Tailwind see the kit's class names and load daisyUI:

```css
@import "tailwindcss";
@source "../../deps/ash_sdui_daisyui/lib/**/*.ex";
@plugin "daisyui" { themes: light --default, dark --prefersdark; }
```

## What a product writes

Nothing for generated screens: `AshSDUI.LiveResource` screens and layouts that
use semantic nodes render with daisyUI as soon as the kit is installed.

Templates use the function components:

```heex
<DaisyUI.card title="Revenue" style="border">
  <DaisyUI.stat items={@metrics} />
  <:actions><DaisyUI.button color="primary" phx-click="export">Export</DaisyUI.button></:actions>
</DaisyUI.card>
```

with `alias AshSDUIDaisyUI.Components, as: DaisyUI`.

Layouts name the same components as nodes:

```elixir
Builder.node("DaisyUI.Card@v1",
  static_props: %{title: "Revenue", style: "border"},
  children: [
    Builder.node("DaisyUI.Stat@v1", static_props: %{items: metrics}),
    Builder.node("DaisyUI.Button@v1", region: :actions, static_props: %{text: "Export"})
  ]
)
```

Modifier props take the value daisyUI writes in the class (`color: "primary"`
selects `btn-primary`, `size: "sm"` selects `btn-sm`, `mode: "active"` selects
`btn-active`). Content comes from a slot, then SDUI children in the matching
region, then a prop (`text`, `title`, `actions`, ...).

## Theming

Restyle with your daisyUI theme (its CSS variables). Kit components use only
daisyUI classes and semantic colors; a test rejects literal colors in the kit
source. Do not fork a component to recolor it.

## Components

`AshSDUIDaisyUI.Catalog` is the single list. Actions: button, dropdown,
modal, swap, theme controller. Data display: accordion, avatar, badge, card,
carousel, chat, collapse, countdown, diff, kbd, list, stat, status, table,
timeline. Navigation: breadcrumbs, dock, link, menu, navbar, pagination, steps,
tab. Feedback: alert, loading, progress, radial progress, skeleton, toast,
tooltip. Data input: calendar (Cally), checkbox, fieldset, file input, filter,
label, radio, range, rating, select, input, textarea, toggle, validator.
Layout: divider, drawer, footer, hero, indicator, join, mask, stack. Mockups:
browser, code, phone, window.

`AshSDUIDaisyUI.Gallery` renders all of them; the demo shows it at `/daisyui`
and in Storybook at `/storybook/components/daisyui_catalog`.

## Design

See [docs/draft.md](docs/draft.md).
