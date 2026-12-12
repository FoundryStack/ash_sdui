defmodule AshSDUI.FieldRules do
  @moduledoc """
  Evaluates `visible_when`, `editable_when` and `required_when` form rules.

  A rule is `{Mod, :fun}`, `{Mod, :fun, extra_args}` or a 2-arity function,
  called with the field name and a scope map (`:form`, `:parent`, `:context`).
  It returns `true`, `false` or `{false, reason}`.
  """

  def apply(fields, scope) do
    fields
    |> Enum.filter(&(rule(Map.get(&1, :visible_when), &1, scope) == true))
    |> Enum.map(&apply_field(&1, scope))
  end

  def editable(rule, field, scope) do
    case rule(rule, field, scope) do
      true -> {true, nil}
      {false, reason} -> {false, reason}
      _ -> {false, nil}
    end
  end

  defp apply_field(field, scope) do
    {editable?, reason} = editable(Map.get(field, :editable_when), field, scope)

    field
    |> Map.put(:readonly?, Map.get(field, :readonly?) == true or not editable?)
    |> Map.put(:readonly_reason, reason || Map.get(field, :readonly_reason))
    |> Map.put(:required, required?(field, scope))
  end

  defp required?(field, scope) do
    case Map.get(field, :required_when) do
      nil -> field.required
      rule -> field.required == true or rule(rule, field, scope) == true
    end
  end

  defp rule(nil, _field, _scope), do: true
  defp rule(value, _field, _scope) when is_boolean(value), do: value
  defp rule({mod, fun}, field, scope), do: normalize(Kernel.apply(mod, fun, [field.name, scope]))

  defp rule({mod, fun, args}, field, scope),
    do: normalize(Kernel.apply(mod, fun, [field.name, scope | args]))

  defp rule(fun, field, scope) when is_function(fun, 2), do: normalize(fun.(field.name, scope))
  defp rule(_other, _field, _scope), do: true

  defp normalize({false, reason}), do: {false, reason}
  defp normalize(value), do: value == true
end
