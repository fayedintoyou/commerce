-- The live window: people asking for enchants (Leads) and work agreed to (Orders), small enough to keep
-- open while enchanting. Drag the title to move it; /cm toggles it.
local _, ns = ...
local Util = ns.Util

local Live = {}
ns.Live = Live

local ROWS, ROW_HEIGHT, WIDTH = 6, 58, 340
local GOLD, GREY, GREEN, RED = "|cffd8b25b", "|cff9d9d9d", "|cff7fd27f", "|cffe06c6c"

local STATUS_LABEL = { new = "", contacted = "whispered", invited = "invited" }

function Live.shortEnchant(recipe)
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
      local mark = self.app:knows(id) and GREEN or RED
      local unsure = r.confidence ~= "high" and "?" or ""
      local times = (r.quantity or 1) > 1 and (" ×" .. r.quantity) or ""
      table.insert(parts, mark .. Live.shortEnchant(recipe) .. unsure .. times .. "|r")
    end
  end
  if #parts == 0 then
    local slot = lead.slots and lead.slots[1]
    return GREY .. (slot and ("wants a " .. slot .. " enchant") or "wants an enchanter") .. "|r"
  end
  return table.concat(parts, ", ")
end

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

-- Each row has four buttons; refresh says what they are for the row's lead or order.
local function setButton(b, label, tip, onClick)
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
  local market = button(f, 56)
  market:SetText("Market")
  market:SetPoint("LEFT", title, "RIGHT", 8, 0)
  market.tip = "What people ask for, and what to learn next."
  market:SetScript("OnClick", function() ns.Market:toggle() end)
  local customers = button(f, 76)
  customers:SetText("Customers")
  customers:SetPoint("LEFT", market, "RIGHT", 4, 0)
  customers:SetScript("OnClick", function() ns.Customers:toggle() end)

  self.tabs = {}
  for i, tab in ipairs({ { "leads", "Leads" }, { "orders", "Orders" }, { "advert", "Advert" } }) do
    local t = button(f, 64)
    t:SetPoint("TOPLEFT", 8 + (i - 1) * 67, -24)
    t:SetText(tab[2])
    t:SetScript("OnClick", function() self:setTab(tab[1]) end)
    self.tabs[tab[1]] = t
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

  self:buildAdvert(f)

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

-- The Advert tab: the profile, the message as it will be posted, and a Post button.
function Live:buildAdvert(f)
  local p = CreateFrame("Frame", nil, f)
  p:SetPoint("TOPLEFT", 8, -50)
  p:SetPoint("BOTTOMRIGHT", -8, 8)
  local prev = button(p, 24)
  prev:SetPoint("TOPLEFT", 0, 0)
  prev:SetText("<")
  prev:SetScript("OnClick", function() self.app:cycleAdvertProfile(-1) end)
  local nextButton = button(p, 24)
  nextButton:SetPoint("TOPRIGHT", 0, 0)
  nextButton:SetText(">")
  nextButton:SetScript("OnClick", function() self.app:cycleAdvertProfile(1) end)
  p.profile = p:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  p.profile:SetPoint("TOP", 0, -5)
  p.text = p:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  p.text:SetPoint("TOPLEFT", 2, -30)
  p.text:SetWidth(WIDTH - 24)
  p.text:SetJustifyH("LEFT")
  p.text:SetWordWrap(true)
  p.info = p:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
  p.info:SetPoint("BOTTOMLEFT", 2, 30)
  p.info:SetWidth(WIDTH - 24)
  p.info:SetJustifyH("LEFT")
  p.post = button(p, 120)
  p.post:SetPoint("BOTTOMLEFT", 0, 0)
  p.post:SetScript("OnClick", function() self.app:postAdvert() end)
  local link = button(p, 120)
  link:SetPoint("LEFT", p.post, "RIGHT", 4, 0)
  link:SetText("Link book")
  link.tip = "Puts a link to your enchanting book in the chat box (Enchanting must be open)."
  link:SetScript("OnClick", function() self.app:linkBook() end)
  self.advert = p
end

