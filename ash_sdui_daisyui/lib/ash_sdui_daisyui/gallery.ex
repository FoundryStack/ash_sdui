defmodule AshSDUIDaisyUI.Gallery do
  @moduledoc """
  Every catalog component rendered from its example through its SDUI module,
  grouped by daisyUI category. A Storybook page story renders this:

      defmodule MyAppWeb.Storybook.DaisyUI do
        use PhoenixStorybook.Story, :page
        def render(assigns), do: AshSDUIDaisyUI.Gallery.render(assigns)
      end

  The page is derived from `AshSDUIDaisyUI.Catalog`, so a new catalog row
  appears here with no story to write.
  """

  use Phoenix.Component

  alias AshSDUIDaisyUI.Catalog

  def render(assigns) do
    assigns =
      assigns
      |> Map.put_new(:__changed__, nil)
      |> assign(:categories, Catalog.by_category())

    ~H"""
    <div class="space-y-10" data-testid="daisyui-gallery">
      <section :for={{category, entries} <- @categories} class="space-y-4">
        <h2 class="text-xl font-semibold">{category_label(category)}</h2>
        <div class="grid gap-4 md:grid-cols-2 xl:grid-cols-3">
          <article
            :for={entry <- entries}
            id={"daisyui-#{entry.name}"}
            class="card card-border bg-base-100"
          >
            <div class="card-body gap-3">
              <h3 class="card-title text-base">{entry.component_name}</h3>
              <p class="text-xs opacity-60">{Catalog.describe(entry)}</p>
              <div class="rounded-box bg-base-200 p-4 overflow-auto">
                {entry.sdui_module.render(Map.put(entry.example, :__changed__, nil))}
              </div>
            </div>
          </article>
        </div>
      </section>
    </div>
    """
  end

  defp category_label(category) do
    category |> Atom.to_string() |> String.replace("_", " ") |> String.capitalize()
  end
end
