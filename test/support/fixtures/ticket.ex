defmodule AshSDUI.TestFixtures.TicketDomain do
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(AshSDUI.TestFixtures.Ticket)
    resource(AshSDUI.TestFixtures.TicketItem)
  end
end

defmodule AshSDUI.TestFixtures.TicketItem do
  use Ash.Resource,
    domain: AshSDUI.TestFixtures.TicketDomain,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshSDUI.Resource]

  sdui do
    ui_field(:sku, label: "SKU", order: 1)
    ui_field(:qty, label: "Qty", widget: :number, order: 2)
    ui_field(:note, label: "Note", order: 3)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:ticket_id, :uuid, public?: true)
    attribute(:sku, :string, public?: true)
    attribute(:qty, :integer, default: 1, public?: true)
    attribute(:note, :string, public?: true)
  end

  actions do
    defaults([:read, :destroy, create: [:sku, :qty, :note], update: [:sku, :qty, :note]])
  end
end

defmodule AshSDUI.TestFixtures.Ticket do
  use Ash.Resource,
    domain: AshSDUI.TestFixtures.TicketDomain,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshSDUI.Resource]

  sdui do
    view(:edit, action: :update, title: "Ticket", optimistic_lock: :version)
    ui_field(:title, label: "Title", order: 1)
    ui_field(:status, label: "Status", form?: true, order: 2)

    ui_nested_form(:items,
      label: "Items",
      style: :line_items,
      line_items: [
        compute: {AshSDUI.TestFixtures.Ticket, :line_values},
        computed: [double: "Double"],
        totals: [:qty, :double],
        bulk: [:note],
        paste: [:sku, :qty],
        editable_when: {AshSDUI.TestFixtures.Ticket, :open?}
      ]
    )

    ui_intent(:close,
      label: "Close ticket",
      placement: :form,
      target: {:ash_action, :close},
      confirm: "Close it?",
      available_when: [status: :open],
      unavailable_reason: "Already closed"
    )

    ui_intent(:reopen,
      label: "Reopen",
      placement: :form,
      target: {:ash_action, :reopen},
      available_when: [status: :closed],
      unavailable: :hide
    )

    ui_intent(:assign,
      label: "Assign",
      placement: :form,
      target: {:ash_action, :assign}
    )

    ui_intent(:relabel,
      label: "Relabel",
      placement: :form,
      target: {:ash_action, :relabel}
    )

    ui_intent(:escalate,
      label: "Escalate",
      placement: :form,
      target: {:ash_action, :escalate}
    )

    ui_intent(:ping, label: "Ping", target: {:event, "ping"})
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:title, :string, public?: true)

    attribute(:status, :atom,
      constraints: [one_of: [:open, :closed]],
      default: :open,
      allow_nil?: false,
      public?: true
    )

    attribute(:assignee, :string, public?: true)
    attribute(:version, :integer, default: 1, allow_nil?: false, public?: true)
  end

  def line_values(row, _parent) do
    case Integer.parse(to_string(AshPhoenix.Form.value(row, :qty))) do
      {qty, _rest} -> %{double: qty * 2}
      :error -> %{}
    end
  end

  def open?(_field, %{form: form}) do
    if AshPhoenix.Form.value(form, :status) in [:closed, "closed"],
      do: {false, "The ticket is closed"},
      else: true
  end

  relationships do
    has_many :items, AshSDUI.TestFixtures.TicketItem do
      destination_attribute(:ticket_id)
      sort(sku: :asc)
    end
  end

  actions do
    defaults([:read, :destroy, create: [:title, :status]])

    update :update do
      primary?(true)
      require_atomic?(false)
      accept([:title])
      argument(:items, {:array, :map})
      change(manage_relationship(:items, type: :direct_control))
    end

    update :close do
      require_atomic?(false)
      change(set_attribute(:status, :closed))
    end

    update :reopen do
      require_atomic?(false)
      change(set_attribute(:status, :open))
    end

    update :assign do
      require_atomic?(false)
      argument(:person, :string, allow_nil?: false)
      change(set_attribute(:assignee, arg(:person)))
    end

    update :relabel do
      require_atomic?(false)
      argument(:assignee, :string, allow_nil?: false)
      argument(:status, :atom, constraints: [one_of: [:open, :closed]])
      change(set_attribute(:assignee, arg(:assignee)))
    end

    # FR-DS-43: a generic action - arguments, no `accept`, no `changes`.
    action :escalate do
      argument(:reason, :string, allow_nil?: false)

      run(fn input, _context ->
        send(self(), {:escalated, input.arguments.reason})
        :ok
      end)
    end
  end
end

defmodule AshSDUI.TestFixtures.TicketLive do
  use AshSDUI.LiveResource, ui: AshSDUI.TestFixtures.Ticket, view: :edit, form_name: "ticket"

  def open(ticket, assigns \\ %{}) do
    socket = %Phoenix.LiveView.Socket{
      assigns: Map.merge(%{__changed__: %{}, flash: %{}}, assigns)
    }

    {:ok, socket} = mount(%{"id" => ticket.id}, %{}, socket)
    {:noreply, socket} = handle_params(%{"id" => ticket.id}, "/tickets/#{ticket.id}", socket)
    socket
  end

  def event(socket, name, params) do
    {:noreply, socket} = handle_event(name, params, socket)
    socket
  end
end
