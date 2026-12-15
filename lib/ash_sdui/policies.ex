defmodule AshSDUI.Policies do
  @moduledoc """
  Static reading of a resource's policies for screen checks: which policies may apply to an
  action. A policy may apply unless its condition is false for the action for certain
  (`action_type/1` of another type, `action/1` of another action, `never()`). A bypass does
  not count: it lets someone through, it stops no one.

  A screen button whose action no policy covers is either always forbidden (the resource uses
  `Ash.Policy.Authorizer`) or never checked (it does not). The verifier
  `AshSDUI.Resource.Verifiers.VerifyIntentPolicies` and `AshSDUI.ScreenTest` refuse the first
  always and the second when the application sets `config :ash_sdui, require_policies: true`.

  Takes a resource module or, inside a Spark verifier, its DSL state.
  """

  alias Ash.Policy.Check.{Action, ActionType, Static}

  @doc "The resource is authorized by `Ash.Policy.Authorizer`."
  @spec authorized?(module | map) :: boolean
  def authorized?(resource), do: Ash.Policy.Authorizer in Ash.Resource.Info.authorizers(resource)

  @doc "The non-bypass policies of `resource` that may apply to the action named `name`."
  @spec covering(module | map, atom) :: [Ash.Policy.Policy.t()]
  def covering(resource, name) do
    with true <- authorized?(resource),
         %{} = action <- Ash.Resource.Info.action(resource, name) do
      resource
      |> Ash.Policy.Info.policies()
      |> Enum.reject(& &1.bypass?)
      |> Enum.filter(&may_apply?(&1.condition, action))
    else
      _ -> []
    end
  end

  @doc """
  Explains why an action of a screen needs a policy, or returns `nil` when it has one.

  `nil` also when the resource has no authorizer and `require_policies` is off.
  """
  @spec problem(module | map, atom, boolean) :: String.t() | nil
  def problem(resource, name, require? \\ require_policies?()) do
    cond do
      authorized?(resource) and covering(resource, name) == [] ->
        "action #{inspect(name)} has no policy that may apply to it, so its button is " <>
          "always forbidden; add a policy for it"

      not authorized?(resource) and require? ->
        "action #{inspect(name)} runs without policies: the resource has no " <>
          "Ash.Policy.Authorizer and `config :ash_sdui, require_policies: true` is set"

      true ->
        nil
    end
  end

  @doc """
  Returns `[{intent, message}]` for every action button of a screen (derived, recipe and
  declared intents of `ui`, a resource or UI module) whose action has a `problem/3`.
  """
  @spec screen_problems(module) :: [{atom, String.t()}]
  def screen_problems(ui) do
    resource = AshSDUI.Resource.Info.for_resource(ui)

    for intent <- AshSDUI.Declaration.for_module(ui).intents,
        action when not is_nil(action) <- [intent_action(resource, intent)],
        message = problem(resource, action) do
      {intent.name, message}
    end
  end

  defp intent_action(resource, %{target: target, name: name}) do
    case target do
      {:ash_action, action} -> action
      {:screen, :new} -> action_name(resource, :create)
      {:screen, :edit} -> action_name(resource, :update)
      {:event, "delete"} -> action_name(resource, :destroy)
      nil -> if Ash.Resource.Info.action(resource, name), do: name
      _other -> nil
    end
  end

  defp action_name(resource, type) do
    case AshSDUI.Declaration.Derive.action_of_type(resource, type) do
      %{name: name} -> name
      nil -> nil
    end
  end

  @doc "`config :ash_sdui, require_policies:` (default `false`)."
  @spec require_policies?() :: boolean
  def require_policies?, do: Application.get_env(:ash_sdui, :require_policies, false) == true

  defp may_apply?(condition, action) do
    condition
    |> List.wrap()
    |> Enum.all?(fn
      {ActionType, opts} -> action.type in List.wrap(opts[:type])
      {Action, opts} -> action.name in List.wrap(opts[:action])
      {Static, opts} -> opts[:result] != false
      _other -> true
    end)
  end
end
