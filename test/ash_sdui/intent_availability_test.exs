defmodule AshSDUI.IntentAvailabilityTest do
  use ExUnit.Case, async: true
  import Phoenix.LiveViewTest

  alias AshSDUI.Components.IntentBar
  alias AshSDUI.Intent

  defmodule Rules do
    def open?(%{state: :closed}, %{actor: actor}), do: {false, "Closed by #{actor}"}
    def open?(_record, _context), do: true

    def owner?(record, _context, owner), do: record.owner == owner
  end

  defp intent(attrs) do
    Map.merge(%{name: :ship, label: "Ship", target: {:ash_action, :ship}}, Map.new(attrs))
  end

  describe "availability/3" do
    test "a keyword rule allows listed values" do
      rule = intent(available_when: [state: [:open, :held]], unavailable_reason: "Closed")

      assert Intent.availability(rule, %{state: :open}) == :ok
      assert Intent.availability(rule, %{state: :closed}) == {:disabled, "Closed"}
    end

    test "a single allowed value and the default reason" do
      rule = intent(available_when: [state: :open])

      assert Intent.availability(rule, %{state: :held}) == {:disabled, "Not available"}
    end

    test "an MFA rule gets the record and context and can give a reason" do
      rule = intent(available_when: {Rules, :open?})

      assert Intent.availability(rule, %{state: :open}, %{actor: "ann"}) == :ok

      assert Intent.availability(rule, %{state: :closed}, %{actor: "ann"}) ==
               {:disabled, "Closed by ann"}
    end

    test "extra MFA args and 2-arity functions" do
      assert Intent.availability(intent(available_when: {Rules, :owner?, ["bo"]}), %{owner: "bo"}) ==
               :ok

      assert Intent.availability(intent(available_when: fn _r, _c -> false end), %{}) ==
               {:disabled, "Not available"}
    end

    test "unavailable: :hide hides instead of disabling" do
      rule = intent(available_when: [state: :open], unavailable: :hide)

      assert Intent.availability(rule, %{state: :closed}) == :hidden
    end

    test "no rule or no record means available" do
      assert Intent.availability(intent([]), %{state: :closed}) == :ok
      assert Intent.availability(intent(available_when: [state: :open]), nil) == :ok
      assert Intent.availability(intent(available_when: [state: :open]), SomeResource) == :ok
    end
  end

  describe "boolean rules" do
    test "visible_when: true always shows the intent and false hides it" do
      render = fn rule ->
        render_component(&IntentBar.render/1,
          ui: nil,
          bindings: %{},
          intents: [intent(target: {:event, "ship"}, visible_when: rule)]
        )
      end

      assert render.(true) =~ "Ship"
      refute render.(false) =~ "Ship"
    end

    test "enabled_when, loading_when and available_when take booleans as constants" do
      assert %{enabled?: true, loading?: false} =
               Intent.presentation(intent(enabled_when: true, loading_when: false), nil, %{
                 bindings: %{}
               })

      assert %{enabled?: false, loading?: true} =
               Intent.presentation(intent(enabled_when: false, loading_when: true), nil, %{
                 bindings: %{}
               })

      assert Intent.availability(intent(available_when: true), %{state: :closed}) == :ok

      assert Intent.availability(intent(available_when: false), %{state: :open}) ==
               {:disabled, "Not available"}
    end
  end

  describe "IntentBar" do
    test "renders an unavailable intent disabled with its reason" do
      html =
        render_component(&IntentBar.render/1,
          ui: nil,
          subject: %{id: 1, state: :closed},
          intents: [intent(available_when: [state: :open], unavailable_reason: "Closed")]
        )

      assert html =~ ~s(data-intent-reason="ship")
      assert html =~ ~s(data-tip="Closed")
      assert html =~ "disabled"
    end

    test "hides an intent declared unavailable: :hide" do
      html =
        render_component(&IntentBar.render/1,
          ui: nil,
          subject: %{id: 1, state: :closed},
          intents: [intent(available_when: [state: :open], unavailable: :hide)]
        )

      refute html =~ "Ship"
    end

    test "renders an available intent enabled without a reason" do
      html =
        render_component(&IntentBar.render/1,
          ui: nil,
          subject: %{id: 1, state: :open},
          intents: [intent(available_when: [state: :open])]
        )

      assert html =~ "Ship"
      refute html =~ "data-intent-reason"
      refute html =~ "disabled"
    end
  end
end
