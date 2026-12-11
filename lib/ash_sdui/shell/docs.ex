defmodule AshSDUI.Shell.Docs do
  @moduledoc """
  Screen documentation rendered from the routes config (FR-DS-22).

  Generate it in CI or a mix task from the router; do not maintain screen docs
  by hand:

      AshSDUI.Paths.configs(MyAppWeb.Router)
      |> Enum.map_join("\\n", &AshSDUI.Shell.Docs.markdown/1)
  """

  alias AshSDUI.Declaration
  alias AshSDUI.Routes
  alias AshSDUI.Shell.Navigation

  @doc "Returns one markdown table per menu section of `config`."
  @spec markdown(map) :: String.t()
  def markdown(config) do
    served = Routes.served_resources(config)

    config
    |> Navigation.sections()
    |> Enum.map_join("\n", fn section ->
      rows = Enum.map_join(section.items, "\n", &row(config, served, &1))

      """
      ## #{section.title}

      | Screen | Path | Fields | Intents | Children |
      | --- | --- | --- | --- | --- |
      #{rows}
      """
    end)
  end

  defp row(config, served, item) do
    declaration = Declaration.for_module(Map.get(config.ui, item.resource, item.resource))
    fields = declaration.fields |> Enum.reject(& &1.hidden) |> names()
    intents = declaration.intents |> Enum.reject(& &1.hidden) |> names()

    children =
      item.resource
      |> Ash.Resource.Info.public_relationships()
      |> Enum.filter(&(&1.type in [:has_many, :has_one] and &1.destination in served))
      |> names()

    "| #{item.label} | `#{item.path}` | #{fields} | #{intents} | #{children} |"
  end

  defp names(entities), do: Enum.map_join(entities, ", ", &to_string(&1.name))
end
