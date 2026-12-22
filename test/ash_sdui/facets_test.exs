defmodule AshSDUI.Query.FacetsTest do
  use ExUnit.Case, async: true
  alias AshSDUI.Query.Facets

  test "counts ignore only the current field, preserve the input order and respect scope" do
    rows = for id <- 1..10, do: %{id: id, stage: rem(id, 3), paid: rem(id, 2)}

    result =
      Facets.run(rows,
        fields: [:stage, :paid],
        tabs: [:all, :first],
        active: :first,
        filters: [stage: ["1", "2"], paid: ["1"]],
        include?: &(&1.id < 10),
        tab?: fn r, t -> t == :all or r.id <= 6 end
      )

    assert Enum.map(result.rows, & &1.id) == [1, 5]
    assert result.counts == %{all: 3, first: 2}
    assert result.facets == %{stage: %{"0" => 1, "1" => 1, "2" => 1}, paid: %{"0" => 2, "1" => 2}}
    assert Facets.selected(result.rows, [7, 1, 1]) == [hd(rows)]
    assert Facets.sort([%{key: :stage}], {"bad", :asc}, {"stage", :desc}) == {"stage", :desc}
  end

  test "the base predicate runs once per row independent of facet count" do
    for size <- [100, 1_000, 10_000] do
      reads = :counters.new(1, [:atomics])

      rows =
        for id <- 1..size, do: %{id: id, stage: rem(id, 2), paid: rem(id, 5), warehouse: :main}

      result =
        Facets.run(rows,
          fields: [:stage, :paid, :warehouse],
          tabs: [:all],
          active: :all,
          filters: [stage: ["1"], paid: ["0"]],
          include?: fn _ ->
            :counters.add(reads, 1, 1)
            true
          end,
          tab?: fn _, _ -> true end
        )

      assert :counters.get(reads, 1) == size
      assert length(result.rows) == div(size, 10)
      assert result.facets.warehouse == %{"main" => div(size, 10)}
      assert result.facets.stage["0"] == div(size, 10)
      assert Enum.sum(Map.values(result.facets.paid)) == div(size, 2)
    end
  end
end
