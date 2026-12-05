-- Services wiring: orders and the trade window. Turns a lead (or a trade with someone who asked) into an
-- order, feeds the trade window's events to TradeService, and holds fees, the ledger and the materials and
-- thank-you whispers. Reaches the game only through the adapter (ns.WoW).
local _, ns = ...
local WoW, Util, app = ns.WoW, ns.Util, ns.app
local area = ns.Modules:area("services")

--- What the enchanter's own materials for an enchant cost, in copper, or nil when unknown. Prices aren't
--- this area's: it asks for the published function "materialsCost" (the crafting area provides it), and
--- without a provider the cost stays unknown.
function app:materialsCost(recipeId)
  local cost = ns.Modules:find("materialsCost")
  return cost and cost(recipeId) or nil
end

function app:orderFromLead(lead)
  if not lead then return end
  local order = self.orders:fromLead(lead, self.now())
  self.leads:setStatus(lead.id, "accepted", self.now())
  ns.Live:setTab("orders")
  return order
end

--- "Start an order" on the trade bar: from their open lead, or an empty one to fill in.
function app:orderForTrade()
  local partner = self.trade:partner()
  if not partner then return end
  local lead = self.leads:findOpen(partner, self.now())
  if lead and ns.LeadService.OPEN[lead.status] then return self:orderFromLead(lead) end
  return self.orders:create(partner, {}, "customer", self.now())
end

function app:closeOrder(order, status)
  self.orders:close(order, status, self.now())
end

local DEFAULT_MATERIALS = "For your enchants please bring: %s."

function app:whisperMaterials(order)
  local owed = self.orders:materialsText(order)
  if not owed then
    WoW.print(Util.shortName(order.customer) .. " has brought everything.")
    return
  end
  local template = self.db.settings.materialsTemplate or DEFAULT_MATERIALS
  WoW.whisper(order.customer, Util.fit((template:gsub("%%s", (owed:gsub("%%", "%%%%"))))))
end

function app:enchantInTrade(recipeId)
  local problem = WoW.enchantTradeItem(recipeId)
  if problem then WoW.print(problem) end
end

local DEFAULT_THANKS = "Thanks, enjoy your enchants!"

function app:onTradeRecorded(tx, order)
  if tx.receivedCopper > 0 then
    WoW.print(Util.shortName(tx.customer) .. " paid " .. Util.money(tx.receivedCopper)
      .. ". Session: " .. Util.money(self.orders:earnedSince(self.sessionStart)))
    if order and self.db.settings.thankOnPayment and not WoW.inInstance() then
      WoW.whisper(tx.customer, self.db.settings.thanksTemplate or DEFAULT_THANKS)
    end
  end
end

area:start(function(self)
  self.orders = ns.OrderService.new(self.marketData, self.enchanting.index, self.bus, self.db.settings,
    function(recipeId) return self:materialsCost(recipeId) end)
  self.trade = ns.TradeService.new(self.bus, function(id)
    local recipe = self.enchanting.index:get(id)
    return recipe ~= nil and recipe.slot ~= nil
  end)
  self.sessionStart = self.now()
  self.bus:on("TradeCompleted", function(trade) self.orders:applyTrade(trade, self.now()) end)
  self.bus:on("TradeRecorded", function(tx, order) self:onTradeRecorded(tx, order) end)
  ns.TradeBar:init(self)
end)

-- The trade window
area:on("TRADE_SHOW", function(self)
  local partner = WoW.tradePartner()
  if partner then
    self.trade:open(partner, self.now())
    if self.db.settings.orderFromTrade and not self.orders:openFor(partner) then
      local lead = self.leads:findOpen(partner, self.now())
      if lead and ns.LeadService.OPEN[lead.status] then self:orderFromLead(lead) end
    end
    self.trade:update(WoW.tradeSnapshot())
  end
end)

area:on("TRADE_ACCEPT_UPDATE", function(self, _, mine, theirs)
  self.trade:accept(mine, theirs, WoW.tradeSnapshot())
end)

