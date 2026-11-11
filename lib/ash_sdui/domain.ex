defmodule AshSDUI.Domain do
  @moduledoc false

  use Ash.Domain,
    validate_config_inclusion?: false

  resources do
    resource(AshSDUI.UINode)

    if Code.ensure_loaded?(AshPaperTrail.Resource) do
      resource(AshSDUI.UINode.Version)
    end
  end
end
