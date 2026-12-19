defmodule AshSDUI.LiveResource.Reorder do
  @moduledoc false
  # FR-DS-44: a move press re-reads the movable ids in list order with the view's actor, so
  # neither a partial page nor a forged list changes which rows are ordered, and runs the
  # view's `reorder:` action with the new order. A fixed row is neither moved nor a destination.

  import Phoenix.LiveView, only: [put_flash: 3]
  require Ash.Query

  alias AshSDUI.I18n
  alias AshSDUI.LiveResource.Runtime

  # A reorderable list is a catalog; the whole order goes to the action, read in one bounded query.
  @limit 1000

  def run(owner, socket, id, to) do
    resource = socket.assigns.ash_sdui_resource

    opts =
      Runtime.ash_opts(resource, socket.assigns.ash_sdui_context, socket.assigns.ash_sdui_opts)

    [key] = Ash.Resource.Info.primary_key(resource)

    with %{action: action} = reorder <- socket.assigns.ash_sdui_view.assigns[:reorder],
         {:ok, rows} <-
           resource
           |> Ash.Query.select([key])
           |> movable(reorder[:fixed])
           |> Ash.Query.limit(@limit)
           |> Ash.read(opts),
         ids = Enum.map(rows, &to_string(Map.get(&1, key))),
         from when is_integer(from) <- Enum.find_index(ids, &(&1 == id)),
         dest when dest in 0..(length(ids) - 1)//1 <- destination(from, to),
         order = ids |> List.delete_at(from) |> List.insert_at(dest, id),
         result when result == :ok or elem(result, 0) == :ok <-
           resource
           |> Ash.ActionInput.for_action(action, %{ids: order}, opts)
           |> Ash.run_action() do
      owner
      |> Runtime.refresh_socket(socket, %{})
      |> put_flash(:info, I18n.t("Order saved"))
    else
      {:error, error} -> put_flash(socket, :error, AshSDUI.Availability.reason(error))
      _refused -> put_flash(socket, :error, I18n.t("This row cannot be moved there"))
    end
  end

  defp movable(query, nil), do: query

  defp movable(query, fixed),
    do: Ash.Query.filter(query, is_nil(^Ash.Expr.ref(fixed)) or ^Ash.Expr.ref(fixed) == false)

  defp destination(from, "up"), do: from - 1
  defp destination(from, "down"), do: from + 1
  defp destination(_from, _to), do: nil
end
