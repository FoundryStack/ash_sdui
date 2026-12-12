## 1. Key and eviction

- [ ] 1.1 Key `AshSDUI.Cache` entries by `{node_resource, name, tenant}`, make `evict/1` match the name across keys, and pass the key from `Renderer.cached_tree/2` and `maybe_cache_tree/3`. Add `test/ash_sdui/layout_cache_test.exs` with a multitenant ETS node resource. Verify: `mix test test/ash_sdui/layout_cache_test.exs`. Oracle: `layout-cache/FR-1/S1` and `FR-4/S1` pass; with the tenant dropped from the key, FR-1/S1 fails.

## 2. When to cache

- [ ] 2.1 Let `cacheable?/1` accept any `node_resource:` and refuse a read with `:actor` unless `authorize?: false`. Verify: the same file. Oracle: `layout-cache/FR-2/S1` and `FR-3/S1` pass.

## 3. Notifier

- [ ] 3.1 Let `AshSDUI.Notifier` evict for any resource that declares it, and add the line to `docs/how-to/work_with_sdui_layouts.md`. Verify: the same file. Oracle: `layout-cache/FR-4/S2` passes, and the full suite stays green (`mix test`).
