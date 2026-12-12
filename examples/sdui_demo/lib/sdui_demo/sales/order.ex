defmodule SduiDemo.Sales.Order do
  use Ash.Resource,
    domain: SduiDemo.Sales,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshSDUI.Resource]

  alias Ash.Error.Changes.InvalidChanges
  alias SduiDemo.Sales.OrderRules

  ets do
    private?(false)
  end

  sdui do
    view(:edit,
      action: :update,
      title: "Sales order",
      optimistic_lock: [version: :version, by: :updated_by, at: :updated_at]
    )

    ui_field(:number, label: "Number", form?: true, order: 1)
    ui_field(:stage, label: "Stage", widget: :select, form?: true, order: 2)
    ui_field(:customer, label: "Customer", editable_when: {OrderRules, :open_for_edit?}, order: 3)

    ui_field(:project,
      label: "Project",
      editable_when: {OrderRules, :open_for_edit?},
      required_when: {OrderRules, :terms_required?},
      order: 4
    )

    ui_field(:ship_date,
      label: "Shipment date",
      widget: :date,
      editable_when: {OrderRules, :open_for_edit?},
      required_when: {OrderRules, :terms_required?},
      order: 5
    )

    ui_field(:currency_id,
      label: "Currency",
      widget: :select,
      option_label: :name,
      editable_when: {OrderRules, :open_for_edit?},
      order: 6
    )

    ui_field(:rate,
      label: "Rate",
      widget: :number,
      editable_when: {OrderRules, :open_for_edit?},
      order: 7
    )

    ui_field(:prices_include_vat,
      label: "Prices include VAT",
      widget: :checkbox,
      editable_when: {OrderRules, :open_for_edit?},
      order: 8
    )

    ui_field(:warehouse_mode,
      label: "Warehouse",
      widget: :select,
      editable_when: {OrderRules, :open_for_edit?},
      order: 9
    )

    ui_field(:warehouse_id,
      label: "Header warehouse",
      widget: :select,
      option_label: :name,
      visible_when: {OrderRules, :header_warehouse_visible?},
      editable_when: {OrderRules, :open_for_edit?},
      order: 10
    )

    ui_nested_form(:lines,
      label: "Lines",
      style: :line_items,
      order: 1,
      line_items: [
        compute: {SduiDemo.Sales.Pricing, :line_amounts},
        computed: [amount: "Amount", vat: "VAT", total: "Total"],
        totals: [:quantity, :amount, :vat, :total],
        bulk: [:warehouse_id, :discount, :price],
        paste: [:sku, :quantity, :price],
        paste_lookup: {OrderRules, :paste_line},
        editable_when: {OrderRules, :open_for_edit?},
        hook: "AshSDUILineItemsKeys"
      ]
    )

    ui_nested_form(:payment_plan,
      label: "Payment plan",
      style: :line_items,
      order: 2,
      line_items: [totals: [:amount], editable_when: {OrderRules, :open_for_edit?}]
    )

    ui_intent(:advance_stage,
      label: "Advance stage",
      style: :primary,
      placement: :form,
      target: {:ash_action, :advance_stage},
      available_when: [stage: [:request, :in_work]],
      unavailable_reason: "The order is already at stage To ship"
    )

    ui_intent(:confirm,
      label: "Confirm order",
      placement: :form,
      confirm: "Confirm the order for the customer?",
      target: {:ash_action, :confirm},
      available_when: [status: :draft],
      unavailable: :hide
    )

    ui_intent(:cancel,
      label: "Cancel order",
      style: :destructive,
      placement: :form,
      confirm: "Cancel the order? Reserved stock is released.",
      target: {:ash_action, :cancel},
      available_when: {OrderRules, :cancellable?}
    )
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:number, :string, public?: true)

    attribute(:stage, :atom,
      constraints: [one_of: [:request, :in_work, :to_ship]],
      default: :request,
      allow_nil?: false,
      public?: true
    )

    attribute(:status, :atom,
      constraints: [one_of: [:draft, :confirmed, :cancelled]],
      default: :draft,
      allow_nil?: false,
      public?: true
    )

    attribute(:customer, :string, public?: true)
    attribute(:project, :string, public?: true)
    attribute(:ship_date, :date, public?: true)
    attribute(:currency_id, :uuid, public?: true)
    attribute(:rate, :decimal, default: Decimal.new(1), public?: true)
    attribute(:prices_include_vat, :boolean, default: true, public?: true)

    attribute(:warehouse_mode, :atom,
      constraints: [one_of: [:header, :lines]],
      default: :header,
      allow_nil?: false,
      public?: true
    )

    attribute(:warehouse_id, :uuid, public?: true)
    attribute(:cancel_reason, :string, public?: true)
    attribute(:version, :integer, default: 1, allow_nil?: false, public?: true)
    attribute(:updated_by, :string, public?: true)
    update_timestamp(:updated_at)
  end

  relationships do
    belongs_to :currency, SduiDemo.Sales.Currency do
      source_attribute(:currency_id)
      define_attribute?(false)
    end

    belongs_to :warehouse, SduiDemo.Sales.Warehouse do
      source_attribute(:warehouse_id)
      define_attribute?(false)
    end

    has_many(:lines, SduiDemo.Sales.OrderLine, destination_attribute: :order_id)
    has_many(:payment_plan, SduiDemo.Sales.PaymentPlanRow, destination_attribute: :order_id)
  end

  changes do
    change(optimistic_lock(:version), on: [:update])
    change(set_attribute(:updated_by, actor(:name)), on: [:update])
  end

  actions do
    defaults([:read, :destroy])

    create :create do
      primary?(true)

      accept([
        :number,
        :customer,
        :project,
        :ship_date,
        :currency_id,
        :rate,
        :prices_include_vat,
        :warehouse_mode,
        :warehouse_id
      ])
    end

    update :update do
      primary?(true)
      require_atomic?(false)

      accept([
        :customer,
        :project,
        :ship_date,
        :currency_id,
        :rate,
        :prices_include_vat,
        :warehouse_mode,
        :warehouse_id
      ])

      argument(:lines, {:array, :map})
      argument(:payment_plan, {:array, :map})

      change(manage_relationship(:lines, type: :direct_control))
      change(manage_relationship(:payment_plan, type: :direct_control))
      change(&__MODULE__.reject_when_locked/2)
      change(&__MODULE__.require_terms/2)
    end

    update :advance_stage do
      require_atomic?(false)

      argument(:stage, :atom,
        constraints: [one_of: [:in_work, :to_ship]],
        allow_nil?: false
      )

      change(set_attribute(:stage, arg(:stage)))
      change(&__MODULE__.require_terms/2)
    end

    update :confirm do
      require_atomic?(false)
      change(set_attribute(:status, :confirmed))
    end

    update :cancel do
      require_atomic?(false)
      argument(:reason, :string, allow_nil?: false)
      change(set_attribute(:status, :cancelled))
      change(set_attribute(:cancel_reason, arg(:reason)))
    end
  end

  def reject_when_locked(changeset, _context) do
    if changeset.data.stage == :to_ship,
      do:
        Ash.Changeset.add_error(
          changeset,
          InvalidChanges.exception(message: "At stage To ship the order cannot be changed")
        ),
      else: changeset
  end

  def require_terms(changeset, _context) do
    stage = Ash.Changeset.get_attribute(changeset, :stage)

    missing =
      [project: "Project", ship_date: "Shipment date"]
      |> Enum.filter(fn {field, _label} ->
        Ash.Changeset.get_attribute(changeset, field) in [nil, ""]
      end)
      |> Enum.map(&elem(&1, 1))

    if stage in [:in_work, :to_ship] and missing != [],
      do:
        Ash.Changeset.add_error(
          changeset,
          InvalidChanges.exception(message: "Fill in: " <> Enum.join(missing, ", "))
        ),
      else: changeset
  end
end
