defmodule AshSDUIDaisyUI.Semantic.RecordForm do
  @moduledoc """
  `AshSDUI.RecordForm@v1` as daisyUI `fieldset`s. Fields come from
  `AshSDUI.Components.RecordForm.resolve_fields/1` (`ui_field` metadata and
  `field_overrides`); each input renders through
  `AshSDUIDaisyUI.Semantic.FieldInput`.
  """

  use AshSDUIDaisyUI.Semantic, name: "AshSDUI.RecordForm@v1"

  alias AshSDUI.Components.RecordForm, as: CoreForm
  alias AshSDUIDaisyUI.Components.DataInput
  alias AshSDUIDaisyUI.Semantic.FieldInput

  def render(assigns) do
    assigns =
      defaults(assigns,
        fields: nil,
        nested_forms: [],
        change_event: "validate",
        submit_event: "save",
        field_overrides: %{},
        class: nil,
        extra_fields: [],
        footer: []
      )

    assigns = assign(assigns, :fields, CoreForm.resolve_fields(assigns))

    ~H"""
    <form phx-change={@change_event} phx-submit={@submit_event} class={["space-y-5", @class]} data-testid="record-form">
      <DataInput.fieldset :for={field <- @fields} legend={legend(field)}>
        <FieldInput.render form={@form} field={field} />
        <p :for={error <- @form[field.name].errors} class="label text-error text-xs">
          {CoreForm.translate_error(error)}
        </p>
      </DataInput.fieldset>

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
