defmodule AshSDUI.Intent do
  @moduledoc """
  Generic user intent model for views.

  Intents separate presentation metadata from execution targets so the same
  declarative definition can be rendered in different component systems.
  """

  alias AshSDUI.Availability
  alias AshSDUI.Context
  alias AshSDUI.I18n
  alias AshSDUI.Runtime.State, as: RuntimeState
  alias AshSDUI.Resource.Info

  defstruct [
    :name,
    :label,
    :style,
    :icon,
    :component_override,
    :target,
    :confirm,
    :placement,
    :requires_actor?,
    :visible_when,
    :enabled_when,
    :loading_when,
    :refreshes,
    :available_when,
    :unavailable,
    :forbidden,
    :unavailable_reason,
    :resource,
    :ui,
    :source
  ]

  @type t :: %__MODULE__{
          name: atom,
          label: String.t(),
          style: atom | nil,
          icon: String.t() | nil,
          component_override: String.t() | nil,
          target: term,
          confirm: boolean | String.t() | nil,
          placement: atom | nil,
          requires_actor?: boolean,
          visible_when: atom | {:record, atom, [term]} | nil,
          enabled_when: term,
          loading_when: term,
          refreshes: [atom] | nil,
          available_when: term,
          unavailable: :disable | :hide | nil,
          forbidden: :disable | :hide | nil,
          unavailable_reason: String.t() | nil,
          resource: module | nil,
          ui: module | nil,
          source: term
        }

  @doc "Normalizes an intent declaration."
  @spec resolve(struct | map, module | Context.t() | map | keyword | nil) :: t
  def resolve(source, backend_or_context \\ nil)

  def resolve(%AshSDUI.Resource.UiIntent{} = source, backend_or_context) do
    backend = label_backend(source, backend_or_context)

    %__MODULE__{
      name: source.name,
      label: Info.resolve_label(source, backend),
      style: source.style,
      icon: source.icon,
      component_override: source.component_override,
      target: source.target || {:ash_action, source.name},
      confirm: source.confirm,
      placement: source.placement,
      requires_actor?: source.requires_actor?,
      visible_when: source.visible_when,
      enabled_when: source.enabled_when,
      loading_when: source.loading_when,
      refreshes: source.refreshes || [],
      available_when: source.available_when,
      unavailable: source.unavailable,
      forbidden: source.forbidden,
      unavailable_reason: source.unavailable_reason,
      source: source
    }
    |> with_ui(ui_module(backend_or_context))
  end

  def resolve(source, backend_or_context) when is_map(source) do
    __MODULE__
    |> struct(source)
    |> with_ui(ui_module(backend_or_context))
  end

  @doc """
  Returns the `data-action` value of an intent's control: `"<prefix>.<intent>"`
  when the UI module declares `action_prefix`, else `"sdui:<intent>"`.
  """
  @spec data_action(t | map | atom, module | nil) :: String.t()
  def data_action(%{name: name}, ui), do: data_action(name, ui)

  def data_action(name, ui) when is_atom(name) do
    case ui_module(ui) && Info.action_prefix(ui) do
      prefix when is_binary(prefix) -> "#{prefix}.#{name}"
      _none -> "sdui:#{name}"
    end
  end

  @doc """
  Executes an intent target when possible, otherwise returns a normalized runtime
  instruction tuple.
  """
  @spec command(t | struct | map, map | keyword | nil, map | keyword | nil) ::
          {:ok, map} | {:error, term}
  def command(intent, payload \\ %{}, runtime \\ %{})

  def command(intent, payload, runtime) when not is_struct(intent, __MODULE__) do
    command(resolve(intent), payload, runtime)
  end

  def command(%__MODULE__{target: {:navigate, path}} = intent, payload, runtime),
    do: ok_command(intent, :navigate, %{to: interpolate(path, payload)}, payload, runtime)

  def command(%__MODULE__{target: {:patch, path}} = intent, payload, runtime),
    do: ok_command(intent, :patch, %{to: interpolate(path, payload)}, payload, runtime)

  def command(%__MODULE__{target: {:event, event}} = intent, payload, runtime),
    do: ok_command(intent, :event, %{event: event}, payload, runtime)

  def command(%__MODULE__{target: {:refresh, binding}} = intent, payload, runtime),
    do: ok_command(intent, :refresh, %{binding: binding}, payload, runtime)

  def command(%__MODULE__{target: {:select, operation}} = intent, payload, runtime),
    do: ok_command(intent, :select, %{operation: operation}, payload, runtime)

  def command(%__MODULE__{target: {:workflow, event}} = intent, payload, runtime),
    do: ok_command(intent, :workflow, %{event: event}, payload, runtime)

  def command(%__MODULE__{} = intent, payload, runtime)
      when is_tuple(intent.target) and elem(intent.target, 0) == :custom and
             tuple_size(intent.target) == 3 do
    {:custom, module, function} = intent.target

    if is_atom(module) and is_atom(function) do
      apply(module, function, [intent, normalize_payload(payload), normalize_runtime(runtime)])
    else
      {:error, {:invalid_custom_target, intent.target}}
    end
  end

  def command(%__MODULE__{target: {:ash_action, action}} = intent, payload, runtime) do
    {:ok,
     %{
       type: :ash_action,
       intent: intent.name,
       payload: normalize_payload(payload),
       meta: %{action: action, runtime: ash_runtime(intent, runtime), refreshes: intent.refreshes}
     }}
  end

  def command(%__MODULE__{target: target} = intent, payload, runtime),
    do: ok_command(intent, :target, %{target: target}, payload, runtime)

  @spec execute(t | struct | map, map | keyword | nil, map | keyword | nil) ::
          {:ok, term} | {:error, term}
  def execute(intent, payload \\ %{}, runtime \\ %{})

  def execute(intent, payload, runtime) when not is_struct(intent, __MODULE__) do
    execute(resolve(intent), payload, runtime)
  end

  def execute(%__MODULE__{} = intent, payload, runtime) do
    case command(intent, payload, runtime) do
      {:ok, %{type: :navigate, meta: %{to: to}}} ->
        {:ok, {:navigate, to}}

      {:ok, %{type: :patch, meta: %{to: to}}} ->
        {:ok, {:patch, to}}

      {:ok, %{type: :event, meta: %{event: event}, payload: payload}} ->
        {:ok, {:event, event, payload}}

      {:ok, %{type: :refresh, meta: %{binding: binding}}} ->
        {:ok, {:refresh, binding}}

      {:ok, %{type: :ash_action, meta: %{action: action, runtime: runtime}, payload: payload}} ->
        {:ok, {:ash_action, action, payload, runtime}}

      {:ok, %{type: :target, meta: %{target: target}, payload: payload, runtime: runtime}} ->
        {:ok, {:target, target, payload, runtime}}

      other ->
        other
    end
  end

  @doc """
  Returns the normalized UI presentation for an intent.
  """
  @spec presentation(t | struct | map, map | keyword | nil, map) :: map
  def presentation(intent, subject \\ nil, opts \\ %{})

  def presentation(intent, subject, opts) when not is_struct(intent, __MODULE__) do
    presentation(resolve(intent), subject, opts)
  end

  def presentation(%__MODULE__{} = intent, subject, opts) do
    opts = normalize_payload(opts)
    intent = with_ui(intent, ui_module(Map.get(opts, :ui)))
    override = normalize_payload(Map.get(opts, :override, %{}))
    state = Map.get(opts, :state)
    bindings = normalize_payload(Map.get(opts, :bindings, %{}))
    target = Map.get(override, :target, intent.target)
    availability = availability(intent, subject, Map.get(opts, :context))

    %{
      kind: target_kind(target),
      to: target_to(target, subject),
      event: target_event(target, intent.name),
      confirm: Map.get(override, :confirm, intent.confirm),
      enabled?: availability == :ok and enabled?(intent, bindings, state),
      hidden?: availability == :hidden,
      reason: unavailable_reason(availability),
      loading?: loading?(intent, state)
    }
  end

  @doc """
  Checks whether an intent can run: its `available_when` rule first, then, for
  an `{:ash_action, action}` target with a context, the actor's policies
  (`AshSDUI.Availability.policy/3`) on the record, or on `{resource, action}`
  when there is no record.

  Without a record (`nil`, or the resource module itself), function and MFA
  rules get `nil` as the record, keyword rules are skipped, and the resource
  is the given module or the intent's `resource` (set when the intent is
  resolved from a UI module).

  Returns `:ok`, `{:disabled, reason}` or `:hidden`. A rule denial follows
  `unavailable:`; a policy denial follows `forbidden:`, then
  `config :ash_sdui, :forbidden`, then `unavailable:`.
  """
  @spec availability(t | struct | map, struct | map | nil, term) ::
          :ok | :hidden | {:disabled, String.t()}
  def availability(intent, record, context \\ nil)

  def availability(intent, record, context) when not is_struct(intent, __MODULE__),
    do: availability(resolve(intent), record, context)

  def availability(%__MODULE__{} = intent, resource, context)
      when is_atom(resource) and not is_nil(resource),
      do: availability(%{intent | resource: resource}, nil, context)

  def availability(%__MODULE__{} = intent, record, context) do
    case rule(intent, record, context) do
      :ok -> intent.target |> policy(subject(intent, record), context) |> hide(forbidden(intent))
      unavailable -> hide(unavailable, intent.unavailable)
    end
  end

  defp hide({:disabled, _reason}, :hide), do: :hidden
  defp hide(availability, _mode), do: availability

  defp forbidden(intent),
    do: intent.forbidden || Application.get_env(:ash_sdui, :forbidden) || intent.unavailable

  defp subject(_intent, %resource{} = record), do: {resource, record}
  defp subject(%__MODULE__{resource: resource}, nil) when is_atom(resource), do: {resource, nil}
  defp subject(_intent, _record), do: nil

  defp rule(%__MODULE__{available_when: nil} = intent, record, context),
    do: app_rule(intent, record, context)

  defp rule(%__MODULE__{available_when: [_ | _]}, record, _context) when not is_map(record),
    do: :ok

  defp rule(intent, record, context) do
    case available(intent.available_when, record, context) do
      true -> :ok
      {false, reason} when is_binary(reason) -> {:disabled, reason}
      _false -> {:disabled, intent.unavailable_reason || I18n.t("Not available")}
    end
  end

  @doc """
  The application's availability rule (`config :ash_sdui, availability: {mod, fun}`) for an
  intent that runs an action and has no `available_when` of its own: `mod.fun(record, context,
  resource, action)` answers `true`, `false` or `{false, reason}`. Without the setting, or for
  any other intent, `:ok`.
  """
  @spec app_availability(module | nil, atom, struct | map | nil, term) ::
          :ok | {:disabled, String.t()}
  def app_availability(resource, action, record, context) do
    case Application.get_env(:ash_sdui, :availability) do
      {mod, fun} when is_atom(resource) and not is_nil(resource) ->
        case apply(mod, fun, [record, context, resource, action]) do
          true -> :ok
          {false, reason} when is_binary(reason) -> {:disabled, reason}
          _false -> {:disabled, I18n.t("Not available")}
        end

      _ ->
        :ok
    end
  end

  defp app_rule(%__MODULE__{target: {:ash_action, action}} = intent, record, context)
       when is_atom(action) do
    resource =
      case record do
        %resource{} -> resource
        _ -> intent.resource
      end

    app_availability(resource, action, record, context)
  end

  defp app_rule(_intent, _record, _context), do: :ok

  defp policy({:ash_action, action}, {resource, record}, context)
       when is_atom(action) and is_atom(resource) and not is_nil(resource) and is_map(context) do
    if Ash.Resource.Info.resource?(resource),
      do:
        Availability.policy(
          {record || resource, action},
          Map.get(context, :actor),
          Map.get(context, :tenant)
        ),
      else: :ok
  end

  defp policy(_target, _record, _context), do: :ok

  defp available(rule, record, _context) when is_list(rule) do
    Enum.all?(rule, fn {key, allowed} -> Map.get(record, key) in List.wrap(allowed) end)
  end

  defp available({mod, fun}, record, context), do: apply(mod, fun, [record, context])

  defp available({mod, fun, args}, record, context),
    do: apply(mod, fun, [record, context | args])

  defp available(fun, record, context) when is_function(fun, 2), do: fun.(record, context)
  defp available(value, _record, _context) when is_boolean(value), do: value

  defp unavailable_reason({:disabled, reason}), do: reason
  defp unavailable_reason(_availability), do: nil

  defp with_ui(intent, nil), do: intent

  defp with_ui(intent, ui) do
    %{intent | ui: intent.ui || ui, resource: intent.resource || Info.for_resource(ui)}
  end

  defp ui_module(%Context{} = context), do: ui_module(context.assigns[:ui])

  defp ui_module(module) when is_atom(module) and not is_nil(module) do
    if AshSDUI.Resource in Spark.extensions(module), do: module
  rescue
    _ -> nil
  end

  defp ui_module(_other), do: nil

  defp label_backend(_source, %Context{} = context), do: context.assigns[:ui]
  defp label_backend(_source, backend_or_module), do: backend_or_module

  defp ok_command(intent, type, meta, payload, runtime) do
    {:ok,
     %{
       type: type,
       intent: intent.name,
       payload: normalize_payload(payload),
       runtime: normalize_runtime(runtime),
       meta: Map.merge(meta, %{refreshes: intent.refreshes || []})
     }}
  end

  defp ash_runtime(intent, runtime) do
    runtime = normalize_runtime(runtime)

    %{
      intent: intent.name,
      actor: runtime[:actor],
      tenant: runtime[:tenant],
      domain: runtime[:domain],
      resource: runtime[:resource],
      record: runtime[:record]
    }
  end

  defp interpolate(path, payload) when is_binary(path) do
    Enum.reduce(normalize_payload(payload), path, fn {key, value}, acc ->
      String.replace(acc, ":#{key}", to_string(value))
    end)
  end

  defp normalize_payload(nil), do: %{}
  defp normalize_payload(payload) when is_map(payload), do: payload
  defp normalize_payload(payload) when is_list(payload), do: Enum.into(payload, %{})
  defp normalize_payload(_payload), do: %{}

  defp normalize_runtime(nil), do: %{}
  defp normalize_runtime(runtime) when is_map(runtime), do: runtime
  defp normalize_runtime(runtime) when is_list(runtime), do: Enum.into(runtime, %{})
  defp normalize_runtime(_runtime), do: %{}

  defp target_kind({:navigate, _}), do: :link
  defp target_kind({:patch, _}), do: :link
  defp target_kind({:event, _}), do: :event
  defp target_kind({:ash_action, _}), do: :intent
  defp target_kind({:refresh, _}), do: :intent
  defp target_kind({:select, _}), do: :intent
  defp target_kind({:workflow, _}), do: :intent
  defp target_kind({:custom, _, _}), do: :intent
  defp target_kind(_), do: nil

  defp target_to({:navigate, to}, subject), do: replace_subject_id(to, subject)
  defp target_to({:patch, to}, subject), do: replace_subject_id(to, subject)
  defp target_to(_target, _subject), do: nil

  defp target_event({:event, event}, _intent_name), do: event
  defp target_event(_target, intent_name), do: to_string(intent_name)

  defp replace_subject_id(nil, _subject), do: nil
  defp replace_subject_id(to, nil), do: to
  defp replace_subject_id(to, subject), do: String.replace(to, ":id", to_string(subject.id))

  defp enabled?(intent, bindings, state) do
    case intent.enabled_when do
      nil ->
        true

      {:selection, :any} ->
        not Enum.empty?(Map.get(normalize_state(state), :selected, []))

      {:selection, :none} ->
        Enum.empty?(Map.get(normalize_state(state), :selected, []))

      {:workflow, value} ->
        get_in(normalize_state(state), [:workflow, :state]) == value

      value when is_boolean(value) ->
        value

      binding when is_atom(binding) ->
        truthy?(Map.get(bindings, binding))

      value when is_function(value, 2) ->
        value.(bindings, state)

      _ ->
        true
    end
  end

  defp loading?(intent, state) do
    normalized_state = normalize_state(state)

    case intent.loading_when do
      nil ->
        RuntimeState.pending_operation?(normalized_state, intent.name)

      {:intent, name} ->
        RuntimeState.pending_operation?(normalized_state, name)

      {:workflow, value} ->
        get_in(normalized_state, [:workflow, :state]) == value

      value when is_boolean(value) ->
        value

      name when is_atom(name) ->
        RuntimeState.pending_operation?(normalized_state, name)

      _ ->
        false
    end
  end

  defp normalize_state(nil), do: %{}
  defp normalize_state(%_{} = state), do: Map.from_struct(state)
  defp normalize_state(state) when is_map(state), do: state
  defp normalize_state(_state), do: %{}

  defp truthy?(nil), do: false
  defp truthy?(false), do: false
  defp truthy?(value) when is_list(value), do: value != []
  defp truthy?(value), do: value != %{}
end
