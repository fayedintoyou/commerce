-- The profit of a craft: what its reagents cost, what it makes sold to a vendor or at auction, and the most
-- that can be paid for each reagent (the others held at their price) before a profit is gone. Pure Lua.
--
-- Recipes are RecipeBook's plain tables. A craft that makes several (1 to 3 of a potion, say) counts the
-- average. A missing price stays unknown: a reagent without one leaves the cost unknown, and an unknown
-- cost or sale leaves the profit unknown. Every figure is whole copper.
local _, ns = ...
local CraftService = {}
CraftService.__index = CraftService
ns.CraftService = CraftService

CraftService.KINDS = { "vendor", "auction" }

local function round(x) return x and math.floor(x + 0.5) or nil end

function CraftService.new(prices)
  return setmetatable({ prices = prices }, CraftService)
end

--- How many one craft makes, on average.
function CraftService.made(recipe)
  local made = recipe.made or {}
  local fewest = tonumber(made[1]) or 1
  local most = tonumber(made[2]) or fewest
  return (fewest + math.max(fewest, most)) / 2
end

-- The slot's cheapest alternative that has a price, else its first.
local function cheapest(prices, slot)
  local best, first
  for _, id in ipairs(slot.ids) do
    local entry = prices:reagent(id)
    entry.itemId, entry.qty = id, slot.qty
    first = first or entry
    if entry.price and (not best or entry.price < best.price) then best = entry end
  end
  return best or first
end

--- One craft of `recipe`:
---   made            how many it makes, on average; output, the item id (nil for an enchant)
---   reagents        per slot { itemId, qty, price, source, auction, vendor, vendorSource, override,
---                   buyBelow = { vendor, auction } }
---   cost            the reagents together; nil when one has no price (missing lists those item ids)
---   revenue         { vendor, auction }: all it makes, sold (auction after the cut); nil when unknown
---   notBought       vendors won't buy the output
---   profit          { vendor, auction }, and best/bestKind: the higher known of the two
---   disenchant      one output item disenchanted (Disenchant.value), for gear
function CraftService:analyse(recipe)
  local prices = self.prices
  local made = CraftService.made(recipe)
  local result = {
    id = recipe.id, name = recipe.name, output = recipe.output, made = made,
    reagents = {}, missing = {}, revenue = {}, profit = {},
  }
  local cost = 0
  for _, slot in ipairs(recipe.reagents or {}) do
    if slot.ids and #slot.ids > 0 and (slot.qty or 0) > 0 then
      local entry = cheapest(prices, slot)
      table.insert(result.reagents, entry)
      if entry.price then
        cost = cost + entry.price * entry.qty
      else
        table.insert(result.missing, entry.itemId)
      end
    end
  end
  -- Once one is missing the total is unknown.
  result.cost = #result.missing == 0 and round(cost) or nil

  if recipe.output then
    local vendor, why = prices:vendorSale(recipe.output)
    result.notBought = why == "not bought"
    result.revenue.vendor = vendor and round(vendor * made)
    local auction = prices:auctionSale(recipe.output)
    result.revenue.auction = auction and round(auction * made)
    result.disenchant = ns.Disenchant.value(recipe.output, prices)
  end

  for _, kind in ipairs(CraftService.KINDS) do
    local revenue = result.revenue[kind]
    if revenue and result.cost then
      result.profit[kind] = revenue - result.cost
      if not result.profit.best or result.profit[kind] > result.profit.best then
        result.profit.best, result.profit.bestKind = result.profit[kind], kind
      end
    end
  end

  -- Each reagent may take everything the others leave of a sale.
  for _, entry in ipairs(result.reagents) do
    entry.buyBelow = {}
    if result.cost then
      local others = result.cost - entry.price * entry.qty
      for _, kind in ipairs(CraftService.KINDS) do
        local revenue = result.revenue[kind]
        if revenue then entry.buyBelow[kind] = math.floor((revenue - others) / entry.qty) end
      end
    end
  end
  return result
end

--- A catalog recipe (Professions/<name>/Catalog.lua) in RecipeBook's shape, so an enchant's materials can
--- be priced before its profession window has been read.
function CraftService.fromCatalog(recipe)
  local reagents = {}
  for _, r in ipairs(recipe.reagents or {}) do table.insert(reagents, { ids = { r[1] }, qty = r[2] }) end
  return { id = recipe.id, name = recipe.name, output = recipe.makes, made = { 1, 1 }, reagents = reagents }
end

--- Every recipe analysed and ranked by profit: `by` is "vendor", "auction" or "best". Unknown profits go
--- last, then by name. `list` holds recipes, or { recipe = ... } entries (RecipeBook:known()).
function CraftService:rank(list, by)
  by = by or "best"
  local rows = {}
  for _, item in ipairs(list) do
    local recipe = item.recipe or item
    local row = self:analyse(recipe)
    row.profession = item.profession
    table.insert(rows, row)
  end
  table.sort(rows, function(a, b)
    local pa, pb = a.profit[by], b.profit[by]
    if pa and pb and pa ~= pb then return pa > pb end
    if (pa == nil) ~= (pb == nil) then return pa ~= nil end
    return tostring(a.name) < tostring(b.name)
  end)
  return rows
end
