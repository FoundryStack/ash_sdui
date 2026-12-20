defmodule AshSDUI.TestFixtures.ReportDomain do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(AshSDUI.TestFixtures.ReportEntry)
    resource(AshSDUI.TestFixtures.ReportVault)
  end
end

defmodule AshSDUI.TestFixtures.ReportVault do
  @moduledoc false
  # FR-DS-48: a resource only an admin may read; the report tab it gates shows only to admins.
  use Ash.Resource,
    domain: AshSDUI.TestFixtures.ReportDomain,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer]

  ets do
    private?(true)
  end

  attributes do
    uuid_primary_key(:id)
  end

  actions do
    defaults([:read])
  end

  policies do
    policy action_type(:read) do
      authorize_if(actor_attribute_equals(:admin, true))
    end
  end
end

defmodule AshSDUI.TestFixtures.ReportEntry do
  @moduledoc false
  # FR-DS-46..50: a journal whose screen is a report over the generic action `journal`, not a
  # read of this resource. Each row is a plain map pairing the debit and credit side of an
  # entry; the action filters by the URL params, pages by a keyset cursor and sees the actor.
  use Ash.Resource,
    domain: AshSDUI.TestFixtures.ReportDomain,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshSDUI.Resource]

  require Ash.Query

  sdui do
    view(:journal,
      title: "Journal",
      lines: [[:seq, :debit, :amount], [:credit]],
      report: [
        action: :journal,
        tabs: [all: AshSDUI.TestFixtures.ReportEntry, vault: AshSDUI.TestFixtures.ReportVault],
        refresh_on: ["entries:{tenant}"],
        refresh_messages: [:entries_changed],
        throttle: 1000
      ]
    )

    ui_field(:branch, label: "Branch")
    ui_field(:debit, label: "Debit")
    ui_field(:credit, label: "Credit")
    ui_field(:amount, label: "Sum")
  end

  ets do
    private?(true)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:seq, :integer, public?: true)
    attribute(:branch, :string, public?: true)
    attribute(:dr, :string, public?: true)
    attribute(:cr, :string, public?: true)
    attribute(:amount, :integer, public?: true)
    attribute(:owner, :integer, public?: true)
  end

  actions do
    defaults([:read, create: [:seq, :branch, :dr, :cr, :amount, :owner]])

    action :journal, :map do
      argument(:branch, :string, constraints: [max_length: 10])
      argument(:tab, :atom, constraints: [one_of: [:all, :vault]])
      argument(:after, :string)
      argument(:limit, :integer, default: 2, public?: false)

      run(fn input, context ->
        args = input.arguments
        owner = context.actor && context.actor.id

        rows =
          __MODULE__
          |> Ash.Query.filter(owner == ^owner)
          |> then(&if args[:branch], do: Ash.Query.filter(&1, branch == ^args.branch), else: &1)
          |> then(fn query ->
            case args[:after] do
              nil -> query
              cursor -> Ash.Query.filter(query, seq > ^String.to_integer(cursor))
            end
          end)
          |> Ash.Query.sort(seq: :asc)
          |> Ash.Query.limit(args.limit + 1)
          |> Ash.read!()

        page = Enum.take(rows, args.limit)
        next = if length(rows) > args.limit, do: to_string(List.last(page).seq)

        {:ok,
         %{
           rows:
             Enum.map(page, fn entry ->
               %{
                 id: entry.id,
                 seq: entry.seq,
                 debit: entry.dr,
                 credit: entry.cr,
                 amount: entry.amount,
                 tab: args[:tab],
                 tenant: context.tenant
               }
             end),
           next: next
         }}
      end)
    end
  end
end
