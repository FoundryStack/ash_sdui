defmodule SduiDemo.Sales.OrderRules do
  @moduledoc "Form rules, paste lookup and form param transforms for the sales order screen."

  require Ash.Query

  alias SduiDemo.Sales.{Currency, Item, Pricing}

  @stages_with_terms ["in_work", "to_ship"]

  def header_warehouse_visible?(_field, %{form: form}),
    do: value(form, :warehouse_mode) != "lines"

  def line_warehouse_visible?(_field, %{parent: parent}),
    do: value(parent, :warehouse_mode) == "lines"

  def price_editable?(_field, %{context: %{actor: %{can_edit_prices: true}}}), do: true
  def price_editable?(_field, _scope), do: {false, "No right to change prices in documents"}

  def terms_required?(_field, %{form: form}), do: value(form, :stage) in @stages_with_terms

  def cancellable?(%{status: :cancelled}, _context), do: {false, "The order is already cancelled"}

  def cancellable?(%{stage: :to_ship}, _context),
    do: {false, "A shipped order cannot be cancelled"}

  def cancellable?(_order, _context), do: true

  def open_for_edit?(_field, %{form: form}) do
    if value(form, :stage) == "to_ship",
      do: {false, "Stage To ship: the order is locked"},
      else: true
  end

  def paste_line(row, parent, context) do
    sku = Map.get(row, :sku, "")

    case Ash.read_one(Ash.Query.filter(Item, sku == ^sku)) do
      {:ok, %Item{} = item} ->
        rate = Pricing.dec(AshPhoenix.Form.value(parent, :rate), 1)
        list_price = Pricing.convert(item.list_price, rate)

        price =
          case {price_editable?(:price, %{context: context}), Map.get(row, :price)} do
            {true, price} when price not in [nil, ""] -> price
            _ -> Decimal.to_string(list_price)
          end

        {:ok,
         %{
           "item_id" => item.id,
           "quantity" => Map.get(row, :quantity) || "1",
           "price" => price
         }
         |> put_header_warehouse(parent)}

      _ ->
        {:error, "sku #{sku} not found"}
    end
  end

  def transform(params, form) do
    old_rate = Pricing.dec(AshPhoenix.Form.value(form, :rate), 1)
    new_rate = new_rate(params, form, old_rate)

    params =
      params
      |> Map.put("rate", Decimal.to_string(new_rate))
      |> update_lines(fn line ->
        line
        |> fill_price(old_rate, new_rate)
        |> copy_header_warehouse(params)
      end)

    {params, not Decimal.equal?(old_rate, new_rate), new_rate}
  end

  defp new_rate(params, form, old_rate) do
    currency_id = Map.get(params, "currency_id")

    if currency_id not in [nil, ""] and
         currency_id != to_string(AshPhoenix.Form.value(form, :currency_id)) do
      case Ash.get(Currency, currency_id) do
        {:ok, currency} -> currency.rate
        _ -> old_rate
      end
    else
      Pricing.dec(Map.get(params, "rate"), 1) |> nonzero(old_rate)
    end
  end

  defp nonzero(rate, fallback), do: if(Decimal.gt?(rate, 0), do: rate, else: fallback)

  defp fill_price(line, old_rate, new_rate) do
    item = item(Map.get(line, "item_id"))
    price = Map.get(line, "price")

    cond do
      is_nil(item) ->
        line

      price in [nil, ""] ->
        Map.put(line, "price", Decimal.to_string(Pricing.convert(item.list_price, new_rate)))

      Decimal.equal?(old_rate, new_rate) ->
        line

      Decimal.equal?(Pricing.dec(price), Pricing.convert(item.list_price, old_rate)) ->
        Map.put(line, "price", Decimal.to_string(Pricing.convert(item.list_price, new_rate)))

      true ->
        Map.put(line, "price", Decimal.to_string(Pricing.rescale(price, old_rate, new_rate)))
    end
  end

  defp copy_header_warehouse(line, %{"warehouse_mode" => "lines"}), do: line

  defp copy_header_warehouse(line, %{"warehouse_id" => id}) when id not in [nil, ""],
    do: Map.put(line, "warehouse_id", id)

  defp copy_header_warehouse(line, _params), do: line

  defp put_header_warehouse(line, parent) do
    if value(parent, :warehouse_mode) != "lines" do
      case AshPhoenix.Form.value(parent, :warehouse_id) do
        nil -> line
        id -> Map.put(line, "warehouse_id", to_string(id))
      end
    else
      line
    end
  end

  defp update_lines(params, fun) do
    case Map.get(params, "lines") do
      lines when is_map(lines) ->
        Map.put(params, "lines", Map.new(lines, fn {key, line} -> {key, fun.(line)} end))

      _ ->
        params
    end
  end

  defp item(id) when id in [nil, ""], do: nil

  defp item(id) do
    case Ash.get(Item, id) do
      {:ok, item} -> item
      _ -> nil
    end
  end

  defp value(nil, _field), do: nil
  defp value(form, field), do: form |> AshPhoenix.Form.value(field) |> to_value()

  defp to_value(nil), do: nil
  defp to_value(value) when is_atom(value), do: Atom.to_string(value)
  defp to_value(value), do: to_string(value)
end
