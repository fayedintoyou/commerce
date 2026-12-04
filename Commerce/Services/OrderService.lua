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
--- @param settings db.settings, for the player's fees (settings.fees[recipeId] = copper)
--- @param materialsCost function(recipeId) -> copper or nil: what the enchanter's own materials cost.
---   Nil means unknown; it stays unknown until there's a price layer.
function OrderService.new(market, index, bus, settings, materialsCost)
  return setmetatable({ market = market, index = index, bus = bus, settings = settings or {},
    materialsCost = materialsCost or function() return nil end }, OrderService)
end

--- The player's fee for an enchant, or nil if they haven't set one.
function OrderService:feeFor(recipeId)
  return self.settings.fees and self.settings.fees[recipeId] or nil
end

-- A line keeps the fee it was quoted at: changing a fee later doesn't change existing orders.
-- Materials the enchanter brings are priced when the line is made too, if a price is known then.
local function newLine(self, recipeId, materials)
  materials = materials or "customer"
  return { recipeId = recipeId, materials = materials, done = false, feeCopper = self:feeFor(recipeId),
    materialsCopper = materials == "enchanter" and self.materialsCost(recipeId) or nil }
end

--- Sets the order's tip from what's been paid against the quote, plus tips after it finished, and moves the
--- customer's tip total by the change. Returns the change. Called whenever payment or the quote changes, so
--- change handed back or an enchant added later corrects it.
function OrderService:settleTip(order)
  local quoted = self:quote(order).total
  local tip = (quoted and math.max(0, order.paidCopper - quoted) or 0) + (order.lateTipCopper or 0)
  local change = tip - (order.tipCopper or 0)
  order.tipCopper = tip > 0 and tip or nil
  if change ~= 0 then
    local customer = self.market.customers[order.customer]
    if customer then customer.tipCopper = (customer.tipCopper or 0) + change end
  end
  return change
end

--- What the order costs the customer: fees, plus materials for the lines the enchanter supplies.
--- @return { fees=, materials=, total= } with each nil when unknown (a line with no fee, or materials
---   with no price), and `missingFees` = number of lines without a fee.
function OrderService:quote(order)
  local fees, materials, missing = 0, 0, 0
  for _, line in ipairs(order.lines) do
    if line.feeCopper then fees = fees + line.feeCopper else missing = missing + 1 end
    if line.materials == "enchanter" and materials then
      local cost = line.materialsCopper or self.materialsCost(line.recipeId)
      materials = cost and (materials + cost) or nil
    end
  end
  fees = missing == 0 and fees or nil
  return { fees = fees, materials = materials, total = fees and materials and (fees + materials) or nil,
    missingFees = missing }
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
    table.insert(order.lines, newLine(self, recipeId, materials))
  end
  self.market.orders[id] = order
  local c = touchCustomer(self, customer, now)
  c.orders = c.orders + 1
  self.bus:emit("OrdersChanged")
  return order
end

--- An order from a lead: the enchants it settled on (its first choice where unsure).
--- If they already have an open order, the lead's enchants not yet in it are added to it.
--- A lead asking for two of an enchant ("crusader on both weapons") makes two lines.
function OrderService:fromLead(lead, now)
  local wanted, order = {}, {}
  for _, r in ipairs(lead.requests) do
    local id = r.recipeId or (r.candidates and r.candidates[1])
    if id then
      if not wanted[id] then table.insert(order, id) end
      wanted[id] = math.max(wanted[id] or 0, r.quantity or 1)
    end
  end
  local materials = lead.materials == "enchanter" and "enchanter" or "customer"
  local existing = self:openFor(lead.sender)
  if not existing then
    local ids = {}
    for _, id in ipairs(order) do
      for _ = 1, wanted[id] do table.insert(ids, id) end
    end
    return self:create(lead.sender, ids, materials, now, lead.id)
  end
  -- Add only what the open order doesn't already have enough of.
  local have = {}
  for _, line in ipairs(existing.lines) do have[line.recipeId] = (have[line.recipeId] or 0) + 1 end
  for _, id in ipairs(order) do
    for _ = (have[id] or 0) + 1, wanted[id] do
      table.insert(existing.lines, newLine(self, id, materials))
    end
  end
  self:settleTip(existing)
  existing.updated = now
  self.bus:emit("OrdersChanged")
  return existing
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
  table.insert(order.lines, newLine(self, recipeId, materials))
  self:settleTip(order)
  order.updated = now
  self.bus:emit("OrdersChanged")
