defmodule AshSDUI.TestFixtures.LockDomain do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    allow_unregistered?(true)
  end
end

defmodule AshSDUI.TestFixtures.LockDoc do
  @moduledoc false
  use Ash.Resource, domain: AshSDUI.TestFixtures.LockDomain, data_layer: Ash.DataLayer.Ets

  attributes do
    uuid_primary_key(:id)
    attribute(:title, :string, public?: true)
    attribute(:editor, :string, public?: true)
    attribute(:version, :integer, default: 1, allow_nil?: false, public?: true)
    update_timestamp(:updated_at)
  end

  actions do
    defaults([:read, create: [:title, :editor]])

    update :update do
      require_atomic?(false)
      accept([:title, :editor])
    end

    update :locked do
      require_atomic?(false)
      accept([:title])
      change(optimistic_lock(:version))
    end
  end
end
