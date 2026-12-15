defmodule AshSDUI.ScreenButtonsTest.Seeds do
  @moduledoc false
  alias AshSDUI.TestFixtures.Secure
  alias AshSDUI.TestFixtures.ShopDomain
  alias AshSDUI.TestFixtures.ShopOrder

  def admin, do: %Secure.Actor{id: "admin-1", company_id: "c1", role: :admin}
  def member, do: %Secure.Actor{id: "member-1", company_id: "c1", role: :member}

  def seed(ShopOrder, :ship) do
    ShopOrder |> seed(:pay) |> Ash.update!(%{}, action: :pay, domain: ShopDomain)
  end

  def seed(Secure.Note, _action),
    do: Ash.create!(Secure.Note, %{title: "Note"}, tenant: "c1", actor: admin())

  def seed(Secure.LayoutNode, _action),
    do:
      Ash.create!(Secure.LayoutNode, %{component_name: "X@v1"},
        action: :create,
        tenant: "c1",
        actor: admin()
      )

  def seed(resource, _action) do
    attrs =
      resource
      |> Ash.Resource.Info.public_attributes()
      |> Enum.filter(&(&1.type == Ash.Type.String and &1.writable?))
      |> Map.new(&{&1.name, "x"})

    Ash.create!(resource, attrs, domain: Ash.Resource.Info.domain(resource))
  end
end

defmodule AshSDUI.ScreenButtonsTest.SecureRouter do
  @moduledoc false
  use Phoenix.Router
  import AshSDUI.Routes

  scope "/secure" do
    ash_sdui_routes(AshSDUI.TestFixtures.Secure.Domain,
      except: [AshSDUI.TestFixtures.Secure.Comment]
    )
  end
end

defmodule AshSDUI.ScreenButtonsTest do
  # FR-DS-32: button tests are derived - a button found by data-action runs its action (Ash
  # telemetry), is not offered without the right, and stays disabled with a reason when the
  # application's rule makes it unavailable.
  use ExUnit.Case, async: false

  alias AshSDUI.ScreenButtonsTest.Seeds
  alias AshSDUI.ScreenTest
  alias AshSDUI.ScreenTest.Buttons
  alias AshSDUI.TestFixtures.ShopDomain
  alias AshSDUI.TestFixtures.ShopOrder
  alias AshSDUI.TestFixtures.ShopRouter

  setup do
    AshSDUI.TestHelper.reset_ets(Ash.Domain.Info.resources(ShopDomain))
    AshSDUI.TestHelper.reset_ets(Ash.Domain.Info.resources(AshSDUI.TestFixtures.Secure.Domain))
    :ok
  end

  test "cases are the buttons whose press runs an action; navigation is left out" do
    cases =
      for c <- Buttons.cases(ShopRouter), c.key == "shop_orders", do: {c.data_action, c.action}

    assert Enum.sort(cases) ==
             [{"sdui:destroy", :destroy}, {"sdui:pay", :pay}, {"sdui:ship", :ship}]
  end

  test "press runs the button's action; the telemetry oracle tells two updates apart" do
    order = Seeds.seed(ShopOrder, :pay)
    {live_view, socket} = ScreenTest.visit(ShopRouter, "/shop/shop_orders/#{order.id}")

    {pressed, called} =
      Buttons.actions_called([ShopDomain], fn ->
        Buttons.press(live_view, socket, "sdui:pay")
      end)

    assert {:ok, _socket} = pressed
    assert {ShopOrder, :pay} in called
    refute {ShopOrder, :ship} in called

    assert {:error, :absent} = Buttons.press(live_view, socket, "sdui:ship")
    assert {:error, :not_an_event} = Buttons.press(live_view, socket, "sdui:update")
  end

  test "a button made unavailable is found disabled with its reason and cannot be pressed" do
    order = Seeds.seed(ShopOrder, :pay)

    Buttons.with_unavailable(ShopOrder, :pay, "Closed period", fn ->
      {live_view, socket} = ScreenTest.visit(ShopRouter, "/shop/shop_orders/#{order.id}")

      assert %{disabled?: true, reason: "Closed period"} =
               Buttons.find(ScreenTest.render(live_view, socket), "sdui:pay")

      assert {:error, {:disabled, "Closed period"}} =
               Buttons.press(live_view, socket, "sdui:pay")
    end)

    assert Application.get_env(:ash_sdui, :availability) == nil
  end

  use AshSDUI.ScreenTest,
    router: AshSDUI.TestFixtures.ShopRouter,
    session: %{"actor" => %{id: 1}},
    buttons: [seed: {AshSDUI.ScreenButtonsTest.Seeds, :seed}]
end

defmodule AshSDUI.ScreenButtonsSecureTest do
  # FR-DS-32 on resources with policies: an actor without the right gets no button.
  use ExUnit.Case, async: false

  setup do
    AshSDUI.TestHelper.reset_ets(Ash.Domain.Info.resources(AshSDUI.TestFixtures.Secure.Domain))
    :ok
  end

  use AshSDUI.ScreenTest,
    router: AshSDUI.ScreenButtonsTest.SecureRouter,
    session: %{"actor" => AshSDUI.ScreenButtonsTest.Seeds.admin(), "tenant" => "c1"},
    buttons: [
      seed: {AshSDUI.ScreenButtonsTest.Seeds, :seed},
      denied_session: %{"actor" => AshSDUI.ScreenButtonsTest.Seeds.member(), "tenant" => "c1"}
    ]

  test "the denied tests are generated for resources with policies" do
    names = Enum.map(__MODULE__.__ex_unit__().tests, &to_string(&1.name))
    assert Enum.any?(names, &(&1 =~ "sdui:destroy is not offered without the right"))
  end
end
