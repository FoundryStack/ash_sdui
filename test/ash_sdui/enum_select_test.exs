defmodule AshSDUI.EnumSelectTest do
  @moduledoc """
  `:select`/`:multiselect` widgets are not exclusively relationship pickers.
  An attribute constrained to a fixed set of values is selectable too, and its
  options are derivable, so hosts should not have to restate them.
  """
  use ExUnit.Case, async: true

  alias AshSDUI.Form
  alias AshSDUI.TestFixtures.EnumSelectResource

  # Hydrate one field at a time: `:owner_name` is deliberately unconstrained and
  # raises, which would otherwise mask the other fields' results.
  defp hydrated_field(name) do
    fields =
      EnumSelectResource
      |> Form.fields(:create)
      |> Enum.filter(&(&1.name == name))

    EnumSelectResource
    |> Form.hydrate(:create, fields)
    |> List.first()
  end

  test "derives options from one_of constraints" do
    assert hydrated_field(:trigger).options == [
             {"Task created", :task_created},
             {"Status changed", :status_changed}
           ]
  end

  test "derives options from an Ash.Type.Enum attribute" do
    assert hydrated_field(:visibility).options == [
             {"Public", :public},
             {"Private", :private},
             {"Link only", :link_only}
           ]
  end

  test "derives options for an array attribute rendered as a multiselect" do
    assert hydrated_field(:tags).options == [{"Urgent", :urgent}, {"Backlog", :backlog}]
  end

  test "a select over an unconstrained attribute still raises" do
    message = ~r/must resolve to a relationship, an Ash.Type.Enum attribute/

    assert_raise ArgumentError, message, fn ->
      hydrated_field(:owner_name)
    end
  end
end
