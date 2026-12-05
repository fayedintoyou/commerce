-- Prices, recipe profit and the recipe book: the 0.5 services, with fake game answers.
local VIAL, DUST, ESSENCE, SHARD, POTION, BOOTS = 3371, 10940, 10938, 10978, 118, 2000

-- A world of prices: auction[id], auctionatorVendor[id], items[id] = { sellPrice, classId, quality, itemLevel }.
local function world(t)
  t = t or {}
  local db = ns.Database.load(nil)
  local m = ns.Database.market(db, "X-Horde")
  local auction, av, items = t.auction or {}, t.auctionatorVendor or {}, t.items or {}
  local prices = ns.PriceService.new({ vendor = db.vendorPrices, overrides = m.priceOverrides }, db.settings, {
    auction = function(id) return auction[id] end,
    auctionAge = function(id) return auction[id] and 2 or nil end,
    auctionatorVendor = function(id) return av[id] end,
    item = function(id) return items[id] end,
  })
  return prices, db, { auction = auction, items = items, auctionatorVendor = av }
end

local function recipe(t)
  local reagents = {}
  for _, r in ipairs(t.reagents) do table.insert(reagents, { ids = type(r[1]) == "table" and r[1] or { r[1] }, qty = r[2] }) end
  return { id = t.id or 1, name = t.name or "Thing", output = t.output, made = t.made or { 1, 1 }, reagents = reagents }
end

describe("prices", function()
  it("learns vendor prices per item, packs included, and counts new and changed", function()
    local prices = world()
    local fresh, changed = prices:learnMerchant({ { itemId = VIAL, price = 170, count = 5 }, { itemId = DUST, price = 30, count = 1 } }, 100)
    eq({ fresh, changed }, { 2, 0 })
    eq(prices:vendor(VIAL), 34, "5 vials for 170c is 34c each")
    eq({ prices:learnMerchant({ { itemId = VIAL, price = 170, count = 5 } }, 200) }, { 0, 0 }, "same price again")
    eq({ prices:learnMerchant({ { itemId = VIAL, price = 160, count = 5 } }, 300) }, { 0, 1 }, "a better standing")
    eq(prices:vendor(VIAL), 32)
  end)

  it("falls back to Auctionator's recorded vendor price", function()
    local prices = world({ auctionatorVendor = { [VIAL] = 40 } })
    eq({ prices:vendor(VIAL) }, { 40, "auctionator" })
    prices:learnMerchant({ { itemId = VIAL, price = 170, count = 5 } }, 1)
    eq({ prices:vendor(VIAL) }, { 34, "learned" }, "what this character was charged wins")
  end)

  it("prices a reagent at its cheapest source, a tie going to the vendor, and an override over all", function()
    local prices = world({ auction = { [VIAL] = 30, [DUST] = 50 } })
    prices:learnMerchant({ { itemId = VIAL, price = 170, count = 5 }, { itemId = DUST, price = 50, count = 1 } }, 1)
    local vial = prices:reagent(VIAL)
    eq({ vial.price, vial.source }, { 30, "auction" })
    local dust = prices:reagent(DUST)
    eq({ dust.price, dust.source }, { 50, "vendor" }, "equal: the vendor's is surer")
    prices:setOverride(VIAL, 99)
    eq({ prices:reagent(VIAL).price, prices:reagent(VIAL).source }, { 99, "override" })
    prices:setOverride(VIAL, nil)
    eq(prices:reagent(VIAL).source, "auction", "cleared")
  end)

  it("leaves a price nobody knows unknown, not zero", function()
    local prices = world({ items = { [BOOTS] = { sellPrice = 0 } } })
    eq(prices:reagent(VIAL).price, nil)
    eq(prices:auctionSale(VIAL), nil)
    eq({ prices:vendorSale(VIAL) }, { nil, "unknown" }, "the client hasn't described it")
    eq({ prices:vendorSale(BOOTS) }, { nil, "not bought" })
  end)

  it("takes the auction cut, which is a setting", function()
    local prices, db = world({ auction = { [POTION] = 1000 } })
    eq(prices:auctionSale(POTION), 950)
    db.settings.auctionCut = 0.15 -- Blackwater's neutral house
    eq(prices:auctionSale(POTION), 850)
    db.settings.auctionCut = 7 -- nonsense: back to 5%
    eq(prices:cut(), 0.05)
  end)
end)

