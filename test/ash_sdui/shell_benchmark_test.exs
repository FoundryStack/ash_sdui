defmodule AshSDUI.ShellBenchmarkTest do
  # FR-DS-28: measure, don't claim. Drives the shell through a scripted
  # navigation and reports per step: whether the step stays in the same
  # LiveView (patch, no remount), layers loaded and reused, and rendered bytes.
  use ExUnit.Case, async: false

  alias AshSDUI.ScreenTest
  alias AshSDUI.TestFixtures.ShopDomain
  alias AshSDUI.TestFixtures.ShopLine
  alias AshSDUI.TestFixtures.ShopOrder
  alias AshSDUI.TestFixtures.ShopProduct
  alias AshSDUI.TestFixtures.ShopRouter

  setup do
    for resource <- Ash.Domain.Info.resources(ShopDomain), do: Ash.DataLayer.Ets.stop(resource)
    :ok
  end

  test "scripted navigation through layers" do
    order = Ash.create!(ShopOrder, %{number: "A-1"}, domain: ShopDomain)
    product = Ash.create!(ShopProduct, %{name: "Bolt"}, domain: ShopDomain)

    line =
      Ash.create!(ShopLine, %{quantity: 2, order_id: order.id, product_id: product.id},
        domain: ShopDomain
      )

    o = "/shop/shop_orders/#{order.id}"

    script = [
      "/shop/shop_orders",
      o,
      o <> "/lines",
      o <> "/lines/#{line.id}",
      o <> "/lines/#{line.id}/product",
      o <> "/lines/#{line.id}",
      o
    ]

    handler = "ash-sdui-shell-bench-#{System.unique_integer([:positive])}"
    test_pid = self()

    :telemetry.attach(
      handler,
      [:ash_sdui, :shell, :navigate],
      fn _event, measurements, _meta, _config -> send(test_pid, {:navigate, measurements}) end,
      nil
    )

    on_exit(fn -> :telemetry.detach(handler) end)

    [first | rest] = script
    {live_view, socket} = ScreenTest.visit(ShopRouter, first)
    # The first mount navigates too; drain its event so rows line up with steps.
    assert_received {:navigate, %{loaded: 1, reused: 0, depth: 1}}

    {rows, _socket} =
      Enum.map_reduce(rest, socket, fn path, socket ->
        same_live_view? = ScreenTest.live_view_for(ShopRouter, path) == live_view
        socket = ScreenTest.patch(socket, ShopRouter, path)
        assert_received {:navigate, measurements}
        bytes = byte_size(ScreenTest.render(live_view, socket))
        {Map.merge(measurements, %{path: path, patch?: same_live_view?, bytes: bytes}), socket}
      end)

    IO.puts("\nshell navigation (#{length(rows)} steps after the first mount)")
    IO.puts("patch? | loaded | reused | depth | bytes | path")

    for row <- rows do
      IO.puts(
        "#{row.patch?} | #{row.loaded} | #{row.reused} | #{row.depth} | #{row.bytes} | #{row.path}"
      )
    end

    # Expectations from docs/explanation/derived_screens.md.
    assert Enum.all?(rows, & &1.patch?), "every step stays in the shell LiveView"
    assert Enum.all?(rows, &(&1.loaded <= 1)), "a push loads at most one layer"

    pops = Enum.take(rows, -2)
    assert Enum.all?(pops, &(&1.loaded == 0)), "back loads nothing"
  end
end
