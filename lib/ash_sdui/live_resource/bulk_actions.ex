defmodule AshSDUI.LiveResource.BulkActions do
  @moduledoc """
  Runs a `ui_bulk_action` over the records selected on a generated index view.

  The bar offers the bulk actions the actor may run (`Ash.can?`); Ash authorizes each selected
  row when the action runs, and the summary names every refused row with its reason
  (`refused`, FR-DS-54).
  """

  import Phoenix.LiveView, only: [put_flash: 3]

  alias AshSDUI.I18n
  alias AshSDUI.LiveResource.Events
  alias AshSDUI.LiveResource.Runtime
  alias AshSDUI.Resource.Info
  alias AshSDUI.Runtime.Errors
  alias AshSDUI.Runtime.State, as: RuntimeState

  @spec presentations(module, AshSDUI.Context.t() | map) :: [map]
  def presentations(ui, context) do
    resource = Info.for_resource(ui)

    ui
    |> Info.ui_bulk_actions()
    |> Enum.filter(&AshSDUI.View.can_run?(&1, resource, context))
    |> Enum.map(fn bulk ->
      label = Info.resolve_label(bulk, ui)
      %{name: bulk.name, label: label, style: bulk.style, confirm: confirm(bulk.confirm, label)}
    end)
  end

  @spec run(Phoenix.LiveView.Socket.t(), String.t()) :: Phoenix.LiveView.Socket.t()
  def run(socket, name) do
    ui = socket.assigns.ash_sdui_ui
    bulk = Enum.find(Info.ui_bulk_actions(ui), &(to_string(&1.name) == name))
    ids = Enum.map(socket.assigns.ash_sdui_state.selected || [], &to_string/1)

    cond do
      is_nil(bulk) -> socket
      ids == [] -> put_flash(socket, :error, I18n.t("Select records first."))
      true -> execute(socket, bulk, Info.resolve_label(bulk, ui), ids)
    end
  end

  defp execute(socket, bulk, label, ids) do
    resource = socket.assigns.ash_sdui_resource

    opts =
      Runtime.ash_opts(
        resource,
        socket.assigns.ash_sdui_view.context,
        socket.assigns.ash_sdui_opts
      )

    case Ash.Resource.Info.primary_key(resource) do
      [key] ->
        {ok_ids, errors} = call(resource, bulk, key, ids, opts)
        failed_ids = ids -- ok_ids
        result = summary(bulk, resource, key, ok_ids, failed_ids, errors)

        socket
        |> Phoenix.Component.assign(:ash_sdui_bulk_result, result)
        |> Events.reload_index()
        |> select(failed_ids)
        |> put_flash(flash_kind(result), flash_message(result, label))

      _composite ->
        put_flash(socket, :error, I18n.t("This action cannot run on a selection."))
    end
  end

  defp call(resource, bulk, key, ids, opts) do
    query = Ash.Query.do_filter(resource, [{key, [in: ids]}])

    opts =
      opts ++
        [
          strategy: [:stream],
          return_records?: true,
          return_errors?: true,
          stop_on_error?: false,
          authorize_changeset_with: :error
        ]

    result =
      case Ash.Resource.Info.action(resource, bulk.action) do
        %{type: :update} -> Ash.bulk_update(query, bulk.action, bulk.input, opts)
        %{type: :destroy} -> Ash.bulk_destroy(query, bulk.action, bulk.input, opts)
        _other -> %{records: [], errors: [:unsupported]}
      end

    ok_ids = Enum.map(result.records || [], &to_string(Map.get(&1, key)))
    {ok_ids, List.wrap(result.errors)}
  rescue
    error -> {[], [error]}
  end

  defp summary(bulk, resource, key, ok_ids, failed_ids, errors) do
    if failed_ids != [],
      do: Errors.log("AshSDUI bulk action #{inspect(bulk.name)} had failures", errors)

    missing = length(failed_ids) - length(errors)

    reasons =
      Enum.map(errors, &reason/1) ++
        if(missing > 0, do: [I18n.t("The record was not found.")], else: [])

    %{
      action: bulk.name,
      ok: length(ok_ids),
      failed: length(failed_ids),
      reasons: if(failed_ids == [], do: [], else: Enum.uniq(reasons)),
      refused: refused(errors, resource, key, failed_ids)
    }
  end

  # The failed rows whose error names its changeset's record, each with its name
  # (`AshSDUI.Form.record_label/2`) and reason.
  defp refused(errors, resource, key, failed_ids) do
    for error <- errors,
        %{data: data} <- [Map.get(error, :changeset)],
        id = to_string(Map.get(data, key)),
        id in failed_ids,
        do: %{id: id, name: AshSDUI.Form.record_label(data, resource), reason: reason(error)}
  end

  defp reason(:unsupported), do: I18n.t("This action cannot run on a selection.")
  defp reason(error), do: Errors.message(error)

  defp select(socket, ids) do
    state = RuntimeState.update(socket.assigns.ash_sdui_state, &%{&1 | selected: ids})

    socket
    |> Phoenix.Component.assign(:ash_sdui_state, state)
    |> Phoenix.Component.assign(:ash_sdui_view, %{socket.assigns.ash_sdui_view | state: state})
    |> Runtime.update_selection(%{})
  end

  defp flash_kind(%{failed: 0}), do: :info
  defp flash_kind(_result), do: :error

  defp flash_message(%{failed: 0, ok: ok}, label) do
    I18n.tn("%{label}: %{count} record succeeded.", "%{label}: %{count} records succeeded.", ok,
      label: label
    )
  end

  defp flash_message(%{failed: failed, ok: ok} = result, label) do
    I18n.tn(
      "%{label}: %{ok} succeeded, %{count} failed: %{reasons}",
      "%{label}: %{ok} succeeded, %{count} failed: %{reasons}",
      failed,
      label: label,
      ok: ok,
      reasons: failures(result)
    )
  end

  @named 5

  # The refused rows by name with their reasons (the first few, then "and N more"), then
  # the reasons of failed rows no error names (a row not found).
  defp failures(%{refused: refused, reasons: reasons, failed: failed}) do
    {shown, hidden} = Enum.split(refused, @named)
    named = Enum.map(shown, &"#{&1.name}: #{&1.reason}")
    more = if hidden == [], do: [], else: [I18n.t("and %{count} more", count: length(hidden))]
    named_reasons = Enum.map(refused, & &1.reason)
    unnamed = if failed > length(refused), do: reasons -- named_reasons, else: []

    [Enum.join(named ++ more, "; ") | unnamed]
    |> Enum.reject(&(&1 == ""))
    |> Enum.join(" ")
  end

  defp confirm(false, _label), do: nil
  defp confirm(message, _label) when is_binary(message), do: message
  defp confirm(_true, label), do: I18n.t("Apply %{label} to the selected records?", label: label)
end
