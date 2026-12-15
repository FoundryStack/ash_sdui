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

  With `buttons:` it also generates, for every button that runs an Ash action
  (`AshSDUI.ScreenTest.Buttons`), found by its `data-action`:

    * pressed as the `session` actor, it runs its action (Ash telemetry)
    * with `denied_session:`, on a resource with policies, it is absent (or disabled when the
      intent's `forbidden:` mode is `:disable`)
    * made unavailable by the application availability rule, it stays on the screen disabled
      with the reason (intents with `{:ash_action, _}` and no `available_when` of their own)

  `buttons:` options: `seed: {mod, fun}` called as `fun(resource, action)` returns a record the
  session actor can see and run `action` on (without it only toolbar buttons are tested),
  `denied_session:` a session whose actor has no right to the actions, and `inputs:` a map of
  `{resource, action}` to the action dialog's params.

      use AshSDUI.ScreenTest,
        router: MyAppWeb.Router,
        session: %{"actor" => admin()},
        buttons: [seed: {MyApp.Seeds, :for_action}, denied_session: %{"actor" => guest()}]

  The helpers drive the shell without an endpoint: `visit/3` mounts at a path,
  `patch/3` navigates the same socket like `push_patch`, and `render/2` returns
  the HTML.
  """

  alias AshSDUI.Declaration.Derive
  alias AshSDUI.Routes
  alias AshSDUI.ScreenTest.Buttons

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

      @ash_sdui_buttons Keyword.get(opts, :buttons)

      if @ash_sdui_buttons do
        @ash_sdui_seed Keyword.get(@ash_sdui_buttons, :seed)
        @ash_sdui_denied Keyword.get(@ash_sdui_buttons, :denied_session)
        @ash_sdui_inputs Keyword.get(@ash_sdui_buttons, :inputs, %{})

        for button <- AshSDUI.ScreenTest.button_cases(@ash_sdui_screen_router),
            @ash_sdui_seed || not button.record? do
          @ash_sdui_button button
          @ash_sdui_label "screen #{button.key}: #{button.data_action}"

          test "#{@ash_sdui_label} runs #{inspect(button.action)}" do
            AshSDUI.ScreenTest.assert_button_runs(
              @ash_sdui_screen_router,
              @ash_sdui_screen_session,
              @ash_sdui_button,
              @ash_sdui_seed,
              @ash_sdui_inputs
            )
          end

          if @ash_sdui_denied && AshSDUI.ScreenTest.Buttons.policies?(button.resource) do
            test "#{@ash_sdui_label} is not offered without the right" do
              AshSDUI.ScreenTest.assert_button_denied(
                @ash_sdui_screen_router,
                @ash_sdui_denied,
                @ash_sdui_button,
                @ash_sdui_seed
              )
            end
          end

          if button.app_rule? do
            test "#{@ash_sdui_label} is unavailable with a reason" do
              AshSDUI.ScreenTest.assert_button_unavailable(
                @ash_sdui_screen_router,
                @ash_sdui_screen_session,
                @ash_sdui_button,
                @ash_sdui_seed
              )
            end
          end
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

  @doc """
  Returns the button cases of a router as plain maps for generated tests: those of
  `AshSDUI.ScreenTest.Buttons.cases/1` without the intent, plus `forbidden` and `app_rule?`.
  """
  @spec button_cases(module) :: [map]
  def button_cases(router) do
    for button <- Buttons.cases(router) do
      button
      |> Map.drop([:intent, :ui])
      |> Map.put(:forbidden, Map.get(button.intent, :forbidden))
      |> Map.put(:unavailable, Map.get(button.intent, :unavailable))
      |> Map.put(:app_rule?, Buttons.app_rule?(button))
    end
  end

  @doc false
  def assert_button_runs(router, session, button, seed, inputs) do
    import ExUnit.Assertions

    inputs = Map.get(inputs, {button.resource, button.action}, %{})

    {live_view, socket} = visit(router, Buttons.path(button, seeded(button, seed)), session)
    domain = Ash.Resource.Info.domain(button.resource)

    {pressed, called} =
      Buttons.actions_called([domain], fn ->
        Buttons.press(live_view, socket, button.data_action, inputs)
      end)

    assert {:ok, _socket} = pressed,
           "#{button.data_action} on #{button.key} could not be pressed: #{inspect(pressed)}"

    assert {button.resource, button.action} in called,
           "#{button.data_action} on #{button.key} did not run #{inspect(button.action)}; " <>
             "ran #{inspect(called)}"
  end

  @doc false
  def assert_button_denied(router, session, button, seed) do
    import ExUnit.Assertions

    {live_view, socket} = visit(router, Buttons.path(button, seeded(button, seed)), session)
    found = Buttons.find(render(live_view, socket), button.data_action)
    mode = button.forbidden || Application.get_env(:ash_sdui, :forbidden) || button.unavailable

    if mode == :disable do
      assert is_nil(found) or found.disabled?,
             "#{button.data_action} on #{button.key} is enabled for an actor without the right"
    else
      assert is_nil(found),
             "#{button.data_action} on #{button.key} is shown to an actor without the right"
    end
  end

  @doc false
  def assert_button_unavailable(router, session, button, seed) do
    import ExUnit.Assertions

    reason = "Unavailable (AshSDUI.ScreenTest)"
    record = seeded(button, seed)

    Buttons.with_unavailable(button.resource, button.action, reason, fn ->
      {live_view, socket} = visit(router, Buttons.path(button, record), session)
      found = Buttons.find(render(live_view, socket), button.data_action)

      assert %{disabled?: true, reason: ^reason} = found,
             "#{button.data_action} on #{button.key}: an unavailable button must stay on " <>
               "the screen disabled with its reason, got #{inspect(found)}"
    end)
  end

  defp seeded(%{record?: false}, _seed), do: nil

  defp seeded(button, {module, function}),
    do: apply(module, function, [button.resource, button.action])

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
