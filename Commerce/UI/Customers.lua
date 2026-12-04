-- The Customers window: everyone who's had an order or an enchant from you, with orders, what they've
-- spent, their tips and when you last saw them. Hover for their recent orders and your note on them.
-- Whisper and invite from a row. /cm customers opens it.
local _, ns = ...
local Util = ns.Util

local Customers = {}
ns.Customers = Customers

local ROWS, ROW_HEIGHT, WIDTH = 14, 20, 470
local GREY, GOLD = "|cff9d9d9d", "|cffd8b25b"
local SORTS = { { "spent", "Spent" }, { "recent", "Recent" }, { "orders", "Orders" } }
local COLUMNS = { name = { 8, 150 }, orders = { 160, 50 }, spent = { 214, 80 }, tips = { 298, 70 }, seen = { 372, 80 } }

local function cell(row, column, template, justify)
  local fs = row:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
  fs:SetPoint("LEFT", COLUMNS[column][1], 0)
  fs:SetWidth(COLUMNS[column][2])
  fs:SetJustifyH(justify or "RIGHT")
  fs:SetWordWrap(false)
  return fs
end

local function smallButton(parent, label, width, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(width, 20)
  b:SetText(label)
  b:SetScript("OnClick", onClick)
  return b
end

function Customers:init(app)
  self.app = app
  self.sort, self.page = "spent", 1
  app.bus:on("OrdersChanged", function() self:refresh() end)
  app.bus:on("CustomersChanged", function() self:refresh() end)
end

--- Customers sorted for the window: only people who've done business (an order, or money spent).
function Customers:list()
  local list = {}
  for _, c in pairs(self.app.marketData.customers) do
    if c.orders > 0 or c.spentCopper ~= 0 then table.insert(list, c) end
  end
  local by = self.sort
  table.sort(list, function(a, b)
    local x, y
    if by == "recent" then x, y = a.lastSeen or 0, b.lastSeen or 0
    elseif by == "orders" then x, y = a.orders, b.orders
    else x, y = a.spentCopper, b.spentCopper end
    if x ~= y then return x > y end
    return a.name < b.name
  end)
  return list
end

--- A customer's orders, newest first.
function Customers:ordersOf(name)
  local list = {}
  for _, order in pairs(self.app.marketData.orders) do
    if order.customer == name then table.insert(list, order) end
  end
  table.sort(list, function(a, b) return a.created > b.created end)
  return list
end

function Customers:build()
  local f = CreateFrame("Frame", "CommerceCustomersFrame", UIParent, "BackdropTemplate")
  f:SetSize(WIDTH, 110 + ROWS * ROW_HEIGHT)
  f:SetPoint("CENTER", 40, -20)
  f:SetFrameStrata("DIALOG")
  f:SetMovable(true)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  f:SetBackdrop({
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
  })
  f:SetBackdropColor(0.05, 0.05, 0.08, 0.95)
  f:SetBackdropBorderColor(0.55, 0.45, 0.25, 1)
  if UISpecialFrames then table.insert(UISpecialFrames, "CommerceCustomersFrame") end

  local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOPLEFT", 10, -9)
  title:SetText("COMMERCE — CUSTOMERS")
  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 2, 2)
  close:SetScript("OnClick", function() f:Hide() end)

  self.sortButtons = {}
  for i, s in ipairs(SORTS) do
    local b = smallButton(f, s[2], 66, function() self.sort, self.page = s[1], 1 self:refresh() end)
    b:SetPoint("TOPLEFT", 8 + (i - 1) * 68, -28)
    self.sortButtons[s[1]] = b
  end
  self.summary = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  self.summary:SetPoint("TOPRIGHT", -10, -32)

  local header = CreateFrame("Frame", nil, f)
  header:SetSize(WIDTH - 16, ROW_HEIGHT)
  header:SetPoint("TOPLEFT", 8, -54)
  for column, label in pairs({ name = "Customer", orders = "Orders", spent = "Spent", tips = "Tips", seen = "Last seen" }) do
    cell(header, column, "GameFontNormalSmall", column == "name" and "LEFT" or "RIGHT"):SetText(label)
  end

  self.rows = {}
  for i = 1, ROWS do
    local row = CreateFrame("Button", nil, f)
    row:SetSize(WIDTH - 16, ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 8, -54 - i * ROW_HEIGHT)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    row.name = cell(row, "name", nil, "LEFT")
    row.orders = cell(row, "orders")
    row.spent = cell(row, "spent")
    row.tips = cell(row, "tips")
    row.seen = cell(row, "seen", "GameFontDisableSmall")
    row:SetScript("OnClick", function(r, mouse)
      if not r.customer then return end
      if mouse == "RightButton" then self.app:invite({ sender = r.customer.name })
      else ns.WoW.startWhisper(r.customer.name) end
    end)
    row:SetScript("OnEnter", function(r) self:tooltip(r) end)
    row:SetScript("OnLeave", GameTooltip_Hide)
    self.rows[i] = row
  end

  self.prev = smallButton(f, "<", 26, function() self.page = math.max(1, self.page - 1) self:refresh() end)
  self.prev:SetPoint("BOTTOMLEFT", 8, 8)
  self.nextButton = smallButton(f, ">", 26, function() self.page = self.page + 1 self:refresh() end)
  self.nextButton:SetPoint("LEFT", self.prev, "RIGHT", 4, 0)
  self.pageText = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  self.pageText:SetPoint("LEFT", self.nextButton, "RIGHT", 8, 0)
  local hint = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  hint:SetPoint("BOTTOMRIGHT", -10, 12)
  hint:SetText("Click: whisper · Right-click: invite")
  self.empty = f:CreateFontString(nil, "OVERLAY", "GameFontDisable")
  self.empty:SetPoint("CENTER", 0, -10)
  self.empty:SetText("No customers yet: they appear after an order or a paid trade.")
  self.frame = f
