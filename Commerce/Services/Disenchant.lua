-- Disenchanting: what an item breaks down into on average, what that's worth, and whether a bag item is
-- better sold to a vendor, at auction, or disenchanted. Pure Lua.
--
-- Ported from KorwinEconomy's Disenchant.lua. Copyright (c) 2026 handmade0octopus, MIT.
--
-- The game doesn't tell an addon what an item disenchants into, so the table is built in: the Classic rates
-- as players have published them (Warcraft Wiki, "Disenchanting tables"). Quality, item level and weapon or
-- armour decide the result. One Forever difference is taken in, as seen in the game: green weapons of item
-- level 21 to 30 give Greater Magic Essence, not an astral essence. If Forever differs elsewhere, this table
-- is the one place to change.
local _, ns = ...
local Disenchant = {}
ns.Disenchant = Disenchant

local STRANGE_DUST, SOUL_DUST, VISION_DUST, DREAM_DUST, ILLUSION_DUST = 10940, 11083, 11137, 11176, 16204
local LESSER_MAGIC, GREATER_MAGIC = 10938, 10939
local LESSER_ASTRAL, GREATER_ASTRAL = 10998, 11082
local LESSER_MYSTIC, GREATER_MYSTIC = 11134, 11135
local LESSER_NETHER, GREATER_NETHER = 11174, 11175
local LESSER_ETERNAL, GREATER_ETERNAL = 16202, 16203
local SMALL_GLIMMERING, LARGE_GLIMMERING = 10978, 11084
local SMALL_GLOWING, LARGE_GLOWING = 11138, 11139
local SMALL_RADIANT, LARGE_RADIANT = 11177, 11178
local SMALL_BRILLIANT, LARGE_BRILLIANT = 14343, 14344
local NEXUS_CRYSTAL = 20725

Disenchant.WEAPON, Disenchant.ARMOUR = 2, 4         -- item classes
local UNCOMMON, RARE, EPIC = 2, 3, 4                -- qualities
local TOP = 1000 -- the last band of each quality holds above it too: Forever has no later materials

-- Green: bands by the highest item level they cover. A dust, an essence and maybe a shard, each
-- { item, fewest, most }, and the chances of the three for armour and for weapons.
local GREEN = {
  { upTo = 15, dust = { STRANGE_DUST, 1, 2 }, essence = { LESSER_MAGIC, 1, 2 }, armour = { 0.80, 0.20 }, weapon = { 0.20, 0.80 } },
  { upTo = 20, dust = { STRANGE_DUST, 2, 3 }, essence = { GREATER_MAGIC, 1, 2 }, shard = { SMALL_GLIMMERING, 1, 1 },
    armour = { 0.75, 0.20, 0.05 }, weapon = { 0.20, 0.75, 0.05 } },
  { upTo = 25, dust = { STRANGE_DUST, 4, 6 }, essence = { LESSER_ASTRAL, 1, 2 }, weaponEssence = { GREATER_MAGIC, 1, 2 },
    shard = { SMALL_GLIMMERING, 1, 1 }, armour = { 0.75, 0.15, 0.10 }, weapon = { 0.15, 0.75, 0.10 } },
  { upTo = 30, dust = { SOUL_DUST, 1, 2 }, essence = { GREATER_ASTRAL, 1, 2 }, weaponEssence = { GREATER_MAGIC, 1, 2 },
    shard = { LARGE_GLIMMERING, 1, 1 }, armour = { 0.75, 0.20, 0.05 }, weapon = { 0.20, 0.75, 0.05 } },
  { upTo = 35, dust = { SOUL_DUST, 2, 5 }, essence = { LESSER_MYSTIC, 1, 2 }, shard = { SMALL_GLOWING, 1, 1 },
    armour = { 0.75, 0.20, 0.05 }, weapon = { 0.20, 0.75, 0.05 } },
  { upTo = 40, dust = { VISION_DUST, 1, 2 }, essence = { GREATER_MYSTIC, 1, 2 }, shard = { LARGE_GLOWING, 1, 1 },
    armour = { 0.75, 0.20, 0.05 }, weapon = { 0.20, 0.75, 0.05 } },
  { upTo = 45, dust = { VISION_DUST, 2, 5 }, essence = { LESSER_NETHER, 1, 2 }, shard = { SMALL_RADIANT, 1, 1 },
    armour = { 0.75, 0.20, 0.05 }, weapon = { 0.20, 0.75, 0.05 } },
  { upTo = 50, dust = { DREAM_DUST, 1, 2 }, essence = { GREATER_NETHER, 1, 2 }, shard = { LARGE_RADIANT, 1, 1 },
    armour = { 0.75, 0.20, 0.05 }, weapon = { 0.20, 0.75, 0.05 } },
  { upTo = 55, dust = { DREAM_DUST, 2, 5 }, essence = { LESSER_ETERNAL, 1, 2 }, shard = { SMALL_BRILLIANT, 1, 1 },
    armour = { 0.75, 0.20, 0.05 }, weapon = { 0.22, 0.75, 0.03 } },
  { upTo = 60, dust = { ILLUSION_DUST, 1, 2 }, essence = { GREATER_ETERNAL, 1, 2 }, shard = { LARGE_BRILLIANT, 1, 1 },
    armour = { 0.75, 0.20, 0.05 }, weapon = { 0.22, 0.75, 0.03 } },
  { upTo = TOP, dust = { ILLUSION_DUST, 2, 5 }, essence = { GREATER_ETERNAL, 2, 3 }, shard = { LARGE_BRILLIANT, 1, 1 },
    armour = { 0.75, 0.20, 0.05 }, weapon = { 0.22, 0.75, 0.03 } },
}

