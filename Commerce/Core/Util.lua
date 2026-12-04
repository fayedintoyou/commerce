-- Small helpers shared by every module. Pure Lua.
local _, ns = ...
local Util = {}
ns.Util = Util

--- 123456 -> "12g 34s 56c"; zero parts are left out. Money is always whole copper.
function Util.money(copper)
  if not copper then return "?" end
  local sign = copper < 0 and "-" or ""
  copper = math.abs(math.floor(copper))
  local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
  local parts = {}
  if g > 0 then table.insert(parts, g .. "g") end
  if s > 0 then table.insert(parts, s .. "s") end
  if c > 0 or #parts == 0 then table.insert(parts, c .. "c") end
  return sign .. table.concat(parts, " ")
end

--- "Grimwalker-Stormrage" -> "Grimwalker"; names on the player's own realm come without one.
function Util.shortName(name)
  return (name and name:match("^([^%-]+)")) or name
end

function Util.ago(seconds)
  if seconds < 60 then return math.max(0, math.floor(seconds)) .. "s ago" end
  if seconds < 3600 then return math.floor(seconds / 60) .. "m ago" end
  return math.floor(seconds / 3600) .. "h ago"
end

function Util.sortedKeys(t)
  local keys = {}
  for k in pairs(t) do table.insert(keys, k) end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  return keys
end

-- A chat message's limit.
Util.MAX_MESSAGE = 255

--- Shortens a message to fit one chat line, cutting at a comma or else a space, and ending it with "...".
function Util.fit(message, limit)
  limit = limit or Util.MAX_MESSAGE
  if #message <= limit then return message end
  local head = message:sub(1, limit - 3)
  -- A comma only if it keeps most of the message; else the last space.
  local atComma = head:match("^(.*),")
  if atComma and #atComma < #head * 0.75 then atComma = nil end
  local cut = atComma or head:match("^(.*%S)%s") or head
  return (cut:gsub("[,%s]+$", "")) .. "..."
end

-- WoW's fonts lack "✓"; the ready-check tick is a texture that sits in text.
Util.TICK = "|TInterface\\RaidFrame\\ReadyCheck-Ready:0|t"
