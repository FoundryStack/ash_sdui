defmodule AshSDUI.FormNameOptionTest do
  @moduledoc """
  `form_name` lets a host keep an existing form param key when adopting the
  runtime on a screen that already has one, instead of being forced onto the
  name derived from the resource module.
  """
  use ExUnit.Case, async: true

  alias AshSDUI.LiveResource.Runtime

  defmodule AutomationRule do
  end

  test "derives the form name from the resource module by default" do
    assert Runtime.form_name(AutomationRule) == "automation_rule"
    assert Runtime.form_name(AutomationRule, []) == "automation_rule"
  end

  test "an explicit form_name overrides the derived one" do
    assert Runtime.form_name(AutomationRule, form_name: "rule") == "rule"
  end

  test "unrelated opts do not affect the derived name" do
    assert Runtime.form_name(AutomationRule, domain: SomeDomain) == "automation_rule"
  end
end
