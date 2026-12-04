local enchanting = ns.Registry.get("enchanting")
local CRUSADER, SUP_STAM, LOTUS, FIERY = 20034, 20011, 1294054, 13898

local function setup()
  local db = ns.Database.load(nil)
  return ns.MarketService.new(ns.Database.market(db, "X"), db.settings)
end
local function say(market, who, text, t) market:record(who, "Trade", enchanting.parser:parse(text), t) end

describe("the market report", function()
  it("ranks what's asked for, with competition, and splits known from not", function()
    local market = setup()
    market:watching(0)
    say(market, "A", "LF ench crusader", 100)
    say(market, "B", "LF crusader", 200)
    say(market, "C", "LF lotus claw", 300)
    say(market, "D", "LF ench", 400)                         -- unresolved
    say(market, "S", "WTS enchants: crusader, fiery", 500)  -- an advert
    market:stop(3600)
    local r = market:report(3600, 86400, { [CRUSADER] = true }, enchanting.index)
    eq(r.hours, 1)
    eq(r.customers, 4, "A, B, C and D")
    eq(r.unresolved, 1)
    eq(r.adverts, 1)
    eq(r.askedKnown, 2)
    eq(r.askedUnknown, 1)
    eq(r.rows[1], { recipeId = CRUSADER, asked = 2, perHour = 2, sellers = 1, known = true })
    eq(r.rows[2].recipeId, LOTUS)
    eq(r.rows[2].known, false)
    eq(r.rows[3], { recipeId = FIERY, asked = 0, sellers = 1, known = false }, "advertised, not asked for")
  end)

  it("only counts the period asked for", function()
    local market = setup()
    say(market, "A", "LF ench crusader", 0)
    say(market, "B", "LF 9 stam bracers", 3 * 86400)
    local r = market:report(3 * 86400 + 60, 86400, {}, enchanting.index)
    eq(#r.rows, 1)
    eq(r.rows[1].recipeId, SUP_STAM)
  end)

  it("counts sellers over the whole period, after raw observations are pruned", function()
    local market = setup()
    say(market, "S1", "WTS enchants: crusader, fiery", 0)
    say(market, "S2", "LFW ench crusader", 20 * 86400)
    market:prune(25 * 86400) -- raw observations keep 14 days
    local r = market:report(25 * 86400, 30 * 86400, {}, enchanting.index)
    local crusader
    for _, row in ipairs(r.rows) do if row.recipeId == CRUSADER then crusader = row end end
    eq(crusader.sellers, 2, "both enchanters in the month")
  end)

  it("keeps seller names only in hourly buckets", function()
    local market = setup()
    say(market, "S1", "WTS enchants: crusader, fiery", 0)
    for _, b in pairs(market.market.daily) do eq(next(b.sellers or {}), nil, "no seller names in daily buckets") end
  end)

  it("still counts sellers from before buckets kept them", function()
    local market = setup()
    say(market, "S1", "WTS enchants: crusader, fiery", 0)
    for _, b in pairs(market.market.hourly) do b.sellers = nil end -- saved by an older version
    eq(market:competition(3600, 86400)[CRUSADER], 1)
  end)
end)
