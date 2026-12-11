## ADDED Requirements

### Requirement: `native-runtime/FR-1` — intents are declarative actions in the document

Each entry of a document's `intents` SHALL carry `id`, `label`, `kind` (`action`, `navigate`, `sheet` or `external`), `params` (a JSON Schema), `confirm` (text or `null`), `offline` (`queue` or `forbid`, default `forbid`), `visible` and `enabled`. The server SHALL evaluate `visible_when` and `enabled_when` into `visible` and `enabled`, using the same function the LiveView `IntentBar` uses.

#### Scenario: a hidden intent matches LiveView {#native-runtime/FR-1/S1}
- **GIVEN** an intent whose `visible_when` is false for the record's status
- **WHEN** the document is built, and the same view renders in LiveView
- **THEN** the document's intent has `visible: false`, and LiveView renders no button for it

### Requirement: `native-runtime/FR-2` — a channel runs an intent as the actor

`AshSDUI.Channel` SHALL accept a join on `sdui:screen:<id>` when `AshSDUI.Auth` resolves the socket's token. A `run_intent` message with `intent`, `params` and `key` SHALL run the intent's Ash action with the resolved actor and tenant. On success it SHALL reply `ok` with node patches or a `navigate` target. On a validation error it SHALL reply `error` with field errors keyed as LiveView forms key them. An intent the actor may not run SHALL reply `forbidden` and run nothing.

#### Scenario: closing a claim replies with a patch {#native-runtime/FR-2/S1}
- **GIVEN** a joined client on a claim's screen and an enabled intent `close`
- **WHEN** it sends `run_intent` with `intent: "close"` and a new key
- **THEN** the claim is closed, and the reply patches the status node to `closed`

#### Scenario: a bad field comes back as a field error {#native-runtime/FR-2/S2}
- **GIVEN** an intent whose action requires `reason`
- **WHEN** the client sends it without `reason`
- **THEN** the reply is `error` with an entry for `reason`, and nothing is written

### Requirement: `native-runtime/FR-3` — bindings push node patches

A node with `binding` or `refresh` SHALL receive `patch` messages that replace it by node id when its data changes. A client that joins with a `screen.version` older than the current one SHALL receive the whole document.

#### Scenario: a status change reaches a joined phone {#native-runtime/FR-3/S1}
- **GIVEN** two clients on the same claim's screen
- **WHEN** one closes the claim
- **THEN** the other receives a patch for the status node

### Requirement: `native-runtime/FR-4` — offline writes run once and are never silently lost

The server SHALL run each idempotency key at most once and SHALL answer a repeated key with the first result, for the configured retention (default 14 days). A replayed intent that cannot be applied SHALL reply `needs_attention` with a reason the person can read, and SHALL leave a record the product can list. An intent marked `offline: forbid` SHALL be refused when it arrives through a replay.

#### Scenario: a replay after a lost reply runs once {#native-runtime/FR-4/S1}
- **GIVEN** an intent that was applied but whose reply was lost
- **WHEN** the client replays it with the same key
- **THEN** the action does not run again, and the reply equals the first one

#### Scenario: a stale offline write asks for attention {#native-runtime/FR-4/S2}
- **GIVEN** an offline `add_photo` queued against a claim that another person closed meanwhile, where the action refuses closed claims
- **WHEN** the client replays it
- **THEN** the reply is `needs_attention` naming the closed claim, and the product can list the record with the photo's upload reference

### Requirement: `native-runtime/FR-5` — the product resolves the token

`AshSDUI.Auth` SHALL be a behaviour with `actor_from_token(token, context) :: {:ok, actor, tenant} | {:error, :expired | :invalid}`. The channel and `AshSDUI.Plug.Screen` SHALL use the configured module. An `:expired` token SHALL get a `reauth` reply, and an `:invalid` one a refused join or `401`.

#### Scenario: an expired token asks to sign in again {#native-runtime/FR-5/S1}
- **GIVEN** a token the product reports as expired
- **WHEN** the client joins a screen
- **THEN** the join is refused with `reauth`

### Requirement: `native-runtime/FR-6` — files upload beside the intent

A file or photo field SHALL upload through the product's `upload_url(field, context)` callback, and the intent's params SHALL carry the upload reference. An intent queued offline SHALL keep its files with it until the replay succeeds or the person discards it.

#### Scenario: a photo taken offline arrives with its intent {#native-runtime/FR-6/S1}
- **GIVEN** a photo taken offline for an `add_photo` intent
- **WHEN** the network returns
- **THEN** the photo uploads first, then the intent runs with its reference
