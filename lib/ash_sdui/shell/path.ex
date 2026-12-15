defmodule AshSDUI.Shell.Path do
  @moduledoc """
  Parses shell paths into a stack of `AshSDUI.Shell.Layer`s (FR-DS-15).

  The grammar, relative to the router scope:

  | Segments | Layer |
  | --- | --- |
  | `/orders` | `:index` of a served resource |
  | `/orders/new` | `:new` |
  | `/orders/ID` | `:show` |
  | `…/ID/edit` | `:edit`, pushed over the record |
  | `…/ID/lines` | `:index` of a to-many relationship, scoped by its keys |
  | `…/ID/lines/new`, `…/ID/lines/LID` | `:new` with the parent key preset, `:show` |
  | `…/ID/customer` | `:show` of a to-one relationship |
  | `…/edit/product` | `:pick` for a `belongs_to` the form accepts |
  | `/_name` | a registered component |
  | `/_area/KEY` | the page of a menu area |
  | `/_flow/NAME/STEP` | a step of a declared flow |

  Everything here is pure: the same config and segments give the same layers.
  Records are loaded by `AshSDUI.Shell`.
  """

  alias AshSDUI.Declaration.Derive
  alias AshSDUI.Routes
  alias AshSDUI.Shell.Layer

  @reserved ["new", "edit"]

  @doc "Parses path segments into layers, or returns `{:error, :not_found}`."
  @spec parse(map, [String.t()]) :: {:ok, [Layer.t()]} | {:error, :not_found}
  def parse(_config, []), do: {:ok, []}

  def parse(config, ["_flow", name, step]) do
    with {:ok, flow} <- find_flow(config, name),
         {:ok, step} <- AshSDUI.Flow.step(flow, step) do
      root = Routes.collection_path(config, step.resource)

      {:ok,
       [
         %Layer{
           kind: :flow,
           flow: flow,
           step: step.name,
           resource: step.resource,
           mode: step.mode,
           path: Routes.join(config.base, "_flow/#{flow.name}/#{step.name}"),
           collection_path: root,
           record_path: root <> "/:id"
         }
       ]}
    else
      _ -> {:error, :not_found}
    end
  end

  def parse(config, ["_area", key]) do
    case AshSDUI.Shell.Navigation.find_area(config, key) do
      {:ok, area} -> {:ok, [area_layer(config, area)]}
      :error -> {:error, :not_found}
    end
  end

  def parse(config, ["_" <> name]) do
    case Enum.find(Map.get(config, :components, []), &match?({^name, _}, stringify_component(&1))) do
      {component_name, component} ->
        {:ok,
         [
           %Layer{
             kind: :component,
             component: component,
             path: Routes.join(config.base, "_#{component_name}"),
             title: Derive.humanize(component_name)
           }
         ]}

      nil ->
        {:error, :not_found}
    end
  end

  def parse(config, [slug | rest]) do
    case Routes.resolve(config, slug) do
      {:ok, resource} ->
        ctx = %{resource: resource, path: Routes.join(config.base, slug), scope: nil, pick: nil}
        collection(config, ctx, rest, [])

      :error ->
        {:error, :not_found}
    end
  end

  @doc "Returns the layer of an area's page."
  @spec area_layer(map, term) :: Layer.t()
  def area_layer(config, area) do
    %Layer{
      kind: :area,
      area: area,
      path: AshSDUI.Shell.Navigation.area_path(config, area),
      title: AshSDUI.Shell.Navigation.area_title(config, area)
    }
  end

  @doc "Returns the path one layer up: the parent layer, or the top layer's collection."
  @spec back_path([Layer.t()]) :: String.t() | nil
  def back_path([]), do: nil
  def back_path([%Layer{} = top]), do: top.collection_path

  def back_path(layers) do
    layers |> Enum.at(-2) |> Map.fetch!(:path)
  end

  @doc """
  Returns `{label, path}` for every relationship layer a record layer can push:
  served has_many, has_one, and belongs_to destinations.
  """
  @spec children(map, Layer.t()) :: [{String.t(), String.t()}]
  def children(config, %Layer{kind: kind, mode: :show, resource: resource} = layer)
      when kind in [:resource, :flow] do
    served = Routes.served_resources(config)
    base = String.replace(layer.record_path || layer.path, ":id", to_string(layer.id))

    resource
    |> navigable_relationships(served)
    |> Enum.map(&{Derive.humanize(&1.name), base <> "/#{&1.name}"})
  end

  def children(_config, _layer), do: []

  @doc "Returns `{label, path}` for every picker a form layer can push."
  @spec pickers(map, Layer.t()) :: [{String.t(), String.t()}]
  def pickers(config, %Layer{kind: :resource, mode: mode} = layer) when mode in [:new, :edit] do
    served = Routes.served_resources(config)

    layer.resource
    |> picker_relationships(mode, served)
    |> Enum.map(&{Derive.humanize(&1.name), layer.path <> "/#{&1.name}"})
  end

  def pickers(_config, _layer), do: []

  ## Grammar

  defp collection(_config, ctx, [], acc) do
    mode = if ctx.pick, do: :pick, else: :index
    done([layer(ctx, mode, ctx.path, nil) | acc])
  end

  defp collection(config, %{pick: nil} = ctx, ["new" | rest], acc) do
    if Derive.action_of_type(ctx.resource, :create) do
      form = layer(ctx, :new, ctx.path <> "/new", nil)
      form_tail(config, form, rest, [form | acc])
    else
      {:error, :not_found}
    end
  end

  defp collection(config, ctx, [id | rest], acc) when id not in @reserved do
    record = %{layer(ctx, :show, ctx.path <> "/" <> id, id) | pick: nil}
    record_tail(config, record, rest, [record | acc])
  end

  defp collection(_config, _ctx, _segments, _acc), do: {:error, :not_found}

  defp record_tail(_config, _record, [], acc), do: done(acc)

  defp record_tail(config, record, ["edit" | rest], acc) do
    if Derive.action_of_type(record.resource, :update) do
      edit = %{record | mode: :edit, path: record.path <> "/edit"}
      form_tail(config, edit, rest, [edit | acc])
    else
      {:error, :not_found}
    end
  end

  defp record_tail(config, record, [segment | rest], acc) do
    served = Routes.served_resources(config)

    case Enum.find(
           navigable_relationships(record.resource, served),
           &(to_string(&1.name) == segment)
         ) do
      nil ->
        {:error, :not_found}

      %{cardinality: :many} = relationship ->
        ctx = %{
          resource: relationship.destination,
          path: record.path <> "/" <> segment,
          scope: {relationship.destination_attribute, relationship.source_attribute},
          pick: nil
        }

        collection(config, ctx, rest, acc)

      relationship ->
        path = record.path <> "/" <> segment

        one = %Layer{
          resource: relationship.destination,
          mode: :show,
          via: relationship.name,
          path: path,
          collection_path: Routes.collection_path(config, relationship.destination),
          record_path: path
        }

        record_tail(config, one, rest, [one | acc])
    end
  end

  defp form_tail(_config, _form, [], acc), do: done(acc)

  defp form_tail(config, form, [segment | rest], acc) do
    served = Routes.served_resources(config)

    case Enum.find(
           picker_relationships(form.resource, form.mode, served),
           &(to_string(&1.name) == segment)
         ) do
      nil ->
        {:error, :not_found}

      relationship ->
        ctx = %{
          resource: relationship.destination,
          path: form.path <> "/" <> segment,
          scope: nil,
          pick: relationship.source_attribute
        }

        collection(config, ctx, rest, acc)
    end
  end

  defp layer(ctx, mode, path, id) do
    %Layer{
      resource: ctx.resource,
      mode: mode,
      id: id,
      scope: ctx.scope,
      pick: ctx.pick,
      path: path,
      collection_path: ctx.path,
      record_path: ctx.path <> "/:id"
    }
  end

  defp done(acc), do: {:ok, Enum.reverse(acc)}

  ## Relationships

  # many_to_many is deferred (FR-DS-D6).
  defp navigable_relationships(resource, served) do
    resource
    |> Ash.Resource.Info.public_relationships()
    |> Enum.filter(&(&1.type in [:has_many, :has_one, :belongs_to]))
    |> Enum.filter(&(&1.destination in served))
    |> Enum.reject(&(to_string(&1.name) in @reserved))
  end

  defp picker_relationships(resource, mode, served) do
    action = Derive.action_of_type(resource, if(mode == :new, do: :create, else: :update))
    accepted = (action && Map.get(action, :accept)) || []

    resource
    |> Ash.Resource.Info.public_relationships()
    |> Enum.filter(&(&1.type == :belongs_to and &1.source_attribute in accepted))
    |> Enum.filter(&(&1.destination in served))
  end

  defp find_flow(config, name) do
    config
    |> Map.get(:flows, [])
    |> Enum.map(&AshSDUI.Flow.fetch!/1)
    |> Enum.find(&(to_string(&1.name) == name))
    |> case do
      nil -> :error
      flow -> {:ok, flow}
    end
  end

  defp stringify_component({name, component}) when is_atom(name),
    do: {to_string(name), component}

  defp stringify_component(_resource_component), do: nil
end
