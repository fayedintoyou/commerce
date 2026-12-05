-- CommerceDB, the SavedVariables table. Account-wide, split by realm-and-faction (one market) and by
-- character (what each knows). Each schema change gets a numbered migration below; never edit an old one.
local _, ns = ...
local Database = {}
ns.Database = Database

Database.SCHEMA = 4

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
  orderFromTrade = true,      -- opening a trade with someone who asked starts their order
  thankOnPayment = false,     -- whisper a thank-you when a customer pays (automatic: off until checked in game)
  autoInvite = false,         -- invite someone with an open request who whispers "inv" (automatic: off until checked)
  auctionCut = 0.05,          -- the auction house's cut of a sale (Blackwater's neutral house takes 0.15)
  craftBlock = true,          -- profit lines under the selected recipe in the profession window
  minimapButton = true,
  disenchantTooltip = false,  -- disenchant value and verdict on item tooltips
}

local migrations = {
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
    m = {
      leads = {}, nextLead = 1, observations = {}, hourly = {}, daily = {}, coverage = {}, episodes = {},
      orders = {}, nextOrder = 1, customers = {}, transactions = {}, priceOverrides = {},
    }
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
