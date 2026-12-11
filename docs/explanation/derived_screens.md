# Derived Screens

Status: draft design, 2026-12-11. Owner goal: an ordinary resource screen should
cost zero code. AshSDUI derives the UI declaration from Ash introspection,
recipes describe repeated patterns once, and the `sdui` DSL is reserved for what
is actually unique.

## Practices this design follows

- **One source of truth.** The Ash resource already states attributes, types,
  identities, actions, arguments, relationships, and policies. AshSDUI reads
  them rather than asking for a second copy. The effective UI declaration is
  computed in one place, `AshSDUI.Declaration`. `AshSDUI.Resource.Info` is its
  only reader, so every existing consumer (`AshSDUI.View`, `AshSDUI.Form`,
  `AshSDUI.Intent`, components) sees the same merged answer.
- **Derive over declare.** If a value can be computed from the resource, it is
  computed. Labels, order, widgets, search fields, views, and intents all
  default from introspection. Declarations only state differences.
- **Remove over toggle.** Derivation is not behind a `derive?: true` flag. It is
  how declarations are built. You opt a field out with `hidden: true` and a
  resource out with the router's `except:`. There is no global switch to turn
  derivation back off.
- **Hermetic tests.** Derivation is a pure function of
  `(resource, recipes, gettext backend)`. Tests pass recipes explicitly to
  `AshSDUI.Declaration.build/2` and use fixture resources and fixture Spark
  extensions from `test/support`. Tests never depend on optional ecosystem
  packages or on global app env set by other tests.

## Layers, lowest precedence first

1. **Derived**: `AshSDUI.Declaration.Derive` reads the resource.
2. **Recipes**: app-registered `AshSDUI.Recipe` modules that match the resource
   by Ash extension or by predicate, applied in config order.
3. **Declared**: the inline `sdui` section or a standalone UI module
   (`use AshSDUI.Resource.Standalone`).

Merging is by entity key: field and intent `name`, view `name`, nested form
`relationship`, query `name`. A declared value that is `nil` (unset) keeps the
lower layer's value. A declared value that is set wins. Declared entities with no
derived counterpart (for example a `cover_id` picker argument, or a custom
`ui_intent :export`) are kept. Each merged entity records its provenance in
`source` (`:derived`, `{:recipe, module}`, or `:declared`) so screens stay
inspectable.

To make "unset" distinguishable, the DSL no longer defaults `order`, `hidden`,
`filter?`, `sortable?`, `badge?`, `style`, `requires_actor?`, or
`collapsed_by_default?`. The merge fills the old defaults after layering, so
consumers still see `0`, `false`, and `:secondary`.

## Functional requirements

