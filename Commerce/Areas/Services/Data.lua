-- The services area's saved data: its settings, its tables in each market and character, and its
-- migrations. Pure Lua. Only this area reads or writes these tables.
local _, ns = ...
local area = ns.Modules:area("services")

area:defaults({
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
})

area:marketTables(function(m)
  m.leads, m.nextLead = {}, 1
  m.observations, m.hourly, m.daily, m.coverage, m.episodes = {}, {}, {}, {}, {}
  m.orders, m.nextOrder, m.customers, m.transactions = {}, 1, {}, {}
end)

area:characterTables(function(c)
  c.known, c.synced = {}, nil -- the enchants this character has learned, and when that was last read
end)

-- This area's migrations, numbered from 1. Add the next one below; never edit an old one.
-- (What came before areas is frozen in Core/Database.lua.)
--
--   area:migration(1, function(db) ... end)
