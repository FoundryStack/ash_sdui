defmodule AshSDUI.Components.RecordForm do
  @moduledoc """
  DaisyUI-backed form generated from `AshSDUI.Form.fields/2` metadata.
  """

  use Phoenix.Component
  alias AshSDUI.Components.Native
  alias AshSDUI.I18n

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

  attr(:url, :string,
    default: nil,
    doc: "the screen's own address: the form also posts without scripts"
  )

  attr(:show_default_footer, :boolean, default: true)
  attr(:submit_label, :string, default: nil)
  attr(:translate_error, :any, default: &__MODULE__.translate_error/1)
  attr(:form_errors, :list, default: nil)
  attr(:line_items_state, :map, default: %{})
  slot(:footer)

  def render(assigns) do
    fields = resolve_fields(assigns)

    assigns =
      assigns
      |> assign(:fields, fields)
      |> assign(:groups, AshSDUI.Sections.form_groups(assigns[:ui], fields))
      |> assign(
        :form_errors,
        assigns.form_errors || form_errors(assigns.form, fields, assigns.translate_error)
      )

    ~H"""
    <form
      id={@id}
      action={@url}
      method={@url && "post"}
      phx-change={@change_event}
      phx-submit={@submit_event}
      class={["space-y-5", @class]}
      {Native.attrs(%{kind: :form, event: @submit_event, id: @id, intent: nil, subject: nil, data_action: nil})}
    >
      <Native.fields url={@url} event={@submit_event} />
      <div
        :for={message <- @form_errors}
        role="alert"
        class="alert alert-error"
        data-testid="form-error"
      >
        {message}
      </div>
      <%= for group <- @groups do %>
        <h2 :if={group.label} class="text-lg font-semibold" data-section={group.name}>
          {group.label}
        </h2>
        <%= for field <- group.fields do %>
          <fieldset class="fieldset">
            <legend class="fieldset-legend">
              {field.label}{if field.required, do: " *"}
            </legend>
            <input
              :if={Map.get(field, :options_truncated?) || Map.get(field, :option_search)}
              type="search"
              name={"ash_sdui_option_search[#{field.name}]"}
              value={Map.get(field, :option_search)}
              placeholder={I18n.t("Search %{label}", label: field.label)}
              autocomplete="off"
              phx-debounce="300"
              class="input input-bordered input-sm w-full"
              data-testid="option-search"
            />
            <AshSDUI.Components.FieldInput.render form={@form} field={field} />
            <AshSDUI.Components.FieldValue.warning record={@form.data} field={field} />
            <p
              :if={Map.get(field, :options_error)}
              class="label text-error text-xs"
              data-testid="options-error"
            >
              {field.options_error}
            </p>
            <%= for error <- @form[field.name].errors do %>
              <p class="label text-error text-xs">{@translate_error.(error)}</p>
            <% end %>
          </fieldset>
        <% end %>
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
        <button type="submit" class="btn btn-primary" phx-disable-with={I18n.t("Saving...")}>
          {@submit_label || I18n.t("Save")}
        </button>
      </div>
    </form>
    """
  end

  @doc """
  The form's fields: explicit `fields` or `AshSDUI.Form.fields/2` for the UI
  module and action, with `field_overrides` and the `visible_when`,
  `editable_when` and `required_when` field rules applied. Renderer kits reuse
  it.
  """
  def resolve_fields(assigns) do
    overrides = assigns[:field_overrides] || %{}

    scope = %{form: form_source(assigns[:form]), context: assigns[:context]}

    (assigns[:fields] || AshSDUI.Form.fields(assigns.ui, assigns.action))
    |> Enum.map(&apply_override(&1, Map.get(overrides, &1.name, %{})))
    |> AshSDUI.FieldRules.apply(scope)
  end

  defp form_source(%Phoenix.HTML.Form{source: source}), do: source
  defp form_source(_form), do: nil

  def translate_error({msg, opts}) do
    I18n.t(msg, opts)
  end

  defp form_errors(
         %Phoenix.HTML.Form{source: %{__struct__: AshPhoenix.Form} = source},
         fields,
         translate
       ),
       do: AshSDUI.Form.base_errors(source, Enum.map(fields, & &1.name), translate)

  defp form_errors(_form, _fields, _translate), do: []

  defp apply_override(field, override) do
    Map.merge(field, Enum.into(override, %{}))
  end
end
