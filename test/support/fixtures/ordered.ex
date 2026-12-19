defmodule AshSDUI.TestFixtures.OrderedDomain do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(AshSDUI.TestFixtures.OrderedStage)
  end
end

defmodule AshSDUI.TestFixtures.OrderedStage do
  @moduledoc false
  # FR-DS-44: a catalog whose rows the list reorders through the generic `reorder` action; the
  # `final` row keeps its place. Only an actor may reorder.
  use Ash.Resource,
    domain: AshSDUI.TestFixtures.OrderedDomain,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer],
    extensions: [AshSDUI.Resource],
    primary_read_warning?: false

  require Ash.Query

  sdui do
    view(:index, reorder: [action: :reorder, fixed: :final])
    ui_field(:name)
  end

  ets do
    private?(true)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:name, :string, public?: true)
    attribute(:position, :integer, public?: true)
    attribute(:final, :boolean, default: false, public?: true)
  end

  actions do
    defaults(create: [:name, :position, :final])

    read :read do
      primary?(true)
      prepare(build(sort: [position: :asc]))
    end

    update :place do
      require_atomic?(false)
      argument(:order, {:array, :uuid}, allow_nil?: false)

      change(fn changeset, _context ->
        order = Ash.Changeset.get_argument(changeset, :order)
        index = Enum.find_index(order, &(&1 == changeset.data.id))
        Ash.Changeset.force_change_attribute(changeset, :position, index)
      end)
    end

    action :reorder do
      argument(:ids, {:array, :uuid}, allow_nil?: false)

      run(fn input, context ->
        ids = input.arguments.ids

        __MODULE__
        |> Ash.Query.filter(id in ^ids)
        |> Ash.read!(authorize?: false)
        |> Ash.bulk_update!(:place, %{order: ids},
          strategy: :stream,
          actor: context.actor,
          authorize?: false
        )

        :ok
      end)
    end
  end

  policies do
    policy action(:reorder) do
      authorize_if(actor_present())
    end

    policy action_type([:read, :create, :update]) do
      authorize_if(always())
    end
  end
end
