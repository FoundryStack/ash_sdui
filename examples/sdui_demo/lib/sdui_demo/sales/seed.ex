defmodule SduiDemo.Sales.Seed do
  @moduledoc "Sample warehouses, currencies, items and one sales order."

  alias SduiDemo.Sales.{Currency, Item, Order, OrderLine, PaymentPlanRow, Warehouse}

  def seed! do
    Enum.each([PaymentPlanRow, OrderLine, Order, Item, Currency, Warehouse], fn resource ->
      resource |> Ash.read!() |> Enum.each(&Ash.destroy!(&1, authorize?: false))
    end)

    main = create!(Warehouse, %{name: "Main"})
    north = create!(Warehouse, %{name: "North"})
    rub = create!(Currency, %{name: "RUB", rate: Decimal.new(1)})
    usd = create!(Currency, %{name: "USD", rate: Decimal.new("92.0000")})

    chair =
      create!(Item, %{sku: "K-100", name: "Chair", list_price: Decimal.new(1000), stock: 12})

    desk = create!(Item, %{sku: "K-200", name: "Desk", list_price: Decimal.new(4600), stock: 3})

    order =
      create!(Order, %{
        number: "SO-0001",
        customer: "Acme",
        currency_id: rub.id,
        rate: Decimal.new(1),
        warehouse_mode: :header,
        warehouse_id: main.id
      })

    order =
      order
      |> Ash.Changeset.for_update(
        :update,
        %{
          lines: [
            %{
              item_id: chair.id,
              warehouse_id: main.id,
              quantity: 3,
              price: 1000,
              discount: 5,
              vat_rate: 22
            }
          ]
        },
        actor: SduiDemo.Sales.Manager.get("ivanov")
      )
      |> Ash.update!()

    %{
      order: order,
      warehouses: %{main: main, north: north},
      currencies: %{rub: rub, usd: usd},
      items: %{chair: chair, desk: desk}
    }
  end

  defp create!(resource, attrs) do
    resource
    |> Ash.Changeset.for_create(:create, attrs)
    |> Ash.create!()
  end
end
