defmodule AshSDUI.NewModeBindingsTest do
  @moduledoc """
  `load_bindings/3` used to return `%{}` outright for `:new` views, on the
  reasoning that a create form has no record. That also dropped bindings which
  never needed one -- a sibling list or pick-list rendered empty on create and
  populated on edit, with nothing to indicate why.
  """
  use ExUnit.Case, async: true

  alias AshSDUI.LiveResource.Runtime
  alias AshSDUI.View
  alias AshSDUI.TestFixtures.NewModeBindingUI

  defp view do
    {:ok, view} =
      View.resolve(NewModeBindingUI, :new,
        context: %{assigns: %{sidebar: [%{id: 1, label: "Drafts"}]}}
      )

    view
  end

  test "record-independent bindings still load on a create form" do
    {:ok, bindings} = Runtime.load_bindings(view(), [], %{})

    assert %{sidebar: [%{label: "Drafts"}]} = bindings
  end

  test "record-dependent bindings fall back to their default" do
    {:ok, bindings} = Runtime.load_bindings(view(), [], %{})

    assert bindings.comments == []
  end
end
