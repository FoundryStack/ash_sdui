defmodule AshSDUI.IntentToolbarAvailabilityTest do
  use ExUnit.Case, async: false
  import Phoenix.LiveViewTest

  alias AshSDUI.Components.IntentBar
  alias AshSDUI.Intent
  alias AshSDUI.TestFixtures.Secure.{Actor, Note}

  @admin %Actor{id: "admin-1", company_id: "c1", role: :admin}
  @member %Actor{id: "member-1", company_id: "c1", role: :member}
  @denied "You are not allowed to do that."

  defmodule NoteUI do
    use AshSDUI.Resource.Standalone

    sdui do
      for_resource(AshSDUI.TestFixtures.Secure.Note)

      ui_intent(:create, label: "New note", target: {:ash_action, :create}, forbidden: :hide)
      ui_intent(:export, label: "Export", target: {:event, "export"})
    end
  end

  defmodule Rules do
    def enabled?(nil, %{assigns: %{exports?: false}}), do: {false, "Exports are off"}
    def enabled?(_record, _context), do: true
  end

  defp context(actor, assigns \\ %{}), do: %{actor: actor, tenant: "c1", assigns: assigns}

  defp create(attrs \\ []) do
    Map.merge(
      %{name: :create, label: "New", target: {:ash_action, :create}, resource: Note},
      Map.new(attrs)
    )
  end

  describe "availability/3 without a record" do
    test "runs available_when with a nil record" do
      intent = create(available_when: {Rules, :enabled?})

      assert Intent.availability(intent, nil, context(@admin, %{exports?: false})) ==
               {:disabled, "Exports are off"}

      assert Intent.availability(intent, nil, context(@admin, %{exports?: true})) == :ok
    end

    test "checks the actor's policy on the intent's resource and action" do
      assert Intent.availability(create(), nil, context(@member)) == {:disabled, @denied}
      assert Intent.availability(create(), nil, context(@admin)) == :ok
    end

    test "takes the resource from a resource module given as the subject" do
      intent = Map.delete(create(), :resource)

      assert Intent.availability(intent, Note, context(@member)) == {:disabled, @denied}
      assert Intent.availability(intent, Note, context(@admin)) == :ok
    end

    test "an intent resolved from a UI module knows its resource" do
      intent = NoteUI |> AshSDUI.Resource.Info.ui_intents() |> hd() |> Intent.resolve(NoteUI)

      assert intent.resource == Note
      assert Intent.availability(intent, nil, context(@member)) == :hidden
    end

    test "a keyword rule needs a record and is skipped without one" do
      assert Intent.availability(create(available_when: [archived: false]), nil, context(@admin)) ==
               :ok
    end
  end

  describe "forbidden: separate from unavailable:" do
    test "forbidden: :hide hides a policy denial" do
      assert Intent.availability(create(forbidden: :hide), nil, context(@member)) == :hidden
    end

    test "a rule denial keeps unavailable: while a policy denial follows forbidden:" do
      rule = fn _record, %{assigns: assigns} -> Map.get(assigns, :open?, true) end
      intent = create(available_when: rule, unavailable: :disable, forbidden: :hide)

      assert Intent.availability(intent, nil, context(@admin, %{open?: false})) ==
               {:disabled, "Not available"}

      assert Intent.availability(intent, nil, context(@member)) == :hidden

      flipped = create(available_when: rule, unavailable: :hide, forbidden: :disable)

      assert Intent.availability(flipped, nil, context(@admin, %{open?: false})) == :hidden
      assert Intent.availability(flipped, nil, context(@member)) == {:disabled, @denied}
    end

    test "without forbidden: a policy denial follows unavailable: as before" do
      assert Intent.availability(create(unavailable: :hide), nil, context(@member)) == :hidden
      assert Intent.availability(create(), nil, context(@member)) == {:disabled, @denied}
    end

    test "config :ash_sdui, :forbidden sets the default for intents without forbidden:" do
      Application.put_env(:ash_sdui, :forbidden, :hide)
      on_exit(fn -> Application.delete_env(:ash_sdui, :forbidden) end)

      assert Intent.availability(create(), nil, context(@member)) == :hidden

      assert Intent.availability(create(forbidden: :disable), nil, context(@member)) ==
               {:disabled, @denied}
    end
  end

  describe "IntentBar toolbar" do
    test "hides a create intent the actor may not run and shows it to one who may" do
      render = fn actor ->
        render_component(&IntentBar.render/1, ui: NoteUI, context: context(actor))
      end

      refute render.(@member) =~ "New note"
      assert render.(@admin) =~ "New note"
    end
  end
end
