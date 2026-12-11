defmodule AshSDUI.Recipe.StateMachine do
  @moduledoc """
  Built-in recipe for resources with a `state_machine` DSL section
  (AshStateMachine, or any extension with the same section shape).

  It is applied to every resource before app recipes and needs no config:

    * the state attribute becomes a badge filter and leaves forms
    * every transition action becomes a row intent that runs in place and is
      visible only when the record's state is in the transition's `from` list
      (`visible_when: {:record, state_attribute, from}`). A `from` of `:*`
      keeps the intent always visible.

  App recipes and declared `sdui` metadata still override what it contributes.
  """

  use AshSDUI.Recipe

  alias AshSDUI.Declaration
  alias AshSDUI.Declaration.Derive

  require Spark.Dsl.Extension

  @impl true
  def match?(resource), do: transitions(resource) != []

  @impl true
  def contribute(declaration, resource) do
    state = state_attribute(resource)

    declaration =
      Declaration.put_field(declaration, state, badge?: true, filter?: true, form?: false)

    resource
    |> transitions()
    |> Enum.group_by(& &1.action, &List.wrap(&1.from))
    |> Enum.reduce(declaration, fn {action, froms}, acc ->
      from = froms |> List.flatten() |> Enum.uniq()
      visible_when = if :* in from, do: nil, else: {:record, state, from}

      Declaration.put_intent(acc, action,
        label: Derive.humanize(action),
        placement: :row,
        target: {:ash_action, action},
        action: action,
        visible_when: visible_when
      )
    end)
  end

  @doc "Returns the transition entities of a resource, or `[]`."
  @spec transitions(module) :: [struct]
  def transitions(resource) do
    Spark.Dsl.Extension.get_entities(resource, [:state_machine, :transitions]) || []
  rescue
    _ -> []
  end

  @doc "Returns the state attribute of a state machine resource (default `:state`)."
  @spec state_attribute(module) :: atom
  def state_attribute(resource) do
    Spark.Dsl.Extension.get_opt(resource, [:state_machine], :state_attribute, :state)
  rescue
    _ -> :state
  end
end
