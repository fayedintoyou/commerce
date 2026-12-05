-- The Recipes window: every recipe this character knows, from every profession read so far, ranked by
-- profit sold to a vendor, at auction, or the better of the two. Click a row to open it in its profession
-- window; shift-click links it; hover for the breakdown. "Read next" opens the next profession not read yet
-- (the client only describes the open one). The bottom row holds 0.5's settings. /cm recipes opens it.
local _, ns = ...
local Util, WoW = ns.Util, ns.WoW

local Recipes = {}
ns.Recipes = Recipes

local ROWS, ROW_HEIGHT, WIDTH = 14, 20, 560
local GREY = "|cff9d9d9d"
local SORTS = { { "best", "Best" }, { "vendor", "Vendor" }, { "auction", "Auction" } }
local COLUMNS = { name = { 8, 230 }, profession = { 242, 90 }, cost = { 336, 70 }, vendor = { 410, 70 }, auction = { 484, 68 } }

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

-- The settings along the bottom: { setting, label, what it does }.
local TOGGLES = {
  { "craftBlock", "Block", "Profit lines under the selected recipe in the profession window." },
  { "disenchantTooltip", "Tooltip", "Disenchant value and a sell-or-disenchant verdict on item tooltips." },
  { "minimapButton", "Minimap", "The Commerce button on the minimap." },
}

function Recipes:init(app)
  self.app = app
  self.sort, self.page = "best", 1
  for _, e in ipairs({ "PricesChanged", "RecipesRead", "CraftSettingsChanged" }) do
    app.bus:on(e, function() self:refresh() end)
  end
  -- Item details arrive one by one; catch up a moment later rather than once per item.
  app.bus:on("ItemInfoReceived", function()
    if self.pending or not self:isShown() then return end
    self.pending = true
    WoW.after(0.5, function() self.pending = false self:refresh() end)
  end)
end

