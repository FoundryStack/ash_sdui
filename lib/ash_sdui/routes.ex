defmodule AshSDUI.Routes do
  @moduledoc """
  The `ash_sdui_routes/2` router macro and route conventions for derived screens.

      defmodule MyAppWeb.Router do
        use Phoenix.Router
        import Phoenix.LiveView.Router
        import AshSDUI.Routes

        scope "/admin" do
          pipe_through [:browser, :require_user]

          ash_sdui_routes MyApp.Shop,
            except: [MyApp.Shop.AuditLog],
            ui: %{MyApp.Shop.Order => MyApp.UI.OrderUI},
            presentation: :miller
        end
      end

  The macro emits one route, `live "/*ash_sdui_path"`, served by one shell
  LiveView (`AshSDUI.Shell`), and its `post "/*ash_sdui_path"` twin: the forms and presses
  of a screen post to the screen's own address without scripts, and the shell runs the same
  event (`AshSDUI.Components.Native`). Keep the call in a scope whose pipeline protects
  from forgery (`protect_from_forgery`). The shell resolves every path below the scope
  into a stack of layers (`AshSDUI.Shell.Path`), and navigation inside it is
  `push_patch`, so a tab mounts once. The router takes no compile-time
  dependency on resources.

  Options:

    * `:except` - resources that get no screens, also not as child layers
    * `:ui` - map of resource to UI module whose declared metadata overrides
      the derived declaration
    * `:screens` - map of resource to screen metadata that overrides what is derived:
      `path:` (the URL segment under the scope, default the plural resource name),
      `title:` (the menu item and list title, default the index view title or the plural
      resource name), `area:` (the menu section, default the resource's domain), and `key:`
      (a stable name for docs and tests, default the path). Keys and paths must be unique
      within one call (`conflicts/1`).
    * `:areas` - menu areas as data, in menu order: `[{area, [title:, description:]}]`, where
      `area` is a domain module, an atom, or a string (`areas: [sales: [title: "Sales"]]`).
      A listed area is a menu section even with no screens (its page shows an empty state);
      areas not listed follow, domains first. Every area has a page at `/_area/KEY`.
    * `:area_state` - `{module, function}` called as `function(area, context)` for every area
      on each mount and navigation. It returns `:ok`, `:hidden` (no section, its paths are not
      found) or `{:locked, note}` (a muted section with `note`; the area page and every screen
      of the area show the area's title, description and note instead of the screen, and no
      data is read).
    * `:presentation` - how the layer stack renders: `:stack` (default),
      `:panes`, `:drawer`, `:miller`, or `:panorama`
    * `:presentations` - map of resource to presentation, chosen by the top layer
    * `:layout` - `{module, function}` of a function component that wraps the shell with the
      application's own page (its header and menu) through its `inner_block` slot. With it
      the shell draws no menu of its own.
    * `:components` - registered function components: `{name, {Mod, :fun}}`
      for a layer at `/_name`, or `{resource, mode, {Mod, :fun}}` to render one
      resource screen with a component (the layer is still loaded). A component module that
      implements `AshSDUI.NativeEvents` also takes the events it declares by POST without
      scripts.
    * `:flows` - `AshSDUI.Flow` modules, served at `/_flow/NAME/STEP`
    * `:live` - `{resource, mode, live_view}` tuples for unique screens that are
      full LiveViews. They are mounted before the shell route and leave the shell.
    * anything else (`:domain`, `:pubsub_server`, ...) is passed through as
      `AshSDUI.LiveResource` options

  Put the call last in its scope, or in a scope of its own: the shell route
  matches every path below the scope.
  """

  alias AshSDUI.Declaration.Derive

  @doc "Returns the route slug of a resource: `MyApp.Blog.BlogPost` -> `\"blog_posts\"`."
  @spec slug(module) :: String.t()
  def slug(resource) do
    resource |> Module.split() |> List.last() |> Macro.underscore() |> Derive.pluralize()
  end

  @doc "Returns the URL segment of a resource in a route config: its `screens:` `path:` or `slug/1`."
  @spec slug(map, module) :: String.t()
  def slug(config, resource), do: screen(config, resource, :path) || slug(resource)

  @doc "Returns the collection path of a resource in a route config: `\"/admin/blog_posts\"`."
  @spec collection_path(map, module) :: String.t()
  def collection_path(config, resource), do: join(config.base, slug(config, resource))

  @doc "Returns the screen key of a resource in a route config: its `screens:` `key:` or its path."
  @spec key(map, module) :: String.t()
  def key(config, resource), do: screen(config, resource, :key) || slug(config, resource)

  @doc "Returns one `screens:` value of a resource (`:path`, `:title`, `:area`, `:key`), or `nil`."
  @spec screen(map, module, atom) :: term
  def screen(config, resource, key) do
    config |> Map.get(:screens, %{}) |> Map.get(resource, %{}) |> Map.get(key)
  end

  @doc """
  Returns the screen keys and paths that more than one served resource claims, as
  `[{:key | :path, value, [resource]}]`. `AshSDUI.Paths` refuses to compile with any, and
  `AshSDUI.ScreenTest` generates a test that fails on them.
  """
  @spec conflicts(map) :: [{:key | :path, String.t(), [module]}]
  def conflicts(config) do
    served = served_resources(config)

    for {kind, fun} <- [key: &key/2, path: &slug/2],
        {value, [_, _ | _] = resources} <- Enum.group_by(served, &fun.(config, &1)) do
      {kind, value, resources}
    end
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
    case Enum.find(served_resources(config), &(slug(config, &1) == slug)) do
      nil -> :error
      resource -> {:ok, resource}
    end
  end

  def resolve(_config, _slug), do: :error

  @doc """
  Mounts the shell for every resource of a domain or list behind one route.

  See the module documentation for options.
  """
  defmacro ash_sdui_routes(sources, opts \\ []) do
    sources = expand_aliases(sources, __CALLER__)
    opts = expand_aliases(opts, __CALLER__)

    quote bind_quoted: [sources: sources, opts: opts] do
      require Phoenix.LiveView.Router

      config =
        AshSDUI.Routes.__config__(sources, opts, Phoenix.Router.scoped_path(__MODULE__, ""))

      {relative, helper} = AshSDUI.Routes.__live_module__(config)
      AshSDUI.Routes.__define_live__(Phoenix.Router.scoped_alias(__MODULE__, relative), config)

      for {resource, mode, live_view} <- Keyword.get(opts, :live, []) do
        Phoenix.LiveView.Router.live(
          AshSDUI.Routes.screen_path("/" <> AshSDUI.Routes.slug(config, resource), mode),
          live_view,
          mode
        )
      end

      Phoenix.LiveView.Router.live("/*ash_sdui_path", relative, :shell, as: helper)

      # A form or press sent without scripts: the same shell in the same live_session,
      # rendered statically with the POST (`AshSDUI.Components.Native`).
      {post_action, post_opts} =
        Phoenix.LiveView.Router.__live__(__MODULE__, relative, :shell, as: helper)

      Phoenix.Router.post(
        "/*ash_sdui_path",
        Phoenix.LiveView.Plug,
        post_action,
        Keyword.put(post_opts, :as, nil)
      )
    end
  end

  @shell_keys [
    :live,
    :except,
    :ui,
    :screens,
    :areas,
    :area_state,
    :components,
    :flows,
    :presentation,
    :presentations,
    :layout
  ]

  @doc false
  def __config__(sources, opts, base) do
    %{
      sources: List.wrap(sources),
      except: List.wrap(Keyword.get(opts, :except, [])),
      ui: Map.new(Keyword.get(opts, :ui, %{})),
      screens: opts |> Keyword.get(:screens, %{}) |> Map.new(&screen_entry/1),
      areas: opts |> Keyword.get(:areas, []) |> Enum.map(&area_entry/1),
      area_state: Keyword.get(opts, :area_state),
      components: Keyword.get(opts, :components, []),
      flows: Keyword.get(opts, :flows, []),
      presentation: Keyword.get(opts, :presentation, :stack),
      presentations: Map.new(Keyword.get(opts, :presentations, %{})),
      layout: Keyword.get(opts, :layout),
      base: base,
      opts: Keyword.drop(opts, @shell_keys)
    }
  end

  defp screen_entry({resource, meta}) do
    meta = Map.new(meta)

    case Map.fetch(meta, :path) do
      {:ok, path} ->
        segment = String.trim(path, "/")

        if segment == "" or String.contains?(segment, "/") or String.starts_with?(segment, "_") do
          raise ArgumentError,
                "screens: path #{inspect(path)} of #{inspect(resource)} must be one URL segment " <>
                  "that does not start with \"_\""
        end

        {resource, Map.put(meta, :path, segment)}

      :error ->
        {resource, meta}
    end
  end

  defp area_entry({area, meta}), do: {area, Map.new(meta)}
  defp area_entry(area), do: {area, %{}}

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
          use AshSDUI.Shell, config: unquote(Macro.escape(config))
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
    # ensure_compiled, not ensure_loaded?: path helpers call this at compile time.
    match?({:module, _}, Code.ensure_compiled(module)) and Spark.Dsl.is?(module, Ash.Domain)
  rescue
    _ -> false
  end
end
