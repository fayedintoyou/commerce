-- Starts Commerce: loads the saved data, wires the services to the game, and adds the /cm command.
local ADDON, ns = ...
local WoW, Util = ns.WoW, ns.Util

local app = { bus = ns.EventBus.new(), now = WoW.now }
ns.app = app

local DEFAULT_WHISPER = "Hi! I can do %s. Want an invite?"

function app:knows(id)
  return self.character.known[id] == true
end

--- What the enchanter's own materials for an enchant cost, in copper, or nil when unknown (0.5's prices).
function app:materialsCost(recipeId)
  return self.crafts and ns.Crafting.enchantCost(self, recipeId) or nil
end

function app:requestText(lead)
  local names = {}
  for _, r in ipairs(lead.requests) do
    local recipe = r.recipeId and self.enchanting.index:get(r.recipeId)
    if recipe and self:knows(recipe.id) then
      local fee = self.orders:feeFor(recipe.id)
      local many = (r.quantity or 1) > 1
      local name = recipe.name:gsub("^Enchant ", "")
      local price = fee and (" (" .. Util.money(fee) .. (many and " each" or "") .. ")") or ""
      table.insert(names, name .. (many and (" x" .. r.quantity) or "") .. price)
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

-- Adverts ------------------------------------------------------------------------------------------

local AD_DAYS = 7

-- Building an advert reads a week of observations, so it's kept for a minute unless its inputs change.
local ADVERT_FRESH = 60

local function advertKey(self)
  local s = self.db.settings
  local parts = { s.adProfile or "demand", s.adOpening or "", s.adClosing or "" }
  for _, id in ipairs(Util.sortedKeys(s.pinned or {})) do table.insert(parts, tostring(id)) end
  for _, id in ipairs(Util.sortedKeys(self.character.known)) do table.insert(parts, tostring(id)) end
  return table.concat(parts, "|")
end

function app:advert()
  local now = self.now()
  local key = advertKey(self)
  local cache = self.advertCache
  if cache and cache.key == key and now - cache.at < ADVERT_FRESH then
    return cache.message, cache.ids, cache.left, cache.reason
  end
  local message, ids, left, reason = self:buildAdvert(now)
  self.advertCache = { key = key, at = now, message = message, ids = ids, left = left, reason = reason }
  return message, ids, left, reason
end

local ADVERT_REASONS = {
  ["none known"] = "No known enchants to advertise yet. Open your Enchanting window once.",
  ["no room"] = "Your opening and closing leave no room for enchants. Shorten them with /cm ad opening|closing.",
}
app.ADVERT_REASONS = ADVERT_REASONS

function app:buildAdvert(now)
  local demand = {}
  for _, d in ipairs((self.market:demand(now, AD_DAYS * 86400))) do demand[d.recipeId] = d.episodes end
  local stats = { demand = demand, competition = self.market:competition(now, AD_DAYS * 86400) }
  return self.adverts:build(self.db.settings.adProfile or "demand", self.character.known, stats)
end

