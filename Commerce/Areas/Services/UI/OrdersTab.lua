-- The live feed's Orders tab: work agreed to, what's still to bring, and what's been paid.
local _, ns = ...
local Util = ns.Util
local Live = ns.Live
local setButton = Live.setButton

local GOLD, GREY, GREEN, RED = "|cffd8b25b", "|cff9d9d9d", "|cff7fd27f", "|cffe06c6c"

function Live:describeOrder(order)
  local parts = {}
  for _, line in ipairs(order.lines) do
    local recipe = self.app.enchanting.index:get(line.recipeId)
    local name = recipe and Live.shortEnchant(recipe) or tostring(line.recipeId)
    local mats = line.materials == "enchanter" and (GREY .. " (my mats)|r") or ""
    table.insert(parts, (line.done and (Util.TICK .. GREEN .. " ") or "") .. name .. (line.done and "|r" or "") .. mats)
  end
  return #parts > 0 and table.concat(parts, ", ") or (GREY .. "no enchants yet|r")
end

function Live:fillOrder(row, order, now)
  local app = self.app
  row.name:SetText(Util.shortName(order.customer) .. GREY .. "  order " .. order.id .. "|r")
  local quote = app.orders:quote(order)
  local money
  -- "paid 7g of 5g (2g tip)": the tip is part of what was paid, not on top of it.
  if quote.total then
    money = "paid " .. Util.money(order.paidCopper) .. " of " .. Util.money(quote.total)
  elseif order.paidCopper > 0 then
    money = "paid " .. Util.money(order.paidCopper)
  end
  if order.tipCopper and order.tipCopper > 0 then money = (money or "") .. " (" .. Util.money(order.tipCopper) .. " tip)" end
  row.when:SetText((money and (GOLD .. money .. "|r  ") or "") .. Util.ago(now - order.created))
  row.what:SetText(self:describeOrder(order))
  local owed = app.orders:materialsText(order)
  row.quote:SetText(owed and (RED .. "to bring: " .. owed .. "|r") or (GREEN .. "materials in|r"))
  local b = row.buttons
  setButton(b[1], "Invite", nil, function() app:invite({ sender = order.customer }) end)
  setButton(b[2], "Mats", "Whisper them the materials still to bring.", function() app:whisperMaterials(order) end)
  setButton(b[3], "Done", "Mark the order complete.", function() app:closeOrder(order, "completed") end)
  setButton(b[4], "Cancel", nil, function() app:closeOrder(order, "cancelled") end)
end

ns.Modules:area("services"):tab({
  id = "orders", label = "Orders", empty = "No open orders.",
  title = function(live) return "Orders " .. #live.app.orders:open() end,
  list = function(live) return live.app.orders:open() end,
  fill = function(live, row, order, now) live:fillOrder(row, order, now) end,
})
