defmodule AshSDUI.TestFixtures.WarnedDomain do
  @moduledoc false
  use Ash.Domain, validate_config_inclusion?: false

  resources do
    resource(AshSDUI.TestFixtures.WarnedAccount)
  end
end

defmodule AshSDUI.TestFixtures.WarnedAccount do
  @moduledoc false
  # FR-DS-45: a write the resource accepts with a warning: `code_valid` is stored, the
  # `code_warning` calculation turns it into the text the card and the form show beside `code`.
  use Ash.Resource,
    domain: AshSDUI.TestFixtures.WarnedDomain,
    data_layer: Ash.DataLayer.Ets,
    extensions: [AshSDUI.Resource]

  sdui do
    ui_field(:code, warning: :code_warning)
  end

  ets do
    private?(true)
  end

  attributes do
    uuid_primary_key(:id)
    attribute(:code, :string, public?: true)
    attribute(:code_valid, :boolean, default: true, public?: true)
  end

  calculations do
    calculate(
      :code_warning,
      :string,
      expr(if code_valid == false, do: "The check digit does not match", else: nil)
    )
  end

  actions do
    defaults([:read, create: [:code, :code_valid], update: [:code]])
  end
end
