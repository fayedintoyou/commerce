-- Starts Commerce: loads the saved data, wires the services to the game, and adds the /cm command.
local ADDON, ns = ...
local WoW, Util = ns.WoW, ns.Util

local app = { bus = ns.EventBus.new(), now = WoW.now }
ns.app = app

local DEFAULT_WHISPER = "Hi! I can do %s. Want an invite?"

function app:knows(id)
  return self.character.known[id] == true
end

function app:requestText(lead)
  local names = {}
  for _, r in ipairs(lead.requests) do
    local recipe = r.recipeId and self.enchanting.index:get(r.recipeId)
    if recipe and self:knows(recipe.id) then
      table.insert(names, (recipe.name:gsub("^Enchant ", "")))
    end
  end
  return #names > 0 and table.concat(names, ", ") or "your enchant"
end

function app:whisper(lead)
  if not lead then return end
  local template = self.db.settings.whisperTemplate or DEFAULT_WHISPER
  local enchants = self:requestText(lead):gsub("%%", "%%%%")
  WoW.whisper(lead.sender, Util.fit((template:gsub("%%s", enchants))))
  self.leads:setStatus(lead.id, "contacted", self.now())
end

function app:startWhisper(lead)
  if lead then WoW.startWhisper(lead.sender) end
end

function app:invite(lead)
  if not lead then return end
  WoW.invite(lead.sender)
  self.leads:setStatus(lead.id, "invited", self.now())
end

function app:dismiss(lead)
  if lead then self.leads:setStatus(lead.id, "dismissed", self.now()) end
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

local INVITE_WORDS = { inv = true, invite = true, ["inv pls"] = true, ["inv plz"] = true, ["inv please"] = true,
  ["invite pls"] = true, ["invite please"] = true, ["inv me"] = true, ["invite me"] = true }

--- An opt-in shortcut: someone with an open request or order whispers "inv".
function app:maybeAutoInvite(text, sender)
  if not self.db.settings.autoInvite then return false end
  local said = text:lower():gsub("[%p]", ""):gsub("^%s+", ""):gsub("%s+$", "")
  if not INVITE_WORDS[said] then return false end
  local lead = self.leads:findOpen(sender, self.now())
  local asking = lead and ns.LeadService.OPEN[lead.status]
  if not asking and not self.orders:openFor(sender) then return false end
  WoW.invite(sender)
  if asking then self.leads:setStatus(lead.id, "invited", self.now()) end
  return true
end

function app:ignore(lead)
  if lead then
    self.leads:ignore(lead.sender)
    WoW.print(Util.shortName(lead.sender) .. " is ignored. /cm unignore " .. lead.sender .. " to undo.")
  end
end

-- Which requests to raise an alert for, by availability.
local function shouldAlert(settings, chatEvent)
  local a = settings.availability
  if a == "available" then return true end
  if a == "guild" then return chatEvent == "CHAT_MSG_GUILD" or chatEvent == "CHAT_MSG_WHISPER" end
  return false
end

function app:onChat(event, text, sender, _, _, _, _, _, _, channelName)
  if WoW.isSecret(text) or WoW.isSecret(sender) then return end
  if not text or not sender or Util.shortName(sender) == WoW.playerName() then return end
  sender = WoW.fullName(sender)
  local settings = self.db.settings
  if settings.availability == "away" then return end
  if event == "CHAT_MSG_WHISPER" and self:maybeAutoInvite(text, sender) then return end
  local obs = self.enchanting.parser:parse(text)
  if obs.kind == "none" then return end
  local now = self.now()
  local channel = WoW.CHAT_EVENTS[event]
  if channel == "channel" then channel = (channelName and channelName ~= "" and channelName) or "Channel" end
  self.market:record(sender, channel, obs, now)
  local lead, isNew = self.leads:observe(sender, channel, text, obs, now)
  if lead and isNew and shouldAlert(settings, event) then
    if settings.sound then WoW.alert() end
    if not ns.Live:isShown() and settings.alertWhileClosed then
      WoW.print(Util.shortName(sender) .. ": " .. ns.Live:describe(lead) .. "  (/cm to open)")
    end
  end
end

function app:syncKnowledge()
  local ids = {}
  for _, r in ipairs(self.enchanting.catalog.recipes) do table.insert(ids, r.id) end
  local known = WoW.readKnownRecipes(ids)
  if known then
    self.character.known, self.character.synced = known, self.now()
    self.bus:emit("KnowledgeChanged")
  elseif not self.character.synced then
    local guess = WoW.guessKnownRecipes(ids)
    if guess then
      self.character.known = guess
      self.bus:emit("KnowledgeChanged")
    end
  end
end

function app:updateWatching()
  local now = self.now()
  if WoW.inInstance() then self.market:stop(now) else self.market:watching(now) end
end

