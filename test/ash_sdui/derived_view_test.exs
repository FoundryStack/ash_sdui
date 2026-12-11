defmodule AshSDUI.DerivedViewTest do
  # FR-DS-1, FR-DS-7, FR-DS-8, FR-DS-10: views resolved from bare Ash resources.
  use ExUnit.Case, async: false

  alias AshSDUI.TestFixtures.DerivedGuarded
  alias AshSDUI.TestFixtures.DerivedNote
  alias AshSDUI.TestFixtures.DerivedNoteUI
  alias AshSDUI.TestFixtures.RelationshipArticle
  alias AshSDUI.View

  defp names(entities), do: Enum.map(entities, & &1.name)
  defp by_name(entities, name), do: Enum.find(entities, &(&1.name == name))

  test "a resource without a UI module resolves an index view" do
    assert {:ok, view} = View.resolve(DerivedNote, :index)

    assert view.resource == DerivedNote
    assert view.recipe == :collection
    assert view.action == :read
    assert view.assigns.title == "Derived notes"
    assert names(view.fields) == [:title, :body, :pinned, :status]
    assert view.state.query.search_fields == [:title, :body]
    assert {:ok, _layout} = View.to_layout(view)
  end

  test "screen targets resolve against the default or given base path (FR-DS-10)" do
    assert {:ok, view} = View.resolve(DerivedNote, :index)
    assert by_name(view.intents, :create).target == {:navigate, "/derived_notes/new"}
    assert by_name(view.intents, :update).target == {:navigate, "/derived_notes/:id/edit"}

    assert {:ok, view} = View.resolve(DerivedNote, :index, base_path: "/admin/notes")
    assert by_name(view.intents, :show).target == {:navigate, "/admin/notes/:id"}
  end

  test "a screen does not link to itself" do
    assert {:ok, view} = View.resolve(DerivedNote, :show)

    refute by_name(view.intents, :show)
    assert by_name(view.intents, :update)
    assert view.assigns.title == "Derived note"
  end

  test "hidden declared fields and intents drop out of resolved views" do
    assert {:ok, view} = View.resolve(DerivedNoteUI, :index)

    refute by_name(view.fields, :pinned)
    refute by_name(view.intents, :export)
    assert by_name(view.intents, :destroy).label == "Remove"
  end

  test "form views use derived fields accepted by the action (FR-DS-7)" do
    assert {:ok, view} = View.resolve(DerivedNote, :new)

    assert view.action == :create
    assert names(view.fields) == [:title, :body, :pinned, :status, :author_id]
    assert by_name(view.fields, :pinned).widget == :checkbox
    assert %{relationship: :author, widget: :select} = by_name(view.fields, :author_id)
  end

  test "map-typed managed arguments derive nested forms without the parent key (FR-DS-7)" do
    nested = AshSDUI.Form.nested_forms(RelationshipArticle, :create_nested)

    assert Enum.map(nested, & &1.relationship) == [:cover, :comments, :tags]
    assert AshSDUI.Form.nested_forms(RelationshipArticle, :create) == []

    comments = Enum.find(nested, &(&1.relationship == :comments))
    refute Enum.any?(comments.fields, &(&1.name == :article_id))
  end

  test "id-typed managed arguments derive pickers only on their own action (FR-DS-7)" do
    create_fields = AshSDUI.Form.fields(RelationshipArticle, :create)
    assert %{relationship: :tags, widget: :multiselect} = by_name(create_fields, :tag_ids)

    nested_fields = AshSDUI.Form.fields(RelationshipArticle, :create_nested)
    refute by_name(nested_fields, :tag_ids)
  end

  test "policies remove intents the actor cannot run (FR-DS-8)" do
    assert {:ok, anonymous} = View.resolve(DerivedGuarded, :index)
    assert names(anonymous.intents) == [:show]

    assert {:ok, signed_in} = View.resolve(DerivedGuarded, :index, context: %{actor: %{id: 1}})
    assert names(signed_in.intents) == [:create, :show, :update, :destroy]
  end
end
