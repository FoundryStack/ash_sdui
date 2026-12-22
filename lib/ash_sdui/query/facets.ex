defmodule AshSDUI.Query.Facets do
  @moduledoc """
  Disjunctive facets over a complete, authorized set of projected rows.
  Never apply to just one page of a remote query. The caller owns projection,
  access checks, ordering and rendering. No identifiers are turned into atoms.

  Each group is OR, groups are AND. Tab counts ignore the active tab.
  Counts for a field ignore just that field inside the active tab. A row
  that misses two groups cannot contribute to any count.
  """

  def run(rows, opts) do
    fields = Keyword.fetch!(opts, :fields)
    active = Keyword.fetch!(opts, :active)
    tabs = Keyword.fetch!(opts, :tabs)
    include? = Keyword.get(opts, :include?, fn _ -> true end)
    tab? = Keyword.fetch!(opts, :tab?)
    filters = for {key, values} <- Keyword.fetch!(opts, :filters), do: {key, MapSet.new(values)}
    state = %{rows: [], counts: Map.new(tabs, &{&1, 0}), facets: Map.new(fields, &{&1, %{}})}

    rows
    |> Enum.reduce(state, fn row, acc ->
      if include?.(row) do
        case mismatch(row, filters, :none) do
          :none ->
            matched = Enum.filter(tabs, &tab?.(row, &1))
            counts = Enum.reduce(matched, acc.counts, &increment(&2, &1))
            acc = %{acc | counts: counts}

            if active in matched do
              count(%{acc | rows: [row | acc.rows]}, row, fields)
            else
              acc
            end

          {:one, key} ->
            if key in fields and tab?.(row, active), do: count(acc, row, [key]), else: acc

          :many ->
            acc
        end
      else
        acc
      end
    end)
    |> Map.update!(:rows, &Enum.reverse/1)
  end

  defp mismatch(_, [], result), do: result

  defp mismatch(row, [{key, values} | rest], result) do
    cond do
      MapSet.member?(values, to_string(row[key])) -> mismatch(row, rest, result)
      result == :none -> mismatch(row, rest, {:one, key})
      true -> :many
    end
  end

  defp count(acc, row, keys) do
    facets =
      Enum.reduce(keys, acc.facets, fn key, map ->
        Map.update!(map, key, &increment(&1, to_string(row[key])))
      end)

    %{acc | facets: facets}
  end

  defp increment(map, key), do: Map.update(map, key, 1, &(&1 + 1))

  @doc "Resolve browser sort keys against declared columns, retaining the previous valid sort on bad input."
  def sort(columns, {field, direction}, current) when direction in [:asc, :desc] do
    if Enum.any?(columns, &(to_string(&1.key) == field)), do: {field, direction}, else: current
  end

  def sort(_, _, current), do: current

  @doc "Visible selected records in display order. Stale or forged ids are ignored."
  def selected(rows, ids) do
    set = MapSet.new(ids)
    Enum.filter(rows, &MapSet.member?(set, &1.id))
  end
end
