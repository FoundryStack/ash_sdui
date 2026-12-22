defmodule AshSDUI.NestedHeldOptionTest do
  # FR-DS-56: a select in a nested row keeps the value the saved row holds when it is not
  # offered, and only that row shows it (RESHER change 152, design row 27).
  use ExUnit.Case, async: false

  import Phoenix.LiveViewTest

  alias AshSDUI.LiveResource.Runtime
  alias AshSDUI.TestFixtures.{Bill, BillLine, BillPart}

  setup do
    for resource <- [BillPart, BillLine, Bill], do: AshSDUI.TestHelper.stop_ets(resource)
    on_exit(fn -> Application.delete_env(:ash_sdui, :option_limit) end)
    :ok
  end

  defp part(name, attrs \\ %{}), do: Ash.create!(BillPart, Map.put(attrs, :name, name))

  defp bill(lines),
    do: Bill |> Ash.create!(%{title: "Table"}) |> Ash.update!(%{lines: lines})

  defp open(live, bill) do
    socket = %Phoenix.LiveView.Socket{assigns: %{__changed__: %{}, flash: %{}}}
    {:ok, socket} = live.mount(%{"id" => bill.id}, %{}, socket)
    {:noreply, socket} = live.handle_params(%{"id" => bill.id}, "/bills/#{bill.id}", socket)
    socket
  end

  # The option labels each row's select offers, in row order, and the chosen value.
  defp selects(live, bill) do
    socket = open(live, bill)
    [nested] = socket.assigns.ash_sdui_view.nested_forms

    html =
      render_component(&AshSDUI.Components.NestedForm.render/1, %{
        form: socket.assigns.form,
        nested_form: nested,
        context: socket.assigns.ash_sdui_context,
        line_items_state: %{}
      })

    ~r/<select[^>]*name="bill\[lines\]\[\d+\]\[part_id\]"[^>]*>(.*?)<\/select>/s
    |> Regex.scan(html, capture: :all_but_first)
    |> Enum.map(fn [body] ->
      {for(
         [_, label] <- Regex.scan(~r/<option[^>]*value="[^"]+"[^>]*>([^<]+)</, body),
         do: label
       ), Enum.at(List.wrap(Regex.run(~r/<option[^>]*selected[^>]*value="([^"]+)"/, body)), 1)}
    end)
  end

  for name <- [Cards, Table] do
    @live Module.concat(["AshSDUI.TestFixtures.Bill#{inspect(name)}Live"])

    test "#{inspect(name)}: a value the filter hides stays in the row that holds it, and in no other" do
      leg = part("Leg")
      old = part("Old top")
      bill = bill([%{note: "a", part_id: old.id}, %{note: "b", part_id: leg.id}])
      Ash.update!(old, %{retired: true})

      assert selects(@live, bill) == [{["Leg", "Old top"], old.id}, {["Leg"], leg.id}]
    end

    test "#{inspect(name)}: a value past the option limit stays in its row" do
      ann = part("Ann")
      zed = part("Zed")
      bill = bill([%{note: "a", part_id: ann.id}, %{note: "b", part_id: zed.id}])
      Application.put_env(:ash_sdui, :option_limit, 1)

      assert selects(@live, bill) == [{["Ann"], ann.id}, {["Ann", "Zed"], zed.id}]
    end
  end

  test "a refreshed record binding rebuilds the form from the new record, not the kept one" do
    live = AshSDUI.TestFixtures.BillTableLive
    bill = bill([%{note: "a", part_id: part("Leg").id}])
    socket = open(live, bill)
    renamed = Ash.update!(bill, %{title: "Desk"})

    socket =
      Runtime.update_binding_runtime(socket, primary_binding(socket), renamed)

    assert AshPhoenix.Form.value(socket.assigns.form.source, :title) == "Desk"
  end

  defp primary_binding(socket) do
    view = socket.assigns.ash_sdui_view
    name = AshSDUI.Runtime.BindingSet.primary_record_name(view)
    Enum.find(view.bindings, &(&1.name == name))
  end
end
