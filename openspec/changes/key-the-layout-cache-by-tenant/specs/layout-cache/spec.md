## ADDED Requirements

### Requirement: `layout-cache/FR-1` — an entry is keyed by node resource, layout name and tenant

`AshSDUI.Renderer.to_tree/2` SHALL read and write the cache under `{node_resource, name, tenant}`, where `tenant` is the read's `:tenant` option or `nil`. A tree cached for one tenant SHALL NOT be returned for another tenant or for a read without one.

#### Scenario: two tenants get their own trees {#layout-cache/FR-1/S1}
- **GIVEN** a multitenant node resource with a published layout `"case.show"` for tenant `a` whose root is `Card@v1`, and one for tenant `b` whose root is `Timeline@v1`
- **WHEN** `to_tree("case.show", node_resource: R, tenant: "a")` runs, then `to_tree("case.show", node_resource: R, tenant: "b")`
- **THEN** the first returns a `Card@v1` root and the second a `Timeline@v1` root

### Requirement: `layout-cache/FR-2` — a product's node resource is cached

A read with any `node_resource:` SHALL be cacheable when `source` is `:any`, `status` is `:published` and no `:resource` option is given.

#### Scenario: the second read of a database layout hits the cache {#layout-cache/FR-2/S1}
- **GIVEN** a published layout in a product node resource `R`
- **WHEN** `to_tree(name, node_resource: R, tenant: "a")` runs twice
- **THEN** `R` is read once

### Requirement: `layout-cache/FR-3` — a read the actor can change bypasses the cache

When the options carry `:actor` and `authorize?` is not `false`, `to_tree/2` SHALL neither read nor write the cache.

#### Scenario: an authorized read is not cached {#layout-cache/FR-3/S1}
- **GIVEN** a node resource whose policy hides a node from actors without role `:admin`
- **WHEN** `to_tree(name, node_resource: R, actor: admin)` runs, then `to_tree(name, node_resource: R, actor: clerk)`
- **THEN** the clerk's tree omits the hidden node

### Requirement: `layout-cache/FR-4` — a change evicts every entry of its layout name

`AshSDUI.Layout.save/3` and `publish/2` SHALL evict every cache entry whose name matches, for every node resource and tenant. `AshSDUI.Notifier` SHALL do the same for a create, update or destroy on any resource that declares it, using the record's `name`. A record with no name SHALL flush the cache.

#### Scenario: publishing for one tenant drops both tenants' entries {#layout-cache/FR-4/S1}
- **GIVEN** cached trees of `"case.show"` for tenants `a` and `b`
- **WHEN** `Layout.publish("case.show", node_resource: R, tenant: "a")` runs
- **THEN** the next read for either tenant goes to `R`

#### Scenario: a product's resource evicts through the notifier {#layout-cache/FR-4/S2}
- **GIVEN** a product node resource that declares `notifiers: [AshSDUI.Notifier]` and a cached tree of `"case.show"`
- **WHEN** one of its nodes named `"case.show"` is updated through Ash
- **THEN** the next read goes to the resource
