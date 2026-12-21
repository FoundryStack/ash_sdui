defmodule AshSDUIDaisyUI.Semantic.RecordForm do
  @moduledoc """
  `AshSDUI.RecordForm@v1` as daisyUI `fieldset`s. Fields come from
  `AshSDUI.Components.RecordForm.resolve_fields/1` (`ui_field` metadata and
  `field_overrides`); each input renders through
  `AshSDUIDaisyUI.Semantic.FieldInput`.
  """

  use AshSDUIDaisyUI.Semantic, name: "AshSDUI.RecordForm@v1"

  alias AshSDUI.Components.Native
  alias AshSDUI.Components.RecordForm, as: CoreForm
  alias AshSDUIDaisyUI.Components.DataInput
  alias AshSDUIDaisyUI.Semantic.FieldInput

  def render(assigns) do
    assigns =
      defaults(assigns,
        id: nil,
        fields: nil,
        nested_forms: [],
        change_event: "validate",
        submit_event: "save",
        field_overrides: %{},
        class: nil,
        extra_fields: [],
        footer: [],
        url: nil
      )

    fields = CoreForm.resolve_fields(assigns)

    assigns =
      assign(assigns, fields: fields, groups: AshSDUI.Sections.form_groups(assigns[:ui], fields))

    ~H"""
    <form
      id={@id}
      action={@url}
      method={@url && "post"}
      phx-change={@change_event}
      phx-submit={@submit_event}
      class={["space-y-5", @class]}
      data-testid="record-form"
      {Native.attrs(%{kind: :form, event: @submit_event, id: @id, intent: nil, subject: nil, data_action: nil})}
    >
      <Native.fields url={@url} event={@submit_event} />
      <div :for={group <- @groups} class="space-y-5" data-section={group.name}>
        <h2 :if={group.label} class="text-lg font-semibold">{group.label}</h2>
        <DataInput.fieldset :for={field <- group.fields} legend={legend(field)}>
          <FieldInput.render form={@form} field={field} />
          <AshSDUI.Components.FieldValue.warning record={@form.data} field={field} />
          <p :for={error <- @form[field.name].errors} class="label text-error text-xs">
            {CoreForm.translate_error(error)}
          </p>
        </DataInput.fieldset>
      </div>

      <AshSDUI.Components.NestedForm.render
        :for={nested_form <- @nested_forms}
        form={@form}
        nested_form={nested_form}
      />

      {render_slot(@extra_fields)}
      {render_slot(@footer)}
    </form>
    """
  end

  defp legend(field), do: if(field.required, do: "#{field.label} *", else: field.label)
end
