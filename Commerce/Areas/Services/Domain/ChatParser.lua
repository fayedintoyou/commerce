-- Reads one chat message and says what it is: someone wanting an enchant, an enchanter advertising, a recipe
-- for sale, or nothing to do with enchanting. Deterministic and pure: no game API, so tests replay real
-- chat through it (tests/services/fixtures/chat.lua).
local _, ns = ...

local ChatParser = {}
ChatParser.__index = ChatParser
ns.ChatParser = ChatParser

ChatParser.VERSION = 2 -- 2: quantities, filler words between an effect and its slot

-- Words, digit runs, and the few tokens that mix them ("2h", "mp5").
local KEEP_WHOLE = { ["2h"] = true, ["1h"] = true, mp5 = true, ["2hand"] = true, ["2hander"] = true }

local function tokenize(text)
  local tokens = {}
  for word in text:gmatch("[%w']+") do
    word = word:gsub("^'+", ""):gsub("'+$", "")
    if word ~= "" then
      if KEEP_WHOLE[word] then
        table.insert(tokens, word)
      else
        local number, rest = word:match("^(%d+)(%a+)$")
        if number and not KEEP_WHOLE[word] then
          table.insert(tokens, number)
          table.insert(tokens, rest)
        else
          table.insert(tokens, word)
        end
      end
    end
  end
  return tokens
end

-- Game links: "|cff..|Henchant:20034|h[Enchant Weapon - Crusader]|h|r". Enchant and spell links name a
-- recipe exactly; any other link is read as its visible text.
local LINK_TOKEN = "zqlinkzq"

local function readLinks(text, index)
  local exact = {}
  text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  text = text:gsub("|H(%a+):(%d+)[^|]*|h%[([^%]]*)%]|h", function(kind, id, label)
    id = tonumber(id)
    if (kind == "enchant" or kind == "spell") and index:get(id) then
      table.insert(exact, id)
      return " " .. LINK_TOKEN .. " " -- keeps the link's place, so "[Crusader] x2" can be counted
    end
    return " " .. label .. " "
  end)
  return text, exact
end

function ChatParser.new(index)
  local self = setmetatable({ index = index, vocabulary = index.vocabulary }, ChatParser)
  local v = self.vocabulary
  -- One phrase table, longest first when scanning.
  self.phrases = {}
  local function add(map, kind)
    for phrase, value in pairs(map) do
      if value then self.phrases[phrase] = self.phrases[phrase] or { kind = kind, value = value } end
    end
  end
  add(v.customerMats, "custmats")
  add(v.sellerMats, "sellmats")
  add(v.effects, "effect")
  add(v.slots, "slot")
  add(v.tiers, "tier")
  return self
end

local BUYER = {
  lf = true, lfe = true, lfench = true, ["looking for"] = true, need = true, needs = true, needing = true,
  wtb = true, anyone = true, ["any1"] = true, ["any ench"] = true, ["any enchanter"] = true,
  ["can someone"] = true, ["can anyone"] = true, ["can any"] = true, ["who can"] = true, ["anybody"] = true,
  ["will pay"] = true, ["will tip"] = true, ["paying"] = true, ["someone"] = true, ["somebody"] = true,
  ["want"] = true, ["wanted"] = true, ["lfm"] = false,
}
local SELLER = {
  lfw = true, ["lf work"] = true, ["looking for work"] = true, wts = true, selling = true, ["lf customers"] = true,
  ["lf clients"] = true, ["w me"] = true, ["whisper me"] = true, ["pst for"] = true, ["tips appreciated"] = true,
  ["tip only"] = true, ["tips only"] = true, ["free enchants"] = true, ["can do"] = true, ["i can do"] = true,
  ["have crusader"] = true, ["enchanting services"] = true, ["enchants available"] = true, ["offering"] = true,
  ["for hire"] = true, ["at your service"] = true, ["open for"] = true, ["taking orders"] = true,
  ["lf customer"] = true, ["any enchants"] = true, ["all enchants"] = true,
}

local ASKING = {
  ["anyone selling"] = true, ["anybody selling"] = true, ["any1 selling"] = true, ["who sells"] = true,
  ["who is selling"] = true, ["whos selling"] = true, ["anyone have"] = true, ["anyone got"] = true,
  ["anyone with"] = true, ["anyone can"] = true, ["anyone do"] = true, ["any enchanters"] = true,
  ["any enchanter"] = true, ["any ench"] = true, ["any chanters"] = true, ["anyone wts"] = true,
}

-- Words that don't separate an enchant from its slot.
local FILLER = { on = true, a = true, an = true, my = true, the = true, ["for"] = true, to = true, of = true,
  pair = true, set = true, new = true, ["in"] = true }

-- "x 2 hand" is a two-hander, not two of something.
local HAND_WORDS = { hand = true, handed = true, hander = true, h = true }

