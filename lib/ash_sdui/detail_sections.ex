defmodule AshSDUI.DetailSections do
  @moduledoc """
  Card blocks registered by extension (FR-DS-38). An application lists them once:

      config :ash_sdui, :detail_sections, [
        {AshPaperTrail.Resource, MyAppWeb.HistorySection},
        {&MyApp.Resource.attachments?/1, MyAppWeb.FilesSection}
      ]

  Each entry is `{match, component}`. `match` is a Spark extension module (the block goes
  to every resource that uses it) or a one-argument function of the resource. The
  component is a module whose `render/1` takes `subject`, `resource`, `ui`, `view`,
  `bindings`, `state` and `context`. Blocks draw after the record detail, in list order.
  """

  @type match :: module | (module -> boolean)
  @type entry :: {match, module}

  @doc "The block components that apply to `resource`, in configured order."
  @spec for_resource(module | nil) :: [module]
  def for_resource(nil), do: []

  def for_resource(resource) do
    for {match, component} <- Application.get_env(:ash_sdui, :detail_sections, []),
        matches?(match, resource),
        do: component
  end

  defp matches?(match, resource) when is_function(match, 1), do: match.(resource) == true

  defp matches?(match, resource) when is_atom(match),
    do: match in Spark.extensions(resource)
end
