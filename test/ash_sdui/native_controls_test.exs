defmodule AshSDUI.NativeControlsTest.Router do
  use Phoenix.Router
  import Phoenix.Controller
  import AshSDUI.Routes

  pipeline :browser do
    plug(:fetch_session)
    plug(:fetch_flash)
    plug(:protect_from_forgery)
    plug(:sign_in)
  end

  # The signed-in actor, as a host's sign-in plug puts it in the session.
  def sign_in(conn, _opts), do: put_session(conn, "actor", %{id: "u1", role: :admin})

  scope "/confirm" do
    pipe_through(:browser)

    ash_sdui_routes(AshSDUI.TestFixtures.Native.Domain,
      ui: %{AshSDUI.TestFixtures.Native.Note => AshSDUI.TestFixtures.Native.ConfirmUI}
    )
  end

  scope "/n" do
    pipe_through(:browser)
    ash_sdui_routes(AshSDUI.TestFixtures.Native.Domain)
  end

  scope "/c" do
    pipe_through(:browser)

    ash_sdui_routes(AshSDUI.TestFixtures.Native.Domain,
      components: [
        {AshSDUI.TestFixtures.Native.Note, :show, {AshSDUI.TestFixtures.Native.NoteCard, :card}}
      ]
    )
  end
end

defmodule AshSDUI.NativeControlsTest.ErrorHTML do
  @moduledoc false
  def render(template, _assigns), do: template
end

defmodule AshSDUI.NativeControlsTest.Endpoint do
  use Phoenix.Endpoint, otp_app: :ash_sdui

  plug(Plug.Parsers, parsers: [:urlencoded], pass: ["*/*"])
  plug(Plug.Session, store: :cookie, key: "_native", signing_salt: "native controls")
  plug(AshSDUI.NativeControlsTest.Router)
end

