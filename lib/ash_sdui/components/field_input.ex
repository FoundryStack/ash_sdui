defmodule AshSDUI.Components.FieldInput do
  @moduledoc """
  DaisyUI-backed input renderer for metadata-driven AshSDUI forms.
  """

  use Phoenix.Component

  attr(:form, :any, required: true)
  attr(:field, :map, required: true)
  attr(:class, :string, default: nil)
  attr(:input_attrs, :list, default: [])

  def render(assigns) do
    field = assigns.field
    value = Phoenix.HTML.Form.input_value(assigns.form, field.name)
    errors = assigns.form[field.name].errors

    assigns =
      assigns
      |> assign(:value, value)
      |> assign(:errors, errors)
      |> assign(:input, assigns.form[field.name])

    ~H"""
    <%= if Map.get(@field, :field_component) do %>
      {@field.field_component.render(%{
        form: @form,
        field: @field,
        value: @value,
        errors: @errors,
        # `input` is the `%Phoenix.HTML.FormField{}` already resolved above, and
        # `class` is whatever the caller styled this field with. Passing both
        # saves every custom widget from re-deriving `form[field.name]` and
        # lets it participate in field-level styling.
        input: @input,
        class: @class,
        __changed__: nil
      })}
    <% else %>
      <.default_input
        input={@input}
        field={@field}
        value={@value}
        errors={@errors}
        class={@class}
        input_attrs={@input_attrs}
      />
    <% end %>
    """
  end

  attr(:input, :any, required: true)
  attr(:field, :map, required: true)
  attr(:value, :any, default: nil)
  attr(:errors, :list, default: [])
  attr(:class, :string, default: nil)
  attr(:input_attrs, :list, default: [])

  def default_input(%{field: %{input_source: :display}} = assigns) do
    assigns =
      assigns
      |> assign(:value, display_value(assigns.value, Map.get(assigns.field, :options, [])))
      |> assign_readonly()

    ~H"""
    <input
      type="text"
      id={@input.id}
      value={@value}
      readonly
      title={@reason}
      data-display={@field.name}
      class={["input input-bordered w-full", @class]}
    />
    """
  end

  def default_input(%{field: %{widget: :textarea}} = assigns) do
    assigns = assign_readonly(assigns)

    ~H"""
    <textarea
      name={@input.name}
      readonly={@readonly?}
      title={@reason}
      class={["textarea textarea-bordered w-full h-48", @errors != [] && "textarea-error", @class]}
      phx-debounce="300"
    ><%= @value %></textarea>
    """
  end

  def default_input(%{field: %{widget: :checkbox}} = assigns) do
    checked? = assigns.value in [true, "true", "on", 1, "1"]
    assigns = assigns |> assign(:checked?, checked?) |> assign_readonly()

    ~H"""
    <input type="hidden" name={@input.name} value={to_string(@readonly? && @checked?)} />
    <input
      type="checkbox"
      name={@input.name}
      value="true"
      checked={@checked?}
      disabled={@readonly?}
      title={@reason}
      class={["checkbox", @errors != [] && "checkbox-error", @class]}
    />
    """
  end

  def default_input(%{field: %{widget: :email}} = assigns), do: text_input(assigns, "email")

  def default_input(%{field: %{widget: :number}} = assigns), do: text_input(assigns, "number")

  def default_input(%{field: %{widget: :date}} = assigns), do: text_input(assigns, "date")

  def default_input(%{field: %{widget: :datetime}} = assigns),
    do: text_input(assigns, "datetime-local")

  def default_input(%{field: %{widget: :select}} = assigns) do
    assigns =
      assigns
      |> assign(:prompt, Map.get(assigns.field, :prompt))
      |> assign(:options, Map.get(assigns.field, :options, []))
      |> assign_readonly()

    ~H"""
    <input :if={@readonly?} type="hidden" name={@input.name} value={@value} />
    <select
      name={@input.name}
      disabled={@readonly?}
      title={@reason}
      class={["select select-bordered w-full", @errors != [] && "select-error", @class]}
      {@input_attrs}
    >
      <option :if={@prompt} value="">{@prompt}</option>
      {Phoenix.HTML.Form.options_for_select(@options, @value)}
    </select>
    """
  end

  def default_input(%{field: %{widget: :multiselect}} = assigns) do
    selected =
      assigns.value
      |> List.wrap()
      |> Enum.reject(&(&1 in [nil, ""]))

    assigns =
      assigns
      |> assign(:selected, selected)
      |> assign(:options, Map.get(assigns.field, :options, []))

    ~H"""
    <select
      name={@input.name <> "[]"}
      multiple
      class={["select select-bordered w-full min-h-40", @errors != [] && "select-error", @class]}
    >
      {Phoenix.HTML.Form.options_for_select(@options, @selected)}
    </select>
    """
  end

  def default_input(assigns), do: text_input(assigns, "text")

  defp text_input(assigns, type) do
    assigns =
      assigns
      |> assign(:type, type)
      |> assign(:value, html_value(assigns.value))
      |> assign_readonly()

    ~H"""
    <input
      type={@type}
      name={@input.name}
      value={@value}
      step={@type == "number" && "any"}
      readonly={@readonly?}
      title={@reason}
      class={["input input-bordered w-full", @errors != [] && "input-error", @class]}
      phx-debounce="300"
      {@input_attrs}
    />
    """
  end

  defp display_value(value, options) do
    Enum.find_value(options, html_value(value), fn
      {label, option} -> if to_string(option) == to_string(value), do: label
      _option -> nil
    end)
  end

  defp html_value(%Decimal{} = value), do: Decimal.to_string(value, :normal)
  defp html_value(value), do: value

  defp assign_readonly(assigns) do
    assigns
    |> assign(:readonly?, Map.get(assigns.field, :readonly?) == true)
    |> assign(:reason, Map.get(assigns.field, :readonly_reason))
  end
end
