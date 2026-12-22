defmodule AshSDUI.Resource.UiIntent do
  @moduledoc false
  defstruct [
    :name,
    :style,
    :label,
    :label_key,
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
    :action,
    :hidden,
    :source,
    :available_when,
    :unavailable,
    :forbidden,
    :unavailable_reason,
    :__spark_metadata__
  ]

  @type t :: %__MODULE__{
          name: atom,
          style: atom | nil,
          label: String.t() | nil,
          label_key: String.t() | nil,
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
          action: atom | nil,
          hidden: boolean | nil,
          source: AshSDUI.Declaration.source() | nil,
          available_when: term,
          unavailable: :disable | :hide,
          forbidden: :disable | :hide | nil,
          unavailable_reason: String.t() | nil,
          __spark_metadata__: any
        }
end

defmodule AshSDUI.Resource.View do
  @moduledoc false
  defstruct [
    :name,
    :recipe,
    :action,
    :read_action,
    :layout,
    :title,
    :empty_state,
    :query,
    :refresh,
    :workflow,
    :source,
    :optimistic_lock,
    :grid,
    :tree,
    :reorder,
    :lines,
    :report,
    :__spark_metadata__
  ]

  @type t :: %__MODULE__{
          name: atom,
          recipe: atom | nil,
          action: atom | nil,
          read_action: atom | nil,
          layout: atom | nil,
          title: String.t() | nil,
          empty_state: String.t() | nil,
          query: atom | nil,
          refresh: term,
          workflow: term,
          source: AshSDUI.Declaration.source() | nil,
          optimistic_lock: atom | keyword | nil,
          grid: module | AshSDUI.Grid.t() | nil,
          tree: keyword | nil,
          reorder: keyword | nil,
          lines: [[atom]] | nil,
          report: keyword | nil,
          __spark_metadata__: any
        }

  def transform(%__MODULE__{grid: grid} = view) when is_list(grid) do
    {:ok, %{view | grid: AshSDUI.Grid.new!(grid)}}
  rescue
    error in ArgumentError -> {:error, Exception.message(error)}
  end

  def transform(view), do: {:ok, view}
end

defmodule AshSDUI.Resource.UiField do
  @moduledoc false
  defstruct [
    :name,
    :label,
    :label_key,
    :icon,
    :hidden,
    :order,
    :widget,
    :relationship,
    :option_label,
    :option_value,
    :prompt,
    :read_action,
    :option_filter,
    :option_sort,
    :field_component,
    :show?,
    :index?,
    :form?,
    :filter?,
    :sortable?,
    :format,
    :empty_state,
    :warning,
    :badge?,
    :binding,
    :source,
    :visible_when,
    :editable_when,
    :required_when,
    :__spark_metadata__
  ]

  @type t :: %__MODULE__{
          name: atom,
          label: String.t() | nil,
          label_key: String.t() | nil,
          icon: String.t() | nil,
          hidden: boolean,
          order: non_neg_integer,
          widget:
            :text_input
            | :textarea
            | :email
            | :number
            | :checkbox
            | :date
            | :datetime
            | :select
            | :multiselect
            | nil,
          relationship: atom | nil,
          option_label: atom | nil,
          option_value: atom | nil,
          prompt: String.t() | nil,
          read_action: atom | nil,
          option_filter: term,
          option_sort: term,
          field_component: module | nil,
          show?: boolean,
          index?: boolean,
          form?: boolean,
          filter?: boolean,
          sortable?: boolean,
          format: atom | nil,
          empty_state: String.t() | nil,
          badge?: boolean,
          binding: atom | nil,
          source: AshSDUI.Declaration.source() | nil,
          visible_when: term,
          editable_when: term,
          required_when: term,
          __spark_metadata__: any
        }
end

defmodule AshSDUI.Resource.UiNestedForm do
  @moduledoc false
  defstruct [
    :relationship,
    :label,
    :label_key,
    :style,
    :allow_add?,
    :allow_remove?,
    :allow_sort?,
    :collapsed_by_default?,
    :interaction_mode,
    :order,
    :source,
    :line_items,
    :__spark_metadata__
  ]

  @type t :: %__MODULE__{
          relationship: atom,
          label: String.t() | nil,
          label_key: String.t() | nil,
          style: :single | :list | :line_items | nil,
          allow_add?: boolean | nil,
          allow_remove?: boolean | nil,
          allow_sort?: boolean | nil,
          collapsed_by_default?: boolean,
          interaction_mode:
            :pick_existing
            | :create_inline
            | :update_inline
            | :create_or_update_inline
            | :relate_and_update
            | :many_to_many_with_join
            | nil,
          order: non_neg_integer,
          source: AshSDUI.Declaration.source() | nil,
          line_items: keyword | nil,
          __spark_metadata__: any
        }
end

defmodule AshSDUI.Resource.UiBinding do
  @moduledoc false
  defstruct [
    :name,
    :source,
    :many?,
    :query,
    :default,
    :refresh,
    :update,
    :__spark_metadata__
  ]

  @type t :: %__MODULE__{
          name: atom,
          source: term,
          many?: boolean | nil,
          query: atom | nil,
          default: term,
          refresh: term,
          update: term,
          __spark_metadata__: any
        }
end

defmodule AshSDUI.Resource.UiQuery do
  @moduledoc false
  defstruct [
    :name,
    :search,
    :search_action,
    :sort,
    :filters,
    :default_sort,
    :default_limit,
    :archived,
    :totals,
    :source,
    :__spark_metadata__
  ]

  @type t :: %__MODULE__{
          name: atom,
          search: [atom] | nil,
          search_action: atom | {atom, atom} | nil,
          sort: [atom] | nil,
          filters: [atom] | nil,
          default_sort: atom | [atom | {atom, atom}] | nil,
          default_limit: pos_integer | nil,
          archived: keyword | nil,
          totals: keyword | nil,
          source: AshSDUI.Declaration.source() | nil,
          __spark_metadata__: any
        }
end

defmodule AshSDUI.Resource.UiBulkAction do
  @moduledoc false
  defstruct [
    :name,
    :action,
    :label,
    :label_key,
    :style,
    :confirm,
    :input,
    :source,
    :__spark_metadata__
  ]

  @type t :: %__MODULE__{
          name: atom,
          action: atom,
          label: String.t() | nil,
          label_key: String.t() | nil,
          style: atom,
          confirm: boolean | String.t(),
          input: map,
          source: AshSDUI.Declaration.source() | nil,
          __spark_metadata__: any
        }
end

defmodule AshSDUI.Resource.UiTransitions do
  @moduledoc false
  defstruct [:only, :placement, :style, except: [], __spark_metadata__: nil]

  @type t :: %__MODULE__{
          only: [atom] | nil,
          except: [atom],
          placement: atom | nil,
          style: atom | nil,
          __spark_metadata__: any
        }
end

defmodule AshSDUI.Resource.UiSection do
  @moduledoc false
  defstruct [:name, :label, fields: [], __spark_metadata__: nil]

  @type t :: %__MODULE__{name: atom, label: String.t() | nil, fields: [atom]}
end

defmodule AshSDUI.Resource.UiTab do
  @moduledoc false
  defstruct [:name, :label, :related, sections: [], intents: [], __spark_metadata__: nil]

  @type t :: %__MODULE__{
          name: atom,
          label: String.t() | nil,
          related: atom | nil,
          sections: [atom],
          intents: [atom]
        }
end
