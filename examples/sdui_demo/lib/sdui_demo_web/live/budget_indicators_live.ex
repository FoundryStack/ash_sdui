defmodule SduiDemoWeb.Live.BudgetIndicatorsLive do
  use AshSDUI.LiveResource,
    ui: SduiDemo.UI.Resources.BudgetUI,
    view: :show,
    domain: SduiDemo.Budgeting,
    assigns: %{grid: SduiDemo.UI.Grids.BudgetIndicators}

  def ash_sdui_context(params, _session, _socket),
    do: %{actor: SduiDemo.Treasury.Seed.actor(params["as"] || "anna")}

  @impl true
  def render(assigns) do
    ~H"""
    <div class="mx-auto w-full max-w-7xl px-4 py-10 sm:px-6">
      {AshSDUI.LiveResource.render_resource(assigns)}
    </div>
    """
  end
end
