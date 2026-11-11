defmodule SduiDemo.Sales.PriceRight do
  @moduledoc "Rejects a line price that differs from the list price unless the actor may edit prices."
  use Ash.Resource.Change

  alias SduiDemo.Sales.Pricing

  @impl true
  def change(changeset, _opts, %{actor: %{can_edit_prices: true}}), do: changeset

  def change(changeset, _opts, _context) do
    Ash.Changeset.before_action(changeset, fn changeset ->
      if list_price_kept?(changeset),
        do: changeset,
        else:
          Ash.Changeset.add_error(changeset,
            field: :price,
            message: "No right to change prices in documents"
          )
    end)
  end

  defp list_price_kept?(changeset) do
    price = Ash.Changeset.get_attribute(changeset, :price)

    cond do
      changeset.action_type == :update and
          not Ash.Changeset.changing_attribute?(changeset, :price) ->
        true

      is_nil(price) ->
        true

      true ->
        item_id = Ash.Changeset.get_attribute(changeset, :item_id)
        order_id = Ash.Changeset.get_attribute(changeset, :order_id)

        with {:ok, item} <- Ash.get(SduiDemo.Sales.Item, item_id),
             {:ok, order} <- Ash.get(SduiDemo.Sales.Order, order_id) do
          Decimal.equal?(price, Pricing.convert(item.list_price, order.rate))
        else
          _ -> false
        end
    end
  end
end
