defmodule AshSDUI.Components.IntentDialog do
  @moduledoc """
  DaisyUI modal that collects arguments for an `{:ash_action, action}` intent
  and confirms it.
  """

  use Phoenix.Component

  alias AshSDUI.Components.Native

  def __ash_sdui_component_name__, do: "AshSDUI.IntentDialog@v1"
  def __ash_sdui_fragment__, do: ""
  def __ash_sdui_subject_types__, do: []

  attr(:dialog, :map, default: nil)

  attr(:url, :string,
    default: nil,
    doc: "the screen's own address: the dialog also posts without scripts"
  )

  def render(assigns) do
    ~H"""
    <div :if={@dialog} class="modal modal-open" role="dialog" data-testid="intent-dialog">
      <div class="modal-box">
        <h3 class="text-lg font-bold">{@dialog.label}</h3>
        <p :if={@dialog.confirm} class="py-2">{@dialog.confirm}</p>
        <div :for={message <- @dialog.errors} role="alert" class="alert alert-error my-2">
          {message}
        </div>
        <Native.press
          url={@url}
          event="intent_cancel"
          id={"intent-dialog-#{@dialog.intent.name}-cancel"}
          control={%{intent: @dialog.intent, subject: nil, data_action: nil}}
        />
        <form
          id={"intent-dialog-#{@dialog.intent.name}"}
          action={@url}
          method={@url && "post"}
          phx-change="intent_validate"
          phx-submit="intent_submit"
          class="space-y-4"
          {Native.attrs(%{kind: :form, event: "intent_submit", id: "intent-dialog-#{@dialog.intent.name}", intent: @dialog.intent, subject: nil, data_action: nil})}
        >
          <Native.fields
            url={@url}
            event="intent_submit"
            values={
              %{"ash_sdui_intent" => @dialog.intent.name, "ash_sdui_id" => Map.get(@dialog, :id)}
            }
          />
          <fieldset :for={field <- @dialog.fields} class="fieldset">
            <legend class="fieldset-legend">
              {field.label}{if field.required, do: " *"}
            </legend>
            <AshSDUI.Components.FieldInput.render form={@dialog.form} field={field} />
            <p :for={error <- @dialog.form[field.name].errors} class="label text-error text-xs">
              {AshSDUI.Components.RecordForm.translate_error(error)}
            </p>
          </fieldset>
          <div class="modal-action">
            <button
              type="submit"
              form={"intent-dialog-#{@dialog.intent.name}-cancel"}
              class="btn btn-ghost"
            >
              {AshSDUI.I18n.t("Cancel")}
            </button>
            <button
              type="submit"
              class="btn btn-primary"
              phx-disable-with={AshSDUI.I18n.t("Running...")}
            >
              {@dialog.label}
            </button>
          </div>
        </form>
      </div>
    </div>
    """
  end
end
