defmodule AshSDUI.Components.IntentBarDataActionTest do
  use ExUnit.Case, async: true
  import Phoenix.LiveViewTest

  alias AshSDUI.Components.IntentBar
  alias AshSDUI.Intent

  defmodule PrefixedUI do
    use AshSDUI.Resource.Standalone

    sdui do
      for_resource(AshSDUI.TestFixtures.Secure.Note)
      action_prefix("notes")

      ui_intent(:open, label: "Open", target: {:navigate, "/notes/:id"})
      ui_intent(:export, label: "Export", target: {:event, "export"})
      ui_intent(:archive, label: "Archive", target: {:ash_action, :archive})
    end
  end

  test "every control carries <prefix>.<intent> from the UI module's action_prefix" do
    html = render_component(&IntentBar.render/1, ui: PrefixedUI, subject: %{id: "n1"})

    assert html =~ ~s(data-action="notes.open")
    assert html =~ ~s(data-action="notes.export")
    assert html =~ ~s(data-action="notes.archive")
    assert Intent.data_action(:archive, PrefixedUI) == "notes.archive"
  end

  test "without a prefix the attribute is sdui:<intent>" do
    html =
      render_component(&IntentBar.render/1,
        ui: nil,
        intents: [%{name: :ship, label: "Ship", target: {:event, "ship"}}]
      )

    assert html =~ ~s(data-action="sdui:ship")
    assert Intent.data_action(:ship, nil) == "sdui:ship"
    assert Intent.data_action(%{name: :ship}, AshSDUI.TestFixtures.Ticket) == "sdui:ship"
  end
end