-- Blue: one shard, now and then a Nexus Crystal instead. { upTo, { item, chance }... }
local BLUE = {
  { upTo = 25, { SMALL_GLIMMERING, 1 } },
  { upTo = 30, { LARGE_GLIMMERING, 1 } },
  { upTo = 35, { SMALL_GLOWING, 1 } },
  { upTo = 40, { LARGE_GLOWING, 1 } },
  { upTo = 45, { SMALL_RADIANT, 1 } },
  { upTo = 50, { LARGE_RADIANT, 1 } },
  { upTo = 55, { SMALL_BRILLIANT, 1 } },
  { upTo = TOP, { LARGE_BRILLIANT, 0.995 }, { NEXUS_CRYSTAL, 0.005 } },
}

-- Purple: one material, its count by item level. { from, upTo, item, fewest, most }
local PURPLE = {
  { 40, 45, SMALL_RADIANT, 2, 4 },
  { 46, 50, LARGE_RADIANT, 2, 4 },
  { 51, 55, SMALL_BRILLIANT, 2, 4 },
  { 56, 60, NEXUS_CRYSTAL, 1, 1 },
  { 61, TOP, NEXUS_CRYSTAL, 1, 2 },
}

local function band(bands, itemLevel)
  for _, b in ipairs(bands) do
    if itemLevel <= b.upTo then return b end
  end
end

--- What an item of this class, quality and item level disenchants into, on average:
--- { { itemId, chance, count }... }, count being the mean of the fewest and the most; nil when it can't be.
function Disenchant.outcomes(classId, quality, itemLevel)
  if (classId ~= Disenchant.WEAPON and classId ~= Disenchant.ARMOUR) or type(quality) ~= "number"
    or type(itemLevel) ~= "number" then
    return nil
  end
  local outcomes = {}
  local function add(material, chance)
    if material and chance and chance > 0 then
      table.insert(outcomes, { itemId = material[1], chance = chance, count = (material[2] + material[3]) / 2 })
    end
  end
  if quality == UNCOMMON and itemLevel >= 5 then
    local b = band(GREEN, itemLevel)
    local weapon = classId == Disenchant.WEAPON
    local chances = weapon and b.weapon or b.armour
    add(b.dust, chances[1])
    add(weapon and b.weaponEssence or b.essence, chances[2])
    add(b.shard, chances[3])
  elseif quality == RARE and itemLevel >= 1 then
    for _, result in ipairs(band(BLUE, itemLevel)) do add({ result[1], 1, 1 }, result[2]) end
  elseif quality == EPIC then
    for _, row in ipairs(PURPLE) do
      if itemLevel >= row[1] and itemLevel <= row[2] then add({ row[3], row[4], row[5] }, 1) end
    end
  end
  return #outcomes > 0 and outcomes or nil
end

local function round(x) return x and math.floor(x + 0.5) or nil end

--- One item disenchanted, on average, priced with `prices` (a PriceService). nil when it can't be
--- disenchanted or the client hasn't described it yet. Otherwise:
---   vendor    its materials sold to a vendor; nil while a material's sell price is unknown
---   auction   its materials sold at auction after the cut; nil when a material has no auction price
---   atLeast   when some materials have no auction price: what the priced ones come to (a floor, not a value)
---   outcomes  { itemId, chance, count, vendor, auction } per material
function Disenchant.value(id, prices)
  local item = prices:item(id)
  if not item then return nil end
  local outcomes = Disenchant.outcomes(item.classId, item.quality, item.itemLevel)
  if not outcomes then return nil end
  local vendor, auction, unpriced = 0, 0, 0
  for _, o in ipairs(outcomes) do
    local each = o.chance * o.count
    o.vendor = prices:vendorSale(o.itemId)
    o.auction = prices:auctionSale(o.itemId)
    local info = prices:item(o.itemId)
    if vendor and info and info.sellPrice ~= nil then vendor = vendor + each * (o.vendor or 0) else vendor = nil end
    if o.auction then auction = auction + each * o.auction else unpriced = unpriced + 1 end
  end
  return {
    outcomes = outcomes, vendor = round(vendor),
    auction = unpriced == 0 and round(auction) or nil,
    atLeast = (unpriced > 0 and auction > 0) and round(auction) or nil,
  }
end

--- What to do with one of an item from the bags: { vendor, auction, disenchant, best, value }. Each figure
--- is what that choice brings in (auction after the cut; disenchant is its materials sold at auction), nil
--- when unknown. best names the highest known ("vendor", "auction" or "disenchant"), nil when none is.
function Disenchant.verdict(id, prices)
  local vendor = prices:vendorSale(id)
  local auction = prices:auctionSale(id)
  local de = Disenchant.value(id, prices)
  local v = { vendor = round(vendor), auction = round(auction), disenchant = de and de.auction, detail = de }
  for _, kind in ipairs({ "vendor", "auction", "disenchant" }) do
    if v[kind] and (not v.value or v[kind] > v.value) then v.best, v.value = kind, v[kind] end
  end
  return v
end
