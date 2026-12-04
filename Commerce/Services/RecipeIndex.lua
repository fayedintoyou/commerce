-- Looks up a profession's recipes by what chat says about them: slot, effect stem, grade and amount.
-- Pure Lua: no game API, so it runs in tests as it does in the client.
local _, ns = ...

local RecipeIndex = {}
RecipeIndex.__index = RecipeIndex
ns.RecipeIndex = RecipeIndex

function RecipeIndex.new(catalog, vocabulary)
  local self = setmetatable({ byId = {}, byStem = {}, items = catalog.items or {}, vocabulary = vocabulary }, RecipeIndex)
  for _, recipe in ipairs(catalog.recipes) do
    self.byId[recipe.id] = recipe
    if recipe.slot then
      recipe.stems = vocabulary.effectStems(recipe.effect)
      recipe.tier = vocabulary.effectTier(recipe.effect)
      for _, stem in ipairs(recipe.stems) do
        self.byStem[stem] = self.byStem[stem] or {}
        table.insert(self.byStem[stem], recipe)
      end
    end
  end
  -- A stem that only one slot has ("crusader", "lotus claw") names its enchant without a slot.
  self.soleSlot = {}
  for stem, list in pairs(self.byStem) do
    local slot
    for _, recipe in ipairs(list) do
      if slot and slot ~= recipe.slot then slot = false break end
      slot = recipe.slot
    end
    self.soleSlot[stem] = slot or nil
  end
  return self
end

function RecipeIndex:get(id)
  return self.byId[id]
end

local function slotAllows(vocabulary, asked, recipeSlot)
  if asked == recipeSlot then return true end
  local any = vocabulary.weaponSlots[asked]
  if any then
    for _, s in ipairs(any) do
      if s == recipeSlot then return true end
    end
  end
  return false
end

--- Finds the enchants a mention could mean.
-- @param want {stem=, slot=?, amount=?, tier=?}
-- @return candidates (best first), confidence "high" | "medium" | "low"
function RecipeIndex:resolve(want)
  local list = self.byStem[want.stem]
  if not list then return {}, "low" end
  local slot = want.slot or self.soleSlot[want.stem]
  local pool = {}
  for _, recipe in ipairs(list) do
    if not slot or slotAllows(self.vocabulary, slot, recipe.slot) then
      table.insert(pool, recipe)
    end
  end
  if #pool == 0 then return {}, "low" end

  local confident = slot ~= nil
  local function narrow(test)
    local kept = {}
    for _, recipe in ipairs(pool) do
      if test(recipe) then table.insert(kept, recipe) end
    end
    if #kept > 0 then pool = kept return true end
    return false
  end
  if want.amount and not narrow(function(r) return r.amount == want.amount end) then
    confident = false -- they asked for a size no enchant has: show the nearest, but don't trust it
  end
  if want.tier then narrow(function(r) return r.tier == want.tier end) end
  -- A plain "weapon" request prefers the one-hand enchant when both kinds match.
  if slot == "weapon" then narrow(function(r) return r.slot == "weapon" end) end

  -- Several left: biggest first, which is what someone asking without a number usually means.
  table.sort(pool, function(a, b)
    if (a.amount or 0) ~= (b.amount or 0) then return (a.amount or 0) > (b.amount or 0) end
    return a.id < b.id
  end)
  if want.amount and not confident then
    -- No enchant has the size they asked for: the nearest sizes first.
    table.sort(pool, function(a, b)
      return math.abs((a.amount or 0) - want.amount) < math.abs((b.amount or 0) - want.amount)
    end)
  end

  local confidence
  if not slot then
    confidence = "low"
  elseif #pool == 1 and confident then
    confidence = "high"
  else
    confidence = "medium"
  end
  return pool, confidence
end
