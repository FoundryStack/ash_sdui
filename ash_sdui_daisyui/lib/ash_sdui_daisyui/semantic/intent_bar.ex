defmodule AshSDUIDaisyUI.Semantic.IntentBar do
  @moduledoc """
  `AshSDUI.IntentBar@v1` as daisyUI buttons. Which intents show and how each
  behaves come from core (`AshSDUI.Components.IntentBar.resolve_intents/1`,
  `AshSDUI.Intent.presentation/3`); the kit maps intent `style` to a button.
  """

  use AshSDUIDaisyUI.Semantic, name: "AshSDUI.IntentBar@v1"

  alias AshSDUI.Components.IntentBar, as: CoreIntentBar
  alias AshSDUI.Components.Native, as: CoreNative
  alias AshSDUIDaisyUI.Components.{Actions, Feedback}

  def render(assigns) do
    assigns =
      defaults(assigns,
        ui: nil,
        subject: nil,
        context: nil,
        intents: nil,
        bindings: %{},
        state: nil,
        overrides: %{},
        placement: nil,
        url: nil,
        class: nil
      )

    assigns = assign(assigns, :intents, CoreIntentBar.resolve_intents(assigns))

    ~H"""
    <div class={["flex flex-wrap justify-end gap-2", @class]} data-testid="intent-bar">
      <.intent
        :for={intent <- @intents}
        intent={intent}
        subject={@subject}
        ui={@ui}
        context={@context}
        state={@state}
        bindings={@bindings}
        override={Map.get(@overrides, intent.name, %{})}
        data_action={AshSDUI.Intent.data_action(intent.name, @ui)}
        url={@url}
      />
    </div>
    """
  end

  defp intent(assigns) do
    %{intent: intent, subject: subject, override: override} = assigns

    presentation =
      AshSDUI.Intent.presentation(intent, subject,
        override: override,
        bindings: assigns.bindings,
        state: assigns.state,
        ui: assigns.ui,
        context: assigns.context
      )

    label = CoreIntentBar.label(intent)

    assigns =
      assign(assigns,
        label: label,
        loading?: presentation.loading?,
        kind: presentation.kind,
        attrs:
          presentation
          |> attrs(intent, subject, override, label)
          |> stable(assigns.data_action, presentation)
      )

    ~H"""
    <CoreNative.press
      :if={@attrs && @kind == :intent}
      url={@url}
      event="intent"
      values={CoreIntentBar.press_values(@intent, @subject, @override)}
      id={CoreIntentBar.press_id(@data_action, @subject, @override)}
      control={%{intent: @intent, subject: @subject, data_action: @data_action}}
    >
      <.control attrs={@attrs} loading?={@loading?} label={@label} />
    </CoreNative.press>
    <.control :if={@attrs && @kind != :intent} attrs={@attrs} loading?={@loading?} label={@label} />
    """
  end

  defp control(assigns) do
    ~H"""
    <Actions.button {@attrs}>
      <Feedback.loading :if={@loading?} size="xs" />
      {@label}
    </Actions.button>
    """
  end

  defp attrs(%{hidden?: true}, _, _, _, _), do: nil

  defp attrs(%{kind: kind} = presentation, intent, subject, override, label)
       when kind in [:link, :event, :submit, :intent] do
    presentation
    |> behavior(intent, subject, override, label)
    |> Map.merge(style(Map.get(intent, :style)))
    |> Map.merge(%{
      size: "sm",
      mode: if(presentation.enabled?, do: nil, else: "disabled"),
      class: override[:class],
      "aria-busy": presentation.loading?
    })
  end

  defp attrs(_presentation, _intent, _subject, _override, _label), do: nil

  # The same stable attributes as the core bar: tests and analytics find a control by
  # `data-action`, and a disabled one says why.
  defp stable(nil, _data_action, _presentation), do: nil

  defp stable(attrs, data_action, presentation) do
    Map.merge(attrs, %{
      "data-action": data_action,
      "data-disabled-reason": presentation.reason
    })
  end

  defp behavior(%{kind: :link} = presentation, intent, _subject, _override, _label) do
    target_key =
      case Map.get(intent, :target) do
        {:patch, _} -> :patch
        _ -> :navigate
      end

    %{target_key => presentation.to, "aria-disabled": to_string(not presentation.enabled?)}
  end

  # An intent press is the submit button of its form (`AshSDUI.Components.Native.press/1`).
  defp behavior(%{kind: :intent} = presentation, intent, _subject, _override, label) do
    %{
      type: "submit",
      "phx-disable-with": CoreIntentBar.loading_text(intent, label),
      "data-confirm": !match?({:ash_action, _}, Map.get(intent, :target)) && presentation.confirm,
      disabled: !presentation.enabled?
    }
  end

  defp behavior(%{kind: :submit} = presentation, intent, _subject, _override, label) do
    %{
      type: "submit",
      "phx-disable-with": CoreIntentBar.loading_text(intent, label),
      disabled: !presentation.enabled?
    }
  end

  defp behavior(%{kind: :event} = presentation, intent, subject, override, label) do
    %{
      type: "button",
      "phx-click": presentation.event,
      "phx-value-id": override[:id] || (subject && Map.get(subject, :id)),
      "phx-disable-with": CoreIntentBar.loading_text(intent, label),
      # An action intent asks in its dialog, as in the core bar.
      "data-confirm": !match?({:ash_action, _}, Map.get(intent, :target)) && presentation.confirm,
      disabled: !presentation.enabled?
    }
  end

  defp style(:primary), do: %{color: "primary"}
  defp style(:destructive), do: %{color: "error", style: "outline"}
  defp style(:info), do: %{color: "info", style: "outline"}
  defp style(_secondary_or_default), do: %{style: "ghost"}
end
