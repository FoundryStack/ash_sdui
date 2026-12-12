defmodule SduiDemo.Sales.Manager do
  @moduledoc "Demo actor for the sales order screen."

  defstruct [:id, :name, can_edit_prices: false]

  @managers %{
    "ivanov" => %{id: "ivanov", name: "Ivanov", can_edit_prices: true},
    "petrov" => %{id: "petrov", name: "Petrov", can_edit_prices: false}
  }

  def get(key), do: struct(__MODULE__, Map.get(@managers, key || "ivanov", @managers["ivanov"]))
end
