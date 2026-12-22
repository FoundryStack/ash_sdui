# Derived Screens

Status: draft design, 2026-12-11, second revision. Owner goal: an ordinary
resource screen costs zero code, repeated patterns are written once as recipes,
and unique screens stay declarative. This revision adds: one shell LiveView
behind one route, URLs as stacks of layers, cross-screen flows as data, and
navigation, docs, and UI tests derived from the same declarations.

## Practices this design follows

- **One source of truth.** The Ash resource already states attributes, types,
  identities, actions, arguments, relationships, policies, and (with extensions)
  state machines. AshSDUI reads them instead of asking for a second copy. The
  effective UI declaration is computed in one place, `AshSDUI.Declaration`, and
  the served screen set is computed in one place, the `ash_sdui_routes` config.
  Menus, breadcrumbs, path helpers, docs tables, and screen tests all read that
  config. There is no navigation registry and no hand-written screen docs.
- **Derive over declare.** If a value can be computed from the resource, it is
  computed: labels, order, widgets, search, views, intents, child layers,
  pickers, "create based on" flows, menu sections. Declarations state only
  differences.
- **Remove over toggle.** Derivation is not behind a flag. The per-resource
  route set and `AshSDUI.ResourceLive` from the first revision are removed, not
  kept beside the shell. Opting out is `except:` or `hidden: true`.
- **Data over code.** Layers, flows, presentations, and registered components are
  plain data (structs, tuples, keyword lists). Each escape level is still data
  that the shell interprets. Nothing generates a LiveView module per screen.
- **Hermetic tests.** Derivation, path parsing, navigation, and flows are pure
  functions of `(config, declarations, context)`. Tests pass recipes explicitly,
  use fixture resources and fixture Spark extensions from `test/support`
  (including a stand-in `state_machine` section), and never depend on optional
  packages or on global app env set by other tests.
- **Measure, don't claim.** Efficiency is a set of expectations checked by a
  benchmark test (`test/ash_sdui/shell_benchmark_test.exs`). The test emits
  numbers. This document records expectations, not results.

## Escape levels

All levels are data the shell reads. Use the lowest one that describes the
screen.

| Level | What you write | Where |
| --- | --- | --- |
| 0 derive | nothing | Ash resource |
| 1 recipe | once per pattern: `AshSDUI.Recipe` | `config :ash_sdui, recipes:` |
| 2 declare | only what differs: `sdui` DSL, `recipe_overrides` | UI module, `ui:` option |
| 3 layout | a `layout: :sdui` recipe composing `AshSDUI.Layout.Node` trees (UI nodes are Ash data) | recipe module |
| 4 component | a registered HEEx function component for one layer | `components:` option |
| 5 LiveView | a full LiveView for a flow that is mostly bespoke events | `live:` option |

Levels 0 to 4 run inside the shell without a remount. Level 5 is a separate
route and leaves the shell.

## Entry point: alternatives

| Option | Router lines | Processes per tab | Navigation between screens | Compile deps | Verdict |
| --- | --- | --- | --- | --- | --- |
| A. Routes per resource and mode (first revision) | 1 macro, 4 routes per call | 1 | `push_navigate`: new LiveView mount, new process, full render | none | removed |
| B. One shell LiveView behind one catch-all route | 1 macro, 1 route | 1 | `push_patch`: `handle_params` in the same process, diff only | none (router); path helpers depend on resources | **chosen** |
| C. No router: a Plug in the endpoint or `live_render` from a controller | 0 | 1 | not routable: `push_patch` needs a router route for the LiveView, so every navigation is a full HTTP request | none | rejected |
| D. A generated LiveView module per resource | 1 macro | 1 | `push_navigate` | router depends on every resource | rejected |

"Without a router" (C) was evaluated. Phoenix LiveView resolves `push_patch`
and `live_redirect` targets through the router, and the app's auth pipeline
(`pipe_through`) lives there too. Bypassing the router loses live navigation
and puts auth in a second place. One line in the router scope is the minimum
that keeps both. The router keeps its auth pipeline and that one line:

