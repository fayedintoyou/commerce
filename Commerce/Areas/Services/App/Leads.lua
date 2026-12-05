-- Services wiring: chat becomes leads. Reads chat lines into leads and market observations, keeps what
-- this character can enchant, and holds what the feed's buttons do (whisper, invite, dismiss, ignore).
-- Reaches the game only through the adapter (ns.WoW).
local _, ns = ...
local WoW, Util, app = ns.WoW, ns.Util, ns.app
local area = ns.Modules:area("services")

local DEFAULT_WHISPER = "Hi! I can do %s. Want an invite?"

function app:knows(id)
  return self.character.known[id] == true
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

function app:ignore(lead)
  if lead then
    self.leads:ignore(lead.sender)
    WoW.print(Util.shortName(lead.sender) .. " is ignored. /cm unignore " .. lead.sender .. " to undo.")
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

area:start(function(self)
  self.leads = ns.LeadService.new(self.marketData, self.db.settings, self.db.ignored,
    function(id) return self:knows(id) end, self.bus)
  ns.Live:init(self)
end)

area:ready(function(self)
  self:syncKnowledge()
  self.leads:tidy(self.now())
  C_Timer.NewTicker(30, function()
    local t = self.now()
    self.marketData.lastTick = t
    self.leads:tidy(t)
  end)
  if self.db.settings.liveShown then ns.Live:show() end
end)

local chatEvents = {}
for event in pairs(WoW.CHAT_EVENTS) do table.insert(chatEvents, event) end
area:on(chatEvents, function(self, event, ...) self:onChat(event, ...) end)

area:on({ "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "NEW_RECIPE_LEARNED" }, function(self)
  self:syncKnowledge()
end)

area:window({ id = "live", toggle = function() ns.Live:toggle() end,
  minimap = "RightButton", minimapTip = "Right-click: the live feed" })

area:command({ "", "live" }, function() ns.Live:toggle() end)

area:command({ "available", "busy", "away", "guild", "manual" }, function(self, _, word)
  self.db.settings.availability = word
  self.bus:emit("LeadsChanged")
  WoW.print("You are " .. word .. ".")
end)

area:command("sync", function(self)
  self:syncKnowledge()
  local n = 0
  for _ in pairs(self.character.known) do n = n + 1 end
  WoW.print(n .. " enchanting recipes known." .. (self.character.synced and "" or " Open your Enchanting window to read them exactly."))
end)

area:command("whisper", function(self, rest)
  if rest == "" then
    WoW.print("Whisper template: " .. (self.db.settings.whisperTemplate or DEFAULT_WHISPER))
    WoW.print("Set it with /cm whisper <text>; %s becomes the enchants they asked for.")
  else
    self.db.settings.whisperTemplate = rest
    WoW.print("Whisper template saved.")
  end
end)

area:command("unignore", function(self, rest)
  self.db.ignored[rest] = nil
  WoW.print(rest .. " is no longer ignored.")
end)

area:command("sound", function(self)
  self.db.settings.sound = not self.db.settings.sound
  WoW.print("Sound " .. (self.db.settings.sound and "on" or "off") .. ".")
end)

area:command("known", function(self)
  self.db.settings.onlyKnown = not self.db.settings.onlyKnown
  WoW.print(self.db.settings.onlyKnown and "Showing only requests you can do." or "Showing every request.")
end)

area:command("autoinvite", function(self)
  self.db.settings.autoInvite = not self.db.settings.autoInvite
  WoW.print("Inviting people with an open request who whisper \"inv\": " .. (self.db.settings.autoInvite and "on" or "off") .. ".")
end)

area:command("test", function(self, rest)
  self:onChat("CHAT_MSG_CHANNEL", rest ~= "" and rest or "LF ench crusader my mats", "Testbuyer", nil, nil, nil, nil, nil, nil, "Trade")
end)
