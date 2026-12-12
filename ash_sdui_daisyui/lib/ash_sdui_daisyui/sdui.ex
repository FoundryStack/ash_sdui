defmodule AshSDUIDaisyUI.SDUI do
  @moduledoc """
  One SDUI component module per catalog entry, so any layout node can name a
  daisyUI component:

      AshSDUI.Layout.Builder.node("DaisyUI.Alert@v1", static_props: %{color: "warning", text: "Heads up"})

  Each module (`AshSDUIDaisyUI.SDUI.Alert`, ...) is generated from
  `AshSDUIDaisyUI.Catalog` and found by `AshSDUI.Registry` discovery. Node
  `static_props` become component props; child nodes render into the
  component's body (default region) or into the part named by their region
  (`title`, `actions`, `start`, `end`, ...).
  """

  alias AshSDUIDaisyUI.Catalog

  for entry <- Catalog.entries() do
    Module.create(
      entry.sdui_module,
      quote do
        @moduledoc unquote("SDUI node `#{entry.component_name}`: daisyUI `#{entry.class}`.")

        def __ash_sdui_component_name__, do: unquote(entry.component_name)
        def __ash_sdui_fragment__, do: ""
        def __ash_sdui_subject_types__, do: []

        @doc false
        def __daisyui_entry__, do: unquote(entry.name)

        def render(assigns), do: unquote(entry.module).unquote(entry.name)(assigns)
      end,
      Macro.Env.location(__ENV__)
    )
  end

  @doc "The generated SDUI modules, in catalog order."
  def modules, do: Enum.map(Catalog.entries(), & &1.sdui_module)
end
