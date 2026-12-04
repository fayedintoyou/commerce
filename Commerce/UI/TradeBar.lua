-- A strip beside the trade window while trading a customer: their order's enchants as buttons (a click casts
-- it onto the item in "will not be traded"), what they still have to bring, and the gold on offer.
local _, ns = ...
local Util = ns.Util

local TradeBar = {}
ns.TradeBar = TradeBar

local SLOTS, GREY, GREEN, RED = 5, "|cff9d9d9d", "|cff7fd27f", "|cffe06c6c"

function TradeBar:init(app)
  self.app = app
  app.bus:on("TradeOpened", function() self:show() end)
  app.bus:on("TradeCompleted", function() self:hide() end)
  app.bus:on("TradeClosed", function() self:hide() end)
  app.bus:on("OrdersChanged", function() self:refresh() end)
  app.bus:on("TradeChanged", function() self:refresh() end)
end

function TradeBar:build()
  local anchor = TradeFrame or UIParent
  local f = CreateFrame("Frame", "CommerceTradeBar", anchor, "BackdropTemplate")
  f:SetSize(220, 60 + SLOTS * 24)
  if TradeFrame then f:SetPoint("TOPLEFT", TradeFrame, "TOPRIGHT", 4, 0) else f:SetPoint("CENTER", 300, 0) end
  f:SetBackdrop({
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
  })
  f:SetBackdropColor(0.05, 0.05, 0.08, 0.92)
  f:SetBackdropBorderColor(0.55, 0.45, 0.25, 1)
  self.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  self.title:SetPoint("TOPLEFT", 10, -9)
  self.mats = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  self.mats:SetPoint("TOPLEFT", 10, -26)
  self.mats:SetWidth(200)
  self.mats:SetJustifyH("LEFT")
  self.buttons = {}
  for i = 1, SLOTS do
    local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    b:SetSize(200, 22)
    b:SetPoint("TOPLEFT", 10, -44 - (i - 1) * 24)
    self.buttons[i] = b
  end
  self.start = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
  self.start:SetSize(200, 22)
  self.start:SetPoint("TOPLEFT", 10, -44)
  self.start:SetText("Start an order")
  self.start:SetScript("OnClick", function() self.app:orderForTrade() end)
  self.frame = f
end

function TradeBar:show()
  if not self.frame then self:build() end
  self.frame:Show()
  self:refresh()
end

function TradeBar:hide()
  if self.frame then self.frame:Hide() end
end

function TradeBar:refresh()
  if not self.frame or not self.frame:IsShown() then return end
  local app = self.app
  local partner = app.trade:partner()
  if not partner then return self:hide() end
  local order = app.orders:openFor(partner)
  self.title:SetText(Util.shortName(partner) .. (order and (GREY .. "  order " .. order.id .. "|r") or ""))
  self.start:SetShown(order == nil)
  if not order then
    self.mats:SetText(GREY .. "No order yet.|r")
    for _, b in ipairs(self.buttons) do b:Hide() end
    return
  end
  local owed = app.orders:materialsText(order)
  local more = #order.lines > SLOTS and (GREY .. "  +" .. (#order.lines - SLOTS) .. " more in /cm orders|r") or ""
  self.mats:SetText((owed and (RED .. "to bring: " .. owed .. "|r") or (GREEN .. "materials in|r")) .. more)
  for i, b in ipairs(self.buttons) do
    local line = order.lines[i]
    local recipe = line and app.enchanting.index:get(line.recipeId)
    if recipe then
      local cast = app.trade:castThisTrade(recipe.id)
      b:SetText((line.done and (Util.TICK .. " ") or "") .. ns.Live.shortEnchant(recipe) .. (cast and (GREEN .. " (on their item)|r") or ""))
      b:SetEnabled(not line.done and not cast and app:knows(recipe.id))
      b:SetScript("OnClick", function() app:enchantInTrade(recipe.id) end)
      b:Show()
    else
      b:Hide()
    end
  end
end
