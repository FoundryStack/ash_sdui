defmodule AshSDUI.Sections do
  @moduledoc """
  Card and form layout from `ui_section` and `ui_tab` (FR-DS-39).

  Fields in no section form an untitled group first. On the card, sections no tab lists
  come next, always shown; then a tab bar, and the active tab (`?tab=name`, the first by
  default) shows its sections, or the rows of its `related` relationship with the screen
  intents it names. A form shows every section in declared order, without tabs.
  """

  alias AshSDUI.Declaration
  alias AshSDUI.I18n

  @type group :: %{name: atom | nil, label: String.t() | nil, fields: [map]}
  @type tab :: %{
          name: atom,
          label: String.t(),
          related: atom | nil,
          intents: [atom],
          groups: [group],
          active?: boolean
        }
  @type card :: %{head: [group], tabs: [tab], active: tab | nil}

  @doc "The card layout of `ui` for its show `fields`, or nil when it declares none."
  @spec card(module, [map], map) :: card | nil
  def card(ui, fields, params) do
    %{sections: sections, tabs: tabs} = Declaration.for_module(ui)

    if sections == [] and tabs == [] do
      nil
    else
      groups = Map.new(sections, &{&1.name, group(&1, fields)})
      tabbed = tabs |> Enum.flat_map(& &1.sections) |> MapSet.new()
      active = active_tab(tabs, params)

      tabs =
        Enum.map(tabs, fn tab ->
          %{
            name: tab.name,
            label: I18n.app(tab.label) || labelize(tab.name),
            related: tab.related,
            intents: tab.intents,
            groups: tab.sections |> Enum.map(&Map.fetch!(groups, &1)) |> non_empty(),
            active?: tab.name == active.name
          }
        end)

      head =
        [rest(sections, fields) | for(s <- sections, s.name not in tabbed, do: groups[s.name])]

      %{head: non_empty(head), tabs: tabs, active: Enum.find(tabs, & &1.active?)}
    end
  end

  @doc "The form groups of `ui` for its form `fields`: one untitled group without sections."
  @spec form_groups(module | nil, [map]) :: [group]
  def form_groups(nil, fields), do: [%{name: nil, label: nil, fields: fields}]

  def form_groups(ui, fields) do
    sections =
      if Code.ensure_loaded?(ui) and function_exported?(ui, :spark_dsl_config, 0),
        do: Declaration.for_module(ui).sections,
        else: []

    case sections do
      [] -> [%{name: nil, label: nil, fields: fields}]
      sections -> non_empty([rest(sections, fields) | Enum.map(sections, &group(&1, fields))])
    end
  end

  @doc "Relationships the show view loads: the active tab's `related`, if any."
  @spec loads(module, atom, map) :: [atom]
  def loads(ui, :show, params) do
    case active_tab(Declaration.for_module(ui).tabs, params) do
      %{related: related} when not is_nil(related) -> [related]
      _other -> []
    end
  end

  def loads(_ui, _mode, _params), do: []

  defp active_tab([], _params), do: nil

  defp active_tab([first | _] = tabs, params) do
    wanted = params["tab"] || params[:tab]
    Enum.find(tabs, first, &(to_string(&1.name) == wanted))
  end

  defp group(section, fields) do
    by_name = Map.new(fields, &{&1.name, &1})

    %{
      name: section.name,
      label: I18n.app(section.label) || labelize(section.name),
      fields: section.fields |> Enum.map(&by_name[&1]) |> Enum.reject(&is_nil/1)
    }
  end

  defp rest(sections, fields) do
    placed = sections |> Enum.flat_map(& &1.fields) |> MapSet.new()
    %{name: nil, label: nil, fields: Enum.reject(fields, &MapSet.member?(placed, &1.name))}
  end

  defp non_empty(groups), do: Enum.reject(groups, &(&1.fields == []))

  defp labelize(name), do: name |> to_string() |> String.replace("_", " ") |> String.capitalize()
end
