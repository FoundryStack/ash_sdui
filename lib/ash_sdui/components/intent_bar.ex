defmodule AshSDUI.Components.IntentBar do
  @moduledoc """
  DaisyUI-backed intent bar for `ui_intent` metadata.
  """

  use Phoenix.Component
  alias AshSDUI.I18n

  def __ash_sdui_component_name__, do: "AshSDUI.IntentBar@v1"
  def __ash_sdui_fragment__, do: ""
  def __ash_sdui_subject_types__, do: []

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
  attr(:placement, :atom, default: nil)
  attr(:class, :string, default: nil)

  def render(assigns) do
    intents =
      assigns.intents ||
        assigns.ui
        |> Info.ui_intents()
        |> Enum.map(fn intent ->
          Map.put(intent, :resolved_label, Info.resolve_label(intent, assigns.ui))
        end)

    intents =
      if assigns.placement do
        Enum.filter(intents, &(&1.placement in [nil, assigns.placement]))
      else
        intents
      end
      |> Enum.filter(&visible?(&1, assigns))

    assigns = assign(assigns, :intents, intents)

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
        />
      <% end %>
    </div>
    """
  end

  attr(:intent, :any, required: true)
  attr(:ui, :atom, default: nil)
  attr(:subject, :any, default: nil)
  attr(:state, :any, default: nil)
  attr(:bindings, :map, default: %{})
  attr(:context, :any, default: nil)
  attr(:override, :map, default: %{})

  def intent(assigns) do
    label =
      Map.get(assigns.intent, :resolved_label) || Map.get(assigns.intent, :label) ||
        to_string(assigns.intent.name)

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
    />
    """
  end

  attr(:intent, :any, required: true)
  attr(:subject, :any, default: nil)
  attr(:override, :map, default: %{})
  attr(:label, :string, required: true)
  attr(:presentation, :map, required: true)
  attr(:data_action, :string, required: true)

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
        <button
          type="button"
          phx-click="intent"
          phx-value-intent={@intent.name}
          phx-value-id={@override[:id] || (@subject && @subject.id)}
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
      <% _ -> %>
    <% end %>
    """
  end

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

  defp visible?(intent, %{bindings: bindings}) do
    case Map.get(intent, :visible_when) do
      nil -> true
      value when is_boolean(value) -> value
      binding when is_atom(binding) -> not is_nil(Map.get(bindings, binding))
      _ -> true
    end
  end

  defp loading_text(%{style: :destructive}, _label), do: I18n.t("Deleting...")
  defp loading_text(%{target: {:ash_action, _}}, _label), do: I18n.t("Saving...")
  defp loading_text(%{target: {:event, _}}, label), do: "#{label}..."
  defp loading_text(%{target: {:refresh, _}}, _label), do: I18n.t("Refreshing...")
  defp loading_text(%{target: {:select, _}}, _label), do: I18n.t("Updating...")
  defp loading_text(%{target: {:workflow, _}}, _label), do: I18n.t("Updating...")
  defp loading_text(_intent, label), do: "#{label}..."
end
