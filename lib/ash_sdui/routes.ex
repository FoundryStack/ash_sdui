defmodule AshSDUI.Routes do
  @moduledoc """
  Route conventions and the `ash_sdui_routes/2` router macro for derived screens.

      defmodule MyAppWeb.Router do
        use Phoenix.Router
        import Phoenix.LiveView.Router
        import AshSDUI.Routes

        scope "/admin" do
          pipe_through :browser

          ash_sdui_routes MyApp.Blog,
            except: [MyApp.Blog.AuditLog],
            ui: %{MyApp.Blog.Post => MyApp.UI.PostUI},
            live: [{MyApp.Blog.Post, :index, MyAppWeb.PostsBoardLive}]
        end
      end

  Every resource of the domain (or of a resource list) gets:

  | Path | Mode |
  | --- | --- |
  | `/<slug>` | `:index` |
  | `/<slug>/new` | `:new` |
  | `/<slug>/:id` | `:show` |
  | `/<slug>/:id/edit` | `:edit` |

  The slug is the pluralized, underscored last segment of the resource module
  (`MyApp.Blog.BlogPost` -> `blog_posts`).

  Options:

    * `:except` - resources that get no screens
    * `:ui` - map of resource to UI module whose declared metadata overrides
      the derived declaration
    * `:live` - `{resource, mode, live_view}` tuples for unique screens; they
      are mounted before the generic routes
    * anything else (`:domain`, `:pubsub_server`, ...) is passed through as
      `AshSDUI.LiveResource` options

  The routes are four catch-alls per call, resolved against the domain when a
  screen mounts, so the router takes no compile-time dependency on resources.
  Put the call last in its scope, or in a scope of its own.
  """

  alias AshSDUI.Declaration.Derive

  @doc "Returns the route slug of a resource: `MyApp.Blog.BlogPost` -> `\"blog_posts\"`."
  @spec slug(module) :: String.t()
  def slug(resource) do
    resource |> Module.split() |> List.last() |> Macro.underscore() |> Derive.pluralize()
  end

  @doc "Returns the default base path of a resource's screens: `\"/blog_posts\"`."
  @spec base_path(module) :: String.t()
  def base_path(resource), do: "/" <> slug(resource)

  @doc "Returns the path pattern of a screen mode under `base`."
  @spec screen_path(String.t(), atom) :: String.t()
  def screen_path(base, :index), do: base
  def screen_path(base, :new), do: base <> "/new"
  def screen_path(base, :show), do: base <> "/:id"
  def screen_path(base, :edit), do: base <> "/:id/edit"

  @doc false
  def join(scope, slug), do: String.trim_trailing(scope, "/") <> "/" <> slug

  @doc "Returns the resources a route config serves, without the excluded ones."
  @spec served_resources(map) :: [module]
  def served_resources(%{sources: sources, except: except}) do
    sources
    |> Enum.flat_map(fn source ->
      if domain?(source), do: Ash.Domain.Info.resources(source), else: [source]
    end)
    |> Enum.reject(&(&1 in except))
    |> Enum.uniq()
  end

  @doc "Finds the served resource whose slug is `slug`."
  @spec resolve(map, String.t() | nil) :: {:ok, module} | :error
  def resolve(config, slug) when is_binary(slug) do
    case Enum.find(served_resources(config), &(slug(&1) == slug)) do
      nil -> :error
      resource -> {:ok, resource}
    end
  end

  def resolve(_config, _slug), do: :error

  @doc """
  Mounts index/show/new/edit screens for every resource of a domain or list.

  See the module documentation for options.
  """
  defmacro ash_sdui_routes(sources, opts \\ []) do
    sources = expand_aliases(sources, __CALLER__)
    opts = expand_aliases(opts, __CALLER__)

    quote bind_quoted: [sources: sources, opts: opts] do
      require Phoenix.LiveView.Router

      {screens, opts} = Keyword.pop(opts, :live, [])
      {except, opts} = Keyword.pop(opts, :except, [])
      {ui, opts} = Keyword.pop(opts, :ui, %{})
      base = Phoenix.Router.scoped_path(__MODULE__, "")

      config = %{
        sources: List.wrap(sources),
        except: List.wrap(except),
        ui: Map.new(ui),
        base: base,
        opts: opts
      }

      {relative, helper} = AshSDUI.Routes.__live_module__(config)
      AshSDUI.Routes.__define_live__(Phoenix.Router.scoped_alias(__MODULE__, relative), config)

      for {resource, mode, live_view} <- screens do
        Phoenix.LiveView.Router.live(
          AshSDUI.Routes.screen_path("/" <> AshSDUI.Routes.slug(resource), mode),
          live_view,
          mode
        )
      end

      Phoenix.LiveView.Router.live("/:ash_sdui_resource", relative, :index, as: helper)
      Phoenix.LiveView.Router.live("/:ash_sdui_resource/new", relative, :new, as: helper)
      Phoenix.LiveView.Router.live("/:ash_sdui_resource/:id", relative, :show, as: helper)
      Phoenix.LiveView.Router.live("/:ash_sdui_resource/:id/edit", relative, :edit, as: helper)
    end
  end

  @doc false
  def __live_module__(config) do
    hash = :erlang.phash2(config)
    {Module.concat(["AshSDUIScreens#{hash}"]), :"ash_sdui_#{hash}"}
  end

  @doc false
  def __define_live__(module, config) do
    unless Code.ensure_loaded?(module) and function_exported?(module, :__ash_sdui_routes__, 0) and
             module.__ash_sdui_routes__() == config do
      Module.create(
        module,
        quote do
          use AshSDUI.ResourceLive, config: unquote(Macro.escape(config))
        end,
        Macro.Env.location(__ENV__)
      )
    end

    module
  end

  defp expand_aliases(ast, env) do
    Macro.prewalk(ast, fn
      {:__aliases__, _, _} = alias_ast -> Macro.expand(alias_ast, env)
      other -> other
    end)
  end

  defp domain?(module) do
    Code.ensure_loaded?(module) and Spark.Dsl.is?(module, Ash.Domain)
  rescue
    _ -> false
  end
end
