defmodule SduiDemoWeb.Live.PaymentCalendarLive do
  use AshSDUI.LiveResource,
    ui: SduiDemo.UI.Resources.PaymentUI,
    view: :index,
    domain: SduiDemo.Treasury

  alias SduiDemo.Treasury.Seed

  def ash_sdui_context(params, _session, _socket) do
    org = params["org"] || Seed.org()

    %{
      actor: Seed.actor(params["as"] || "anna", org),
      assigns: %{
        organization: org,
        accounting_currency: Seed.accounting_currency(org),
        from: Date.from_iso8601!(params["from"] || Seed.demo_from())
      }
    }
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="mx-auto w-full max-w-7xl px-4 py-10 sm:px-6">
      {AshSDUI.LiveResource.render_resource(assigns)}
    </div>
    """
  end
end
