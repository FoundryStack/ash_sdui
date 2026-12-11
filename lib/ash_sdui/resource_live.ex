defmodule AshSDUI.ResourceLive do
  @moduledoc """
  The generic LiveView behind `AshSDUI.Routes.ash_sdui_routes/2`.

  One module serves index, show, new, and edit for every resource of a route
  config. The resource comes from the `:ash_sdui_resource` path segment and the
  mode from the route's live action. Derived intents navigate inside the same
  route scope, and saves return to the record's show screen.

  `ash_sdui_routes/2` defines one module per call with
  `use AshSDUI.ResourceLive, config: ...`. You don't use this module directly.
  For hooks or a bespoke screen, mount your own `AshSDUI.LiveResource` with the
  router's `live:` option.
  """

  defmodule NotFoundError do
    @moduledoc "Raised when a derived screen route names a resource it does not serve."
    defexception [:slug, plug_status: 404]

    @impl true
    def message(%{slug: slug}), do: "no AshSDUI screen for #{inspect(slug)}"
  end

  alias AshSDUI.LiveResource.Runtime
  alias AshSDUI.Routes

  defmacro __using__(opts) do
    config = Keyword.fetch!(opts, :config)

    quote do
      use AshSDUI.LiveResource, ui: nil, view: :index

      @ash_sdui_routes unquote(config)

      @doc false
      def __ash_sdui_routes__, do: @ash_sdui_routes

      @impl true
      def mount(params, session, socket) do
        AshSDUI.ResourceLive.mount(__MODULE__, @ash_sdui_routes, params, session, socket)
      end
    end
  end

  @doc false
  def mount(owner, config, params, session, socket) do
    slug = params["ash_sdui_resource"]

    resource =
      case Routes.resolve(config, slug) do
        {:ok, resource} -> resource
        :error -> raise NotFoundError, slug: slug
      end

    mode = Map.get(socket.assigns, :live_action) || :index
    ui = Map.get(config.ui, resource, resource)
    base = Routes.join(config.base, Routes.slug(resource))

    opts =
      [
        ui: ui,
        view: mode,
        domain: Ash.Resource.Info.domain(resource),
        base_path: base,
        return_to: Routes.screen_path(base, :show)
      ]
      |> Keyword.merge(config.opts)

    Runtime.mount(owner, ui, mode, opts, params, session, socket)
  end
end
