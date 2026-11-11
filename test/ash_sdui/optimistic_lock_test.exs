defmodule AshSDUI.OptimisticLockTest do
  use ExUnit.Case, async: false

  alias Ash.Error.Changes.InvalidChanges
  alias AshSDUI.OptimisticLock

  defmodule Domain do
    use Ash.Domain, validate_config_inclusion?: false

    resources do
      allow_unregistered?(true)
    end
  end

  defmodule Doc do
    use Ash.Resource, domain: AshSDUI.OptimisticLockTest.Domain, data_layer: Ash.DataLayer.Ets

    attributes do
      uuid_primary_key(:id)
      attribute(:title, :string, public?: true)
      attribute(:editor, :string, public?: true)
      attribute(:version, :integer, default: 1, allow_nil?: false, public?: true)
      update_timestamp(:updated_at)
    end

    actions do
      defaults([:read, create: [:title, :editor]])

      update :update do
        require_atomic?(false)
        accept([:title, :editor])
      end

      update :locked do
        require_atomic?(false)
        accept([:title])
        change(optimistic_lock(:version))
      end
    end
  end

  @lock OptimisticLock.config(version: :version, by: :editor, at: :updated_at)

  setup do
    Ash.DataLayer.Ets.stop(Doc)
    {:ok, doc: Ash.create!(Doc, %{title: "One", editor: "ann"})}
  end

  defp update(doc, params, lock, action \\ :update) do
    doc
    |> Ash.Changeset.for_update(action, params)
    |> OptimisticLock.prepare(lock)
    |> Ash.update()
  end

  test "config/1 takes an attribute or a keyword" do
    assert OptimisticLock.config(nil) == nil
    assert OptimisticLock.config(:version) == %{version: :version, by: nil, at: nil}
    assert @lock == %{version: :version, by: :editor, at: :updated_at}
  end

  test "a current version saves and bumps the version", %{doc: doc} do
    assert {:ok, %{version: 2, title: "Two"}} = update(doc, %{title: "Two"}, @lock)
  end

  test "a stale version is rejected with who and when", %{doc: doc} do
    {:ok, _} = update(doc, %{title: "Theirs", editor: "bo"}, @lock)

    assert {:error, error} = update(doc, %{title: "Mine"}, @lock)
    assert [%InvalidChanges{message: message, vars: vars}] = error.errors
    assert message == "Changed by %{by} at %{at}: reload the form"
    assert vars[:by] == "bo"
    assert vars[:at] =~ ~r/^\d{4}-\d\d-\d\d \d\d:\d\d$/
    assert Ash.get!(Doc, doc.id).title == "Theirs"
  end

  test "an action that already bumps the version is bumped once", %{doc: doc} do
    assert {:ok, %{version: 2}} = update(doc, %{title: "Two"}, @lock, :locked)
  end

  test "without a lock or on a create the changeset passes through", %{doc: doc} do
    changeset = Ash.Changeset.for_update(doc, :update, %{title: "Two"})
    assert OptimisticLock.prepare(changeset, nil) == changeset

    create = Ash.Changeset.for_create(Doc, :create, %{title: "New"})
    assert OptimisticLock.prepare(create, @lock) == create
  end

  describe "form base errors" do
    test "a stale form submit yields the translatable template and vars", %{doc: doc} do
      {:ok, _} = update(doc, %{title: "Theirs", editor: "bo"}, @lock)
      form = AshPhoenix.Form.for_update(doc, :update, as: "doc")

      assert {:error, form} =
               AshPhoenix.Form.submit(form,
                 params: %{"title" => "Mine"},
                 before_submit: &OptimisticLock.prepare(&1, @lock)
               )

      assert [{"Changed by %{by} at %{at}: reload the form", [by: "bo", at: _]}] =
               AshSDUI.Form.base_errors(form, [:title], & &1)

      assert [message] = AshSDUI.Form.base_errors(form, [:title])
      assert message =~ ~r/^Changed by bo at \d{4}-\d\d-\d\d \d\d:\d\d: reload the form$/
    end

    test "a data layer stale record maps to a plain message", %{doc: doc} do
      form = AshPhoenix.Form.for_update(doc, :update, as: "doc")

      assert {:error, form} =
               AshPhoenix.Form.submit(form,
                 params: %{"title" => "Mine"},
                 before_submit: &Ash.Changeset.filter(&1, version: 99)
               )

      assert AshSDUI.Form.base_errors(form, [:title]) == [
               "Changed by someone else: reload the form"
             ]
    end
  end

  test "stale_error/2 falls back when who or when is unknown" do
    assert %{message: "Changed by someone else: reload the form"} =
             OptimisticLock.stale_error(%{}, OptimisticLock.config(:version))

    assert %{message: "Changed by %{by}: reload the form", vars: [by: "bo"]} =
             OptimisticLock.stale_error(%{editor: "bo"}, %{
               version: :version,
               by: :editor,
               at: nil
             })

    assert %{message: "Changed at %{at}: reload the form", vars: [at: "2026-11-11 09:05"]} =
             OptimisticLock.stale_error(
               %{updated_at: ~U[2026-11-11 09:05:00Z]},
               %{version: :version, by: nil, at: :updated_at}
             )
  end
end
