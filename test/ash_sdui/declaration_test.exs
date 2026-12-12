defmodule AshSDUI.DeclarationTest do
  # FR-DS-1..FR-DS-9: derivation, merge, and recipes. Recipes are passed to
  # Declaration.build/2 explicitly so no test depends on global config.
  use ExUnit.Case, async: true

  alias AshSDUI.Declaration
  alias AshSDUI.Resource.Info
  alias AshSDUI.TestFixtures.DerivedFlagged
  alias AshSDUI.TestFixtures.DerivedNote
  alias AshSDUI.TestFixtures.DerivedNoteUI
  alias AshSDUI.TestFixtures.DerivedTopic
  alias AshSDUI.TestFixtures.FlagRecipe
  alias AshSDUI.TestFixtures.ReadOnlyRecipe

  defp names(entities), do: Enum.map(entities, & &1.name)
  defp by_name(entities, name), do: Enum.find(entities, &(&1.name == name))

  describe "derivation (FR-DS-1, FR-DS-3)" do
    test "public, non-key, non-sensitive attributes become fields in definition order" do
      declaration = Declaration.build(DerivedNote, recipes: [])

      assert names(declaration.fields) == [:title, :body, :pinned, :status, :author_id]
      assert Enum.all?(declaration.fields, &(&1.source == :derived))
    end

    test "labels come from the description, then the humanized name" do
      fields = Declaration.build(DerivedNote, recipes: []).fields

      assert by_name(fields, :title).label == "Headline"
      assert by_name(fields, :body).label == "Body"
      assert by_name(fields, :author_id).label == "Author"
    end

    test "a gettext backend turns humanized labels into msgids" do
      fields = Declaration.build(DerivedNote, recipes: [], gettext_backend: MyApp.Gettext).fields

      assert by_name(fields, :body).label == nil
      assert by_name(fields, :body).label_key == "Body"
      assert by_name(fields, :title).label == "Headline"
    end

    test "widgets, badges, and foreign keys follow attribute types" do
      fields = Declaration.build(DerivedNote, recipes: []).fields

      assert by_name(fields, :pinned).widget == :checkbox
      assert by_name(fields, :status).badge? == true
      assert by_name(fields, :author_id).index? == false
      assert by_name(fields, :title).order < by_name(fields, :body).order
    end
  end

  describe "query derivation (FR-DS-4)" do
    test "strings search, scalars sort, identities and enums filter" do
      [query] = Declaration.build(DerivedNote, recipes: []).queries

      assert query.name == :default
      assert query.search == [:title, :body]
      assert :title in query.sort and :pinned in query.sort
      assert Enum.sort(query.filters) == [:pinned, :status, :title]

      fields = Declaration.build(DerivedNote, recipes: []).fields
      assert by_name(fields, :title).filter? == true
      assert by_name(fields, :body).filter? == false
    end
  end

  describe "view derivation (FR-DS-5)" do
    test "a writable resource gets index, show, new, and edit views" do
      views = Declaration.build(DerivedNote, recipes: []).views

      assert names(views) == [:index, :show, :new, :edit]
      assert by_name(views, :index).read_action == :read
      assert by_name(views, :index).title == "Derived notes"
      assert by_name(views, :new).action == :create
      assert by_name(views, :new).title == "New derived note"
      assert by_name(views, :edit).action == :update
    end

    test "a read-only resource gets no form views" do
      assert names(Declaration.build(DerivedTopic, recipes: []).views) == [:index, :show]
    end
  end

  describe "intent derivation (FR-DS-6)" do
    test "actions become toolbar and row intents" do
      intents = Declaration.build(DerivedNote, recipes: []).intents

      assert names(intents) == [:create, :show, :update, :destroy, :pin, :export]

      assert %{target: {:screen, :new}, placement: :toolbar, style: :primary} =
               by_name(intents, :create)

      assert %{target: {:screen, :edit}, placement: :row} = by_name(intents, :update)

      assert %{target: {:event, "delete"}, style: :destructive, confirm: confirm} =
               by_name(intents, :destroy)

      assert is_binary(confirm)
      assert %{target: {:ash_action, :pin}, placement: :row} = by_name(intents, :pin)
      assert %{target: {:ash_action, :export}, placement: :toolbar} = by_name(intents, :export)
    end

    test "actions that need input are not derived as intents" do
      refute by_name(Declaration.build(DerivedNote, recipes: []).intents, :rename)
    end

    test "a read-only resource only gets the show intent" do
      assert names(Declaration.build(DerivedTopic, recipes: []).intents) == [:show]
    end
  end

  describe "merge (FR-DS-2)" do
    test "a UI module overrides only what it declares" do
      declaration = Declaration.build(DerivedNoteUI, recipes: [])

      assert declaration.resource == DerivedNote
      assert names(declaration.fields) == [:title, :body, :pinned, :status, :author_id]

      body = by_name(declaration.fields, :body)
      assert body.widget == :textarea
      assert body.label == "Body"
      assert body.source == :declared
      assert by_name(declaration.fields, :pinned).hidden == true
      assert by_name(declaration.fields, :title).source == :derived

      destroy = by_name(declaration.intents, :destroy)
      assert destroy.label == "Remove"
      assert destroy.target == {:event, "delete"}
      assert destroy.style == :destructive
      assert by_name(declaration.intents, :export).hidden == true
    end

    test "Info reads the merged declaration" do
      assert names(Info.ui_fields(DerivedNoteUI)) == [:title, :body, :pinned, :status, :author_id]
      assert Info.view(DerivedNote, :index).title == "Derived notes"
      assert Info.declaration(DerivedNote) == Info.declaration(DerivedNote)
    end

    test "existing declared defaults are still filled" do
      [field] = Info.ui_fields(AshSDUI.TestFixtures.ResourceExtension.AttrDefaults)

      assert field.order == 0
      assert field.hidden == false
      assert field.filter? == false
    end
  end

  describe "recipes (FR-DS-9)" do
    test "a recipe matched by extension contributes fields, intents, and views" do
      declaration = Declaration.build(DerivedFlagged, recipes: [FlagRecipe])

      flagged = by_name(declaration.fields, :flagged)
      assert flagged.label == "Flag"
      assert flagged.badge? == true
      assert flagged.widget == :checkbox
      assert flagged.source == {:recipe, FlagRecipe}

      assert by_name(declaration.intents, :toggle_flag).target == {:event, "toggle_flag"}
      assert by_name(declaration.views, :index).title == "Flagged items"
    end

    test "a recipe does not touch resources it does not match" do
      declaration = Declaration.build(DerivedNote, recipes: [FlagRecipe])

      refute by_name(declaration.intents, :toggle_flag)
      assert by_name(declaration.views, :index).title == "Derived notes"
    end

    test "a predicate recipe matches by resource shape" do
      topic_views = Declaration.build(DerivedTopic, recipes: [ReadOnlyRecipe]).views
      note_views = Declaration.build(DerivedNote, recipes: [ReadOnlyRecipe]).views

      assert by_name(topic_views, :index).title == "Catalog"
      assert by_name(note_views, :index).title == "Derived notes"
    end

    test "declared metadata wins over recipes" do
      declaration = Declaration.build(DerivedNoteUI, recipes: [ReadOnlyRecipe, FlagRecipe])
      assert by_name(declaration.fields, :body).widget == :textarea
    end
  end
end
