## Why

A screen document (`serve-a-screen-as-a-versioned-document`) can be read but not used. A native client also has to run actions, receive live updates and keep working where the network drops: a basement, a site, a car. LiveView does all three for the web through its socket. Native clients have nothing equivalent.

- Intents live in LiveView assigns. `visible_when` and `enabled_when` are evaluated while rendering (`lib/ash_sdui/components/intent_bar.ex:173`), so nothing outside LiveView can run them.
- The runtime state already names `pending`, `optimistic` and `offline` (`docs/reference/runtime_contract.md`). `RecordList` and `RuntimeBanner` show an offline badge, but no write survives the network dropping.

## What Changes

- **Intents are declarative actions in the document** (`native-runtime/FR-1`). Each intent carries `id`, `label`, `kind` (`action`, `navigate`, `sheet`, `external`), its params schema, an optional `confirm`, and `offline` (`queue` or `forbid`). The server evaluates `visible_when` and `enabled_when` into plain booleans.
- **A channel runs intents** (`native-runtime/FR-2`). `AshSDUI.Channel` joins `sdui:screen:<id>`. A `run_intent` message carries the intent id, params and an idempotency key. The server runs the Ash action as the actor and replies with node patches or a navigation, or with field errors in the same shape LiveView forms show.
- **Bindings push patches** (`native-runtime/FR-3`). A node with `binding` or `refresh` receives `patch` messages that replace a node by id. A client that rejoins with an old `screen.version` receives the whole document.
- **Writes queue while offline** (`native-runtime/FR-4`). An `offline: queue` intent is stored on the device with its idempotency key and replayed in order on reconnect. The server runs each key at most once and keeps keys for a configured number of days. A replay the server cannot apply is not dropped. It returns `needs_attention` with the reason, and the client keeps the entry visible for the person to fix and resend or discard. `offline: forbid` intents (approvals, money) are disabled while offline.
- **The product owns authentication** (`native-runtime/FR-5`). The `AshSDUI.Auth` behaviour turns a bearer token into an actor and a tenant, for the channel and for `AshSDUI.Plug.Screen`. An expired token gets a `reauth` reply, and queued writes wait for it.
- **Files upload beside the intent** (`native-runtime/FR-6`). A photo or file field uploads through the product's `upload_url/2` callback. The intent carries the upload's reference, and an offline intent queues its files with it.

## Capabilities

### New Capabilities

- `native-runtime`: running intents, pushing bindings, the offline queue and authentication for clients other than LiveView.

## Impact

- **Order:** after `serve-a-screen-as-a-versioned-document`.
- New: `lib/ash_sdui/channel.ex`, `lib/ash_sdui/auth.ex`, `lib/ash_sdui/document/intents.ex`, `lib/ash_sdui/idempotency.ex`, with a resource for idempotency keys that the product migrates.
- Changed: intent evaluation moves out of `IntentBar` into a function that both LiveView and the document call, so the two cannot disagree.
- The user rule shapes FR-4: a person's offline work is never silently lost. The platform takes what it can, records what it cannot, and gives the person a way to finish it.
