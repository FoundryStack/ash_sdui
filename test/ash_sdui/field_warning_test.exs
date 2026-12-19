defmodule AshSDUI.FieldWarningTest do
  # FR-DS-45: `ui_field :code, warning: :code_warning` names an attribute or calculation whose
  # text, when present, shows beside the field on the card and in the edit form; a write the
  # resource accepted stays saved, the warning only informs.
  use ExUnit.Case, async: false

  alias AshSDUI.ScreenTest
  alias AshSDUI.TestFixtures.WarnedAccount, as: Account
  alias AshSDUI.TestFixtures.WarnedDomain

  defmodule Router do
    use Phoenix.Router
    import AshSDUI.Routes

    scope "/warn" do
      ash_sdui_routes(AshSDUI.TestFixtures.WarnedDomain)
    end
  end

  @text "The check digit does not match"

  setup do
    AshSDUI.TestHelper.reset_ets([Account])
    :ok
  end

  defp account(valid?),
    do: Ash.create!(Account, %{code: "40702", code_valid: valid?}, domain: WarnedDomain)

  defp html(path) do
    {live_view, socket} = ScreenTest.visit(Router, path)
    ScreenTest.render(live_view, socket)
  end

  test "the card and the edit form show the warning beside its field" do
    account = account(false)

    for path <- [
          "/warn/warned_accounts/#{account.id}",
          "/warn/warned_accounts/#{account.id}/edit"
        ] do
      html = html(path)
      assert html =~ ~r/data-warning="code"[^>]*>\s*#{@text}/, path
    end
  end

  test "a record without the warning shows none" do
    account = account(true)

    for path <- [
          "/warn/warned_accounts/#{account.id}",
          "/warn/warned_accounts/#{account.id}/edit"
        ] do
      refute html(path) =~ "data-warning", path
    end
  end
end
