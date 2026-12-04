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
  WoW.whisper(lead.sender, (template:gsub("%%s", enchants)))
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
  local settings = self.db.settings
  if settings.availability == "away" then return end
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
  ns.Live:init(self)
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
      "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "PLAYER_LOGOUT" }) do
      frame:RegisterEvent(e)
    end
  elseif WoW.CHAT_EVENTS[event] then
    app:onChat(event, ...)
  elseif event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_LIST_UPDATE" or event == "NEW_RECIPE_LEARNED" then
    app:syncKnowledge()
  elseif event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
    app:updateWatching()
  elseif event == "PLAYER_LOGOUT" then
    app.market:stop(app.now())
  end
end)
