defmodule AshSDUIDaisyUI.Components.Mockup do
  @moduledoc "daisyUI mockups: browser, code, phone, window."

  use Phoenix.Component

  import AshSDUIDaisyUI.Helpers

  @doc "`mockup-browser`: a toolbar with `url` over the body."
  def mockup_browser(assigns) do
    assigns = prepare(assigns, :mockup_browser)
    assigns = assign(assigns, :url, Map.get(assigns, :url))

    ~H"""
    <div class={["border border-base-300 w-full" | @classes]} {@rest}>
      <div class="mockup-browser-toolbar">
        <div class="input">{@url}</div>
      </div>
      <div class="grid place-content-center border-t border-base-300 h-80">
        <.body slot={@inner_block} text={@text} nodes={@nodes} />
      </div>
    </div>
    """
  end

  @doc "`mockup-code`: one `<pre>` per line; a line is a string or `%{prefix:, text:}`."
  def mockup_code(assigns) do
    assigns = prepare(assigns, :mockup_code)

    lines =
      assigns
      |> Map.get(:lines, [])
      |> List.wrap()
      |> Enum.with_index(1)
      |> Enum.map(fn
        {%{} = line, index} -> {Map.get(line, :prefix, index), Map.get(line, :text)}
        {line, index} -> {index, line}
      end)

    assigns = assign(assigns, :lines, lines)

    ~H"""
    <div class={["w-full" | @classes]} {@rest}>
      <pre :for={{prefix, line} <- @lines} data-prefix={prefix}><code>{line}</code></pre>
      <.body slot={@inner_block} nodes={@nodes} />
    </div>
    """
  end

  @doc "`mockup-phone`: the body is the display."
  def mockup_phone(assigns) do
    assigns = prepare(assigns, :mockup_phone)

    ~H"""
    <div class={@classes} {@rest}>
      <div class="mockup-phone-camera"></div>
      <div class="mockup-phone-display grid place-content-center bg-base-200">
        <.body slot={@inner_block} text={@text} nodes={@nodes} />
      </div>
    </div>
    """
  end

  @doc "`mockup-window`."
  def mockup_window(assigns) do
    assigns = prepare(assigns, :mockup_window)

    ~H"""
    <div class={["border border-base-300 w-full" | @classes]} {@rest}>
      <div class="grid place-content-center h-80">
        <.body slot={@inner_block} text={@text} nodes={@nodes} />
      </div>
    </div>
    """
  end
end
