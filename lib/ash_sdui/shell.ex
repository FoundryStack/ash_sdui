defmodule AshSDUI.Shell do
  @moduledoc """
  The one generic LiveView behind `AshSDUI.Routes.ash_sdui_routes/2`
  (FR-DS-14).

  The shell mounts once per tab. Every path below the router scope arrives in
  `handle_params/3`, is parsed into a stack of `AshSDUI.Shell.Layer`s, and is
  loaded layer by layer:

    * layers whose path did not change are reused as they are, including
      unsaved form state (FR-DS-16)
    * only the top layer is interactive. It runs on the socket with the
      `AshSDUI.LiveResource` runtime, so forms, queries, intents, and live
      bindings work as on any generated screen
    * ancestors are snapshots rendered as context. Their links patch.

  Every navigation emits `[:ash_sdui, :shell, :navigate]` with
  `%{loaded: n, reused: n, depth: n}`.

  `ash_sdui_routes/2` defines one module per call with
  `use AshSDUI.Shell, config: ...`. You don't use this module directly.
  """

  defmodule NotFoundError do
    @moduledoc "Raised when a shell path names nothing the shell serves."
    defexception [:path, plug_status: 404]

    @impl true
    def message(%{path: path}), do: "no AshSDUI screen for #{inspect(path)}"
  end

  import Phoenix.Component
  import Phoenix.LiveView

  alias AshSDUI.Flow
  alias AshSDUI.I18n
  alias AshSDUI.LiveResource.NativePost
  alias AshSDUI.LiveResource.Runtime
  alias AshSDUI.NativeEvents
  alias AshSDUI.Routes
  alias AshSDUI.Shell.Layer
  alias AshSDUI.Shell.Navigation
  alias AshSDUI.Shell.Path

  # Socket assigns that belong to the top layer. Snapshots carry exactly these.
  @layer_keys [
    :ash_sdui_resource,
    :ash_sdui_bindings,
    :ash_sdui_context,
    :ash_sdui_state,
    :ash_sdui_view,
    :ash_sdui_mode,
    :ash_sdui_opts,
    :ash_sdui_params,
    :ash_sdui_ui,
    :ash_sdui_error,
    :ash_sdui_offline_reason,
    :ash_sdui_subscription_specs,
    :records,
    :subject,
    :form,
    :selected_records,
    :__sdui_tree__,
    :page_title
  ]

  defmacro __using__(opts) do
    config = Keyword.fetch!(opts, :config)

    quote do
      use AshSDUI.LiveResource, ui: nil, view: :index

      @ash_sdui_routes unquote(config)

      @doc false
      def __ash_sdui_routes__, do: @ash_sdui_routes

      @impl true
      def mount(params, session, socket),
        do: AshSDUI.Shell.mount(__MODULE__, @ash_sdui_routes, params, session, socket)

      @impl true
      def handle_params(params, uri, socket),
        do: AshSDUI.Shell.handle_params(__MODULE__, params, uri, socket)

      @impl true
      def handle_event(event, params, socket),
        do: AshSDUI.Shell.handle_event(__MODULE__, event, params, socket)

      @impl true
      def render(assigns), do: AshSDUI.Shell.render(assigns)

      def ash_sdui_after_save(record, socket), do: AshSDUI.Shell.after_save(record, socket)
    end
  end

  ## LiveView callbacks

  @doc false
  def mount(owner, config, params, session, socket) do
    socket = NativePost.mount(socket, NativeEvents.events(config))
    params = NativePost.params(socket, params)
    context = Runtime.context_from(owner, config.opts, params, session, socket)
    I18n.put_locale(context.locale)

    {:ok,
     socket
     |> assign(blank_layer_assigns())
     |> assign(
       ash_sdui_shell: config,
       ash_sdui_session: session,
       ash_sdui_layers: [],
       ash_sdui_top: nil,
       ash_sdui_breadcrumbs: [],
       ash_sdui_menu: Navigation.menu(config, context),
       ash_sdui_shell_context: context,
       ash_sdui_presentation: config.presentation,
       ash_sdui_pending_pick: nil,
       ash_sdui_last_navigation: nil,
       ash_sdui_uri: nil
     )}
  end

  @doc false
  def handle_params(owner, params, uri, socket) do
    config = socket.assigns.ash_sdui_shell
    params = NativePost.params(socket, params)
    segments = List.wrap(params["ash_sdui_path"])

    case Path.parse(config, segments) do
      {:ok, layers} ->
        layers = gate_areas(config, layers, socket.assigns.ash_sdui_shell_context, segments)
        query = Map.delete(params, "ash_sdui_path")
        socket = socket |> navigate(owner, layers, query) |> assign(:ash_sdui_uri, uri)
        component = NativeEvents.for_layer(config, socket.assigns.ash_sdui_top)
        {:noreply, NativePost.run(owner, socket, component)}

      {:error, :not_found} ->
        raise NotFoundError, path: "/" <> Enum.join(segments, "/")
    end
  end

  @doc false
  def handle_event(_owner, "ash_sdui_pick", %{"id" => id}, socket) do
    %Layer{mode: :pick, pick: field} = socket.assigns.ash_sdui_top
    form_layer = List.last(socket.assigns.ash_sdui_layers)

    socket
    |> assign(:ash_sdui_pending_pick, {form_layer.path, field, id})
    |> then(&{:noreply, push_patch(&1, to: form_layer.path)})
  end

  def handle_event(owner, event, params, socket),
    do: AshSDUI.LiveResource.handle_resource_event(owner, event, params, socket)

  @doc false
  # Saving a flow step patches to the next step. Saving a record patches to its
  # record layer. Snapshots of the saved record are dropped so they reload.
  def after_save(record, socket) do
    top = socket.assigns.ash_sdui_top
    config = socket.assigns.ash_sdui_shell

    to =
      case top do
        %Layer{kind: :flow} ->
          Flow.next_path(top.flow, config.base, top.step, record, socket.assigns.ash_sdui_params) ||
            String.replace(top.record_path, ":id", to_string(record.id))

        %Layer{} ->
          String.replace(top.record_path, ":id", to_string(record.id))
      end

    layers =
      Enum.reject(socket.assigns.ash_sdui_layers, fn layer ->
        subject = layer.assigns && layer.assigns[:subject]
        (layer.resource == top.resource and subject) && subject.id == record.id
      end)

    socket
    |> assign(:ash_sdui_layers, layers)
    |> put_flash(:info, I18n.t("Saved."))
    |> push_patch(to: to)
  end

  ## Navigation

  # An area's state is checked on the server at every navigation: a hidden area's paths are
  # not found, and a locked area's screens are replaced by its page before anything loads.
  defp gate_areas(config, layers, context, segments) do
    layers
    |> Enum.map(&layer_area(config, &1))
    |> Enum.reject(&(&1 == :none))
    |> Enum.uniq()
    |> Enum.reduce_while(layers, fn area, layers ->
      case Navigation.area_state(config, area, context) do
        :ok -> {:cont, layers}
        :hidden -> raise NotFoundError, path: "/" <> Enum.join(segments, "/")
        {:locked, _note} -> {:halt, [Path.area_layer(config, area)]}
      end
    end)
  end

  defp layer_area(_config, %Layer{kind: :area, area: area}), do: area

  defp layer_area(config, %Layer{resource: resource}) when not is_nil(resource),
    do: Navigation.area(config, resource)

  defp layer_area(_config, _layer), do: :none

  defp navigate(socket, owner, targets, query) do
    previous = socket.assigns.ash_sdui_layers ++ List.wrap(snapshot_top(socket))
    known = Map.new(previous, &{&1.path, &1})
    current_top = socket.assigns.ash_sdui_top

    {ancestors, top} =
      case targets do
        [] -> {[], nil}
        _ -> {Enum.drop(targets, -1), List.last(targets)}
      end

    {ancestors, counts} =
      Enum.map_reduce(ancestors, {nil, %{loaded: 0, reused: 0}}, fn layer, {parent, counts} ->
        case Map.get(known, layer.path) do
          %Layer{assigns: assigns} = reused when is_map(assigns) ->
            {reused, {reused, bump(counts, :reused)}}

          _ ->
            loaded = load_snapshot(owner, layer, parent, %{}, socket)
            {loaded, {loaded, bump(counts, :loaded)}}
        end
      end)
      |> then(fn {layers, {_parent, counts}} -> {layers, counts} end)

    parent = List.last(ancestors)

    {socket, counts} =
      cond do
        is_nil(top) ->
          {socket |> assign(blank_layer_assigns()) |> assign(:ash_sdui_top, nil), counts}

        current_top && current_top.path == top.path ->
          {refresh_top(socket, owner, current_top, query), bump(counts, :reused)}

        match?(%Layer{assigns: assigns} when is_map(assigns), Map.get(known, top.path)) ->
          restored = Map.fetch!(known, top.path)

          {socket
           |> assign(restored.assigns)
           |> assign(:ash_sdui_top, %{restored | assigns: nil})
           |> apply_pending_pick(top.path), bump(counts, :reused)}

        true ->
          {load_top(socket, owner, top, parent, query), bump(counts, :loaded)}
      end

    stack = ancestors ++ List.wrap(socket.assigns.ash_sdui_top)
    measurements = Map.put(counts, :depth, length(stack))
    :telemetry.execute([:ash_sdui, :shell, :navigate], measurements, %{path: top && top.path})

    socket
    |> assign(:ash_sdui_layers, ancestors)
    |> assign(:ash_sdui_breadcrumbs, Navigation.breadcrumbs(stack))
    |> assign(:ash_sdui_presentation, presentation(socket.assigns.ash_sdui_shell, top))
    |> assign(:ash_sdui_last_navigation, measurements)
  end

  defp bump(counts, key), do: Map.update!(counts, key, &(&1 + 1))

  defp presentation(config, %Layer{resource: resource}) when not is_nil(resource),
    do: Map.get(config.presentations, resource, config.presentation)

  defp presentation(config, _top), do: config.presentation

  # The top layer runs on the socket itself, so every LiveResource event works.
  defp load_top(socket, owner, layer, parent, query) do
    socket = assign(socket, blank_layer_assigns())

    case load_layer(owner, layer, parent, query, socket) do
      {:ok, socket, layer} ->
        assign(socket, :ash_sdui_top, %{layer | title: socket.assigns.page_title})

      {:error, reason} ->
        socket |> assign(:ash_sdui_error, reason) |> assign(:ash_sdui_top, layer)
    end
  end

  defp refresh_top(socket, _owner, %Layer{kind: kind}, _query) when kind in [:component, :area],
    do: socket

  defp refresh_top(socket, owner, %Layer{}, query) do
    params = Map.merge(socket.assigns.ash_sdui_params || %{}, query)

    if socket.assigns.ash_sdui_ui && is_nil(socket.assigns.ash_sdui_error) do
      case Runtime.refresh(
             owner,
             socket.assigns.ash_sdui_ui,
             socket.assigns.ash_sdui_mode,
             socket.assigns.ash_sdui_opts,
             params,
             socket.assigns.ash_sdui_session,
             socket
           ) do
        {:ok, refreshed} -> refreshed
        {:error, _reason, stale} -> stale
      end
    else
      socket
    end
  end

  # Ancestors load on a scratch socket and keep only a snapshot of its assigns.
  defp load_snapshot(owner, layer, parent, query, socket) do
    scratch = %Phoenix.LiveView.Socket{
      assigns: Map.merge(blank_layer_assigns(), %{__changed__: %{}, flash: %{}}),
      endpoint: socket.endpoint,
      router: socket.router
    }

    scratch = assign(scratch, :ash_sdui_session, socket.assigns.ash_sdui_session)
    scratch = assign(scratch, :ash_sdui_shell, socket.assigns.ash_sdui_shell)

    case load_layer(owner, layer, parent, query, scratch) do
      {:ok, scratch, layer} ->
        %{layer | assigns: take_layer(scratch.assigns), title: scratch.assigns.page_title}

      {:error, reason} ->
        %{layer | assigns: Map.put(blank_layer_assigns(), :ash_sdui_error, reason)}
    end
  end

  defp load_layer(_owner, %Layer{kind: kind} = layer, _parent, _query, socket)
       when kind in [:component, :area],
       do: {:ok, assign(socket, :page_title, layer.title), layer}

  defp load_layer(owner, %Layer{} = layer, parent, query, socket) do
    config = socket.assigns.ash_sdui_shell
    session = socket.assigns.ash_sdui_session
    parent_subject = parent && parent.assigns && parent.assigns[:subject]

    with {:ok, id} <- layer_id(owner, layer, parent_subject, config, session, socket) do
      ui = Map.get(config.ui, layer.resource, layer.resource)
      mode = runtime_mode(layer)
      params = if id, do: Map.put(query, "id", to_string(id)), else: query
      opts = layer_opts(config, layer, parent_subject, params)

      {:ok, socket} = Runtime.mount(owner, ui, mode, opts, params, session, socket)

      if in_scope?(layer, parent_subject, socket.assigns[:subject]) do
        {:ok, socket, layer}
      else
        {:error, :not_found}
      end
    end
  end

  defp runtime_mode(%Layer{mode: :pick}), do: :index
  defp runtime_mode(%Layer{mode: mode}), do: mode

  defp layer_id(_owner, %Layer{via: nil, id: id}, _parent, _config, _session, _socket),
    do: {:ok, id}

  defp layer_id(_owner, %Layer{via: _via}, nil, _config, _session, _socket),
    do: {:error, :not_found}

  defp layer_id(owner, %Layer{via: via}, parent_subject, config, session, socket) do
    context = Runtime.context_from(owner, config.opts, %{}, session, socket)

    case Ash.load(parent_subject, [via], actor: context.actor, tenant: context.tenant) do
      {:ok, loaded} ->
        case Map.get(loaded, via) do
          %{id: id} -> {:ok, id}
          _ -> {:error, :not_found}
        end

      {:error, reason} ->
        {:error, reason}
    end
  end

  defp in_scope?(%Layer{scope: {destination, source}, mode: mode}, parent, subject)
       when mode in [:show, :edit] and not is_nil(parent) and not is_nil(subject),
       do: Map.get(subject, destination) == Map.get(parent, source)

  defp in_scope?(_layer, _parent, _subject), do: true

  defp layer_opts(config, %Layer{} = layer, parent_subject, params) do
    scope = scope_value(layer, parent_subject)

    preset =
      cond do
        layer.kind == :flow -> Flow.defaults(layer.flow, layer.step, params)
        layer.mode == :new and scope != [] -> Map.new(scope, fn {k, v} -> {to_string(k), v} end)
        true -> %{}
      end

    hidden = preset |> Map.keys() |> Map.new(&{String.to_existing_atom(&1), %{skip?: true}})

    shell_opts =
      [
        ui: Map.get(config.ui, layer.resource, layer.resource),
        view: runtime_mode(layer),
        domain: Ash.Resource.Info.domain(layer.resource),
        base_path: layer.collection_path,
        screen_target: :patch,
        screen_paths: screen_paths(config, layer),
        scope: if(layer.mode in [:index, :pick], do: scope, else: []),
        form_preset: preset,
        field_overrides: hidden,
        variant_resolvers: pick_resolvers(layer)
      ]

    config.opts |> Keyword.merge(shell_opts) |> Keyword.merge(title_overrides(config, layer))
  end

  defp scope_value(%Layer{scope: {destination, source}}, parent) when not is_nil(parent),
    do: [{destination, Map.get(parent, source)}]

  defp scope_value(_layer, _parent), do: []

  defp screen_paths(config, %Layer{mode: :pick}) do
    %{
      index: nil,
      new: nil,
      show: nil,
      edit: nil,
      root: config.base,
      served: Routes.served_resources(config),
      collections: collections(config)
    }
  end

  defp screen_paths(config, %Layer{} = layer) do
    to_one? = not String.contains?(layer.record_path || "", ":id")

    %{
      index: if(to_one?, do: nil, else: layer.collection_path),
      new: if(to_one?, do: nil, else: layer.collection_path <> "/new"),
      show: layer.record_path,
      edit: layer.record_path && layer.record_path <> "/edit",
      root: config.base,
      served: Routes.served_resources(config),
      collections: collections(config)
    }
  end

  defp collections(config) do
    config
    |> Routes.served_resources()
    |> Map.new(&{&1, Routes.collection_path(config, &1)})
  end

  # A screen title from `screens:` names the resource's lists.
  defp title_overrides(config, %Layer{resource: resource, mode: mode})
       when mode in [:index, :pick] do
    case Routes.screen(config, resource, :title) do
      nil ->
        []

      title ->
        overrides = config.opts |> Keyword.get(:recipe_overrides, %{}) |> Map.new()
        [recipe_overrides: Map.put(overrides, :title, I18n.app(title))]
    end
  end

  defp title_overrides(_config, _layer), do: []

  # A pick layer lists candidates with one row intent: pick this record.
  defp pick_resolvers(%Layer{mode: :pick}) do
    [
      fn view, _context ->
        pick = %AshSDUI.Resource.UiIntent{
          name: :ash_sdui_pick,
          label: I18n.t("Pick"),
          style: :primary,
          placement: :row,
          target: {:event, "ash_sdui_pick"},
          hidden: false,
          requires_actor?: false
        }

        {:ok, %{view | intents: [AshSDUI.Intent.resolve(pick, view.ui)]}}
      end
    ]
  end

  defp pick_resolvers(_layer), do: []

  defp apply_pending_pick(socket, path) do
    case socket.assigns.ash_sdui_pending_pick do
      {^path, field, id} ->
        form_module = Module.concat([AshPhoenix, Form])
        source = socket.assigns.form.source
        params = form_module.params(source) |> Map.put(to_string(field), id)

        socket
        |> assign(:form, to_form(form_module.validate(source, params)))
        |> assign(:ash_sdui_pending_pick, nil)

      _ ->
        assign(socket, :ash_sdui_pending_pick, nil)
    end
  end

  defp snapshot_top(socket) do
    case socket.assigns.ash_sdui_top do
      %Layer{} = top -> %{top | assigns: take_layer(socket.assigns)}
      nil -> nil
    end
  end

  defp take_layer(assigns), do: Map.new(@layer_keys, &{&1, Map.get(assigns, &1)})

  defp blank_layer_assigns, do: Map.new(@layer_keys, &{&1, nil})

  ## Rendering

  @doc false
  def render(assigns) do
    case Map.get(assigns.ash_sdui_shell, :layout) do
      {module, function} ->
        inner = [%{__slot__: :inner_block, inner_block: fn _changed, _arg -> body(assigns) end}]
        apply(module, function, [assign(assigns, :inner_block, inner)])

      nil ->
        body(assigns)
    end
  end

  # With `layout:` the application draws the menu from `@ash_sdui_menu`; the shell draws none.
  defp body(assigns) do
    assigns =
      assigns
      |> assign(
        :own_menu,
        if(Map.get(assigns.ash_sdui_shell, :layout), do: [], else: assigns.ash_sdui_menu)
      )
      |> assign(
        :ancestors,
        Enum.map(assigns.ash_sdui_layers, &layer_assigns(&1, assigns.ash_sdui_shell))
      )
      |> assign(:children, children(assigns))

    ~H"""
    <div class="ash-sdui-shell flex gap-6">
      <nav :if={@own_menu != []} class="ash-sdui-menu w-56 shrink-0 space-y-4">
        <div :for={section <- @own_menu} class={section.state != :ok && "opacity-50"}>
          <h2 class="text-xs font-semibold uppercase opacity-60">
            <.link patch={section.path}>{section.title}</.link>
          </h2>
          <p :if={locked_note(section.state)} class="text-xs">{locked_note(section.state)}</p>
          <ul class="menu">
            <li :for={item <- section.items}><.link patch={item.path}>{item.label}</.link></li>
          </ul>
        </div>
      </nav>
      <main class="min-w-0 flex-1 space-y-4">
        <nav :if={@ash_sdui_breadcrumbs != []} class="breadcrumbs text-sm">
          <ul>
            <li :for={crumb <- @ash_sdui_breadcrumbs}>
              <.link patch={crumb.path}>{crumb.label}</.link>
            </li>
          </ul>
        </nav>
        <AshSDUI.Components.LayerStack.render
          presentation={@ash_sdui_presentation}
          ancestors={@ancestors}
        >
          <:top>
            <div :if={@children != []} class="flex flex-wrap gap-2">
              <.link :for={{label, path} <- @children} patch={path} class="btn btn-ghost btn-sm">
                {label}
              </.link>
            </div>
            {render_top(assigns)}
          </:top>
        </AshSDUI.Components.LayerStack.render>
      </main>
    </div>
    """
  end

  defp locked_note({:locked, note}), do: note
  defp locked_note(_state), do: nil

  defp children(assigns) do
    case assigns.ash_sdui_top do
      %Layer{} = top ->
        Path.children(assigns.ash_sdui_shell, top) ++ Path.pickers(assigns.ash_sdui_shell, top)

      nil ->
        []
    end
  end

  defp render_top(%{ash_sdui_top: nil} = assigns) do
    ~H"""
    <p class="opacity-60">{I18n.t("Choose a section.")}</p>
    """
  end

  defp render_top(assigns), do: render_layer(assigns.ash_sdui_top, assigns)

  @doc false
  def render_layer(%Layer{kind: :component, component: {module, function}} = layer, assigns),
    do: apply(module, function, [Map.put(assigns, :layer, layer)])

  def render_layer(%Layer{kind: :area, area: area} = layer, assigns) do
    section =
      Enum.find(assigns.ash_sdui_menu, &(&1.area == area)) ||
        %{state: :ok, items: [], description: nil}

    assigns =
      assigns
      |> Map.put(:layer, layer)
      |> Map.put(:section, section)
      |> Map.put(:note, locked_note(section.state))

    ~H"""
    <section class="ash-sdui-area space-y-2" data-area={@layer.path}>
      <h1 class="text-xl font-semibold">{@layer.title}</h1>
      <p :if={@note} class="badge badge-ghost">{@note}</p>
      <p :if={@section.description} class="opacity-70">{@section.description}</p>
      <p :if={is_nil(@note) and @section.items == []} class="opacity-60">
        {I18n.t("There are no screens in this section yet.")}
      </p>
      <ul :if={@section.items != []} class="menu">
        <li :for={item <- @section.items}><.link patch={item.path}>{item.label}</.link></li>
      </ul>
    </section>
    """
  end

  def render_layer(%Layer{resource: resource, mode: mode} = layer, assigns) do
    components = Map.get(assigns.ash_sdui_shell, :components, [])

    case Enum.find(components, &match?({^resource, ^mode, _}, &1)) do
      {_resource, _mode, {module, function}} ->
        apply(module, function, [Map.put(assigns, :layer, layer)])

      nil ->
        render_screen(assigns)
    end
  end

  defp render_screen(%{ash_sdui_error: reason} = assigns) when not is_nil(reason),
    do: AshSDUI.LiveResource.Render.render_error(assigns, reason)

  defp render_screen(%{ash_sdui_view: nil} = assigns) do
    ~H"""
    <p class="opacity-60">{I18n.t("Loading…")}</p>
    """
  end

  defp render_screen(assigns),
    do: AshSDUI.LiveResource.render_resource(Map.delete(assigns, :ash_sdui_error))

  # Ancestors render from their snapshot with full re-render semantics.
  defp layer_assigns(%Layer{} = layer, config) do
    shell_assigns =
      (layer.assigns || blank_layer_assigns())
      |> Map.merge(%{__changed__: nil, ash_sdui_top: layer, ash_sdui_shell: config})

    %{layer: layer, assigns: shell_assigns, title: layer.title, path: layer.path}
  end
end
