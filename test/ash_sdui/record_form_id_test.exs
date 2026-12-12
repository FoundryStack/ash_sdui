defmodule AshSDUI.RecordFormIdTest do
  @moduledoc """
  The generated `<form>` had no `id`, so LiveView could not perform form
  recovery after a disconnect and hosts embedding the form could not target it
  from tests. The attribute is optional and omitted when not supplied.
  """
  use ExUnit.Case, async: true

  import Phoenix.LiveViewTest

  alias AshSDUI.Components.RecordForm

  defp base_assigns(extra \\ %{}) do
    Map.merge(
      %{form: Phoenix.Component.to_form(%{}, as: :record), ui: nil, action: :update, fields: []},
      extra
    )
  end

  test "renders the supplied id on the form element" do
    html = render_component(&RecordForm.render/1, base_assigns(%{id: "automation-form"}))

    assert html =~ ~s(<form id="automation-form")
  end

  test "omits the attribute when no id is given" do
    html = render_component(&RecordForm.render/1, base_assigns())

    refute html =~ "id="
    assert html =~ "<form"
  end
end
