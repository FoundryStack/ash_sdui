defmodule SduiDemo.UI.Grids.PaymentCalendar do
  @moduledoc "Interactive payment calendar (RESHER payment calendar FR-017/024/025/028)."
  alias SduiDemo.Treasury.Payment

  use AshSDUI.Grid,
    id: "calendar",
    source: [
      action: {Payment, :calendar},
      args: [organization: {:context, :organization}, from: {:context, :from}]
    ],
    row_header: "Account",
    column_totals: [
      label: "Forecast",
      group_by: {:row, :currency},
      convert: [
        rate: {SduiDemo.Treasury.Rates, :rate},
        targets: [
          place: [label: "Place"],
          accounting: [label: "Accounting", to: {:context, :accounting_currency}],
          roubles: [label: "Roubles", to: {:const, "RUB"}]
        ]
      ]
    ],
    move: [
      action: {Payment, :reschedule},
      record: :item_id,
      args: [date: {:to_column, :date}, account_id: {:to_row, :account_id}]
    ],
    item_actions: [
      approve: [action: {Payment, :approve}, record: :item_id],
      reject: [
        action: {Payment, :reject},
        record: :item_id,
        inputs: [comment: [label: "Comment", required: true]],
        args: [comment: {:inputs, :comment}]
      ]
    ]
end