area:on({ "TRADE_MONEY_CHANGED", "TRADE_TARGET_ITEM_CHANGED", "TRADE_PLAYER_ITEM_CHANGED", "TRADE_UPDATE" }, function(self)
  self.trade:update(WoW.tradeSnapshot())
end)

area:on("UNIT_SPELLCAST_SUCCEEDED", function(self, _, unit, _, spellId)
  if unit == "player" then self.trade:spellCast(spellId) end
end)

area:on("UI_INFO_MESSAGE", function(self, _, _, message)
  if WoW.isTradeComplete(message) then self.trade:completed(self.now()) end
end)

area:on("TRADE_CLOSED", function(self)
  self.trade:closed(self.now())
end)

-- /cm
area:command("orders", function()
  ns.Live:show()
  ns.Live:setTab("orders")
end)

area:command("ledger", function(self)
  local now = self.now()
  WoW.print("Earned this session: " .. Util.money(self.orders:earnedSince(self.sessionStart)))
  WoW.print("Last 24 hours: " .. Util.money(self.orders:earnedSince(now - 86400))
    .. ", last 7 days: " .. Util.money(self.orders:earnedSince(now - 7 * 86400)))
  local txs = self.marketData.transactions
  for i = #txs, math.max(1, #txs - 4), -1 do
    local tx = txs[i]
    WoW.print(string.format("  %s  %s  %s", date and date("%b %d %H:%M", tx.t) or tx.t,
      Util.shortName(tx.customer), Util.money(tx.receivedCopper - tx.givenCopper)))
  end
end)

area:command("mats", function(self, rest)
  if rest == "" then
    WoW.print("Materials whisper: " .. (self.db.settings.materialsTemplate or DEFAULT_MATERIALS))
  else
    self.db.settings.materialsTemplate = rest
    WoW.print("Materials whisper saved.")
  end
end)

area:command("thanks", function(self, rest)
  if rest == "on" or rest == "off" then
    self.db.settings.thankOnPayment = rest == "on"
    WoW.print("Thank-you whisper on payment " .. rest .. ".")
  elseif rest ~= "" then
    self.db.settings.thanksTemplate = rest
    WoW.print("Thank-you whisper saved.")
  else
    WoW.print("Thank-you whisper (" .. (self.db.settings.thankOnPayment and "on" or "off") .. "): "
      .. (self.db.settings.thanksTemplate or DEFAULT_THANKS))
  end
end)

area:command("fee", function(self, rest)
  -- "/cm fee crusader 5g", "/cm fee 9 stam bracer 1g 50s", "/cm fee crusader off"
  -- The price is the last word, or the last two when both carry a unit ("1g 50s"); a bare number before
  -- it belongs to the enchant ("bracer stam 9 5g").
  local what, first, second = rest:match("^(.-)%s+(%S+)%s+(%S+)$")
  local amount, copper
  if first and Util.isMoneyWord(first) and Util.isMoneyWord(second) then
    amount = first .. " " .. second
  else
    what, amount = rest:match("^(.-)%s+(%S+)$")
  end
  copper = amount and Util.parseMoney(amount)
  local off = amount and amount:lower() == "off"
  local recipe = what and what ~= "" and self:findEnchant(what)
  if not recipe or not (copper or off) then
    return WoW.print("/cm fee <enchant> <amount, like 5g or 1g 50s> — or off")
  end
  self.db.settings.fees = self.db.settings.fees or {}
  self.db.settings.fees[recipe.id] = (not off) and copper or nil
  WoW.print(recipe.name .. ": " .. (off and "no fee" or Util.money(copper)) .. ". Orders already made keep their quote.")
end)

area:command("fees", function(self)
  local fees = self.db.settings.fees or {}
  local ids = Util.sortedKeys(fees)
  if #ids == 0 then WoW.print("No fees set. /cm fee crusader 5g sets one.") end
  for _, id in ipairs(ids) do
    local recipe = self.enchanting.index:get(id)
    WoW.print("  " .. (recipe and recipe.name or id) .. ": " .. Util.money(fees[id]))
  end
end)
