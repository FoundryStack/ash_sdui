defmodule AshSDUIDaisyUI.Components do
  @moduledoc """
  Every daisyUI 5 component as a Phoenix function component, derived from
  `AshSDUIDaisyUI.Catalog`.

      alias AshSDUIDaisyUI.Components, as: DaisyUI

      <DaisyUI.button color="primary" phx-click="save">Save</DaisyUI.button>
      <DaisyUI.card title="Revenue" style="border">
        <DaisyUI.stat items={@metrics} />
        <:actions><DaisyUI.button style="ghost">Details</DaisyUI.button></:actions>
      </DaisyUI.card>

  Modifier props (`color`, `size`, `style`, ...) take the value daisyUI names
  in the class: `color="primary"` selects `btn-primary`. `class` adds
  utility classes. HTML, `phx-*`, `data-*`, and `aria-*` attributes pass
  through.
  """

  alias AshSDUIDaisyUI.Catalog

  for entry <- Catalog.entries() do
    modifiers =
      case Catalog.describe(entry) do
        "" -> "none"
        text -> text
      end

    @doc """
    daisyUI `#{entry.class}` (#{entry.category}). Renders through
    `#{inspect(entry.module)}.#{entry.name}/1`; SDUI name `#{entry.component_name}`.

    Modifiers: #{modifiers}.
    """
    def unquote(entry.name)(assigns), do: unquote(entry.module).unquote(entry.name)(assigns)
  end
end