| Id | Requirement |
| --- | --- |
| FR-DS-1 | With no UI module, `AshSDUI.View.resolve(Resource, mode)` works for every Ash resource and yields fields, views, intents, query, and nested forms derived from introspection. |
| FR-DS-2 | A UI module or inline `sdui` section merges over the derived declaration per key and does not replace it. |
| FR-DS-3 | Fields: public, non-primary-key, non-sensitive attributes in definition order. Labels come from `label`, then `label_key` via gettext, then the attribute description, then the humanized name. When a gettext backend is configured (`sdui` section or `config :ash_sdui, gettext_backend:`), the humanized label becomes the msgid. Widgets come from types (`:boolean` -> checkbox, datetime types -> datetime, `one_of` atoms -> select). |
| FR-DS-4 | Query: one `:default` `ui_query`. Search uses string attributes and string identity keys. Sort uses scalar attributes. Filters use boolean, atom, and identity attributes. Fields mark `filter?` and `sortable?` to match. |
| FR-DS-5 | Views: `:index` and `:show` on the primary read, `:new` on the primary create, `:edit` on the primary update. A view whose action is missing is not derived, so read-only resources get no form. Titles are derived from the resource name. |
| FR-DS-6 | Intents from actions. Primary create -> toolbar `:create` opening `:new`. Read -> row `:show`. Primary update -> row `:update` opening `:edit`. Primary destroy -> row `:destroy` with confirmation. Other public update/destroy actions without required input -> row `{:ash_action, name}`. Generic actions without required arguments -> toolbar `{:ash_action, name}`. Actions that need input are skipped until a declared form exists. |
| FR-DS-7 | Relationships: accepted `belongs_to` source attributes become select pickers. Id-typed managed-relationship arguments of the primary create/update become pickers. Map-typed managed-relationship arguments become nested forms. A nested form never shows the foreign key back to its parent. |
| FR-DS-8 | Policies: on resources with `Ash.Policy.Authorizer`, an intent that backs an Ash action is dropped from the resolved view when `Ash.can?` says the context actor cannot run it. Execution is still enforced by Ash. |
| FR-DS-9 | Recipes: `AshSDUI.Recipe` behaviour (`match?/1`, `contribute/2`). `use AshSDUI.Recipe, extensions: [...]` matches by Ash extension. Apps register recipes with `config :ash_sdui, recipes: [...]`. A recipe can add, change, or remove fields, intents, views (including `recipe:`/`layout: :sdui`), queries, and nested forms. |
| FR-DS-10 | Screen targets: derived intents target `{:screen, mode}`. `View.resolve/3` turns them into `{:navigate, path}` from `:base_path`, which defaults to `AshSDUI.Routes.base_path/1`. |
| FR-DS-11 | One generic LiveView, `AshSDUI.ResourceLive`, serves index/show/new/edit for any resource from router session data. |
| FR-DS-12 | `ash_sdui_routes` router macro: `ash_sdui_routes MyApp.Blog` or `ash_sdui_routes [Post, Comment]` mounts `/<slug>`, `/<slug>/new`, `/<slug>/:id`, `/<slug>/:id/edit` per resource. `except:` opts resources out, `ui:` picks a UI module per resource, and `live:` swaps in a unique LiveView. The router takes no compile-time dependency on resources: routes are per-domain catch-alls resolved at mount. |
| FR-DS-13 | Row `{:ash_action, name}` intents run on the row record (update/destroy) or as a generic action, with the context actor and tenant, then refresh the view. |

Deferred, recorded so they are not mistaken for done:

- FR-DS-D1 bulk intents (selection-scoped update/destroy)
- FR-DS-D2 built-in recipes for AshStateMachine and AshArchival. They are
  documented as recipe examples and need those packages in the test matrix
  before shipping.
- FR-DS-D3 has_many lists on detail screens
- FR-DS-D4 action-input forms for intents whose action needs arguments
- FR-DS-D5 tree list recipe

## What a product writes now

```elixir
# router.ex
scope "/admin" do
  pipe_through :browser
  ash_sdui_routes MyApp.Blog, except: [MyApp.Blog.AuditLog], ui: %{MyApp.Blog.Post => MyApp.UI.PostUI}
end
```

Ordinary resources need nothing else. A UI module states only what differs:

```elixir
defmodule MyApp.UI.PostUI do
  use AshSDUI.Resource.Standalone

  sdui do
    for_resource MyApp.Blog.Post
    ui_field :body, widget: :textarea
    ui_field :internal_note, hidden: true
  end
end
```

Repeated patterns go into a recipe once:

```elixir
defmodule MyApp.UI.Recipes.Archival do
  use AshSDUI.Recipe, extensions: [AshArchival.Resource]

  @impl true
  def contribute(declaration, _resource) do
    declaration
    |> AshSDUI.Declaration.put_field(:archived_at, hidden: true)
    |> AshSDUI.Declaration.put_intent(:archive, placement: :row, style: :destructive)
  end
end

# config/config.exs
config :ash_sdui, recipes: [MyApp.UI.Recipes.Archival]
```

Unique screens keep the existing ladder: `view ... layout: :sdui` plus a layout
recipe, `recipe_overrides`, or a full LiveView passed through `live:`.

## Caching

`AshSDUI.Declaration.for_module/1` caches the merged declaration in
`:persistent_term` under the module, its BEAM md5, the configured recipe list,
and the gettext backend. A recompiled module or changed config gets a fresh
entry. Runtime-dependent work (policies, gettext lookups, base paths) stays in
`View.resolve/3` and is never cached.
