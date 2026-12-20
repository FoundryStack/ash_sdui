defmodule AshSDUI.ReportViewTest do
  # FR-DS-46..50: `view :journal, report: [action: :journal, ...]` draws a report whose rows come
  # from a generic action, not a read of the resource: the action gets the URL filters, the
  # active tab, the cursor, the actor and the tenant, and returns `%{rows: [...], next: cursor}`.
  # Tabs show by the read right on other resources; PubSub topics of other resources re-read
  # the report at most once per throttle, on the same page; `lines:` draws a row on two lines.
  use ExUnit.Case, async: false

  alias AshSDUI.ScreenTest
  alias AshSDUI.TestFixtures.ReportDomain
  alias AshSDUI.TestFixtures.ReportEntry, as: Entry

  defmodule JournalLive do
    use AshSDUI.LiveResource, ui: AshSDUI.TestFixtures.ReportEntry, view: :journal
  end

  defmodule Router do
    use Phoenix.Router
    import Phoenix.LiveView.Router

    live("/journal", JournalLive, :journal)
  end

  @session %{"actor" => %{id: 1}, "tenant" => "t1"}
  @admin %{"actor" => %{id: 1, admin: true}, "tenant" => "t1"}

  setup do
    AshSDUI.TestHelper.reset_ets([Entry])

    for {seq, branch, owner} <- [{1, "north", 1}, {2, "south", 1}, {3, "north", 1}, {9, "x", 2}] do
      Ash.create!(
        Entry,
        %{seq: seq, branch: branch, dr: "D#{seq}", cr: "C#{seq}", amount: seq * 10, owner: owner},
        domain: ReportDomain
      )
    end

    :ok
  end

  defp visit(path, session \\ @session), do: ScreenTest.visit(Router, path, session)
  defp seqs(socket), do: Enum.map(socket.assigns.records, & &1.seq)

  defp event(socket, params) do
    {:noreply, socket} = JournalLive.handle_event("report", params, socket)
    {:live, :patch, %{to: to}} = socket.redirected
    URI.decode_query(URI.parse(to).query || "")
  end

  describe "FR-DS-46 a report over a generic action, paged by cursor" do
    test "the action runs with the actor and the tenant and returns the first page" do
      {live_view, socket} = visit("/journal")

      assert seqs(socket) == [1, 2]
      assert Enum.all?(socket.assigns.records, &(&1.tenant == "t1"))

      html = ScreenTest.render(live_view, socket)
      assert html =~ ~s(data-action="report.next")
      assert html =~ ~s(phx-value-after="2")
    end

    test "the cursor in the URL reads the next page; the last page offers the first" do
      {live_view, socket} = visit("/journal?after=2")

      assert seqs(socket) == [3]
      html = ScreenTest.render(live_view, socket)
      refute html =~ ~s(data-action="report.next")
      assert html =~ ~s(data-action="report.first")
    end

    test "next and first patch the cursor into the URL" do
      {_live_view, socket} = visit("/journal?branch=north")

      assert event(socket, %{"after" => "2"}) == %{"branch" => "north", "after" => "2"}
      assert event(socket, %{"after" => ""}) == %{"branch" => "north"}
    end
  end

  describe "FR-DS-47 filters are the action's arguments, kept in the URL" do
    test "the filter form draws the public arguments but the tab and the cursor" do
      {live_view, socket} = visit("/journal")
      html = ScreenTest.render(live_view, socket)

      assert html =~ ~s(name="filter[branch]")
      assert html =~ "Branch"
      refute html =~ ~s(name="filter[after]")
      refute html =~ ~s(name="filter[tab]")
      refute html =~ ~s(name="filter[limit]")
    end

    test "a URL filter reaches the action and fills the form" do
      {live_view, socket} = visit("/journal?branch=north")

      assert seqs(socket) == [1, 3]
      assert ScreenTest.render(live_view, socket) =~ ~s(value="north")
    end

    test "submitting the filter patches the URL and drops the cursor" do
      {_live_view, socket} = visit("/journal?after=2&tab=all")

      assert event(socket, %{"filter" => %{"branch" => "south"}}) == %{
               "branch" => "south",
               "tab" => "all"
             }

      assert event(socket, %{"filter" => %{"branch" => ""}}) == %{"tab" => "all"}
    end

    test "input the action refuses shows its error and keeps the screen" do
      {live_view, socket} = visit("/journal?branch=" <> String.duplicate("n", 40))

      assert socket.assigns.records == []
      assert ScreenTest.render(live_view, socket) =~ ~s(role="alert")
    end
  end

  describe "FR-DS-48 tabs gated by the read right on other resources" do
    test "a tab whose resource the actor may not read is not drawn" do
      {live_view, socket} = visit("/journal?tab=vault")
      html = ScreenTest.render(live_view, socket)

      assert html =~ ~s(data-action="tab.all")
      refute html =~ ~s(data-action="tab.vault")
      assert Enum.all?(socket.assigns.records, &(&1.tab == :all))
    end

    test "a readable tab is drawn, and the active tab reaches the action" do
      {live_view, socket} = visit("/journal?tab=vault", @admin)
      html = ScreenTest.render(live_view, socket)

      assert html =~ ~s(data-action="tab.vault")
      assert html =~ ~r/aria-selected="true"[^>]*data-action="tab.vault"/
      assert Enum.all?(socket.assigns.records, &(&1.tab == :vault))
    end

    test "a tab press patches the URL and drops the cursor" do
      {_live_view, socket} = visit("/journal?after=2", @admin)
      assert event(socket, %{"tab" => "vault"}) == %{"tab" => "vault"}
    end
  end

  describe "FR-DS-49 re-read on other resources' topics, throttled, on the same page" do
    test "the report's topics resolve with the tenant" do
      {_live_view, socket} = visit("/journal")
      assert socket.assigns.ash_sdui_view.assigns.report.topics == ["entries:t1"]
    end

    test "a burst of notifications schedules one re-read within the throttle" do
      {_live_view, socket} = visit("/journal")

      {:noreply, socket} = JournalLive.handle_info({:entries_changed, %{}}, socket)
      timer = socket.assigns.ash_sdui_report_timer
      assert is_reference(timer)
      assert Process.read_timer(timer) in 1..1000

      broadcast = %Phoenix.Socket.Broadcast{topic: "entries:t1", event: "create", payload: %{}}
      {:noreply, socket} = JournalLive.handle_info(broadcast, socket)
      assert socket.assigns.ash_sdui_report_timer == timer
    end

    test "a broadcast on another topic does not re-read" do
      {_live_view, socket} = visit("/journal")
      other = %Phoenix.Socket.Broadcast{topic: "other", event: "create", payload: %{}}

      {:noreply, socket} = JournalLive.handle_info(other, socket)
      refute socket.assigns[:ash_sdui_report_timer]
    end

    test "the re-read keeps the current page and filters" do
      {_live_view, socket} = visit("/journal?after=2")
      assert seqs(socket) == [3]

      Ash.create!(Entry, %{seq: 4, branch: "north", owner: 1}, domain: ReportDomain)
      {:noreply, socket} = JournalLive.handle_info({:entries_changed, %{}}, socket)
      {:noreply, socket} = JournalLive.handle_info(:ash_sdui_report_refresh, socket)

      assert seqs(socket) == [3, 4]
      refute socket.assigns.ash_sdui_report_timer
    end
  end

  describe "FR-DS-50 a row on two lines" do
    test "each entry draws one table row per line, the short line spanning the rest" do
      {live_view, socket} = visit("/journal")
      html = ScreenTest.render(live_view, socket)

      assert [_, _] = Regex.scan(~r/<tr[^>]*data-line="2"/, html)
      assert html =~ ~r/<th[^>]*>\s*Debit/
      assert html =~ ~r/<th[^>]*colspan="3"[^>]*>\s*Credit/
      assert html =~ ~r/<td[^>]*colspan="3"[^>]*>\s*<span>C1/
    end
  end
end
