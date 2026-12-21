defmodule AshSDUI.Components.Native do
  @moduledoc """
  Controls that work as plain HTML and are enhanced by LiveView (HTML first, then LiveView,
  then optimistic updates).

  A press or a form is one `<form>`: with the screen's own address (`url`) it carries
  `action` and `method="post"`, the CSRF token and its event in `_event`, and its values as
  hidden fields. Without scripts the browser POSTs it; `ash_sdui_routes/2` routes the POST to
  the same shell, which mounts the screen as for a GET and runs the same `handle_event/3`
  (`AshSDUI.LiveResource.NativePost`). With a socket LiveView sends the same fields to the
  form's `phx-submit`. Without `url` (a component drawn outside a screen) the form has no
  `action` and works through LiveView only.

  Extra attributes on every control form, for example `live_optimistic` hooks, come from
  the application:

      config :ash_sdui, :control_attrs, {MyAppWeb.Controls, :attrs}

  `attrs(control)` gets `%{kind: :press | :form, event:, id:, intent:, subject:, data_action:}`
  (`intent`, `subject` and `data_action` are `nil` for a record form) and returns a keyword
  list or map of attributes.
  """

  use Phoenix.Component

  attr(:url, :string, default: nil, doc: "the screen's own address; nil draws no action")
  attr(:event, :string, required: true)
  attr(:values, :map, default: %{}, doc: "hidden fields: name => value, nil values skipped")
  attr(:id, :string, default: nil)
  attr(:class, :any, default: nil)
  attr(:control, :map, default: %{}, doc: "what `config :ash_sdui, :control_attrs` gets")
  slot(:inner_block)

  @doc "A press: its button in a form that POSTs its event and values to `url`."
  def press(assigns) do
    assigns =
      assign(
        assigns,
        :attrs,
        attrs(Map.merge(%{kind: :press, event: assigns.event, id: assigns.id}, assigns.control))
      )

    ~H"""
    <form
      id={@id}
      action={@url}
      method={@url && "post"}
      phx-submit={@event}
      class={["inline", @class]}
      {@attrs}
    >
      <.fields url={@url} event={@event} values={@values} />
      {render_slot(@inner_block)}
    </form>
    """
  end

  attr(:url, :string, default: nil)
  attr(:event, :string, required: true)
  attr(:values, :map, default: %{})

  @doc "The hidden fields of a native form: the CSRF token, `_event` and `values`."
  def fields(assigns) do
    ~H"""
    <input
      :if={@url}
      type="hidden"
      name="_csrf_token"
      value={Plug.CSRFProtection.get_csrf_token_for(@url)}
    />
    <input :if={@url} type="hidden" name="_event" value={@event} />
    <input
      :for={{name, value} <- @values}
      :if={not is_nil(value)}
      type="hidden"
      name={name}
      value={value}
    />
    """
  end

  @doc "The application's extra attributes for a control (`config :ash_sdui, :control_attrs`)."
  @spec attrs(map) :: list
  def attrs(control) do
    case Application.get_env(:ash_sdui, :control_attrs) do
      {module, function} -> module |> apply(function, [control]) |> Enum.to_list()
      nil -> []
    end
  end

  @doc "The path and query of a LiveView `uri`: the `action` of the screen's forms."
  @spec url(String.t() | nil) :: String.t() | nil
  def url(nil), do: nil

  def url(uri) do
    %URI{path: path, query: query} = URI.parse(uri)
    if query in [nil, ""], do: path || "/", else: (path || "/") <> "?" <> query
  end

  @doc "A stable form id for a press: its `data-action` and record id."
  @spec press_id(String.t(), term) :: String.t()
  def press_id(data_action, id) do
    [String.replace(data_action, ~r/[^\w-]/, "-"), id]
    |> Enum.reject(&is_nil/1)
    |> Enum.join("-")
  end
end
