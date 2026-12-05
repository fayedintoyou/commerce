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
- **Market** (`/cm market`, or the Market button): for the last day, week or month, each enchant people
  asked for, how often per hour of chat you watched, and how many other enchanters advertise it. **To learn**
  lists the ones you don't know, with where they're learned. Hover for the materials; shift-click to link.
  Time inside instances isn't counted, since chat isn't readable there.
- **Your recipes**: read from the Enchanting window when you open it (`/cm sync`).
- **Orders** (the Orders tab, or `/cm orders`): press **Order** on a lead, or just open a trade with
  someone who asked. Each order shows its enchants, what they still have to bring (**Mats** whispers them
  the list) and what they've paid.
- **Trading**: a bar beside the trade window lists their enchants; a click casts one onto their item (keep
  Enchanting open). When the trade goes through, the enchant is marked done, their materials and gold are
  recorded, and the order completes once everything is done and paid. `/cm ledger` shows what you've earned.
- **Fees and customers**: `/cm fee crusader 5g` sets your fee for an enchant (`/cm fees` lists them). Fees
  appear in your whisper ("Crusader (5g)"), each order shows paid against its quote, and anything paid beyond
  the quote is counted as a tip. An order keeps the fees it was quoted at. **Customers** (`/cm customers`)
  lists everyone you've done business with: orders, spent, tips, last seen; hover for their orders,
  `/cm note <name> <text>` to remember something about them. People who've ordered before show as regulars
  in your leads.
- **Adverts** (the Advert tab, or `/cm ad`): an advert of your known enchants that fills one Trade message.
  Pick what goes in: `demand` (asked for most this week), `rare` (fewest other enchanters advertise it),
  `best` (highest level) or `pinned`. `/cm pin crusader` keeps an enchant in every advert. Change the words
  around it with `/cm ad opening <text>` and `/cm ad closing <text>`. **Post to Trade** sends it; nothing
  posts on its own.
- **Links**: `/cm link 9 stam bracer` puts the enchant's link in your chat box; `/cm book` links your whole
  enchanting book.
- **Craft prices** (`/cm recipes`, or the minimap button): every recipe you know, in every profession,
  ranked by profit sold to a vendor or at auction (after the 5% cut; `/cm cut 15` at Blackwater). The
  profession window shows the selected recipe's profit, the most to pay for each reagent ("buy below"), and
  what gear disenchants into; hover for the breakdown. Prices come from Auctionator (if you have it), vendor
  prices learned at merchants (your reputation discount included), and your own (`/cm price <item> 50s`). A
  price nobody knows shows as unknown, never as zero. `/cm de <item>` and `/cm detooltip` say whether gear
  is worth more sold or disenchanted.
- **Optional**: `/cm thanks on` whispers a thank-you when someone pays; `/cm autoinvite` invites anyone with
  an open request who whispers "inv". Both are off until you turn them on.

It reads Trade, General and other channels, plus say, yell, whispers and guild chat. Adverts, recipe sales
and unrelated chat are left out. Nothing is sent without your click unless you turn on an optional feature.

Market data and cooldowns are next: see [docs/design.md](docs/design.md), and
[docs/services.md](docs/services.md) and [docs/crafting.md](docs/crafting.md) for each half of the addon.

## Install

Download the zip from a release (or CI), and unzip it into
`World of Warcraft/_forever_/Interface/AddOns/`.

## Develop

- Layout: `Commerce/Areas/<Area>/` holds each area's services, wiring and windows, `Commerce/Core/` what
  they share; an area registers its commands, events and windows itself. [AGENTS.md](AGENTS.md) has the
  rules, and how two people work on it at once.
- Tests: `luajit tests/run.lua` (LuaJIT is Lua 5.1, like the game). `luajit tests/run.lua crusader` runs
  matching tests only.
- Package: `tools/package.sh [version]` writes `dist/Commerce-<version>.zip`.
- Recipe catalog: `node tools/catalog.mjs` rebuilds it from [anvil](https://github.com/fayedintoyou/anvil)'s
  recipe list and Wowhead's Forever tooltips.

MIT licensed.
