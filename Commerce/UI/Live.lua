-- The live feed: a small window of people asking for enchants, each with Invite, Whisper and Dismiss.
-- Meant to stay open while enchanting. Drag the title to move it; /cm toggles it.
local _, ns = ...
local Util = ns.Util

local Live = {}
ns.Live = Live

local ROWS, ROW_HEIGHT, WIDTH = 6, 58, 330
local GOLD, GREY, GREEN, RED = "|cffd8b25b", "|cff9d9d9d", "|cff7fd27f", "|cffe06c6c"

local STATUS_LABEL = { new = "", contacted = "whispered", invited = "invited" }

local function shortEnchant(recipe)
  -- "Enchant Bracer - Superior Stamina" -> "Bracer: Superior Stamina"
  local slot, effect = recipe.name:match("^Enchant (.+) %- (.+)$")
  return slot and (slot .. ": " .. effect) or recipe.name
end

function Live:describe(lead)
  local parts = {}
  for _, r in ipairs(lead.requests) do
    local id = r.recipeId or r.candidates[1]
    local recipe = id and self.app.enchanting.index:get(id)
    if recipe then
      local known = self.app:knows(id)
      local mark = known and GREEN or RED
      local unsure = r.confidence ~= "high" and "?" or ""
      table.insert(parts, mark .. shortEnchant(recipe) .. unsure .. "|r")
    end
  end
  if #parts == 0 then
    local slot = lead.slots and lead.slots[1]
    return GREY .. (slot and ("wants a " .. slot .. " enchant") or "wants an enchanter") .. "|r"
  end
  return table.concat(parts, ", ")
end

local function button(parent, label, width, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(width, 20)
  b:SetText(label)
  b:SetScript("OnClick", onClick)
  return b
end

function Live:build()
  local f = CreateFrame("Frame", "CommerceLiveFrame", UIParent, "BackdropTemplate")
  f:SetSize(WIDTH, 44 + ROWS * ROW_HEIGHT)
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
  title:SetText("COMMERCE — LIVE")
  self.status = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  self.status:SetPoint("TOPRIGHT", -28, -10)
  self.summary = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  self.summary:SetPoint("TOPLEFT", 10, -25)

  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 2, 2)
  close:SetScript("OnClick", function() self:hide() end)

  self.rows = {}
  for i = 1, ROWS do
    local row = CreateFrame("Frame", nil, f)
    row:SetSize(WIDTH - 16, ROW_HEIGHT - 4)
    row:SetPoint("TOPLEFT", 8, -40 - (i - 1) * ROW_HEIGHT)
    row.name = row:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    row.name:SetPoint("TOPLEFT", 2, 0)
    row.when = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.when:SetPoint("TOPRIGHT", -2, 0)
    row.what = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.what:SetPoint("TOPLEFT", 2, -13)
    row.what:SetWidth(WIDTH - 20)
    row.what:SetJustifyH("LEFT")
    row.what:SetWordWrap(false)
    row.quote = row:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    row.quote:SetPoint("TOPLEFT", 2, -25)
    row.quote:SetWidth(WIDTH - 20)
    row.quote:SetJustifyH("LEFT")
    row.quote:SetWordWrap(false)
    row.invite = button(row, "Invite", 70, function() self.app:invite(row.lead) end)
    row.invite:SetPoint("BOTTOMLEFT", 0, 0)
    row.whisper = button(row, "Whisper", 76, function()
      if IsShiftKeyDown() then self.app:startWhisper(row.lead) else self.app:whisper(row.lead) end
    end)
    row.whisper:SetPoint("LEFT", row.invite, "RIGHT", 4, 0)
    row.dismiss = button(row, "Dismiss", 70, function()
      if IsShiftKeyDown() then self.app:ignore(row.lead) else self.app:dismiss(row.lead) end
    end)
    row.dismiss:SetPoint("LEFT", row.whisper, "RIGHT", 4, 0)
    row.whisper:SetScript("OnEnter", function(b)
      GameTooltip:SetOwner(b, "ANCHOR_TOP")
      GameTooltip:SetText("Whisper")
      GameTooltip:AddLine("Click: send your whisper template.\nShift-click: write your own.", 1, 1, 1)
      GameTooltip:Show()
    end)
    row.whisper:SetScript("OnLeave", GameTooltip_Hide)
    row.dismiss:SetScript("OnEnter", function(b)
      GameTooltip:SetOwner(b, "ANCHOR_TOP")
      GameTooltip:SetText("Dismiss")
      GameTooltip:AddLine("Shift-click: ignore this person from now on.", 1, 1, 1)
      GameTooltip:Show()
    end)
    row.dismiss:SetScript("OnLeave", GameTooltip_Hide)
    self.rows[i] = row
  end

  self.empty = f:CreateFontString(nil, "OVERLAY", "GameFontDisable")
  self.empty:SetPoint("CENTER", 0, 0)
  self.empty:SetText("Nobody asking right now.")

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
  app.bus:on("LeadAdded", function() self:refresh() end)
  app.bus:on("LeadUpdated", function() self:refresh() end)
  app.bus:on("LeadsChanged", function() self:refresh() end)
  app.bus:on("KnowledgeChanged", function() self:refresh() end)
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
  local now = self.app.now()
  local leads = self.app.leads:open()
  local availability = self.app.db.settings.availability
  self.status:SetText(availability == "available" and (GREEN .. "AVAILABLE|r") or (GOLD .. availability:upper() .. "|r"))
  self.summary:SetText(#leads .. (#leads == 1 and " lead" or " leads"))
  for i, row in ipairs(self.rows) do
    local lead = leads[i]
    row.lead = lead
    if lead then
      local label = STATUS_LABEL[lead.status] or lead.status
      local repeats = lead.count > 1 and (GREY .. " ×" .. lead.count .. "|r") or ""
      row.name:SetText(Util.shortName(lead.sender) .. repeats .. GREY .. "  " .. (lead.channel or "") .. "|r")
      row.when:SetText((label ~= "" and (GOLD .. label .. "|r  ") or "") .. Util.ago(now - lead.lastSeen))
      local extras = {}
      if lead.materials == "customer" then table.insert(extras, "their mats") end
      if lead.materials == "enchanter" then table.insert(extras, "needs mats") end
      if lead.offerCopper then table.insert(extras, Util.money(lead.offerCopper)) end
      if lead.tip then table.insert(extras, "tip") end
      local tail = #extras > 0 and (GREY .. "  · " .. table.concat(extras, " · ") .. "|r") or ""
      row.what:SetText(self:describe(lead) .. tail)
      row.quote:SetText("“" .. lead.message .. "”")
      row:Show()
    else
      row:Hide()
    end
  end
  self.empty:SetShown(#leads == 0)
end