function app:start()
  self.db = ns.Database.load(CommerceDB)
  CommerceDB = self.db
  self.enchanting = ns.Registry.get("enchanting")
  self.marketData = ns.Database.market(self.db, WoW.marketKey())
  self.character = ns.Database.character(self.db, WoW.characterKey())
  self.market = ns.MarketService.new(self.marketData, self.db.settings)
  self.leads = ns.LeadService.new(self.marketData, self.db.settings, self.db.ignored,
    function(id) return self:knows(id) end, self.bus)
  -- A stretch left open by a crash or /reload ends where it was last seen.
  if self.marketData.watchingSince then self.market:stop(self.marketData.lastTick or self.marketData.watchingSince) end
  self.orders = ns.OrderService.new(self.marketData, self.enchanting.index, self.bus)
  self.trade = ns.TradeService.new(self.bus, function(id)
    local recipe = self.enchanting.index:get(id)
    return recipe ~= nil and recipe.slot ~= nil
  end)
  self.sessionStart = self.now()
  self.bus:on("TradeCompleted", function(trade) self.orders:applyTrade(trade, self.now()) end)
  self.bus:on("TradeRecorded", function(tx, order) self:onTradeRecorded(tx, order) end)
  ns.Live:init(self)
  ns.TradeBar:init(self)
  self:syncKnowledge()
  self:updateWatching()
  local now = self.now()
  self.leads:tidy(now)
  self.market:prune(now)
  C_Timer.NewTicker(30, function()
    local t = self.now()
    self.marketData.lastTick = t
    self.leads:tidy(t)
  end)
  if self.db.settings.liveShown then ns.Live:show() end
end

