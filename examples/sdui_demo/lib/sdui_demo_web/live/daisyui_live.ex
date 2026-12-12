defmodule SduiDemoWeb.Live.DaisyUILive do
  use SduiDemoWeb, :live_view

  alias AshSDUI.Layout.Builder

  @impl true
  def mount(_params, _session, socket) do
    {:ok, assign(socket, :tree, Builder.to_tree(sdui_card()))}
  end

  # A layout node can name any kit component; children land in the body or
  # in the part their region names.
  defp sdui_card do
    Builder.node("DaisyUI.Card@v1",
      id: "daisyui-card",
      static_props: %{title: "Named by an SDUI node", style: "border"},
      children: [
        Builder.node("DaisyUI.Alert@v1",
          id: "daisyui-alert",
          static_props: %{color: "info", text: "Rendered from a layout tree."}
        ),
        Builder.node("DaisyUI.Button@v1",
          id: "daisyui-button",
          region: :actions,
          static_props: %{text: "Action", color: "primary"}
        )
      ]
    )
  end

  @impl true
  def render(assigns) do
    ~H"""
    <div class="mx-auto max-w-7xl space-y-8">
      <header class="space-y-2">
        <p class="text-sm font-medium uppercase tracking-widest text-primary">ash_sdui_daisyui</p>
        <h1 class="text-3xl font-semibold">Every daisyUI 5 component</h1>
        <p class="max-w-3xl opacity-70">
          Each tile renders through its SDUI node (<code>DaisyUI.&lt;Name&gt;@v1</code>). The theme restyles all of them.
        </p>
      </header>

      <AshSDUI.Components.SDUIRoot.render tree={@tree} />

      <AshSDUIDaisyUI.Gallery.render />
    </div>
    """
  end
end
