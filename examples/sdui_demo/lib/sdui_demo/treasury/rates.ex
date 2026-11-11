defmodule SduiDemo.Treasury.Rates do
  @moduledoc "Fixed demo exchange rates, in roubles per unit."

  @roubles %{"RUB" => 1, "USD" => 90}

  def rate(from, to, _column, _env) do
    case @roubles do
      %{^from => from_rate, ^to => to_rate} -> Decimal.div(from_rate, to_rate)
      _ -> nil
    end
  end
end