function app:cycleAdvertProfile(step)
  local order = ns.AdvertService.ORDER
  local current = self.db.settings.adProfile or "demand"
  for i, name in ipairs(order) do
    if name == current then
      self.db.settings.adProfile = order[(i - 1 + step) % #order + 1]
      break
    end
  end
  ns.Live:refresh()
end

--- Posts the advert. Only from a click or a typed command.
function app:postAdvert()
  local message, _, _, reason = self:advert()
  if not message then return WoW.print(ADVERT_REASONS[reason] or "Nothing to advertise.") end
  local channelName = self.db.settings.adChannel or "Trade"
  local id = WoW.findChannel(channelName)
  if not id then return WoW.print("You're not in a channel called " .. channelName .. ". /cm ad channel <name> to pick one.") end
  WoW.postToChannel(message, id)
  self.db.settings.adPosted = self.now()
  ns.Live:refresh()
end

--- A customer by name, with or without the realm, any case.
function app:findCustomer(name)
  local want = name:lower()
  for full, customer in pairs(self.marketData.customers) do
    if full:lower() == want or Util.shortName(full):lower() == want then return customer end
  end
end

--- Finds an enchant from words like "crusader" or "9 stam bracer": the best match this character knows,
--- else the best match.
function app:findEnchant(text)
  local obs = self.enchanting.parser:parse("LF " .. text)
  local r = obs.requests[1]
  if not r then return nil end
  for _, id in ipairs(r.candidates) do
    if self:knows(id) then return self.enchanting.index:get(id) end
  end
  return self.enchanting.index:get(r.recipeId or r.candidates[1])
end

function app:linkBook()
  local link = WoW.professionLink()
  if link then WoW.insertIntoChat(link) else WoW.print("Open your Enchanting window first.") end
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
  if obs.kind == "buyer" or obs.kind == "seller" then self.bus:emit("MarketChanged") end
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
  self.orders = ns.OrderService.new(self.marketData, self.enchanting.index, self.bus, self.db.settings,
    function(recipeId) return self:materialsCost(recipeId) end)
  self.trade = ns.TradeService.new(self.bus, function(id)
    local recipe = self.enchanting.index:get(id)
    return recipe ~= nil and recipe.slot ~= nil
  end)
  self.sessionStart = self.now()
  self.adverts = ns.AdvertService.new(self.enchanting.index, self.db.settings)
  self.bus:on("TradeCompleted", function(trade) self.orders:applyTrade(trade, self.now()) end)
  self.bus:on("TradeRecorded", function(tx, order) self:onTradeRecorded(tx, order) end)
  ns.Live:init(self)
  ns.TradeBar:init(self)
  ns.Market:init(self)
  ns.Customers:init(self)
  ns.Crafting.start(self)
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
    if tonumber(rest) then
      demandReport(tonumber(rest))
    elseif rest == "" then
      ns.Market:toggle()
    else
      WoW.print("/cm market opens the window; /cm market <days> prints a summary.")
    end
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
  elseif word == "ad" or word == "advert" then
    local sub, value = rest:match("^(%S*)%s*(.-)$")
    sub = (sub or ""):lower()
    if ns.AdvertService.PROFILES[sub] then
      app.db.settings.adProfile = sub
      WoW.print("Advert (" .. sub .. "): " .. (app:advert() or "nothing to list"))
    elseif sub == "post" then
      app:postAdvert()
    elseif sub == "opening" or sub == "closing" then
      app.db.settings[sub == "opening" and "adOpening" or "adClosing"] = value ~= "" and value or nil
      WoW.print("Advert " .. sub .. (value ~= "" and " saved." or " back to the default."))
    elseif sub == "channel" then
      app.db.settings.adChannel = value ~= "" and value or nil
      WoW.print("Adverts go to " .. (app.db.settings.adChannel or "Trade") .. ".")
    elseif sub ~= "" then
      WoW.print("/cm ad demand | rare | best | pinned | post | opening <text> | closing <text> | channel <name>")
    else
      ns.Live:show()
      ns.Live:setTab("advert")
    end
  elseif word == "pin" then
    local recipe = app:findEnchant(rest)
    if not recipe then return WoW.print("No enchant matches \"" .. rest .. "\".") end
    app.db.settings.pinned = app.db.settings.pinned or {}
    local pinned = not app.db.settings.pinned[recipe.id]
    app.db.settings.pinned[recipe.id] = pinned or nil
    WoW.print(recipe.name .. (pinned and " is pinned: it's always in your advert." or " is no longer pinned."))
    ns.Live:refresh()
  elseif word == "link" then
    local recipe = app:findEnchant(rest)
    if not recipe then return WoW.print("No enchant matches \"" .. rest .. "\".") end
    local link = WoW.recipeLink(recipe.id)
    if link then WoW.insertIntoChat(link) else WoW.print("No link for " .. recipe.name .. ".") end
  elseif word == "book" then
    app:linkBook()
  elseif word == "fee" then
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
    local recipe = what and what ~= "" and app:findEnchant(what)
    if not recipe or not (copper or off) then
      return WoW.print("/cm fee <enchant> <amount, like 5g or 1g 50s> — or off")
    end
    app.db.settings.fees = app.db.settings.fees or {}
    app.db.settings.fees[recipe.id] = (not off) and copper or nil
    WoW.print(recipe.name .. ": " .. (off and "no fee" or Util.money(copper)) .. ". Orders already made keep their quote.")
  elseif word == "fees" then
    local fees = app.db.settings.fees or {}
    local ids = Util.sortedKeys(fees)
    if #ids == 0 then WoW.print("No fees set. /cm fee crusader 5g sets one.") end
    for _, id in ipairs(ids) do
      local recipe = app.enchanting.index:get(id)
      WoW.print("  " .. (recipe and recipe.name or id) .. ": " .. Util.money(fees[id]))
    end
  elseif word == "customers" then
    ns.Customers:toggle()
  elseif word == "note" then
    local name, text = rest:match("^(%S+)%s*(.-)$")
    local customer = name and app:findCustomer(name)
    if not customer then return WoW.print("No customer called " .. (name or "?") .. ".") end
    customer.note = text ~= "" and text or nil
    app.bus:emit("CustomersChanged")
    WoW.print(Util.shortName(customer.name) .. (customer.note and (": " .. customer.note) or ": note cleared."))
  elseif ns.Crafting.commands[word] then
    ns.Crafting.commands[word](app, rest)
  elseif word == "orders" then
    ns.Live:show()
    ns.Live:setTab("orders")
  elseif word == "test" then
    app:onChat("CHAT_MSG_CHANNEL", rest ~= "" and rest or "LF ench crusader my mats", "Testbuyer", nil, nil, nil, nil, nil, nil, "Trade")
  else
    WoW.print("/cm — show or hide the live feed")
    WoW.print("/cm available | busy | away | guild | manual — who to alert for")
    WoW.print("/cm market — the Market window; /cm market <days> — a summary in chat")
    WoW.print("/cm sync — read your enchanting recipes")
    WoW.print("/cm whisper <text> — your whisper template")
    WoW.print("/cm known — only show requests you can do")
    WoW.print("/cm sound — sound on or off")
    WoW.print("/cm orders — open orders; /cm ledger — what you've earned")
    WoW.print("/cm ad [demand | rare | best | pinned | post] — your advert; /cm ad opening|closing|channel <text>")
    WoW.print("/cm pin <enchant> — always include it in adverts")
    WoW.print("/cm fee <enchant> <amount> — your fee; /cm fees lists them")
    WoW.print("/cm customers — your customers; /cm note <name> <text> — a note on one")
    WoW.print("/cm link <enchant> — link it in chat; /cm book — link your enchanting book")
    WoW.print("/cm mats <text> — the materials whisper (%s becomes the list)")
    WoW.print("/cm thanks on | off | <text> — a thank-you whisper when someone pays")
    WoW.print("/cm autoinvite — invite people with an open request who whisper \"inv\"")
    for _, line in ipairs(ns.Crafting.HELP) do WoW.print(line) end
    WoW.print("/cm test [message] — try a chat line")
  end
end

SLASH_COMMERCE1, SLASH_COMMERCE2 = "/commerce", "/cm"
SlashCmdList.COMMERCE = command

-- Game events
local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(_, event, ...)
  if app.prices and ns.Crafting.EVENTS[event] then ns.Crafting.onEvent(app, event, ...) end
  if event == "ADDON_LOADED" then
    if ... ~= ADDON then return end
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
    for e in pairs(ns.Crafting.EVENTS) do frame:RegisterEvent(e) end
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
