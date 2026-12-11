defmodule AshSDUI.Flow do
  @moduledoc """
  A declared cross-screen flow (a wizard) as data (FR-DS-26).

  Most flows need no declaration: "create based on" intents and state machine
  transitions are derived. Declare a flow when the business wants a guided
  sequence of screens:

      defmodule MyApp.Flows.Checkout do
        use AshSDUI.Flow,
          name: :checkout,
          title: "Checkout",
          steps: [
            order: [resource: MyApp.Shop.Order, mode: :new],
            payment: [
              resource: MyApp.Shop.Payment,
              mode: :new,
              carry: [order_id: {:step, :order, :id}]
            ]
          ]
      end

      # router
      ash_sdui_routes MyApp.Shop, flows: [MyApp.Flows.Checkout]

  The flow lives at `/_flow/checkout/STEP`. Its progress is in the query
  string (`?f[order]=ID`), so a flow survives reloads and can be linked. Saving
  a step patches to the next one. `carry` presets the step's form from records
  saved in earlier steps (`{:step, name, field}`).
  """

  defmodule Step do
    @moduledoc "One step of an `AshSDUI.Flow`."
    defstruct [:name, :resource, mode: :new, carry: [], title: nil]

    @type t :: %__MODULE__{
            name: atom,
            resource: module,
            mode: :new,
            carry: keyword({:step, atom, atom}),
            title: String.t() | nil
          }
  end

  defstruct [:name, :title, steps: []]

  @type t :: %__MODULE__{name: atom, title: String.t() | nil, steps: [Step.t()]}

  defmacro __using__(opts) do
    quote bind_quoted: [opts: opts] do
      @ash_sdui_flow AshSDUI.Flow.new(opts)

      @doc false
      def __ash_sdui_flow__, do: @ash_sdui_flow
    end
  end

  @doc "Builds a flow from `name:`, `title:`, and `steps:` (a keyword list of step options)."
  @spec new(keyword) :: t
  def new(opts) do
    steps =
      opts
      |> Keyword.fetch!(:steps)
      |> Enum.map(fn {name, step_opts} ->
        mode = Keyword.get(step_opts, :mode, :new)

        unless mode == :new do
          raise ArgumentError, "AshSDUI.Flow steps support mode: :new, got #{inspect(mode)}"
        end

        struct!(Step, [name: name] ++ step_opts)
      end)

    %__MODULE__{name: Keyword.fetch!(opts, :name), title: Keyword.get(opts, :title), steps: steps}
  end

  @doc "Returns the flow struct of a flow module, or the struct itself."
  @spec fetch!(module | t) :: t
  def fetch!(%__MODULE__{} = flow), do: flow
  def fetch!(module) when is_atom(module), do: module.__ash_sdui_flow__()

  @doc "Finds a step by name (string or atom)."
  @spec step(t, String.t() | atom) :: {:ok, Step.t()} | :error
  def step(%__MODULE__{steps: steps}, name) do
    case Enum.find(steps, &(to_string(&1.name) == to_string(name))) do
      nil -> :error
      step -> {:ok, step}
    end
  end

  @doc """
  Returns the form preset of a step from the flow progress in `params`
  (`%{"f" => %{"order" => "O1"}}`).
  """
  @spec defaults(t, atom, map) :: map
  def defaults(%__MODULE__{} = flow, step_name, params) do
    {:ok, step} = step(flow, step_name)
    progress = progress(params)

    step.carry
    |> Enum.flat_map(fn {field, {:step, from, :id}} ->
      case Map.get(progress, to_string(from)) do
        nil -> []
        value -> [{to_string(field), value}]
      end
    end)
    |> Map.new()
  end

  @doc """
  Returns the path of the step after `step_name` once `record` is saved, or
  `nil` after the last step.
  """
  @spec next_path(t, String.t(), atom, map, map) :: String.t() | nil
  def next_path(%__MODULE__{} = flow, base, step_name, record, params) do
    index = Enum.find_index(flow.steps, &(&1.name == step_name))

    case Enum.at(flow.steps, index + 1) do
      nil ->
        nil

      next ->
        progress = Map.put(progress(params), to_string(step_name), to_string(record.id))
        query = Plug.Conn.Query.encode(%{"f" => progress})
        AshSDUI.Routes.join(base, "_flow/#{flow.name}/#{next.name}") <> "?" <> query
    end
  end

  defp progress(params) do
    case Map.get(params || %{}, "f") do
      progress when is_map(progress) -> progress
      _ -> %{}
    end
  end
end
