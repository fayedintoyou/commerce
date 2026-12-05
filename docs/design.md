# Commerce design

Commerce is a WoW Forever addon for enchanters selling their services. It finds customers in chat, runs
their orders, and counts what the market asks for. It's open source (MIT), needs no other addon, and has no
backend. Enchanting comes first. The core is written so other professions can be added later, but none are
built ahead of need.

This revises the initial proposal (December 2026). The main changes:

- **It covers everything Enchanting4Ever does, and more.** Enchanting4Ever is a closed (All Rights Reserved)
  Forever addon with a live customer feed, orders, a trade-window enchant bar and adverts. Commerce matches
  all of that so it can replace it, under our own control. It's written from scratch: nothing is copied from
  Enchanting4Ever or any other closed addon.
- **Passive market intelligence ships in 0.1, not 0.3.** It's what sets Commerce apart: demand per hour of
  chat watched, unknown-recipe demand, and later the ledger.
- **The recipe catalog comes from Forever data.** About 95 of Forever's enchants changed materials from
  Classic. `tools/catalog.mjs` builds the catalog from anvil's audited recipe list and Wowhead's Forever
  tooltips.
- **Forever carries Midnight's addon rules.** Inside instances, chat reaches addons as secret values and
  addons can't message players. Commerce skips secret messages, and it counts only time outside instances as
  watched.

## Domain

Observations, leads, orders and transactions are separate facts. One is never inferred from another.

| Record | What it is |
|---|---|
| Recipe | Canonical id (the crafting spell id), slot, effect, size, reagents. Generated. |
| Known recipes | What each character has learned, read from the profession window. |
| Observation | One parsed chat line: who, where, when, kind, enchants, parser version. Kept 14 days. |
| Demand episode | One person asking for one set of enchants; repeats within the window count once. |
| Lead | One person currently asking. The feed shows these. |
| Order | Accepted work: one line per enchant, who brings its materials and the fee it was quoted at, materials received, paid so far, tips. |
| Customer | Name, first and last seen, orders, net spent, tips, the player's note. |
| Transaction | One finished trade: money and items each way, enchants cast in it, `observed` until the player confirms. |

Lead: `new → contacted → invited → (accepted → order) | dismissed | expired`. A person dismissed who asks
for something new comes back; one repeating the same ask doesn't.

Order: `accepted → completed | cancelled`; the lines say what's done. A finished trade marks done each
enchant cast onto their item during it (one per trade, since the "will not be traded" slot holds one item),
uses up that enchant's share of the materials they handed over, and adds the gold. An order with every line
done and something paid completes itself. Trades are evidence, not proof: the player can mark lines, change
who brings materials, and complete or cancel by hand.

A trade counts as finished when both sides had accepted when the window closed, or when the game says
"Trade complete" (the two can arrive in either order). Anything else was cancelled, and an enchant cast in a
cancelled trade never happened.


## Areas

The addon is split into areas, each a folder under `Commerce/Areas/` with its own services, wiring,
windows, saved tables and tests, so two people can build in two areas at once:

| Area | What it's for | Design |
|---|---|---|
| `services` | Leads, orders, trades, fees and quotes, adverts, customers, the chat parser, the demand market. | [services.md](services.md) |
| `crafting` | Prices, the recipe book, craft profit, disenchanting, the profession-window block, the Recipes window, item tooltips. | [crafting.md](crafting.md) |
| `marketdata` *(next)* | Umbral Market data and cooldowns. | |

Core is what they share: `Core/` (money and text helpers, the EventBus, the Database, the module registry,
the `app` object, the minimap button), `Professions/` (the catalog, the vocabulary, the recipe index) and
the game adapter.

**An area registers itself.** `Core/Modules.lua` is a small registry. An area's files register its `/cm`
commands and help lines, the game events it wants, its default settings, its migrations, its windows and
live-feed tabs, and its start hooks. `Bootstrap.lua` loads the saved data and runs what's registered; it
names no area, and neither does the `/cm` dispatcher, the live feed's tab strip or the minimap button.
Adding an area is a new folder and its lines in `Commerce.toc`. Either area can be left out of the load
list and the addon still runs (`tests/core/areas_spec.lua`).

**Areas meet in two places only:**

