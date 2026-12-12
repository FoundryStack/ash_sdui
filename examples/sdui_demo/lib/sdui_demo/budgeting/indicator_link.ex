defmodule SduiDemo.Budgeting.IndicatorLink do
  @moduledoc false
  use Ash.Resource, domain: SduiDemo.Budgeting, data_layer: Ash.DataLayer.Ets

  ets do
    private?(false)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:tree_id, :string, allow_nil?: false, public?: true)
    attribute(:source_id, :uuid, allow_nil?: false, public?: true)
    attribute(:target_id, :uuid, allow_nil?: false, public?: true)
    attribute(:coefficient, :decimal, allow_nil?: false, public?: true)
  end

  actions do
    defaults([:read, create: :*])
  end
end
