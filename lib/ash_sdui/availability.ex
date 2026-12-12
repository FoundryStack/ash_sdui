defmodule AshSDUI.Availability do
  @moduledoc """
  Whether a person may run an action, and the reason shown when not.

  Intents (`available_when`, then the actor's policies for `{:ash_action, _}`
  targets) and grid actions (the actor's policies) both answer with `t:t/0`
  and render a disabled control carrying the reason.
  """

  alias AshSDUI.I18n
  alias AshSDUI.Runtime.Errors

  @type t :: :ok | :hidden | {:disabled, String.t()}

  @doc """
  Asks the actor's policies about `subject`, as `Ash.can/3` takes it. A policy
  denial disables the action with the descriptions of the policies that apply;
  anything else, including an error, leaves the action to its run.
  """
  @spec policy(term, term, term) :: :ok | {:disabled, String.t()}
  def policy(subject, actor, tenant) do
    case Ash.can(subject, actor, tenant: tenant, return_forbidden_error?: true, maybe_is: true) do
      {:ok, false, error} -> {:disabled, reason(error)}
      {:ok, false} -> {:disabled, reason(%Ash.Error.Forbidden{})}
      _ -> :ok
    end
  rescue
    _ -> :ok
  end

  @doc "Turns an action error into text a person can read."
  @spec reason(term) :: String.t()
  def reason(%Ash.Error.Forbidden{errors: [_ | _] = errors}), do: join(errors)
  def reason(%Ash.Error.Forbidden{}), do: denied()

  def reason(%Ash.Error.Forbidden.Policy{policies: policies, facts: facts}) do
    policies
    |> Enum.filter(fn policy ->
      Enum.all?(
        List.wrap(policy.condition),
        &(Ash.Policy.Policy.fetch_fact(facts, &1) != {:ok, false})
      )
    end)
    |> Enum.map(& &1.description)
    |> Enum.reject(&is_nil/1)
    |> case do
      [] -> denied()
      descriptions -> Enum.join(descriptions, "; ")
    end
  end

  def reason(%{errors: [_ | _] = errors}), do: join(errors)

  def reason(%{message: message} = error) when is_binary(message) do
    case Map.get(error, :vars) do
      vars when is_list(vars) and vars != [] ->
        Enum.reduce(vars, message, fn {key, value}, acc ->
          String.replace(acc, "%{#{key}}", fn _ -> var(value) end)
        end)

      _ ->
        message
    end
  end

  def reason(reason) when is_binary(reason), do: reason

  def reason(reason) do
    Errors.log("AshSDUI action error", reason)
    Errors.message(reason)
  end

  defp join(errors), do: errors |> Enum.map(&reason/1) |> Enum.uniq() |> Enum.join("; ")

  defp denied, do: I18n.t("You are not allowed to do that.")

  defp var(value) when is_binary(value), do: value
  defp var(value) when is_list(value), do: Enum.map_join(value, ", ", &var/1)
  defp var(value), do: to_string(value)
end
