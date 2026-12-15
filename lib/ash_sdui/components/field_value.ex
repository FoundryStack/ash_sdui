defmodule AshSDUI.Components.FieldValue do
  @moduledoc """
  Small display formatter for generated resource detail and collection views.
  """

  use Phoenix.Component
  alias AshSDUI.I18n

  attr(:subject, :any, default: nil)
  attr(:field, :map, required: true)
  attr(:bindings, :map, default: %{})

  def render(assigns) do
    record = subject_for_field(assigns.subject, assigns.field, assigns.bindings)
    value = value(record, assigns.field.name)
    display = host_format(value, assigns.field, record) || format_value(value, assigns.field)
    assigns = assign(assigns, :display_value, display)

    ~H"""
    <%= if Map.get(@field, :badge?, false) do %>
      <span class="badge badge-outline">{@display_value}</span>
    <% else %>
      <span>{@display_value}</span>
    <% end %>
    """
  end

  # FR-DS-42: `config :ash_sdui, :formatter, Mod` formats every present value first;
  # `Mod.format(value, hint, %{field: field, record: record})` returns iodata, or
  # `:default` for the built-in display. `hint` is the field's `format:` (or nil).
  defp host_format(value, field, record) do
    with module when not is_nil(module) <- Application.get_env(:ash_sdui, :formatter),
         false <- blank?(value),
         formatted when formatted != :default <-
           module.format(value, Map.get(field, :format), %{field: field, record: record}) do
      formatted
    else
      _other -> nil
    end
  end

  defp blank?(value),
    do:
      value in [nil, "", [], %{}] or is_struct(value, Ash.NotLoaded) or
        is_struct(value, Ash.ForbiddenField)

  defp subject_for_field(_subject, %{binding: binding}, bindings)
       when is_atom(binding) and not is_nil(binding) do
    Map.get(bindings, binding)
  end

  defp subject_for_field(subject, _field, _bindings), do: subject
  defp value(nil, _name), do: nil
  defp value(subject, name) when is_map(subject), do: Map.get(subject, name)
  defp value(_subject, _name), do: nil

  defp format_value(nil, field), do: Map.get(field, :empty_state) || "-"
  defp format_value(%Ash.NotLoaded{}, field), do: Map.get(field, :empty_state) || "-"
  defp format_value(%Ash.ForbiddenField{}, _field), do: I18n.t("Hidden")
  defp format_value("", field), do: Map.get(field, :empty_state) || "-"

  defp format_value(%DateTime{} = value, %{format: :relative_datetime}),
    do: Calendar.strftime(value, "%Y-%m-%d %H:%M")

  defp format_value(value, field) when value == %{} or value == [],
    do: Map.get(field, :empty_state) || "-"

  # Maps and arrays (`:map`, `{:array, _}` attributes) render their entries.
  defp format_value(value, _field) when is_map(value) and not is_struct(value),
    do: Enum.map_join(value, ", ", fn {key, item} -> "#{key}: #{scalar(item)}" end)

  defp format_value(value, _field) when is_list(value), do: Enum.map_join(value, ", ", &scalar/1)

  defp format_value(value, _field), do: scalar(value)

  defp scalar(value) do
    if String.Chars.impl_for(value), do: to_string(value), else: inspect(value)
  end
end
