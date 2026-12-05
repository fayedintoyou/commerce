# The crafting area

What crafting earns: prices, every profession's recipes, profit per craft, disenchanting. Code in
`Commerce/Areas/Crafting/`, tests in `tests/crafting/`. The overview is in [design.md](design.md).

| Folder | What's there |
|---|---|
| `Domain/` | Pure services: `PriceService`, `RecipeBook`, `CraftService`, `Disenchant` (ported from KorwinEconomy, MIT; the file keeps the notice). |
| `App/` | `Crafting`: builds the services, reads profession windows and merchants, and the `/cm` commands. |
| `UI/` | `CraftBlock` (profit lines in the profession window), `Recipes` (the ranked window), `ItemTooltip`. |
| `Data.lua` | Its settings, `db.recipes` and `db.vendorPrices` (account-wide), `priceOverrides` in a market, `professions` in a character, and its migrations. |

It publishes one function for other areas: `materialsCost(recipeId)`, what an enchant's materials cost the
enchanter in copper, or nil when a price is unknown.

## Absorbed from KorwinEconomy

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

## Roadmap

| Release | Scope |
|---|---|
| **0.5 Craft prices** *(built)* | Prices (`PriceService`): Auctionator through `Auctionator.API.v1`, vendor prices learned at merchants (per item in a pack, the reputation discount in), Auctionator's recorded vendor prices, `/cm price` overrides per market; a reagent costs its cheapest source; the auction cut is a setting (`/cm cut`). Profit per craft (`CraftService`): cost, vendor and auction profit, buy-below per reagent, the average of multi-output crafts, unknown kept unknown. Every profession's recipes read from its window and kept per character (`RecipeBook`), with a read-next click. The block under the selected recipe (below Auctionator's lines when shown) with a hover breakdown; the Recipes window ranked by vendor, auction or best, a click opening the recipe. The disenchant table (ported from KorwinEconomy, MIT), an opt-in tooltip value and a sell-or-disenchant verdict (`/cm de`). A minimap button; settings for it, the block and the tooltip. Orders price the enchanter's own materials with it. Not yet: high-margin adverts (a fee less its materials, both now known). |
| **0.8 Optimisation** | Which recipes to buy next (break-even orders), material reservations and shortages, a shopping list. |

Market data and cooldowns (0.6) are planned as their own area, `marketdata`; this area will show what it
publishes (median price, sale rate, trend) when it's loaded.
