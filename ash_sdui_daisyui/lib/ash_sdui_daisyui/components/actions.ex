defmodule AshSDUIDaisyUI.Components.Actions do
  @moduledoc "daisyUI actions: button, dropdown, modal, swap, theme controller."

  use Phoenix.Component

  import AshSDUIDaisyUI.Helpers

  @doc "`btn`. A `navigate`, `patch`, or `href` renders a link styled as a button."
  def button(assigns) do
    assigns = prepare(assigns, :button, [:type, :href])

    assigns =
      assigns
      |> assign(:type, Map.get(assigns, :type) || "button")
      |> assign(:target_item, Map.take(assigns, [:navigate, :patch, :href]))

    ~H"""
    <%= if item_kind(@target_item) == :link do %>
      <.item_link item={@target_item} class={@classes} rest={Map.drop(@rest, [:navigate, :patch])}>
        <.body slot={@inner_block} text={@text} nodes={@nodes} />
      </.item_link>
    <% else %>
      <button type={@type} class={@classes} {@rest}>
        <.body slot={@inner_block} text={@text} nodes={@nodes} />
      </button>
    <% end %>
    """
  end

  @doc "`dropdown` on `<details>`: `text` is the trigger, `items` or the body is the menu."
  def dropdown(assigns) do
    assigns = prepare(assigns, :dropdown)
    assigns = assign(assigns, items: items(assigns), trigger: part(assigns, :trigger))

    ~H"""
    <details class={@classes} {@rest}>
      <summary class="btn m-1">
        <%= if part?(@trigger) do %>
          <.body {@trigger} />
        <% else %>
          {@text}
        <% end %>
      </summary>
      <ul class="menu dropdown-content bg-base-100 rounded-box z-1 w-52 p-2 shadow-sm">
        <li :for={item <- @items}>
          <.item_link item={item}>{item.label}</.item_link>
        </li>
        <.body slot={@inner_block} nodes={@nodes} />
      </ul>
    </details>
    """
  end

  @doc """
  `modal` on `<dialog>`. Open it with `modal-open` (`mode: "open"`) from the
  server or `id.showModal()` from the client.
  """
  def modal(assigns) do
    assigns = prepare(assigns, :modal, [:id, :title])

    assigns =
      assign(assigns,
        id: Map.get(assigns, :id),
        title: part(assigns, :title),
        actions: part(assigns, :actions)
      )

    ~H"""
    <dialog id={@id} class={@classes} {@rest}>
      <div class="modal-box">
        <h3 :if={part?(@title)} class="text-lg font-bold"><.body {@title} /></h3>
        <div class="py-4"><.body slot={@inner_block} text={@text} nodes={@nodes} /></div>
        <div :if={part?(@actions)} class="modal-action"><.body {@actions} /></div>
      </div>
      <form method="dialog" class="modal-backdrop">
        <button>close</button>
      </form>
    </dialog>
    """
  end

  @doc "`swap`: `on` and `off` parts toggled by a hidden checkbox."
  def swap(assigns) do
    assigns = prepare(assigns, :swap, [:checked])

    assigns =
      assign(assigns,
        on: part(assigns, :on),
        off: part(assigns, :off),
        checked: Map.get(assigns, :checked, false)
      )

    ~H"""
    <label class={@classes} {@rest}>
      <input type="checkbox" checked={@checked} />
      <div class="swap-on"><.body {@on} /></div>
      <div class="swap-off"><.body {@off} /></div>
    </label>
    """
  end

  @doc """
  `theme-controller`: one theme renders a toggle, several render a join of
  radio buttons. The value is a daisyUI theme name; the app's theme CSS does
  the rest.
  """
  def theme_controller(assigns) do
    assigns = prepare(assigns, :theme_controller, [:name, :value])

    assigns =
      assign(assigns,
        themes: assigns |> Map.get(:themes, []) |> List.wrap(),
        name: Map.get(assigns, :name) || "theme",
        value: Map.get(assigns, :value)
      )

    ~H"""
    <%= if length(@themes) > 1 do %>
      <div class="join" {@rest}>
        <input
          :for={theme <- @themes}
          type="radio"
          name={@name}
          value={theme}
          aria-label={theme}
          checked={theme == @value}
          class={["btn join-item" | @classes]}
        />
      </div>
    <% else %>
      <input
        type="checkbox"
        value={List.first(@themes) || "dark"}
        class={["toggle" | @classes]}
        {@rest}
      />
    <% end %>
    """
  end
end
