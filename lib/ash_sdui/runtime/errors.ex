defmodule AshSDUI.Runtime.Errors do
  @moduledoc false

  require Logger

  alias AshSDUI.I18n

  @spec message(term) :: String.t()
  def message(reason) do
    case kind(reason) do
      :forbidden -> I18n.t("You are not allowed to do that.")
      :not_found -> I18n.t("The record was not found.")
      :other -> I18n.t("Something went wrong. Please try again.")
    end
  end

  @spec forbidden?(term) :: boolean
  def forbidden?(reason), do: kind(reason) == :forbidden

  @spec log(String.t(), term) :: :ok
  def log(label, reason), do: Logger.warning("#{label}: #{inspect(reason)}")

  defp kind({name, reason}) when is_atom(name), do: kind(reason)
  defp kind(%Ash.Error.Forbidden{}), do: :forbidden
  defp kind(%{class: :forbidden}), do: :forbidden
  defp kind(%Ash.Error.Query.NotFound{}), do: :not_found

  defp kind(%{errors: errors}) when is_list(errors) and errors != [] do
    kinds = Enum.map(errors, &kind/1)

    cond do
      :forbidden in kinds -> :forbidden
      :not_found in kinds -> :not_found
      true -> :other
    end
  end

  defp kind(_reason), do: :other
end
