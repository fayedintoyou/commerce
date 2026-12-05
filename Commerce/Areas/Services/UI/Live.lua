-- The live window, small enough to keep open while enchanting. Drag the title to move it; /cm toggles it.
-- This file is the frame around the tabs; what's in it is registered (Core/Modules.lua), not listed here:
--
-- A tab (`area:tab(def)`, shown in the order registered) is { id, label } plus either rows or a panel:
--   title = function(live) -> the tab button's text, when it changes ("Leads 3")
--   list  = function(live) -> the items to show, one per row
--   fill  = function(live, row, item, now): fills a row (row.name, row.when, row.what, row.quote, and
--           four buttons set with Live.setButton)
--   empty = what to say when the list is empty
--   build = function(live, frame) -> a panel frame, shown instead of the rows
--   show  = function(live, now): fills that panel
-- A window registered with `feedLabel` (and `feedWidth`, `tip`) gets a button beside the title.
-- LeadsTab.lua, OrdersTab.lua and AdvertTab.lua are the tabs so far.
local _, ns = ...
local Util = ns.Util

local Live = {}
ns.Live = Live

local ROWS, ROW_HEIGHT, WIDTH = 6, 58, 340
local GOLD, GREEN = "|cffd8b25b", "|cff7fd27f"
Live.WIDTH = WIDTH

function Live.shortEnchant(recipe)
  -- "Enchant Bracer - Superior Stamina" -> "Bracer: Superior Stamina"
  local slot, effect = recipe.name:match("^Enchant (.+) %- (.+)$")
  return slot and (slot .. ": " .. effect) or recipe.name
end

local function button(parent, width)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(width, 20)
  b:SetScript("OnLeave", GameTooltip_Hide)
  b:SetScript("OnEnter", function(self)
    if not self.tip then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(self:GetText() or "")
    GameTooltip:AddLine(self.tip, 1, 1, 1)
    GameTooltip:Show()
  end)
  return b
end

Live.button = button

-- Each row has four buttons; a tab's fill says what they are for the row's item.
function Live.setButton(b, label, tip, onClick)
  if not label then b:Hide() return end
  b:SetText(label)
  b.tip = tip
  b:SetScript("OnClick", onClick)
  b:Show()
end

