defmodule AshSDUI.LiveResource.ActionIntent do
  @moduledoc """
  Runs `{:ash_action, action}` intents from generated views.

  The intent opens a dialog that collects the action's arguments and asks for
  confirmation; it runs straight away when there is nothing to collect or
  confirm. The action runs with the view's actor and tenant, and errors stay in
  the dialog.
  """

  import Phoenix.Component, only: [assign: 3, to_form: 1]
  import Phoenix.LiveView, only: [put_flash: 3]

  alias AshSDUI.I18n
  alias AshSDUI.LiveResource.Runtime

  @form_name "intent"

  def open(owner, socket, intent, command) do
    target = target(socket, command.payload)

    case AshSDUI.Intent.availability(intent, target, socket.assigns.ash_sdui_context) do
      :ok -> open_dialog(owner, socket, intent, command, target)
      {:disabled, reason} -> put_flash(socket, :error, reason)
      :hidden -> put_flash(socket, :error, intent.unavailable_reason || I18n.t("Not available"))
    end
  end

  defp open_dialog(owner, socket, intent, command, target) do
    action_name = command.meta.action
    resource = socket.assigns.ash_sdui_resource

    opts =
      Runtime.ash_opts(resource, socket.assigns.ash_sdui_context, socket.assigns.ash_sdui_opts)

    fields =
      AshSDUI.Form.action_fields(socket.assigns.ash_sdui_ui, action_name,
        domain: opts[:domain],
        actor: opts[:actor],
        tenant: opts[:tenant]
      )

    form = ash_phoenix_form().for_action(target, action_name, opts ++ [as: @form_name])

    dialog = %{
      intent: intent,
      id: Map.get(command.payload, "id") || Map.get(command.payload, :id),
      label: label(intent),
      action: action_name,
      fields: fields,
      confirm: confirm_text(intent.confirm),
      form: to_form(form),
      errors: []
    }

    if fields == [] and is_nil(dialog.confirm) do
      submit(owner, assign(socket, :ash_sdui_intent_dialog, dialog), %{})
    else
      assign(socket, :ash_sdui_intent_dialog, dialog)
    end
  end

  def validate(socket, params) do
    update_dialog(socket, fn dialog ->
      form = ash_phoenix_form().validate(dialog.form.source, Map.get(params, @form_name, %{}))
      %{dialog | form: to_form(form)}
    end)
  end

  def submit(owner, socket, params) do
    case socket.assigns[:ash_sdui_intent_dialog] do
      nil ->
        socket

      dialog ->
        form_params = Map.get(params, @form_name, %{})

        lock = socket.assigns.ash_sdui_view.optimistic_lock

        case ash_phoenix_form().submit(dialog.form.source,
               params: form_params,
               before_submit: &AshSDUI.OptimisticLock.prepare(&1, lock)
             ) do
          {:error, form} ->
            errors = AshSDUI.Form.base_errors(form, Enum.map(dialog.fields, & &1.name))

            assign(socket, :ash_sdui_intent_dialog, %{
              dialog
              | form: to_form(form),
                errors: errors
            })

          _ok ->
            socket
            |> assign(:ash_sdui_intent_dialog, nil)
            |> refresh(owner, dialog.intent.refreshes)
            |> put_flash(:info, I18n.t("%{label}: done.", label: dialog.label))
        end
    end
  end

  def cancel(socket), do: assign(socket, :ash_sdui_intent_dialog, nil)

  defp refresh(socket, owner, refreshes) when is_list(refreshes) and refreshes != [] do
    Enum.reduce(refreshes, socket, fn binding, socket ->
      Runtime.refresh_socket(owner, socket, %{"binding" => Atom.to_string(binding)})
    end)
  end

  defp refresh(socket, owner, _refreshes), do: Runtime.refresh_socket(owner, socket, %{})

  defp target(socket, payload) do
    resource = socket.assigns.ash_sdui_resource

    case Map.get(payload, "id") || Map.get(payload, :id) do
      id when id in [nil, ""] ->
        socket.assigns[:subject] || resource

      id ->
        subject = socket.assigns[:subject]

        if subject && to_string(subject.id) == to_string(id) do
          subject
        else
          Ash.get!(
            resource,
            id,
            Runtime.ash_opts(
              resource,
              socket.assigns.ash_sdui_context,
              socket.assigns.ash_sdui_opts
            )
          )
        end
    end
  end

  defp update_dialog(socket, fun) do
    case socket.assigns[:ash_sdui_intent_dialog] do
      nil -> socket
      dialog -> assign(socket, :ash_sdui_intent_dialog, fun.(dialog))
    end
  end

  defp label(intent) do
    Map.get(intent, :label) ||
      intent.name |> to_string() |> String.replace("_", " ") |> String.capitalize()
  end

  defp confirm_text(true), do: I18n.t("Are you sure?")
  defp confirm_text(text) when is_binary(text), do: text
  defp confirm_text(_), do: nil

  defp ash_phoenix_form, do: Module.concat([AshPhoenix, Form])
end
