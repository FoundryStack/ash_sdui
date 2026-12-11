## ADDED Requirements

### Requirement: `screen-document/FR-1` — a screen is built as a JSON document with its data

`AshSDUI.Document.build(source, opts)` SHALL accept a resolved `AshSDUI.View` or a layout name with the read options of `AshSDUI.Renderer.to_tree/2`. It SHALL return `{:ok, map}` whose JSON encoding has the keys `schema`, `screen`, `root`, `intents` and `bindings`. Each node SHALL carry `id`, `component` (`Name@vN`), `region`, `props`, `data` and `children`. `data` SHALL be the node's fragment loaded through Ash with the options' actor and tenant. Two builds of the same layout and data SHALL give byte-identical encodings, and `screen.version` SHALL be a hash of that encoding.

#### Scenario: a card screen carries its record {#screen-document/FR-1/S1}
- **GIVEN** a resource `Claim` with a show view and a record the actor may read
- **WHEN** `Document.build(view, actor: actor, tenant: "a")` runs and the result is JSON-encoded
- **THEN** the root node's `data` holds the record's fragment fields, and no field the actor's policies hide

#### Scenario: the document is stable {#screen-document/FR-1/S2}
- **GIVEN** the same view, record and actor
- **WHEN** the document is built twice
- **THEN** the encodings and `screen.version` are equal, and the node ids are equal

### Requirement: `screen-document/FR-2` — every contract is published as a schema

`use AshSDUI.Component` SHALL accept `props:`, a schema of the component's props. `mix ash_sdui.schema` SHALL write a JSON Schema for the document and one per registered component, and TypeScript types for both, under `priv/schema/`. `mix ash_sdui.schema --check` SHALL exit non-zero when a written file differs from what would be written. A built document SHALL validate against the written document schema.

#### Scenario: a stale schema fails the check {#screen-document/FR-2/S1}
- **GIVEN** a component whose `props:` gained a field after the last write
- **WHEN** `mix ash_sdui.schema --check` runs
- **THEN** it exits non-zero and names the component's schema file

### Requirement: `screen-document/FR-3` — the server draws only what the client supports

When the build options carry a client manifest, each node SHALL keep its component if the manifest lists its major. Otherwise it SHALL take the first entry of the component's `fallback:` chain that the manifest lists, with props from that entry's mapping. Otherwise the node and its children SHALL be left out. If a node declared `required: true` would be left out, the document's root SHALL be `UpdateRequired@v1`. Each fallback and each omission SHALL emit `[:ash_sdui, :document, :downgrade]` with the component, the outcome and the client's app version. A build without a manifest SHALL keep every registered component.

#### Scenario: an older app gets the timeline instead of the Gantt chart {#screen-document/FR-3/S1}
- **GIVEN** a node `Gantt@v1` whose fallback chain is `Timeline@v1 → List@v1`, and a manifest listing `Timeline` major 1 but not `Gantt`
- **WHEN** the document is built with that manifest
- **THEN** the node's component is `Timeline@v1`, and one downgrade event is emitted with outcome `:fallback`

#### Scenario: an unknown optional node is left out {#screen-document/FR-3/S2}
- **GIVEN** a node `Map@v1` with no fallback and not required, and a manifest without `Map`
- **WHEN** the document is built
- **THEN** the node is absent, its siblings are present, and one downgrade event is emitted with outcome `:omitted`

#### Scenario: a required node the app cannot draw asks for an update {#screen-document/FR-3/S3}
- **GIVEN** a node `Signature@v2` marked `required: true`, and a manifest listing only `Signature` major 1
- **WHEN** the document is built
- **THEN** the root is `UpdateRequired@v1`

### Requirement: `screen-document/FR-4` — the generic recipes are usable on a phone

At width class `compact`, `AshSDUI.Recipes.GenericResource` SHALL lay out one column in region priority order. An index view SHALL use list rows rather than a table. Intents SHALL go in a bottom bar holding the primary intent and an overflow with the rest. At `medium` and `expanded` it MAY add columns and tables. The width class SHALL come from `context.device.width_class`, defaulting to `expanded`.

#### Scenario: an index on a phone is a list with a bottom bar {#screen-document/FR-4/S1}
- **GIVEN** an index view with four intents and the context `device.width_class: :compact`
- **WHEN** the document is built
- **THEN** the collection node is a list component, and a bottom-bar node holds one primary intent and an overflow with three

### Requirement: `screen-document/FR-5` — a screen is served over HTTP with revalidation

`AshSDUI.Plug.Screen` SHALL answer `GET <mount>/screens/:screen` with the document as `application/json`, using the conn's actor and tenant as the product's pipeline assigns them. It SHALL send `ETag` equal to `screen.version`, and answer `304` with no body when `If-None-Match` matches. A screen the actor may not open SHALL answer `403`, an unknown one `404`.

#### Scenario: an unchanged screen revalidates {#screen-document/FR-5/S1}
- **GIVEN** a client that received a screen with ETag `E`
- **WHEN** it requests the screen again with `If-None-Match: E` and nothing changed
- **THEN** the answer is `304` with an empty body

### Requirement: `screen-document/FR-6` — device inputs are built-in contracts with web fallbacks

The registry SHALL include the contracts `PhotoCapture@v1`, `CodeScanner@v1`, `Location@v1` and `Signature@v1`, each with props, a value schema and a fallback a browser can draw: file input, typed code, address field and typed name.

#### Scenario: the web draws a scanner as a typed code {#screen-document/FR-6/S1}
- **GIVEN** a form with a `CodeScanner@v1` field
- **WHEN** it renders in LiveView
- **THEN** it shows a text input whose value is submitted as the scanned code would be

### Requirement: `screen-document/FR-7` — conformance fixtures any client can run

`mix ash_sdui.schema` SHALL write conformance fixtures under `priv/schema/conformance/`. Each fixture SHALL be a pair: a built document with a client manifest, and the expected outcome as plain JSON (node ids to draw, in order, with each node's component, and the intents shown as enabled). The fixtures SHALL cover each built-in recipe at each width class, a fallback, an omission and `UpdateRequired@v1`. A fixture SHALL hold no field specific to one client technology. `--check` SHALL fail when a fixture is stale.

#### Scenario: a client checks itself against the fixtures {#screen-document/FR-7/S1}
- **GIVEN** the written fixtures, and a test client that draws a document into a list of node ids and components
- **WHEN** the test client draws every fixture document
- **THEN** each result equals the fixture's expected outcome
