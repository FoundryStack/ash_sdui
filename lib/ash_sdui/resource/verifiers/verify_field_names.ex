defmodule AshSDUI.Resource.Verifiers.VerifyFieldNames do
  @moduledoc """
  Every `ui_field` names an attribute, calculation, aggregate or relationship of its resource,
  or an argument of one of its actions. A misspelt field otherwise shows an empty column and
  nothing fails.
  """
  use Spark.Dsl.Verifier

  alias AshSDUI.Resource.Verifiers.Target

  @impl true
  def verify(dsl_state) do
    case Target.resource(dsl_state) do
      nil ->
        :ok

      resource ->
        with :ok <- dsl_state |> unknown(resource) |> result(dsl_state, resource) do
          dsl_state |> layout_problems(resource) |> layout_result(dsl_state)
        end
    end
  end

  # Sections name real fields; tabs name declared sections and real relationships.
  defp layout_problems(dsl_state, resource) do
    entities = entities(dsl_state)
    sections = for %AshSDUI.Resource.UiSection{name: name} <- entities, do: name

    section_fields =
      for %AshSDUI.Resource.UiSection{name: section, fields: fields} <- entities,
          field <- fields,
          is_nil(Ash.Resource.Info.field(resource, field)),
          do:
            {[:ui_section, section],
             "ui_section #{inspect(section)} names unknown field #{inspect(field)}"}

    tabs =
      for %AshSDUI.Resource.UiTab{name: tab} = entity <- entities,
          problem <- tab_problems(entity, resource, sections),
          do: {[:ui_tab, tab], "ui_tab #{inspect(tab)} #{problem}"}

    warnings =
      for %AshSDUI.Resource.UiField{name: name, warning: warning} <- entities,
          warning,
          is_nil(Ash.Resource.Info.field(resource, warning)),
          do:
            {[:ui_field, name],
             "ui_field #{inspect(name)} warning: names unknown field #{inspect(warning)}"}

    section_fields ++ tabs ++ warnings
  end

  defp tab_problems(tab, resource, sections) do
    unknown_sections =
      for section <- tab.sections,
          section not in sections,
          do: "names section #{inspect(section)}, which is not declared"

    related =
      if tab.related && is_nil(Ash.Resource.Info.relationship(resource, tab.related)),
        do: [
          "lists #{inspect(tab.related)}, which is not a relationship of #{inspect(Target.name(resource))}"
        ],
        else: []

    unknown_sections ++ related
  end

  defp layout_result([], _dsl_state), do: :ok

  defp layout_result(problems, dsl_state) do
    {:error,
     Enum.map(problems, fn {path, message} ->
       Spark.Error.DslError.exception(
         path: [:sdui | path],
         module: Spark.Dsl.Verifier.get_persisted(dsl_state, :module),
         message: message
       )
     end)}
  end

  defp unknown(dsl_state, resource) do
    arguments =
      resource
      |> Ash.Resource.Info.actions()
      |> Enum.flat_map(fn action -> Enum.map(action.arguments, & &1.name) end)
      |> MapSet.new()

    # A report row is a map the action returns (FR-DS-50): its line fields need not be the resource's.
    report_columns =
      for %AshSDUI.Resource.View{report: [_ | _], lines: lines} <- entities(dsl_state),
          name <- List.flatten(lines || []),
          into: MapSet.new(),
          do: name

    for %AshSDUI.Resource.UiField{name: name} <- entities(dsl_state),
        is_nil(Ash.Resource.Info.field(resource, name)),
        not MapSet.member?(arguments, name),
        not MapSet.member?(report_columns, name),
        uniq: true,
        do: name
  end

  defp entities(dsl_state), do: Spark.Dsl.Extension.get_entities(dsl_state, [:sdui]) || []

  defp result([], _dsl_state, _resource), do: :ok

  defp result(names, dsl_state, resource) do
    {:error,
     Enum.map(names, fn name ->
       Spark.Error.DslError.exception(
         path: [:sdui, :ui_field, name],
         module: Spark.Dsl.Verifier.get_persisted(dsl_state, :module),
         message:
           "ui_field #{inspect(name)} is not an attribute, calculation, aggregate or " <>
             "relationship of #{inspect(Target.name(resource))}, nor an argument of its actions"
       )
     end)}
  end
end
