defmodule AshSDUI.Shell.Layer do
  @moduledoc """
  One layer of the shell's stack: a view of one resource, a registered
  component, a step of a declared flow, or the page of a menu area.

  Layers are parsed from the URL by `AshSDUI.Shell.Path` and are plain data:

    * `kind` - `:resource`, `:component`, `:flow`, or `:area` (with `area`)
    * `resource`, `mode` (`:index`, `:show`, `:new`, `:edit`, `:pick`), `id`
    * `via` - the to-one relationship of the parent layer this record comes from
    * `scope` - `{destination_attribute, source_attribute}`: the parent
      relationship keys that scope a collection, preset a new record, and
      verify a child record
    * `pick` - the source attribute a pick layer sets on the form below it
    * `path`, `collection_path`, `record_path` - where this layer lives and
      where its screen intents point (`record_path` may contain `:id`)
    * `assigns` - the loaded runtime assigns, set by `AshSDUI.Shell`
  """

  defstruct kind: :resource,
            resource: nil,
            mode: nil,
            id: nil,
            via: nil,
            scope: nil,
            pick: nil,
            path: nil,
            collection_path: nil,
            record_path: nil,
            component: nil,
            flow: nil,
            step: nil,
            area: nil,
            title: nil,
            assigns: nil

  @type t :: %__MODULE__{
          kind: :resource | :component | :flow | :area,
          resource: module | nil,
          mode: :index | :show | :new | :edit | :pick | nil,
          id: String.t() | nil,
          via: atom | nil,
          scope: {atom, atom} | nil,
          pick: atom | nil,
          path: String.t(),
          collection_path: String.t() | nil,
          record_path: String.t() | nil,
          component: {module, atom} | nil,
          flow: AshSDUI.Flow.t() | nil,
          step: atom | nil,
          area: term,
          title: String.t() | nil,
          assigns: map | nil
        }
end
