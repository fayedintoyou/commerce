-- CommerceDB, the SavedVariables table. Account-wide, split by realm-and-faction (one market) and by
-- character (what each knows). The market and character tables are shared containers: each area keeps its
-- own tables inside them (Areas/<Area>/Data.lua says which) and leaves the others' alone.
--
-- Schema changes are numbered per area: db.schema = { core = n, services = n, crafting = n }. An area's
-- list lives in its own Data.lua (`area:migration(n, fn)`, Core/Modules.lua), so two people adding a
-- migration in different areas never claim the same number. Never edit an old migration.
local _, ns = ...
local Database = {}
ns.Database = Database

local core = ns.Modules:area("core")
core:defaults({
  minimapButton = true,
})
-- Core's own migrations go here: core:migration(1, function(db) ... end)

--- Each area's latest version, as of the last load: what a loaded db.schema equals.
Database.SCHEMA = {}

-- Before areas, saved data had one global version number. These are those migrations, frozen as they were
-- at global version 4: data saved by any older release still runs through them once, then moves to the
-- per-area versions. Nothing is ever added here.
Database.LEGACY_SCHEMA = 4

local LEGACY = {
  [1] = function(db)
    db.markets = db.markets or {}
    db.characters = db.characters or {}
    db.settings = db.settings or {}
    db.ignored = db.ignored or {}
  end,
  -- 0.2: orders, customers and the money seen in trades.
  [2] = function(db)
    for _, m in pairs(db.markets) do
      m.orders, m.nextOrder = m.orders or {}, m.nextOrder or 1
      m.customers, m.transactions = m.customers or {}, m.transactions or {}
    end
  end,
  -- Fees and quotes: tips are now worked out from payment against the quote. Every tip saved before was a
  -- plain-gold tip after the order finished, so it moves to lateTipCopper; and customers count finished
  -- orders, which mark them as regulars.
  [3] = function(db)
    for _, m in pairs(db.markets) do
      for _, order in pairs(m.orders or {}) do
        if order.tipCopper and not order.lateTipCopper then order.lateTipCopper = order.tipCopper end
        if order.status == "completed" then
          local c = m.customers and m.customers[order.customer]
          if c then c.completed = (c.completed or 0) + 1 end
        end
      end
    end
  end,
  -- 0.5: craft prices. Recipes read from profession windows and vendor prices learned at merchants are
  -- account-wide; manual price overrides belong to a market (its auction house).
  [4] = function(db)
    db.recipes = db.recipes or {}
    db.vendorPrices = db.vendorPrices or {}
    for _, m in pairs(db.markets) do m.priceOverrides = m.priceOverrides or {} end
    for _, c in pairs(db.characters) do c.professions = c.professions or {} end
  end,
}

--- Brings a saved table (or nil, on first run) up to date and fills missing settings. Data from before
--- areas (db.schema a number, or missing) first runs the rest of the global migrations; from there every
--- area starts at version 0 and runs its own list. An area that isn't loaded keeps the version it had.
--- @param modules the registry to read areas from; the addon's own when left out.
function Database.load(saved, modules)
  modules = modules or ns.Modules
  local db = saved or {}
  if type(db.schema) ~= "table" then
    db.schema = db.schema or 0
    for version = db.schema + 1, Database.LEGACY_SCHEMA do
      LEGACY[version](db)
      db.schema = version
    end
    db.schema = {}
  end
  for _, area in ipairs(modules.areas) do
    db.schema[area.name] = db.schema[area.name] or 0
    for version = db.schema[area.name] + 1, #area.migrations do
      area.migrations[version](db)
      db.schema[area.name] = version
    end
  end
  for key, value in pairs(modules:defaultSettings()) do
    if db.settings[key] == nil then db.settings[key] = value end
  end
  if modules == ns.Modules then Database.SCHEMA = modules:versions() end
  return db
end

--- One market: realm and faction share an auction house and a Trade channel. Each area adds its tables.
function Database.market(db, key, modules)
  local m = db.markets[key]
  if not m then
    m = {}
    for _, area in ipairs((modules or ns.Modules).areas) do
      for _, fill in ipairs(area.marketHooks) do fill(m) end
    end
    db.markets[key] = m
  end
  return m
end

function Database.character(db, key, modules)
  local c = db.characters[key]
  if not c then
    c = {}
    for _, area in ipairs((modules or ns.Modules).areas) do
      for _, fill in ipairs(area.characterHooks) do fill(c) end
    end
    db.characters[key] = c
  end
  return c
end
