-- Services wiring: the enchanting demand market. Counts chat only while it can be read (outside
-- instances), and adds the Market window and its /cm summary. Reaches the game only through the adapter.
local _, ns = ...
local WoW, app = ns.WoW, ns.app
local area = ns.Modules:area("services")

function app:updateWatching()
  local now = self.now()
  if WoW.inInstance() then self.market:stop(now) else self.market:watching(now) end
end

local function demandReport(self, days)
  local list, hours = self.market:demand(self.now(), days * 86400)
  WoW.print(string.format("Most asked for, last %d days (%.1f hours of chat watched):", days, hours))
  if #list == 0 then WoW.print("  nothing yet") end
  for i = 1, math.min(10, #list) do
    local d = list[i]
    local recipe = self.enchanting.index:get(d.recipeId)
    local known = self:knows(d.recipeId) and "" or " |cffe06c6c(not known)|r"
    local rate = d.perHour and string.format(", %.2f/hour", d.perHour) or ""
    WoW.print(string.format("  %d× %s%s%s", d.episodes, recipe and recipe.name or d.recipeId, rate, known))
  end
end

area:start(function(self)
  self.market = ns.MarketService.new(self.marketData, self.db.settings)
  -- A stretch left open by a crash or /reload ends where it was last seen.
  if self.marketData.watchingSince then self.market:stop(self.marketData.lastTick or self.marketData.watchingSince) end
  ns.Market:init(self)
end)

area:ready(function(self)
  self:updateWatching()
  self.market:prune(self.now())
end)

area:on({ "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA" }, function(self)
  self:updateWatching()
end)

area:on("PLAYER_LOGOUT", function(self)
  self.market:stop(self.now())
end)

area:window({ id = "market", toggle = function() ns.Market:toggle() end,
  feedLabel = "Market", feedWidth = 56, tip = "What people ask for, and what to learn next." })

area:command("market", function(self, rest)
  if tonumber(rest) then
    demandReport(self, tonumber(rest))
  elseif rest == "" then
    ns.Market:toggle()
  else
    WoW.print("/cm market opens the window; /cm market <days> prints a summary.")
  end
end)