- The EventBus (`app.bus`). Events so far: `LeadAdded`, `LeadUpdated`, `LeadsChanged`, `KnowledgeChanged`,
  `MarketChanged`, `OrdersChanged`, `CustomersChanged`, `TradeOpened`, `TradeChanged`, `TradeCompleted`,
  `TradeClosed`, `TradeRecorded` (services); `PricesChanged`, `RecipesRead`, `ItemInfoReceived`,
  `CraftSettingsChanged` (crafting; the minimap button listens to the last).
- Published functions: an area calls `area:provide(name, fn)`, another looks it up with
  `ns.Modules:find(name)` and gets nil when the provider isn't loaded.

  | Name | Provided by | Used by | What |
  |---|---|---|---|
  | `materialsCost` | crafting | services (order quotes) | `function(recipeId)` → copper the enchant's materials cost the enchanter, or nil if unknown. |

No area calls another's services or windows directly, or reads another's saved tables.

## Storage

`CommerceDB` is account-wide. It's split into markets (one per realm and faction) and characters; those two
are shared containers, and each area keeps its own tables inside them (its `Data.lua` says which) and
leaves the others' alone. Recipes read from profession windows and learned vendor prices are account-wide;
price overrides belong to a market; which recipes a character knows belongs to the character. Raw chat
isn't kept, only parsed observations. Everything has a retention setting (the area's `Data.lua`).
SavedVariables are only written at logout or `/reload`, so a crash loses that session.

Schema changes are numbered per area: `db.schema = { core = n, services = n, crafting = n }`, each area
holding its own list in its `Data.lua`, so two areas never claim the same number. Before areas there was one
global number; those four migrations are frozen in `Core/Database.lua`, and data saved by an older release
runs the rest of them once, then starts every area at 0.

## Layers

Inside an area, and in Core, the layers are the same:

| Layer | Files | Game API? |
|---|---|---|
| UI | `Areas/<Area>/UI/`, `Core/UI/` | yes |
| App wiring | `Areas/<Area>/App/`, `Bootstrap.lua` | only through the adapter |
| Services | `Areas/<Area>/Domain/` | no |
| Saved data | `Areas/<Area>/Data.lua`, `Core/Database.lua` | no |
| Shared kernel | `Core/` (but `Core/UI/`), `Professions/` | no |
| Game adapter | `Adapters/WoW/`, one file per thing it talks to (Client, Chat, Party, Trade, TradeSkill, Items, Merchant, Auctionator), all filling `ns.WoW` | only here and UI |

Services take a clock and data tables, so `tests/<area>/` runs them under plain LuaJIT. Each area's
`client_spec.lua` runs the whole addon against a fake client (`tests/support/`).

## Roadmap

Each area's file has its releases in full.

| Release | Area | Scope |
|---|---|---|
| **0.1 Foundation** *(built)* | [services](services.md) | Catalog, parser, leads, the live feed, passive demand. |
| **0.2 Orders and trade** *(built)* | [services](services.md) | Orders, the trade window, session gold, customers. |
| **0.3 Adverts and links** *(built)* | [services](services.md) | Links and the advert builder. |
| **0.4 Market window** *(built)* | [services](services.md) | The Market window. |
| **0.5 Craft prices** *(built)* | [crafting](crafting.md) | Prices, every profession's recipes, profit per craft, disenchanting. |
| **0.6 Market data and cooldowns** | marketdata | Companion script and `CommerceMarket.lua`, median and sale rate and trend in the panel, profit per day, cooldowns per character, alchemy transmute leads with the fee verdict. |
| **0.7 Business** | [services](services.md) | Quotes, tips, ledger against prediction, customer history. |
| **0.8 Optimisation** | [crafting](crafting.md) | Which recipes to buy next, reservations and shortages, a shopping list. |
| **1.0** | all | Polished UI, settings panel, docs, performance, stable data. |

## Rules that hold throughout

- Contact is always the player's click. Nothing whispers or invites on its own, except the two opt-in 0.2
  features (thank-you on payment, invite on "inv"), which are off until turned on.
- Money is whole copper. A missing price is unknown, never zero.
- Auctionator only through `Auctionator.API.v1`; its code isn't read or copied.
- Umbral Market prices, if ever shown, carry the visible "Data by Umbral Market" credit.
- No shared libraries with muster or anvil until real duplication earns one.
