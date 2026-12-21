defmodule AshSDUI.Components.IntentBar do
  @moduledoc """
  DaisyUI-backed intent bar for `ui_intent` metadata.
  """

  use Phoenix.Component
  alias AshSDUI.I18n

  def __ash_sdui_component_name__, do: "AshSDUI.IntentBar@v1"
  def __ash_sdui_fragment__, do: ""
  def __ash_sdui_subject_types__, do: []

  alias AshSDUI.Components.Native
  alias AshSDUI.Components.Unavailable
  alias AshSDUI.Intent
  alias AshSDUI.Resource.Info

  attr(:ui, :atom, required: true)
  attr(:view, :any, default: nil)
  attr(:subject, :any, default: nil)
  attr(:intents, :list, default: nil)
  attr(:bindings, :map, default: %{})
  attr(:state, :any, default: nil)
  attr(:context, :any, default: nil)
  attr(:overrides, :map, default: %{})
  attr(:placement, :any, default: nil, doc: "placement or list of placements to render")

  attr(:url, :string,
    default: nil,
    doc: "the screen's own address: presses also post without scripts"
  )

  attr(:class, :string, default: nil)

  def render(assigns) do
    assigns = assign(assigns, :intents, resolve_intents(assigns))

    ~H"""
    <div class={["flex flex-wrap justify-end gap-2", @class]} data-testid="intent-bar">
      <%= for intent <- @intents do %>
        <.intent
          intent={intent}
          ui={@ui}
          subject={@subject}
          state={@state}
          bindings={@bindings}
          context={@context}
          override={Map.get(@overrides, intent.name, %{})}
          url={@url}
        />
      <% end %>
    </div>
    """
  end

  @doc """
  The intents the bar shows: explicit `intents` or the UI module's `ui_intent`
  metadata with resolved labels, narrowed to `placement` and `visible_when`.
  Renderer kits reuse it so intent visibility has one definition.
  """
  def resolve_intents(assigns) do
    intents =
      assigns[:intents] ||
        assigns.ui
        |> Info.ui_intents()
        |> Enum.map(fn intent ->
          Map.put(intent, :resolved_label, Info.resolve_label(intent, assigns.ui))
        end)

    placed =
      case assigns[:placement] do
        nil -> intents
        placement -> Enum.filter(intents, &(&1.placement in [nil | List.wrap(placement)]))
      end

    Enum.filter(placed, &visible?(&1, assigns))
  end

  attr(:intent, :any, required: true)
  attr(:ui, :atom, default: nil)
  attr(:subject, :any, default: nil)
  attr(:state, :any, default: nil)
  attr(:bindings, :map, default: %{})
  attr(:context, :any, default: nil)
  attr(:override, :map, default: %{})
  attr(:url, :string, default: nil)

  def intent(assigns) do
    label = label(assigns.intent)

    assigns =
      assigns
      |> assign(
        :presentation,
        Intent.presentation(assigns.intent, assigns.subject,
          override: assigns.override,
          bindings: assigns.bindings,
          state: assigns.state,
          context: assigns.context,
          ui: assigns.ui
        )
      )
      |> assign(:label, label)
      |> assign(:data_action, Intent.data_action(assigns.intent.name, assigns.ui))

    ~H"""
    <Unavailable.tip
      :if={@presentation.reason && !@presentation.hidden?}
      reason={@presentation.reason}
      data-intent-reason={@intent.name}
    >
      <.control
        intent={@intent}
        subject={@subject}
        override={@override}
        label={@label}
        presentation={@presentation}
        data_action={@data_action}
        url={@url}
      />
    </Unavailable.tip>
    <.control
      :if={!@presentation.reason && !@presentation.hidden?}
      intent={@intent}
      subject={@subject}
      override={@override}
      label={@label}
      presentation={@presentation}
      data_action={@data_action}
      url={@url}
    />
    """
  end

  attr(:intent, :any, required: true)
  attr(:subject, :any, default: nil)
  attr(:override, :map, default: %{})
  attr(:label, :string, required: true)
  attr(:presentation, :map, required: true)
  attr(:data_action, :string, required: true)
  attr(:url, :string, default: nil)

  defp control(assigns) do
    assigns =
      assigns
      |> assign(:kind, assigns.presentation.kind)
      |> assign(:enabled?, assigns.presentation.enabled?)
      |> assign(:loading?, assigns.presentation.loading?)

    ~H"""
    <%= case @kind do %>
      <% :link -> %>
        <%= case @intent.target do %>
          <% {:patch, _} -> %>
            <.link
              patch={@presentation.to}
              class={button_class(Map.get(@intent, :style), @override[:class], @loading?, @enabled?)}
              aria-disabled={to_string(not @enabled?)}
              data-action={@data_action}
            >
              {@label}
            </.link>
          <% _ -> %>
            <.link
              navigate={@presentation.to}
              class={button_class(Map.get(@intent, :style), @override[:class], @loading?, @enabled?)}
              aria-disabled={to_string(not @enabled?)}
              data-action={@data_action}
            >
              {@label}
            </.link>
        <% end %>
      <% :event -> %>
        <button
          type="button"
          phx-click={@presentation.event}
          phx-value-id={@override[:id] || (@subject && @subject.id)}
          phx-disable-with={loading_text(@intent, @label)}
          data-confirm={@presentation.confirm}
          aria-busy={@loading?}
          class={button_class(Map.get(@intent, :style), @override[:class], @loading?, @enabled?)}
          disabled={!@enabled?}
          data-disabled-reason={@presentation.reason}
          data-action={@data_action}
        >
          {@label}
        </button>
      <% :submit -> %>
        <button
          type="submit"
          phx-disable-with={loading_text(@intent, @label)}
          aria-busy={@loading?}
          class={button_class(Map.get(@intent, :style), @override[:class], @loading?, @enabled?)}
          disabled={!@enabled?}
          data-disabled-reason={@presentation.reason}
          data-action={@data_action}
        >
          {@label}
        </button>
      <% :intent -> %>
        <Native.press
          url={@url}
          event="intent"
          values={press_values(@intent, @subject, @override)}
          id={press_id(@data_action, @subject, @override)}
          control={%{intent: @intent, subject: @subject, data_action: @data_action}}
        >
          <button
            type="submit"
            phx-disable-with={loading_text(@intent, @label)}
            data-confirm={!match?({:ash_action, _}, @intent.target) && @presentation.confirm}
            aria-busy={@loading?}
            class={button_class(Map.get(@intent, :style), @override[:class], @loading?, @enabled?)}
            disabled={!@enabled?}
            data-disabled-reason={@presentation.reason}
            data-action={@data_action}
          >
            {@label}
          </button>
        </Native.press>
      <% _ -> %>
    <% end %>
    """
  end

  @doc """
  The hidden fields of an intent press: the intent's name and the record id, the values a
  socket sends to `"intent"` (`AshSDUI.LiveResource.IntentDispatch`).
  """
  def press_values(intent, subject, override),
    do: %{"intent" => intent.name, "id" => press_record_id(subject, override)}

  @doc "The form id of an intent press (`AshSDUI.Components.Native.press_id/2`)."
  def press_id(data_action, subject, override),
    do: Native.press_id(data_action, press_record_id(subject, override))

  defp press_record_id(subject, override), do: override[:id] || (subject && Map.get(subject, :id))

  defp button_class(style, class, loading?, enabled?) do
    [
      "btn btn-sm",
      case style do
        :primary -> "btn-primary"
        :secondary -> "btn-ghost"
        :destructive -> "btn-error btn-outline"
        :info -> "btn-info btn-outline"
        _ -> "btn-ghost"
      end,
      loading? && "loading",
      !enabled? && "btn-disabled opacity-60 pointer-events-none",
      class
    ]
  end

  defp visible?(intent, assigns) do
    bindings = assigns[:bindings] || %{}

    case Map.get(intent, :visible_when) do
      nil -> true
      {:record, field, values} -> record_in?(assigns[:subject], field, values)
      value when is_boolean(value) -> value
      binding when is_atom(binding) -> not is_nil(Map.get(bindings, binding))
      _ -> true
    end
  end

  # `{:record, field, values}`: visible when the subject record's field is one
  # of `values` (for example state machine transitions by `from` state).
  defp record_in?(nil, _field, _values), do: false
  defp record_in?(record, field, values), do: Map.get(record, field) in List.wrap(values)

  @doc "The `phx-disable-with` text for an intent button."
  def loading_text(%{style: :destructive}, _label), do: I18n.t("Deleting...")
  def loading_text(%{target: {:ash_action, _}}, _label), do: I18n.t("Saving...")
  def loading_text(%{target: {:event, _}}, label), do: "#{label}..."
  def loading_text(%{target: {:refresh, _}}, _label), do: I18n.t("Refreshing...")
  def loading_text(%{target: {:select, _}}, _label), do: I18n.t("Updating...")
  def loading_text(%{target: {:workflow, _}}, _label), do: I18n.t("Updating...")
  def loading_text(_intent, label), do: "#{label}..."

  @doc "The label an intent shows: resolved label, declared label, or its name."
  def label(intent) do
    Map.get(intent, :resolved_label) || Map.get(intent, :label) || to_string(intent.name)
  end
end
