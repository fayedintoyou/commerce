-- The crafting area's saved data: its settings, its tables in each market and character, and its
-- migrations. Pure Lua. Only this area reads or writes these tables (db.recipes and db.vendorPrices,
-- account-wide, are its too).
local _, ns = ...
local area = ns.Modules:area("crafting")

area:defaults({
  auctionCut = 0.05,          -- the auction house's cut of a sale (Blackwater's neutral house takes 0.15)
  craftBlock = true,          -- profit lines under the selected recipe in the profession window
  disenchantTooltip = false,  -- disenchant value and verdict on item tooltips
})

area:marketTables(function(m)
  m.priceOverrides = {}
end)

area:characterTables(function(c)
  c.professions = {}
end)

-- This area's migrations, numbered from 1. Add the next one below; never edit an old one.
-- (What came before areas is frozen in Core/Database.lua.)
--
--   area:migration(1, function(db) ... end)
