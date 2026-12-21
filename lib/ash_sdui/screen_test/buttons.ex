defmodule AshSDUI.ScreenTest.Buttons do
  @moduledoc """
  Button tests of shell screens (FR-DS-32): what `use AshSDUI.ScreenTest, buttons: [...]`
  generates, and the helpers it uses, for an application's own tests too.

  A button case is an intent whose press runs an Ash action: a `{:ash_action, action}` target
  or the derived delete (`{:event, "delete"}`, the primary destroy). Navigation intents are
  not button cases; their oracle is a walk of the screen. Each case is found on the screen by
  its `data-action` attribute (`AshSDUI.Intent.data_action/2`): toolbar intents on the list,
  the others on the card of a seeded record.

  The oracle is Ash telemetry from the test process, the process the shell runs in under
  `AshSDUI.ScreenTest.visit/3`: `actions_called/2` returns `{resource, action}` for every
  create, update, destroy or generic action of the given domains that ran, bulk ones
  included.
  """

  alias AshSDUI.Declaration
  alias AshSDUI.Declaration.Derive
  alias AshSDUI.Routes
  alias AshSDUI.ScreenTest

  @type case_ :: %{
          key: String.t(),
          resource: module,
          ui: module,
          intent: AshSDUI.Intent.t() | struct,
          action: atom,
          data_action: String.t(),
          collection_path: String.t(),
          record?: boolean
        }

  @type button :: %{
          attrs: %{String.t() => String.t()},
          disabled?: boolean,
          reason: String.t() | nil
        }

  @kinds [:create, :update, :destroy, :action, :bulk_create, :bulk_update, :bulk_destroy]

  @doc "Returns the button cases of every served resource screen of a router."
  @spec cases(module) :: [case_]
  def cases(router) do
    for config <- AshSDUI.Paths.configs(router),
        resource <- Routes.served_resources(config),
        Derive.action_of_type(resource, :read),
        ui = Map.get(config.ui, resource, resource),
        intent <- Declaration.for_module(ui).intents,
        not intent.hidden,
        action = action(resource, intent),
        not is_nil(action) do
      %{
        key: Routes.key(config, resource),
        resource: resource,
        ui: ui,
        intent: intent,
        action: action,
        data_action: AshSDUI.Intent.data_action(intent.name, ui),
        collection_path: Routes.collection_path(config, resource),
        record?: intent.placement != :toolbar
      }
    end
  end

  @doc "Returns the action an intent's press runs, or nil when its press does not run one."
  @spec action(module, map) :: atom | nil
  def action(resource, %{target: {:ash_action, action}}) when is_atom(action) do
    if Ash.Resource.Info.action(resource, action), do: action
  end

  def action(resource, %{target: {:event, "delete"}}) do
    case Derive.action_of_type(resource, :destroy) do
      %{name: name} -> name
      nil -> nil
    end
  end

  def action(_resource, _intent), do: nil

  @doc "Returns the screen path of a case: the list, or the card of `record`."
  @spec path(case_, struct | nil) :: String.t()
  def path(%{record?: false} = case_, _record), do: case_.collection_path
  def path(%{record?: true} = case_, record), do: "#{case_.collection_path}/#{record.id}"

  @doc "Finds the control with `data-action` in rendered HTML, or nil."
  @spec find(String.t(), String.t()) :: button | nil
  def find(html, data_action) do
    pattern = ~r/<(?:button|a)\b[^>]*\bdata-action="#{Regex.escape(data_action)}"[^>]*>/

    case Regex.run(pattern, html) do
      [tag] ->
        attrs = attrs(tag)

        %{
          attrs: attrs,
          disabled?: Map.has_key?(attrs, "disabled") or attrs["aria-disabled"] == "true",
          reason: attrs["data-disabled-reason"]
        }

      nil ->
        nil
    end
  end

  @doc """
  Presses the control with `data-action` on a mounted screen: sends its `phx-click` event with
  its `phx-value-*` values, or the `phx-submit` event of its press form with its hidden fields, and submits the action dialog with `inputs` when one opens.
  Returns `{:ok, socket}` or `{:error, :absent | {:disabled, reason} | :not_an_event}`.
  """
  @spec press(module, Phoenix.LiveView.Socket.t(), String.t(), map) ::
          {:ok, Phoenix.LiveView.Socket.t()} | {:error, term}
  def press(live_view, socket, data_action, inputs \\ %{}) do
    html = ScreenTest.render(live_view, socket)

    case {find(html, data_action), form_of(html, data_action)} do
      {nil, _form} ->
        {:error, :absent}

      {%{disabled?: true, reason: reason}, _form} ->
        {:error, {:disabled, reason}}

      {%{attrs: %{"phx-click" => event} = attrs}, _form} ->
        values =
          for {"phx-value-" <> name, value} <- attrs, into: %{}, do: {name, value}

        submit_dialog(live_view, event, values, socket, inputs)

      {%{attrs: %{"type" => "submit"}}, {event, values}} ->
        submit_dialog(live_view, event, values, socket, inputs)

      _link ->
        {:error, :not_an_event}
    end
  end

  defp submit_dialog(live_view, event, values, socket, inputs) do
    {:noreply, socket} = live_view.handle_event(event, values, socket)

    if socket.assigns[:ash_sdui_intent_dialog] do
      {:noreply, socket} =
        live_view.handle_event("intent_submit", %{"intent" => inputs}, socket)

      {:ok, socket}
    else
      {:ok, socket}
    end
  end

  @doc """
  Runs `fun` and returns `{result, [{resource, action}]}` of the Ash actions of `domains` it
  ran in this process.
  """
  @spec actions_called([module], (-> result)) :: {result, [{module, atom}]} when result: term
  def actions_called(domains, fun) do
    ref = make_ref()
    owner = self()
    handler = "ash_sdui_buttons_#{inspect(ref)}"

    domains = Enum.uniq(domains)

    events =
      for domain <- domains,
          kind <- @kinds,
          do: [:ash, Ash.Domain.Info.short_name(domain), kind, :stop]

    :telemetry.attach_many(
      handler,
      events,
      fn _event, _measurements, metadata, _config ->
        if self() == owner,
          do: send(owner, {ref, metadata_resource(domains, metadata), metadata[:action]})
      end,
      nil
    )

    try do
      result = fun.()
      {result, collect(ref, [])}
    after
      :telemetry.detach(handler)
    end
  end

  @doc false
  # The availability rule the unavailable-button test installs: only the action under test
  # is unavailable.
  def unavailable(_record, _context, resource, action) do
    case Process.get(:ash_sdui_unavailable) do
      {^resource, ^action, reason} -> {false, reason}
      _other -> true
    end
  end

  @doc """
  Runs `fun` with `{resource, action}` unavailable through the application availability rule
  (`config :ash_sdui, availability:`), with `reason`. Other actions stay available.
  """
  @spec with_unavailable(module, atom, String.t(), (-> result)) :: result when result: term
  def with_unavailable(resource, action, reason, fun) do
    previous = Application.fetch_env(:ash_sdui, :availability)
    Application.put_env(:ash_sdui, :availability, {__MODULE__, :unavailable})
    Process.put(:ash_sdui_unavailable, {resource, action, reason})

    try do
      fun.()
    after
      Process.delete(:ash_sdui_unavailable)

      case previous do
        {:ok, value} -> Application.put_env(:ash_sdui, :availability, value)
        :error -> Application.delete_env(:ash_sdui, :availability)
      end
    end
  end

  @doc "True when an intent can be made unavailable by the application availability rule."
  @spec app_rule?(case_) :: boolean
  def app_rule?(%{intent: intent}),
    do: match?({:ash_action, _}, intent.target) and is_nil(Map.get(intent, :available_when))

  @doc "True when a resource's buttons are filtered by Ash policies."
  @spec policies?(module) :: boolean
  def policies?(resource), do: Ash.Policy.Authorizer in Ash.Resource.Info.authorizers(resource)

  # An atomic update reports only the resource's short name.
  defp metadata_resource(_domains, %{resource: resource}) when not is_nil(resource), do: resource

  defp metadata_resource(domains, metadata) do
    short_name = metadata[:resource_short_name]

    domains
    |> Enum.flat_map(&Ash.Domain.Info.resources/1)
    |> Enum.find(&(Ash.Resource.Info.short_name(&1) == short_name))
  end

  defp collect(ref, acc) do
    receive do
      {^ref, resource, action} -> collect(ref, [{resource, action} | acc])
    after
      0 -> Enum.reverse(acc)
    end
  end

  defp attrs(tag) do
    ~r/([\w:-]+)(?:="([^"]*)")?/
    |> Regex.scan(tag |> String.trim_leading("<") |> String.trim_trailing(">"))
    |> Map.new(fn
      [_, name] -> {name, ""}
      [_, name, value] -> {name, unescape(value)}
    end)
  end

  # The form a press submits (`AshSDUI.Components.Native.press/1`): its `phx-submit` and
  # hidden fields, without the CSRF token and `_event` a socket does not send.
  defp form_of(html, data_action) do
    pattern =
      ~r/<form\b([^>]*)>((?:(?!<\/form>).)*?\bdata-action="#{Regex.escape(data_action)}".*?)<\/form>/s

    with [_, form, body] <- Regex.run(pattern, html),
         %{"phx-submit" => event} <- attrs(form) do
      values =
        for [input] <- Regex.scan(~r/<input\b[^>]*type="hidden"[^>]*>/, body),
            %{"name" => name} = input_attrs = attrs(input),
            name not in ["_csrf_token", "_event"],
            into: %{},
            do: {name, input_attrs["value"] || ""}

      {event, values}
    else
      _none -> nil
    end
  end

  defp unescape(value) do
    value
    |> String.replace("&quot;", "\"")
    |> String.replace("&#39;", "'")
    |> String.replace("&lt;", "<")
    |> String.replace("&gt;", ">")
    |> String.replace("&amp;", "&")
  end
end
