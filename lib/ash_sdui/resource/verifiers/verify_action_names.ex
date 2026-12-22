defmodule AshSDUI.Resource.Verifiers.VerifyActionNames do
  @moduledoc false
  use Spark.Dsl.Verifier

  def verify(dsl_state) do
    intents =
      (Spark.Dsl.Extension.get_entities(dsl_state, [:sdui]) || [])
      |> Enum.flat_map(fn
        %AshSDUI.Resource.UiIntent{target: {:ash_action, action}} when is_atom(action) ->
          [action]

        %AshSDUI.Resource.UiIntent{name: name, target: nil} when is_atom(name) ->
          [name]

        %AshSDUI.Resource.UiBulkAction{action: action} ->
          [action]

        %AshSDUI.Resource.UiTransitions{only: only, except: except} ->
          List.wrap(only) ++ except

        %AshSDUI.Resource.UiQuery{archived: archived, search_action: search} ->
          List.wrap(archived && Keyword.fetch!(archived, :read_action)) ++
            List.wrap(search_action_name(search))

        %AshSDUI.Resource.View{reorder: reorder, report: report}
        when is_list(reorder) or is_list(report) ->
          Enum.map(Enum.filter([reorder, report], &is_list/1), &Keyword.fetch!(&1, :action))

        _other ->
          []
      end)

    # In standalone mode, for_resource points to the domain resource to validate against.
    # In Ash extension mode, the DSL state being compiled is the resource.
    case AshSDUI.Resource.Verifiers.Target.resource(dsl_state) do
      nil ->
        :ok

      resource ->
        defined_action_names =
          resource |> Ash.Resource.Info.actions() |> Enum.map(& &1.name) |> MapSet.new()

        intents
        |> Enum.uniq()
        |> Enum.reject(&MapSet.member?(defined_action_names, &1))
        |> Enum.each(&raise_error(&1, AshSDUI.Resource.Verifiers.Target.name(resource)))
    end

    :ok
  end

  defp search_action_name({action, _argument}), do: action
  defp search_action_name(action), do: action

  defp raise_error(action_name, resource) do
    raise Spark.Error.DslError,
      path: [:sdui, :ui_intent],
      module: resource,
      message:
        "ui intent/action `:#{action_name}` is not defined on resource #{inspect(resource)}"
  end
end
