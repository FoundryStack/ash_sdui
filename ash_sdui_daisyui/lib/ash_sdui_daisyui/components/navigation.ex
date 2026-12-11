defmodule AshSDUIDaisyUI.Components.Navigation do
  @moduledoc """
  daisyUI navigation: breadcrumbs, dock, link, menu, navbar, pagination,
  steps, tab.

  Items take `label` plus one of `navigate`, `patch`, `href` (a LiveView
  link) or `event` and `value` (a `phx-click` button).
  """

  use Phoenix.Component
  import Phoenix.Component, except: [link: 1]

  import AshSDUIDaisyUI.Helpers

  alias AshSDUIDaisyUI.Catalog

  @doc "`breadcrumbs`."
  def breadcrumbs(assigns) do
    assigns = prepare(assigns, :breadcrumbs)
    assigns = assign(assigns, :items, items(assigns))

    ~H"""
    <div class={["text-sm" | @classes]} {@rest}>
      <ul>
        <li :for={item <- @items}><.item_link item={item}>{item.label}</.item_link></li>
        <.body slot={@inner_block} nodes={@nodes} />
      </ul>
    </div>
    """
  end

  @doc "`dock`: items with `label`, `active`, and a link or event."
  def dock(assigns) do
    assigns = prepare(assigns, :dock)
    assigns = assign(assigns, :items, items(assigns))

    ~H"""
    <div class={@classes} {@rest}>
      <.item_link :for={item <- @items} item={item} class={item[:active] && "dock-active"}>
        <span class="dock-label">{item.label}</span>
      </.item_link>
      <.body slot={@inner_block} nodes={@nodes} />
    </div>
    """
  end

  @doc "`link`: a LiveView link (`navigate`, `patch`, `href`) styled by daisyUI."
  def link(assigns) do
    assigns = prepare(assigns, :link, [:href])
    assigns = assign(assigns, :target_item, Map.take(assigns, [:navigate, :patch, :href]))

    ~H"""
    <.item_link item={Map.put_new(@target_item, :href, "#")} class={@classes}>
      <.body slot={@inner_block} text={@text} nodes={@nodes} />
    </.item_link>
    """
  end

  @doc "`menu`: optional `title`, items with `active` and `disabled`."
  def menu(assigns) do
    assigns = prepare(assigns, :menu, [:title])
    assigns = assign(assigns, title: part(assigns, :title), items: items(assigns))

    ~H"""
    <ul class={["bg-base-200 rounded-box" | @classes]} {@rest}>
      <li :if={part?(@title)} class="menu-title"><.body {@title} /></li>
      <li :for={item <- @items} class={item[:disabled] && "menu-disabled"}>
        <.item_link item={item} class={item[:active] && "menu-active"}>{item.label}</.item_link>
      </li>
      <.body slot={@inner_block} nodes={@nodes} />
    </ul>
    """
  end

  @doc "`navbar`: `start`, `center`, and `end` parts (slots, regions, or text)."
  def navbar(assigns) do
    assigns = prepare(assigns, :navbar)

    assigns =
      assign(assigns,
        navbar_start: part(assigns, :start),
        navbar_center: part(assigns, :center),
        navbar_end: part(assigns, :end)
      )

    ~H"""
    <div class={["bg-base-100 shadow-sm" | @classes]} {@rest}>
      <div class="navbar-start"><.body {@navbar_start} /></div>
      <div :if={part?(@navbar_center)} class="navbar-center"><.body {@navbar_center} /></div>
      <div class="navbar-end"><.body {@navbar_end} /></div>
      <.body slot={@inner_block} nodes={@nodes} />
    </div>
    """
  end

  @doc """
  Pagination as a daisyUI `join` of buttons. `pages` is a count or a list of
  labels; `current` is 1-based; each button sends `event` (default
  `"paginate"`) with `phx-value-value` set to its page.
  """
  def pagination(assigns) do
    assigns = prepare(assigns, :pagination)

    pages =
      case Map.get(assigns, :pages, 1) do
        count when is_integer(count) -> Enum.to_list(1..max(count, 1))
        pages -> List.wrap(pages)
      end

    assigns =
      assign(assigns,
        pages: Enum.with_index(pages, 1),
        current: Map.get(assigns, :current, 1),
        event: Map.get(assigns, :event) || "paginate"
      )

    ~H"""
    <div class={@classes} {@rest}>
      <button
        :for={{page, index} <- @pages}
        type="button"
        phx-click={@event}
        phx-value-value={index}
        class={["join-item btn", index == @current && "btn-active"]}
        aria-current={index == @current && "page"}
      >
        {page}
      </button>
    </div>
    """
  end

  @doc "`steps`: items up to `current` (0-based) take the `color` step class."
  def steps(assigns) do
    assigns = prepare(assigns, :steps)

    assigns =
      assign(assigns,
        classes:
          ["steps" | Catalog.modifier_classes(:steps, Map.take(assigns, [:direction]))] ++
            List.wrap(Map.get(assigns, :class)),
        items: items(assigns),
        current: Map.get(assigns, :current, 0),
        step_class:
          Catalog.modifier_class(:steps, :color, Map.get(assigns, :color)) || "step-primary"
      )

    ~H"""
    <ul class={@classes} {@rest}>
      <li
        :for={{item, index} <- Enum.with_index(@items)}
        class={["step", index <= @current && @step_class]}
      >
        {item.label}
      </li>
    </ul>
    """
  end

  @doc "Tabs: `tabs` container with one `tab` per item; `active` marks `tab-active`."
  def tab(assigns) do
    assigns = prepare(assigns, :tab)
    assigns = assign(assigns, :items, items(assigns))

    ~H"""
    <div role="tablist" class={@classes} {@rest}>
      <.item_link
        :for={item <- @items}
        item={item}
        class={["tab", item[:active] && "tab-active", item[:disabled] && "tab-disabled"]}
      >
        {item.label}
      </.item_link>
      <.body slot={@inner_block} nodes={@nodes} />
    </div>
    """
  end
end