defmodule AshSDUI.NativeControlsTest do
  # protects: derived forms and record presses work as plain HTML form posts with CSRF
  # (RESHER app-shell/FR-046, change 271 items 21-22), an application component on a card
  # takes the events it declares (item 24), a sort header is a link (item 25), and the
  # same markup drives the LiveView events when a socket is connected. Plain ExUnit with a
  # real endpoint: the oracle is a browser without scripts (POST by the form's own action
  # and fields, CSRF checked, 303 followed), which no screen-level helper models.
  use ExUnit.Case, async: false

  import Phoenix.ConnTest

  alias AshSDUI.NativeControlsTest.{Endpoint, Router}
  alias AshSDUI.ScreenTest
  alias AshSDUI.ScreenTest.Buttons
  alias AshSDUI.TestFixtures.Native.{Domain, Note}

  @endpoint Endpoint
  @actor %{id: "u1", role: :admin}

  setup_all do
    {:ok, _apps} = Application.ensure_all_started(:phoenix)

    Application.put_env(:ash_sdui, Endpoint,
      secret_key_base: String.duplicate("native-controls-", 4),
      live_view: [signing_salt: "native-controls"],
      render_errors: [formats: [html: AshSDUI.NativeControlsTest.ErrorHTML], layout: false]
    )

    start_supervised!(Endpoint)
    :ok
  end

  setup do
    AshSDUI.TestHelper.reset_ets([Note])
    on_exit(fn -> Application.delete_env(:ash_sdui, :control_attrs) end)
    {:ok, conn: build_conn()}
  end

  defp note(title),
    do: Ash.create!(Note, %{title: title}, actor: @actor, domain: Domain)

  defp reload(note), do: Ash.get!(Note, note.id, actor: @actor, domain: Domain)

  ## A browser without scripts

  defp visit(conn, path) do
    conn = conn |> recycle() |> get(path)
    {conn, html_response(conn, 200)}
  end

  # Sends the form whose opening tag matches `tag` as a browser does: its action, its
  # fields (overrides replace typed values), CSRF checked.
  defp submit(conn, html, tag, overrides \\ %{}) do
    [_, attrs, body] = Regex.run(~r/<form\b([^>]*#{tag}[^>]*)>(.*?)<\/form>/s, html)
    assert attrs =~ ~s(method="post"), "the form posts"
    [_, action] = Regex.run(~r/action="([^"]+)"/, attrs)

    fields =
      for [_, input] <- Regex.scan(~r/<input\b([^>]*)>/, body),
          [_, name] <- [Regex.run(~r/name="([^"]+)"/, input)],
          into: %{} do
        value =
          case Regex.run(~r/value="([^"]*)"/, input) do
            [_, value] -> unescape(value)
            nil -> ""
          end

        {name, value}
      end

    params =
      fields
      |> Map.merge(overrides)
      |> Enum.flat_map(fn {name, values} -> Enum.map(List.wrap(values), &{name, &1}) end)
      |> URI.encode_query()
      |> Plug.Conn.Query.decode()

    conn
    |> recycle()
    |> Plug.Conn.put_private(:plug_skip_csrf_protection, false)
    |> post(unescape(action), params)
  end

  defp unescape(value) do
    value
    |> String.replace("&quot;", "\"")
    |> String.replace("&#39;", "'")
    |> String.replace("&lt;", "<")
    |> String.replace("&gt;", ">")
    |> String.replace("&amp;", "&")
  end

  defp form_name(html) do
    [_, name] = Regex.run(~r/name="(\w+)\[title\]"/, html)
    name
  end

  describe "a derived form without scripts" do
    test "posts to the screen's own address and creates the record", %{conn: conn} do
      {conn, html} = visit(conn, "/n/notes/new")
      assert html =~ ~r/<form[^>]*action="\/n\/notes\/new"[^>]*method="post"/
      assert html =~ ~r/name="_csrf_token"/
      form = form_name(html)

      conn = submit(conn, html, ~s(phx-submit="save"), %{"#{form}[title]" => "Plain"})

      assert [%{title: "Plain"} = created] = Ash.read!(Note, actor: @actor, domain: Domain)
      assert redirected_to(conn, 303) == "/n/notes/#{created.id}"
      assert Phoenix.Flash.get(conn.assigns.flash, :info) == "Saved."
    end

    test "an invalid form comes back with its errors and the typed values", %{conn: conn} do
      {conn, html} = visit(conn, "/n/notes/new")
      form = form_name(html)

      conn =
        submit(conn, html, ~s(phx-submit="save"), %{
          "#{form}[title]" => "",
          "#{form}[body]" => "kept text"
        })

      html = html_response(conn, 200)
      assert html =~ ~s(value="kept text")
      assert html =~ "is required"
      assert Ash.read!(Note, actor: @actor, domain: Domain) == []
    end

    test "a post without the CSRF token is refused", %{conn: conn} do
      {conn, html} = visit(conn, "/n/notes/new")
      form = form_name(html)

      assert_raise Plug.CSRFProtection.InvalidCSRFTokenError, fn ->
        submit(conn, html, ~s(phx-submit="save"), %{
          "_csrf_token" => "forged",
          "#{form}[title]" => "Forged"
        })
      end

      assert Ash.read!(Note, actor: @actor, domain: Domain) == []
    end
  end

  describe "a record press without scripts" do
    test "runs the action and answers 303 to the card", %{conn: conn} do
      note = note("Plain")
      {conn, html} = visit(conn, "/n/notes/#{note.id}")

      conn = submit(conn, html, ~s(id="sdui-archive-#{note.id}"))

      assert redirected_to(conn, 303) == "/n/notes/#{note.id}"
      assert reload(note).archived
    end

    test "runs under the same policy: a forbidden press changes nothing", %{conn: conn} do
      note = note("Locked")
      {conn, html} = visit(conn, "/n/notes/#{note.id}")

      conn = submit(conn, html, ~s(id="sdui-archive-#{note.id}"))

      assert redirected_to(conn, 303) == "/n/notes/#{note.id}"
      assert Phoenix.Flash.get(conn.assigns.flash, :error)
      refute reload(note).archived
    end

    test "a confirm is a page: the dialog posts again and runs the action", %{conn: conn} do
      note = note("Plain")
      {conn, html} = visit(conn, "/confirm/notes/#{note.id}")

      conn = submit(conn, html, ~s(id="sdui-archive-#{note.id}"))
      html = html_response(conn, 200)
      assert html =~ "Mark this note for deletion?"
      refute reload(note).archived

      conn = submit(conn, html, ~s(phx-submit="intent_submit"))

      assert redirected_to(conn, 303) == "/confirm/notes/#{note.id}"
      assert reload(note).archived
    end

    test "the dialog's cancel posts back to the card without running", %{conn: conn} do
      note = note("Plain")
      {conn, html} = visit(conn, "/confirm/notes/#{note.id}")
      conn = submit(conn, html, ~s(id="sdui-archive-#{note.id}"))

      conn = submit(conn, html_response(conn, 200), ~s(phx-submit="intent_cancel"))

      assert redirected_to(conn, 303) == "/confirm/notes/#{note.id}"
      refute reload(note).archived
    end
  end

  describe "a bulk action without scripts" do
    test "posts the checked rows, under the same policy", %{conn: conn} do
      [plain, locked, unchecked] = Enum.map(["Plain", "Locked", "Unchecked"], &note/1)
      {conn, html} = visit(conn, "/n/notes")

      assert html =~
               ~r/<input[^>]*name="ids\[\]"[^>]*value="#{plain.id}"[^>]*form="ash-sdui-bulk"/

      conn =
        submit(conn, html, ~s(id="ash-sdui-bulk"), %{
          "ids[]" => [plain.id, locked.id],
          "name" => "archive"
        })

      assert redirected_to(conn, 303) == "/n/notes"
      assert Phoenix.Flash.get(conn.assigns.flash, :error) =~ "1 succeeded, 1 failed"
      assert reload(plain).archived
      refute reload(locked).archived
      refute reload(unchecked).archived
    end
  end

  describe "the list's header without scripts" do
    defp sort_href(html, field) do
      [_, tag] = Regex.run(~r/(<a\b[^>]*data-action="sort\.#{field}"[^>]*>)/, html)
      refute tag =~ "phx-click"
      [_, href] = Regex.run(~r/href="([^"]+)"/, tag)
      unescape(href)
    end

    defp titles(html),
      do: Regex.scan(~r/>(Alpha|Beta|Gamma)</, html) |> Enum.map(fn [_, title] -> title end)

    test "a sort header is a link to the next sort: ascending, then descending", %{conn: conn} do
      Enum.each(["Beta", "Alpha", "Gamma"], &note/1)
      {conn, html} = visit(conn, "/n/notes")

      href = sort_href(html, "title")
      assert href == "?sort=title"
      {conn, html} = visit(conn, "/n/notes" <> href)
      assert titles(html) == ["Alpha", "Beta", "Gamma"]

      href = sort_href(html, "title")
      assert href == "?sort=-title"
      {_conn, html} = visit(conn, "/n/notes" <> href)
      assert titles(html) == ["Gamma", "Beta", "Alpha"]
    end
  end

  describe "an application component's own event without scripts" do
    test "runs the component's handler under the screen's actor and answers 303", %{conn: conn} do
      note = note("Plain")
      {conn, html} = visit(conn, "/c/notes/#{note.id}")

      conn = submit(conn, html, ~s(id="note-rename"), %{"rename[title]" => "Renamed note"})

      assert redirected_to(conn, 303) == "/c/notes/#{note.id}"
      assert Phoenix.Flash.get(conn.assigns.flash, :info) == "Renamed"
      assert reload(note).title == "Renamed note"
    end

    test "a refused event draws the card with the component's error and the typed value",
         %{conn: conn} do
      note = note("Plain")
      {conn, html} = visit(conn, "/c/notes/#{note.id}")

      conn = submit(conn, html, ~s(id="note-rename"), %{"rename[title]" => ""})

      html = html_response(conn, 200)
      assert html =~ "The title is required"
      assert html =~ ~s(name="rename[title]" value="")
      assert reload(note).title == "Plain"
    end

    test "an event the component does not declare runs nothing", %{conn: conn} do
      note = note("Plain")
      {conn, html} = visit(conn, "/c/notes/#{note.id}")

      conn =
        submit(conn, html, ~s(id="note-rename"), %{
          "_event" => "rename_all",
          "rename[title]" => "Sneaked"
        })

      assert html_response(conn, 200) =~ ~s(id="note-title")
      assert reload(note).title == "Plain"
    end

    test "a screen without the component does not take its event", %{conn: conn} do
      note = note("Plain")
      {conn, html} = visit(conn, "/c/notes/#{note.id}")
      [_, token] = Regex.run(~r/name="_csrf_token" value="([^"]+)"/, html)

      conn =
        conn
        |> recycle()
        |> Plug.Conn.put_private(:plug_skip_csrf_protection, false)
        |> post("/n/notes/#{note.id}", %{
          "_csrf_token" => token,
          "_event" => "rename",
          "rename" => %{"title" => "Sneaked"}
        })

      assert html_response(conn, 200)
      assert reload(note).title == "Plain"
    end
  end

  describe "the same controls with a socket" do
    test "the press form sends its event and fields to the LiveView" do
      note = note("Plain")
      {live_view, socket} = ScreenTest.visit(Router, "/n/notes/#{note.id}", %{"actor" => @actor})

      assert {:ok, _socket} = Buttons.press(live_view, socket, "sdui:archive")
      assert reload(note).archived
    end

    test "the record form saves through phx-submit" do
      {live_view, socket} = ScreenTest.visit(Router, "/n/notes/new", %{"actor" => @actor})
      html = ScreenTest.render(live_view, socket)
      form = form_name(html)

      {:noreply, _socket} =
        live_view.handle_event("save", %{form => %{"title" => "Live"}}, socket)

      assert [%{title: "Live"}] = Ash.read!(Note, actor: @actor, domain: Domain)
    end
  end

  describe "control attributes" do
    def attrs(%{kind: kind, event: event}), do: ["data-optimistic": "#{kind}:#{event}"]

    test "the application's attributes land on every press and form", %{conn: conn} do
      Application.put_env(:ash_sdui, :control_attrs, {__MODULE__, :attrs})
      note = note("Plain")

      {conn, html} = visit(conn, "/n/notes/#{note.id}")
      assert html =~ ~r/<form[^>]*id="sdui-archive-#{note.id}"[^>]*data-optimistic="press:intent"/

      {_conn, html} = visit(conn, "/n/notes/new")
      assert html =~ ~r/<form[^>]*data-optimistic="form:save"/
    end
  end
end
