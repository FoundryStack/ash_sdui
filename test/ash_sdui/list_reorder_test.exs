defmodule AshSDUI.ListReorderTest do
  # FR-DS-44: `view :index, reorder: [action: :reorder, fixed: :final]` gives each movable list
  # row move up and move down controls; a press runs the resource's generic action with the
  # new order of the movable ids. A `fixed` row keeps its place: it has no controls and is no
  # destination. An actor the policies deny gets no controls.
  use ExUnit.Case, async: false

  alias AshSDUI.ScreenTest
  alias AshSDUI.TestFixtures.OrderedDomain
  alias AshSDUI.TestFixtures.OrderedStage, as: Stage

  defmodule Router do
    use Phoenix.Router
    import AshSDUI.Routes

    scope "/ord" do
      ash_sdui_routes(AshSDUI.TestFixtures.OrderedDomain)
    end
  end

  @path "/ord/ordered_stages"
  @session %{"actor" => %{id: 1}}

  setup do
    AshSDUI.TestHelper.reset_ets([Stage])

    stage = fn name, position, final ->
      Ash.create!(Stage, %{name: name, position: position, final: final}, domain: OrderedDomain)
    end

    %{a: stage.("A", 0, false), b: stage.("B", 1, false), z: stage.("Z", 9, true)}
  end

  defp names do
    Stage |> Ash.read!(domain: OrderedDomain) |> Enum.map(& &1.name)
  end

  defp move(socket, live_view, id, to) do
    {:noreply, socket} = live_view.handle_event("reorder", %{"id" => id, "to" => to}, socket)
    socket
  end

  test "movable rows get move controls; the fixed row gets none", %{z: z} do
    {live_view, socket} = ScreenTest.visit(Router, @path, @session)
    html = ScreenTest.render(live_view, socket)

    assert [_, _] = Regex.scan(~r/data-action="reorder.down"/, html)
    assert [_, _] = Regex.scan(~r/data-action="reorder.up"/, html)
    assert html =~ ~s(data-fixed="#{z.id}")
  end

  test "a press runs the action with the new order and the fixed row stays last", %{a: a} do
    {live_view, socket} = ScreenTest.visit(Router, @path, @session)
    socket = move(socket, live_view, to_string(a.id), "down")

    assert names() == ["B", "A", "Z"]
    assert Phoenix.Flash.get(socket.assigns.flash, :info) == "Order saved"
    assert Enum.map(socket.assigns.records, & &1.name) == ["B", "A", "Z"]
  end

  test "the fixed row neither moves nor is a destination", %{b: b, z: z} do
    {live_view, socket} = ScreenTest.visit(Router, @path, @session)

    for {id, to} <- [{b.id, "down"}, {z.id, "up"}] do
      socket = move(socket, live_view, to_string(id), to)
      assert Phoenix.Flash.get(socket.assigns.flash, :error) == "This row cannot be moved there"
    end

    assert names() == ["A", "B", "Z"]
  end

  test "an actor the policies deny gets no controls" do
    {live_view, socket} = ScreenTest.visit(Router, @path)
    html = ScreenTest.render(live_view, socket)

    refute html =~ "reorder."
    socket = move(socket, live_view, "x", "down")
    assert names() == ["A", "B", "Z"]
    assert Phoenix.Flash.get(socket.assigns.flash, :error)
  end
end