describe("a craft's profit", function()
  it("costs the reagents, and sells to a vendor and at auction after the cut", function()
    local prices = world({ auction = { [DUST] = 100, [ESSENCE] = 300, [POTION] = 1000 }, items = { [POTION] = { sellPrice = 500 } } })
    local r = ns.CraftService.new(prices):analyse(recipe({ output = POTION, reagents = { { DUST, 2 }, { ESSENCE, 1 } } }))
    eq(r.cost, 500)
    eq(r.revenue, { vendor = 500, auction = 950 })
    eq(r.profit, { vendor = 0, auction = 450, best = 450, bestKind = "auction" })
    -- Dust: the others cost 300, so at auction 650 is left for 2 dust; to a vendor 200.
    eq(r.reagents[1].buyBelow, { vendor = 100, auction = 325 })
    eq(r.reagents[2].buyBelow, { vendor = 300, auction = 750 })
  end)

  it("counts the average of a craft that makes several", function()
    local prices = world({ auction = { [DUST] = 100, [POTION] = 100 }, items = { [POTION] = { sellPrice = 40 } } })
    local r = ns.CraftService.new(prices):analyse(recipe({ output = POTION, made = { 1, 3 }, reagents = { { DUST, 1 } } }))
    eq(r.made, 2)
    eq(r.revenue, { vendor = 80, auction = 190 })
    eq(r.profit.auction, 90)
  end)

  it("keeps the profit unknown when a reagent has no price", function()
    local prices = world({ auction = { [DUST] = 100, [POTION] = 1000 }, items = { [POTION] = { sellPrice = 500 } } })
    local r = ns.CraftService.new(prices):analyse(recipe({ output = POTION, reagents = { { SHARD, 1 }, { DUST, 1 } } }))
    eq(r.cost, nil)
    eq(r.missing, { SHARD })
    eq(r.profit, {}, "no profit made up")
    eq(r.revenue.auction, 950, "what it sells for is still known")
    eq(r.reagents[2].buyBelow, {}, "nor a buy-below")
  end)

  it("uses the cheapest of a slot's alternatives", function()
    local prices = world({ auction = { [VIAL] = 80, [DUST] = 60 } })
    local r = ns.CraftService.new(prices):analyse(recipe({ reagents = { { { VIAL, DUST, SHARD }, 2 } } }))
    eq({ r.reagents[1].itemId, r.cost }, { DUST, 120 })
  end)

  it("says vendors don't buy, and prices an enchant's materials without a sale", function()
    local prices = world({ auction = { [DUST] = 60 }, items = { [BOOTS] = { sellPrice = 0 } } })
    local crafts = ns.CraftService.new(prices)
    local r = crafts:analyse(recipe({ output = BOOTS, reagents = { { DUST, 1 } } }))
    truthy(r.notBought, "not bought")
    eq(r.profit.vendor, nil)
    local enchant = crafts:analyse(ns.CraftService.fromCatalog(ns.Registry.get("enchanting").index:get(7457)))
    eq({ enchant.output, enchant.cost }, { nil, 120 }, "Minor Stamina bracer: 2 Strange Dust")
  end)

  it("ranks recipes by profit, unknown last", function()
    local prices = world({ auction = { [DUST] = 100, [POTION] = 1000, [VIAL] = 500 }, items = { [POTION] = { sellPrice = 50 }, [VIAL] = { sellPrice = 900 } } })
    local crafts = ns.CraftService.new(prices)
    local list = {
      { recipe = recipe({ id = 1, name = "Potion", output = POTION, reagents = { { DUST, 1 } } }), profession = "Alchemy" },
      { recipe = recipe({ id = 2, name = "Vial", output = VIAL, reagents = { { DUST, 1 } } }), profession = "Alchemy" },
      { recipe = recipe({ id = 3, name = "Mystery", output = POTION, reagents = { { SHARD, 1 } } }), profession = "Alchemy" },
    }
    local ids = function(rows) local out = {} for _, r in ipairs(rows) do table.insert(out, r.id) end return out end
    eq(ids(crafts:rank(list, "auction")), { 1, 2, 3 })
    eq(ids(crafts:rank(list, "vendor")), { 2, 1, 3 })
    eq(ids(crafts:rank(list, "best")), { 1, 2, 3 }, "850 at auction beats 800 at a vendor")
    eq(crafts:rank(list, "best")[1].profession, "Alchemy")
  end)
end)

describe("the recipe book", function()
  local function read(id, name, learned)
    local recipes = {}
    for _, r in ipairs(learned) do recipes[r] = { name = name .. " " .. r, reagents = {} } end
    return { id = id, name = name, learned = learned, recipes = recipes }
  end

  it("keeps each profession read, and lists what's known across them", function()
    local db = ns.Database.load(nil)
    local c = ns.Database.character(db, "Faye-X")
    local book = ns.RecipeBook.new(db.recipes, c.professions)
    eq(book:record(read(171, "Alchemy", { 3, 1 }), 10), 2)
    eq(book:record(read(197, "Tailoring", { 7 }), 20), 1)
    eq(book:record(read(164, "Blacksmithing", {}), 30), nil, "an empty list isn't kept")
    local known = {}
    for _, k in ipairs(book:known()) do table.insert(known, k.recipe.id .. k.profession) end
    eq(known, { "1Alchemy", "3Alchemy", "7Tailoring" })
    eq(book:recipe(3).profession, 171)
    local unread = book:unread({ { id = 171, name = "Alchemy" }, { id = 182, name = "Herbalism" }, { id = 164, name = "Blacksmithing" } })
    eq(unread, { { id = 164, name = "Blacksmithing" } }, "herbalism has nothing to read")
    eq(book:read()[1], { id = 171, name = "Alchemy", count = 2, t = 10 })
  end)

  it("forgets a recipe this character no longer has when the profession is read again", function()
    local db = ns.Database.load(nil)
    local c = ns.Database.character(db, "Faye-X")
    local book = ns.RecipeBook.new(db.recipes, c.professions)
    book:record(read(171, "Alchemy", { 1, 2 }), 1)
    book:record(read(171, "Alchemy", { 2 }), 2)
    eq(#book:known(), 1)
  end)
end)

describe("saved data from before 0.5", function()
  it("gains recipes, vendor prices and overrides", function()
    local old = { schema = 2, markets = { ["X-Horde"] = { leads = {}, orders = {} } }, characters = { ["Faye-X"] = { known = {} } },
      settings = {}, ignored = {} }
    local db = ns.Database.load(old)
    eq(db.schema, ns.Database.SCHEMA)
    eq({ db.recipes, db.vendorPrices }, { {}, {} })
    eq(db.markets["X-Horde"].priceOverrides, {})
    eq(db.characters["Faye-X"].professions, {})
    eq({ db.settings.auctionCut, db.settings.craftBlock, db.settings.minimapButton, db.settings.disenchantTooltip },
      { 0.05, true, true, false })
  end)
end)
