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

--- "5g", "1g 50s", "1g50s", "75s", ".5g", "5" (gold), "2.5" (gold) -> copper, or nil if it isn't money.
--- Only digits, one optional point, and each of g, s and c at most once.
function Util.parseMoney(text)
  if not text then return nil end
  text = text:lower():gsub("%s+", "")
  if text == "" then return nil end
  if text:match("^%d+%.?%d*$") or text:match("^%.%d+$") then
    return math.floor(tonumber(text) * 10000 + 0.5)
  end
  local copper, seen = 0, {}
  local rest = text:gsub("(%d*%.?%d+)([gsc])", function(amount, unit)
    if seen[unit] then copper = nil end
    seen[unit] = true
    if copper then copper = copper + math.floor(tonumber(amount) * ({ g = 10000, s = 100, c = 1 })[unit] + 0.5) end
    return ""
  end)
  if rest ~= "" or not copper or not next(seen) then return nil end
  return copper
end

--- One word of money with its unit ("5g", "50s"): used to tell "1g 50s" from a name ending in a number.
function Util.isMoneyWord(word)
  return word ~= nil and word:lower():match("^%d*%.?%d+[gsc]$") ~= nil
end

--- "Grimwalker-Stormrage" -> "Grimwalker"; names on the player's own realm come without one.
function Util.shortName(name)
  return (name and name:match("^([^%-]+)")) or name
end

function Util.ago(seconds)
  if seconds < 60 then return math.max(0, math.floor(seconds)) .. "s ago" end
  if seconds < 3600 then return math.floor(seconds / 60) .. "m ago" end
  if seconds < 2 * 86400 then return math.floor(seconds / 3600) .. "h ago" end
  return math.floor(seconds / 86400) .. "d ago"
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
