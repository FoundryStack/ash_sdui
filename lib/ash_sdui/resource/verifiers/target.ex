defmodule AshSDUI.Resource.Verifiers.Target do
  @moduledoc false
  # The resource a `sdui` section describes: `for_resource` of a standalone UI module, or the
  # DSL state of the Ash resource being compiled (extension mode). `nil` when neither is an
  # Ash resource.

  @spec resource(map) :: module | map | nil
  def resource(dsl_state) do
    case Spark.Dsl.Extension.get_opt(dsl_state, [:sdui], :for_resource, nil) do
      nil ->
        extensions = Spark.Dsl.Verifier.get_persisted(dsl_state, :extensions) || []
        if Ash.Resource.Dsl in extensions, do: dsl_state

      for_resource ->
        if match?({:module, _}, Code.ensure_compiled(for_resource)) and
             Ash.Resource.Info.resource?(for_resource),
           do: for_resource
    end
  end

  @spec name(module | map) :: module
  def name(%{} = dsl_state), do: Spark.Dsl.Verifier.get_persisted(dsl_state, :module)
  def name(resource), do: resource
end