end

function OrderService:removeLine(order, position, now)
  table.remove(order.lines, position)
  self:settleTip(order)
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
  order.lines[position].materialsCopper = materials == "enchanter" and self.materialsCost(order.lines[position].recipeId) or nil
  self:settleTip(order)
  order.updated = now
  self.bus:emit("OrdersChanged")
end

--- An order is done: counted on the customer, who becomes a regular.
function OrderService:markCompleted(order)
  if order.status == "completed" then return end
  order.status = "completed"
  local customer = self.market.customers[order.customer]
  if customer then customer.completed = (customer.completed or 0) + 1 end
end

function OrderService:close(order, status, now)
  if status == "completed" then
    self:markCompleted(order)
  elseif order.status == "completed" then
    local customer = self.market.customers[order.customer]
    if customer and (customer.completed or 0) > 0 then customer.completed = customer.completed - 1 end
  end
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
-- A payment this soon after an order was finished is a tip on it.
OrderService.TIP_WINDOW = 30 * 60

--- The customer's order finished most recently, if within the tip window.
function OrderService:recentlyFinished(customer, now)
  local best
  for _, order in pairs(self.market.orders) do
    if order.customer == customer and order.status == "completed" and now - order.updated <= OrderService.TIP_WINDOW
      and (not best or order.updated > best.updated) then
      best = order
    end
  end
  return best
end

function OrderService:applyTrade(trade, now)
  local order = self:openFor(trade.partner)
  -- Only plain gold from them counts as a tip: no items either way, no enchant, nothing paid back.
  local plainGold = (trade.theirMoney or 0) > 0 and (trade.myMoney or 0) == 0 and next(trade.theirItems or {}) == nil
    and next(trade.myItems or {}) == nil and #(trade.enchants or {}) == 0
  local tipFor = not order and plainGold and self:recentlyFinished(trade.partner, now) or nil
  local isBusiness = order ~= nil or tipFor ~= nil or #(trade.enchants or {}) > 0
  self.market.nextTransaction = (self.market.nextTransaction or #self.market.transactions) + 1
  local tx = {
    id = self.market.nextTransaction, business = isBusiness,
    t = now, customer = trade.partner, orderId = (order or tipFor) and (order or tipFor).id, tip = tipFor ~= nil,
    receivedCopper = trade.theirMoney or 0, givenCopper = trade.myMoney or 0,
    itemsIn = trade.theirItems or {}, itemsOut = trade.myItems or {}, enchants = trade.enchants or {},
    reconciliation = "observed",
  }
  table.insert(self.market.transactions, tx)
  -- A trade with no order and no enchant (a guildmate, the bank alt) isn't business.
  if isBusiness then
    local customer = touchCustomer(self, trade.partner, now)
    customer.spentCopper = customer.spentCopper + tx.receivedCopper - tx.givenCopper
  end

  local net = tx.receivedCopper - tx.givenCopper
  -- Plain gold soon after an order finished is all tip.
  if tipFor then
    tipFor.lateTipCopper = (tipFor.lateTipCopper or 0) + net
    tx.tipCopper = self:settleTip(tipFor)
  end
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
    -- Whatever goes beyond the quote is a tip (and handing change back takes it back off).
    tx.tipCopper = self:settleTip(order)
    table.insert(order.trades, tx.id)
    order.updated = now
    local allDone = #order.lines > 0
    for _, line in ipairs(order.lines) do if not line.done then allDone = false end end
    if allDone and order.paidCopper > 0 then self:markCompleted(order) end
  end
  self.bus:emit("OrdersChanged")
  self.bus:emit("TradeRecorded", tx, order)
  return tx
end

--- Money from enchanting trades (with an order or an enchant cast) since `since`, such as a session's start.
--- A trade soon after an order's last one (a tip) counts too.
function OrderService:earnedSince(since)
  local total = 0
  for _, tx in ipairs(self.market.transactions) do
    if tx.t >= since and tx.business ~= false then total = total + tx.receivedCopper - tx.givenCopper end
  end
  return total
end
