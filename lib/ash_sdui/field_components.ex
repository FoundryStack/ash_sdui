defmodule AshSDUI.FieldComponents do
  @moduledoc """
  Application-wide input components by kind of field (FR-DS-41). An application maps a
  kind to a component once, instead of naming `field_component:` on every field:

      config :ash_sdui, :field_components, %{
        relationship: MyAppWeb.ReferenceField,
        {:type, Ash.Type.Decimal} => MyAppWeb.NumberField,
        {:widget, :textarea} => MyAppWeb.LongText
      }

  A field's own `field_component:` wins. Otherwise a relationship field takes the
  `:relationship` entry, then the field's `{:widget, widget}`, then its
  `{:type, type}` entry. The component receives the same assigns as a
  `field_component:`.
  """

  @doc "The component for a form `field` map, or nil for the built-in input."
  @spec for_field(map) :: module | nil
  def for_field(%{field_component: component}) when not is_nil(component), do: component

  def for_field(field) do
    case Application.get_env(:ash_sdui, :field_components, %{}) do
      map when map == %{} ->
        nil

      map ->
        keys = [
          field[:relationship] && :relationship,
          field[:widget] && {:widget, field.widget},
          field[:type] && {:type, field.type}
        ]

        Enum.find_value(keys, &(&1 && Map.get(map, &1)))
    end
  end
end
