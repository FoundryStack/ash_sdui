defmodule AshSDUIDaisyUI.SemanticTest do
  use ExUnit.Case, async: true

  alias AshSDUIDaisyUI.Semantic

  defmodule Article do
    defstruct [:id, :title, :status]
  end

  defp html(rendered), do: rendered |> Phoenix.HTML.Safe.to_iodata() |> IO.iodata_to_binary()

  test "kit renderers own the core semantic node names" do
    for module <- Semantic.modules() do
      name = module.__ash_sdui_component_name__()
      assert {:ok, %{module: ^module}} = AshSDUI.Registry.lookup(name)
    end
  end

  test "core names keep their spelling" do
    names = Enum.map(Semantic.modules(), & &1.__ash_sdui_component_name__())

    assert Enum.sort(names) ==
             Enum.sort(~w(AshSDUI.ActivityFeed@v1 AshSDUI.EmptyState@v1 AshSDUI.IntentBar@v1
                          AshSDUI.MetricGrid@v1 AshSDUI.RecordDetail@v1 AshSDUI.RecordForm@v1
                          AshSDUI.RecordList@v1 AshSDUI.StatusBadge@v1))
  end

  test "a layout node naming a core semantic node renders through the kit" do
    tree =
      "AshSDUI.StatusBadge@v1"
      |> AshSDUI.Layout.Builder.node(static_props: %{status: "approved"})
      |> AshSDUI.Layout.Builder.to_tree()

    output = html(AshSDUI.Components.SDUIRoot.render(%{tree: tree, __changed__: nil}))

    assert output =~ "badge-success"
    assert output =~ "tracking-widest"
    assert output =~ "approved"
  end

  test "status badge reads status the core way" do
    output = html(Semantic.StatusBadge.render(%{state_slice: %{state: "failed"}}))
    assert output =~ "badge-error"
    assert output =~ "failed"
  end

  test "metric grid renders daisyUI stats" do
    output =
      html(
        Semantic.MetricGrid.render(%{metrics: [%{label: "Posts", value: 12, hint: "this week"}]})
      )

    assert output =~ ~s(class="stat")
    assert output =~ "Posts"
    assert output =~ "12"
    assert output =~ "this week"
  end

  test "record detail renders fields in a card" do
    output =
      html(
        Semantic.RecordDetail.render(%{
          subject: %Article{id: "1", title: "Hello", status: "draft"},
          fields: [
            %{name: :title, label: "Title"},
            %{name: :status, label: "Status", badge?: true}
          ]
        })
      )

    assert output =~ "card-body"
    assert output =~ "Hello"
    assert output =~ "badge"
  end

  test "record list renders a table with row intents" do
    intents = [
      %{
        name: :update,
        label: "Edit",
        style: :secondary,
        target: {:navigate, "/articles/:id/edit"},
        placement: :row
      }
    ]

    output =
      html(
        Semantic.RecordList.render(%{
          records: [%Article{id: "1", title: "Hello"}],
          fields: [%{name: :title, label: "Title"}],
          intents: intents,
          ui: Article
        })
      )

    assert output =~ ~s(<table class="table")
    assert output =~ "Hello"
    assert output =~ "/articles/1/edit"
    assert output =~ "btn-ghost"
  end

  test "a tree list draws children under the parent with an indent and a toggle" do
    query =
      %{}
      |> AshSDUI.Query.from_params(%{name: :default})
      |> AshSDUI.Query.put_tree(parent: :parent_id)
      |> Map.put(:expanded, ["1"])

    output =
      html(
        Semantic.RecordList.render(%{
          records: [
            %{id: "2", title: "Child", parent_id: "1"},
            %{id: "1", title: "Root", parent_id: nil}
          ],
          fields: [%{name: :title, label: "Title"}],
          state: %AshSDUI.View.State{query: query}
        })
      )

    assert output =~ ~r/data-depth="0".*Root.*data-depth="1".*Child/s
    assert output =~ ~s(aria-expanded="true")
    assert output =~ "padding-left: 1.25rem"
  end

  # FR-DS-44
  test "a reorderable list draws move controls on movable rows only" do
    output =
      html(
        Semantic.RecordList.render(%{
          records: [
            %{id: "1", title: "A"},
            %{id: "2", title: "B"},
            %{id: "9", title: "Z", final: true}
          ],
          fields: [%{name: :title, label: "Title"}],
          view: %AshSDUI.View{assigns: %{reorder: %{action: :reorder, fixed: :final}}}
        })
      )

    assert [_, _] = Regex.scan(~r/data-action="reorder.up"/, output)
    assert output =~ ~s(data-fixed="9")
    refute output =~ ~s(phx-value-id="9")
  end

  # FR-DS-50
  test "a list with lines draws each record on one table row per line" do
    output =
      html(
        Semantic.RecordList.render(%{
          records: [%{id: "1", date: "Mon", debit: "D1", amount: 5, credit: "C1"}],
          fields: [
            %{name: :date, label: "Date"},
            %{name: :debit, label: "Debit"},
            %{name: :amount, label: "Sum"},
            %{name: :credit, label: "Credit"}
          ],
          view: %AshSDUI.View{assigns: %{lines: [[:date, :debit, :amount], [:credit]]}}
        })
      )

    assert [_] = Regex.scan(~r/<tr[^>]*data-line="2"/, output)
    assert output =~ ~r/<th[^>]*colspan="3"[^>]*>\s*Credit/
    assert output =~ ~r/<td[^>]*colspan="3"[^>]*>\s*<span>C1/
  end

  test "a list with archived rows shown mutes them and draws the toggle pressed" do
    query =
      AshSDUI.Query.from_params(%{"archived" => "true"}, %{
        name: :default,
        archived: [read_action: :read_with_archived]
      })

    output =
      html(
        Semantic.RecordList.render(%{
          records: [
            %{id: "1", title: "Kept"},
            %{id: "2", title: "Gone", archived_at: ~U[2026-12-01 00:00:00Z]}
          ],
          fields: [%{name: :title, label: "Title"}],
          state: %AshSDUI.View.State{query: query}
        })
      )

    assert output =~ ~r/data-archived="true"[^>]*>.*Gone/s
    refute output =~ ~r/data-archived="true"[^>]*>.*Kept/s

    assert output =~
             ~r/data-action="archived.toggle"[^>]*aria-pressed="true"|aria-pressed="true"[^>]*data-action="archived.toggle"/
  end

  test "an empty record list renders the kit empty state" do
    output =
      html(
        Semantic.RecordList.render(%{
          records: [],
          fields: [%{name: :title, label: "Title"}],
          empty_title: "Nothing yet"
        })
      )

    assert output =~ "hero-content"
    assert output =~ "Nothing yet"
  end

  test "intent bar renders event intents as daisyUI buttons" do
    output =
      html(
        Semantic.IntentBar.render(%{
          ui: Article,
          intents: [
            %{name: :publish, label: "Publish", style: :primary, target: {:event, "publish"}}
          ],
          subject: %Article{id: "7"}
        })
      )

    assert output =~ "btn btn-primary btn-sm"
    assert output =~ ~s(phx-click="publish")
    assert output =~ ~s(phx-value-id="7")
  end

  test "intent bar controls carry data-action and the disabled reason, links too" do
    output =
      html(
        Semantic.IntentBar.render(%{
          ui: Article,
          intents: [
            %{name: :publish, label: "Publish", target: {:event, "publish"}},
            %{name: :open, label: "Open", target: {:patch, "/articles/7"}}
          ],
          subject: %Article{id: "7"}
        })
      )

    assert output =~ ~r/<button[^>]*data-action="sdui:publish"/
    assert output =~ ~r/<a[^>]*data-action="sdui:open"/
    assert output =~ ~r/<a[^>]*aria-disabled="false"/
  end

  test "validated values reach the browser when only the form changed" do
    alias Phoenix.LiveView.{Diff, Socket}
    socket = %Socket{assigns: %{__changed__: %{}}, private: %{live_temp: %{}}}

    assigns = %{
      form: Phoenix.Component.to_form(%{"title" => ""}),
      ui: Article,
      action: :create,
      fields: [%{name: :title, label: "Title", required: true}]
    }

    {_, prints, components} =
      Diff.render(
        socket,
        Semantic.RecordForm.render(assigns),
        Diff.new_fingerprints(),
        Diff.new_components()
      )

    updated =
      assigns
      |> Map.put(:__changed__, %{form: assigns.form})
      |> Map.put(:form, Phoenix.Component.to_form(%{"title" => "Recovered"}))

    {patch, _, _} = Diff.render(socket, Semantic.RecordForm.render(updated), prints, components)
    assert Phoenix.json_library().encode!(patch) =~ "Recovered"
  end

  defmodule CustomField do
    use Phoenix.Component

    def render(assigns) do
      ~H"""
      <input name={@input.name} class={@class} value={@value} />
      """
    end
  end

  test "custom fields receive the resolved input and host classes just like the core renderer" do
    form = Phoenix.Component.to_form(%{"title" => "Hi"}, as: :post)

    output =
      html(
        Semantic.FieldInput.render(%{
          form: form,
          field: %{name: :title, field_component: CustomField},
          class: "wide"
        })
      )

    assert output =~ ~s(name="post[title]")
    assert output =~ ~s(class="wide")
    assert output =~ ~s(value="Hi")
  end

  test "record form renders fieldsets and widget inputs" do
    form = Phoenix.Component.to_form(%{"title" => "Hi", "body" => "Long", "kind" => "b"})

    output =
      html(
        Semantic.RecordForm.render(%{
          id: "host-form",
          form: form,
          ui: Article,
          action: :create,
          fields: [
            %{name: :title, label: "Title", required: true},
            %{name: :body, label: "Body", required: false, widget: :textarea},
            %{
              name: :kind,
              label: "Kind",
              required: false,
              widget: :select,
              options: [{"A", "a"}, {"B", "b"}]
            }
          ]
        })
      )

    assert output =~ ~r/<form[^>]*id="host-form"/
    assert output =~ ~s(class="fieldset")
    assert output =~ "Title *"
    assert output =~ ~s(name="title")
    assert output =~ ~s(value="Hi")
    assert output =~ ~r/<textarea[^>]*class="textarea/
    assert output =~ ~r/<option[^>]*selected[^>]*value="b"|<option[^>]*value="b"[^>]*selected/
  end
end
