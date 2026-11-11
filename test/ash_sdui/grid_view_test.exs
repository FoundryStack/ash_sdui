defmodule AshSDUI.GridViewTest do
  use ExUnit.Case, async: true

  alias AshSDUI.Resource.Info

  defmodule GridUI do
    use AshSDUI.Resource.Standalone

    sdui do
      for_resource(AshSDUI.TestFixtures.ScreenArticle)

      view(:show,
        recipe: :grid,
        read_action: :read,
        grid: [id: "articles", source: [action: {__MODULE__, :model}], row_header: "Article"]
      )
    end
  end

  test "a view declares its grid inline" do
    assert %AshSDUI.Grid{id: "articles", row_header: "Article"} = Info.view(GridUI, :show).grid
  end

  test "an unknown grid option fails at compile time" do
    assert_raise Spark.Error.DslError, ~r/unknown AshSDUI.Grid options: \[:rows_total\]/, fn ->
      Code.compile_string("""
      defmodule AshSDUI.GridViewTest.Broken do
        use AshSDUI.Resource.Standalone

        sdui do
          for_resource(AshSDUI.TestFixtures.ScreenArticle)
          view(:show, recipe: :grid, grid: [source: [action: {Foo, :bar}], rows_total: true])
        end
      end
      """)
    end
  end
end
