defmodule AshSDUIDaisyUI.FacetTest do
  use ExUnit.Case, async: true
  alias AshSDUIDaisyUI.Components.Facet

  defp html(rendered), do: rendered |> Phoenix.HTML.Safe.to_iodata() |> IO.iodata_to_binary()

  test "active and zero-count choices are real keyboard buttons" do
    out =
      html(
        Facet.choices(%{
          field: :stage,
          label: "Status",
          selected: ["open"],
          counts: %{"open" => 2},
          options: [{"open", "Open"}, {"done", "<Done>"}]
        })
      )

    assert out =~ ~s(aria-pressed="true")
    assert out =~ ~s(aria-pressed="false")
    assert out =~ ~s(phx-value-choice="done")
    assert out =~ "&lt;Done&gt;<b>0</b>"
  end

  test "a single value can be cleared" do
    out =
      html(
        Facet.select(%{
          name: "state",
          label: "Status",
          empty: "Any",
          value: "ok",
          options: [{"ok", "OK"}]
        })
      )

    assert out =~ ~s(<option value="">Any</option>)
    assert out =~ ~s(value="ok" selected)
  end

  test "the semantic bar sends context to rules and omits hidden intents" do
    out =
      html(
        AshSDUIDaisyUI.Semantic.IntentBar.render(%{
          context: %{tenant: "demo"},
          intents: [
            %{
              name: :save,
              label: "Save",
              target: {:event, "save"},
              unavailable: :hide,
              available_when: fn _, ctx -> ctx != %{tenant: "demo"} end
            }
          ]
        })
      )

    refute out =~ "Save"
  end
end
