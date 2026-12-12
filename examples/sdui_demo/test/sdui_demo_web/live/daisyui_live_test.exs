defmodule SduiDemoWeb.Live.DaisyUILiveTest do
  use SduiDemoWeb.ConnCase, async: false

  import Phoenix.LiveViewTest

  test "the daisyUI route renders an SDUI-named kit card and every catalog component", %{
    conn: conn
  } do
    {:ok, _view, html} = live(conn, "/daisyui")

    assert html =~ "Named by an SDUI node"
    assert html =~ "card-actions"
    assert html =~ ~s(data-testid="daisyui-gallery")

    for entry <- AshSDUIDaisyUI.Catalog.entries() do
      assert html =~ entry.component_name
    end
  end
end
