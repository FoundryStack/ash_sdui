defmodule AshSDUI.UINode.PaperTrail do
  @moduledoc false

  defmacro __using__(opts) do
    if Code.ensure_loaded?(AshPaperTrail.Resource) do
      quote do
        use Ash.Resource, unquote([extensions: [AshPaperTrail.Resource]] ++ opts)

        paper_trail do
          change_tracking_mode(:changes_only)
          store_action_name?(true)
        end
      end
    else
      quote do
        use Ash.Resource, unquote(opts)
      end
    end
  end
end
