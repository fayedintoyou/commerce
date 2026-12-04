-- Orders: work a customer has agreed to, one line per enchant, with who brings the materials.
-- Trades are evidence for an order, not proof: a finished trade marks lines done and records the money,
-- and the player can correct any of it. Pure Lua: the clock is passed in.
local _, ns = ...

local OrderService = {}
OrderService.__index = OrderService
ns.OrderService = OrderService

-- accepted -> completed | cancelled. "accepted" covers waiting and in progress; the lines say which.
OrderService.OPEN = { accepted = true }

--- @param market the market's saved table; @param index a RecipeIndex; @param bus an EventBus
function OrderService.new(market, index, bus)
  return setmetatable({ market = market, index = index, bus = bus }, OrderService)
end

local function touchCustomer(self, name, now)
  local c = self.market.customers[name]
  if not c then
    c = { name = name, firstSeen = now, orders = 0, spentCopper = 0, tipCopper = 0 }
    self.market.customers[name] = c
  end
  c.lastSeen = now
  return c
end

--- Starts an order for a customer. `materials` is the default for each line: "customer" or "enchanter".
function OrderService:create(customer, recipeIds, materials, now, leadId)
  local id = self.market.nextOrder
  self.market.nextOrder = id + 1
  local order = {
    id = id, customer = customer, leadId = leadId, status = "accepted", created = now, updated = now,
    lines = {}, received = {}, paidCopper = 0, trades = {},
  }
  for _, recipeId in ipairs(recipeIds) do
    table.insert(order.lines, { recipeId = recipeId, materials = materials or "customer", done = false })
  end
  self.market.orders[id] = order
  local c = touchCustomer(self, customer, now)
  c.orders = c.orders + 1
  self.bus:emit("OrdersChanged")
  return order
end

--- An order from a lead: the enchants it settled on (its first choice where unsure).
function OrderService:fromLead(lead, now)
  local existing = self:openFor(lead.sender)
  if existing then return existing end
  local ids = {}
  for _, r in ipairs(lead.requests) do
    local id = r.recipeId or (r.candidates and r.candidates[1])
    if id then table.insert(ids, id) end
  end
  local materials = lead.materials == "enchanter" and "enchanter" or "customer"
  return self:create(lead.sender, ids, materials, now, lead.id)
end

function OrderService:get(id)
  return self.market.orders[id]
end

--- The customer's open order, if any.
function OrderService:openFor(customer)
  local best
  for _, order in pairs(self.market.orders) do
    if order.customer == customer and OrderService.OPEN[order.status] and (not best or order.created > best.created) then
      best = order
    end
  end
  return best
end

function OrderService:open()
  local list = {}
  for _, order in pairs(self.market.orders) do
    if OrderService.OPEN[order.status] then table.insert(list, order) end
  end
  table.sort(list, function(a, b) return a.created < b.created end)
  return list
end

function OrderService:addLine(order, recipeId, materials, now)
  table.insert(order.lines, { recipeId = recipeId, materials = materials or "customer", done = false })
  order.updated = now
  self.bus:emit("OrdersChanged")
end

function OrderService:removeLine(order, position, now)
  table.remove(order.lines, position)
  order.updated = now
  self.bus:emit("OrdersChanged")
end

-- A finished customer-materials line has used up its share of what they handed over.
local function consume(self, order, line)
  if line.materials ~= "customer" then return end
  local recipe = self.index:get(line.recipeId)
  for _, reagent in ipairs(recipe and recipe.reagents or {}) do
    local have = order.received[reagent[1]] or 0
    order.received[reagent[1]] = math.max(0, have - reagent[2])
  end
end

function OrderService:setLineDone(order, position, done, now)
  local line = order.lines[position]
  if done and not line.done then consume(self, order, line) end
  line.done = done
  order.updated = now
  self.bus:emit("OrdersChanged")
end

function OrderService:setMaterials(order, position, materials, now)
  order.lines[position].materials = materials
  order.updated = now
  self.bus:emit("OrdersChanged")
end

function OrderService:close(order, status, now)
  order.status, order.updated = status, now
  self.bus:emit("OrdersChanged")
end

--- What the customer still has to bring: { {itemId, count}, ... } for lines they supply and aren't done,
--- less what they've already handed over.
function OrderService:materialsOwed(order)
  local need = {}
  for _, line in ipairs(order.lines) do
    local recipe = self.index:get(line.recipeId)
    if recipe and not line.done and line.materials == "customer" then
      for _, reagent in ipairs(recipe.reagents) do
        need[reagent[1]] = (need[reagent[1]] or 0) + reagent[2]
      end
    end
  end
  local owed = {}
  for itemId, count in pairs(need) do
    local left = count - (order.received[itemId] or 0)
    if left > 0 then table.insert(owed, { itemId, left }) end
  end
  table.sort(owed, function(a, b) return a[1] < b[1] end)
  return owed
end

--- "4 Large Brilliant Shard, 2 Righteous Orb", or nil when nothing is owed.
function OrderService:materialsText(order)
  local parts = {}
  for _, entry in ipairs(self:materialsOwed(order)) do
    table.insert(parts, entry[2] .. " " .. (self.index.items[entry[1]] or ("item " .. entry[1])))
  end
  return #parts > 0 and table.concat(parts, ", ") or nil
end

--- Applies a finished trade (see TradeService) to the customer's open order, and records the money.
--- Enchants cast during the trade mark their lines done, one line per cast.
--- @return the transaction record
function OrderService:applyTrade(trade, now)
  local order = self:openFor(trade.partner)
  local tx = {
    t = now, customer = trade.partner, orderId = order and order.id,
    receivedCopper = trade.theirMoney or 0, givenCopper = trade.myMoney or 0,
    itemsIn = trade.theirItems or {}, itemsOut = trade.myItems or {}, enchants = trade.enchants or {},
    reconciliation = "observed",
  }
  table.insert(self.market.transactions, tx)
  local customer = touchCustomer(self, trade.partner, now)
  customer.spentCopper = customer.spentCopper + tx.receivedCopper - tx.givenCopper

  if order then
    for itemId, count in pairs(tx.itemsIn) do
      order.received[itemId] = (order.received[itemId] or 0) + count
    end
    for _, recipeId in ipairs(tx.enchants) do
      for _, line in ipairs(order.lines) do
        if line.recipeId == recipeId and not line.done then
          line.done = true
          consume(self, order, line)
          break
        end
      end
    end
    order.paidCopper = order.paidCopper + tx.receivedCopper - tx.givenCopper
    table.insert(order.trades, #self.market.transactions)
    order.updated = now
    local allDone = #order.lines > 0
    for _, line in ipairs(order.lines) do if not line.done then allDone = false end end
    if allDone and order.paidCopper > 0 then order.status = "completed" end
  end
  self.bus:emit("OrdersChanged")
  self.bus:emit("TradeRecorded", tx, order)
  return tx
end

--- Money received in trades since `since` (a session's start).
function OrderService:earnedSince(since)
  local total = 0
  for _, tx in ipairs(self.market.transactions) do
    if tx.t >= since then total = total + tx.receivedCopper - tx.givenCopper end
  end
  return total
end
