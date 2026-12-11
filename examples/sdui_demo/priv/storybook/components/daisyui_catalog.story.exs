defmodule SduiDemoWeb.Storybook.Components.DaisyuiCatalog do
  use PhoenixStorybook.Story, :page

  def doc,
    do: "Every daisyUI 5 component from ash_sdui_daisyui, rendered through its SDUI node."

  def render(assigns), do: AshSDUIDaisyUI.Gallery.render(assigns)
end
