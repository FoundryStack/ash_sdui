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
    assigns = assign_runtime_defaults(assigns)

    ~H"""
    <AshSDUI.Components.SDUIRoot.render
      tree={@__sdui_tree__}
      view={@ash_sdui_view}
      bindings={@ash_sdui_bindings}
      state={@ash_sdui_state}
      context={@ash_sdui_view.context}
      domain={AshSDUI.LiveResource.root_domain(@ash_sdui_resource, @ash_sdui_opts)}
    />
    <.intent_dialog dialog={@ash_sdui_intent_dialog} url={@ash_sdui_url} />
    """
  end

  # The action dialog an intent opens, on the generated path and the layout tree alike.
  defp intent_dialog(assigns) do
    ~H"""
    <.semantic_node
      name="AshSDUI.IntentDialog@v1"
      default={AshSDUI.Components.IntentDialog}
      dialog={@dialog}
      url={@url}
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
      # LiveView recovers inputs only for forms with a stable id and phx-change.
      |> assign_new(:form_id, fn -> recovery_id(assigns) end)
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
      <.semantic_node
        name="AshSDUI.RuntimeBanner@v1"
        default={AshSDUI.Components.RuntimeBanner}
        state={@ash_sdui_state}
      />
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
        url={@ash_sdui_url}
      />
      <.intent_dialog dialog={@ash_sdui_intent_dialog} url={@ash_sdui_url} />
      <.semantic_node
        name="AshSDUI.RecordForm@v1"
        default={AshSDUI.Components.RecordForm}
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
        url={@ash_sdui_url}
        class={@content_class}
        line_items_state={@ash_sdui_line_items}
      >
        <:footer>
          <div class="flex justify-end">
            <button type="submit" class="btn btn-primary" phx-disable-with={I18n.t("Saving...")}>
              {I18n.t("Save")}
            </button>
          </div>
        </:footer>
      </.semantic_node>
    </div>
    """
  end

  # Distinct records, nested routes and signed-in contexts must never share
  # recovery targets. A host embedding a form outside the shell owns its id.
  defp recovery_id(%{ash_sdui_top: %{path: path}, ash_sdui_context: context}) do
    scope = {path, identity(context.tenant), identity(context.actor)}
    digest = :crypto.hash(:sha256, :erlang.term_to_binary(scope))
    "ash-sdui-form-" <> Base.url_encode64(digest, padding: false)
  end

  defp recovery_id(_assigns), do: nil

  defp identity(%{__struct__: module, id: id}) when not is_nil(id), do: {module, id}
  defp identity(value), do: value

  defp assign_runtime_defaults(assigns) do
    assigns
    |> assign_new(:ash_sdui_intent_dialog, fn -> nil end)
    |> assign_new(:ash_sdui_presences, fn -> [] end)
    |> assign_new(:ash_sdui_line_items, fn -> %{} end)
    |> assign_new(:list_totals, fn -> %{} end)
    |> assign(:ash_sdui_url, AshSDUI.Components.Native.url(assigns[:ash_sdui_uri]))
  end

  def render_show(assigns) do
    assigns =
      assigns
      |> assign(:toolbar_hidden?, RecipeOverrides.recipe_hidden?(assigns.ash_sdui_view, :toolbar))
      |> assign(:toolbar_class, RecipeOverrides.recipe_class(assigns.ash_sdui_view, :toolbar))
      |> assign(:content_class, RecipeOverrides.recipe_class(assigns.ash_sdui_view, :content))
      |> assign(:detail_sections, AshSDUI.DetailSections.for_resource(assigns.ash_sdui_resource))
      |> assign(
        :card_layout,
        AshSDUI.Sections.card(
          assigns.ash_sdui_ui,
          assigns.ash_sdui_view.fields,
          assigns.ash_sdui_view.state.params || %{}
        )
      )
      |> assign_runtime_defaults()

    ~H"""
    <div class="space-y-6">
      <.semantic_node
        name="AshSDUI.RuntimeBanner@v1"
        default={AshSDUI.Components.RuntimeBanner}
        state={@ash_sdui_state}
      />
      <.semantic_node
        :if={!@toolbar_hidden?}
        name="AshSDUI.IntentBar@v1"
        default={AshSDUI.Components.IntentBar}
        ui={@ash_sdui_ui}
        view={@ash_sdui_view}
        subject={@subject}
        intents={toolbar_intents(@ash_sdui_view.intents, @card_layout)}
        bindings={@ash_sdui_bindings}
        state={@ash_sdui_state}
        context={@ash_sdui_context}
        url={@ash_sdui_url}
        placement={[:toolbar, :row]}
        class={@toolbar_class}
      />
      <.intent_dialog dialog={@ash_sdui_intent_dialog} url={@ash_sdui_url} />
      <.semantic_node
        :if={is_nil(@card_layout)}
        name="AshSDUI.RecordDetail@v1"
        default={AshSDUI.Components.RecordDetail}
        subject={@subject}
        fields={@ash_sdui_view.fields}
        bindings={@ash_sdui_bindings}
        class={@content_class}
      />
      <.card_layout :if={@card_layout} layout={@card_layout} {assigns} />
      <.detail_section
        :for={component <- @detail_sections}
        component={component}
        subject={@subject}
        resource={@ash_sdui_resource}
        ui={@ash_sdui_ui}
        view={@ash_sdui_view}
        bindings={@ash_sdui_bindings}
        state={@ash_sdui_state}
        context={@ash_sdui_context}
      />
    </div>
    """
  end

  def render_index(assigns) do
    assigns =
      assigns
      |> assign(
        :bulk_actions,
        AshSDUI.LiveResource.BulkActions.presentations(
          assigns.ash_sdui_ui,
          assigns.ash_sdui_view.context
        )
      )
      |> assign(:toolbar_hidden?, RecipeOverrides.recipe_hidden?(assigns.ash_sdui_view, :toolbar))
      |> assign(:toolbar_class, RecipeOverrides.recipe_class(assigns.ash_sdui_view, :toolbar))
      |> assign(:content_class, RecipeOverrides.recipe_class(assigns.ash_sdui_view, :content))
      |> assign_runtime_defaults()

    ~H"""
    <div class="space-y-6">
      <.semantic_node
        name="AshSDUI.RuntimeBanner@v1"
        default={AshSDUI.Components.RuntimeBanner}
        state={@ash_sdui_state}
      />
      <.semantic_node
        :if={!@toolbar_hidden?}
        name="AshSDUI.IntentBar@v1"
        default={AshSDUI.Components.IntentBar}
        ui={@ash_sdui_ui}
        view={@ash_sdui_view}
        intents={@ash_sdui_view.intents}
        bindings={@ash_sdui_bindings}
        state={@ash_sdui_state}
        context={@ash_sdui_context}
        url={@ash_sdui_url}
        placement={:toolbar}
        class={@toolbar_class}
      />
      <.semantic_node
        :if={@bulk_actions != []}
        name="AshSDUI.SelectionBar@v1"
        default={AshSDUI.Components.SelectionBar}
        state={@ash_sdui_state}
      >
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
      </.semantic_node>
      <.bulk_post
        :if={@bulk_actions != [] && @ash_sdui_url}
        actions={@bulk_actions}
        url={@ash_sdui_url}
      />
      <.intent_dialog dialog={@ash_sdui_intent_dialog} url={@ash_sdui_url} />
      <.semantic_node
        name="AshSDUI.RecordList@v1"
        default={AshSDUI.Components.RecordList}
        records={@records}
        fields={@ash_sdui_view.fields}
        intents={@ash_sdui_view.intents}
        ui={@ash_sdui_ui}
        view={@ash_sdui_view}
        bindings={@ash_sdui_bindings}
        state={@ash_sdui_state}
        context={@ash_sdui_context}
        url={@ash_sdui_url}
        empty_title={@ash_sdui_view.assigns[:empty_state] || I18n.t("No records")}
        empty_body={@ash_sdui_view.assigns[:empty_state_body]}
        class={@content_class}
        totals={@list_totals}
        selectable?={@bulk_actions != []}
      />
    </div>
    """
  end

  # Bulk actions without scripts: the selection bar only follows a socket's selection, so the
  # page posts the checked rows (`ids[]`, tied to this form) with the action's name. An action
  # with a confirm asks it in a second step.
  defp bulk_post(assigns) do
    ~H"""
    <AshSDUI.Components.Native.press
      id="ash-sdui-bulk"
      url={@url}
      event="bulk_action"
      control={%{intent: nil, subject: nil, data_action: nil}}
    >
      <noscript>
        <div class="flex flex-wrap items-start gap-2">
          <%= for bulk <- @actions do %>
            <details :if={bulk.confirm}>
              <summary class="btn btn-sm">{bulk.label}</summary>
              <p class="text-sm">{bulk.confirm}</p>
              <.bulk_submit bulk={bulk} />
            </details>
            <.bulk_submit :if={!bulk.confirm} bulk={bulk} />
          <% end %>
        </div>
      </noscript>
    </AshSDUI.Components.Native.press>
    """
  end

  defp bulk_submit(assigns) do
    ~H"""
    <button
      type="submit"
      name="name"
      value={@bulk.name}
      class={["btn btn-sm", @bulk.style == :destructive && "btn-error"]}
    >
      {@bulk.label}
    </button>
    """
  end

  # A report (FR-DS-46 to FR-DS-49): the action's filters, the tabs the actor may read, the
  # rows through the list, and cursor paging.
  def render_report(assigns) do
    report = assigns.ash_sdui_view.assigns.report
    params = assigns.ash_sdui_params || %{}

    assigns =
      assigns
      |> assign(:report, report)
      |> assign(:filter_form, to_form(Map.take(params, report.filters), as: :filter))
      |> assign(:cursor?, params["after"] not in [nil, ""])
      |> assign_runtime_defaults()

    ~H"""
    <div class="space-y-6">
      <.semantic_node
        name="AshSDUI.RuntimeBanner@v1"
        default={AshSDUI.Components.RuntimeBanner}
        state={@ash_sdui_state}
      />
      <.form
        :if={@report.fields != []}
        for={@filter_form}
        id="report-filters"
        phx-submit="report"
        class="flex flex-wrap items-end gap-3"
      >
        <fieldset :for={field <- @report.fields} class="fieldset">
          <legend class="fieldset-legend">{field.label}</legend>
          <AshSDUI.Components.FieldInput.render form={@filter_form} field={field} />
        </fieldset>
        <button type="submit" class="btn btn-primary btn-sm" data-action="report.filter">
          {I18n.t("Apply")}
        </button>
      </.form>
      <div :if={@report.tabs != []} role="tablist" class="tabs tabs-border">
        <button
          :for={tab <- @report.tabs}
          type="button"
          role="tab"
          phx-click="report"
          phx-value-tab={tab.name}
          aria-selected={to_string(tab.name == @report.tab)}
          data-action={"tab.#{tab.name}"}
          class={["tab", tab.name == @report.tab && "tab-active"]}
        >
          {tab.label}
        </button>
      </div>
      <div :if={@report_error} role="alert" class="alert alert-error">{@report_error}</div>
      <.semantic_node
        name="AshSDUI.RecordList@v1"
        default={AshSDUI.Components.RecordList}
        records={@records}
        fields={@ash_sdui_view.fields}
        ui={@ash_sdui_ui}
        view={@ash_sdui_view}
        bindings={%{}}
        state={@ash_sdui_state}
        context={@ash_sdui_context}
        empty_title={@ash_sdui_view.assigns[:empty_state] || I18n.t("No records")}
        empty_body={@ash_sdui_view.assigns[:empty_state_body]}
      />
      <div :if={@cursor? or @report_next} class="join">
        <button
          :if={@cursor?}
          type="button"
          class="btn btn-sm join-item"
          phx-click="report"
          phx-value-after=""
          data-action="report.first"
        >
          {I18n.t("First page")}
        </button>
        <button
          :if={@report_next}
          type="button"
          class="btn btn-sm join-item"
          phx-click="report"
          phx-value-after={@report_next}
          data-action="report.next"
        >
          {I18n.t("Next")}
        </button>
      </div>
    </div>
    """
  end

  # Sections and tabs of a card (FR-DS-39): untitled and untabbed groups, then the tab bar
  # and the active tab's groups or related rows.
  defp card_layout(assigns) do
    ~H"""
    <.detail_group :for={group <- @layout.head} group={group} {assigns} />
    <div :if={@layout.tabs != []} role="tablist" class="tabs tabs-border">
      <button
        :for={tab <- @layout.tabs}
        type="button"
        role="tab"
        phx-click="card_tab"
        phx-value-name={tab.name}
        aria-selected={to_string(tab.active?)}
        data-action={"tab.#{tab.name}"}
        class={["tab", tab.active? && "tab-active"]}
      >
        {tab.label}
      </button>
    </div>
    <div :if={@layout.active} role="tabpanel" class="space-y-4" data-tab={@layout.active.name}>
      <.detail_group :for={group <- @layout.active.groups} group={group} {assigns} />
      <.related_rows :if={@layout.active.related} tab={@layout.active} {assigns} />
    </div>
    """
  end

  # Intents a tab names are drawn on that tab, not on the card's toolbar.
  defp toolbar_intents(intents, nil), do: intents

  defp toolbar_intents(intents, layout) do
    on_tabs = Enum.flat_map(layout.tabs, & &1.intents)
    Enum.reject(intents, &(&1.name in on_tabs))
  end

  defp detail_group(assigns) do
    ~H"""
    <section class="space-y-2" data-section={@group.name}>
      <h2 :if={@group.label} class="text-lg font-semibold">{@group.label}</h2>
      <.semantic_node
        name="AshSDUI.RecordDetail@v1"
        default={AshSDUI.Components.RecordDetail}
        subject={@subject}
        fields={@group.fields}
        bindings={@ash_sdui_bindings}
        class={@content_class}
      />
    </section>
    """
  end

  defp related_rows(assigns) do
    relationship = Ash.Resource.Info.relationship(assigns.ash_sdui_resource, assigns.tab.related)
    destination = relationship.destination

    records =
      case assigns.subject && Map.get(assigns.subject, relationship.name) do
        records when is_list(records) -> records
        %{__struct__: _} = record when relationship.cardinality == :one -> [record]
        _not_loaded -> []
      end

    assigns =
      assign(assigns,
        records: records,
        fields: AshSDUI.View.list_fields(destination, destination),
        tab_intents: Enum.filter(assigns.ash_sdui_view.intents, &(&1.name in assigns.tab.intents))
      )

    ~H"""
    <.semantic_node
      :if={@tab_intents != []}
      name="AshSDUI.IntentBar@v1"
      default={AshSDUI.Components.IntentBar}
      ui={@ash_sdui_ui}
      view={@ash_sdui_view}
      subject={@subject}
      intents={@tab_intents}
      bindings={@ash_sdui_bindings}
      state={@ash_sdui_state}
      context={@ash_sdui_context}
      url={@ash_sdui_url}
    />
    <.semantic_node
      name="AshSDUI.RecordList@v1"
      default={AshSDUI.Components.RecordList}
      records={@records}
      fields={@fields}
      bindings={%{}}
      context={@ash_sdui_context}
    />
    """
  end

  defp detail_section(assigns), do: assigns.component.render(Map.delete(assigns, :component))

  # Generated screens render semantic nodes through the registry, so a renderer
  # kit (for example ash_sdui_daisyui) that claims the node name renders it;
  # without a kit the core module renders it.
  defp semantic_node(assigns) do
    module = AshSDUI.Registry.module_for(assigns.name, assigns.default)
    module.render(Map.drop(assigns, [:name, :default]))
  end
end
