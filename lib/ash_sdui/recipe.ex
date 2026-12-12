defmodule AshSDUI.Recipe do
  @moduledoc """
  Behaviour for declaration recipes: patterns written once and applied to every
  resource they match.

  A recipe sits between derivation and declared UI metadata. It receives the
  declaration derived so far and returns a changed one. It can add, change, or
  remove fields, intents, views, queries, and nested forms with the helpers in
  `AshSDUI.Declaration`. Declared `sdui` metadata still wins over a recipe.

  Match by Ash extension:

      defmodule MyApp.UI.Recipes.Archival do
        use AshSDUI.Recipe, extensions: [AshArchival.Resource]

        @impl true
        def contribute(declaration, _resource) do
          AshSDUI.Declaration.put_field(declaration, :archived_at, hidden: true)
        end
      end

  Or by predicate, by overriding `match?/1`:

      defmodule MyApp.UI.Recipes.Catalog do
        use AshSDUI.Recipe

        @impl true
        def match?(resource), do: resource |> Module.split() |> Enum.member?("Catalog")

        @impl true
        def contribute(declaration, _resource),
          do: AshSDUI.Declaration.put_view(declaration, :index, recipe: :catalog_grid, layout: :sdui)
      end

  Register recipes in order of application:

      config :ash_sdui, recipes: [MyApp.UI.Recipes.Archival, MyApp.UI.Recipes.Catalog]

  Not to be confused with `AshSDUI.LayoutRecipe`, which turns a resolved view
  into a layout tree. A recipe can select a layout recipe through `put_view/3`.
  """

  @callback match?(resource :: module) :: boolean
  @callback contribute(AshSDUI.Declaration.t(), resource :: module) :: AshSDUI.Declaration.t()

  defmacro __using__(opts) do
    extensions = Keyword.get(opts, :extensions, [])

    quote do
      @behaviour AshSDUI.Recipe

      @ash_sdui_recipe_extensions unquote(extensions)

      @impl true
      def match?(resource),
        do: AshSDUI.Recipe.uses_extensions?(resource, @ash_sdui_recipe_extensions)

      defoverridable match?: 1
    end
  end

  @doc "Returns true when `resource` uses any of `extensions`."
  @spec uses_extensions?(module, [module]) :: boolean
  def uses_extensions?(_resource, []), do: false

  def uses_extensions?(resource, extensions) do
    used = Spark.extensions(resource)
    Enum.any?(extensions, &(&1 in used))
  rescue
    _ -> false
  end
end