end

function Customers:tooltip(row)
  local c = row.customer
  if not c then return end
  local app = self.app
  GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
  GameTooltip:SetText(c.name)
  if c.note then GameTooltip:AddLine(c.note, 1, 0.82, 0, true) end
  GameTooltip:AddLine("First seen " .. Util.ago(app.now() - (c.firstSeen or app.now())), 0.6, 0.6, 0.6)
  for i, order in ipairs(self:ordersOf(c.name)) do
    if i > 5 then break end
    local names = {}
    for _, line in ipairs(order.lines) do
      local recipe = app.enchanting.index:get(line.recipeId)
      table.insert(names, recipe and ns.Live.shortEnchant(recipe) or tostring(line.recipeId))
    end
    GameTooltip:AddDoubleLine(order.status .. ": " .. table.concat(names, ", "), Util.money(order.paidCopper),
      1, 1, 1, 0.85, 0.7, 0.36)
  end
  GameTooltip:Show()
end

function Customers:show()
  if not self.frame then self:build() end
  self.frame:Show()
  self:refresh()
end

function Customers:toggle()
  if self.frame and self.frame:IsShown() then self.frame:Hide() else self:show() end
end

function Customers:refresh()
  if not self.frame or not self.frame:IsShown() then return end
  local app = self.app
  local list = self:list()
  for name, b in pairs(self.sortButtons) do b:SetEnabled(name ~= self.sort) end
  local spent, tips, regulars = 0, 0, 0
  for _, c in ipairs(list) do
    spent, tips = spent + c.spentCopper, tips + (c.tipCopper or 0)
    if (c.completed or 0) > 1 then regulars = regulars + 1 end
  end
  self.summary:SetText(string.format("%d customers · %d came back · %s spent · %s in tips",
    #list, regulars, Util.money(spent), Util.money(tips)))
  local pages = math.max(1, math.ceil(#list / ROWS))
  self.page = math.min(self.page, pages)
  local first = (self.page - 1) * ROWS
  local now = app.now()
  for i, row in ipairs(self.rows) do
    local c = list[first + i]
    row.customer = c
    if c then
      row.name:SetText(Util.shortName(c.name) .. (c.note and (GREY .. " *|r") or ""))
      row.orders:SetText(c.orders)
      row.spent:SetText(Util.money(c.spentCopper))
      row.tips:SetText((c.tipCopper or 0) > 0 and (GOLD .. Util.money(c.tipCopper) .. "|r") or (GREY .. "—|r"))
      row.seen:SetText(c.lastSeen and Util.ago(now - c.lastSeen) or "")
      row:Show()
    else
      row:Hide()
    end
  end
  self.prev:SetEnabled(self.page > 1)
  self.nextButton:SetEnabled(self.page < pages)
  self.pageText:SetText(#list > 0 and string.format("%d–%d of %d", first + 1, math.min(first + ROWS, #list), #list) or "")
  self.empty:SetShown(#list == 0)
end
