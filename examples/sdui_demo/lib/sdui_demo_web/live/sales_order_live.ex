defmodule SduiDemoWeb.Live.SalesOrderLive do
  use AshSDUI.LiveResource,
    ui: SduiDemo.Sales.Order,
    view: :edit,
    form_name: "order",
    presence: SduiDemoWeb.Presence,
    pubsub_server: SduiDemo.PubSub

  alias SduiDemo.Sales.{Manager, OrderRules}

  def ash_sdui_context(_params, session, _socket),
    do: %{actor: Manager.get(session["sales_actor"])}

  def ash_sdui_transform_validate_params(_mode, params, socket) do
    case OrderRules.transform(params, socket.assigns.form.source) do
      {params, true, rate} ->
        {params, Phoenix.LiveView.put_flash(socket, :info, "Prices recalculated at rate #{rate}")}

      {params, false, _rate} ->
        params
    end
  end

  def ash_sdui_transform_form_params(_mode, params, socket) do
    {params, _changed?, _rate} = OrderRules.transform(params, socket.assigns.form.source)
    params
  end
end
