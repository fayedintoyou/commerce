# Working on Commerce

A WoW Forever addon (Lua 5.1, the client's Lua) for enchanters. Read `docs/design.md` before planning, the
design of the area you're working in (`docs/services.md`, `docs/crafting.md`), and `docs/platform.md`
before touching anything that calls the game.

## Structure

- The addon is split into areas under `Commerce/Areas/`: `Services` (leads, orders, trades, adverts,
  customers, fees, the chat parser, the demand market) and `Crafting` (prices, the recipe book, craft
  profit, disenchanting, the Recipes window, tooltips). Each has `Domain/` (pure services), `App/`
  (wiring), `UI/` (windows) and `Data.lua` (settings, saved tables, migrations), and its tests in
  `tests/<area>/`. Core is what they share: `Commerce/Core/`, `Commerce/Professions/`,
  `Commerce/Adapters/`, `Commerce/Bootstrap.lua`, `tests/support/` and `tests/core/`.
- Only `Adapters/WoW/`, folders called `UI/`, and (through the adapter only) folders called `App/` and
  `Bootstrap.lua` may call the game API. Everything else stays pure Lua: it takes a clock and plain tables,
  so it runs under LuaJIT in tests. The test runner goes by those folder names. Every game call that might
  not exist on Forever is checked before use.
- The adapter is one table, `ns.WoW`, filled by one file per thing it talks to
  (`Adapters/WoW/Chat.lua`, `Trade.lua`, `TradeSkill.lua`, ...). Something new to talk to is a new file
  there, with its fake in `tests/support/fake/`.
- An area registers itself with `Core/Modules.lua`: its `/cm` commands and help lines, game events, default
  settings, migrations, windows, live-feed tabs and start hooks. `Bootstrap.lua` only runs what's
  registered. A new feature adds files inside its area and registers from them; it doesn't edit
  `Bootstrap.lua`, the live feed's frame or the minimap button.
- Areas meet only on the EventBus and through published functions (`area:provide(name, fn)`, looked up with
  `ns.Modules:find(name)`, nil when the provider isn't loaded). Don't call another area's services or
  windows, and don't read its saved tables. The published functions and bus events are listed in
  `docs/design.md`; add yours there. Either area can be left out of the load list and the addon must still
  run (`tests/core/areas_spec.lua`).

## Rules

- `Commerce/Professions/Enchanting/Catalog.lua` is generated: change `tools/catalog.mjs` and run
  `node tools/catalog.mjs`, never edit it by hand. Recipe ids are crafting spell ids; don't renumber them,
  since saved data refers to them. Moving `ANVIL_COMMIT` is how the list is updated for a game patch.
- A chat line that's misread becomes a line in `tests/services/fixtures/chat.lua` before the fix.
  Vocabulary fixes go in `Professions/Enchanting/Vocabulary.lua`; bump `ChatParser.VERSION` when parsing
  changes meaningfully.
- Observations, leads, orders and transactions are separate records; never infer one from another. Money is
  integer copper. A price that's missing is unknown, never zero.
- Contacting a player (whisper, invite) only ever happens from the player's click. Opt-in automation waits
  for the platform check in `docs/platform.md`.
- Saved data changes go through a new numbered migration in your area's `Data.lua`
  (`area:migration(n, fn)`, the next number in that area's own list); never edit an old one. The four
  global migrations from before areas are frozen in `Core/Database.lua`: nothing is added there.
- Written from scratch: don't read or copy Enchanting4Ever or any All Rights Reserved addon, and use
  Auctionator only through `Auctionator.API.v1` (its AGENTS.md asks AI tools not to use its code).
  `Areas/Crafting/Domain/Disenchant.lua` is ported from KorwinEconomy (MIT) and keeps that notice.
- Before pushing: `luajit tests/run.lua` and `tools/package.sh`. Each area's `client_spec.lua` drives the
  whole addon through a fake client (`tests/support/fake_client.lua`); extend it when wiring changes. Things
  only the real client can show go in the pull request as a list for Faye to check in the game.
- Dependencies earn their way in; there are none so far.

## Working in parallel

Two sessions can build at once when each stays in its own area. What each owns:

| Area | Paths |
|---|---|
| services | `Commerce/Areas/Services/`, `tests/services/`, `docs/services.md` |
| crafting | `Commerce/Areas/Crafting/`, `tests/crafting/`, `docs/crafting.md` |
| a new area | its own `Commerce/Areas/<Name>/`, `tests/<name>/`, `docs/<name>.md`, and its block in `Commerce.toc` |
| Core (shared) | `Commerce/Core/`, `Commerce/Professions/`, `Commerce/Adapters/`, `Commerce/Bootstrap.lua`, `tests/support/`, `tests/core/`, `tests/run.lua`, `tools/`, `docs/design.md`, `docs/platform.md`, `README.md`, `AGENTS.md` |

- **Core changes land first, as their own small pull request.** If a feature needs something new in Core (a
  registry hook, an adapter function in an existing file, a Util helper), make that change alone, merge it,
  and build the feature on top. Don't fold a Core edit into a feature branch: that's where two sessions
  collide. A brand-new adapter file and its fake can ride with the feature that needs it.
- **A new feature adds files inside its area and registers itself.** New command: `area:command` in one of
  your `App/` files, and a help line (services keeps its lines in `App/Help.lua`; add at the end). New
  window: `area:window`. New live-feed tab: `area:tab`. New game event: `area:on`. New setting:
  `area:defaults` in your `Data.lua`. Nothing in `Bootstrap.lua` changes.
- **Migrations are per area.** Take the next number in your own area's `Data.lua`; another session taking
  the next number in theirs can't clash with you. Your migration touches only your area's tables.
- **`Commerce.toc` is grouped per area** under a comment header. Append your lines within your area's
  block (pure files before the ones that use the game); don't reorder another block. A new area adds its
  own block above `Bootstrap.lua`, which stays last. The tests check that every line is a file and every
  file has a line.
- **Needing something from the other area** means a published function or a bus event, agreed and listed in
  `docs/design.md` (a Core file, so that line lands first), with the caller handling nil.
- **Tests go in your area's folder.** A whole-addon test goes in your area's `client_spec.lua` (or a new
  `*_spec.lua` beside it); the fake client is shared, so a change to it is a Core change.
- **Docs.** Your area's design and roadmap rows live in its own file; `docs/design.md` and `README.md` are
  shared, so keep edits there to a line or two, at the place that's about your area.
- Before pushing, `git fetch` and rebase on `origin/main`; if the other session landed work, rerun the tests.
