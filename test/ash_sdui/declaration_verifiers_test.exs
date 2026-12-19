defmodule AshSDUI.DeclarationVerifiersTest do
  # FR-DS-30: a declaration names real fields, and every action button it declares has a
  # policy that may apply to it.
  use ExUnit.Case, async: false

  import ExUnit.CaptureIO

  alias AshSDUI.Policies

  defp compile(code) do
    capture_io(:stderr, fn ->
      Code.compile_string(code, "verifiers_fixture.ex")
    end)
  end

  defp unique, do: "V#{System.unique_integer([:positive])}"

  defp resource(name, body, opts \\ "") do
    """
    defmodule AshSDUI.VerifiersFixture.#{name} do
      use Ash.Resource, domain: nil, data_layer: Ash.DataLayer.Ets,
        extensions: [AshSDUI.Resource]#{opts}

      attributes do
        uuid_primary_key(:id)
        attribute(:title, :string, public?: true)
      end

      actions do
        defaults([:read, :destroy, create: [:title]])

        update :archive do
          argument(:reason, :string)
        end
      end

      #{body}
    end
    """
  end

  describe "field names" do
    test "a misspelt ui_field fails with the resource's name" do
      name = unique()
      stderr = compile(resource(name, "sdui do\n ui_field(:titel)\n end"))

      assert stderr =~ "ui_field :titel is not an attribute, calculation, aggregate"
      assert stderr =~ "AshSDUI.VerifiersFixture.#{name}"
    end

    # FR-DS-45
    test "a ui_field warning naming no field fails" do
      stderr =
        compile(resource(unique(), "sdui do\n ui_field(:title, warning: :titel_warning)\n end"))

      assert stderr =~ "ui_field :title warning: names unknown field :titel_warning"
    end

    test "attributes and action arguments pass" do
      stderr =
        compile(resource(unique(), "sdui do\n ui_field(:title)\n ui_field(:reason)\n end"))

      refute stderr =~ "ui_field"
    end

    test "a standalone UI module is checked against its for_resource" do
      name = unique()
      compile(resource(name, ""))

      stderr =
        compile("""
        defmodule AshSDUI.VerifiersFixture.#{name}UI do
          use AshSDUI.Resource.Standalone

          sdui do
            for_resource(AshSDUI.VerifiersFixture.#{name})
            ui_field(:title)
            ui_field(:subtitle)
          end
        end
        """)

      assert stderr =~ "ui_field :subtitle is not an attribute"
      refute stderr =~ "ui_field :title "
    end
  end

  describe "intent policies" do
    @policies """
      policies do
        bypass actor_attribute_equals(:role, :root) do
          authorize_if(always())
        end

        policy action_type([:read, :create]) do
          authorize_if(actor_present())
        end
      end
    """

    test "an action intent no policy may apply to fails; a bypass does not count" do
      stderr =
        compile(
          resource(
            unique(),
            @policies <> "\nsdui do\n ui_intent(:archive, target: {:ash_action, :archive})\n end",
            ",\n authorizers: [Ash.Policy.Authorizer]"
          )
        )

      assert stderr =~ "action :archive has no policy that may apply to it"
    end

    test "an action intent covered by a policy passes" do
      stderr =
        compile(
          resource(
            unique(),
            @policies <> "\nsdui do\n ui_intent(:create, target: {:ash_action, :create})\n end",
            ",\n authorizers: [Ash.Policy.Authorizer]"
          )
        )

      refute stderr =~ "policy"
    end

    test "without an authorizer only require_policies makes it an error" do
      body = "sdui do\n ui_intent(:archive, target: {:ash_action, :archive})\n end"

      refute compile(resource(unique(), body)) =~ "runs without policies"

      Application.put_env(:ash_sdui, :require_policies, true)
      on_exit(fn -> Application.delete_env(:ash_sdui, :require_policies) end)

      assert compile(resource(unique(), body)) =~ "action :archive runs without policies"
    end

    test "covering/2 reads conditions and leaves bypasses out" do
      resource = AshSDUI.TestFixtures.Secure.Note

      assert [_ | _] = Policies.covering(resource, :archive)
      assert Policies.problem(resource, :archive) == nil
      assert Policies.covering(AshSDUI.TestFixtures.ShopOrder, :create) == []
    end
  end
end