local function hasPhrase(tokens, set)
  for i = 1, #tokens do
    for len = 3, 1, -1 do
      if i + len - 1 <= #tokens then
        local phrase = table.concat(tokens, " ", i, i + len - 1)
        if set[phrase] then return true end
      end
    end
  end
  return false
end

--- Parses one message.
-- @return observation table:
--   kind        "buyer" | "seller" | "recipe_sale" | "recipe_wanted" | "mention" | "none"
--   requests    list of { recipeId=, candidates={ids}, confidence=, slot=, stem=, amount= }
--   unresolved  true when someone wants an enchanter but no enchant could be named
--   materials   "customer" | "enchanter" | nil
--   offerCopper gold the buyer named ("5g"), in copper; tip = true when they offer a tip
--   confidence  the lowest confidence among the requests, or "low"
function ChatParser:parse(message)
  local index, v = self.index, self.vocabulary
  local text, exact = readLinks(message, index)
  text = text:lower():gsub("w/o", "w o"):gsub("w/", "w "):gsub("[%-_/]", " ")
  local tokens = tokenize(text)

  -- Walk the tokens once, longest phrase first, noting what each stretch is.
  local marks = {}
  local i = 1
  while i <= #tokens do
    local matched
    for len = 3, 1, -1 do
      if i + len - 1 <= #tokens then
        local phrase = table.concat(tokens, " ", i, i + len - 1)
        local hit = self.phrases[phrase]
        if hit then
          matched = { kind = hit.kind, value = hit.value, at = i, len = len }
          break
        end
      end
    end
    if matched then
      table.insert(marks, matched)
      i = i + matched.len
    else
      local n = tonumber(tokens[i])
      if n then table.insert(marks, { kind = "number", value = n, at = i, len = 1 }) end
      i = i + 1
    end
  end

  local obs = { requests = {}, materials = nil, tip = false, parserVersion = ChatParser.VERSION }
  local recipeWord, professionWord = false, false
  for _, t in ipairs(tokens) do
    if v.recipeWords[t] then recipeWord = true end
    if v.professionWords[t] then professionWord = true end
    if t == "tip" or t == "tips" or t == "tipping" then obs.tip = true end
  end
  local gold = text:match("(%d+)%s*g%f[%A]") or text:match("(%d+)%s*gold")
  if gold then obs.offerCopper = tonumber(gold) * 10000 end

  -- Pair each effect with its slot (nearest within three tokens) and the number just before it.
  local slots, effects = {}, {}
  for k, m in ipairs(marks) do
    if m.kind == "slot" then table.insert(slots, m)
    elseif m.kind == "effect" then m.index = k table.insert(effects, m)
    elseif m.kind == "custmats" then obs.materials = "customer"
    elseif m.kind == "sellmats" then obs.materials = obs.materials or "enchanter"
    end
  end
  local usedSlot = {}
  for _, e in ipairs(effects) do
    local best, bestDistance
    for _, s in ipairs(slots) do
      -- Words between them, not counting filler: "+7 agi on a pair of gloves" is close.
      local from, to
      if s.at < e.at then from, to = s.at + s.len, e.at - 1 else from, to = e.at + e.len, s.at - 1 end
      local distance = 1
      for k = from, to do
        if not FILLER[tokens[k]] then distance = distance + 1 end
      end
      if distance <= 3 and (not bestDistance or distance < bestDistance) then
        -- Prefer a slot this effect exists on: "neck sp boots speed" pairs sp with neck, not boots.
        local candidates = index:resolve({ stem = e.value, slot = s.value })
        if #candidates > 0 then best, bestDistance = s, distance end
      end
    end
    local before, before2 = marks[e.index - 1], marks[e.index - 2]
    local amount, tier
    if before and before.kind == "number" and before.at == e.at - 1 then amount = before.value end
    if before and before.kind == "tier" and before.at == e.at - 1 then
      tier = before.value
      if before2 and before2.kind == "number" and before2.at == e.at - 2 then amount = before2.value end
    end
    local want = { stem = e.value, slot = best and best.value, amount = amount, tier = tier }
    if best then usedSlot[best] = true end
    local candidates, confidence = index:resolve(want)
    if #candidates > 0 then
      local ids = {}
      for _, r in ipairs(candidates) do table.insert(ids, r.id) end
      table.insert(obs.requests, {
        recipeId = confidence ~= "low" and ids[1] or nil, candidates = ids, confidence = confidence,
        slot = candidates[1].slot, stem = e.value, amount = amount, at = e.at, last = e.at + e.len - 1,
      })
    end
  end
  local linkAt = {}
  for i, t in ipairs(tokens) do if t == LINK_TOKEN then table.insert(linkAt, i) end end
  for k, id in ipairs(exact) do
    table.insert(obs.requests, { recipeId = id, candidates = { id }, confidence = "high", slot = index:get(id).slot,
      at = linkAt[k], last = linkAt[k] })
  end
  -- A slot with no effect ("LF enchanter for my bracers") is demand for that slot, unresolved.
  local slotOnly = {}
  for _, s in ipairs(slots) do
    if not usedSlot[s] then table.insert(slotOnly, s.value) end
  end

  -- How many of an enchant. Each form attaches only where it's unambiguous:
  --   "crusader x2", "crusader x 2": the enchant just before (a word apart at most)
  --   "2x crusader", "2 x crusader": the enchant just after
  --   "crusader on both weapons", "crusader on both": "both" before a weapon word or at the end
  --   "crusader twice": the enchant just before
  -- So "both my mats", "pay 2 x 5g" and "15 agi x 2 hand" aren't counts.
  -- Words between a request and a count that don't separate them: filler and the item ("on bracers x2").
  local function gap(from, to)
    local n = 1
    for k = from, to do
      local t = tokens[k]
      if not FILLER[t] and not v.slots[t] and not v.slots[(t:gsub("s$", ""))] then n = n + 1 end
    end
    return n
  end
  local function requestEndingBefore(i, within)
    local best
    for _, r in ipairs(obs.requests) do
      if r.last and r.last < i and gap(r.last + 1, i - 1) <= within and (not best or r.last > best.last) then best = r end
    end
    return best
  end
  local function requestStartingAfter(i, within)
    local best
    for _, r in ipairs(obs.requests) do
      if r.at and r.at > i and r.at - i <= within and (not best or r.at < best.at) then best = r end
    end
    return best
  end
  local function nextMeaningful(i)
    for k = i + 1, #tokens do
      if not FILLER[tokens[k]] then return tokens[k] end
    end
  end
  local function isSlotWord(t)
    return t ~= nil and (v.slots[t] ~= nil or v.slots[(t:gsub("s$", ""))] ~= nil)
  end
  for i, t in ipairs(tokens) do
    local n, target
    local glued = tonumber(t:match("^x(%d+)$") or "")
    if glued then
      n, target = glued, requestEndingBefore(i, 2)
    elseif t == "x" then
      local after, before = tonumber(tokens[i + 1] or ""), tonumber(tokens[i - 1] or "")
      if before then
        n, target = before, requestStartingAfter(i, 2)
      elseif after and not HAND_WORDS[tokens[i + 2] or ""] then
        n, target = after, requestEndingBefore(i, 2)
      end
    elseif t == "both" then
      local following = nextMeaningful(i)
      -- At the end after several enchants, "both" means the list, not two of the last one.
      local trailingAfterList = following == nil and #obs.requests > 1
      if (following == nil or isSlotWord(following)) and not trailingAfterList then
        n, target = 2, requestEndingBefore(i, 4)
      end
    elseif t == "twice" then
      n, target = 2, requestEndingBefore(i, 3)
    end
    if target and n and n >= 2 and n <= 10 then target.quantity = n end
  end

  -- Same enchant twice ("crusader ... crusader both weapons") counts once, keeping the larger count.
  local seen, unique = {}, {}
  for _, r in ipairs(obs.requests) do
    local key = r.recipeId or (r.stem .. ":" .. (r.slot or "?"))
    if not seen[key] then
      seen[key] = r
      table.insert(unique, r)
    elseif (r.quantity or 1) > (seen[key].quantity or 1) then
      seen[key].quantity = r.quantity
    end
  end
  obs.requests = unique

  -- What kind of message is it? "anyone selling crusader?" is a buyer, though it says "selling".
  local asking = hasPhrase(tokens, ASKING)
  local buyer = asking or hasPhrase(tokens, BUYER)
  local seller = not asking and hasPhrase(tokens, SELLER)
  if recipeWord then
    obs.kind = seller and "recipe_sale" or (buyer and "recipe_wanted" or "mention")
  elseif seller then
    obs.kind = "seller"
  elseif #obs.requests >= 4 and not buyer then
    obs.kind = "seller" -- a list of many enchants is an advert
  elseif buyer and (#obs.requests > 0 or professionWord) then
    obs.kind = "buyer"
  elseif #obs.requests > 0 and (professionWord or text:find("?", 1, true)) then
    obs.kind = "buyer"
  elseif #obs.requests > 0 then
    obs.kind = "mention"
  else
    obs.kind = "none"
  end
  if obs.kind == "buyer" and #obs.requests == 0 then
    obs.unresolved = true
    obs.slots = #slotOnly > 0 and slotOnly or nil
  end

  local order = { high = 3, medium = 2, low = 1 }
  local lowest
  for _, r in ipairs(obs.requests) do
    if not lowest or order[r.confidence] < order[lowest] then lowest = r.confidence end
  end
  obs.confidence = lowest or "low"
  return obs
end

ChatParser.tokenize = tokenize
