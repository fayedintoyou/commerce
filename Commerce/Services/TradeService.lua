-- Follows one trade window from open to close, and reports it only if it finished. The adapter feeds it
-- what the game shows; it keeps the last snapshot taken while both sides had accepted, since the window is
-- empty by the time the game says the trade completed. Pure Lua.
local _, ns = ...

local TradeService = {}
TradeService.__index = TradeService
ns.TradeService = TradeService

function TradeService.new(bus, isEnchant)
  return setmetatable({ bus = bus, isEnchant = isEnchant, current = nil }, TradeService)
end

--- The trade window opened with `partner`.
function TradeService:open(partner, now)
  self.current = { partner = partner, opened = now, enchants = {}, snapshot = nil, accepted = false }
  self.bus:emit("TradeOpened", partner)
end

--- The window changed: { theirMoney=, myMoney=, theirItems={[itemId]=count}, myItems={...} }.
--- The window empties as a trade goes through, so an empty snapshot never replaces a full one.
local function hasAnything(s)
  return (s.theirMoney or 0) > 0 or (s.myMoney or 0) > 0 or next(s.theirItems or {}) ~= nil or next(s.myItems or {}) ~= nil
end

function TradeService:update(snapshot)
  if not self.current or not snapshot then return end
  self.current.latest = snapshot
  if hasAnything(snapshot) then self.current.snapshot = snapshot end
end

--- Both sides' accept state (the game sends 0/1 for each). A change after both accepted resets it.
function TradeService:accept(mine, theirs, snapshot)
  if not self.current then return end
  self:update(snapshot)
  if (mine == 1 or mine == true) and (theirs == 1 or theirs == true) then
    self.current.final = self.current.snapshot
  else
    self.current.final = nil
  end
end

--- The player finished casting a spell while trading: an enchant goes on their item in the
--- "will not be traded" slot, and takes effect only if the trade completes.
function TradeService:spellCast(spellId)
  if self.current and self.isEnchant(spellId) then
    -- One enchant fits the slot at a time: a second cast replaces the first.
    self.current.enchants = { spellId }
    self.bus:emit("TradeChanged")
  end
end

local function report(self, c, now)
  if c.reported then return nil end
  c.reported = true
  local s = c.final or c.snapshot or {}
  local trade = {
    partner = c.partner, opened = c.opened, closed = now, enchants = c.enchants,
    theirMoney = s.theirMoney or 0, myMoney = s.myMoney or 0,
    theirItems = s.theirItems or {}, myItems = s.myItems or {},
  }
  self.bus:emit("TradeCompleted", trade)
  return trade
end

-- The game's "Trade complete" message and the window closing can come in either order.
local GRACE = 3

--- The game said the trade completed. Returns the finished trade (once).
function TradeService:completed(now)
  local c = self.current
  if not c and self.recent and now - self.recent.closedAt <= GRACE then c = self.recent end
  if not c then return nil end
  return report(self, c, now)
end

--- The window closed. Both sides had accepted, so the trade went through; otherwise it was cancelled,
--- unless the game says "Trade complete" just after.
function TradeService:closed(now)
  local c = self.current
  if not c then return nil end
  self.current = nil
  c.closedAt = now
  self.bus:emit("TradeClosed")
  self.recent = c
  if c.final then return report(self, c, now) end
  return nil
end

function TradeService:castThisTrade(spellId)
  return self.current ~= nil and self.current.enchants[1] == spellId
end

function TradeService:partner()
  return self.current and self.current.partner
end
