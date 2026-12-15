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
      nil -> :ok
      resource -> dsl_state |> unknown(resource) |> result(dsl_state, resource)
    end
  end

  defp unknown(dsl_state, resource) do
    arguments =
      resource
      |> Ash.Resource.Info.actions()
      |> Enum.flat_map(fn action -> Enum.map(action.arguments, & &1.name) end)
      |> MapSet.new()

    for %AshSDUI.Resource.UiField{name: name} <- entities(dsl_state),
        is_nil(Ash.Resource.Info.field(resource, name)),
        not MapSet.member?(arguments, name),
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
