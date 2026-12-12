defmodule AshSDUI.Shell.Layer do
  @moduledoc """
  One layer of the shell's stack: a view of one resource, a registered
  component, or a step of a declared flow.

  Layers are parsed from the URL by `AshSDUI.Shell.Path` and are plain data:

    * `kind` - `:resource`, `:component`, or `:flow`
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
            title: nil,
            assigns: nil

  @type t :: %__MODULE__{
          kind: :resource | :component | :flow,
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
          title: String.t() | nil,
          assigns: map | nil
        }
end
