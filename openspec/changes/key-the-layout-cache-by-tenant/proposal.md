## Why

The layout cache can serve one tenant's screen to another, and it never caches a production layout at all.

- `AshSDUI.Renderer.to_tree/2` stores a tree under the layout name alone (`lib/ash_sdui/renderer.ex:146-160`, `lib/ash_sdui/cache.ex:17-28`).
- `cacheable?/1` (`lib/ash_sdui/renderer.ex:162-167`) checks `source`, `status`, `node_resource` and `:resource`. It ignores `:tenant` and `:actor`, though `AshSDUI.Layout` runs the stored read with both (`lib/ash_sdui/layout.ex:342`).
- It caches only the built-in `AshSDUI.UINode`. That resource is ETS-backed and has neither tenancy nor policies, so no tree leaks today. A product's database-backed `node_resource:` is never cached, so every screen of a production app rereads its layout.
- `AshSDUI.Notifier` evicts only for `AshSDUI.UINode` (`lib/ash_sdui/notifier.ex:6`).

Per-tenant layouts and native clients (`serve-a-screen-as-a-versioned-document`) both need production layouts cached. Turning that on with today's key would hand the first reader's tree to every tenant.

## What Changes

- **The key names the tenant** (`layout-cache/FR-1`). An entry is keyed by `{node_resource, name, tenant}`. A read without a tenant uses `nil`.
- **Production layouts are cached** (`layout-cache/FR-2`). Any `node_resource:` is cacheable on the conditions `cacheable?/1` already checks (`source: :any`, `status: :published`, no `:resource`).
- **A read the actor can change is not cached** (`layout-cache/FR-3`). When `:actor` is given and `authorize?` is not `false`, the read neither uses nor fills the cache.
- **A change evicts every entry of its layout** (`layout-cache/FR-4`). `Layout.save/3`, `publish/2` and the notifier evict all entries with that name, for every tenant and node resource. `AshSDUI.Notifier` evicts for any resource that declares it, so a product adds `notifiers: [AshSDUI.Notifier]` to its node resource.

Skipped: a per-role key for actor-dependent reads, and TTLs. Neither is needed for correctness.

## Capabilities

### New Capabilities

- `layout-cache`: what the rendered-tree cache keys on, when it is used and what evicts it.

## Impact

- `lib/ash_sdui/cache.ex`: tuple keys, `evict/1` by name through `:ets.match_delete/2`.
- `lib/ash_sdui/renderer.ex`: `cached_tree/2`, `maybe_cache_tree/3`, `cacheable?/1`.
- `lib/ash_sdui/notifier.ex`: no longer matches `AshSDUI.UINode` alone.
- `docs/how-to/work_with_sdui_layouts.md`: a node resource adds the notifier.
- No public function changes its signature. Within a deploy, cache hit rates fall per tenant, and a production app gains a cache it did not have.
