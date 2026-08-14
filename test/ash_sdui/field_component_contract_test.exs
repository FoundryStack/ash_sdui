defmodule AshSDUI.FieldComponentContractTest do
  @moduledoc """
  Covers the seam hosts use to plug their own design system into generated
  forms: `field_component:` on a `ui_field`, and the error translator.
  """
  use ExUnit.Case, async: false

  import Phoenix.LiveViewTest

  alias AshSDUI.Components.RecordForm

  defmodule ProbeWidget do
    use Phoenix.Component

    def render(assigns) do
      ~H"""
      <div
        data-testid="probe-widget"
        data-has-input={to_string(not is_nil(@input))}
        data-input-name={@input && @input.name}
        data-class={@class}
      >
      </div>
      """
    end
  end

  defp form, do: Phoenix.Component.to_form(%{}, as: :record)

  defp field(overrides \\ %{}) do
    struct(
      AshSDUI.View.Field,
      Map.merge(
        %{name: :title, label: "Title", widget: :text_input, type: :string, order: 1},
        Map.new(overrides)
      )
    )
  end

  test "a custom field component receives the resolved FormField and class" do
    html =
      render_component(&AshSDUI.Components.FieldInput.render/1, %{
        form: form(),
        field: field(%{field_component: ProbeWidget}),
        class: "custom-class"
      })

    assert html =~ ~s(data-testid="probe-widget")
    assert html =~ ~s(data-has-input="true")
    assert html =~ ~s(data-input-name="record[title]")
    assert html =~ ~s(data-class="custom-class")
  end

  test "a custom field component is used by RecordForm" do
    html =
      render_component(&RecordForm.render/1, %{
        form: form(),
        ui: nil,
        action: :update,
        fields: [field(%{field_component: ProbeWidget})]
      })

    assert html =~ ~s(data-testid="probe-widget")
  end

  test "translate_error defaults to interpolating the message" do
    assert RecordForm.translate_error({"must be at least %{count} chars", count: 3}) ==
             "must be at least 3 chars"
  end

  test "a host can supply its own error translator" do
    errors = [{"is invalid", []}]

    form =
      Phoenix.Component.to_form(%{}, as: :record, errors: [title: List.first(errors)])

    html =
      render_component(&RecordForm.render/1, %{
        form: form,
        ui: nil,
        action: :update,
        fields: [field()],
        translate_error: fn {msg, _opts} -> "TRANSLATED:" <> msg end
      })

    assert html =~ "TRANSLATED:is invalid"
  end
end
