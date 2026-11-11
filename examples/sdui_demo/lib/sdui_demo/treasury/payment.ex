defmodule SduiDemo.Treasury.Payment do
  @moduledoc false
  use Ash.Resource,
    domain: SduiDemo.Treasury,
    data_layer: Ash.DataLayer.Ets,
    authorizers: [Ash.Policy.Authorizer]

  alias SduiDemo.Treasury.{CashAccount, Calendar}

  ets do
    private?(false)
  end

  attributes do
    uuid_primary_key(:id, writable?: true)
    attribute(:organization, :string, allow_nil?: false, public?: true)
    attribute(:account_id, :uuid, public?: true)
    attribute(:date, :date, allow_nil?: false, public?: true)

    attribute(:direction, :atom,
      allow_nil?: false,
      public?: true,
      constraints: [one_of: [:inflow, :outflow]]
    )

    attribute(:amount, :decimal, allow_nil?: false, public?: true)
    attribute(:currency, :string, allow_nil?: false, public?: true)
    attribute(:counterparty, :string, allow_nil?: false, public?: true)

    attribute(:source, :atom,
      default: :request,
      public?: true,
      constraints: [one_of: [:order, :request, :budget]]
    )

    attribute(:author_id, :string, public?: true)
    attribute(:approver_id, :string, public?: true)

    attribute(:status, :atom,
      default: :planned,
      public?: true,
      constraints: [one_of: [:planned, :pending, :approved, :rejected]]
    )

    attribute(:comment, :string, public?: true)
  end

  actions do
    defaults([:read, create: :*])

    update :reschedule do
      accept([:date, :account_id])
      require_atomic?(false)
      change(&check_move/2)
    end

    update :approve do
      require_atomic?(false)

      validate(attribute_equals(:status, :pending),
        message: "Only a payment waiting for approval is approved"
      )

      change(set_attribute(:status, :approved))
    end

    update :reject do
      require_atomic?(false)
      argument(:comment, :string)

      validate(attribute_equals(:status, :pending),
        message: "Only a payment waiting for approval is rejected"
      )

      validate(present(:comment), message: "Give a reason for the rejection")
      change(set_attribute(:status, :rejected))
      change(set_attribute(:comment, arg(:comment)))
    end

    action :calendar, :term do
      argument(:organization, :string, allow_nil?: false)
      argument(:from, :date, allow_nil?: false)
      argument(:days, :integer, default: 7)
      run(fn input, context -> Calendar.build(input.arguments, context) end)
    end
  end

  policies do
    policy action_type(:read) do
      authorize_if(actor_attribute_equals(:role, :finance))
      authorize_if(expr(account_id in ^actor(:account_ids)))
    end

    policy action([:create, :reschedule]) do
      authorize_if(actor_present())
    end

    policy action([:approve, :reject]) do
      description("Only the assigned approver approves or rejects")
      authorize_if(expr(approver_id == ^actor(:id)))
    end

    policy action(:calendar) do
      authorize_if(actor_present())
    end
  end

  defp check_move(changeset, context) do
    payment = changeset.data
    opts = [actor: context.actor, tenant: context.tenant, authorize?: context.authorize?]
    account_id = Ash.Changeset.get_attribute(changeset, :account_id)

    cond do
      payment.source == :budget ->
        Ash.Changeset.add_error(changeset,
          field: :date,
          message: "Budget lines move only with their budget"
        )

      payment.source == :request and payment.approver_id != nil and
          payment.author_id != (context.actor && context.actor.id) ->
        Ash.Changeset.add_error(changeset,
          field: :date,
          message: "Only the author changes a request with an approval route"
        )

      account_id == nil or account_id == payment.account_id ->
        changeset

      true ->
        case Ash.get(CashAccount, account_id, opts) do
          {:ok, %{currency: currency, organization: org}}
          when currency == payment.currency and org == payment.organization ->
            changeset

          _ ->
            Ash.Changeset.add_error(changeset,
              field: :account_id,
              message:
                "Can only move to an account in #{payment.currency} of #{payment.organization}"
            )
        end
    end
  end
end
