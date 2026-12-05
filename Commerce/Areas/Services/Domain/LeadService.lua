-- Leads: people in chat who want an enchant, one per person. A repeat of the same ask refreshes the lead
-- rather than adding one. Leads are what the live feed shows; contacting someone is always the player's click.
-- Pure Lua: the clock is passed in, so tests can move time.
local _, ns = ...

local LeadService = {}
LeadService.__index = LeadService
ns.LeadService = LeadService

-- new -> contacted -> invited -> accepted (an order begins) | dismissed | expired.
-- Repeats from someone accepted or dismissed refresh their lead quietly instead of starting a new one.
LeadService.OPEN = { new = true, contacted = true, invited = true }

--- @param market the market's saved table (Database.market)
--- @param settings db.settings; @param ignored db.ignored (names never shown)
--- @param knows function(recipeId) -> bool, whether the current character knows a recipe
--- @param bus an EventBus
function LeadService.new(market, settings, ignored, knows, bus)
  return setmetatable({ market = market, settings = settings, ignored = ignored, knows = knows, bus = bus }, LeadService)
end

local function mergeRequests(into, from)
  local have = {}
  for _, r in ipairs(into) do have[r.recipeId or (r.stem .. ":" .. tostring(r.slot))] = r end
  local added = false
  for _, r in ipairs(from) do
    local key = r.recipeId or (r.stem .. ":" .. tostring(r.slot))
    if not have[key] then
      have[key] = r
      table.insert(into, r)
      added = true
    elseif (r.quantity or 1) > (have[key].quantity or 1) then
      have[key].quantity = r.quantity -- "crusader" then "actually both weapons"
    end
  end
  return added
end

--- The person's lead within the repeat window: an open one first, else the newest accepted or dismissed one.
function LeadService:findOpen(sender, now)
  local best
  for _, lead in pairs(self.market.leads) do
    if lead.sender == sender and now - lead.lastSeen <= self.settings.dedupeWindow
      and (LeadService.OPEN[lead.status] or lead.status == "dismissed" or lead.status == "accepted") then
      local better = not best
        or (LeadService.OPEN[lead.status] and not LeadService.OPEN[best.status])
        or ((LeadService.OPEN[lead.status] ~= nil) == (LeadService.OPEN[best.status] ~= nil) and lead.id > best.id)
      if better then best = lead end
    end
  end
  return best
end

--- Is this observation worth showing as a lead?
function LeadService:wants(obs)
  if obs.kind ~= "buyer" then return false end
  if obs.unresolved then return self.settings.showUnresolved end
  if self.settings.onlyKnown then
    for _, r in ipairs(obs.requests) do
      if r.recipeId and self.knows(r.recipeId) then return true end
    end
    return false
  end
  return true
end

--- Takes a parsed buyer message. Returns the lead and whether it is new (to alert on), or nil.
function LeadService:observe(sender, channel, message, obs, now)
  if self.ignored[sender] or not self:wants(obs) then return nil end
  local lead = self:findOpen(sender, now)
  if lead and lead.status == "accepted" then
    -- They have an order. Repeating what's in it stays quiet; a new ask is a new lead with only that.
    local fresh = {}
    local key = function(r) return r.recipeId or (r.stem .. ":" .. tostring(r.slot)) end
    -- Everything in any of their orders from this stretch, not just the newest one.
    -- How many of each they've had in those orders; asking for more of one ("both weapons" after one
    -- Crusader) is new.
    local had = {}
    for _, other in pairs(self.market.leads) do
      if other.sender == sender and other.status == "accepted" and now - other.lastSeen <= self.settings.dedupeWindow then
        for _, r in ipairs(other.requests) do had[key(r)] = math.max(had[key(r)] or 0, r.quantity or 1) end
      end
    end
    for _, r in ipairs(obs.requests) do
      if (r.quantity or 1) > (had[key(r)] or 0) then table.insert(fresh, r) end
    end
    lead.lastSeen = now
    if #fresh == 0 then return lead, false end
    obs = { requests = fresh, materials = obs.materials, offerCopper = obs.offerCopper, tip = obs.tip }
    lead = nil
  end
  if lead then
    local added = mergeRequests(lead.requests, obs.requests)
    lead.lastSeen, lead.count, lead.message = now, lead.count + 1, message
    lead.materials = obs.materials or lead.materials
    lead.offerCopper = obs.offerCopper or lead.offerCopper
    lead.tip = lead.tip or obs.tip
    if #lead.requests > 0 then lead.unresolved = nil end
    if lead.status ~= "dismissed" then self.bus:emit("LeadUpdated", lead) end
    -- Someone dismissed who now asks for something new comes back.
    if lead.status == "dismissed" and added then
      lead.status = "new"
      return lead, true
    end
    return lead, false
  end
  local id = self.market.nextLead
  self.market.nextLead = id + 1
  lead = {
    id = id, sender = sender, channel = channel, message = message, firstSeen = now, lastSeen = now, count = 1,
    requests = {}, unresolved = obs.unresolved, slots = obs.slots, materials = obs.materials,
    offerCopper = obs.offerCopper, tip = obs.tip, status = "new",
  }
  mergeRequests(lead.requests, obs.requests)
  self.market.leads[id] = lead
  self.bus:emit("LeadAdded", lead)
  return lead, true
end

function LeadService:setStatus(id, status, now)
  local lead = self.market.leads[id]
  if not lead then return end
  lead.status = status
  lead.changed = now
  self.bus:emit("LeadsChanged")
end

function LeadService:ignore(sender)
  self.ignored[sender] = true
  for _, lead in pairs(self.market.leads) do
    if lead.sender == sender and LeadService.OPEN[lead.status] then lead.status = "dismissed" end
  end
  self.bus:emit("LeadsChanged")
end

--- Expires stale leads and forgets old expired ones. Call now and then (every minute is plenty).
function LeadService:tidy(now)
  local changed = false
  for id, lead in pairs(self.market.leads) do
    if LeadService.OPEN[lead.status] and lead.status ~= "invited" and now - lead.lastSeen > self.settings.leadLifetime then
      lead.status, lead.changed, changed = "expired", now, true
    end
    if (lead.status == "expired" or lead.status == "dismissed" or lead.status == "accepted")
      and now - (lead.changed or lead.lastSeen) > self.settings.keepExpiredLeads then
      self.market.leads[id] = nil
    end
  end
  if changed then self.bus:emit("LeadsChanged") end
end

--- Open leads, newest first.
function LeadService:open()
  local list = {}
  for _, lead in pairs(self.market.leads) do
    if LeadService.OPEN[lead.status] then table.insert(list, lead) end
  end
  table.sort(list, function(a, b) return a.lastSeen > b.lastSeen end)
  return list
end
