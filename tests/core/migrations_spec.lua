-- Saved data: versions per area (Core/Database.lua), and data saved before areas, when there was one
-- global version number.

-- The loader exactly as it was at global version 4, the last before areas, to compare against.
local before = {}
assert(loadfile("tests/core/fixtures/database_global4.lua"))("Commerce", before)

local function copy(v)
  if type(v) ~= "table" then return v end
  local out = {}
  for k, x in pairs(v) do out[k] = copy(x) end
  return out
end

-- What a player's saved data looked like at each global version (nil before the first run).
local function savedAt(version)
  if version == 0 then return nil end
  local market = { leads = { { id = 1, sender = "Ann-X", status = "new" } }, nextLead = 2, observations = { { t = 5 } },
    hourly = {}, daily = {}, coverage = {}, episodes = {} }
  local db = {
    schema = version, markets = { ["X-Horde"] = market, ["Y-Alliance"] = { leads = {} } },
    characters = { ["Faye-X"] = { known = { [20034] = true }, synced = 9 } },
    settings = { sound = false, whisperTemplate = "hi %s", fees = { [20034] = 50000 } },
    ignored = { ["Bob-X"] = true },
  }
  if version >= 2 then
    market.orders = {
      { id = 1, customer = "Grim-X", status = "completed", lines = { { recipeId = 20034, done = true } }, paidCopper = 500, tipCopper = 100 },
      { id = 2, customer = "Grim-X", status = "accepted", lines = {}, paidCopper = 0 },
    }
    market.nextOrder = 3
    market.customers = { ["Grim-X"] = { name = "Grim-X", orders = 2, spentCopper = 500 } }
    market.transactions = { { t = 7, customer = "Grim-X", receivedCopper = 500, givenCopper = 0 } }
  end
  if version >= 3 then
    market.orders[1].lateTipCopper = 100
    market.customers["Grim-X"].completed = 1
  end
  if version >= 4 then
    db.recipes = { [2330] = { name = "Elixir", output = 2454, made = { 1, 1 }, reagents = {} } }
    db.vendorPrices = { [3371] = { price = 170, count = 5 } }
    market.priceOverrides = { [10940] = 150 }
    db.markets["Y-Alliance"].priceOverrides = {}
    db.characters["Faye-X"].professions = { [171] = { name = "Alchemy", ids = { 2330 } } }
    db.settings.auctionCut = 0.15
  end
  return db
end

describe("saved data", function()
  for version = 0, 4 do
    it("saved at global version " .. version .. " loads to what it did before areas", function()
      local was = before.Database.load(copy(savedAt(version)))
      local now = ns.Database.load(copy(savedAt(version)))
      eq(was.schema, 4)
      eq(now.schema, { core = 0, services = 0, crafting = 0 }, "a version per area")
      was.schema, now.schema = nil, nil
      eq(now, was, "everything else")
    end)
  end

  it("makes a new market and character with the tables they had before areas", function()
    local was, now = before.Database.load(nil), ns.Database.load(nil)
    eq(ns.Database.market(now, "X-Horde"), before.Database.market(was, "X-Horde"))
    eq(ns.Database.character(now, "Faye-X"), before.Database.character(was, "Faye-X"))
    eq(now.settings, was.settings, "the same default settings")
  end)

  it("runs the old global migrations once only", function()
    -- Global migration 3 counts finished orders onto customers: running it again would count them twice.
    local db = ns.Database.load(savedAt(2))
    eq(db.markets["X-Horde"].customers["Grim-X"].completed, 1)
    db = ns.Database.load(db)
    eq(db.markets["X-Horde"].customers["Grim-X"].completed, 1)
    eq(db.markets["X-Horde"].orders[1].lateTipCopper, 100)
  end)

  -- A registry of made-up areas, each with its own numbered migrations.
  local function areas(ran)
    local r = ns.Modules.new()
    local a, b = r:area("alpha"), r:area("beta")
    a:defaults({ alphaOn = true })
    a:migration(1, function(db) db.alpha = { made = 1 } table.insert(ran, "alpha 1") end)
    a:migration(2, function(db) db.alpha.grown = true table.insert(ran, "alpha 2") end)
    b:migration(1, function(db) db.beta = { from = db.alpha and "after alpha" } table.insert(ran, "beta 1") end)
    b:marketTables(function(m) m.betaThings = {} end)
    return r
  end

  it("runs each area's own migrations on a first run, after the global ones", function()
    local ran = {}
    local db = ns.Database.load(nil, areas(ran))
    eq(ran, { "alpha 1", "alpha 2", "beta 1" })
    eq(db.schema, { alpha = 2, beta = 1 })
    eq(db.markets, {}, "the global migrations made the shared tables")
    eq(db.settings, { alphaOn = true })
    eq(ns.Database.market(db, "X", areas({})), { betaThings = {} }, "a new market gets the areas' tables")
  end)

  it("runs them on data from before areas without losing any of it", function()
    local ran = {}
    local db = ns.Database.load(savedAt(4), areas(ran))
    eq(ran, { "alpha 1", "alpha 2", "beta 1" })
    eq(db.schema, { alpha = 2, beta = 1 })
    eq(db.markets["X-Horde"].priceOverrides, { [10940] = 150 })
    eq(db.settings.sound, false, "a saved setting is kept")
  end)

  it("runs only what an area hasn't run, and each area keeps its own count", function()
    local ran = {}
    local saved = { schema = { alpha = 1 }, alpha = { made = 1 }, markets = {}, characters = {}, settings = { alphaOn = false }, ignored = {} }
    local db = ns.Database.load(saved, areas(ran))
    eq(ran, { "alpha 2", "beta 1" })
    eq(db.schema, { alpha = 2, beta = 1 })
    eq(db.settings.alphaOn, false)
    ran = {}
    ns.Database.load(db, areas(ran))
    eq(ran, {}, "nothing left to run")
  end)

  it("leaves alone the version of an area that isn't loaded", function()
    local saved = { schema = { alpha = 2, beta = 1, gone = 7 }, markets = {}, characters = {}, settings = {}, ignored = {} }
    local db = ns.Database.load(saved, areas({}))
    eq(db.schema, { alpha = 2, beta = 1, gone = 7 })
  end)

  it("lets two areas each add their next migration without sharing a number", function()
    local ran = {}
    local r = areas(ran)
    local db = ns.Database.load(nil, r)
    r:area("alpha"):migration(3, function() table.insert(ran, "alpha 3") end)
    r:area("beta"):migration(2, function() table.insert(ran, "beta 2") end)
    for i = #ran, 1, -1 do ran[i] = nil end
    db = ns.Database.load(db, r)
    eq(ran, { "alpha 3", "beta 2" })
    eq(db.schema, { alpha = 3, beta = 2 })
  end)
end)
