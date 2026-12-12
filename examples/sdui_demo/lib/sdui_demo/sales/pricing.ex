defmodule SduiDemo.Sales.Pricing do
  @moduledoc "Line amounts for sales documents, rounded half away from zero to cents."

  def line(quantity, price, discount, vat_rate, prices_include_vat?) do
    gross = Decimal.mult(dec(quantity), dec(price))
    discount_amount = round2(Decimal.div(Decimal.mult(gross, dec(discount)), 100))
    amount = round2(Decimal.sub(gross, discount_amount))
    rate = dec(vat_rate)

    vat =
      if prices_include_vat?,
        do: round2(Decimal.div(Decimal.mult(amount, rate), Decimal.add(100, rate))),
        else: round2(Decimal.div(Decimal.mult(amount, rate), 100))

    total = if prices_include_vat?, do: amount, else: Decimal.add(amount, vat)
    %{discount_amount: discount_amount, amount: amount, vat: vat, total: total}
  end

  def line_amounts(row, parent) do
    value = &AshPhoenix.Form.value/2

    line(
      value.(row, :quantity),
      value.(row, :price),
      value.(row, :discount),
      value.(row, :vat_rate),
      value.(parent, :prices_include_vat) in [true, "true"]
    )
  end

  def convert(base_price, rate), do: round2(Decimal.div(dec(base_price), dec(rate, 1)))

  def rescale(price, old_rate, new_rate),
    do: round2(Decimal.div(Decimal.mult(dec(price), dec(old_rate, 1)), dec(new_rate, 1)))

  def dec(value, default \\ 0)
  def dec(%Decimal{} = value, _default), do: value
  def dec(value, _default) when is_integer(value), do: Decimal.new(value)

  def dec(value, default) when is_binary(value) do
    case Decimal.parse(String.trim(value)) do
      {decimal, ""} -> decimal
      _ -> Decimal.new(default)
    end
  end

  def dec(_value, default), do: Decimal.new(default)

  defp round2(value), do: Decimal.round(value, 2, :half_up)
end
