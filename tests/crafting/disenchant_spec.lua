-- The disenchant table and the sell-or-disenchant verdict.
local WEAPON, ARMOUR, CLOTH_CLASS = 2, 4, 7
local STRANGE, GREATER_MAGIC, LESSER_ASTRAL, GREATER_ASTRAL, SOUL = 10940, 10939, 10998, 11082, 11083
local SMALL_GLIMMERING, LARGE_GLIMMERING, LARGE_BRILLIANT, NEXUS = 10978, 11084, 14344, 20725
local SWORD, CHEST = 5000, 5001

local function ids(outcomes)
  local out = {}
  for _, o in ipairs(outcomes or {}) do table.insert(out, { o.itemId, o.chance, o.count }) end
  return out
end

local function prices(auction, items)
  local db = ns.Database.load(nil)
  return ns.PriceService.new({ vendor = {}, overrides = {} }, db.settings, {
    auction = function(id) return auction[id] end, item = function(id) return items[id] end,
  })
end

describe("disenchanting", function()
  it("gives a green the band's dust, essence and shard, with weapon and armour chances", function()
    eq(ids(ns.Disenchant.outcomes(ARMOUR, 2, 18)),
      { { STRANGE, 0.75, 2.5 }, { GREATER_MAGIC, 0.20, 1.5 }, { SMALL_GLIMMERING, 0.05, 1 } })
    eq(ids(ns.Disenchant.outcomes(WEAPON, 2, 18)),
      { { STRANGE, 0.20, 2.5 }, { GREATER_MAGIC, 0.75, 1.5 }, { SMALL_GLIMMERING, 0.05, 1 } })
  end)

  it("gives green weapons of item level 21 to 30 Greater Magic Essence on Forever", function()
    eq(ids(ns.Disenchant.outcomes(WEAPON, 2, 24))[2], { GREATER_MAGIC, 0.75, 1.5 })
    eq(ids(ns.Disenchant.outcomes(WEAPON, 2, 30))[2], { GREATER_MAGIC, 0.75, 1.5 })
    eq(ids(ns.Disenchant.outcomes(ARMOUR, 2, 24))[2], { LESSER_ASTRAL, 0.15, 1.5 }, "armour keeps the astral")
    eq(ids(ns.Disenchant.outcomes(ARMOUR, 2, 30))[2], { GREATER_ASTRAL, 0.20, 1.5 })
    eq(ids(ns.Disenchant.outcomes(WEAPON, 2, 31))[1], { SOUL, 0.20, 3.5 })
  end)

  it("gives a blue a shard, and at the top now and then a Nexus Crystal", function()
    eq(ids(ns.Disenchant.outcomes(ARMOUR, 3, 28)), { { LARGE_GLIMMERING, 1, 1 } })
    eq(ids(ns.Disenchant.outcomes(WEAPON, 3, 63)), { { LARGE_BRILLIANT, 0.995, 1 }, { NEXUS, 0.005, 1 } })
  end)

  it("gives a purple shards or crystals by item level", function()
    eq(ids(ns.Disenchant.outcomes(ARMOUR, 4, 58)), { { NEXUS, 1, 1 } })
    eq(ids(ns.Disenchant.outcomes(ARMOUR, 4, 70)), { { NEXUS, 1, 1.5 } })
  end)

  it("won't break down what isn't gear, or isn't green or better", function()
    eq(ns.Disenchant.outcomes(CLOTH_CLASS, 2, 20), nil)
    eq(ns.Disenchant.outcomes(ARMOUR, 1, 20), nil)
    eq(ns.Disenchant.outcomes(ARMOUR, 2, 3), nil, "too low a level")
  end)

  it("values a blue's shard, and leaves an unpriced material unknown", function()
    local items = { [CHEST] = { classId = ARMOUR, quality = 3, itemLevel = 28, sellPrice = 900 }, [LARGE_GLIMMERING] = { sellPrice = 0 } }
    local value = ns.Disenchant.value(CHEST, prices({ [LARGE_GLIMMERING] = 2000 }, items))
    eq({ value.auction, value.vendor }, { 1900, 0 })
    local unknown = ns.Disenchant.value(CHEST, prices({}, items))
    eq({ unknown.auction, unknown.atLeast }, { nil, nil })
  end)

  it("gives a floor, not a value, when only some materials have prices", function()
    local items = { [SWORD] = { classId = WEAPON, quality = 3, itemLevel = 63 } }
    local value = ns.Disenchant.value(SWORD, prices({ [LARGE_BRILLIANT] = 10000 }, items))
    eq(value.auction, nil, "the Nexus Crystal has no price")
    eq(value.atLeast, 9453)
    eq(value.vendor, nil, "the client hasn't described the materials")
  end)

  it("says whether a bag item is best sold to a vendor, at auction, or disenchanted", function()
    local items = { [CHEST] = { classId = ARMOUR, quality = 3, itemLevel = 28, sellPrice = 900 }, [LARGE_GLIMMERING] = { sellPrice = 0 } }
    local v = ns.Disenchant.verdict(CHEST, prices({ [LARGE_GLIMMERING] = 2000, [CHEST] = 1500 }, items))
    eq({ v.vendor, v.auction, v.disenchant, v.best, v.value }, { 900, 1425, 1900, "disenchant", 1900 })
    v = ns.Disenchant.verdict(CHEST, prices({ [CHEST] = 5000 }, items))
    eq({ v.disenchant, v.best }, { nil, "auction" }, "unknown disenchant value isn't counted as zero")
    v = ns.Disenchant.verdict(CHEST, prices({}, {}))
    eq(v.best, nil, "nothing known, no verdict")
  end)
end)
