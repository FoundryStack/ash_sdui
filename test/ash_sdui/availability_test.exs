defmodule AshSDUI.AvailabilityTest do
  use ExUnit.Case, async: false
  import Phoenix.LiveViewTest

  alias AshSDUI.Components.IntentBar
  alias AshSDUI.Grid
  alias AshSDUI.Intent
  alias AshSDUI.TestFixtures.Secure.{Actor, Note}

  @admin %Actor{id: "admin-1", company_id: "c1", role: :admin}
  @member %Actor{id: "member-1", company_id: "c1", role: :member}
  @denied "You are not allowed to do that."

  setup do
    AshSDUI.TestHelper.stop_ets(Note)
    note = Ash.create!(Note, %{title: "Draft"}, actor: @admin, tenant: "c1")
    {:ok, note: note}
  end

  defp archive_intent(attrs \\ []) do
    Map.merge(
      %{name: :archive, label: "Archive", target: {:ash_action, :archive}},
      Map.new(attrs)
    )
  end

  defp context(actor), do: %{actor: actor, tenant: "c1"}

  test "an action intent the actor's policies forbid is disabled with the reason", %{note: note} do
    assert %{enabled?: false, reason: @denied} =
             Intent.presentation(archive_intent(), note, %{context: context(@member)})

    assert %{enabled?: true, reason: nil} =
             Intent.presentation(archive_intent(), note, %{context: context(@admin)})
  end

  test "a record-state rule is checked before the policy", %{note: note} do
    intent = archive_intent(available_when: [archived: true], unavailable_reason: "Active")

    assert %{enabled?: false, reason: "Active"} =
             Intent.presentation(intent, note, %{context: context(@member)})
  end

  test "intents and grid actions render the same disabled control", %{note: note} do
    html =
      render_component(&IntentBar.render/1,
        ui: nil,
        subject: note,
        context: context(@member),
        intents: [archive_intent()]
      )

    assert html =~ ~s(data-tip="#{@denied}")
    assert html =~ ~s(data-disabled-reason="#{@denied}")

    env = %{context: context(@member), subject: nil, params: %{}}

    assert Grid.permission(%{action: {Note, :archive}}, env, note) == {:disabled, @denied}

    assert Grid.permission(%{action: {Note, :archive}}, %{env | context: context(@admin)}, note) ==
             :ok
  end
end
