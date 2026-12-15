defmodule AshSDUI.ListTreeTest do
  # FR-DS-36: `view :index, tree: [parent: :parent_id]` draws the list as a tree: roots first,
  # children of the expanded rows (ids in the URL) under their parent with an indent, a toggle
  # only on rows with children; a search reads flat.
  use ExUnit.Case, async: false

  alias AshSDUI.Components.RecordList
  alias AshSDUI.Query
  alias AshSDUI.ScreenTest
  alias AshSDUI.TestFixtures.CustomNodeDomain
  alias AshSDUI.TestFixtures.CustomNodeResource, as: Node

  defmodule TreeUI do
    use AshSDUI.Resource.Standalone

    sdui do
      for_resource(AshSDUI.TestFixtures.CustomNodeResource)
      view(:index, tree: [parent: :parent_id])
      ui_field(:name)
      ui_query(:default, search: [:name])
    end
  end

  defmodule Router do
    use Phoenix.Router
    import AshSDUI.Routes

    scope "/tree" do
      ash_sdui_routes(AshSDUI.TestFixtures.CustomNodeDomain,
        ui: %{AshSDUI.TestFixtures.CustomNodeResource => AshSDUI.ListTreeTest.TreeUI}
      )
    end
  end

  setup do
    AshSDUI.TestHelper.reset_ets([Node])

    node = fn name, parent ->
      Ash.create!(Node, %{component_name: "x", name: name, parent_id: parent && parent.id},
        domain: CustomNodeDomain,
        action: :create
      )
    end

    root = node.("Root", nil)
    child = node.("Child", root)
    grandchild = node.("Grandchild", child)
    leaf = node.("Leaf", nil)
    %{root: root, child: child, grandchild: grandchild, leaf: leaf}
  end

  defp visit(path) do
    {live_view, socket} = ScreenTest.visit(Router, path)
    {socket, ScreenTest.render(live_view, socket)}
  end

  defp names(socket), do: socket.assigns.records |> Enum.map(& &1.name) |> Enum.sort()

  test "the list reads the roots; only a row with children has a toggle, pressing it expands",
       %{root: root} do
    {live_view, socket} = ScreenTest.visit(Router, "/tree/custom_node_resources")
    html = ScreenTest.render(live_view, socket)

    assert names(socket) == ["Leaf", "Root"]
    assert [_one] = Regex.scan(~r/data-action="tree.toggle"/, html)
    assert html =~ ~s(aria-expanded="false")

    {:ok, socket} = AshSDUI.ScreenTest.Buttons.press(live_view, socket, "tree.toggle")
    assert {:live, :patch, %{to: to}} = socket.redirected
    assert to == "/tree/custom_node_resources?expanded=#{root.id}"
  end

  test "expanded ids in the URL read their children, drawn under the parent with a depth",
       %{root: root, child: child} do
    {socket, html} = visit("/tree/custom_node_resources?expanded=#{root.id},#{child.id}")

    assert names(socket) == ["Child", "Grandchild", "Leaf", "Root"]

    rows = RecordList.rows(socket.assigns.records, socket.assigns.ash_sdui_view.state.query)
    depth = Map.new(rows, &{&1.record.name, &1.depth})
    assert %{"Root" => 0, "Child" => 1, "Grandchild" => 2, "Leaf" => 0} = depth

    order = Enum.map(rows, & &1.record.name)
    assert Enum.find_index(order, &(&1 == "Child")) == Enum.find_index(order, &(&1 == "Root")) + 1
    assert html =~ ~s(data-depth="2")
  end

  test "a collapsed parent hides its expanded descendants", %{child: child} do
    {socket, _html} = visit("/tree/custom_node_resources?expanded=#{child.id}")
    query = socket.assigns.ash_sdui_view.state.query

    assert "Grandchild" in names(socket)

    refute Enum.any?(
             RecordList.rows(socket.assigns.records, query),
             &(&1.record.name == "Grandchild")
           )
  end

  test "the toggle patches the URL with the row expanded, and again to collapse", %{root: root} do
    query =
      %{}
      |> Query.from_params(%{name: :default})
      |> Query.put_tree(parent: :parent_id)
      |> Query.toggle_expanded(to_string(root.id))

    assert Query.merge_path("/tree/x", query) == "/tree/x?expanded=#{root.id}"

    collapsed = Query.toggle_expanded(query, to_string(root.id))
    assert Query.merge_path("/tree/x", collapsed) == "/tree/x"
  end

  test "a search reads flat" do
    {socket, html} = visit("/tree/custom_node_resources?search=hild")

    assert names(socket) == ["Child", "Grandchild"]
    refute html =~ "tree.toggle"
  end
end
