defmodule AshSDUI.TestFixtures.SearchContact do
  @moduledoc false
  # A resource whose quick search is a read action (FR-DS-55): a phone typed in any spelling
  # finds the contact, and the action orders and limits what it finds, as a ranked search does.
  use Ash.Resource,
    domain: AshSDUI.TestFixtures.SearchDomain,
    data_layer: Ash.DataLayer.Ets

  require Ash.Query

  ets do
    private?(true)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:name, :string, public?: true)
    attribute(:phone, :string, public?: true)
    attribute(:region, :string, public?: true)
  end

  actions do
    defaults([:read, create: [:name, :phone, :region]])

    read :search do
      argument(:query, :string, allow_nil?: false)

      prepare(fn query, _context ->
        text = Ash.Query.get_argument(query, :query)
        digits = String.replace(text, ~r/\D/, "") |> String.slice(-10, 10)

        query
        |> then(fn query ->
          if digits == "",
            do: Ash.Query.filter(query, contains(name, ^text)),
            else: Ash.Query.filter(query, contains(name, ^text) or contains(phone, ^digits))
        end)
        |> Ash.Query.sort(name: :desc)
        |> Ash.Query.limit(2)
      end)
    end
  end
end

defmodule AshSDUI.TestFixtures.SearchDomain do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(AshSDUI.TestFixtures.SearchContact)
  end
end
