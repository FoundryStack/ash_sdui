defmodule AshSDUI.LiveResource.Render do
  @moduledoc false

  import Phoenix.Component
  alias AshSDUI.I18n

  alias AshSDUI.Runtime.Errors
  alias AshSDUI.Runtime.RecipeOverrides

  def render_error(assigns, reason) do
    message =
      if Errors.forbidden?(reason),
        do: I18n.t("You are not allowed to view this page."),
        else: I18n.t("This page could not be loaded.")

    assigns = assign(assigns, :message, message)

    ~H"""
    <div role="alert" class="alert alert-error">{@message}</div>
    """
  end

  def render_tree(assigns) do
    ~H"""
    <AshSDUI.Components.SDUIRoot.render
      tree={@__sdui_tree__}
      view={@ash_sdui_view}
      bindings={@ash_sdui_bindings}
      state={@ash_sdui_state}
      context={@ash_sdui_view.context}
      domain={AshSDUI.LiveResource.root_domain(@ash_sdui_resource, @ash_sdui_opts)}
    />
    """
  end

  def render_form(assigns) do
    assigns =
      assigns
      |> assign(
        :content_class,
        RecipeOverrides.recipe_class(assigns.ash_sdui_view, :content)
      )
      # Optional so hosts embedding the generated form can address it; the
      # component omits the attribute entirely when it is nil.
      |> assign_new(:form_id, fn -> nil end)
      |> assign_runtime_defaults()
      |> then(fn assigns ->
        assign(
          assigns,
          :form_intents,
          Enum.filter(assigns.ash_sdui_view.intents, &(&1.placement == :form))
        )
      end)

    ~H"""
    <div class="space-y-6">
      <AshSDUI.Components.RuntimeBanner.render state={@ash_sdui_state} />
      <div
        :for={{kind, message} <- @flash}
        role="alert"
        class={["alert", kind == "error" && "alert-error", kind != "error" && "alert-info"]}
        data-testid={"flash-#{kind}"}
      >
        {message}
      </div>
      <div
        :if={@ash_sdui_presences != []}
        role="status"
        class="alert alert-warning"
        data-testid="presence-banner"
      >
        {I18n.t("Document open for editing: %{names}",
          names: Enum.map_join(@ash_sdui_presences, ", ", & &1.name)
        )}
      </div>
      <AshSDUI.Components.IntentBar.render
        :if={@form_intents != []}
        ui={@ash_sdui_ui}
        view={@ash_sdui_view}
        subject={@subject}
        intents={@form_intents}
        bindings={@ash_sdui_bindings}
        state={@ash_sdui_state}
        context={@ash_sdui_context}
      />
      <AshSDUI.Components.IntentDialog.render dialog={@ash_sdui_intent_dialog} />
      <AshSDUI.Components.RecordForm.render
        id={@form_id}
        form={@form}
        ui={@ash_sdui_ui}
        view={@ash_sdui_view}
        action={@ash_sdui_view.action}
        fields={@ash_sdui_view.fields}
        nested_forms={@ash_sdui_view.nested_forms}
        bindings={@ash_sdui_bindings}
        state={@ash_sdui_state}
        context={@ash_sdui_context}
        class={@content_class}
        line_items_state={@ash_sdui_line_items}
      />
    </div>
    """
  end

  defp assign_runtime_defaults(assigns) do
    assigns
    |> assign_new(:ash_sdui_intent_dialog, fn -> nil end)
    |> assign_new(:ash_sdui_presences, fn -> [] end)
    |> assign_new(:ash_sdui_line_items, fn -> %{} end)
  end

  def render_show(assigns) do
    assigns =
      assigns
      |> assign(:toolbar_hidden?, RecipeOverrides.recipe_hidden?(assigns.ash_sdui_view, :toolbar))
      |> assign(:toolbar_class, RecipeOverrides.recipe_class(assigns.ash_sdui_view, :toolbar))
      |> assign(:content_class, RecipeOverrides.recipe_class(assigns.ash_sdui_view, :content))
      |> assign_runtime_defaults()

    ~H"""
    <div class="space-y-6">
      <AshSDUI.Components.RuntimeBanner.render state={@ash_sdui_state} />
      <AshSDUI.Components.IntentBar.render
        :if={!@toolbar_hidden?}
        ui={@ash_sdui_ui}
        view={@ash_sdui_view}
        subject={@subject}
        intents={@ash_sdui_view.intents}
        bindings={@ash_sdui_bindings}
        state={@ash_sdui_state}
        context={@ash_sdui_context}
        placement={:toolbar}
        class={@toolbar_class}
      />
      <AshSDUI.Components.IntentDialog.render dialog={@ash_sdui_intent_dialog} />
      <AshSDUI.Components.RecordDetail.render
        subject={@subject}
        fields={@ash_sdui_view.fields}
        bindings={@ash_sdui_bindings}
        class={@content_class}
      />
    </div>
    """
  end

  def render_index(assigns) do
    assigns =
      assigns
      |> assign(
        :bulk_actions,
        AshSDUI.LiveResource.BulkActions.presentations(assigns.ash_sdui_ui)
      )
      |> assign(:toolbar_hidden?, RecipeOverrides.recipe_hidden?(assigns.ash_sdui_view, :toolbar))
      |> assign(:toolbar_class, RecipeOverrides.recipe_class(assigns.ash_sdui_view, :toolbar))
      |> assign(:content_class, RecipeOverrides.recipe_class(assigns.ash_sdui_view, :content))
      |> assign_runtime_defaults()

    ~H"""
    <div class="space-y-6">
      <AshSDUI.Components.RuntimeBanner.render state={@ash_sdui_state} />
      <AshSDUI.Components.IntentBar.render
        :if={!@toolbar_hidden?}
        ui={@ash_sdui_ui}
        view={@ash_sdui_view}
        intents={@ash_sdui_view.intents}
        bindings={@ash_sdui_bindings}
        state={@ash_sdui_state}
        context={@ash_sdui_context}
        placement={:toolbar}
        class={@toolbar_class}
      />
      <AshSDUI.Components.SelectionBar.render :if={@bulk_actions != []} state={@ash_sdui_state}>
        <button
          :for={bulk <- @bulk_actions}
          type="button"
          class={["btn btn-sm", bulk.style == :destructive && "btn-error"]}
          phx-click="bulk_action"
          phx-value-name={bulk.name}
          data-confirm={bulk.confirm}
          data-testid="bulk-action"
        >
          {bulk.label}
        </button>
      </AshSDUI.Components.SelectionBar.render>
      <AshSDUI.Components.IntentDialog.render dialog={@ash_sdui_intent_dialog} />
      <AshSDUI.Components.RecordList.render
        records={@records}
        fields={@ash_sdui_view.fields}
        intents={@ash_sdui_view.intents}
        ui={@ash_sdui_ui}
        view={@ash_sdui_view}
        bindings={@ash_sdui_bindings}
        state={@ash_sdui_state}
        context={@ash_sdui_context}
        empty_title={@ash_sdui_view.assigns[:empty_state] || I18n.t("No records")}
        empty_body={@ash_sdui_view.assigns[:empty_state_body]}
        class={@content_class}
      />
    </div>
    """
  end
end
