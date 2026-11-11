defmodule SduiDemo.Treasury do
  @moduledoc "Demo payment calendar, after RESHER payment calendar FR-017/024/025/028."
  use Ash.Domain

  resources do
    resource(SduiDemo.Treasury.CashAccount)
    resource(SduiDemo.Treasury.Payment)
  end
end
