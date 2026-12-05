-- Passive market intelligence: what people ask for, counted whether or not the player is selling.
-- Keeps three facts apart: demand (buyer asks), seller activity (adverts), and the hours chat was watched,
-- so demand can be read per watched hour. A person repeating the same ask is one demand episode.
local _, ns = ...

local MarketService = {}
MarketService.__index = MarketService
ns.MarketService = MarketService

local HOUR, DAY = 3600, 86400

function MarketService.new(market, settings)
  return setmetatable({ market = market, settings = settings }, MarketService)
end

local function bucket(map, key)
  local b = map[key]
  if not b then b = { demand = {}, unresolved = 0, adverts = 0, customers = {} } map[key] = b end
  return b
end

local function episodeKey(sender, obs)
  local ids = {}
  for _, r in ipairs(obs.requests) do table.insert(ids, r.recipeId or (r.stem .. ":" .. tostring(r.slot))) end
  table.sort(ids, function(a, b) return tostring(a) < tostring(b) end)
  return sender .. "|" .. table.concat(ids, ",")
end

--- Records one parsed message. Returns true when it started a new demand episode.
function MarketService:record(sender, channel, obs, now)
  local m = self.market
  if obs.kind == "none" or obs.kind == "mention" then return false end

  table.insert(m.observations, {
    t = now, sender = sender, channel = channel, kind = obs.kind, v = obs.parserVersion,
    ids = (function()
      local ids = {}
      for _, r in ipairs(obs.requests) do if r.recipeId then table.insert(ids, r.recipeId) end end
      return ids
    end)(),
  })

  local hour, day = bucket(m.hourly, math.floor(now / HOUR)), bucket(m.daily, math.floor(now / DAY))
  if obs.kind == "seller" then
    hour.adverts, day.adverts = hour.adverts + 1, day.adverts + 1
    -- Who advertised each enchant, kept in the hourly bucket (30 days, like demand). Daily buckets don't
    -- keep names: nothing reads them, and 180 days of them would bloat the saved data.
    hour.sellers = hour.sellers or {}
    for _, r in ipairs(obs.requests) do
      if r.recipeId then
        hour.sellers[r.recipeId] = hour.sellers[r.recipeId] or {}
        hour.sellers[r.recipeId][sender] = true
      end
    end
    return false
  end
  if obs.kind ~= "buyer" then return false end

  local key = episodeKey(sender, obs)
  local last = m.episodes[key]
  m.episodes[key] = now
  if last and now - last <= self.settings.dedupeWindow then return false end

  for _, b in ipairs({ hour, day }) do
    b.customers[sender] = true
    if obs.unresolved then b.unresolved = b.unresolved + 1 end
    for _, r in ipairs(obs.requests) do
      if r.recipeId then b.demand[r.recipeId] = (b.demand[r.recipeId] or 0) + 1 end
    end
  end
  return true
end

--- Chat is being watched (Trade joined, not in an instance) from `now`; stop() ends the stretch.
function MarketService:watching(now)
  if not self.market.watchingSince then self.market.watchingSince = now end
end

function MarketService:stop(now)
  local since = self.market.watchingSince
  if not since then return end
  self.market.watchingSince = nil
  -- Split the stretch across the hours it covers.
  local t = since
  while t < now do
    local hourEnd = (math.floor(t / HOUR) + 1) * HOUR
    local upto = math.min(hourEnd, now)
    local key = math.floor(t / HOUR)
    self.market.coverage[key] = (self.market.coverage[key] or 0) + (upto - t)
    t = upto
  end
end

--- Demand per recipe over the last `seconds`, with the watched hours it came from.
--- @return list of { recipeId=, episodes=, perHour= } sorted by episodes, and watched hours
function MarketService:demand(now, seconds)
  local from = math.floor((now - seconds) / HOUR)
  local totals, watched = {}, 0
  for key, b in pairs(self.market.hourly) do
    if key >= from then
      for id, n in pairs(b.demand) do totals[id] = (totals[id] or 0) + n end
    end
  end
  for key, s in pairs(self.market.coverage) do
    if key >= from then watched = watched + s end
  end
  if self.market.watchingSince then watched = watched + (now - math.max(self.market.watchingSince, from * HOUR)) end
  local hours = watched / HOUR
  local list = {}
  for id, n in pairs(totals) do
    table.insert(list, { recipeId = id, episodes = n, perHour = hours > 0 and n / hours or nil })
  end
  table.sort(list, function(a, b) return a.episodes > b.episodes or (a.episodes == b.episodes and a.recipeId < b.recipeId) end)
  return list, hours
