defmodule AshSDUI.OptionLoadingTest do
  use ExUnit.Case, async: false

  alias AshSDUI.Form
  alias AshSDUI.TestFixtures.RelationshipArticle
  alias AshSDUI.TestFixtures.RelationshipArticleUI
  alias AshSDUI.TestFixtures.RelationshipAuthor
  alias AshSDUI.TestFixtures.RelationshipSelectDomain, as: Domain

  defmodule CountedUI do
    use AshSDUI.Resource.Standalone

    sdui do
      for_resource(AshSDUI.TestFixtures.RelationshipArticle)
      view(:new, recipe: :form, action: :create)
      view(:edit, recipe: :form, action: :update)
      ui_field(:title, label: "Title", order: 1)
      ui_field(:author_id, label: "Author", order: 2, read_action: :counted)
    end
  end

  defmodule CountedLive do
    use AshSDUI.LiveResource, ui: CountedUI, view: :new, domain: Domain
  end

  setup do
    AshSDUI.TestHelper.stop_ets(RelationshipAuthor)
    AshSDUI.TestHelper.stop_ets(RelationshipArticle)
    on_exit(fn -> Application.delete_env(:ash_sdui, :option_limit) end)
    :ok
  end

  defp author(name),
    do: Ash.create!(RelationshipAuthor, %{username: name}, action: :create, domain: Domain)

  defp author_field(opts) do
    fields =
      RelationshipArticleUI
      |> Form.fields(:create)
      |> Enum.map(&%{&1 | option_sort: [username: :asc]})

    RelationshipArticleUI
    |> Form.hydrate(:create, fields, [domain: Domain] ++ opts)
    |> Enum.find(&(&1.name == :author_id))
  end

  defp html(rendered), do: rendered |> Phoenix.HTML.Safe.to_iodata() |> IO.iodata_to_binary()

  defp connected_socket,
    do: %Phoenix.LiveView.Socket{transport_pid: self(), assigns: %{__changed__: %{}, flash: %{}}}

  test "relationship options stop at the configured limit and say there are more" do
    for name <- ~w(ann bob cid), do: author(name)
    Application.put_env(:ash_sdui, :option_limit, 2)

    field = author_field([])

    assert Enum.map(field.options, &elem(&1, 0)) == ["ann", "bob"]
    assert field.options_truncated?
  end

  test "the default limit is 50" do
    for n <- 1..51, do: author("author-#{n}")

    field = author_field([])

    assert length(field.options) == 50
    assert field.options_truncated?
  end

  test "a search term filters options on the server by their label" do
    for name <- ~w(Anna Bob Hanna), do: author(name)

    field = author_field(limit: 1, search: %{author_id: "ANN"})

    assert field.option_search == "ANN"
    assert [{"Anna", _id}] = field.options
    assert field.options_truncated?
  end

  test "a selected value outside the limit stays among the options" do
    for name <- ~w(ann bob), do: author(name)
    zed = author("zed")

    field =
      author_field(limit: 1, selected: %{author_id: [zed.id]}, search: %{author_id: "a"})

    assert {"zed", zed.id} in field.options
  end

  test "enum options follow the same limit and search" do
    [field] =
      AshSDUI.TestFixtures.EnumSelectResource
      |> Form.fields(:create)
      |> Enum.filter(&(&1.name == :visibility))
      |> then(&Form.hydrate(AshSDUI.TestFixtures.EnumSelectResource, :create, &1, limit: 1))

    assert length(field.options) == 1
    assert field.options_truncated?
  end

  test "a failed load leaves a field-level message instead of raising" do
    author("ann")
    fields = Form.fields(RelationshipArticleUI, :create)

    broken =
      Enum.map(fields, &if(&1.name == :author_id, do: %{&1 | read_action: :nope}, else: &1))

    field =
      RelationshipArticleUI
      |> Form.hydrate(:create, broken, domain: Domain)
      |> Enum.find(&(&1.name == :author_id))

    assert field.options == []
    assert field.options_error == "Could not load the options."
  end

  test "options load on the connected mount only, once, not again on handle_params" do
    author("ann")

    {:ok, dead} = CountedLive.mount(%{}, %{}, %Phoenix.LiveView.Socket{})
    refute_received {:options_read, _}
    assert Enum.find(dead.assigns.ash_sdui_view.fields, &(&1.name == :author_id)).options == []

    {:ok, socket} = CountedLive.mount(%{}, %{}, connected_socket())
    assert_received {:options_read, RelationshipAuthor}

    assert [{"ann", _}] =
             Enum.find(socket.assigns.ash_sdui_view.fields, &(&1.name == :author_id)).options

    {:noreply, socket} = CountedLive.handle_params(%{}, "http://test/articles/new", socket)
    refute_received {:options_read, _}

    assert [{"ann", _}] =
             Enum.find(socket.assigns.ash_sdui_view.fields, &(&1.name == :author_id)).options
  end

  test "a truncated select renders a search box that narrows its options" do
    for name <- ~w(ann bob), do: author(name)
    Application.put_env(:ash_sdui, :option_limit, 1)

    {:ok, socket} = CountedLive.mount(%{}, %{}, connected_socket())
    output = socket.assigns |> AshSDUI.LiveResource.render_resource() |> html()
    assert output =~ ~s(name="ash_sdui_option_search[author_id]")

    {:noreply, socket} =
      CountedLive.handle_event(
        "validate",
        %{
          "_target" => ["ash_sdui_option_search", "author_id"],
          "ash_sdui_option_search" => %{"author_id" => "bo"}
        },
        socket
      )

    field = Enum.find(socket.assigns.ash_sdui_view.fields, &(&1.name == :author_id))
    assert Enum.map(field.options, &elem(&1, 0)) == ["bob"]
    assert socket.assigns |> AshSDUI.LiveResource.render_resource() |> html() =~ ~s(value="bo")
  end

  test "a load failure on a mounted form shows the message next to the field" do
    {:ok, socket} = CountedLive.mount(%{}, %{}, connected_socket())

    fields =
      Enum.map(socket.assigns.ash_sdui_view.fields, fn
        %{name: :author_id} = field -> %{field | options_error: "Could not load the options."}
        field -> field
      end)

    socket = put_in(socket.assigns.ash_sdui_view.fields, fields)
    output = socket.assigns |> AshSDUI.LiveResource.render_resource() |> html()

    assert output =~ "Could not load the options."
    assert output =~ "<form"
  end
end
