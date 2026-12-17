defmodule AshSDUIDaisyUI.Components.DataInput do
  @moduledoc """
  daisyUI data input: calendar, checkbox, fieldset, file input, filter, label,
  radio, range, rating, select, input, textarea, toggle, validator.

  Inputs accept a `field` (`Phoenix.HTML.FormField`, e.g. `@form[:title]`):
  it supplies `name`, `id`, and `value`, and its errors select the `error`
  color unless a `color` is given.
  """

  use Phoenix.Component

  import AshSDUIDaisyUI.Helpers

  @doc """
  Calendar: daisyUI styles the Cally web component (`cally`); the app loads
  the `cally` script. `value` is an ISO date.
  """
  def calendar(assigns) do
    assigns = assigns |> with_field() |> prepare(:calendar, [:value])
    assigns = assign(assigns, :value, Map.get(assigns, :value))

    ~H"""
    <calendar-date
      class={["bg-base-100 border border-base-300 shadow-lg rounded-box" | @classes]}
      value={@value}
      {@rest}
    >
      <span slot="previous" aria-label="Previous">&lsaquo;</span>
      <span slot="next" aria-label="Next">&rsaquo;</span>
      <calendar-month></calendar-month>
    </calendar-date>
    """
  end

  @doc "`checkbox`: submits `\"true\"` when checked."
  def checkbox(assigns), do: check_input(assigns, :checkbox)

  @doc "`toggle`: a checkbox styled as a switch; submits `\"true\"` when checked."
  def toggle(assigns), do: check_input(assigns, :toggle)

  defp check_input(assigns, name) do
    assigns = assigns |> with_field() |> prepare(name, [:type, :value, :checked])

    assigns =
      assign(assigns,
        checked:
          Map.get(assigns, :checked, Map.get(assigns, :value) in [true, "true", "on", 1, "1"]),
        label: part(assigns, :label)
      )

    ~H"""
    <%= if part?(@label) do %>
      <label class="label">
        <input type="checkbox" value="true" checked={@checked} class={@classes} {@rest} />
        <.body {@label} />
      </label>
    <% else %>
      <input type="checkbox" value="true" checked={@checked} class={@classes} {@rest} />
    <% end %>
    """
  end

  @doc "`fieldset`: `legend`, the body (inputs), and a `hint` line."
  def fieldset(assigns) do
    assigns = prepare(assigns, :fieldset)
    assigns = assign(assigns, legend: part(assigns, :legend), hint: part(assigns, :hint))

    ~H"""
    <fieldset class={@classes} {@rest}>
      <legend :if={part?(@legend)} class="fieldset-legend"><.body {@legend} /></legend>
      <%!-- Keep slot change tracking here so a form-only update reaches its inputs. --%>
      <%= if @inner_block == [] do %>
        <.body slot={[]} text={@text} nodes={@nodes} />
      <% else %>
        {render_slot(@inner_block)}
      <% end %>
      <p :if={part?(@hint)} class="label"><.body {@hint} /></p>
    </fieldset>
    """
  end

  @doc "`file-input`."
  def file_input(assigns) do
    assigns = assigns |> with_field() |> prepare(:file_input, [:type, :value])

    ~H"""
    <input type="file" class={@classes} {@rest} />
    """
  end

  @doc "`filter`: radio buttons sharing `name` with a reset button; `value` is selected."
  def filter(assigns) do
    assigns = assigns |> with_field() |> prepare(:filter, [:name, :value])

    assigns =
      assign(assigns,
        name: Map.get(assigns, :name) || "filter",
        value: Map.get(assigns, :value),
        options: options(assigns)
      )

    ~H"""
    <div class={@classes} {@rest}>
      <input class="btn filter-reset" type="radio" name={@name} value="" aria-label="All" />
      <input
        :for={{label, value} <- @options}
        class="btn"
        type="radio"
        name={@name}
        value={value}
        aria-label={label}
        checked={to_string(value) == to_string(@value)}
      />
    </div>
    """
  end

  @doc """
  Label: `floating: true` renders a daisyUI `floating-label` over an input;
  otherwise an `input` wrapper with a `label` prefix. Input attributes pass
  through to the inner input.
  """
  def label(assigns) do
    assigns = assigns |> with_field() |> prepare(:label)
    assigns = assign(assigns, :floating, Map.get(assigns, :floating, false))

    ~H"""
    <%= if @floating do %>
      <label class={["floating-label" | tl(@classes)]}>
        <span><.body slot={@inner_block} text={@text} nodes={@nodes} /></span>
        <input class="input" placeholder={@text} {@rest} />
      </label>
    <% else %>
      <label class={["input" | tl(@classes)]}>
        <span class="label"><.body slot={@inner_block} text={@text} nodes={@nodes} /></span>
        <input {@rest} />
      </label>
    <% end %>
    """
  end

  @doc "`radio`: one radio per option, sharing `name`; `value` is checked."
  def radio(assigns) do
    assigns = assigns |> with_field() |> prepare(:radio, [:name, :value, :type])

    assigns =
      assign(assigns,
        name: Map.get(assigns, :name) || "radio",
        value: Map.get(assigns, :value),
        options: options(assigns)
      )

    ~H"""
    <div class="flex flex-wrap gap-4">
      <label :for={{label, value} <- @options} class="label">
        <input
          type="radio"
          name={@name}
          value={value}
          checked={to_string(value) == to_string(@value)}
          class={@classes}
          {@rest}
        />
        {label}
      </label>
    </div>
    """
  end

  @doc "`range`: `min` 0, `max` 100 by default."
  def range(assigns) do
    assigns = assigns |> with_field() |> prepare(:range, [:type, :min, :max])

    assigns =
      assign(assigns, min: Map.get(assigns, :min, 0), max: Map.get(assigns, :max, 100))

    ~H"""
    <input type="range" min={@min} max={@max} class={@classes} {@rest} />
    """
  end

  @doc "`rating`: `max` stars (5) sharing `name`; `value` is checked."
  def rating(assigns) do
    assigns = assigns |> with_field() |> prepare(:rating, [:name, :value, :max])

    assigns =
      assign(assigns,
        name: Map.get(assigns, :name) || "rating",
        value: Map.get(assigns, :value),
        max: Map.get(assigns, :max, 5)
      )

    ~H"""
    <div class={@classes} {@rest}>
      <input
        :for={star <- 1..@max}
        type="radio"
        name={@name}
        value={star}
        class="mask mask-star-2 bg-warning"
        aria-label={"#{star} star"}
        checked={to_string(star) == to_string(@value)}
      />
    </div>
    """
  end

  @doc "`select`: `options`, optional `prompt`, `multiple`."
  def select(assigns) do
    assigns = assigns |> with_field() |> prepare(:select, [:value, :name, :multiple])
    multiple = Map.get(assigns, :multiple, false)
    name = Map.get(assigns, :name)

    assigns =
      assign(assigns,
        name: if(multiple && name, do: name <> "[]", else: name),
        multiple: multiple,
        selected: Map.get(assigns, :value),
        prompt: Map.get(assigns, :prompt),
        options: options(assigns)
      )

    ~H"""
    <select name={@name} multiple={@multiple} class={@classes} {@rest}>
      <option :if={@prompt} value="">{@prompt}</option>
      {Phoenix.HTML.Form.options_for_select(@options, @selected)}
      <.body slot={@inner_block} nodes={@nodes} />
    </select>
    """
  end

  @doc "`input`: `type` defaults to `text`."
  def input(assigns) do
    assigns = assigns |> with_field() |> prepare(:input, [:type])
    assigns = assign(assigns, :type, Map.get(assigns, :type) || "text")

    ~H"""
    <input type={@type} class={@classes} {@rest} />
    """
  end

  @doc "`textarea`."
  def textarea(assigns) do
    assigns = assigns |> with_field() |> prepare(:textarea, [:value])
    assigns = assign(assigns, :value, Map.get(assigns, :value))

    ~H"""
    <textarea class={@classes} {@rest}>{@value}</textarea>
    """
  end

  @doc "`validator`: an `input` with native constraints and a `validator-hint`."
  def validator(assigns) do
    assigns = assigns |> with_field() |> prepare(:validator, [:type])

    assigns =
      assign(assigns, type: Map.get(assigns, :type) || "text", hint: part(assigns, :hint))

    ~H"""
    <input type={@type} class={["input" | @classes]} {@rest} />
    <p :if={part?(@hint)} class="validator-hint"><.body {@hint} /></p>
    """
  end

  defp with_field(assigns) do
    case Map.get(assigns, :field) do
      %Phoenix.HTML.FormField{} = field ->
        errors = field.errors || []

        assigns
        |> Map.put_new(:name, field.name)
        |> Map.put_new(:id, field.id)
        |> Map.put_new(:value, field.value)
        |> then(fn assigns ->
          if errors != [], do: Map.put_new(assigns, :color, "error"), else: assigns
        end)

      _ ->
        assigns
    end
  end
end
