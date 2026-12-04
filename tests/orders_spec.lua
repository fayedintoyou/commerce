local enchanting = ns.Registry.get("enchanting")
local CRUSADER, SUP_STAM = 20034, 20011 -- 4 Large Brilliant Shard + 2 Righteous Orb; 15 Illusion Dust
local SHARD, ORB, DUST = 14344, 12811, 16204

local function setup()
  local db = ns.Database.load(nil)
  local market = ns.Database.market(db, "Lava Lash-Horde")
  local bus = ns.EventBus.new()
  local orders = ns.OrderService.new(market, enchanting.index, bus)
  local trade = ns.TradeService.new(bus, function(id) local r = enchanting.index:get(id) return r and r.slot ~= nil end)
  bus:on("TradeCompleted", function(t) orders:applyTrade(t, t.closed) end)
  return orders, trade, market, bus
end

describe("orders", function()
  it("start from a lead with what they asked for and who brings materials", function()
    local orders = setup()
    local lead = { id = 7, sender = "Grimwalker", materials = "customer",
      requests = { { recipeId = CRUSADER }, { candidates = { SUP_STAM }, confidence = "medium" } } }
    local order = orders:fromLead(lead, 0)
    eq(#order.lines, 2)
    eq(order.lines[2].recipeId, SUP_STAM, "first choice where unsure")
    eq(order.leadId, 7)
    eq(orders:fromLead(lead, 1).id, order.id, "a second click finds the same order")
  end)

  it("say what the customer still has to bring", function()
    local orders = setup()
    local order = orders:create("Grimwalker", { CRUSADER, SUP_STAM }, "customer", 0)
    eq(orders:materialsOwed(order), { { ORB, 2 }, { SHARD, 4 }, { DUST, 15 } })
    eq(orders:materialsText(order), "2 Righteous Orb, 4 Large Brilliant Shard, 15 Illusion Dust")
    orders:setMaterials(order, 2, "enchanter", 1)
    eq(orders:materialsOwed(order), { { ORB, 2 }, { SHARD, 4 } }, "my materials for the bracer")
  end)
end)

describe("a trade", function()
  it("records the money and materials, and marks the enchant cast in it done", function()
    local orders, trade, market = setup()
    local order = orders:create("Grimwalker", { CRUSADER, SUP_STAM }, "customer", 0)
    trade:open("Grimwalker", 10)
    trade:update({ theirMoney = 0, myMoney = 0, theirItems = { [SHARD] = 4, [ORB] = 2, [DUST] = 15 }, myItems = {} })
    trade:spellCast(CRUSADER)
    trade:accept(1, 0)
    trade:accept(1, 1, { theirMoney = 50000, myMoney = 0, theirItems = { [SHARD] = 4, [ORB] = 2, [DUST] = 15 }, myItems = {} })
    trade:completed(20)
    trade:closed(20)
    eq(#market.transactions, 1, "one transaction, not two")
    eq(market.transactions[1].receivedCopper, 50000)
    eq(order.lines[1].done, true, "crusader done")
    eq(order.lines[2].done, false, "bracer not yet")
    eq(order.paidCopper, 50000)
    eq(orders:materialsOwed(order), {}, "crusader's materials used, the dust still in hand")
    eq(order.received[DUST], 15)
    eq(order.status, "accepted", "still open with a line to do")
  end)

  it("completes the order when the last enchant is done and paid", function()
    local orders, trade = setup()
    local order = orders:create("Grimwalker", { CRUSADER }, "customer", 0)
    trade:open("Grimwalker", 10)
    trade:spellCast(CRUSADER)
    trade:accept(1, 1, { theirMoney = 70000, myMoney = 0, theirItems = {}, myItems = {} })
    trade:closed(20) -- both had accepted: it went through even before "Trade complete" arrives
    trade:completed(21)
    eq(order.status, "completed")
    eq(orders:earnedSince(0), 70000)
  end)

  it("counts a trade both sides accepted even if \"Trade complete\" never arrives", function()
    local orders, trade, market = setup()
    trade:open("Grimwalker", 10)
    trade:accept(1, 1, { theirMoney = 1000, myMoney = 0, theirItems = {}, myItems = {} })
    trade:closed(20)
    eq(#market.transactions, 1)
  end)

  it("counts nothing when cancelled, even after an enchant was cast", function()
    local orders, trade, market = setup()
    local order = orders:create("Grimwalker", { CRUSADER }, "customer", 0)
    trade:open("Grimwalker", 10)
    trade:spellCast(CRUSADER)
    trade:accept(1, 1, { theirMoney = 70000, myMoney = 0, theirItems = {}, myItems = {} })
    trade:accept(0, 0) -- they changed something, which resets both accepts
    trade:closed(20)
    eq(#market.transactions, 0)
    eq(order.lines[1].done, false)
  end)

  it("ignores spells that aren't enchants, and keeps only the last enchant cast", function()
    local orders, trade = setup()
    local order = orders:create("Grimwalker", { CRUSADER, SUP_STAM }, "enchanter", 0)
    trade:open("Grimwalker", 10)
    trade:spellCast(SUP_STAM)
    trade:spellCast(CRUSADER)
    trade:spellCast(13262) -- Disenchant
    truthy(trade:castThisTrade(CRUSADER), "crusader is on their item")
    trade:accept(1, 1, { theirMoney = 10000, myMoney = 0, theirItems = {}, myItems = {} })
    trade:completed(20)
    eq(order.lines[1].done, true)
    eq(order.lines[2].done, false, "replaced before the trade went through")
  end)

  it("with someone who has no order is recorded, but isn't business", function()
    local orders, trade, market = setup()
    trade:open("Guildmate", 10)
    trade:accept(1, 1, { theirMoney = 0, myMoney = 10000000, theirItems = {}, myItems = {} })
    trade:completed(20)
    eq(market.transactions[1].orderId, nil)
    eq(market.customers.Guildmate, nil, "not a customer")
    eq(orders:earnedSince(0), 0, "giving a guildmate gold isn't a loss")
  end)

  it("counts a payment soon after an order finished as a tip on it", function()
    local orders, trade, market = setup()
    local order = orders:create("Grimwalker", { CRUSADER }, "enchanter", 0)
    trade:open("Grimwalker", 10)
    trade:spellCast(CRUSADER)
    trade:accept(1, 1, { theirMoney = 70000, myMoney = 0, theirItems = {}, myItems = {} })
    trade:completed(20)
    trade:open("Grimwalker", 60)
    trade:accept(1, 1, { theirMoney = 10000, myMoney = 0, theirItems = {}, myItems = {} })
    trade:completed(70)
    eq(order.tipCopper, 10000)
    eq(market.transactions[2].tip, true)
    eq(market.customers.Grimwalker.tipCopper, 10000)
    eq(orders:earnedSince(0), 80000)
  end)
end)

describe("saved data", function()
  it("from 0.1 gains orders when it loads", function()
    local old = { schema = 1, markets = { ["X-Horde"] = { leads = {} } }, characters = {}, settings = {}, ignored = {} }
    local db = ns.Database.load(old)
    eq(db.schema, ns.Database.SCHEMA)
    eq(db.markets["X-Horde"].nextOrder, 1)
    eq(db.markets["X-Horde"].transactions, {})
  end)
end)

describe("a trade's contents", function()
  local function money(n) return { theirMoney = n, myMoney = 0, theirItems = {}, myItems = {} } end

  it("don't count gold they took back before accepting", function()
    local orders, trade, market = setup()
    trade:open("Grimwalker", 0)
    trade:update(money(700000))
    trade:accept(0, 1, money(700000))  -- they accepted with 70g up
    trade:update(money(0))             -- then took it back...
    trade:accept(0, 0, money(0))       -- ...which resets both accepts
    trade:accept(1, 1, money(0))
    trade:closed(10)
    eq(market.transactions[1].receivedCopper, 0)
  end)

  it("keep what was up when the window empties as the trade goes through", function()
    local orders, trade, market = setup()
    trade:open("Grimwalker", 0)
    trade:update(money(500000))
    trade:accept(1, 0, money(500000))
    trade:update(money(0))             -- their accept finished it; the window emptied
    trade:completed(10)
    eq(market.transactions[1].receivedCopper, 500000)
  end)

  it("treat only plain gold soon after a finished order as a tip", function()
    local orders, trade, market = setup()
    local order = orders:create("Grimwalker", { CRUSADER }, "enchanter", 0)
    trade:open("Grimwalker", 10)
    trade:spellCast(CRUSADER)
    trade:accept(1, 1, money(70000))
    trade:completed(20)
    trade:open("Grimwalker", 60) -- handing back their leftover shard
    trade:accept(1, 1, { theirMoney = 0, myMoney = 0, theirItems = {}, myItems = { [SHARD] = 1 } })
    trade:completed(70)
    eq(market.transactions[2].tip, false)
    eq(order.tipCopper, nil)
  end)
end)

describe("ordering again", function()
  it("adds a lead's new enchants to the customer's open order", function()
    local orders = setup()
    local order = orders:create("Grimwalker", { CRUSADER }, "customer", 0)
    local lead = { id = 9, sender = "Grimwalker", materials = "enchanter", requests = { { recipeId = SUP_STAM }, { recipeId = CRUSADER } } }
    eq(orders:fromLead(lead, 5).id, order.id, "the same order")
    eq(#order.lines, 2, "the bracer added, crusader not doubled")
    eq(order.lines[2].materials, "enchanter")
  end)
end)

describe("fees and quotes", function()
  local function setupWithFees(fees, materialsCost)
    local db = ns.Database.load(nil)
    db.settings.fees = fees
    local market = ns.Database.market(db, "X")
    local bus = ns.EventBus.new()
    local orders = ns.OrderService.new(market, enchanting.index, bus, db.settings, materialsCost)
    local trade = ns.TradeService.new(bus, function(id) local r = enchanting.index:get(id) return r and r.slot ~= nil end)
    bus:on("TradeCompleted", function(t) orders:applyTrade(t, t.closed) end)
    return orders, trade, market, db
  end
  local function pay(trade, who, copper, enchant, t)
    trade:open(who, t)
    if enchant then trade:spellCast(enchant) end
    trade:accept(1, 1, { theirMoney = copper, myMoney = 0, theirItems = {}, myItems = {} })
    trade:completed(t + 1)
  end

  it("quote the fees set for each enchant, kept as they were when ordered", function()
    local orders, _, _, db = setupWithFees({ [CRUSADER] = 50000, [SUP_STAM] = 10000 })
    local order = orders:create("Grimwalker", { CRUSADER, SUP_STAM }, "customer", 0)
    eq(orders:quote(order), { fees = 60000, materials = 0, total = 60000, missingFees = 0 })
    db.settings.fees[CRUSADER] = 80000
    eq(orders:quote(order).total, 60000, "a later fee change doesn't touch this order")
  end)

  it("say the quote is unknown when a fee or a material price is", function()
    local orders = setupWithFees({ [CRUSADER] = 50000 })
    local order = orders:create("Grimwalker", { CRUSADER, SUP_STAM }, "customer", 0)
    local q = orders:quote(order)
    eq(q.total, nil)
    eq(q.missingFees, 1)
    local orders2 = setupWithFees({ [CRUSADER] = 50000 })
    local mine = orders2:create("Grimwalker", { CRUSADER }, "enchanter", 0)
    eq(orders2:quote(mine).materials, nil, "no price layer yet: my materials are unknown")
    local orders3 = setupWithFees({ [CRUSADER] = 50000 }, function() return 300000 end)
    eq(orders3:quote(orders3:create("G", { CRUSADER }, "enchanter", 0)).total, 350000, "with a price, fee plus materials")
  end)

  it("count what's paid beyond the quote as a tip", function()
    local orders, trade, market = setupWithFees({ [CRUSADER] = 50000 })
    local order = orders:create("Grimwalker", { CRUSADER }, "customer", 0)
    pay(trade, "Grimwalker", 70000, CRUSADER, 10)
    eq(order.paidCopper, 70000)
    eq(order.tipCopper, 20000)
    eq(market.transactions[1].tipCopper, 20000)
    eq(market.customers.Grimwalker.tipCopper, 20000)
  end)

  it("count a payment in parts against the quote before any tip", function()
    local orders, trade = setupWithFees({ [CRUSADER] = 50000, [SUP_STAM] = 10000 })
    local order = orders:create("Grimwalker", { CRUSADER, SUP_STAM }, "customer", 0)
    pay(trade, "Grimwalker", 50000, CRUSADER, 10)
    eq(order.tipCopper, nil, "50g of 60g: no tip yet")
    pay(trade, "Grimwalker", 15000, SUP_STAM, 20)
    eq(order.tipCopper, 5000)
  end)

  it("can't tell a tip without a fee", function()
    local orders, trade = setupWithFees({})
    local order = orders:create("Grimwalker", { CRUSADER }, "customer", 0)
    pay(trade, "Grimwalker", 70000, CRUSADER, 10)
    eq(order.tipCopper, nil)
  end)
end)

describe("tips over time", function()
  local function setupFees(fees)
    local db = ns.Database.load(nil)
    db.settings.fees = fees
    local market = ns.Database.market(db, "X")
    local bus = ns.EventBus.new()
    local orders = ns.OrderService.new(market, enchanting.index, bus, db.settings)
    local trade = ns.TradeService.new(bus, function(id) local r = enchanting.index:get(id) return r and r.slot ~= nil end)
    bus:on("TradeCompleted", function(t) orders:applyTrade(t, t.closed) end)
    return orders, trade, market
  end
  local function deal(trade, who, theirs, mine, t)
    trade:open(who, t)
    trade:accept(1, 1, { theirMoney = theirs, myMoney = mine, theirItems = {}, myItems = {} })
    trade:completed(t + 1)
  end

  it("shrink when change is handed back", function()
    local orders, trade, market = setupFees({ [CRUSADER] = 50000 })
    local order = orders:create("G", { CRUSADER }, "customer", 0)
    deal(trade, "G", 70000, 0, 10)
    deal(trade, "G", 0, 20000, 20)
    eq(order.paidCopper, 50000)
    eq(order.tipCopper, nil)
    eq(market.customers.G.tipCopper, 0)
  end)

  it("aren't double-counted when an enchant is added after paying", function()
    local orders, trade, market = setupFees({ [CRUSADER] = 50000, [SUP_STAM] = 10000 })
    local order = orders:create("G", { CRUSADER }, "customer", 0)
    deal(trade, "G", 70000, 0, 10)
    orders:addLine(order, SUP_STAM, "customer", 15)
    eq(order.tipCopper, 10000, "70g on a 60g quote")
    deal(trade, "G", 10000, 0, 20)
    eq(order.tipCopper, 20000, "80g on 60g")
    eq(market.customers.G.tipCopper, 20000)
  end)
end)

describe("saved data from 0.2 to 0.4", function()
  it("keeps tips given after an order finished, and counts finished orders", function()
    local old = { schema = 2, settings = {}, ignored = {}, characters = {}, markets = { X = {
      leads = {}, orders = {
        [1] = { id = 1, customer = "G", status = "completed", lines = { { recipeId = CRUSADER, done = true } },
          paidCopper = 70000, tipCopper = 50000, received = {}, trades = {}, created = 0, updated = 0 },
        [2] = { id = 2, customer = "G", status = "cancelled", lines = {}, paidCopper = 0, received = {}, trades = {},
          created = 0, updated = 0 },
      }, nextOrder = 3, customers = { G = { name = "G", orders = 2, spentCopper = 70000, tipCopper = 50000 } },
      transactions = {} } } }
    local db = ns.Database.load(old)
    eq(db.schema, ns.Database.SCHEMA)
    local m = db.markets.X
    eq(m.orders[1].lateTipCopper, 50000)
    eq(m.customers.G.completed, 1)
    local orders = ns.OrderService.new(m, enchanting.index, ns.EventBus.new(), db.settings)
    eq(orders:settleTip(m.orders[1]), 0, "nothing changes on settling")
    eq(m.customers.G.tipCopper, 50000)
  end)
end)

describe("a tip on an order whose quote becomes unknown", function()
  it("drops to what's known: unknown is unknown", function()
    local db = ns.Database.load(nil)
    db.settings.fees = { [CRUSADER] = 50000 }
    local market = ns.Database.market(db, "X")
    local orders = ns.OrderService.new(market, enchanting.index, ns.EventBus.new(), db.settings)
    local order = orders:create("G", { CRUSADER }, "customer", 0)
    order.paidCopper = 70000
    orders:settleTip(order)
    eq(order.tipCopper, 20000)
    orders:addLine(order, SUP_STAM, "customer", 1) -- no fee set for it
    eq(order.tipCopper, nil)
    eq(market.customers.G.tipCopper, 0)
  end)

  it("cancelling a finished order takes it off the customer's finished count", function()
    local db = ns.Database.load(nil)
    local market = ns.Database.market(db, "X")
    local orders = ns.OrderService.new(market, enchanting.index, ns.EventBus.new(), db.settings)
    local order = orders:create("G", { CRUSADER }, "customer", 0)
    orders:close(order, "completed", 1)
    orders:close(order, "completed", 2)
    eq(market.customers.G.completed, 1)
    orders:close(order, "cancelled", 3)
    eq(market.customers.G.completed, 0)
  end)
end)

describe("quantities", function()
  local function setup2()
    local db = ns.Database.load(nil)
    db.settings.fees = { [CRUSADER] = 50000 }
    local market = ns.Database.market(db, "X")
    return ns.OrderService.new(market, enchanting.index, ns.EventBus.new(), db.settings), market, db
  end

  it("make one order line per enchant asked for", function()
    local orders = setup2()
    local order = orders:fromLead({ id = 1, sender = "G", requests = { { recipeId = CRUSADER, quantity = 2 } } }, 0)
    eq(#order.lines, 2)
    eq(orders:quote(order).total, 100000)
  end)

  it("top up an open order to the count asked for, without doubling", function()
    local orders = setup2()
    local order = orders:create("G", { CRUSADER }, "customer", 0)
    orders:fromLead({ id = 2, sender = "G", requests = { { recipeId = CRUSADER, quantity = 2 } } }, 1)
    eq(#order.lines, 2, "a second Crusader for the other weapon")
    orders:fromLead({ id = 2, sender = "G", requests = { { recipeId = CRUSADER, quantity = 2 } } }, 2)
    eq(#order.lines, 2, "clicking again adds nothing")
  end)
end)
