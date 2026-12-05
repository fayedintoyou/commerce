-- Services wiring: adverts and links. Builds the advert from what this character knows and what the
-- market asked for, posts it on a click or a typed command, and links enchants or the whole book.
-- Reaches the game only through the adapter (ns.WoW).
local _, ns = ...
local WoW, Util, app = ns.WoW, ns.Util, ns.app
local area = ns.Modules:area("services")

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

function app:linkBook()
  local link = WoW.professionLink()
  if link then WoW.insertIntoChat(link) else WoW.print("Open your Enchanting window first.") end
end

area:start(function(self)
  self.adverts = ns.AdvertService.new(self.enchanting.index, self.db.settings)
end)

area:command({ "ad", "advert" }, function(self, rest)
  local sub, value = rest:match("^(%S*)%s*(.-)$")
  sub = (sub or ""):lower()
  if ns.AdvertService.PROFILES[sub] then
    self.db.settings.adProfile = sub
    WoW.print("Advert (" .. sub .. "): " .. (self:advert() or "nothing to list"))
  elseif sub == "post" then
    self:postAdvert()
  elseif sub == "opening" or sub == "closing" then
    self.db.settings[sub == "opening" and "adOpening" or "adClosing"] = value ~= "" and value or nil
    WoW.print("Advert " .. sub .. (value ~= "" and " saved." or " back to the default."))
  elseif sub == "channel" then
    self.db.settings.adChannel = value ~= "" and value or nil
    WoW.print("Adverts go to " .. (self.db.settings.adChannel or "Trade") .. ".")
  elseif sub ~= "" then
    WoW.print("/cm ad demand | rare | best | pinned | post | opening <text> | closing <text> | channel <name>")
  else
    ns.Live:show()
    ns.Live:setTab("advert")
  end
end)

area:command("pin", function(self, rest)
  local recipe = self:findEnchant(rest)
  if not recipe then return WoW.print("No enchant matches \"" .. rest .. "\".") end
  self.db.settings.pinned = self.db.settings.pinned or {}
  local pinned = not self.db.settings.pinned[recipe.id]
  self.db.settings.pinned[recipe.id] = pinned or nil
  WoW.print(recipe.name .. (pinned and " is pinned: it's always in your advert." or " is no longer pinned."))
  ns.Live:refresh()
end)

area:command("link", function(self, rest)
  local recipe = self:findEnchant(rest)
  if not recipe then return WoW.print("No enchant matches \"" .. rest .. "\".") end
  local link = WoW.recipeLink(recipe.id)
  if link then WoW.insertIntoChat(link) else WoW.print("No link for " .. recipe.name .. ".") end
end)

area:command("book", function(self)
  self:linkBook()
end)
