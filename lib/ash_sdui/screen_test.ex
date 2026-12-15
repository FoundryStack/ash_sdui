defmodule AshSDUI.ScreenTest do
  @moduledoc """
  Derived UI tests and helpers for shell screens (FR-DS-23).

  One line generates, for every served resource screen of a router, a mount test and a test
  that every action button has a policy that may apply to it (`AshSDUI.Policies`), plus one
  test that screen keys and paths are unique:

      defmodule MyAppWeb.ScreensTest do
        use ExUnit.Case, async: false
        use AshSDUI.ScreenTest, router: MyAppWeb.Router, session: %{"actor" => admin()}
      end

  Each generated test mounts the shell at the resource's index (and new form,
  when the resource has a create action and `ash_phoenix` is available) and
  asserts that the screen resolved without an error. Adding a resource adds its
  tests. There is no per-screen test file to maintain.

  The helpers drive the shell without an endpoint: `visit/3` mounts at a path,
  `patch/3` navigates the same socket like `push_patch`, and `render/2` returns
  the HTML.
  """

  alias AshSDUI.Declaration.Derive
  alias AshSDUI.Routes

  defmacro __using__(opts) do
    quote bind_quoted: [opts: opts] do
      @ash_sdui_screen_router Keyword.fetch!(opts, :router)
      @ash_sdui_screen_session Keyword.get(opts, :session, %{})

      test "derived screen keys and paths are unique" do
        for config <- AshSDUI.Paths.configs(@ash_sdui_screen_router) do
          assert AshSDUI.Routes.conflicts(config) == [],
                 AshSDUI.Paths.describe_conflicts(AshSDUI.Routes.conflicts(config))
        end
      end

      for {key, ui} <- AshSDUI.ScreenTest.screen_uis(@ash_sdui_screen_router) do
        @ash_sdui_screen_ui ui

        test "derived screen #{key}: every action button has a policy" do
          assert AshSDUI.Policies.screen_problems(@ash_sdui_screen_ui) == []
        end
      end

      for path <- AshSDUI.ScreenTest.screens(@ash_sdui_screen_router) do
        @ash_sdui_screen_path path

        test "derived screen #{path} mounts" do
          {_live_view, socket} =
            AshSDUI.ScreenTest.visit(
              @ash_sdui_screen_router,
              @ash_sdui_screen_path,
              @ash_sdui_screen_session
            )

          assert is_nil(socket.assigns.ash_sdui_error),
                 "#{@ash_sdui_screen_path}: #{inspect(socket.assigns.ash_sdui_error)}"
        end
      end
    end
  end

  @doc "Returns the paths that `use AshSDUI.ScreenTest` generates tests for."
  @spec screens(module) :: [String.t()]
  def screens(router) do
    forms? = Code.ensure_loaded?(Module.concat([AshPhoenix, Form]))

    for config <- AshSDUI.Paths.configs(router),
        resource <- Routes.served_resources(config),
        Derive.action_of_type(resource, :read),
        mode <- [:index, :new],
        mode == :index or (forms? and Derive.action_of_type(resource, :create) != nil) do
      Routes.screen_path(Routes.collection_path(config, resource), mode)
    end
  end

  @doc "Returns `{key, ui}` for every served resource screen of a router."
  @spec screen_uis(module) :: [{String.t(), module}]
  def screen_uis(router) do
    for config <- AshSDUI.Paths.configs(router),
        resource <- Routes.served_resources(config) do
      {Routes.key(config, resource), Map.get(config.ui, resource, resource)}
    end
  end

  @doc "Returns the LiveView module that serves `path`."
  @spec live_view_for(module, String.t()) :: module | nil
  def live_view_for(router, path) do
    case Phoenix.Router.route_info(router, "GET", URI.parse(path).path, "localhost") do
      %{phoenix_live_view: {live_view, _action, _opts, _extra}} -> live_view
      _ -> nil
    end
  end

  @doc "Mounts the LiveView for `path` and runs `handle_params/3`. Returns `{live_view, socket}`."
  @spec visit(module, String.t(), map) :: {module, Phoenix.LiveView.Socket.t()}
  def visit(router, path, session \\ %{}) do
    {live_view, action, params} = route(router, path)

    socket = %Phoenix.LiveView.Socket{
      assigns: %{__changed__: %{}, flash: %{}, live_action: action},
      router: router
    }

    {:ok, socket} = live_view.mount(params, session, socket)
    {:noreply, socket} = live_view.handle_params(params, "http://localhost" <> path, socket)
    {live_view, socket}
  end

  @doc "Navigates an already mounted socket to `path`, as `push_patch` would."
  @spec patch(Phoenix.LiveView.Socket.t(), module, String.t()) :: Phoenix.LiveView.Socket.t()
  def patch(socket, router, path) do
    {live_view, _action, params} = route(router, path)
    {:noreply, socket} = live_view.handle_params(params, "http://localhost" <> path, socket)
    socket
  end

  @doc "Renders a mounted socket to HTML."
  @spec render(module, Phoenix.LiveView.Socket.t()) :: String.t()
  def render(live_view, socket) do
    socket.assigns
    |> live_view.render()
    |> Phoenix.HTML.Safe.to_iodata()
    |> IO.iodata_to_binary()
  end

  defp route(router, path) do
    uri = URI.parse(path)

    case Phoenix.Router.route_info(router, "GET", uri.path, "localhost") do
      %{phoenix_live_view: {live_view, action, _opts, _extra}, path_params: path_params} ->
        query = if uri.query, do: Plug.Conn.Query.decode(uri.query), else: %{}
        {live_view, action, Map.merge(query, path_params)}

      _ ->
        raise ArgumentError, "no live route for #{inspect(path)}"
    end
  end
end
