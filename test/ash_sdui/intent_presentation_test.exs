defmodule AshSDUI.IntentPresentationTest do
  use ExUnit.Case, async: true

  alias AshSDUI.Intent

  defp presentation(attrs) do
    %{name: :approve, label: "Approve", target: {:refresh, :view}}
    |> Map.merge(attrs)
    |> Intent.presentation(nil, %{bindings: %{}, state: %AshSDUI.View.State{}})
  end

  test "boolean enabled_when is taken literally" do
    assert presentation(%{enabled_when: true}).enabled?
    refute presentation(%{enabled_when: false}).enabled?
  end

  test "boolean loading_when is taken literally" do
    assert presentation(%{loading_when: true}).loading?
    refute presentation(%{loading_when: false}).loading?
  end
end
