defmodule AshSDUI.Components.RecordForm do
  @moduledoc """
  DaisyUI-backed form generated from `AshSDUI.Form.fields/2` metadata.
  """

  use Phoenix.Component
  alias AshSDUI.I18n

  alias AshSDUI.Runtime.Errors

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
  attr(:submit_label, :string, default: nil)
  attr(:translate_error, :any, default: &__MODULE__.translate_error/1)
  attr(:form_errors, :list, default: nil)
  slot(:footer)

  def render(assigns) do
    fields =
      (assigns.fields || AshSDUI.Form.fields(assigns.ui, assigns.action))
      |> Enum.map(&apply_override(&1, Map.get(assigns.field_overrides, &1.name, %{})))

    assigns =
      assigns
      |> assign(:fields, fields)
      |> assign(:form_errors, assigns.form_errors || form_level_errors(assigns.form, fields))

    ~H"""
    <form
      id={@id}
      phx-change={@change_event}
      phx-submit={@submit_event}
      class={["space-y-5", @class]}
    >
      <div :if={@form_errors != []} role="alert" class="alert alert-error">
        <p :for={message <- @form_errors}>{message}</p>
      </div>

      <%= for field <- @fields do %>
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

      <AshSDUI.Components.NestedForm.render
        :for={nested_form <- @nested_forms}
        form={@form}
        nested_form={nested_form}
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

  def translate_error({msg, opts}) do
    I18n.t(msg, opts)
  end

  defp form_level_errors(%Phoenix.HTML.Form{source: %{errors: true, source: source}}, fields) do
    field_names = MapSet.new(fields, & &1.name)

    source
    |> Map.get(:errors, [])
    |> List.wrap()
    |> Enum.reject(&shown_on_field?(&1, field_names))
    |> Enum.map(&Errors.message/1)
    |> Enum.uniq()
  end

  defp form_level_errors(_form, _fields), do: []

  defp shown_on_field?(%{field: field}, field_names) when not is_nil(field),
    do: MapSet.member?(field_names, field)

  defp shown_on_field?(%{fields: [_ | _] = fields}, field_names),
    do: Enum.any?(fields, &MapSet.member?(field_names, &1))

  defp shown_on_field?(_error, _field_names), do: false

  defp apply_override(field, override) do
    Map.merge(field, Enum.into(override, %{}))
  end
end