```elixir
scope "/admin" do
  pipe_through [:browser, :require_user]
  ash_sdui_routes MyApp.Shop
end
```

## URL as a stack of layers

The path after the scope is parsed into layers. Each layer is a view of one
resource. Each layer after the first is bound to its parent through an Ash
relationship. Parsing and formatting are pure (`AshSDUI.Shell.Path`).

| Segments | Layer pushed | Mode |
| --- | --- | --- |
| `/orders` | collection of a served resource | `:index` |
| `/orders/new` | create form | `:new` |
| `/orders/ID` | record | `:show` |
| `/orders/ID/edit` | update form | `:edit` |
| `…/ID/lines` (to-many relationship) | related records, scoped by the relationship | `:index` |
| `…/ID/lines/new` | create form, parent key preset and hidden | `:new` |
| `…/ID/lines/LID` | related record | `:show` |
| `…/ID/customer` (to-one relationship) | the related record | `:show` |
| `…/ID/edit/product` (picker field of the form below) | destination collection to pick from | `:pick` |
| `…/edit/product/PID` | drill into a candidate | `:show` |
| `/_flow/checkout/STEP` | step of a declared flow | step's mode |

Rules:

- `new` and `edit` are reserved segments. A relationship named `new` or `edit`
  is not addressable as a layer.
- A relationship segment pushes a layer only if the destination resource is
  served (`except:` removes it everywhere, including as a child).
- has_many and has_one layers are scoped by `destination_attribute ==
  parent.source_attribute`. belongs_to layers load the parent's related record.
  many_to_many layers are deferred (FR-DS-D6).
- Back pops one layer: the parent path is the path with the last layer's
  segments removed. Breadcrumbs are the layer list.

### Layer reuse

The shell keeps the previous stack. On `handle_params` it compares layer keys
(path prefix plus mode). Layers whose key did not change are reused as-is,
including unsaved form state. Only new layers load. The top layer is the only
interactive one (events, forms, row actions). Ancestors are rendered as context
and navigate by links. A picker therefore sees its parent form snapshot. Picking
a row pops the picker, restores the form snapshot, and sets the field. Nothing
is reloaded.

### Presentation

How the stack renders is a layout choice: `presentation:` on the router call
(`:stack` default, `:panes`, `:drawer`, `:miller`, `:panorama`).
`presentations: %{Resource => :miller}` overrides it per top resource. The same
layer data renders in every presentation. Only the wrapping component changes
(`AshSDUI.Components.LayerStack`). A Metro-style panorama is a horizontal strip
of all layers with the top layer in focus. Miller columns show the last three
layers side by side. Panes show parent and top. A drawer shows the top layer
over its parent.

## Cross-screen flows as data

1. **Derived "create based on".** For a served resource B whose primary create
   accepts `X_id` of a `belongs_to :X, A` relationship, the show screen of A
   gets an intent "New b" with target `{:screen, {:based_on, B, :X_id}}`. If A
   has a to-many relationship to B, the intent opens the child layer
   `…/a/ID/bs/new`. Otherwise it opens `/bs/new?X_id=ID`. Query params that
   name accepted attributes prefill any `:new` form.
2. **Derived transitions.** The built-in recipe `AshSDUI.Recipe.StateMachine`
   matches resources with a `state_machine` DSL section (AshStateMachine or any
   extension with the same section shape). It marks the state attribute as a
   badge filter and gives each transition action a row intent visible only when
   the record's state is in the transition's `from` list
   (`visible_when: {:record, :state, [...]}`).
3. **Declared flows.** For wizards: `AshSDUI.Flow` steps as data, registered
   with `flows: [MyApp.Flows.Checkout]`. Each step names a resource, a mode, and
   values carried from earlier steps (`carry: [order_id: {:step, :order, :id}]`).
   The path `/_flow/checkout/STEP` with `?f[order]=ID` holds the progress.
   Saving a step patches to the next one. The flow is a URL, so it survives
   reloads and can be linked.

## Navigation, docs, and tests derived from the same config