function Recipes:build()
  local f = CreateFrame("Frame", "CommerceRecipesFrame", UIParent, "BackdropTemplate")
  f:SetSize(WIDTH, 128 + ROWS * ROW_HEIGHT)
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
  if UISpecialFrames then table.insert(UISpecialFrames, "CommerceRecipesFrame") end -- Escape closes it

  local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  title:SetPoint("TOPLEFT", 10, -9)
  title:SetText("COMMERCE — RECIPES")
  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 2, 2)
  close:SetScript("OnClick", function() f:Hide() end)

  self.sortButtons = {}
  for i, s in ipairs(SORTS) do
    local b = smallButton(f, s[2], 70, function() self.sort, self.page = s[1], 1 self:refresh() end)
    b:SetPoint("TOPLEFT", 8 + (i - 1) * 72, -28)
    self.sortButtons[s[1]] = b
  end
  self.readButton = smallButton(f, "Read next profession", 150, function() ns.Crafting.readNext(self.app) end)
  self.readButton:SetPoint("TOPRIGHT", -8, -28)

  self.summary = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  self.summary:SetPoint("TOPLEFT", 10, -54)
  self.summary:SetWidth(WIDTH - 20)
  self.summary:SetJustifyH("LEFT")

  local header = CreateFrame("Frame", nil, f)
  header:SetSize(WIDTH - 16, ROW_HEIGHT)
  header:SetPoint("TOPLEFT", 8, -72)
  for column, label in pairs({ name = "Recipe", profession = "Profession", cost = "Cost", vendor = "Vendor", auction = "Auction" }) do
    cell(header, column, "GameFontNormalSmall", (column == "name" or column == "profession") and "LEFT" or "RIGHT"):SetText(label)
  end

  self.rows = {}
  for i = 1, ROWS do
    local row = CreateFrame("Button", nil, f)
    row:SetSize(WIDTH - 16, ROW_HEIGHT)
    row:SetPoint("TOPLEFT", 8, -72 - i * ROW_HEIGHT)
    row:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
    row.name = cell(row, "name")
    row.profession = cell(row, "profession", "GameFontDisableSmall")
    row.cost = cell(row, "cost", nil, "RIGHT")
    row.vendor = cell(row, "vendor", nil, "RIGHT")
    row.auction = cell(row, "auction", nil, "RIGHT")
    row:SetScript("OnClick", function(r)
      if not r.result then return end
      if IsShiftKeyDown() then
        local link = WoW.recipeLink(r.result.id)
        if link then WoW.insertIntoChat(link) end
      else
        ns.Crafting.openRecipe(self.app, r.result.id)
      end
    end)
    row:SetScript("OnEnter", function(r)
      if not r.result then return end
      ns.CraftBlock.tooltip(r.result, r, self.app.prices)
      GameTooltip:AddLine("Click to open it; shift-click to link it.", 0.6, 0.6, 0.6)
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

  self.toggles = {}
  for i, t in ipairs(TOGGLES) do
    local b = smallButton(f, t[2], 92, function()
      self.app.db.settings[t[1]] = not self.app.db.settings[t[1]]
      self.app.bus:emit("CraftSettingsChanged")
    end)
    b:SetPoint("BOTTOMRIGHT", -8 - (#TOGGLES - i) * 94, 8)
    b:SetScript("OnEnter", function(btn)
      GameTooltip:SetOwner(btn, "ANCHOR_TOP")
      GameTooltip:SetText(t[3], 1, 1, 1, 1, true)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", GameTooltip_Hide)
    self.toggles[t[1]] = { button = b, label = t[2] }
  end

  self.empty = f:CreateFontString(nil, "OVERLAY", "GameFontDisable")
  self.empty:SetPoint("CENTER", 0, -20)
  self.empty:SetWidth(WIDTH - 60)
  self.frame = f
end

function Recipes:isShown()
  return self.frame ~= nil and self.frame:IsShown()
end

function Recipes:show()
  if not self.frame then self:build() end
  self.frame:Show()
  self:refresh()
end

function Recipes:toggle()
  if self:isShown() then self.frame:Hide() else self:show() end
end

--- The known recipes ranked by the current sort.
function Recipes:ranked()
  local app = self.app
  return app.crafts:rank(app.recipeBook:known(), self.sort)
end

local function money(copper) return copper and Util.money(copper) or (GREY .. "—|r") end

function Recipes:refresh()
  if not self:isShown() then return end
  local app = self.app
  for name, b in pairs(self.sortButtons) do b:SetEnabled(name ~= self.sort) end
  for key, t in pairs(self.toggles) do t.button:SetText(t.label .. ": " .. (app.db.settings[key] and "on" or "off")) end

  local rows = self:ranked()
  local read = {}
  for _, p in ipairs(app.recipeBook:read()) do table.insert(read, p.name .. " " .. p.count) end
  local unread = {}
  for _, p in ipairs(app.recipeBook:unread(WoW.characterProfessions())) do table.insert(unread, p.name) end
  self.summary:SetText((#read > 0 and ("Read: " .. table.concat(read, ", ")) or "Nothing read yet")
    .. (#unread > 0 and (GREY .. " · not read: " .. table.concat(unread, ", ") .. "|r") or "")
    .. (WoW.hasAuctionator() and "" or (GREY .. " · no Auctionator: no auction prices|r"))
    .. GREY .. string.format(" · %g%% auction cut|r", app.prices:cut() * 100))
  self.readButton:SetEnabled(#unread > 0 or #read == 0)

  local pages = math.max(1, math.ceil(#rows / ROWS))
  self.page = math.min(self.page, pages)
  local first = (self.page - 1) * ROWS
  for i, row in ipairs(self.rows) do
    local r = rows[first + i]
    row.result = r
    if r then
      row.name:SetText(r.name or ("recipe " .. tostring(r.id)))
      row.profession:SetText(r.profession or "")
      row.cost:SetText(money(r.cost))
      row.vendor:SetText(r.output and (r.profit.vendor and ns.CraftBlock.signed(r.profit.vendor) or (GREY .. "—|r")) or "")
      row.auction:SetText(r.output and (r.profit.auction and ns.CraftBlock.signed(r.profit.auction) or (GREY .. "—|r")) or "")
      row:Show()
    else
      row:Hide()
    end
  end
  self.prev:SetEnabled(self.page > 1)
  self.nextButton:SetEnabled(self.page < pages)
  self.pageText:SetText(#rows > 0 and string.format("%d–%d of %d", first + 1, math.min(first + ROWS, #rows), #rows) or "")
  self.empty:SetText("No recipes read yet. Open a profession window, or click Read next profession.")
  self.empty:SetShown(#rows == 0)
end
