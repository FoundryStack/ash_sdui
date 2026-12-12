defmodule AshSDUI.FormTest do
  use ExUnit.Case, async: false
  import Phoenix.LiveViewTest

  alias AshSDUI.Components.FieldInput
  alias AshSDUI.TestFixtures.ComponentFormResource
  alias AshSDUI.TestFixtures.DisplayFieldResource
  alias AshSDUI.TestFixtures.FormResource
  alias AshSDUI.TestFixtures.RelationshipArticle
  alias AshSDUI.TestFixtures.RelationshipArticleNestedUI
  alias AshSDUI.TestFixtures.RelationshipArticleTag
  alias AshSDUI.TestFixtures.RelationshipArticleUI
  alias AshSDUI.TestFixtures.RelationshipAuthor
  alias AshSDUI.TestFixtures.RelationshipComment
  alias AshSDUI.TestFixtures.RelationshipCover
  alias AshSDUI.TestFixtures.RelationshipSelectDomain
  alias AshSDUI.TestFixtures.RelationshipTag

  setup do
    for resource <- [
          RelationshipArticle,
          RelationshipArticleTag,
          RelationshipAuthor,
          RelationshipCover,
          RelationshipComment,
          RelationshipTag
        ] do
      AshSDUI.TestHelper.reset_ets(resource)
    end

    :ok
  end

  test "fields/2 returns visible accepted attributes in order" do
    fields = AshSDUI.Form.fields(FormResource, :create)

    assert Enum.map(fields, & &1.name) == [:title, :body, :email]
    assert Enum.map(fields, & &1.label) == ["Title", "Body", "Email"]
  end

  describe "display fields" do
    test "fields/2 returns form?: true fields the action does not accept as read-only display" do
      fields = AshSDUI.Form.fields(DisplayFieldResource, :update)

      assert Enum.map(fields, &{&1.name, &1.input_source, Map.get(&1, :readonly?, false)}) == [
               {:number, :display, true},
               {:stage, :display, true},
               {:title, :attribute, false}
             ]

      assert Enum.all?(fields, &(&1.required == false))
    end

    test "FieldInput renders a display field without a submitted name" do
      form = Phoenix.Component.to_form(%{"number" => "N-7", "stage" => "closed"}, as: "doc")

      [number, stage | _] =
        DisplayFieldResource
        |> AshSDUI.Form.fields(:update)
        |> then(&AshSDUI.Form.hydrate(DisplayFieldResource, :update, &1))

      html = render_component(&FieldInput.render/1, form: form, field: number)
      assert html =~ ~s(data-display="number")
      assert html =~ ~s(value="N-7")
      assert html =~ "readonly"
      refute html =~ "name="

      html = render_component(&FieldInput.render/1, form: form, field: stage)
      assert html =~ ~s(value="Closed")
      refute html =~ "name="
    end
  end

  test "fields/2 honors widget metadata" do
    fields = AshSDUI.Form.fields(FormResource, :create)

    assert Enum.find(fields, &(&1.name == :body)).widget == :textarea
    assert Enum.find(fields, &(&1.name == :email)).widget == :email
  end

  test "fields/2 includes custom field component metadata" do
    [field] = AshSDUI.Form.fields(ComponentFormResource, :create)
    assert field.field_component == ExampleFieldComponent
  end

  test "fields/2 infers relationship selectors across relation kinds" do
    fields = AshSDUI.Form.fields(RelationshipArticleUI, :create)

    assert Enum.find(fields, &(&1.name == :author_id)).widget == :select
    assert Enum.find(fields, &(&1.name == :author_id)).relationship == :author
    assert Enum.find(fields, &(&1.name == :cover_id)).widget == :select
    assert Enum.find(fields, &(&1.name == :cover_id)).relationship == :cover
    assert Enum.find(fields, &(&1.name == :comment_ids)).widget == :multiselect
    assert Enum.find(fields, &(&1.name == :comment_ids)).relationship == :comments
    assert Enum.find(fields, &(&1.name == :tag_ids)).widget == :multiselect
    assert Enum.find(fields, &(&1.name == :tag_ids)).relationship == :tags
  end

  test "hydrate/4 loads relationship selector options" do
    author =
      Ash.create!(RelationshipAuthor, %{username: "author-one"},
        action: :create,
        domain: RelationshipSelectDomain
      )

    cover =
      Ash.create!(RelationshipCover, %{title: "Feature Cover"},
        action: :create,
        domain: RelationshipSelectDomain
      )

    comment =
      Ash.create!(RelationshipComment, %{body: "First comment"},
        action: :create,
        domain: RelationshipSelectDomain
      )

    tag =
      Ash.create!(RelationshipTag, %{name: "news"},
        action: :create,
        domain: RelationshipSelectDomain
      )

    fields =
      AshSDUI.Form.hydrate(
        RelationshipArticleUI,
        :create,
        AshSDUI.Form.fields(RelationshipArticleUI, :create),
        domain: RelationshipSelectDomain
      )

    assert Enum.find(fields, &(&1.name == :author_id)).options == [{"author-one", author.id}]
    assert Enum.find(fields, &(&1.name == :cover_id)).options == [{"Feature Cover", cover.id}]

    assert Enum.find(fields, &(&1.name == :comment_ids)).options == [
             {"First comment", comment.id}
           ]

    assert Enum.find(fields, &(&1.name == :tag_ids)).options == [{"news", tag.id}]
  end

  test "nested_forms/2 resolves nested relationship forms and join metadata" do
    [cover, comments, tags] =
      AshSDUI.Form.nested_forms(RelationshipArticleNestedUI, :create_nested)

    assert cover.name == :cover
    assert cover.style == :single
    assert cover.interaction_mode == :create_or_update_inline
    assert Enum.map(cover.fields, & &1.name) == [:title]

    assert comments.name == :comments
    assert comments.style == :list
    assert comments.allow_add? == true
    assert Enum.map(comments.fields, & &1.name) == [:body]

    assert tags.name == :tags
    assert tags.interaction_mode == :many_to_many_with_join
    assert Enum.map(tags.fields, & &1.name) == [:name]
    assert Enum.map(tags.nested_forms, & &1.name) == [:_join]
    assert hd(tags.nested_forms).fields |> Enum.map(& &1.name) == [:position]
  end

  test "initial_params/2 derives edit defaults for relationship arguments" do
    author =
      Ash.create!(RelationshipAuthor, %{username: "editor"},
        action: :create,
        domain: RelationshipSelectDomain
      )

    cover =
      Ash.create!(RelationshipCover, %{title: "Hero"},
        action: :create,
        domain: RelationshipSelectDomain
      )

    comment =
      Ash.create!(RelationshipComment, %{body: "Selected"},
        action: :create,
        domain: RelationshipSelectDomain
      )

    tag =
      Ash.create!(RelationshipTag, %{name: "featured"},
        action: :create,
        domain: RelationshipSelectDomain
      )

    article =
      Ash.create!(
        RelationshipArticle,
        %{
          title: "Article",
          author_id: author.id,
          cover_id: cover.id,
          comment_ids: [comment.id],
          tag_ids: [tag.id]
        },
        action: :create,
        domain: RelationshipSelectDomain
      )
      |> Ash.load!([:cover, :comments, :tags], domain: RelationshipSelectDomain)

    fields =
      AshSDUI.Form.hydrate(
        RelationshipArticleUI,
        :update,
        AshSDUI.Form.fields(RelationshipArticleUI, :update),
        domain: RelationshipSelectDomain
      )

    assert AshSDUI.Form.initial_params(article, fields) == %{
             "cover_id" => cover.id,
             "comment_ids" => [comment.id],
             "tag_ids" => [tag.id]
           }
  end

  test "prepare_params/2 fills missing multiselect fields with empty lists" do
    fields = AshSDUI.Form.fields(RelationshipArticleUI, :update)

    assert AshSDUI.Form.prepare_params(%{"title" => "Article"}, fields) == %{
             "title" => "Article",
             "comment_ids" => [],
             "tag_ids" => []
           }
  end

  test "field input renders generated select and multiselect widgets" do
    form =
      Phoenix.Component.to_form(
        %{"author_id" => "author-1", "comment_ids" => ["comment-1"]},
        as: "article"
      )

    select_html =
      render_component(&FieldInput.render/1, %{
        form: form,
        field: %{
          name: :author_id,
          widget: :select,
          prompt: "Choose author",
          options: [{"Author One", "author-1"}]
        }
      })

    multiselect_html =
      render_component(&FieldInput.render/1, %{
        form: form,
        field: %{
          name: :comment_ids,
          widget: :multiselect,
          options: [{"Comment One", "comment-1"}]
        }
      })

    assert select_html =~ ~s(<select)
    assert select_html =~ ~s(<option value="">Choose author</option>)
    assert select_html =~ ~s(selected value="author-1")
    assert multiselect_html =~ ~s(name="article[comment_ids][]")
    assert multiselect_html =~ ~s(selected value="comment-1")
  end
end
