-- The Market window: what people asked for over a day, week or month, how often per hour of chat watched,
-- how many other enchanters advertise it, and whether you know it. "To learn" lists the enchants asked for
-- that you don't know yet. Shift-click a row to link the enchant in chat. /cm market opens it.
local _, ns = ...
local Util = ns.Util

local Market = {}
ns.Market = Market

local ROWS, ROW_HEIGHT, WIDTH = 14, 20, 520
local GREY, GREEN, RED, GOLD = "|cff9d9d9d", "|cff7fd27f", "|cffe06c6c", "|cffd8b25b"
local PERIODS = { { "day", "Day", 86400 }, { "week", "Week", 7 * 86400 }, { "month", "Month", 30 * 86400 } }
local FILTERS = { { "all", "All" }, { "known", "You know" }, { "learn", "To learn" } }
-- Columns: x offset and width.
local COLUMNS = { name = { 8, 250 }, asked = { 262, 50 }, rate = { 316, 60 }, sellers = { 380, 55 }, status = { 440, 72 } }

local function smallButton(parent, label, width, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(width, 20)
  b:SetText(label)
  b:SetScript("OnClick", onClick)
  return b
end

local function cell(row, column, template, justify)
  local fs = row:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
  fs:SetPoint("LEFT", COLUMNS[column][1], 0)
  fs:SetWidth(COLUMNS[column][2])
  fs:SetJustifyH(justify or "LEFT")
  fs:SetWordWrap(false)
  return fs
end

function Market:init(app)
  self.app = app
  self.period, self.filter, self.page = "week", "all", 1
  -- New asks and adverts show while the window is open (at most once a second).
  app.bus:on("MarketChanged", function()
    if not self.frame or not self.frame:IsShown() then return end
    local now = app.now()
    if not self.lastRefresh or now - self.lastRefresh >= 1 then return self:refresh() end
    -- Throttled: catch up a second later so the last ask of a burst still shows.
    if not self.pending and C_Timer and C_Timer.After then
      self.pending = true
      C_Timer.After(1, function() self.pending = false self:refresh() end)
    end
  end)
  app.bus:on("KnowledgeChanged", function() self:refresh() end)
end

function Market:build()
  local f = CreateFrame("Frame", "CommerceMarketFrame", UIParent, "BackdropTemplate")
  f:SetSize(WIDTH, 120 + ROWS * ROW_HEIGHT)
  f:SetPoint("CENTER")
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
  if UISpecialFrames then table.insert(UISpecialFrames, "CommerceMarketFrame") end -- Escape closes it

  local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOPLEFT", 10, -9)
  title:SetText("COMMERCE — MARKET")
  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 2, 2)
  close:SetScript("OnClick", function() f:Hide() end)

  self.periodButtons, self.filterButtons = {}, {}
  for i, p in ipairs(PERIODS) do
    local b = smallButton(f, p[2], 60, function() self.period, self.page = p[1], 1 self:refresh() end)
    b:SetPoint("TOPLEFT", 8 + (i - 1) * 62, -28)
    self.periodButtons[p[1]] = b
  end
  for i, flt in ipairs(FILTERS) do
    local b = smallButton(f, flt[2], 76, function() self.filter, self.page = flt[1], 1 self:refresh() end)
    b:SetPoint("TOPRIGHT", -8 - (#FILTERS - i) * 78, -28)
    self.filterButtons[flt[1]] = b
  end

  self.summary = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  self.summary:SetPoint("TOPLEFT", 10, -54)
  self.summary:SetWidth(WIDTH - 20)
  self.summary:SetJustifyH("LEFT")

  local header = CreateFrame("Frame", nil, f)
  header:SetSize(WIDTH - 16, ROW_HEIGHT)
  header:SetPoint("TOPLEFT", 8, -72)
  for column, label in pairs({ name = "Enchant", asked = "Asked", rate = "Per hour", sellers = "Sellers", status = "" }) do
    cell(header, column, "GameFontNormalSmall", column == "name" and "LEFT" or "RIGHT"):SetText(label)
  end

  self.rows = {}
  for i = 1, ROWS do
    local row = CreateFrame("Button", nil, f)
    row:SetSize(WIDTH - 16, ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 8, -72 - i * ROW_HEIGHT)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.name = cell(row, "name")
    row.asked = cell(row, "asked", nil, "RIGHT")
    row.rate = cell(row, "rate", nil, "RIGHT")
    row.sellers = cell(row, "sellers", nil, "RIGHT")
    row.status = cell(row, "status", "GameFontDisableSmall", "RIGHT")
    row:SetScript("OnClick", function(r)
      if r.recipeId and IsShiftKeyDown() then
        local link = ns.WoW.recipeLink(r.recipeId)
        if link then ns.WoW.insertIntoChat(link) end
      end
    end)
    row:SetScript("OnEnter", function(r)
      if not r.recipeId then return end
      local recipe = self.app.enchanting.index:get(r.recipeId)
      GameTooltip:SetOwner(r, "ANCHOR_RIGHT")
      GameTooltip:SetText(recipe.name)
      if recipe.text then GameTooltip:AddLine(recipe.text, 1, 1, 1, true) end
      local reagents = {}
      for _, reagent in ipairs(recipe.reagents) do
        table.insert(reagents, reagent[2] .. " " .. (self.app.enchanting.index.items[reagent[1]] or reagent[1]))
      end
      GameTooltip:AddLine(table.concat(reagents, ", "), 0.8, 0.8, 0.8, true)
      GameTooltip:AddLine("Skill " .. recipe.skill .. ", learned from: " .. recipe.source, 0.6, 0.6, 0.6)
      GameTooltip:AddLine("Shift-click to link it in chat.", 0.6, 0.6, 0.6)
      GameTooltip:Show()
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
    self.rows[i] = row
  end

  self.prev = smallButton(f, "<", 26, function() self.page = math.max(1, self.page - 1) self:refresh() end)
  self.prev:SetPoint("BOTTOMLEFT", 8, 8)
  self.nextButton = smallButton(f, ">", 26, function() self.page = self.page + 1 self:refresh() end)
  self.nextButton:SetPoint("LEFT", self.prev, "RIGHT", 4, 0)
  self.pageText = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  self.pageText:SetPoint("LEFT", self.nextButton, "RIGHT", 8, 0)
  self.empty = f:CreateFontString(nil, "OVERLAY", "GameFontDisable")
  self.empty:SetPoint("CENTER", 0, -20)
  self.frame = f
end

function Market:show()
  if not self.frame then self:build() end
  self.frame:Show()
  self:refresh()
end

function Market:toggle()
  if self.frame and self.frame:IsShown() then self.frame:Hide() else self:show() end
end

function Market:report()
  local seconds
  for _, p in ipairs(PERIODS) do if p[1] == self.period then seconds = p[3] end end
  local app = self.app
  return app.market:report(app.now(), seconds, app.character.known, app.enchanting.index)
end

local function keep(filter, row)
  if filter == "known" then return row.known end
  if filter == "learn" then return not row.known and row.asked > 0 end
  return true
end

function Market:refresh()
  if not self.frame or not self.frame:IsShown() then return end
  self.lastRefresh = self.app.now()
  local report = self:report()
  for name, b in pairs(self.periodButtons) do b:SetEnabled(name ~= self.period) end
  for name, b in pairs(self.filterButtons) do b:SetEnabled(name ~= self.filter) end

  local asked = report.askedKnown + report.askedUnknown
  self.summary:SetText(string.format(
    "%s hours of chat watched · %d customers · %d enchants asked for (%s%d you can do|r, %s%d you can't|r) · %d unnamed · %d adverts seen",
    string.format("%.1f", report.hours), report.customers, asked, GREEN, report.askedKnown, RED,
    report.askedUnknown, report.unresolved, report.adverts))

  local rows = {}
  for _, r in ipairs(report.rows) do if keep(self.filter, r) then table.insert(rows, r) end end
  local pages = math.max(1, math.ceil(#rows / ROWS))
  self.page = math.min(self.page, pages)
  local first = (self.page - 1) * ROWS
  local index = self.app.enchanting.index
  for i, row in ipairs(self.rows) do
    local r = rows[first + i]
    row.recipeId = r and r.recipeId
    if r then
      local recipe = index:get(r.recipeId)
      local name = recipe and recipe.name:gsub("^Enchant ", "") or tostring(r.recipeId)
      row.name:SetText(r.known and name or (GREY .. name .. "|r"))
      row.asked:SetText(r.asked > 0 and r.asked or (GREY .. "—|r"))
      row.rate:SetText(r.perHour and string.format("%.2f", r.perHour) or (GREY .. "—|r"))
      row.sellers:SetText(r.sellers >= 3 and (GOLD .. r.sellers .. "|r") or r.sellers > 0 and r.sellers or (GREY .. "0|r"))
      row.status:SetText(r.known and (GREEN .. "known|r") or (RED .. (recipe and recipe.source or "?") .. "|r"))
      row:Show()
    else
      row:Hide()
    end
  end
  self.prev:SetEnabled(self.page > 1)
  self.nextButton:SetEnabled(self.page < pages)
  self.pageText:SetText(#rows > 0 and string.format("%d–%d of %d", first + 1, math.min(first + ROWS, #rows), #rows) or "")
  local empty = { all = "Nothing seen yet. Leave chat open in a city and check back.",
    known = "Nobody has asked for an enchant you know yet.", learn = "Nothing asked for that you don't know." }
  self.empty:SetText(empty[self.filter])
  self.empty:SetShown(#rows == 0)
end
