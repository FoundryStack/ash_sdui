defmodule AshSDUI.I18nTest do
  use ExUnit.Case, async: false

  alias AshSDUI.I18n
  alias AshSDUI.TestFixtures.LiveResourceBlog, as: Blog
  alias AshSDUI.TestFixtures.LiveResourcePost, as: Post

  defmodule PostUI do
    use AshSDUI.Resource.Standalone

    sdui do
      for_resource(AshSDUI.TestFixtures.LiveResourcePost)
      gettext_backend(AshSDUI.TestLabelGettext)
      view(:index, recipe: :collection, read_action: :read, title: "Posts")
      ui_field(:title, label_key: "post.title", index?: true)
    end
  end

  defmodule PostsLive do
    use AshSDUI.LiveResource, ui: PostUI, view: :index, domain: Blog
  end

  setup do
    AshSDUI.TestHelper.stop_ets(Post)
    previous = Application.get_env(:ash_sdui, :gettext)

    on_exit(fn ->
      if previous,
        do: Application.put_env(:ash_sdui, :gettext, previous),
        else: Application.delete_env(:ash_sdui, :gettext)
    end)

    :ok
  end

  defp html(rendered) do
    rendered
    |> Phoenix.HTML.Safe.to_iodata()
    |> IO.iodata_to_binary()
  end

  defp translated?(%Expo.Message.Singular{msgstr: msgstr}), do: IO.iodata_to_binary(msgstr) != ""

  defp translated?(%Expo.Message.Plural{msgstr: msgstr}),
    do: Enum.all?(Map.values(msgstr), &(IO.iodata_to_binary(&1) != ""))

  defp mount(session) do
    socket = %Phoenix.LiveView.Socket{assigns: %{__changed__: %{}, flash: %{}}}
    {:ok, socket} = PostsLive.mount(%{}, session, socket)
    socket
  end

  test "without a backend the English msgid is returned with bindings" do
    Application.delete_env(:ash_sdui, :gettext)

    assert I18n.t("Refreshed %{binding}.", binding: "feed") == "Refreshed feed."

    assert I18n.tn("%{count} update is syncing.", "%{count} updates are syncing.", 2) ==
             "2 updates are syncing."
  end

  test "a Russian locale renders built-in strings and label_key labels in Russian" do
    Application.put_env(:ash_sdui, :gettext, AshSDUI.TestGettext)

    socket = mount(%{"locale" => "ru"})
    output = html(AshSDUI.LiveResource.render_resource(socket.assigns))

    assert output =~ "Нет записей"
    refute output =~ "No records"

    Ash.create!(Post, %{title: "Hello"}, action: :create, domain: Blog)
    {:noreply, refreshed} = PostsLive.handle_event("refresh", %{}, socket)

    assert refreshed.assigns.flash["info"] == "Представление обновлено."
    assert html(AshSDUI.LiveResource.render_resource(refreshed.assigns)) =~ "Заголовок"
  end

  test "the default locale keeps English strings with a backend configured" do
    Application.put_env(:ash_sdui, :gettext, AshSDUI.TestGettext)

    output = html(AshSDUI.LiveResource.render_resource(mount(%{}).assigns))

    assert output =~ "No records"
  end

  test "Russian plural forms come from the shipped catalogue" do
    Application.put_env(:ash_sdui, :gettext, AshSDUI.TestGettext)

    Gettext.with_locale(AshSDUI.TestGettext, "ru", fn ->
      assert I18n.tn("%{count} update is syncing.", "%{count} updates are syncing.", 5) ==
               "5 обновлений синхронизируются."
    end)
  end

  test "intent dispatch messages are translated" do
    Application.put_env(:ash_sdui, :gettext, AshSDUI.TestGettext)
    alias AshSDUI.TestFixtures.{Ticket, TicketLive}

    socket = TicketLive.open(Ash.create!(Ticket, %{title: "Printer"}))
    I18n.put_locale("ru")

    failed = TicketLive.event(socket, "intent", %{"intent" => "missing"})
    assert Phoenix.Flash.get(failed.assigns.flash, :error) == "Не удалось выполнить действие."

    pinged = TicketLive.event(socket, "intent", %{"intent" => "ping"})
    assert Phoenix.Flash.get(pinged.assigns.flash, :info) == "Событие ping отправлено."
  end

  test "every built-in msgid is in the template and translated to Russian" do
    msgids =
      Path.wildcard("lib/**/*.ex")
      |> Enum.flat_map(fn path ->
        Regex.scan(~r/I18n\.tn?\(\s*"((?:[^"\\]|\\.)*)"/, File.read!(path),
          capture: :all_but_first
        )
      end)
      |> List.flatten()
      |> Enum.uniq()

    pot = Expo.PO.parse_file!("priv/gettext/ash_sdui.pot")
    ru = Expo.PO.parse_file!("priv/gettext/ru/LC_MESSAGES/ash_sdui.po")
    pot_ids = Enum.map(pot.messages, &Expo.Message.key/1) |> Enum.map(&elem(&1, 1))

    translated =
      for message <- ru.messages,
          translated?(message),
          do: message |> Expo.Message.key() |> elem(1)

    assert msgids -- pot_ids == []
    assert pot_ids -- translated == []
  end
end
