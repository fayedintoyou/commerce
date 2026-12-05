-- Builds a Trade-chat advert that fits one message: the opening, the enchants worth listing, the closing.
-- Which enchants go in depends on the profile. Greedy by score: the best-scoring enchant that still fits
-- goes in next, so the advert is as full as the limit allows. Only known enchants are listed. Pure Lua.
local _, ns = ...

local AdvertService = {}
AdvertService.__index = AdvertService
ns.AdvertService = AdvertService

AdvertService.PROFILES = {
  demand = "what people ask for most",
  rare = "what few other enchanters advertise",
  best = "your highest-level enchants",
  pinned = "only your pinned enchants",
}
AdvertService.ORDER = { "demand", "rare", "best", "pinned" }

AdvertService.DEFAULT_OPENING = "Enchanter LFW:"
AdvertService.DEFAULT_CLOSING = "/w me!"

-- Short names for numbers: "+9 Stam Bracer". Effects not listed here keep their name ("Crusader").
local STAT_SHORT = {
  stamina = "Stam", agility = "Agi", strength = "Str", intellect = "Int", spirit = "Spi", stats = "Stats",
  defense = "Def", armor = "Armor", spellpower = "SP", healing = "Heal", mp5 = "MP5", damage = "Dmg",
  resistance = "All Res", ["fire resistance"] = "Fire Res", ["nature resistance"] = "Nature Res",
  ["frost resistance"] = "Frost Res", ["shadow resistance"] = "Shadow Res",
  ["fire power"] = "Fire Dmg", ["frost power"] = "Frost Dmg", ["shadow power"] = "Shadow Dmg",
  ["holy power"] = "Holy Dmg", ["arcane power"] = "Arcane Dmg", ["natural power"] = "Nature Dmg",
  mining = "Mining", herbalism = "Herb", skinning = "Skinning", fishing = "Fishing",
}
local GENERIC = {
  speed = true, haste = true, dodge = true, threat = true, block = true, absorption = true, stealth = true,
  subtlety = true, ["critical strike"] = true, ["riding skill"] = true, wisdom = true,
}
local SLOT_SHORT = {
  bracer = "Bracer", chest = "Chest", cloak = "Cloak", boots = "Boots", gloves = "Gloves", shield = "Shield",
  weapon = "Weapon", ["2h"] = "2H", offhand = "OH", neck = "Neck",
}

--- "Enchant Bracer - Superior Stamina" -> "+9 Stam Bracer"; "Enchant Weapon - Crusader" -> "Crusader".
function AdvertService.label(recipe, index)
  local stem = recipe.stems and recipe.stems[1]
  local stat = stem and STAT_SHORT[stem]
  local slot = SLOT_SHORT[recipe.slot] or recipe.slot
  if stat and recipe.amount then
    return "+" .. recipe.amount .. " " .. stat .. " " .. slot
  end
  local name = recipe.effect:gsub(" Weapon$", "")
  -- A proper name only one slot has ("Crusader", "Lotus Claw") needs no slot; "Speed" does.
  if index and stem and index.soleSlot[stem] and not GENERIC[stem] then return name end
  return name .. " " .. slot
end

--- @param index a RecipeIndex; @param settings db.settings (adOpening, adClosing, pinned)
function AdvertService.new(index, settings)
  return setmetatable({ index = index, settings = settings }, AdvertService)
end

--- Scores each known enchant for a profile; higher goes in first. Pinned ones are always first.
--- @param stats { demand = {[id]=episodes}, competition = {[id]=sellers} }
function AdvertService:score(profile, recipe, stats)
  local demand = stats.demand[recipe.id] or 0
  local sellers = stats.competition[recipe.id] or 0
  if profile == "demand" then return demand * 1000 + recipe.skill end
  if profile == "rare" then return -sellers * 1e9 + demand * 1000 + recipe.skill end
  return recipe.skill -- best, and the order within pinned
end

--- Builds the advert.
--- @param known set of known recipe ids
--- @return message (nil if none), list of included recipe ids, list of known enchants left out,
---   and when there's no message, why: "none known" or "no room"
function AdvertService:build(profile, known, stats, limit)
  limit = limit or ns.Util.MAX_MESSAGE
  local opening = self.settings.adOpening or AdvertService.DEFAULT_OPENING
  local closing = self.settings.adClosing or AdvertService.DEFAULT_CLOSING
  local pinned = self.settings.pinned or {}

  local candidates = {}
  for id in pairs(known) do
    local recipe = self.index:get(id)
    if recipe and recipe.slot and (profile ~= "pinned" or pinned[id]) then
      table.insert(candidates, { recipe = recipe, label = AdvertService.label(recipe, self.index),
        pinned = pinned[id] and true or false, score = self:score(profile, recipe, stats) })
    end
  end
  table.sort(candidates, function(a, b)
    if a.pinned ~= b.pinned then return a.pinned end
    if a.score ~= b.score then return a.score > b.score end
    return a.recipe.id < b.recipe.id
  end)

  -- Fixed text: "<opening> <list> <closing>", the list joined with ", ".
  local fixed = #opening + 1 + 1 + #closing
  local room = limit - fixed
  local chosen, used, left, labels = {}, 0, {}, {}
  for _, c in ipairs(candidates) do
    local cost = #c.label + (#chosen > 0 and 2 or 0)
    if not labels[c.label] and used + cost <= room then
      table.insert(chosen, c)
      labels[c.label] = true
      used = used + cost
    elseif not labels[c.label] then
      table.insert(left, c.recipe.id)
    end
  end

  local parts, ids = {}, {}
  for _, c in ipairs(chosen) do
    table.insert(parts, c.label)
    table.insert(ids, c.recipe.id)
  end
  if #parts == 0 then return nil, ids, left, #candidates == 0 and "none known" or "no room" end
  return opening .. " " .. table.concat(parts, ", ") .. " " .. closing, ids, left
end
