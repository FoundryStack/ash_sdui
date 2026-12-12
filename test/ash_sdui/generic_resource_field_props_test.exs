defmodule AshSDUI.GenericResourceFieldPropsTest do
  @moduledoc """
  `GenericResource` used to project each `%View.Field{}` through a `field_props/1`
  whitelist before putting it in `static_props`. That silently dropped every key
  the whitelist did not mention -- notably `field_component`, select `options`,
  and the relationship metadata -- so the tree path rendered differently from the
  default path, which passes the full structs through.

  It also stringified `type` via `inspect/1`, so `RecordList.datetime_filter?/1`
  (which tests `type in [:utc_datetime, :date, Ash.Type.UtcDatetime]`) could
  never match and datetime columns silently degraded to text filters.
  """
  use ExUnit.Case, async: true

  alias AshSDUI.Recipes.GenericResource

  defmodule CustomWidget do
    use Phoenix.Component

    def render(assigns) do
      ~H"""
      <div data-testid="custom-widget"></div>
      """
    end
  end

  defp field(overrides) do
    struct(
      AshSDUI.View.Field,
      Map.merge(
        %{name: :title, label: "Title", widget: :text_input, type: :string, order: 1},
        Map.new(overrides)
      )
    )
  end

  defp view(fields) do
    %AshSDUI.View{
      resource: __MODULE__,
      ui: nil,
      action: :read,
      mode: :index,
      name: :index,
      fields: fields,
      intents: [],
      nested_forms: [],
      assigns: %{},
      state: nil,
      context: %AshSDUI.Context{}
    }
  end

  defp content_fields(view) do
    view
    |> GenericResource.to_layout([])
    |> flatten()
    |> Enum.find_value(fn node -> node.static_props[:fields] end)
  end

  defp flatten(node), do: [node | Enum.flat_map(node.children || [], &flatten/1)]

  test "preserves field_component so custom widgets survive the tree path" do
    fields = content_fields(view([field(field_component: CustomWidget)]))
    assert [%{field_component: CustomWidget}] = fields
  end

  test "preserves select options, prompt and multiple?" do
    fields =
      content_fields(
        view([
          field(
            widget: :select,
            options: [{"A", :a}, {"B", :b}],
            prompt: "Pick one",
            multiple?: true
          )
        ])
      )

    assert [%{options: [{"A", :a}, {"B", :b}], prompt: "Pick one", multiple?: true}] = fields
  end

  test "preserves relationship metadata" do
    fields =
      content_fields(
        view([
          field(
            relationship: :author,
            relationship_type: :belongs_to,
            option_label: :name,
            option_value: :id,
            read_action: :read
          )
        ])
      )

    assert [
             %{
               relationship: :author,
               relationship_type: :belongs_to,
               option_label: :name,
               option_value: :id,
               read_action: :read
             }
           ] = fields
  end

  test "keeps type as an atom so datetime filters are detected" do
    fields = content_fields(view([field(type: :utc_datetime)]))

    assert [%{type: :utc_datetime}] = fields
    refute match?([%{type: ":utc_datetime"}], fields)
  end
end
