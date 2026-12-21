defmodule AshSDUIDaisyUI.Semantic.FieldInput do
  @moduledoc """
  Kit input for one `ui_field`: the field's `widget` picks a daisyUI input
  (`:textarea`, `:checkbox`, `:toggle`, `:email`, `:datetime`, `:number`,
  `:select`, `:multiselect`, default text). A `field_component` on the field
  renders instead, with the same contract as `AshSDUI.Components.FieldInput`.
  """

  use Phoenix.Component

  alias AshSDUIDaisyUI.Components.DataInput

  def render(assigns) do
    field = assigns.field
    input = assigns.form[field.name]

    assigns =
      assigns
      |> Map.put_new(:__changed__, nil)
      |> assign(
        input: input,
        widget: Map.get(field, :widget),
        options: Map.get(field, :options, []),
        prompt: Map.get(field, :prompt),
        class: Map.get(assigns, :class)
      )

    ~H"""
    <%= cond do %>
      <% Map.get(@field, :field_component) -> %>
        {@field.field_component.render(%{
          form: @form,
          field: @field,
          input: @input,
          class: @class,
          value: @input.value,
          errors: @input.errors,
          __changed__: nil
        })}
      <% @widget == :textarea -> %>
        <DataInput.textarea field={@input} class={["w-full h-48", @class]} phx-debounce="300" />
      <% @widget == :checkbox -> %>
        <DataInput.checkbox field={@input} class={@class} />
      <% @widget == :toggle -> %>
        <DataInput.toggle field={@input} class={@class} />
      <% @widget == :select -> %>
        <DataInput.select field={@input} options={@options} prompt={@prompt} class={["w-full", @class]} />
      <% @widget == :multiselect -> %>
        <DataInput.select
          field={@input}
          options={@options}
          value={@input.value |> List.wrap() |> Enum.reject(&(&1 in [nil, ""]))}
          multiple
          class={["w-full min-h-40", @class]}
        />
      <% true -> %>
        <DataInput.input field={@input} type={input_type(@widget)} class={["w-full", @class]} phx-debounce="300" />
    <% end %>
    """
  end

  defp input_type(:email), do: "email"
  defp input_type(:datetime), do: "datetime-local"
  defp input_type(:number), do: "number"
  defp input_type(:password), do: "password"
  defp input_type(_widget), do: "text"
end
