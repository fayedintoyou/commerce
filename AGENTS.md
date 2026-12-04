# Working on Commerce

A WoW Forever addon (Lua 5.1, the client's Lua) for enchanters. Read `docs/design.md` before planning and
`docs/platform.md` before touching anything that calls the game.

- Only `Commerce/Adapters/WoW.lua`, `Commerce/UI/` and `Commerce/Bootstrap.lua` may call the game API.
  `Core/`, `Professions/` and `Services/` stay pure Lua: they take a clock and plain tables, so they run
  under LuaJIT in tests. Every game call that might not exist on Forever is checked before use.
- `Commerce/Professions/Enchanting/Catalog.lua` is generated: change `tools/catalog.mjs` and run
  `node tools/catalog.mjs`, never edit it by hand. Recipe ids are crafting spell ids; don't renumber them,
  since saved data refers to them. Moving `ANVIL_COMMIT` is how the list is updated for a game patch.
- A chat line that's misread becomes a line in `tests/fixtures/chat.lua` before the fix. Vocabulary fixes go
  in `Professions/Enchanting/Vocabulary.lua`; bump `ChatParser.VERSION` when parsing changes meaningfully.
- Observations, leads, orders and transactions are separate records; never infer one from another. Money is
  integer copper. A price that's missing is unknown, never zero.
- Contacting a player (whisper, invite) only ever happens from the player's click. Opt-in automation waits
  for the platform check in `docs/platform.md`.
- Saved data changes go through a new numbered migration in `Core/Database.lua`; never edit an old one.
- Written from scratch: don't read or copy Enchanting4Ever or any All Rights Reserved addon, and use
  Auctionator only through `Auctionator.API.v1` (its AGENTS.md asks AI tools not to use its code).
- Before pushing: `luajit tests/run.lua` and `tools/package.sh`. `tests/client_spec.lua` drives the whole
  addon through a fake client; extend it when wiring changes. Things only the real client can show go in the
  pull request as a list for Faye to check in the game.
- Dependencies earn their way in; there are none so far.
