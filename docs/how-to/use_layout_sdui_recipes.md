# How to Use `layout: :sdui` Recipes

Use this guide when a screen should stay metadata-driven, but the stock
generated collection, detail, or form shell is not the right page structure.

For the architectural context, see
[Authoring Model](../explanation/authoring_model.md).

## Mark the view as `layout: :sdui`

Attach a recipe and `layout: :sdui` to the generated view.

```elixir
view :index,
  recipe: :editorial_posts,
  read_action: :read,
  layout: :sdui,
  title: "AshSDUI Journal"
```

This keeps the data path generated while moving the final page shell into a
recipe-built layout tree.

## Shape the screen in an app recipe

Implement `AshSDUI.LayoutRecipe` when the generated view needs an app-specific
layout tree.

```elixir
defmodule MyApp.UI.Recipes.EditorialPosts do
  @behaviour AshSDUI.LayoutRecipe

  alias AshSDUI.Layout.Builder

  def to_layout(view, opts) do
    records = Keyword.get(opts, :records, [])

    Builder.node("EditorialPostsPage@v1",
      id: "editorial-posts-page",
      static_props: %{
        title: view.assigns[:title] || "AshSDUI Journal",
        posts: Enum.map(records, &serialize_post/1)
      }
    )
  end
end
```

Use the recipe for page shape and shell props. Leave labels, widgets, and
action intent in the UI metadata when possible.

## Pass targeted recipe overrides

Use `ash_sdui_view_opts/4` when the recipe should stay the same but specific
copy or props should change.

```elixir
def ash_sdui_view_opts(_mode, _params, _session, _socket) do
  [
    recipe_overrides: [
      title: "Editorial Posts",
      empty_state: [
        title: "No posts yet",
        body: "Create the first story to populate the feed."
      ]
    ]
  ]
end
```

Use this instead of inventing a second app-specific DSL for recipe copy.

## Render a grid or pivot

`recipe: :grid` renders the grid declared on the view with `grid:`. The grid's
source action returns rows, columns and cells; edits, drops, item actions and
commands each name an Ash action and map grid events to its arguments. Every
call carries the view's actor and tenant. Unknown grid options fail at compile
time. Item actions and commands the actor may not run stay on screen, disabled,
with the `description` of the Ash policies that deny them as the reason.

```elixir
sdui do
  for_resource(MyApp.Budget)

  view(:show,
    recipe: :grid,
    read_action: :read,
    grid: [
      id: "indicators",
      source: [action: {MyApp.Budget, :indicator_view}, args: [budget_id: {:subject, :id}]],
      row_totals: [label: "Year"],
      edit: [
        action: {MyApp.Budget, :set_indicator_cell},
        args: [budget_id: {:subject, :id}, indicator_id: :row_id, period: {:column, :date}, value: :value]
      ]
    ]
  )
end
```

Column totals grouped by currency can switch between currencies. Each target
without `to` keeps one total per currency; a target with `to` converts every
row at the rate `rate` returns (`fun(from, to, column, env)`, nil when unknown,
and that currency then stays apart):

```elixir
column_totals: [
  label: "Forecast",
  group_by: {:row, :currency},
  convert: [
    rate: {MyApp.Rates, :rate},
    targets: [
      place: [label: "Place"],
      accounting: [label: "Accounting", to: {:context, :accounting_currency}],
      roubles: [label: "Roubles", to: {:const, "RUB"}]
    ]
  ]
]
```

A grid shared by several views, or built at runtime, lives in a module with
`use AshSDUI.Grid, ...` and the view names it: `grid: MyApp.UI.Grids.Calendar`.
A LiveView may still pass `assigns: %{grid: ...}`, which wins over the view.

Register the `AshSDUIGrid` hook from `priv/static/ash_sdui_grid.js` for cell
edits, drag and drop and scrolling. A rejected drop puts the item back and
shows the action's error. Past `window` rows (default 100) the grid renders a
window of fixed-height rows and the hook moves it as the person scrolls; the
model loads once, on the connected mount.
The demo routes `/budgets/:id/indicators` and `/treasury/calendar` use it.

## Use this guide for

- generated screens with a custom layout shell
- app-side editorial or dashboard recipes
- metadata-first screens that need more than the stock page structure

For code-authored or runtime-built layout trees outside generated views,
continue with [How to Build Nested Layouts](build_nested_layouts.md).
