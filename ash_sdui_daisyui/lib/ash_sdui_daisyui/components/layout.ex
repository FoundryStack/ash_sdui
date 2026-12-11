defmodule AshSDUIDaisyUI.Components.Layout do
  @moduledoc """
  daisyUI layout: divider, drawer, footer, hero, indicator, join, mask, stack.
  """

  use Phoenix.Component

  import AshSDUIDaisyUI.Helpers

  alias AshSDUIDaisyUI.Catalog

  @doc "`divider` with optional text."
  def divider(assigns) do
    assigns = prepare(assigns, :divider)

    ~H"""
    <div class={@classes} {@rest}><.body slot={@inner_block} text={@text} nodes={@nodes} /></div>
    """
  end

  @doc """
  `drawer`: the body is the page, `side` the sidebar. `id` links the toggle;
  open it with a `<label for={id}>` or `mode: "open"`.
  """
  def drawer(assigns) do
    assigns = prepare(assigns, :drawer, [:id])

    assigns =
      assign(assigns, id: Map.get(assigns, :id) || "drawer", side: part(assigns, :side))

    ~H"""
    <div class={@classes} {@rest}>
      <input id={@id} type="checkbox" class="drawer-toggle" />
      <div class="drawer-content"><.body slot={@inner_block} text={@text} nodes={@nodes} /></div>
      <div class="drawer-side">
        <label for={@id} aria-label="close sidebar" class="drawer-overlay"></label>
        <div class="bg-base-200 min-h-full w-80 p-4"><.body {@side} /></div>
      </div>
    </div>
    """
  end

  @doc "`footer`."
  def footer(assigns) do
    assigns = prepare(assigns, :footer)

    ~H"""
    <footer class={["bg-neutral text-neutral-content p-10" | @classes]} {@rest}>
      <.body slot={@inner_block} text={@text} nodes={@nodes} />
    </footer>
    """
  end

  @doc "`hero`: `title`, body text, and `actions`; `image` adds an overlay background."
  def hero(assigns) do
    assigns = prepare(assigns, :hero, [:title])

    assigns =
      assign(assigns,
        title: part(assigns, :title),
        actions: part(assigns, :actions),
        image: Map.get(assigns, :image)
      )

    ~H"""
    <div
      class={["bg-base-200 min-h-64 rounded-box" | @classes]}
      style={@image && "background-image: url(#{@image});"}
      {@rest}
    >
      <div :if={@image} class="hero-overlay"></div>
      <div class="hero-content text-center">
        <div class="max-w-md">
          <h1 :if={part?(@title)} class="text-4xl font-bold"><.body {@title} /></h1>
          <p class="py-4"><.body slot={@inner_block} text={@text} nodes={@nodes} /></p>
          <.body {@actions} />
        </div>
      </div>
    </div>
    """
  end

  @doc "`indicator`: the `item` part (a badge by default) placed by `horizontal`/`vertical`."
  def indicator(assigns) do
    assigns = prepare(assigns, :indicator)

    assigns =
      assign(assigns,
        item: part(assigns, :item),
        root_class: ["indicator" | List.wrap(Map.get(assigns, :class))],
        item_class: [
          "indicator-item badge badge-secondary"
          | Catalog.modifier_classes(:indicator, assigns)
        ]
      )

    ~H"""
    <div class={@root_class} {@rest}>
      <span class={@item_class}><.body {@item} /></span>
      <div class="bg-base-300 grid h-32 w-32 place-items-center">
        <.body slot={@inner_block} text={@text} nodes={@nodes} />
      </div>
    </div>
    """
  end

  @doc "`join`: `items` render as `join-item` buttons; slotted children add `join-item` themselves."
  def join(assigns) do
    assigns = prepare(assigns, :join)
    assigns = assign(assigns, :items, items(assigns))

    ~H"""
    <div class={@classes} {@rest}>
      <.item_link :for={item <- @items} item={item} class={["btn join-item", item[:active] && "btn-active"]}>
        {item.label}
      </.item_link>
      <.body slot={@inner_block} nodes={@nodes} />
    </div>
    """
  end

  @doc "`mask`: an `src` image or a box with the body, clipped to `shape`."
  def mask(assigns) do
    assigns = prepare(assigns, :mask, [:src, :alt])
    assigns = assign(assigns, src: Map.get(assigns, :src), alt: Map.get(assigns, :alt) || "")

    ~H"""
    <%= if @src do %>
      <img class={@classes} src={@src} alt={@alt} {@rest} />
    <% else %>
      <div class={["grid place-items-center" | @classes]} {@rest}>
        <.body slot={@inner_block} text={@text} nodes={@nodes} />
      </div>
    <% end %>
    """
  end

  @doc "`stack`: `items` (or children) stacked on top of each other."
  def stack(assigns) do
    assigns = prepare(assigns, :stack)
    assigns = assign(assigns, :items, items(assigns))

    ~H"""
    <div class={["h-20 w-32" | @classes]} {@rest}>
      <div
        :for={item <- @items}
        class="bg-primary text-primary-content grid place-content-center rounded-box"
      >
        {item.label}
      </div>
      <.body slot={@inner_block} nodes={@nodes} />
    </div>
    """
  end
end
