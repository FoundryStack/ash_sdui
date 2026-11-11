defmodule SduiDemo.Budgeting.Budget do
  @moduledoc false
  use Ash.Resource,
    domain: SduiDemo.Budgeting,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer]

  alias SduiDemo.Budgeting.IndicatorView

  ets do
    private?(false)
  end

  attributes do
    uuid_primary_key(:id, writable?: true)
    attribute(:name, :string, allow_nil?: false, public?: true)
    attribute(:tree_id, :string, allow_nil?: false, public?: true)
    attribute(:starts_on, :date, allow_nil?: false, public?: true)
    attribute(:periods, :integer, allow_nil?: false, public?: true)
  end

  actions do
    defaults([:read, create: :*])

    action :indicator_view, :term do
      argument(:budget_id, :uuid, allow_nil?: false)
      run(fn input, context -> IndicatorView.load(input.arguments.budget_id, context) end)
    end

    action :set_indicator_cell, :term do
      argument(:budget_id, :uuid, allow_nil?: false)
      argument(:indicator_id, :uuid, allow_nil?: false)
      argument(:period, :date, allow_nil?: false)
      argument(:value, :decimal, allow_nil?: false)
      run(fn input, context -> IndicatorView.set_cell(input.arguments, context) end)
    end

    action :apply_indicator_links, :term do
      argument(:budget_id, :uuid, allow_nil?: false)
      run(fn input, context -> IndicatorView.apply_links(input.arguments.budget_id, context) end)
    end
  end

  policies do
    policy action(:apply_indicator_links) do
      description("Only finance recalculates by links")
      authorize_if(actor_attribute_equals(:role, :finance))
    end

    policy always() do
      authorize_if(always())
    end
  end
end
