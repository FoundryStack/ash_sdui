## Why

Agents will write and edit most screens. The engine should answer their questions itself, instead of making them read its source.

- There is `AGENTS.md` but no `usage-rules.md`, so the rules do not reach a product through `usage_rules` sync.
- `mix ash_sdui.dump_context` (`lib/mix/tasks/ash_sdui.dump_context.ex`) and `AshSDUI.ContextDumper` already list components, layouts and resources, but only as a command.
- A screen can be checked only by rendering it in a browser.
- An unknown component gives a placeholder (`lib/ash_sdui/components/sdui_root.ex:199`) with no hint about the name that was meant.

## What Changes

- **`usage-rules.md` in the package.** The DSL part is generated from the Spark extensions, and its freshness is checked the way Lagrange checks its own packages (`mix gatehouse.dsl_rules`).
- **Context as a tool.** The dump and `AshSDUI.explain/2` are exposed as dev MCP tools: which components, recipes, slots and layouts exist, and why a screen looks the way it does.
- **A text snapshot of a screen.** In tests, a screen's tree prints in a stable text form. An agent checks a screen change by diff, without a browser.
- **Errors that suggest the fix.** An unknown component lists the nearest names from the registry. A wrong slot lists the recipe's slots. An extra prop shows the component's schema.

## Mobile first

The text snapshot prints the screen at each width class, and prints the screen document for a given client manifest, so an agent can see what a phone and an old app version get. The dev MCP tools answer «what does compact show here» as well as «what does the web show».

## Non-Goals

- An agent that edits screens. This change only makes the engine answer questions.

## Capabilities

### New Capabilities

- `agent-surface`: usage rules, dev MCP tools, text snapshots and error hints.

## Impact

- **Order:** usage rules land with `stabilize-on-one-line-of-versions`. The rest comes after `keep-extensions-safe-across-upgrades`, which provides `explain`.
- New: `usage-rules.md`, `lib/ash_sdui/dev_tools.ex`. Changed: `lib/ash_sdui/components/sdui_root.ex`, `lib/ash_sdui/context_dumper.ex`.