function Live:fillAdvert(now)
  local app, p = self.app, self.advert
  local profile = app.db.settings.adProfile or "demand"
  local message, ids, left, reason = app:advert()
  p.profile:SetText(profile .. GREY .. ": " .. ns.AdvertService.PROFILES[profile] .. "|r")
  p.text:SetText(message or (GREY .. (app.ADVERT_REASONS[reason] or "") .. "|r"))
  local channel = app.db.settings.adChannel or "Trade"
  p.post:SetText(#channel <= 8 and ("Post to " .. channel) or "Post")
  p.post.tip = "Posts the advert above to " .. channel .. ". Commerce never posts on its own."
  p.post:SetEnabled(message ~= nil)
  local last = app.db.settings.adPosted
  p.info:SetText(string.format("%d/%d characters · %d listed, %d left out%s", message and #message or 0,
    Util.MAX_MESSAGE, #ids, #left, last and (" · posted " .. Util.ago(now - last)) or ""))
end

function Live:init(app)
  self.app = app
  self.tab = "leads"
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

function Live:fillLead(row, lead, now)
  local app = self.app
  local label = STATUS_LABEL[lead.status] or lead.status
  local repeats = lead.count > 1 and (GREY .. " ×" .. lead.count .. "|r") or ""
  local customer = app.marketData.customers[lead.sender]
  local done = customer and customer.completed or 0
  local regular = done > 0 and (GOLD .. "  regular, " .. done .. (done == 1 and " order" or " orders") .. "|r") or ""
  row.name:SetText(Util.shortName(lead.sender) .. repeats .. regular .. GREY .. "  " .. (lead.channel or "") .. "|r")
  row.when:SetText((label ~= "" and (GOLD .. label .. "|r  ") or "") .. Util.ago(now - lead.lastSeen))
  local extras = {}
  if lead.materials == "customer" then table.insert(extras, "their mats") end
  if lead.materials == "enchanter" then table.insert(extras, "needs mats") end
  if lead.offerCopper then table.insert(extras, Util.money(lead.offerCopper)) end
  if lead.tip then table.insert(extras, "tip") end
  local tail = #extras > 0 and (GREY .. "  · " .. table.concat(extras, " · ") .. "|r") or ""
  row.what:SetText(self:describe(lead) .. tail)
  row.quote:SetText("“" .. lead.message .. "”")
  local b = row.buttons
  setButton(b[1], "Invite", nil, function() app:invite(lead) end)
  setButton(b[2], "Whisper", "Click: send your whisper template.\nShift-click: write your own.", function()
    if IsShiftKeyDown() then app:startWhisper(lead) else app:whisper(lead) end
  end)
  setButton(b[3], "Order", "Start an order for what they asked for.", function() app:orderFromLead(lead) end)
  setButton(b[4], "Dismiss", "Shift-click: ignore this person from now on.", function()
    if IsShiftKeyDown() then app:ignore(lead) else app:dismiss(lead) end
  end)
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

function Live:refresh()
  if not self.frame or not self.frame:IsShown() then return end
  self.sinceRefresh = 0
  local app = self.app
  local now = app.now()
  local leads, orders = app.leads:open(), app.orders:open()
  local availability = app.db.settings.availability
  self.status:SetText(availability == "available" and (GREEN .. "AVAILABLE|r") or (GOLD .. availability:upper() .. "|r"))
  self.summary:SetText("session " .. Util.money(app.orders:earnedSince(app.sessionStart)))
  self.tabs.leads:SetText("Leads " .. #leads)
  self.tabs.orders:SetText("Orders " .. #orders)
  for name, tab in pairs(self.tabs) do tab:SetEnabled(self.tab ~= name) end
  self.advert:SetShown(self.tab == "advert")
  if self.tab == "advert" then
    for _, row in ipairs(self.rows) do row:Hide() end
    self.empty:Hide()
    return self:fillAdvert(now)
  end
  local list = self.tab == "orders" and orders or leads
  for i, row in ipairs(self.rows) do
    local item = list[i]
    if item then
      if self.tab == "orders" then self:fillOrder(row, item, now) else self:fillLead(row, item, now) end
      row:Show()
    else
      row:Hide()
    end
  end
  self.empty:SetText(self.tab == "orders" and "No open orders." or "Nobody asking right now.")
  self.empty:SetShown(#list == 0)
end
