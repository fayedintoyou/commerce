-- Fakes what Adapters/WoW/TradeSkill.lua talks to: the profession window (Enchanting open, knowing Crusader
-- and Greater Stamina bracers) and the spellbook's professions.
return function(G, calls)
  calls.crafted = {}
  G.C_TradeSkillUI = {
    GetBaseProfessionInfo = function() return { professionID = 333 } end,
    GetRecipeInfo = function(id) return { learned = id == 20034 or id == 13945 } end,
    CraftRecipe = function(id) table.insert(calls.crafted, id) end,
    GetRecipeLink = function(id) return "|cffffd000|Henchant:" .. id .. "|h[Enchant " .. id .. "]|h|r" end,
    GetTradeSkillListLink = function() return "|cffffd000|Htrade:Player-1:333|h[Enchanting]|h|r" end,
    OpenTradeSkill = function(id) table.insert(calls.openedProfessions, id) return true end,
    OpenRecipe = function(id) table.insert(calls.openedRecipes, id) end,
  }
  calls.openedProfessions, calls.openedRecipes = {}, {}
  G.spellbook = {}
  G.GetProfessions = function() return G.spellbook[1] and 1 or nil, G.spellbook[2] and 2 or nil end
  G.GetProfessionInfo = function(i) local p = G.spellbook[i] return p[2], 0, 1, 300, 0, 0, p[1] end
end
