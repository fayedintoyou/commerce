# Commerce

An addon for WoW Forever enchanters. It finds people asking for enchants in chat and lets you invite or
whisper them in one click. It also counts what your market asks for, even when you aren't selling.

- **Live feed** (`/cm`): who's asking, for what, whether you know it (green) or not (red), with their
  materials and any tip or gold offered. **Invite**, **Whisper** (your template; shift-click to write your
  own) and **Dismiss** (shift-click ignores them for good). A repeat of the same ask updates the row instead
  of adding one.
- **Alerts with the window closed**: a sound and a chat line for each new request.
- **Availability**: `/cm available`, `busy` (no alerts), `guild` (alerts for guild and whispers only),
  `manual`, `away` (stops listening).
- **Market** (`/cm market [days]`): the enchants asked for most, per hour of chat you watched, and which
  ones you don't know. Time inside instances isn't counted, since chat isn't readable there.
- **Your recipes**: read from the Enchanting window when you open it (`/cm sync`).
- **Orders** (the Orders tab, or `/cm orders`): press **Order** on a lead, or just open a trade with
  someone who asked. Each order shows its enchants, what they still have to bring (**Mats** whispers them
  the list) and what they've paid.
- **Trading**: a bar beside the trade window lists their enchants; a click casts one onto their item (keep
  Enchanting open). When the trade goes through, the enchant is marked done, their materials and gold are
  recorded, and the order completes once everything is done and paid. `/cm ledger` shows what you've earned.
- **Optional**: `/cm thanks on` whispers a thank-you when someone pays; `/cm autoinvite` invites anyone with
  an open request who whispers "inv". Both are off until you turn them on.

It reads Trade, General and other channels, plus say, yell, whispers and guild chat. Adverts, recipe sales
and unrelated chat are left out. Nothing is sent without your click unless you turn on an optional feature.

Recipe links, adverts and a market window are next: see [docs/design.md](docs/design.md).

## Install

Download the zip from a release (or CI), and unzip it into
`World of Warcraft/_forever_/Interface/AddOns/`.

## Develop

- Tests: `luajit tests/run.lua` (LuaJIT is Lua 5.1, like the game). `luajit tests/run.lua crusader` runs
  matching tests only.
- Package: `tools/package.sh [version]` writes `dist/Commerce-<version>.zip`.
- Recipe catalog: `node tools/catalog.mjs` rebuilds it from [anvil](https://github.com/fayedintoyou/anvil)'s
  recipe list and Wowhead's Forever tooltips.

MIT licensed.
