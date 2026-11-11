defmodule AshSDUI.Recipes.Grid do
  @moduledoc """
  Built-in `:grid` recipe: renders the `AshSDUI.Grid` module named by the view
  assign `:grid` as an `AshSDUI.Grid@v1` node, with the view subject and params.
  """

  @behaviour AshSDUI.LayoutRecipe

  alias AshSDUI.Layout.Builder
  alias AshSDUI.View

  @impl true
  def to_layout(%View{} = view, opts) do
    grid = Map.fetch!(view.assigns, :grid)

    Builder.node("AshSDUI.Grid@v1",
      id: "#{AshSDUI.Grid.spec(grid).id}-node",
      static_props: %{
        grid: grid,
        title: view.assigns[:title],
        record: Keyword.get(opts, :subject),
        params: view.state.params
      }
    )
  end
end
