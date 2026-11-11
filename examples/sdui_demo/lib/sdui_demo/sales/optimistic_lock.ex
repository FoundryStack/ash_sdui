defmodule SduiDemo.Sales.OptimisticLock do
  @moduledoc "Rejects an order update made against a stale version and bumps the version."
  use Ash.Resource.Change

  alias Ash.Error.Changes.InvalidChanges

  @impl true
  def change(changeset, _opts, context) do
    Ash.Changeset.before_action(changeset, fn changeset ->
      case Ash.get(changeset.resource, changeset.data.id, authorize?: false) do
        {:ok, %{version: version} = stored} when version != changeset.data.version ->
          Ash.Changeset.add_error(
            changeset,
            InvalidChanges.exception(message: stale_message(stored))
          )

        _ ->
          changeset
          |> Ash.Changeset.force_change_attribute(:version, changeset.data.version + 1)
          |> Ash.Changeset.force_change_attribute(:updated_by, actor_name(context.actor))
      end
    end)
  end

  defp stale_message(stored) do
    time = stored.updated_at |> DateTime.truncate(:second) |> Calendar.strftime("%H:%M")
    "Document changed by #{stored.updated_by || "another user"} at #{time}: reload the form"
  end

  defp actor_name(%{name: name}) when is_binary(name), do: name
  defp actor_name(_actor), do: nil
end
