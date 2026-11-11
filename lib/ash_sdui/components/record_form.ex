defmodule AshSDUI.Components.RecordForm do
  @moduledoc """
  DaisyUI-backed form generated from `AshSDUI.Form.fields/2` metadata.
  """

  use Phoenix.Component

  def __ash_sdui_component_name__, do: "AshSDUI.RecordForm@v1"
  def __ash_sdui_fragment__, do: ""
  def __ash_sdui_subject_types__, do: []

  attr(:form, :any, required: true)
  attr(:ui, :atom, required: true)
  attr(:action, :atom, required: true)
  attr(:fields, :list, default: nil)
  attr(:nested_forms, :list, default: [])
  attr(:view, :any, default: nil)
  attr(:bindings, :map, default: %{})
  attr(:state, :any, default: nil)
  attr(:context, :any, default: nil)
  attr(:change_event, :string, default: "validate")
  attr(:submit_event, :string, default: "save")
  attr(:field_overrides, :map, default: %{})
  attr(:class, :string, default: nil)
  # LiveView needs a form id to perform form recovery after a disconnect, and
  # hosts need one to target the form from tests.
  attr(:id, :string, default: nil)
  attr(:show_default_footer, :boolean, default: true)
  attr(:submit_label, :string, default: "Save")
  # Hosts with gettext can pass their own translator; the default is a naive
  # interpolation that cannot pluralise or localise.
  attr(:translate_error, :any, default: &__MODULE__.translate_error/1)
  attr(:line_items_state, :map, default: %{})
  slot(:footer)

  def render(assigns) do
    scope = %{form: assigns.form.source, context: assigns.context}

    fields =
      (assigns.fields || AshSDUI.Form.fields(assigns.ui, assigns.action))
      |> Enum.map(&apply_override(&1, Map.get(assigns.field_overrides, &1.name, %{})))
      |> AshSDUI.FieldRules.apply(scope)

    assigns =
      assigns
      |> assign(:fields, fields)
      |> assign(:base_errors, base_errors(assigns.form, fields, assigns.translate_error))

    ~H"""
    <form
      id={@id}
      phx-change={@change_event}
      phx-submit={@submit_event}
      class={["space-y-5", @class]}
    >
      <div :for={message <- @base_errors} role="alert" class="alert alert-error" data-testid="form-error">
        {message}
      </div>
      <%= for field <- @fields do %>
        <fieldset class="fieldset">
          <legend class="fieldset-legend">
            {field.label}{if field.required, do: " *"}
          </legend>
          <AshSDUI.Components.FieldInput.render form={@form} field={field} />
          <%= for error <- @form[field.name].errors do %>
            <p class="label text-error text-xs">{@translate_error.(error)}</p>
          <% end %>
        </fieldset>
      <% end %>

      <AshSDUI.Components.NestedForm.render
        :for={nested_form <- @nested_forms}
        form={@form}
        nested_form={nested_form}
        context={@context}
        line_items_state={@line_items_state}
      />

      <%= for item <- @footer do %>
        {render_slot(item)}
      <% end %>

      <div :if={@footer == [] and @show_default_footer} class="flex justify-end">
        <button type="submit" class="btn btn-primary" phx-disable-with="Saving...">
          {@submit_label}
        </button>
      </div>
    </form>
    """
  end

  def translate_error({msg, opts}) do
    Enum.reduce(opts, msg, fn {key, value}, acc ->
      String.replace(acc, "%{#{key}}", to_string(value))
    end)
  end

  defp base_errors(
         %Phoenix.HTML.Form{source: %{__struct__: AshPhoenix.Form} = source},
         fields,
         translate
       ),
       do: AshSDUI.Form.base_errors(source, Enum.map(fields, & &1.name), translate)

  defp base_errors(_form, _fields, _translate), do: []

  defp apply_override(field, override) do
    Map.merge(field, Enum.into(override, %{}))
  end
end