function Live:build()
  local f = CreateFrame("Frame", "CommerceLiveFrame", UIParent, "BackdropTemplate")
  f:SetSize(WIDTH, 50 + ROWS * ROW_HEIGHT)
  f:SetPoint("RIGHT", UIParent, "RIGHT", -60, 60)
  f:SetFrameStrata("MEDIUM")
  f:SetMovable(true)
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", function(frame)
    frame:StopMovingOrSizing()
    local point, _, relative, x, y = frame:GetPoint()
    self.app.db.settings.livePosition = { point, relative, x, y }
  end)
  f:SetBackdrop({
    bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
    edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border", edgeSize = 14,
    insets = { left = 3, right = 3, top = 3, bottom = 3 },
  })
  f:SetBackdropColor(0.05, 0.05, 0.08, 0.92)
  f:SetBackdropBorderColor(0.55, 0.45, 0.25, 1)

  local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOPLEFT", 10, -9)
  title:SetText("COMMERCE")
  self.status = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  self.status:SetPoint("TOPRIGHT", -28, -10)
  self.summary = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  self.summary:SetPoint("TOPRIGHT", -10, -29)

  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 2, 2)
  close:SetScript("OnClick", function() self:hide() end)
  -- A button beside the title for each window that asked for one.
  local previous
  for _, window in ipairs(ns.Modules:windows()) do
    if window.feedLabel then
      local b = button(f, window.feedWidth or 64)
      b:SetText(window.feedLabel)
      if previous then b:SetPoint("LEFT", previous, "RIGHT", 4, 0) else b:SetPoint("LEFT", title, "RIGHT", 8, 0) end
      b.tip = window.tip
      b:SetScript("OnClick", window.toggle)
      previous = b
    end
  end

  self.tabs = {}
  for i, tab in ipairs(ns.Modules:tabs()) do
    local t = button(f, 64)
    t:SetPoint("TOPLEFT", 8 + (i - 1) * 67, -24)
    t:SetText(tab.label)
    t:SetScript("OnClick", function() self:setTab(tab.id) end)
    self.tabs[tab.id] = t
  end

  self.rows = {}
  for i = 1, ROWS do
    local row = CreateFrame("Frame", nil, f)
    row:SetSize(WIDTH - 16, ROW_HEIGHT - 4)
    row:SetPoint("TOPLEFT", 8, -48 - (i - 1) * ROW_HEIGHT)
    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.name:SetPoint("TOPLEFT", 2, 0)
    row.when = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.when:SetPoint("TOPRIGHT", -2, 0)
    for _, key in ipairs({ "what", "quote" }) do
      local line = row:CreateFontString(nil, "OVERLAY", key == "what" and "GameFontHighlightSmall" or "GameFontDisableSmall")
      line:SetPoint("TOPLEFT", 2, key == "what" and -13 or -25)
      line:SetWidth(WIDTH - 20)
      line:SetJustifyH("LEFT")
      line:SetWordWrap(false)
      row[key] = line
    end
    row.buttons = {}
    local widths = { 66, 70, 62, 66 }
    for b = 1, 4 do
      local btn = button(row, widths[b])
      if b == 1 then btn:SetPoint("BOTTOMLEFT", 0, 0) else btn:SetPoint("LEFT", row.buttons[b - 1], "RIGHT", 4, 0) end
      row.buttons[b] = btn
    end
    self.rows[i] = row
  end

  self.panels = {}
  for _, tab in ipairs(ns.Modules:tabs()) do
    if tab.build then self.panels[tab.id] = tab.build(self, f) end
  end

  self.empty = f:CreateFontString(nil, "OVERLAY", "GameFontDisable")
  self.empty:SetPoint("CENTER", 0, -10)

  local pos = self.app.db.settings.livePosition
  if pos then
    f:ClearAllPoints()
    f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
  end
  f:SetScript("OnUpdate", function(_, elapsed)
    self.sinceRefresh = (self.sinceRefresh or 0) + elapsed
    if self.sinceRefresh > 1 then self:refresh() end
  end)
  self.frame = f
end

function Live:init(app)
  self.app = app
  self.tab = ns.Modules:tabs()[1].id
  for _, e in ipairs({ "LeadAdded", "LeadUpdated", "LeadsChanged", "KnowledgeChanged", "OrdersChanged" }) do
    app.bus:on(e, function() self:refresh() end)
  end
end

function Live:setTab(tab)
  self.tab = tab
  self:refresh()
end

function Live:show()
  if not self.frame then self:build() end
  self.frame:Show()
  self.app.db.settings.liveShown = true
  self:refresh()
end

function Live:hide()
  if self.frame then self.frame:Hide() end
  self.app.db.settings.liveShown = false
end

function Live:toggle()
  if self.frame and self.frame:IsShown() then self:hide() else self:show() end
end

function Live:isShown()
  return self.frame and self.frame:IsShown()
end

function Live:refresh()
  if not self.frame or not self.frame:IsShown() then return end
  self.sinceRefresh = 0
  local app = self.app
  local now = app.now()
  local availability = app.db.settings.availability
  self.status:SetText(availability == "available" and (GREEN .. "AVAILABLE|r") or (GOLD .. availability:upper() .. "|r"))
  self.summary:SetText("session " .. Util.money(app.orders:earnedSince(app.sessionStart)))
  local tabs = ns.Modules:tabs()
  local current = tabs[1]
  for _, tab in ipairs(tabs) do
    if tab.id == self.tab then current = tab end
    if tab.title then self.tabs[tab.id]:SetText(tab.title(self)) end
  end
  for name, tab in pairs(self.tabs) do tab:SetEnabled(self.tab ~= name) end
  for id, panel in pairs(self.panels) do panel:SetShown(self.tab == id) end
  if current.show then
    for _, row in ipairs(self.rows) do row:Hide() end
    self.empty:Hide()
    return current.show(self, now)
  end
  local list = current.list(self)
  for i, row in ipairs(self.rows) do
    local item = list[i]
    if item then
      current.fill(self, row, item, now)
      row:Show()
    else
      row:Hide()
    end
  end
  self.empty:SetText(current.empty)
  self.empty:SetShown(#list == 0)
end
