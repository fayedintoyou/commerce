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

## Parser

Rules, not a model. A line is normalised, its game links read (enchant links name the recipe exactly), then
tokenised and scanned for slot words, effect words, grades, sizes and material phrases from
`Professions/Enchanting/Vocabulary.lua`. Each effect pairs with its nearest slot and the number before it,
and `RecipeIndex` narrows the candidates:

- **high**: one enchant fits (slot and size given, or a name only one slot has: "crusader", "lotus claw")
- **medium**: several fit ("stam bracers"); the biggest is shown first, with a "?"
- **low**: no slot and no unique name; recorded, not shown as an enchant

Quantities: "crusader x2", "2x crusader" and "both weapons" give a request a count, which becomes that many
order lines. "Pair" and "two" don't count ("a pair of gloves", "two hand"). Filler words ("on a pair of")
don't count against the three-word distance between an effect and its slot.

Message kinds: `buyer`, `seller` (adverts and enchanters' lists), `recipe_sale` / `recipe_wanted` (formulas,
not services), `mention`, `none`. "Anyone selling crusader?" is a buyer. Every misread found in the game
becomes a line in `tests/fixtures/chat.lua`.

## Market intelligence

Demand, seller activity and confirmed sales are counted separately. Demand is per episode, and is divided by
hours watched, so a day spent raiding doesn't look like a quiet market. Hourly buckets keep 30 days, daily
buckets 180. The Market window reads them (`MarketService:report`); `/cm market <days>` prints a summary.

## Adverts

Each known enchant gets a short label ("+9 Stam Bracer", "Crusader"; a name only one slot has drops the
slot, unless it's a plain word like "Speed"). The label list is filled greedily by the profile's score
between the player's opening and closing text, so the message is as full as 255 characters allows. The
proposal's knapsack solver isn't needed: labels are short and similar in length, so greedy filling lands
within a few characters of the limit. Competition is counted from enchanters' adverts the parser already
sees (distinct enchanters per enchant, 7 days).

## Crafting market (absorbed from KorwinEconomy)

Commerce takes over what Faye used KorwinEconomy for, so only one addon is needed. KorwinEconomy is MIT
(copyright handmade0octopus); where a piece is ported rather than rewritten, its file keeps that notice. It's
rebuilt in Commerce's layers: pure services with tests, game calls only in the adapter.

| KorwinEconomy feature | In Commerce |
|---|---|
| Profession window block: profit if sold to a vendor or at auction, "buy below" per reagent, hover breakdown | **Take.** Adds median price, sales per day, profit per day, 7- and 30-day trend and cooldown state when market data is loaded. |
| Recipes window: every known recipe ranked by profit (vendor / auction / best), click opens it | **Take**, ranked by profit per day when sale rates are known. |
| Known recipes across professions ("read next" button, since the client only shows the open profession) | **Take**, generalising 0.1's enchanting sync to every profession. |
| Vendor prices learned at merchants, with the reputation discount; Auctionator's recorded vendor prices | **Take.** |
| ItemTree list-price estimates | **Drop**: an optional dependency, and the pack size isn't published, so estimates can be several times too high. |
| Disenchant table, item tooltip value, recipes by disenchant value | **Take**, written from the published rates. Also a "disenchant or sell" verdict for bag items. |
| Auction tab: listings under a vendor's price, by reading Auctionator's saved price table | **Drop.** Measured on US PvE Horde (3 December 2026), every such flip together came to 44 silver, and reading `AUCTIONATOR_PRICE_DATABASE` breaks the "only `Auctionator.API.v1`" rule. Whole-market lists come from market data instead. |
| Counting the listings the client already holds after a search | **Take** for the shopping list: how many are listed under a price you set. |
| Minimap button, options panel, diagnostics log | **Take** in Commerce's own form. |

New on top of it:

- **Market data.** A companion script on the player's PC writes `CommerceMarket.lua` from Umbral Market's
  free API (house prices, 90-day history, region sale rates, recipes). The addon reads it as an optional
  file and works without it. It isn't a backend: nothing runs in the game but the addon. Shown prices carry
  the "Data by Umbral Market" credit.
- **Cooldowns.** When each character's cooldown crafts (transmutes, Mooncloth) are ready, read when the
  profession window is open and kept per character.
- **Transmute services.** Alchemy joins the registry with the service-worthy recipes and chat words
  ("xmute", "transmute", "tm"). Its leads carry a fee verdict: the product's price minus materials is the
  break-even fee, so a buyer sees whether a tip beats buying the product, and the alchemist whether it beats
  selling it themselves.
- **Ledger against prediction.** A craft's realised profit, from the 0.2 trade records and auction mail,
  next to what the panel predicted.

## Storage

`CommerceDB` is account-wide, with a schema version and numbered migrations. It's split into markets (one per
realm and faction) and characters. Recipes read from profession windows and learned vendor prices are
account-wide; price overrides belong to a market; which recipes a character knows belongs to the character.
Raw chat isn't kept, only parsed observations. Everything has a retention setting (`Core/Database.lua`). SavedVariables are only written at logout or `/reload`, so a crash loses that
session.

