defmodule AshSDUI.JournalListTest do
  # protects: FR-DS-51 to FR-DS-54, a derived list of a growing journal with no hand-written
  # LiveView: paging by key (a row inserted between pages neither repeats nor skips; sorted by
  # an aggregate it pages by offset links and says so), columns from aggregates and
  # calculations (sorted only where the data layer can), a totals row aggregated in the data
  # layer over the filtered rows whatever the page, and bulk actions derived from the
  # resource whose summary names each row a policy refuses.
  use ExUnit.Case, async: false

  alias AshSDUI.Query
  alias AshSDUI.ScreenTest
  alias AshSDUI.TestFixtures.JournalDomain
  alias AshSDUI.TestFixtures.JournalEntry
  alias AshSDUI.TestFixtures.JournalLine

  defmodule Router do
    use Phoenix.Router
    import AshSDUI.Routes

    scope "/j" do
      ash_sdui_routes(AshSDUI.TestFixtures.JournalDomain,
        except: [AshSDUI.TestFixtures.JournalLine]
      )
    end
  end

  defmodule EntriesLive do
    use AshSDUI.LiveResource,
      ui: AshSDUI.TestFixtures.JournalEntry,
      view: :index,
      domain: AshSDUI.TestFixtures.JournalDomain
  end

  setup do
    AshSDUI.TestHelper.reset_ets([JournalEntry, JournalLine])
    # The read allows offset and keyset pages; the application's choice decides.
    # Unset stays unset: a nil left behind breaks every later read.
    previous = Application.fetch_env(:ash, :default_page_type)
    Application.put_env(:ash, :default_page_type, :keyset)

    on_exit(fn ->
      case previous do
        {:ok, type} -> Application.put_env(:ash, :default_page_type, type)
        :error -> Application.delete_env(:ash, :default_page_type)
      end
    end)

    :ok
  end

  defp seed(numbers) do
    numbers
    |> Enum.map(&%{number: &1, amount: Decimal.new(&1), closed: &1 > 100})
    |> Ash.bulk_create!(JournalEntry, :create, domain: JournalDomain, return_records?: true)
    |> Map.fetch!(:records)
  end

  defp numbers(socket), do: Enum.map(socket.assigns.records, & &1.number)

  defp next_href(html) do
    with [link] <- Regex.run(~r/<a[^>]*data-action="page.next"[^>]*>/, html),
         [_, href] <- Regex.run(~r/href="([^"]+)"/, link),
         do: String.replace(href, "&amp;", "&")
  end

  describe "paging by key (FR-DS-51)" do
    test "a row inserted between pages neither repeats nor skips" do
      seed(1..120)

      {live_view, socket} = ScreenTest.visit(Router, "/j/journal_entries")
      page1 = socket.assigns.records
      assert numbers(socket) == Enum.to_list(1..50)
      href = next_href(ScreenTest.render(live_view, socket))
      assert href =~ "after="

      # Behind the cursor: an offset page would repeat row 50. Ahead of it: shown once.
      [_behind, ahead] = seed([0, 75])

      {live_view, socket} = ScreenTest.visit(Router, "/j/journal_entries" <> href)
      page2 = socket.assigns.records
      assert hd(numbers(socket)) == 51
      html = ScreenTest.render(live_view, socket)
      assert html =~ ~s(data-action="page.first")

      {live_view, socket} = ScreenTest.visit(Router, "/j/journal_entries" <> next_href(html))
      page3 = socket.assigns.records
      assert next_href(ScreenTest.render(live_view, socket)) == nil

      ids = Enum.map(page1 ++ page2 ++ page3, & &1.id)
      assert length(ids) == length(Enum.uniq(ids))
      assert length(ids) == 121
      assert ahead.id in ids

      assert Enum.sort(Enum.map(page1 ++ page2 ++ page3, & &1.number)) ==
               Enum.sort(Enum.to_list(1..120) ++ [75])
    end

    test "a list sorted by an aggregate pages by offset links and says so" do
      seed(1..60)

      {live_view, socket} = ScreenTest.visit(Router, "/j/journal_entries?sort=-line_count")
      assert length(socket.assigns.records) == 50
      html = ScreenTest.render(live_view, socket)

      assert html =~ ~s(data-paging-note="offset")
      refute html =~ ~s(phx-click="paginate")

      assert html =~ ~s(aria-disabled="true" data-action="page.previous")

      href = next_href(html)
      assert href == "?limit=50&offset=50&sort=-line_count"

      {_live_view, socket} = ScreenTest.visit(Router, "/j/journal_entries" <> href)
      assert length(socket.assigns.records) == 10

      {live_view, socket} = ScreenTest.visit(Router, "/j/journal_entries?sort=number")
      refute ScreenTest.render(live_view, socket) =~ "data-paging-note"
    end

    test "a sort by an aggregate pages by offset" do
      query = %Query{keyset: [:id, :number], sort: [{:number, :desc}], limit: 50}

      assert Query.keyset?(query)
      refute Query.keyset?(%{query | sort: [{:line_count, :desc}]})
      assert Enum.sort(Query.to_ash_opts(%{query | after: "c"})[:page]) == [after: "c", limit: 50]
      assert Query.to_ash_opts(%{query | sort: [line_count: :asc]})[:page] == [limit: 50]
    end
  end

  describe "columns from aggregates and calculations (FR-DS-52)" do
    test "an aggregate column shows and sorts; a calculation without an expression does not sort" do
      [one, two, _three] = seed([1, 2, 3])

      Ash.bulk_create!(
        [%{entry_id: two.id}, %{entry_id: two.id}, %{entry_id: one.id}],
        JournalLine,
        :create,
        domain: JournalDomain
      )

      fields = Map.new(AshSDUI.Resource.Info.ui_fields(JournalEntry), &{&1.name, &1})
      assert fields.line_count.sortable?
      assert fields.double_amount.sortable?
      refute fields.label.sortable?

      {live_view, socket} = ScreenTest.visit(Router, "/j/journal_entries?sort=-line_count")
      assert numbers(socket) == [2, 1, 3]
      assert Enum.map(socket.assigns.records, & &1.line_count) == [2, 1, 0]

      html = ScreenTest.render(live_view, socket)
      assert html =~ ~s(data-action="sort.line_count")
      assert html =~ ~s(data-action="sort.double_amount")
      assert html =~ "Label"
      refute html =~ ~s(data-action="sort.label")
      assert html =~ "No. 2"

      {_live_view, socket} = ScreenTest.visit(Router, "/j/journal_entries?sort=-label")
      assert socket.assigns.ash_sdui_view.state.query.sort == []
    end
  end

  describe "totals row (FR-DS-53)" do
    test "the total is the data layer's aggregate over the filtered rows, not the page" do
      seed(1..120)

      {live_view, socket} = ScreenTest.visit(Router, "/j/journal_entries")
      assert length(socket.assigns.records) == 50
      assert Decimal.equal?(socket.assigns.list_totals.amount, Decimal.new(7260))
      assert ScreenTest.render(live_view, socket) =~ ~r/data-totals[\s\S]*7260/

      {_live_view, socket} =
        ScreenTest.visit(Router, "/j/journal_entries?filters[closed]=true")

      assert Decimal.equal?(socket.assigns.list_totals.amount, Decimal.new(2210))
    end
  end

  describe "bulk actions from the resource (FR-DS-54)" do
    defp html(rendered), do: rendered |> Phoenix.HTML.Safe.to_iodata() |> IO.iodata_to_binary()

    test "a row the policy refuses is named in the summary with its reason" do
      [open, closed] = seed([1, 101])
      socket = %Phoenix.LiveView.Socket{assigns: %{__changed__: %{}, flash: %{}}}
      {:ok, socket} = EntriesLive.mount(%{}, %{}, socket)

      assert html(AshSDUI.LiveResource.render_resource(socket.assigns)) =~
               ~s(data-action="row.select")

      socket =
        Enum.reduce([open, closed], socket, fn entry, socket ->
          {:noreply, socket} =
            EntriesLive.handle_event("select", %{"operation" => "add", "id" => entry.id}, socket)

          socket
        end)

      output = html(AshSDUI.LiveResource.render_resource(socket.assigns))
      assert output =~ ~s(phx-value-name="mark")
      assert output =~ ~s(phx-value-name="destroy")

      {:noreply, socket} = EntriesLive.handle_event("bulk_action", %{"name" => "mark"}, socket)

      assert %{action: :mark, ok: 1, failed: 1, refused: [refused]} =
               socket.assigns.ash_sdui_bulk_result

      assert refused == %{
               id: closed.id,
               name: closed.id,
               reason: "You are not allowed to do that."
             }

      assert socket.assigns.ash_sdui_state.selected == [closed.id]
      assert Ash.get!(JournalEntry, open.id, domain: JournalDomain).marked
      refute Ash.get!(JournalEntry, closed.id, domain: JournalDomain).marked
    end
  end
end