- `AshSDUI.Shell.Navigation.menu(config, context)`: domain = section (title
  from the domain's description or its humanized name), resource = item, in
  domain order. Items whose read action the actor cannot run (`Ash.can?` on
  resources with `Ash.Policy.Authorizer`) are hidden.
- `screens: %{Resource => [path: "files", title: "Files", area: :documents, key: "files"]}`
  on `ash_sdui_routes` overrides the derived path segment, list and menu title,
  menu area (default: the domain) and screen key (default: the path).
- `AshSDUI.Shell.Navigation.breadcrumbs(layers)`: one crumb per layer.
- `use AshSDUI.Paths, router: MyAppWeb.Router`: compile-time path helpers for
  every served resource (`orders_path/0`, `order_path/1`, `new_order_path/0`,
  `edit_order_path/1`, `order_lines_path/1`). A call to a helper of a resource
  that is not served is an undefined-function compile warning. This replaces
  `~p` per screen.
- `AshSDUI.Shell.Docs.markdown(config)`: one table per domain (screen, path,
  fields, intents, children). Generate it in CI. Don't commit it by hand.
- `use AshSDUI.ScreenTest, router: MyAppWeb.Router`: one generated test per
  served resource and derived mode that mounts the screen through the shell.

## Worked examples

Each example lists what is derived, what is a recipe, and what is declared.
"Declared" is the whole per-screen cost.

### 1. Customer order -> payment -> shipment -> invoice

Resources: `Order` (AshStateMachine `pending -> paid -> shipped -> invoiced`,
`has_many :payments`, `has_many :shipments`, `has_one :invoice`), `Payment`,
`Shipment`, and `Invoice`, each with `belongs_to :order`.

| URL | Layers |
| --- | --- |
| `/orders` | Order index |
| `/orders/O1` | Order show: transition intents for `pending`, "New payment" |
| `/orders/O1/payments/new` | Order show -> Payment new (`order_id` preset) |
| `/orders/O1/shipments/S1` | Order show -> Shipment show |
| `/orders/O1/invoice` | Order show -> Invoice show |

- Derived: the four screen sets, child layers, the "New payment/shipment/
  invoice" based-on intents on Order show, `order_id` presets, and menu items.
- Recipe (once per app): `AshSDUI.Recipe.StateMachine` gives state badges and
  transition intents by `from` state.
- Declared: nothing. Optional: a `Checkout` flow
  `[order: {Order, :new}, payment: {Payment, :new, carry: [order_id: {:step, :order, :id}]}]`
  when the business wants a guided path instead of free navigation.

### 2. Document with a line table and a product picker

Resources: `Invoice has_many :lines`, `Line belongs_to :product` (accepted
`product_id`), `Product`.

| URL | Layers |
| --- | --- |
| `/invoices/I1/lines/L1/edit` | Invoice show -> Line edit |
| `/invoices/I1/lines/L1/edit/product` | Invoice show -> Line edit -> Product pick |
| `/invoices/I1/lines/L1/edit/product/P7` | … -> Product pick -> Product show (drill) |

Back from P7 pops to the pick list. Picking a row pops to Line edit with
`product_id` set and the unsaved line values intact from the snapshot.

- Derived: line table as a child layer, product picker field (belongs_to
  source attribute), pick layer, drill and back.
- Recipe: none.
- Declared: nothing. Optional: `presentation: :miller` for this domain.

### 3. Folder tree with a side panel of files

Resources: `Folder belongs_to :parent, Folder`, `has_many :children, Folder`,
`has_many :files, File`.

| URL | Layers |
| --- | --- |
| `/folders/F1/children/F2/children/F3/files` | Folder -> Folder -> Folder -> Files |

- Derived: every level is a has_many child layer. Depth is just path length.
- Recipe: `presentations: %{Folder => :miller}` or a tree recipe (FR-DS-D5)
  that renders the self-referential `children` relationship as one tree layer
  with files in a side pane.
- Declared: nothing per folder screen.

### 4. Register report with filters and drill-down

Resources: `StockMove` (read-only register: primary read only, `belongs_to
:document, Receipt`), `Receipt has_many :lines`.

| URL | Layers |
| --- | --- |
| `/stock_moves?filters[warehouse]=W1&sort=-posted_at` | register index |
| `/stock_moves/M9/document` | move show -> Receipt show |
| `/stock_moves/M9/document/lines/L2` | … -> Receipt line show |

- Derived: read-only means no form and no write intents. Filters come from
  atom, boolean, and identity attributes. Drill-down layers come from
  relationships.
- Recipe: a read-only recipe (predicate: no create action) that switches the
  index view to a `layout: :sdui` report recipe with totals.
- Declared: an aggregate or calculation on the resource for totals, which is Ash
  domain code rather than UI code.

### 5. Dashboard of metrics with links into lists

| URL | Layers |
| --- | --- |
| `/_dashboard` | dashboard (registered component) |
| `/orders?filters[state]=pending` | Order index, filtered |

- Derived: menu, list links (`orders_path/0` plus query params), and filter
  query params.
- Recipe: none.
- Declared: the dashboard itself is unique: a `layout: :sdui` layout of metric
  nodes with `ui_binding`s, or a registered component
  (`components: [{:dashboard, {MyAppWeb.Dashboard, :render}}]`). Its links are
  path helpers, not hand-written strings.

## Efficiency expectations (to measure)

`test/ash_sdui/shell_benchmark_test.exs` drives the shell through a scripted
navigation (index -> show -> child index -> child show -> back -> back) and
reports per step:

| Metric | Expectation to check |
| --- | --- |
| LiveView processes | the same pid for every step, no new process |
| `mount/3` calls | 1 for the whole script |
| layers loaded per step | 1 for push, 0 for back |
| layers reused per step | stack depth minus loaded |
| rendered bytes per step | reported, no threshold yet |

Layer loads are reported by the telemetry event `[:ash_sdui, :shell, :navigate]`
(`%{loaded: n, reused: n, depth: n}`). The wire diff size needs a running
endpoint and is measured in the demo app (FR-DS-D7). Results go into
`docs/plan.md` after a run, not into this document.

## Layers of the declaration, lowest precedence first

1. **Derived**: `AshSDUI.Declaration.Derive` reads the resource.
2. **Recipes**: app-registered `AshSDUI.Recipe` modules that match the resource
   by Ash extension or by predicate, applied in config order.
3. **Declared**: the inline `sdui` section or a standalone UI module.

Merging is by entity key. A declared `nil` keeps the lower layer's value. Each
merged entity records its provenance in `source` (`:derived`,
`{:recipe, module}`, `:declared`). The DSL no longer defaults `order`,
`hidden`, `filter?`, `sortable?`, `badge?`, `style`, `requires_actor?`, or
`collapsed_by_default?`. The merge fills those defaults after layering.

## Functional requirements

| Id | Requirement |
| --- | --- |
| FR-DS-1 | With no UI module, `AshSDUI.View.resolve(Resource, mode)` works for every Ash resource and yields fields, views, intents, query, and nested forms derived from introspection. |
| FR-DS-2 | A UI module or inline `sdui` section merges over the derived declaration per key and does not replace it. |
| FR-DS-3 | Fields: public, non-primary-key, non-sensitive attributes in definition order. Labels: `label`, `label_key` via gettext, attribute description, humanized name. Widgets come from types. |
| FR-DS-4 | Query: one `:default` `ui_query` with search, sort, and filters derived from attribute types and identities. |
| FR-DS-5 | Views: `:index`/`:show` on the primary read, `:new` on the primary create, `:edit` on the primary update. Read-only resources get no form. |
| FR-DS-6 | Intents from actions (create toolbar, show/update/destroy row, other no-input actions in place). |
| FR-DS-7 | Relationships: belongs_to source attributes and id-typed managed arguments become pickers. Map-typed managed arguments become nested forms. |
| FR-DS-8 | Policies hide intents the actor cannot run. Ash still enforces execution. |
| FR-DS-9 | Recipes: `AshSDUI.Recipe` (`match?/1`, `contribute/2`), by extension or predicate, from `config :ash_sdui, recipes:`. |
| FR-DS-10 | `{:screen, mode}` targets resolve against the layer's collection path. In the shell they become `{:patch, path}`. |
| FR-DS-11 | (revised) `AshSDUI.ResourceLive` is removed. `AshSDUI.Shell` is the one generic LiveView. |
| FR-DS-12 | (revised) `ash_sdui_routes sources, opts` emits exactly one `live "/*ash_sdui_path"` route plus any `live:` unique routes before it. Options: `except:`, `ui:`, `live:`, `components:`, `flows:`, `presentation:`, `presentations:`. |
| FR-DS-13 | No-input row actions run in place on the record. |
| FR-DS-14 | Shell navigation: every in-shell link and screen intent is a `push_patch`. The shell mounts once per tab and resolves each path in `handle_params`. |
| FR-DS-15 | `AshSDUI.Shell.Path.parse/2` and `to_path/2` implement the grammar above as pure functions. Unknown or excluded segments return `{:error, :not_found}`. |
| FR-DS-16 | Layer reuse: unchanged layers (same key) are not reloaded. The top layer snapshot keeps form state. `[:ash_sdui, :shell, :navigate]` reports `loaded`, `reused`, and `depth`. |
| FR-DS-17 | Presentation is data: `:stack`, `:panes`, `:drawer`, `:miller`, `:panorama`, chosen by `presentation:`/`presentations:`, rendered by `AshSDUI.Components.LayerStack`. |
| FR-DS-18 | Child layers: to-many relationships are scoped by the relationship's keys. `new` under a relationship presets and hides the parent key. To-one relationships show the related record. |
| FR-DS-19 | Picker layers: `…/edit/<rel>` or `…/new/<rel>` lists destination records. Picking pops and sets the source attribute in the restored form. |
| FR-DS-20 | `use AshSDUI.Paths, router:` defines compile-time path helpers for every served resource and to-many relationship. |
| FR-DS-21 | `AshSDUI.Shell.Navigation.menu/2` and `breadcrumbs/1` are derived (domain = section, resource = item, read policy hides). The shell renders both. |
| FR-DS-22 | `AshSDUI.Shell.Docs.markdown/1` renders a screen table per domain from the config. |
| FR-DS-23 | `use AshSDUI.ScreenTest, router:` generates one mount test per served resource and derived mode. |
| FR-DS-24 | Based-on flows: create actions accepting a belongs_to key to A yield "New b" intents on A's show screen, opening the child layer or `/bs/new?key=ID`. Query params prefill `:new` forms. |
| FR-DS-25 | `AshSDUI.Recipe.StateMachine`: state badge plus transition intents visible by `from` state (`visible_when: {:record, field, values}`). |
| FR-DS-26 | Declared flows: `AshSDUI.Flow` with steps as data, path `/_flow/<name>/<step>`. Saving a step patches to the next step with carried values. |
| FR-DS-27 | Registered components: `components: [{Resource, mode, {Mod, :fun}}]` or `[{:name, {Mod, :fun}}]` renders a function component as a layer inside the shell (`/_name`). |
| FR-DS-28 | Benchmark test reports processes, mounts, layers loaded and reused, and rendered bytes per navigation step. |
| FR-DS-29 | Screen metadata: path, title, area and key come from the resource and its domain; `screens: %{Resource => [path:, title:, area:, key:]}` overrides them as data. The shell, menu, docs, path helpers and generated tests follow the override. Two served resources on one key or path are refused (`AshSDUI.Routes.conflicts/1`). |
| FR-DS-30 | A declaration is checked at compile time: every `ui_field` names an attribute, calculation, aggregate, relationship or action argument of its resource, and every action button (`ui_intent` on an action, `ui_bulk_action`) has a non-bypass policy that may apply to its action; with `config :ash_sdui, require_policies: true` a resource without `Ash.Policy.Authorizer` is refused too. `AshSDUI.ScreenTest` adds a test per served screen for its derived, recipe and declared buttons (`AshSDUI.Policies.screen_problems/1`). |
| FR-DS-31 | Menu areas are data: `areas: [{area, [title:, description:]}]` sets their order, title and description, and a listed area is a section even without screens (its page at `/_area/KEY` shows an empty state). `area_state: {mod, fun}` gives each area `:ok`, `:hidden` (no section, its paths are not found) or `{:locked, note}` (a muted section; the area page and every screen of the area show the title, description and note instead, checked on the server at every navigation, before any data is read). With `layout:` the application's layout draws the menu from `@ash_sdui_menu`. |
| FR-DS-32 | Button tests are derived: `use AshSDUI.ScreenTest, buttons: [seed:, denied_session:, inputs:]` generates, for every button whose press runs an Ash action (`{:ash_action, _}` or the derived delete), found by its `data-action`, a test that pressing it runs its action (Ash telemetry of the test process, atomic updates included), a test that an actor without the right gets no button (resources with policies), and a test that the application's availability rule leaves it on the screen disabled with its reason. The helpers are public in `AshSDUI.ScreenTest.Buttons`. |
| FR-DS-33 | Shell texts go through gettext: the shell's own texts (empty states, loading, the "Resources" area, the pick button, the save notice) are `ash_sdui` msgids, and titles and descriptions given as data in `screens:` and `areas:` are looked up in the application backend's `"default"` domain (`AshSDUI.I18n.app/1`). The shell sets the session locale at mount, before the menu is built. |
| FR-DS-34 | `intents :declared` in the `sdui` section of a UI module (or the inline section) keeps only the intents it declares: derived and recipe intents it does not name are dropped, and a name-only `ui_intent(:name)` keeps a lower layer's intent with its shape. The default `:all` keeps the FR-DS-2 merge. A declared intent with a new `target:` takes its `action` from that target, not from the lower layer. |
| FR-DS-35 | `ui_transitions only:, except:, placement:, style:` in the `sdui` section chooses the state machine transitions a screen offers and how; the chosen ones count as declared, so a declared document (`intents :declared`) keeps them. Each stays visible only from its `from` states (`AshSDUI.Recipe.StateMachine`), and names in `only:` and `except:` are verified at compile time. |
| FR-DS-36 | A view's `tree: [parent: :parent_id, expanded: :roots]` draws a list as a tree: depth-first rows indented under their parent, each with a toggle (`data-action="tree.toggle"`, `aria-expanded`) whose expanded ids live in the URL (`?expanded=`). `:roots` reads roots plus the children of expanded rows; `:all` reads everything expanded. A search or a filter reads flat. One read marks which rows have children. |
| FR-DS-37 | `ui_query :default, archived: [read_action: :read_with_archived, field: :archived_at]` gives a list of an archival resource (AshArchival or alike) a show-archived toggle (`data-action="archived.toggle"`, `aria-pressed`). Off, the list reads through its usual read, which leaves archived rows out; on (`?archived=true`, kept by search, filters and paging) it reads through `read_action`, and rows whose `field` is set are muted (`data-archived`). `toggle: false` keeps the URL state without the control. `read_action` is verified at compile time. |
| FR-DS-38 | `config :ash_sdui, :detail_sections, [{match, component}]` adds card blocks by extension: `match` is a Spark extension module (every resource that uses it) or a one-argument function of the resource. A matching card draws each block's `render/1` after the record detail, in list order, with `subject`, `resource`, `ui`, `view`, `bindings`, `state` and `context`. Cards drawn from a layout tree (`layout: :sdui`) do not add them. |
| FR-DS-39 | `ui_section :main, label:, fields: [...]` groups card and form fields under a heading; fields in no section come first, untitled. `ui_tab :name, label:, sections: [...]` splits the card into tabs (`role="tab"`, `data-action="tab.name"`), the active one in `?tab=` and the first by default; sections no tab lists always show. A tab with `related: :rel` lists that relationship's rows (read only while the tab is active) with the screen intents it names in `intents:`, which leave the card toolbar. A form shows every section, without tabs. Section fields, tab sections and relationships are verified at compile time. |
| FR-DS-40 | Every semantic block of a derived screen resolves its component through `AshSDUI.Registry` by its built-in name: list, card, form, intent bar, runtime banner (`AshSDUI.RuntimeBanner@v1`), selection bar (`AshSDUI.SelectionBar@v1`) and intent dialog (`AshSDUI.IntentDialog@v1`). A host that registers its own module for one of these names sees it on derived screens; a layout tree (`layout: :sdui`) also draws the intent dialog. |
| FR-DS-41 | `config :ash_sdui, :field_components, %{relationship: Mod, {:widget, w} => Mod, {:type, T} => Mod}` sets input components for the whole application. A field's own `field_component:` wins; otherwise a relationship field takes `:relationship`, then the `{:widget, w}` entry, then `{:type, T}`. Fields no entry matches keep the built-in input. |
| FR-DS-42 | `config :ash_sdui, :formatter, Mod` formats every present card and list value first: `Mod.format(value, hint, %{field: field, record: record})` returns iodata, or `:default` for the built-in display. `hint` is the field's `ui_field ..., format:` (for example `:money`) or nil. Empty values keep the field's empty state. |
| FR-DS-43 | A generic Ash action (`action :name`, arguments but no `accept` or `changes`) works as an `{:ash_action, name}` intent: `AshSDUI.Form.action_fields/3` returns its public arguments, and the intent dialog collects them, keeps their errors and runs the action with the view's actor and tenant. |
| FR-DS-44 | `view :index, reorder: [action: :reorder, fixed: :final]` gives list rows move up and move down controls (`data-action="reorder.up"`, `"reorder.down"`). A press re-reads the movable rows' ids (rows whose `fixed` field is not true) in the list's read order, at most 1000, and runs the resource's generic action with `ids` in the new order; Ash authorizes it. A `fixed` row keeps its place: it has no controls (`data-fixed`) and is no destination. Controls show only when the policies may let the actor run the action. The action is verified at compile time. The core and daisyUI lists draw the controls. |
| FR-DS-45 | `ui_field :code, warning: :code_warning` names an attribute or calculation of the resource whose text, when present, shows beside the field (`data-warning="code"`, `role="status"`) on the card, in the list and in the form, read from the saved record, so a write the resource accepts with a warning stays saved and says so. A calculation named there is loaded with the view; the name is verified at compile time. The core and daisyUI forms draw it. |
| FR-DS-46 | `view :name, report: [action: :generic_action]` draws a report: the rows are the result of a generic action of the resource, not a read. The action runs with the view's actor and tenant and returns `%{rows: [...], next: cursor}` (or a list, one page). Paging is by that cursor only: `after` in the URL goes to the action's `after` argument; next (`data-action="report.next"`) and first page (`data-action="report.first"`) patch it. A refused run shows its error (`role="alert"`) and keeps the screen. The action is verified at compile time (`AshSDUI.Report`). |
| FR-DS-47 | A report's filters are the action's public arguments other than `tab` and `after`, drawn through `AshSDUI.Form.action_fields/3` (labels and widgets from `ui_field`) and kept in the URL: a URL param reaches the action and fills the form, and applying the form (`data-action="report.filter"`) patches the URL and drops the cursor. |
| FR-DS-48 | `report: [tabs: [name: Resource]]` (or `name: {Resource, label}`) draws a tab only for an actor `Ash.can?` lets read `Resource` (its primary read, with the tenant). The active tab is `?tab=`, else the first readable one; it goes to the action's `tab` argument. A tab press (`data-action="tab.name"`) patches the URL and drops the cursor. |
| FR-DS-49 | `report: [refresh_on: ["topic:{tenant}" or &Mod.topic/1], refresh_messages: [:tag], throttle: ms]` subscribes a connected report to those topics. A `Phoenix.Socket.Broadcast` on one of them, or a `{tag, payload}` with a listed tag, re-reads the report with the current URL (same page, filters and tab), at most once per `throttle` (1000 ms by default): a burst schedules one re-read. |
| FR-DS-50 | `view ..., lines: [[:a, :b, :c], [:d]]` draws each list row on one table row per line (`data-line="1"`, `"2"`), header too, a shorter line's last cell spanning the rest (`colspan`); row controls span the lines. A report's line fields need not be the resource's, as its rows are maps; their `ui_field` still gives label and format. The core and daisyUI lists draw it. |
| FR-DS-51 | A list whose read action pages by key (keyset allowed, and offset not allowed or `config :ash, :default_page_type, :keyset`) reads the page after the `after` cursor in the URL: rows inserted between pages neither repeat nor skip. The page size is the action's `default_limit` unless `limit` is given. Next (`data-action="page.next"`) and first page (`data-action="page.first"`) are links with the cursor, so they work without scripts; a search, filter or sort drops the cursor. A sort by an aggregate or a calculation pages by offset (`AshSDUI.Query.keyset?/1`). |
| FR-DS-52 | Public aggregates and public calculations without required arguments are derived list and card columns, loaded with the list. An aggregate is sortable when the data layer sorts by aggregates; a calculation only when it has an expression and the data layer sorts by expression calculations; the derived `:default` query offers the sortable ones. |
| FR-DS-53 | `ui_query ..., totals: [amount: :sum]` draws a totals row (`data-totals`) under the list: each aggregate (`:sum`, `:count`, `:avg`, `:min`, `:max`) is one `Ash.aggregate/3` call with the list's scope, search, filters and read action, so the total covers every matching row whatever the page. Values go through the field's formatter. |
| FR-DS-54 | Every public update that accepts nothing and needs no argument, and every destroy that needs no argument, is a derived bulk action; a declared `ui_bulk_action` running the same action replaces it. List rows then carry a selection box (`data-action="row.select"`), and the bar shows the bulk actions the actor may run (`Ash.can?`). Ash authorizes each selected row when the action runs; the summary (`ash_sdui_bulk_result`) counts done and failed rows and names each refused row with its reason (`refused: [%{id, reason}]`), which stays selected. Without scripts the checked rows post with the action's name to the same `bulk_action` event; a confirm is a second step on the page. |
| FR-DS-55 | `ui_query ..., search_action: {:search, :query}` (or `:search`, argument `:query`), and on a derived list a read `:search` with one string argument, searches through that action: a typed string reads the list through it with the string as its argument, in the action's order and under its limit (no sort or page from the URL); the list's filters and scope still apply and the `contains` filter over `search` fields is not used. An empty string reads as before. The action is verified at compile time. |
| FR-DS-56 | A select in a row of a nested form (`:line_items` or cards) keeps the value the saved row holds when it is not offered: hidden by the field's `option_filter` or past the option limit. The held option shows only in the row that holds it, so other rows and new rows are offered the filtered list, and saving an untouched row keeps its link. All held values of a field load with one read through the field's read action and the actor's policies. |

Deferred, recorded so they are not mistaken for done:

- FR-DS-D1 bulk intents (selection-scoped update/destroy)
- FR-DS-D2 AshArchival derived without a declaration: FR-DS-37 needs `ui_query ...
  archived:`, tested against a stand-in resource, not the package.
  `Recipe.StateMachine` is tested against a stand-in extension with the same
  section shape. It still needs a run against the real AshStateMachine.
- FR-DS-D3 has_many summaries inline on show screens without a declaration: a
  `ui_tab related:` (FR-DS-39) lists them, its rows link nowhere yet.
- FR-DS-D4 action-input forms for intents whose action needs arguments
- FR-DS-D5 tree derived from a self-referential relationship without `view ... tree:`
  (FR-DS-36)
- FR-DS-D6 many_to_many child layers
- FR-DS-D7 wire-diff payload measurement through a running endpoint (demo app)

## What a product writes now

```elixir
# router.ex: the auth pipeline and one line
scope "/admin" do
  pipe_through [:browser, :require_user]
  ash_sdui_routes MyApp.Shop, presentation: :miller
end

# optional, for compile-checked links from hand-written code
defmodule MyAppWeb.Screens do
  use AshSDUI.Paths, router: MyAppWeb.Router
end
```

Ordinary resources need nothing else. A UI module states only what differs.
A recipe states a repeated pattern once. A flow is a list of steps.

## Caching

`AshSDUI.Declaration.for_module/1` caches the merged declaration in
`:persistent_term` under the module, its BEAM md5, the configured recipe list,
and the gettext backend. Runtime-dependent work (policies, gettext lookups,
paths, scopes) stays in `View.resolve/3` and the shell and is never cached.
