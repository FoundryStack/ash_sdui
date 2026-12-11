## 1. The document

- [ ] 1.1 Add `AshSDUI.Document.build/2` over `Renderer.to_tree/2` and the view's fragments, with stable node ids and `screen.version`. Add `test/ash_sdui/document_test.exs`. Verify: `mix test test/ash_sdui/document_test.exs`. Oracle: `screen-document/FR-1/S1` and `S2` pass.

## 2. Contracts as schemas

- [ ] 2.1 Accept `props:`, `fallback:` and `required:` in `use AshSDUI.Component` and keep them in the registry entry. Add `mix ash_sdui.schema` with `--check`, writing `priv/schema/`. Verify: `mix test test/mix/ash_sdui_schema_test.exs`. Oracle: `screen-document/FR-2/S1` passes, and every built-in component has a schema.

## 3. Negotiation

- [ ] 3.1 Add `AshSDUI.Document.Negotiation`: manifest parsing, the fallback walk, omission, `UpdateRequired@v1`, and telemetry. Verify: `mix test test/ash_sdui/document/negotiation_test.exs`. Oracle: `screen-document/FR-3/S1`, `S2` and `S3` pass.

## 4. Mobile-first recipes

- [ ] 4.1 Teach `Recipes.GenericResource` the width classes, and fill `context.device.width_class` from the viewport in `AshSDUI.LiveResource`. Add the conformance test: document and LiveView render show the same nodes for each built-in recipe. Verify: `mix test test/ash_sdui/recipes/width_class_test.exs test/ash_sdui/document_conformance_test.exs`. Oracle: `screen-document/FR-4/S1` passes.

## 5. Delivery and device inputs

- [ ] 5.1 Add `AshSDUI.Plug.Screen` with ETag and `304`. Verify: `mix test test/ash_sdui/plug/screen_test.exs`. Oracle: `screen-document/FR-5/S1` passes.
- [ ] 5.2 Add the four device-input contracts with their LiveView fallbacks and Storybook stories. Verify: `mix test test/ash_sdui/components/device_inputs_test.exs`. Oracle: `screen-document/FR-6/S1` passes.

## 6. Conformance fixtures

- [ ] 6.1 Write conformance fixtures from `mix ash_sdui.schema`, and add a reference test client in Elixir that draws a document into node ids. Verify: `mix test test/mix/ash_sdui_schema_conformance_test.exs`. Oracle: `screen-document/FR-7/S1` passes, and `--check` fails after a recipe changes.
