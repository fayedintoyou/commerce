-- Game adapter, professions (C_TradeSkillUI and the spellbook): which recipes are known, reading the open
-- profession window, links, and opening a profession or recipe. Part of ns.WoW (see Client.lua). Every
-- call that might be missing is checked before use.
local _, ns = ...
local WoW = ns.WoW
local ask = WoW.ask

local ENCHANTING_SKILL_LINE = 333
WoW.ENCHANTING_SKILL_LINE = ENCHANTING_SKILL_LINE

--- The enchanting window is open: read which of `ids` this character has learned.
--- Returns a set of learned ids, or nil when the open profession isn't Enchanting or the API is missing.
function WoW.readKnownRecipes(ids)
  local api = C_TradeSkillUI
  if not api or not api.GetRecipeInfo or not api.GetBaseProfessionInfo then return nil end
  local base = api.GetBaseProfessionInfo()
  if not base or (base.professionID ~= ENCHANTING_SKILL_LINE and base.parentProfessionID ~= ENCHANTING_SKILL_LINE) then
    return nil
  end
  local known = {}
  for _, id in ipairs(ids) do
    local info = api.GetRecipeInfo(id)
    if info and info.learned then known[id] = true end
  end
  return known
end

--- Without the window open: the recipes the character knows as spells, if the client says so.
function WoW.guessKnownRecipes(ids)
  if not IsPlayerSpell then return nil end
  local known, any = {}, false
  for _, id in ipairs(ids) do
    if IsPlayerSpell(id) then known[id] = true any = true end
  end
  return any and known or nil
end

function WoW.enchantingOpen()
  local api = C_TradeSkillUI
  local base = api and api.GetBaseProfessionInfo and api.GetBaseProfessionInfo()
  return base ~= nil and (base.professionID == ENCHANTING_SKILL_LINE or base.parentProfessionID == ENCHANTING_SKILL_LINE)
end

function WoW.recipeLink(id)
  if C_TradeSkillUI and C_TradeSkillUI.GetRecipeLink then
    local link = C_TradeSkillUI.GetRecipeLink(id)
    if link then return link end
  end
  if C_Spell and C_Spell.GetSpellLink then return C_Spell.GetSpellLink(id) end
  if GetSpellLink then return GetSpellLink(id) end
  return nil
end

--- A link to the enchanting book, which others click to browse your recipes. Needs Enchanting open
--- (the link is of whichever profession window is open).
function WoW.professionLink()
  if not WoW.enchantingOpen() then return nil end
  if C_TradeSkillUI and C_TradeSkillUI.GetTradeSkillListLink then return C_TradeSkillUI.GetTradeSkillListLink() end
  return nil
end

--- The client is rebuilding the open profession's list (it arrives in bursts).
function WoW.professionChanging()
  local api = C_TradeSkillUI
  return api ~= nil and type(api.IsDataSourceChanging) == "function" and api.IsDataSourceChanging() == true
end

-- False for someone else's list: a linked profession, a guild's, an NPC's. A flag can come back secret,
-- which can't be tested, so any error means "not ours".
local function ownList(api)
  for _, name in ipairs({ "IsNPCCrafting", "IsTradeSkillGuild", "IsTradeSkillLinked" }) do
    if type(api[name]) == "function" then
      local ok, flag = pcall(function() return api[name]() and true or false end)
      if not ok or flag then return false end
    end
  end
  return true
end

-- A schematic's reagents that a craft always uses (optional and finishing slots left out).
local function reagentsOf(schematic)
  local basic = Enum and Enum.CraftingReagentType and Enum.CraftingReagentType.Basic
  local slots = {}
  for _, slot in ipairs(type(schematic.reagentSlotSchematics) == "table" and schematic.reagentSlotSchematics or {}) do
    local qty = tonumber(slot.quantityRequired) or 0
    if qty > 0 and type(slot.reagents) == "table" and (basic == nil or slot.reagentType == nil or slot.reagentType == basic) then
      local ids = {}
      for _, reagent in ipairs(slot.reagents) do
        local id = reagent.itemID or (type(reagent.reagent) == "table" and reagent.reagent.itemID)
        if id then table.insert(ids, id) end
      end
      if #ids > 0 then table.insert(slots, { ids = ids, qty = qty }) end
    end
  end
  return slots
