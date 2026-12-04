-- CommerceDB, the SavedVariables table. Account-wide, split by realm-and-faction (one market) and by
-- character (what each knows). Each schema change gets a numbered migration below; never edit an old one.
local _, ns = ...
local Database = {}
ns.Database = Database

Database.SCHEMA = 1

Database.DEFAULTS = {
  dedupeWindow = 15 * 60,     -- a repeat within this many seconds refreshes a lead instead of adding one
  leadLifetime = 30 * 60,     -- a lead nobody acted on expires after this
  keepObservations = 14 * 86400,
  keepHourly = 30 * 86400,
  keepDaily = 180 * 86400,
  keepExpiredLeads = 7 * 86400,
  maxObservations = 5000,
  sound = true,
  alertWhileClosed = true,    -- keep catching requests, with a sound, while the window is hidden
  showUnresolved = true,      -- show "LF ench" with no enchant named
  onlyKnown = false,          -- hide requests for enchants this character doesn't know
  availability = "available", -- available, busy, away, guild, manual
}

local migrations = {
  [1] = function(db)
    db.markets = db.markets or {}
    db.characters = db.characters or {}
    db.settings = db.settings or {}
    db.ignored = db.ignored or {}
  end,
}

--- Brings a saved table (or nil, on first run) up to the current schema and fills missing settings.
function Database.load(saved)
  local db = saved or {}
  db.schema = db.schema or 0
  for version = db.schema + 1, Database.SCHEMA do
    migrations[version](db)
    db.schema = version
  end
  for key, value in pairs(Database.DEFAULTS) do
    if db.settings[key] == nil then db.settings[key] = value end
  end
  return db
end

--- One market: realm and faction share an auction house and a Trade channel.
function Database.market(db, key)
  local m = db.markets[key]
  if not m then
    m = { leads = {}, nextLead = 1, observations = {}, hourly = {}, daily = {}, coverage = {}, episodes = {} }
    db.markets[key] = m
  end
  return m
end

function Database.character(db, key)
  local c = db.characters[key]
  if not c then
    c = { known = {}, synced = nil, professions = {} }
    db.characters[key] = c
  end
  return c
end