## Layers

| Layer | Files | Game API? |
|---|---|---|
| UI | `UI/` | yes |
| App wiring | `Bootstrap.lua`, `App/` | yes (`App/` only through the adapter) |
| Services | `Services/` | no |
| Domain data | `Professions/`, `Core/` | no |
| Game adapter | `Adapters/WoW.lua` | only here |

Services take a clock and data tables, so `tests/` runs them under plain LuaJIT. `tests/client_spec.lua`
runs the whole addon against a fake client.

## Roadmap

| Release | Scope |
|---|---|
| **0.1 Foundation** *(built)* | Catalog, parser, known-recipe sync, leads, live feed (Invite / Whisper / Dismiss / Ignore), alerts with the feed closed, availability modes, passive demand and coverage, `/cm market`. |
| **0.2 Orders and trade** *(built)* | Orders from leads (or by trading someone who asked), materials owed and a whisper listing them, the trade window (materials received, gold paid, an enchant bar casting onto their item), session gold, customers, `/cm ledger`. Opt-in: thank-you whisper on payment, invite on "inv". Tips are recorded as payment; telling them apart needs quotes (0.7). |
| **0.3 Adverts and links** *(built)* | Link an enchant (`/cm link`) or the whole book (`/cm book`). An advert builder that fills one 255-character message, with profiles: demand (asked for most in 7 days), rare (fewest other enchanters advertising it), best (highest level), pinned (`/cm pin`). Pinned enchants always go first. The Advert tab shows it and posts it on a click. High margin waits for prices (0.5). |
| **0.4 Market window** *(built)* | `/cm market` or the Market button: a day, week or month of asks per enchant, per watched hour, how many enchanters advertise it, known or where it's learned; filters for what you know and what to learn; customers, unnamed asks and adverts seen. |
| **0.5 Craft prices** *(built)* | Prices (`PriceService`): Auctionator through `Auctionator.API.v1`, vendor prices learned at merchants (per item in a pack, the reputation discount in), Auctionator's recorded vendor prices, `/cm price` overrides per market; a reagent costs its cheapest source; the auction cut is a setting (`/cm cut`). Profit per craft (`CraftService`): cost, vendor and auction profit, buy-below per reagent, the average of multi-output crafts, unknown kept unknown. Every profession's recipes read from its window and kept per character (`RecipeBook`), with a read-next click. The block under the selected recipe (below Auctionator's lines when shown) with a hover breakdown; the Recipes window ranked by vendor, auction or best, a click opening the recipe. The disenchant table (ported from KorwinEconomy, MIT), an opt-in tooltip value and a sell-or-disenchant verdict (`/cm de`). A minimap button; settings for it, the block and the tooltip. Orders price the enchanter's own materials with it. Not yet: high-margin adverts (a fee less its materials, both now known). |
| **0.6 Market data and cooldowns** | Companion script and `CommerceMarket.lua`, median and sale rate and trend in the panel, profit per day, cooldowns per character, alchemy transmute leads with the fee verdict. |
| **0.7 Business** | Quotes, tips told apart from payment, ledger against prediction, profit, customer history. |
| **0.8 Optimisation** | Which recipes to buy next (break-even orders), material reservations and shortages, a shopping list. |
| **1.0** | Polished UI, settings panel, docs, performance, stable data. |

## Rules that hold throughout

- Contact is always the player's click. Nothing whispers or invites on its own, except the two opt-in 0.2
  features (thank-you on payment, invite on "inv"), which are off until turned on.
- Money is whole copper. A missing price is unknown, never zero.
- Auctionator only through `Auctionator.API.v1`; its code isn't read or copied.
- Umbral Market prices, if ever shown, carry the visible "Data by Umbral Market" credit.
- No shared libraries with muster or anvil until real duplication earns one.

## Fees, quotes and tips

The player sets a fee per enchant (`/cm fee`). A new order line copies the fee in force, so changing a fee
never rewrites an order already agreed. An order's quote is its fees plus, for lines where the enchanter
brings the materials, what those cost. That cost comes from `app:materialsCost(recipeId)`, which is unknown
(nil) until the crafting-market price layer supplies it. A quote with any unknown part is unknown. Money
paid in trades counts against the quote first; whatever goes beyond it is a tip, recorded on the trade, the
order and the customer. With no quote, a payment is just a payment. A plain-gold trade within 30 minutes of
an order finishing is a tip on it.