end

--- One recipe as RecipeBook keeps it, from the client's schematic; nil if it has none.
function WoW.recipeData(recipeId, schematic)
  local api = C_TradeSkillUI
  if not api then return nil end
  schematic = type(schematic) == "table" and schematic or ask(api, "GetRecipeSchematic", recipeId, false)
  if type(schematic) ~= "table" then return nil end
  local info = ask(api, "GetRecipeInfo", recipeId)
  local output = schematic.outputItemID
  if not output then
    local data = ask(api, "GetRecipeOutputItemData", recipeId)
    output = type(data) == "table" and data.itemID or nil
  end
  local fewest = tonumber(schematic.quantityMin) or 1
  return {
    name = (type(info) == "table" and info.name) or schematic.name or ("recipe " .. recipeId),
    output = output, made = { fewest, tonumber(schematic.quantityMax) or fewest },
    reagents = reagentsOf(schematic),
  }
end

--- The open profession window, if it's this character's own and its list has settled:
--- { id, name, learned = { recipe ids }, recipes = { [id] = RecipeBook recipe } }.
function WoW.readOpenProfession()
  local api = C_TradeSkillUI
  if not api or type(api.GetRecipeInfo) ~= "function" or WoW.professionChanging() then return nil end
  local list = api.GetAllRecipeIDs or api.GetFilteredRecipeIDs
  local base = ask(api, "GetBaseProfessionInfo")
  if not list or type(base) ~= "table" or not base.professionID or base.professionID == 0 or not ownList(api) then
    return nil
  end
  local read = { id = base.professionID, name = base.professionName or tostring(base.professionID), learned = {}, recipes = {} }
  local ok, ids = pcall(list)
  local seen = {}
  for _, id in ipairs(ok and type(ids) == "table" and ids or {}) do
    if not seen[id] then
      seen[id] = true
      local info = ask(api, "GetRecipeInfo", id)
      -- Gathering entries (Herbalism, Fishing) aren't crafts.
      if type(info) == "table" and info.learned and not info.isDummyRecipe and not info.isGatheringRecipe then
        table.insert(read.learned, id)
        read.recipes[id] = WoW.recipeData(id)
      end
    end
  end
  return read
end

--- The character's professions from the spellbook: { { id = skill line, name } }.
function WoW.characterProfessions()
  local list, seen = {}, {}
  if not GetProfessions or not GetProfessionInfo then return list end
  local slots = { GetProfessions() }
  for i = 1, 5 do
    local index = slots[i]
    if index then
      local values = { pcall(GetProfessionInfo, index) }
      local name, skillLine = values[2], values[8]
      if values[1] and name and skillLine and skillLine ~= 0 and not seen[skillLine] then
        seen[skillLine] = true
        table.insert(list, { id = skillLine, name = name })
      end
    end
  end
  return list
end

--- Opens a profession's window. Only from a click: the client refuses it from a timer.
function WoW.openProfession(skillLine)
  if InCombatLockdown and InCombatLockdown() then return false end
  local api = C_TradeSkillUI
  if not api or type(api.OpenTradeSkill) ~= "function" then return false end
  local ok, opened = pcall(api.OpenTradeSkill, skillLine)
  return ok and opened ~= false
end

--- Opens a recipe in its profession's window. Only from a click.
function WoW.openRecipe(recipeId)
  local api = C_TradeSkillUI
  if not api or type(api.OpenRecipe) ~= "function" then return false end
  return (pcall(api.OpenRecipe, recipeId))
end
