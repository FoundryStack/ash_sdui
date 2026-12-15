defmodule AshSDUI.Resource.Verifiers.VerifyIntentPolicies do
  @moduledoc """
  Every `ui_intent` with an `{:ash_action, action}` target (or none, naming an action) and every
  `ui_bulk_action` runs an action some policy may apply to (`AshSDUI.Policies`). On a resource
  with `Ash.Policy.Authorizer` such a button would always be forbidden; on one without it,
  `config :ash_sdui, require_policies: true` makes it an error too.
  """
  use Spark.Dsl.Verifier

  alias AshSDUI.Policies
  alias AshSDUI.Resource.Verifiers.Target

  @impl true
  def verify(dsl_state) do
    case Target.resource(dsl_state) do
      nil -> :ok
      resource -> dsl_state |> problems(resource) |> result()
    end
  end

  defp problems(dsl_state, resource) do
    module = Spark.Dsl.Verifier.get_persisted(dsl_state, :module)

    for {name, path} <- actions(dsl_state),
        Ash.Resource.Info.action(resource, name),
        message = Policies.problem(resource, name),
        uniq: true do
      Spark.Error.DslError.exception(
        path: path,
        module: module,
        message: "#{message} (#{inspect(Target.name(resource))})"
      )
    end
  end

  defp actions(dsl_state) do
    (Spark.Dsl.Extension.get_entities(dsl_state, [:sdui]) || [])
    |> Enum.flat_map(fn
      %AshSDUI.Resource.UiIntent{name: name, target: {:ash_action, action}}
      when is_atom(action) ->
        [{action, [:sdui, :ui_intent, name]}]

      %AshSDUI.Resource.UiIntent{name: name, target: nil} when is_atom(name) ->
        [{name, [:sdui, :ui_intent, name]}]

      %AshSDUI.Resource.UiBulkAction{name: name, action: action} ->
        [{action, [:sdui, :ui_bulk_action, name]}]

      _other ->
        []
    end)
  end

  defp result([]), do: :ok
  defp result(errors), do: {:error, errors}
end