end

--- How many different enchanters advertised each enchant over the last `seconds`: the competition.
--- Read from the hourly buckets, which keep 30 days, like demand.
function MarketService:competition(now, seconds)
  local from = math.floor((now - seconds) / HOUR)
  local sellers = {}
  local function add(id, name)
    sellers[id] = sellers[id] or {}
    sellers[id][name] = true
  end
  local olderHours = {} -- hours saved before buckets kept seller names: read those from observations
  for key, b in pairs(self.market.hourly) do
    if key >= from then
      if b.adverts > 0 and not b.sellers then olderHours[key] = true end
      for id, names in pairs(b.sellers or {}) do
        for name in pairs(names) do add(id, name) end
      end
    end
  end
  if next(olderHours) then
    for _, o in ipairs(self.market.observations) do
      if o.kind == "seller" and olderHours[math.floor(o.t / HOUR)] then
        for _, id in ipairs(o.ids) do add(id, o.sender) end
      end
    end
  end
  local counts = {}
  for id, set in pairs(sellers) do
    local n = 0
    for _ in pairs(set) do n = n + 1 end
    counts[id] = n
  end
  return counts
end

--- Everything the Market window shows for a period.
--- @param known set of recipe ids the character knows; @param index a RecipeIndex
--- @return { rows = { {recipeId, asked, perHour, sellers, known} sorted by asked, then sellers },
---   hours, customers, unresolved, adverts, askedKnown, askedUnknown }
--- askedKnown/askedUnknown count requests per enchant: "crusader + 9 stam" is two.
function MarketService:report(now, seconds, known, index)
  local demand, hours = self:demand(now, seconds)
  local competition = self:competition(now, seconds)
  local from = math.floor((now - seconds) / HOUR)
  local customers, unresolved, adverts = {}, 0, 0
  for key, b in pairs(self.market.hourly) do
    if key >= from then
      unresolved, adverts = unresolved + b.unresolved, adverts + b.adverts
      for name in pairs(b.customers) do customers[name] = true end
    end
  end
  local rows, seen = {}, {}
  local askedKnown, askedUnknown = 0, 0
  for _, d in ipairs(demand) do
    seen[d.recipeId] = true
    local isKnown = known[d.recipeId] == true
    if isKnown then askedKnown = askedKnown + d.episodes else askedUnknown = askedUnknown + d.episodes end
    table.insert(rows, { recipeId = d.recipeId, asked = d.episodes, perHour = d.perHour,
      sellers = competition[d.recipeId] or 0, known = isKnown })
  end
  -- Enchants others advertise that nobody asked for yet still show, at the bottom.
  for id, n in pairs(competition) do
    if not seen[id] and index:get(id) then
      table.insert(rows, { recipeId = id, asked = 0, sellers = n, known = known[id] == true })
    end
  end
  table.sort(rows, function(a, b)
    if a.asked ~= b.asked then return a.asked > b.asked end
    if a.sellers ~= b.sellers then return a.sellers < b.sellers end
    return a.recipeId < b.recipeId
  end)
  local nCustomers = 0
  for _ in pairs(customers) do nCustomers = nCustomers + 1 end
  return { rows = rows, hours = hours, customers = nCustomers, unresolved = unresolved, adverts = adverts,
    askedKnown = askedKnown, askedUnknown = askedUnknown }
end

--- Drops what is older than the retention settings, and caps the raw observation list.
function MarketService:prune(now)
  local m, s = self.market, self.settings
  local kept = {}
  for _, o in ipairs(m.observations) do
    if now - o.t <= s.keepObservations then table.insert(kept, o) end
  end
  while #kept > s.maxObservations do table.remove(kept, 1) end
  m.observations = kept
  for key in pairs(m.hourly) do if (key + 1) * HOUR < now - s.keepHourly then m.hourly[key] = nil end end
  for key in pairs(m.coverage) do if (key + 1) * HOUR < now - s.keepHourly then m.coverage[key] = nil end end
  for key in pairs(m.daily) do if (key + 1) * DAY < now - s.keepDaily then m.daily[key] = nil end end
  for key, t in pairs(m.episodes) do if now - t > s.dedupeWindow then m.episodes[key] = nil end end
end
