# The services area

Selling enchants: reading chat for customers, leads, orders, the trade window, fees and quotes, adverts,
customers, and the count of what the market asks for. Code in `Commerce/Areas/Services/`, tests in
`tests/services/`. The overview, the records and their rules are in [design.md](design.md).

| Folder | What's there |
|---|---|
| `Domain/` | Pure services: `ChatParser`, `LeadService`, `MarketService`, `OrderService`, `TradeService`, `AdvertService`. |
| `App/` | Wiring, one file per topic: `Leads` (chat, alerts, known enchants), `Orders` (orders, the trade window, fees, ledger), `Adverts` (adverts and links), `Market` (watching, `/cm market`), `Customers`, and `Help` (the area's `/cm` help lines). |
| `UI/` | `Live` (the feed's frame) with `LeadsTab`, `OrdersTab` and `AdvertTab`; `TradeBar`, `Market`, `Customers`. |
| `Data.lua` | Its settings, its tables in a market (`leads`, `observations`, `hourly`, `daily`, `coverage`, `episodes`, `orders`, `customers`, `transactions`) and a character (`known`, `synced`), and its migrations. |

It uses one thing from another area: the published function `materialsCost` (from crafting), to price the
materials an enchanter brings. Without it that cost, and any quote that needs it, is unknown.

## Parser

Rules, not a model. A line is normalised, its game links read (enchant links name the recipe exactly), then
tokenised and scanned for slot words, effect words, grades, sizes and material phrases from
`Professions/Enchanting/Vocabulary.lua`. Each effect pairs with its nearest slot and the number before it,
and `RecipeIndex` (`Professions/RecipeIndex.lua`) narrows the candidates:

- **high**: one enchant fits (slot and size given, or a name only one slot has: "crusader", "lotus claw")
- **medium**: several fit ("stam bracers"); the biggest is shown first, with a "?"
- **low**: no slot and no unique name; recorded, not shown as an enchant

Quantities: "crusader x2", "2x crusader" and "both weapons" give a request a count, which becomes that many
order lines. "Pair" and "two" don't count ("a pair of gloves", "two hand"). Filler words ("on a pair of")
don't count against the three-word distance between an effect and its slot.

Message kinds: `buyer`, `seller` (adverts and enchanters' lists), `recipe_sale` / `recipe_wanted` (formulas,
not services), `mention`, `none`. "Anyone selling crusader?" is a buyer. Every misread found in the game
becomes a line in `tests/services/fixtures/chat.lua`.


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


## Fees, quotes and tips

The player sets a fee per enchant (`/cm fee`). A new order line copies the fee in force, so changing a fee
never rewrites an order already agreed. An order's quote is its fees plus, for lines where the enchanter
brings the materials, what those cost. That cost comes from the published function `materialsCost` (the crafting area
provides it; see "Areas" in [design.md](design.md)), and is unknown (nil) when no area does. A quote with any unknown part is unknown. Money
paid in trades counts against the quote first; whatever goes beyond it is a tip, recorded on the trade, the
order and the customer. With no quote, a payment is just a payment. A plain-gold trade within 30 minutes of
an order finishing is a tip on it.

## Roadmap

| Release | Scope |
|---|---|
| **0.1 Foundation** *(built)* | Catalog, parser, known-recipe sync, leads, live feed (Invite / Whisper / Dismiss / Ignore), alerts with the feed closed, availability modes, passive demand and coverage, `/cm market`. |
| **0.2 Orders and trade** *(built)* | Orders from leads (or by trading someone who asked), materials owed and a whisper listing them, the trade window (materials received, gold paid, an enchant bar casting onto their item), session gold, customers, `/cm ledger`. Opt-in: thank-you whisper on payment, invite on "inv". Tips are recorded as payment; telling them apart needs quotes (0.7). |
| **0.3 Adverts and links** *(built)* | Link an enchant (`/cm link`) or the whole book (`/cm book`). An advert builder that fills one 255-character message, with profiles: demand (asked for most in 7 days), rare (fewest other enchanters advertising it), best (highest level), pinned (`/cm pin`). Pinned enchants always go first. The Advert tab shows it and posts it on a click. High margin waits for prices (0.5). |
| **0.4 Market window** *(built)* | `/cm market` or the Market button: a day, week or month of asks per enchant, per watched hour, how many enchanters advertise it, known or where it's learned; filters for what you know and what to learn; customers, unnamed asks and adverts seen. |
| **0.7 Business** | Quotes, tips told apart from payment, ledger against prediction, profit, customer history. |
