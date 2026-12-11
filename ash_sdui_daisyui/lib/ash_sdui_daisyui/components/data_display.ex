defmodule AshSDUIDaisyUI.Components.DataDisplay do
  @moduledoc """
  daisyUI data display: accordion, avatar, badge, card, carousel, chat,
  collapse, countdown, diff, kbd, list, stat, status, table, timeline.
  """

  use Phoenix.Component

  import AshSDUIDaisyUI.Helpers

  alias AshSDUIDaisyUI.Catalog

  @doc "Accordion: `collapse` items sharing one radio group `name`; `items` hold `title` and `body`."
  def accordion(assigns) do
    assigns = prepare(assigns, :accordion, [:name, :open])

    assigns =
      assign(assigns,
        items: items(assigns),
        name: Map.get(assigns, :name) || "accordion",
        open: Map.get(assigns, :open, 0)
      )

    ~H"""
    <div class="join join-vertical w-full" {@rest}>
      <div
        :for={{item, index} <- Enum.with_index(@items)}
        class={["join-item border border-base-300 bg-base-100" | @classes]}
      >
        <input type="radio" name={@name} checked={index == @open} />
        <div class="collapse-title font-semibold">{item[:title] || item.label}</div>
        <div class="collapse-content text-sm">{item[:body]}</div>
      </div>
    </div>
    """
  end

  @doc "`avatar`: an image `src` or `placeholder` initials."
  def avatar(assigns) do
    assigns = prepare(assigns, :avatar, [:src, :alt])

    assigns =
      assign(assigns,
        src: Map.get(assigns, :src),
        alt: Map.get(assigns, :alt) || "",
        placeholder: Map.get(assigns, :placeholder),
        size_class: Map.get(assigns, :size_class) || "w-12 rounded-full"
      )

    ~H"""
    <div class={[@placeholder && !@src && "avatar-placeholder" | @classes]} {@rest}>
      <div class={[@size_class, @placeholder && !@src && "bg-neutral text-neutral-content"]}>
        <img :if={@src} src={@src} alt={@alt} />
        <span :if={!@src}>{@placeholder}<.body slot={@inner_block} text={@text} nodes={@nodes} /></span>
      </div>
    </div>
    """
  end

  @doc "`badge`."
  def badge(assigns) do
    assigns = prepare(assigns, :badge)

    ~H"""
    <span class={@classes} {@rest}><.body slot={@inner_block} text={@text} nodes={@nodes} /></span>
    """
  end

  @doc "`card`: `figure`, `title`, body, and `actions` parts."
  def card(assigns) do
    assigns = prepare(assigns, :card, [:title])

    assigns =
      assign(assigns,
        figure: part(assigns, :figure),
        image: Map.get(assigns, :image),
        title: part(assigns, :title),
        actions: part(assigns, :actions)
      )

    ~H"""
    <div class={["bg-base-100" | @classes]} {@rest}>
      <figure :if={@image || part?(@figure)}>
        <img :if={@image} src={@image} alt="" />
        <.body {@figure} />
      </figure>
      <div class="card-body">
        <h2 :if={part?(@title)} class="card-title"><.body {@title} /></h2>
        <.body slot={@inner_block} text={@text} nodes={@nodes} />
        <div :if={part?(@actions)} class="card-actions justify-end"><.body {@actions} /></div>
      </div>
    </div>
    """
  end

  @doc "`carousel`: `items` are slides (an `image` or a label); the body adds more."
  def carousel(assigns) do
    assigns = prepare(assigns, :carousel)
    assigns = assign(assigns, :items, items(assigns))

    ~H"""
    <div class={["rounded-box" | @classes]} {@rest}>
      <div :for={item <- @items} class="carousel-item">
        <img :if={item[:image]} src={item[:image]} alt={item.label || ""} />
        <span :if={!item[:image]} class="p-8">{item.label}</span>
      </div>
      <.body slot={@inner_block} nodes={@nodes} />
    </div>
    """
  end

  @doc "`chat`: one message with `image`, `header`, bubble body, and `footer`; `color` styles the bubble."
  def chat(assigns) do
    assigns = prepare(assigns, :chat)

    assigns =
      assign(assigns,
        classes:
          ["chat" | Catalog.modifier_classes(:chat, Map.take(assigns, [:placement]))] ++
            List.wrap(Map.get(assigns, :class)),
        bubble: ["chat-bubble", Catalog.modifier_class(:chat, :color, Map.get(assigns, :color))],
        image: Map.get(assigns, :image),
        header: part(assigns, :header),
        footer: part(assigns, :footer)
      )

    ~H"""
    <div class={@classes} {@rest}>
      <div :if={@image} class="chat-image avatar">
        <div class="w-10 rounded-full"><img src={@image} alt="" /></div>
      </div>
      <div :if={part?(@header)} class="chat-header"><.body {@header} /></div>
      <div class={@bubble}><.body slot={@inner_block} text={@text} nodes={@nodes} /></div>
      <div :if={part?(@footer)} class="chat-footer opacity-50"><.body {@footer} /></div>
    </div>
    """
  end

  @doc "`collapse`: a focusable `title` that reveals the body."
  def collapse(assigns) do
    assigns = prepare(assigns, :collapse, [:title])
    assigns = assign(assigns, :title, part(assigns, :title))

    ~H"""
    <div tabindex="0" class={["bg-base-100 border border-base-300" | @classes]} {@rest}>
      <div class="collapse-title font-semibold"><.body {@title} /></div>
      <div class="collapse-content text-sm">
        <.body slot={@inner_block} text={@text} nodes={@nodes} />
      </div>
    </div>
    """
  end

  @doc """
  `countdown`: each of `values` (0-999) is one animated segment. The `--value`
  custom property is daisyUI's own API, not a color.
  """
  def countdown(assigns) do
    assigns = prepare(assigns, :countdown)

    assigns =
      assign(
        assigns,
        :values,
        assigns |> Map.get(:values, Map.get(assigns, :value)) |> List.wrap()
      )

    ~H"""
    <span class={["font-mono text-2xl" | @classes]} {@rest}>
      <%= for {value, index} <- Enum.with_index(@values) do %>
        <%= if index > 0 do %>:<% end %><span style={"--value:#{value};"} aria-live="polite" aria-label={value}>{value}</span>
      <% end %>
    </span>
    """
  end

  @doc "`diff`: `first` and `second` parts compared with a resizer."
  def diff(assigns) do
    assigns = prepare(assigns, :diff)
    assigns = assign(assigns, first: part(assigns, :first), second: part(assigns, :second))

    ~H"""
    <figure class={["aspect-16/9" | @classes]} tabindex="0" {@rest}>
      <div class="diff-item-1" role="img" tabindex="0">
        <div class="bg-primary text-primary-content grid place-content-center text-4xl font-black">
          <.body {@first} />
        </div>
      </div>
      <div class="diff-item-2" role="img">
        <div class="bg-base-200 grid place-content-center text-4xl font-black">
          <.body {@second} />
        </div>
      </div>
      <div class="diff-resizer"></div>
    </figure>
    """
  end

  @doc "`kbd`."
  def kbd(assigns) do
    assigns = prepare(assigns, :kbd)

    ~H"""
    <kbd class={@classes} {@rest}><.body slot={@inner_block} text={@text} nodes={@nodes} /></kbd>
    """
  end

  @doc "`list`: an optional `title` row, then one `list-row` per item; the body adds rows."
  def list(assigns) do
    assigns = prepare(assigns, :list, [:title])
    assigns = assign(assigns, title: part(assigns, :title), items: items(assigns))

    ~H"""
    <ul class={["bg-base-100 rounded-box shadow-md" | @classes]} {@rest}>
      <li :if={part?(@title)} class="p-4 pb-2 text-xs opacity-60 tracking-wide"><.body {@title} /></li>
      <li :for={item <- @items} class="list-row">
        <div class="list-col-grow">
          <div>{item.label}</div>
          <div :if={item[:description]} class="text-xs opacity-60">{item[:description]}</div>
        </div>
      </li>
      <.body slot={@inner_block} nodes={@nodes} />
    </ul>
    """
  end

  @doc "`stats` with one `stat` per item: `title`, `value`, `desc`, optional `figure`."
  def stat(assigns) do
    assigns = prepare(assigns, :stat)

    items =
      case items(assigns) do
        [] ->
          if Map.has_key?(assigns, :value),
            do: [item(Map.take(assigns, [:title, :value, :desc, :figure]))],
            else: []

        items ->
          items
      end

    assigns = assign(assigns, :items, items)

    ~H"""
    <div class={["shadow" | @classes]} {@rest}>
      <div :for={item <- @items} class="stat">
        <div :if={item[:figure]} class="stat-figure text-primary">{item[:figure]}</div>
        <div class="stat-title">{item[:title] || item.label}</div>
        <div class="stat-value">{item[:value]}</div>
        <div :if={item[:desc]} class="stat-desc">{item[:desc]}</div>
      </div>
      <.body slot={@inner_block} nodes={@nodes} />
    </div>
    """
  end

  @doc "`status`: a small semantic dot; give it an `aria-label`."
  def status(assigns) do
    assigns = prepare(assigns, :status)
    assigns = assign(assigns, :label, Map.get(assigns, :"aria-label") || "status")

    ~H"""
    <span aria-label={@label} class={@classes} {Map.delete(@rest, :"aria-label")}></span>
    """
  end

  @doc """
  `table`: `columns` (`key` and `label`) and `rows` (maps or structs), or a
  body slot with your own `<thead>`/`<tbody>`.
  """
  def table(assigns) do
    assigns = prepare(assigns, :table, [:rows])

    assigns =
      assign(assigns,
        columns: assigns |> Map.get(:columns, []) |> Enum.map(&item/1),
        rows: assigns |> Map.get(:rows, []) |> List.wrap()
      )

    ~H"""
    <div class="overflow-x-auto rounded-box border border-base-300 bg-base-100">
      <table class={@classes} {@rest}>
        <thead :if={@columns != []}>
          <tr><th :for={column <- @columns}>{column.label}</th></tr>
        </thead>
        <tbody :if={@rows != []}>
          <tr :for={row <- @rows}>
            <td :for={column <- @columns}>{cell(row, column[:key])}</td>
          </tr>
        </tbody>
        <.body slot={@inner_block} nodes={@nodes} />
      </table>
    </div>
    """
  end

  defp cell(%_{} = row, key), do: cell(Map.from_struct(row), key)
  defp cell(%{} = row, key), do: Map.get(row, key, Map.get(row, to_string(key)))
  defp cell(_row, _key), do: nil

  @doc "`timeline`: items with `start` (time), `title`, optional `body`; `vertical` by default."
  def timeline(assigns) do
    assigns =
      assigns
      |> Map.put_new(:direction, "vertical")
      |> prepare(:timeline)

    assigns = assign(assigns, :items, items(assigns))

    ~H"""
    <ul class={@classes} {@rest}>
      <li :for={{item, index} <- Enum.with_index(@items)}>
        <hr :if={index > 0} />
        <div :if={item[:start]} class="timeline-start">{item[:start]}</div>
        <div class="timeline-middle"><span class="status status-primary"></span></div>
        <div class="timeline-end timeline-box">
          <div class="font-medium">{item[:title] || item.label}</div>
          <div :if={item[:body]} class="text-sm opacity-70">{item[:body]}</div>
        </div>
        <hr :if={index < length(@items) - 1} />
      </li>
    </ul>
    """
  end
end
