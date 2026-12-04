local enchanting = ns.Registry.get("enchanting")
local index = enchanting.index
local Advert = ns.AdvertService

local CRUSADER, SUP_STAM, AGI_2H, LOTUS, GREATER_STATS, SPEED, FIERY = 20034, 20011, 27837, 1294054, 20025, 1328948, 13898

local function set(list) local s = {} for _, id in ipairs(list) do s[id] = true end return s end
local none = { demand = {}, competition = {} }

-- Every enchant this test character knows: all of them.
local everything = {}
for _, r in ipairs(enchanting.catalog.recipes) do if r.slot then everything[r.id] = true end end

describe("advert labels", function()
  it("are short and say what the enchant does", function()
    eq(Advert.label(index:get(CRUSADER), index), "Crusader")
    eq(Advert.label(index:get(SUP_STAM), index), "+9 Stam Bracer")
    eq(Advert.label(index:get(AGI_2H), index), "+25 Agi 2H")
    eq(Advert.label(index:get(LOTUS), index), "Lotus Claw")
    eq(Advert.label(index:get(GREATER_STATS), index), "+4 Stats Chest")
    eq(Advert.label(index:get(SPEED), index), "Speed Boots")
    eq(Advert.label(index:get(FIERY), index), "Fiery")
    eq(Advert.label(index:get(20015), index), "+70 Armor Cloak")
  end)

  it("are shared only by enchants that do the same thing", function()
    -- Forever has both Lesser and Minor Intellect bracers at +3: one label for both is right.
    local seen = {}
    for id in pairs(everything) do
      local r = index:get(id)
      local label = Advert.label(r, index)
      local other = seen[label] and index:get(seen[label])
      truthy(not other or (other.slot == r.slot and other.amount == r.amount), label .. ": " .. id .. " and " .. tostring(seen[label]))
      seen[label] = id
    end
  end)
end)

describe("an advert", function()
  it("fits one chat message and only lists known enchants", function()
    local ad = Advert.new(index, {})
    local message, ids, left = ad:build("best", everything, none)
    truthy(#message <= 255, "fits (" .. #message .. ")")
    truthy(#message >= 230, "and is nearly full (" .. #message .. ")")
    truthy(message:find("^Enchanter LFW: ") and message:find(" /w me!$"), message)
    truthy(#left > 0, "with this many enchants some are left out")
    local small = ad:build("best", set({ CRUSADER, SUP_STAM }), none)
    eq(small, "Enchanter LFW: +9 Stam Bracer, Crusader /w me!", "same skill: by id")
  end)

  it("puts what's asked for first in the demand profile", function()
    local ad = Advert.new(index, {})
    local stats = { demand = { [LOTUS] = 5, [SUP_STAM] = 9 }, competition = {} }
    local _, ids = ad:build("demand", set({ CRUSADER, SUP_STAM, LOTUS }), stats)
    eq(ids, { SUP_STAM, LOTUS, CRUSADER })
  end)

  it("puts what few others advertise first in the rare profile", function()
    local ad = Advert.new(index, {})
    local stats = { demand = {}, competition = { [CRUSADER] = 6, [SUP_STAM] = 1 } }
    local _, ids = ad:build("rare", set({ CRUSADER, SUP_STAM, LOTUS }), stats)
    eq(ids, { LOTUS, SUP_STAM, CRUSADER })
  end)

  it("always includes pinned enchants first, and the pinned profile lists only them", function()
    local ad = Advert.new(index, { pinned = { [FIERY] = true } })
    local _, ids = ad:build("best", everything, none)
    eq(ids[1], FIERY)
    local message = ad:build("pinned", everything, none)
    eq(message, "Enchanter LFW: Fiery /w me!")
  end)

  it("uses the player's own opening and closing", function()
    local ad = Advert.new(index, { adOpening = "LFW ench 300!", adClosing = "Tips only, your mats." })
    eq(ad:build("best", set({ CRUSADER }), none), "LFW ench 300! Crusader Tips only, your mats.")
  end)

  it("is nothing when no enchant is known, or the wording leaves no room, and says which", function()
    local _, _, _, why = Advert.new(index, {}):build("best", {}, none)
    eq(why, "none known")
    local long = string.rep("x", 250)
    local message, _, _, why2 = Advert.new(index, { adOpening = long }):build("best", set({ CRUSADER }), none)
    eq(message, nil)
    eq(why2, "no room")
  end)

  it("keeps rare enchants first however much the common ones are asked for", function()
    local ad = Advert.new(index, {})
    local stats = { demand = { [CRUSADER] = 500 }, competition = { [CRUSADER] = 1 } }
    local _, ids = ad:build("rare", set({ CRUSADER, SUP_STAM }), stats)
    eq(ids, { SUP_STAM, CRUSADER })
  end)
end)

describe("competition", function()
  it("counts different enchanters advertising each enchant", function()
    local db = ns.Database.load(nil)
    local market = ns.MarketService.new(ns.Database.market(db, "X"), db.settings)
    local parse = function(t) return enchanting.parser:parse(t) end
    market:record("A", "Trade", parse("WTS enchants: crusader, fiery, 9 stam bracers"), 0)
    market:record("A", "Trade", parse("WTS enchants: crusader, fiery, 9 stam bracers"), 60)
    market:record("B", "Trade", parse("LFW ench 300 crusader"), 120)
    local counts = market:competition(200, 86400)
    eq(counts[CRUSADER], 2)
    eq(counts[FIERY], 1)
  end)
end)
