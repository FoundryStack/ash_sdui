## 1. Intents in the document

- [ ] 1.1 Move intent evaluation out of `IntentBar` into `AshSDUI.Document.Intents`, called by both LiveView and the document. Verify: `mix test test/ash_sdui/document/intents_test.exs test/ash_sdui/components/intent_bar_test.exs`. Oracle: `native-runtime/FR-1/S1` passes, and the existing intent tests stay green.

## 2. Channel and authentication

- [ ] 2.1 Add the `AshSDUI.Auth` behaviour and `AshSDUI.Channel` with `run_intent`. Verify: `mix test test/ash_sdui/channel_test.exs`. Oracle: `native-runtime/FR-2/S1`, `S2` and `FR-5/S1` pass.
- [ ] 2.2 Push binding and refresh patches, and send the whole document to a client with an old version. Verify: the same file. Oracle: `native-runtime/FR-3/S1` passes.

## 3. Offline and files

- [ ] 3.1 Add `AshSDUI.Idempotency` with its key resource and retention, `needs_attention` replies and their records. Verify: `mix test test/ash_sdui/idempotency_test.exs`. Oracle: `native-runtime/FR-4/S1` and `S2` pass.
- [ ] 3.2 Add the `upload_url/2` callback and upload references in intent params. Verify: `mix test test/ash_sdui/uploads_test.exs`. Oracle: `native-runtime/FR-6/S1` passes on a test client that uploads before replaying.