-- /cm commands
local function demandReport(days)
  local list, hours = app.market:demand(app.now(), days * 86400)
  WoW.print(string.format("Most asked for, last %d days (%.1f hours of chat watched):", days, hours))
  if #list == 0 then WoW.print("  nothing yet") end
  for i = 1, math.min(10, #list) do
    local d = list[i]
    local recipe = app.enchanting.index:get(d.recipeId)
    local known = app:knows(d.recipeId) and "" or " |cffe06c6c(not known)|r"
    local rate = d.perHour and string.format(", %.2f/hour", d.perHour) or ""
    WoW.print(string.format("  %d× %s%s%s", d.episodes, recipe and recipe.name or d.recipeId, rate, known))
  end
end

local AVAILABILITY = { available = true, busy = true, away = true, guild = true, manual = true }

local function command(input)
  local word, rest = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
  word = word:lower()
  if word == "" or word == "live" then
    ns.Live:toggle()
  elseif AVAILABILITY[word] then
    app.db.settings.availability = word
    app.bus:emit("LeadsChanged")
    WoW.print("You are " .. word .. ".")
  elseif word == "market" then
    demandReport(tonumber(rest) or 7)
  elseif word == "sync" then
    app:syncKnowledge()
    local n = 0
    for _ in pairs(app.character.known) do n = n + 1 end
    WoW.print(n .. " enchanting recipes known." .. (app.character.synced and "" or " Open your Enchanting window to read them exactly."))
  elseif word == "whisper" then
    if rest == "" then
      WoW.print("Whisper template: " .. (app.db.settings.whisperTemplate or DEFAULT_WHISPER))
      WoW.print("Set it with /cm whisper <text>; %s becomes the enchants they asked for.")
    else
      app.db.settings.whisperTemplate = rest
      WoW.print("Whisper template saved.")
    end
  elseif word == "unignore" then
    app.db.ignored[rest] = nil
    WoW.print(rest .. " is no longer ignored.")
  elseif word == "sound" then
    app.db.settings.sound = not app.db.settings.sound
    WoW.print("Sound " .. (app.db.settings.sound and "on" or "off") .. ".")
  elseif word == "known" then
    app.db.settings.onlyKnown = not app.db.settings.onlyKnown
    WoW.print(app.db.settings.onlyKnown and "Showing only requests you can do." or "Showing every request.")
  elseif word == "ledger" then
    local now = app.now()
    WoW.print("Earned this session: " .. Util.money(app.orders:earnedSince(app.sessionStart)))
    WoW.print("Last 24 hours: " .. Util.money(app.orders:earnedSince(now - 86400))
      .. ", last 7 days: " .. Util.money(app.orders:earnedSince(now - 7 * 86400)))
    local txs = app.marketData.transactions
    for i = #txs, math.max(1, #txs - 4), -1 do
      local tx = txs[i]
      WoW.print(string.format("  %s  %s  %s", date and date("%b %d %H:%M", tx.t) or tx.t,
        Util.shortName(tx.customer), Util.money(tx.receivedCopper - tx.givenCopper)))
    end
  elseif word == "mats" then
    if rest == "" then
      WoW.print("Materials whisper: " .. (app.db.settings.materialsTemplate or DEFAULT_MATERIALS))
    else
      app.db.settings.materialsTemplate = rest
      WoW.print("Materials whisper saved.")
    end
  elseif word == "thanks" then
    if rest == "on" or rest == "off" then
      app.db.settings.thankOnPayment = rest == "on"
      WoW.print("Thank-you whisper on payment " .. rest .. ".")
    elseif rest ~= "" then
      app.db.settings.thanksTemplate = rest
      WoW.print("Thank-you whisper saved.")
    else
      WoW.print("Thank-you whisper (" .. (app.db.settings.thankOnPayment and "on" or "off") .. "): "
        .. (app.db.settings.thanksTemplate or DEFAULT_THANKS))
    end
  elseif word == "autoinvite" then
    app.db.settings.autoInvite = not app.db.settings.autoInvite
    WoW.print("Inviting people with an open request who whisper \"inv\": " .. (app.db.settings.autoInvite and "on" or "off") .. ".")
  elseif word == "orders" then
    ns.Live:show()
    ns.Live:setTab("orders")
  elseif word == "test" then
    app:onChat("CHAT_MSG_CHANNEL", rest ~= "" and rest or "LF ench crusader my mats", "Testbuyer", nil, nil, nil, nil, nil, nil, "Trade")
  else
    WoW.print("/cm — show or hide the live feed")
    WoW.print("/cm available | busy | away | guild | manual — who to alert for")
    WoW.print("/cm market [days] — what people ask for most")
    WoW.print("/cm sync — read your enchanting recipes")
    WoW.print("/cm whisper <text> — your whisper template")
    WoW.print("/cm known — only show requests you can do")
    WoW.print("/cm sound — sound on or off")
    WoW.print("/cm orders — open orders; /cm ledger — what you've earned")
    WoW.print("/cm mats <text> — the materials whisper (%s becomes the list)")
    WoW.print("/cm thanks on | off | <text> — a thank-you whisper when someone pays")
    WoW.print("/cm autoinvite — invite people with an open request who whisper \"inv\"")
    WoW.print("/cm test [message] — try a chat line")
  end
end

SLASH_COMMERCE1, SLASH_COMMERCE2 = "/commerce", "/cm"
SlashCmdList.COMMERCE = command

-- Game events
local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(_, event, ...)
  if event == "ADDON_LOADED" then
    if ... ~= ADDON then return end
    frame:UnregisterEvent("ADDON_LOADED")
    frame:RegisterEvent("PLAYER_LOGIN")
  elseif event == "PLAYER_LOGIN" then
    app:start()
    for chatEvent in pairs(WoW.CHAT_EVENTS) do frame:RegisterEvent(chatEvent) end
    for _, e in ipairs({ "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "NEW_RECIPE_LEARNED",
      "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_LOGOUT",
      "TRADE_SHOW", "TRADE_CLOSED", "TRADE_ACCEPT_UPDATE", "TRADE_MONEY_CHANGED", "TRADE_TARGET_ITEM_CHANGED",
      "TRADE_PLAYER_ITEM_CHANGED", "TRADE_UPDATE", "UI_INFO_MESSAGE", "UNIT_SPELLCAST_SUCCEEDED" }) do
      frame:RegisterEvent(e)
    end
  elseif WoW.CHAT_EVENTS[event] then
    app:onChat(event, ...)
  elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_LIST_UPDATE" or event == "NEW_RECIPE_LEARNED" then
    app:syncKnowledge()
  elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
    app:updateWatching()
  elseif event == "TRADE_SHOW" then
    local partner = WoW.tradePartner()
    if partner then
      app.trade:open(partner, app.now())
      if app.db.settings.orderFromTrade and not app.orders:openFor(partner) then
        local lead = app.leads:findOpen(partner, app.now())
        if lead and ns.LeadService.OPEN[lead.status] then app:orderFromLead(lead) end
      end
      app.trade:update(WoW.tradeSnapshot())
    end
  elseif event == "TRADE_ACCEPT_UPDATE" then
    local mine, theirs = ...
    app.trade:accept(mine, theirs, WoW.tradeSnapshot())
  elseif event == "TRADE_MONEY_CHANGED" or event == "TRADE_TARGET_ITEM_CHANGED"
    or event == "TRADE_PLAYER_ITEM_CHANGED" or event == "TRADE_UPDATE" then
    app.trade:update(WoW.tradeSnapshot())
  elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
    local unit, _, spellId = ...
    if unit == "player" then app.trade:spellCast(spellId) end
  elseif event == "UI_INFO_MESSAGE" then
    local _, message = ...
    if WoW.isTradeComplete(message) then app.trade:completed(app.now()) end
  elseif event == "TRADE_CLOSED" then
    app.trade:closed(app.now())
  elseif event == "PLAYER_LOGOUT" then
    app.market:stop(app.now())
  end
end)
