defmodule AshSDUIDaisyUI.Helpers do
  @moduledoc """
  Shared plumbing for kit components.

  Every kit component accepts its content three ways, in this order:

    1. a HEEx slot (`inner_block` or a named slot such as `<:actions>`)
    2. SDUI child nodes in the matching region (`children` from `SDUIRoot`)
    3. a plain prop (`text`/`label` for the body, `title`, `actions`, ...)

  so the same function renders from a template and from a layout node.
  """

  use Phoenix.Component

  alias AshSDUIDaisyUI.Catalog

  @html_attrs ~w(id name value type disabled placeholder required checked href target rel role
                 tabindex title for min max step multiple form autocomplete rows cols pattern
                 minlength maxlength readonly accept method action src alt open)a

  @rest_prefixes ["phx-", "data-", "aria-"]

  @body_regions [nil, :default, :content]

  @doc """
  Normalizes assigns for component `name`: guarantees `inner_block`,
  computes `classes` (base class, catalog modifiers, caller `class`), `text`,
  `nodes` (SDUI children of the default region), and `rest` (HTML attributes
  passed through, minus the keys the component sets itself).
  """
  def prepare(assigns, name, handled \\ []) do
    assigns = Map.put_new(assigns, :__changed__, nil)

    assigns
    |> assign_new(:inner_block, fn -> [] end)
    |> assign(:classes, classes(name, assigns))
    |> assign(:text, text(assigns))
    |> assign(:nodes, nodes(assigns))
    |> assign(:rest, rest(assigns, handled))
  end

  @doc "Base class, selected modifier classes, and the caller's `class`."
  def classes(name, assigns) do
    [Catalog.class(name) | Catalog.modifier_classes(name, assigns)] ++
      List.wrap(Map.get(assigns, :class))
  end

  defp text(assigns) do
    case Map.get(assigns, :text) do
      nil -> scalar(Map.get(assigns, :label))
      text -> scalar(text)
    end
  end

  defp scalar(value) when is_binary(value) or is_number(value), do: value
  defp scalar(value) when is_atom(value) and value not in [nil, true, false], do: value
  defp scalar(_value), do: nil

  @doc "SDUI children of the default region."
  def nodes(assigns), do: Enum.flat_map(@body_regions, &region(assigns, &1))

  @doc "SDUI children rendered into `region` (atom or string key)."
  def region(assigns, region) do
    case Map.get(assigns, :children) do
      children when is_map(children) ->
        List.wrap(Map.get(children, region) || string_region(children, region) || [])

      _ ->
        []
    end
  end

  defp string_region(_children, nil), do: nil
  defp string_region(children, region), do: Map.get(children, Atom.to_string(region))

  @doc """
  A named part of a component: slot entries when `key` holds a slot, text when
  it holds a scalar, plus SDUI children of the region with the same name.
  """
  def part(assigns, key) do
    {slot, text} =
      case Map.get(assigns, key) do
        [%{__slot__: _} | _] = slot -> {slot, nil}
        value -> {[], scalar(value)}
      end

    %{slot: slot, text: text, nodes: region(assigns, key)}
  end

  @doc "True when a part has anything to render."
  def part?(%{slot: slot, text: text, nodes: nodes}),
    do: slot != [] or text not in [nil, ""] or nodes != []

  @doc "Items from the `items` prop, normalized to maps with a `label`."
  def items(assigns) do
    assigns
    |> Map.get(:items)
    |> List.wrap()
    |> Enum.map(&item/1)
  end

  def item(%_{} = struct), do: struct |> Map.from_struct() |> item()
  def item(%{} = map), do: Map.put_new(map, :label, Map.get(map, :text))
  def item(value), do: %{label: value}

  @doc "Options from the `options` prop as `{label, value}` pairs."
  def options(assigns) do
    assigns
    |> Map.get(:options)
    |> List.wrap()
    |> Enum.map(fn
      {label, value} -> {label, value}
      %{} = option -> {Map.get(option, :label), Map.get(option, :value, Map.get(option, :label))}
      value -> {value, value}
    end)
  end

  defp rest(assigns, handled) do
    passed =
      for {key, value} <- assigns,
          is_atom(key),
          key not in handled,
          html_attr?(key),
          into: %{},
          do: {key, value}

    case Map.get(assigns, :rest) do
      %{} = rest -> rest |> Map.drop(handled) |> Map.merge(passed)
      _ -> passed
    end
  end

  defp html_attr?(key) when key in @html_attrs, do: true
  defp html_attr?(key), do: String.starts_with?(Atom.to_string(key), @rest_prefixes)

  @doc "Renders a part or the body: slot first, then text, then SDUI nodes."
  attr(:slot, :list, default: [])
  attr(:text, :any, default: nil)
  attr(:nodes, :list, default: [])

  def body(assigns) do
    ~H"""
    <%= if @slot != [] do %>{render_slot(@slot)}<% else %>{@text}<%= for node <- @nodes do %>{node}<% end %><% end %>
    """
  end

  @doc """
  Renders an item as a LiveView link (`navigate`, `patch`, `href`), an event
  button (`event`, optional `value`), or plain text.
  """
  attr(:item, :map, required: true)
  attr(:class, :any, default: nil)
  attr(:rest, :map, default: %{}, doc: "Extra attributes of a link, such as `data-action`")
  slot(:inner_block)

  def item_link(assigns) do
    assigns = assign(assigns, :kind, item_kind(assigns.item))

    ~H"""
    <%= case @kind do %>
      <% :link -> %>
        <.link navigate={@item[:navigate]} patch={@item[:patch]} href={@item[:href]} class={@class} {@rest}>
          {render_slot(@inner_block)}
        </.link>
      <% :event -> %>
        <button type="button" phx-click={@item[:event]} phx-value-value={@item[:value]} class={@class}>
          {render_slot(@inner_block)}
        </button>
      <% :text -> %>
        <span class={@class}>{render_slot(@inner_block)}</span>
    <% end %>
    """
  end

  @doc "How an item renders: `:link`, `:event`, or `:text`."
  def item_kind(item) do
    cond do
      Map.get(item, :navigate) || Map.get(item, :patch) || Map.get(item, :href) -> :link
      Map.get(item, :event) -> :event
      true -> :text
    end
  end
end
