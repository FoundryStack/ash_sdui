defmodule AshSDUI.ListSearchActionTest do
  # FR-DS-55: a list searches through a read action, not a `contains` filter, when its query
  # names one (`search_action:`) or the resource has a read `:search` with one string argument:
  # the typed string is the action's argument, the action orders and limits the rows, filters
  # still apply, an empty string reads as before, and a missing action does not compile.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias AshSDUI.Query
  alias AshSDUI.ScreenTest
  alias AshSDUI.TestFixtures.SearchContact
  alias AshSDUI.TestFixtures.SearchDomain
  alias AshSDUI.View

  defmodule Router do
    use Phoenix.Router
    import AshSDUI.Routes

    scope "/s" do
      ash_sdui_routes(AshSDUI.TestFixtures.SearchDomain)
    end
  end

  setup do
    AshSDUI.TestHelper.reset_ets([SearchContact])

    for {name, phone, region} <- [
          {"Ann", "79123456789", "North"},
          {"Bob", "79990001122", "South"},
          {"Bart", "79990001133", "North"},
          {"Abby", "79990001144", "North"}
        ] do
      Ash.create!(SearchContact, %{name: name, phone: phone, region: region},
        domain: SearchDomain
      )
    end

    :ok
  end

  defp names(socket), do: Enum.map(socket.assigns.records, & &1.name)

  test "a read :search with one string argument is the derived list's search action" do
    assert {:ok, view} = View.resolve(SearchContact, :index)
    assert view.state.query.search_action == {:search, :query}
    assert Query.searchable?(view.state.query)
  end

  test "a phone typed in another spelling is found through the action, not by contains" do
    {_live_view, socket} = ScreenTest.visit(Router, "/s/search_contacts?search=8 912 345-67-89")

    assert names(socket) == ["Ann"]
  end

  test "the action orders and limits the rows, whatever sort the URL asks" do
    {_live_view, socket} = ScreenTest.visit(Router, "/s/search_contacts?search=B&sort=name")

    assert names(socket) == ["Bob", "Bart"]
  end

  test "an empty search reads the list through its read, in the list's sort" do
    {_live_view, socket} = ScreenTest.visit(Router, "/s/search_contacts?search=&sort=name")

    assert names(socket) == ["Abby", "Ann", "Bart", "Bob"]
  end

  test "filters still apply to the searched rows; no contains clause, no page, no sort" do
    query =
      Query.from_params(
        %{"search" => "b", "filters" => %{"region" => "North"}, "sort" => "name", "limit" => "1"},
        %{
          name: :default,
          search: [:name],
          search_action: :search,
          filters: [:region],
          sort: [:name]
        }
      )

    assert Query.read_action(query, :read) == :search
    assert Query.arguments(query) == %{query: "b"}
    assert Query.to_ash_opts(query) == [filter: [region: "North"]]

    blank = Query.update(query, :search, %{"search" => ""})
    assert Query.read_action(blank, :read) == :read
    assert Query.arguments(blank) == %{}
    assert Query.to_ash_opts(blank)[:sort] == [:name]
  end

  test "a search_action naming no action of the resource does not compile" do
    stderr =
      capture_io(:stderr, fn ->
        Code.compile_string("""
        defmodule AshSDUI.ListSearchActionTest.Missing#{System.unique_integer([:positive])} do
          use AshSDUI.Resource.Standalone

          sdui do
            for_resource(AshSDUI.TestFixtures.SearchContact)
            ui_query(:default, search_action: {:find, :text})
          end
        end
        """)
      end)

    assert stderr =~ "ui intent/action `:find` is not defined"
  end
end
