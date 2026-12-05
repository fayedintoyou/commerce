-- Chat lines and what the parser should make of them. Every misread seen in the game becomes a line here.
-- recipes: names of the enchants the parser should settle on (its first choice per request), in any order.
-- Fields left out aren't checked.
return {
  -- Buyers naming one enchant
  { "LF ench crusader my mats", kind = "buyer", recipes = { "Enchant Weapon - Crusader" }, materials = "customer", confidence = "high" },
  { "LF enchanter for crusader, have mats", kind = "buyer", recipes = { "Enchant Weapon - Crusader" }, materials = "customer" },
  { "LF lotus claw have mats", kind = "buyer", recipes = { "Enchant Gloves - Lotus Claw" }, materials = "customer", confidence = "high" },
  { "LF enchanter +9 stam bracers", kind = "buyer", recipes = { "Enchant Bracer - Superior Stamina" }, confidence = "high" },
  { "need 9 stam to bracer pls", kind = "buyer", recipes = { "Enchant Bracer - Superior Stamina" } },
  { "LF 15 agi 2h", kind = "buyer", recipes = { "Enchant 2H Weapon - Lesser Agility" }, confidence = "high" },
  { "LF 25 agi 2h ench", kind = "buyer", recipes = { "Enchant 2H Weapon - Agility" }, confidence = "high" },
  { "LF +15 agility weapon", kind = "buyer", recipes = { "Enchant Weapon - Agility" }, confidence = "high" },
  { "WTB +7 agi gloves", kind = "buyer", recipes = { "Enchant Gloves - Agility" }, confidence = "high" },
  { "LF greater stats chest enchant", kind = "buyer", recipes = { "Enchant Chest - Greater Stats" }, confidence = "high" },
  { "lf +4 stats chest, tip", kind = "buyer", recipes = { "Enchant Chest - Greater Stats" }, tip = true },
  { "LF fiery weapon enchant, 5g tip", kind = "buyer", recipes = { "Enchant Weapon - Fiery Weapon" }, offerCopper = 50000, tip = true },
  { "anyone selling crusader?", kind = "buyer", recipes = { "Enchant Weapon - Crusader" } },
  { "any enchanter can do minor speed boots?", kind = "buyer", recipes = { "Enchant Boots - Minor Speed" }, confidence = "high" },
  { "LF ench boots speed", kind = "buyer", recipes = { "Enchant Boots - Speed" }, confidence = "medium" }, -- Minor Speed is also boots speed,
  { "LF enchanter spell power weapon", kind = "buyer", recipes = { "Enchant Weapon - Spell Power" }, confidence = "high" },
  { "LF healing power weapon enchant no mats", kind = "buyer", recipes = { "Enchant Weapon - Healing Power" }, materials = "enchanter" },
  { "LF someone to do mp5 bracers", kind = "buyer", recipes = { "Enchant Bracer - Mana Regeneration" }, confidence = "high" },
  { "lf crus", kind = "buyer", recipes = { "Enchant Weapon - Crusader" } },
  { "LF grand crusader", kind = "buyer", recipes = { "Enchant Weapon - Grand Crusader" }, confidence = "high" },
  { "LF enchanter 70 armor cloak", kind = "buyer", recipes = { "Enchant Cloak - Superior Defense" }, confidence = "high" },
  { "LF ench +5 str neck", kind = "buyer", recipes = { "Enchant Necklace - Strength" }, confidence = "high" },
  { "WTB 10 int chest w/ mats", kind = "buyer", recipes = { "Enchant Chest - Major Intellect" }, materials = "customer" },
  { "LF 1% dodge cloak", kind = "buyer", recipes = { "Enchant Cloak - Dodge" }, confidence = "high" },
  { "can someone put icy chill on my weapon", kind = "buyer", recipes = { "Enchant Weapon - Icy Chill" } },

  -- Buyers naming several enchants
  { "WTB neck sp + boots speed", kind = "buyer", recipes = { "Enchant Necklace - Spell Power", "Enchant Boots - Speed" } },
  { "LF enchanter: crusader, +7 agi gloves and 9 stam bracer", kind = "buyer",
    recipes = { "Enchant Weapon - Crusader", "Enchant Gloves - Agility", "Enchant Bracer - Superior Stamina" } },

  -- Buyers who don't name an enchant
  { "LF ench", kind = "buyer", unresolved = true, recipes = {} },
  { "LF enchanter, pst", kind = "buyer", unresolved = true, recipes = {} },
  { "LF enchanter for my bracers", kind = "buyer", unresolved = true, recipes = {} },

  -- Requests with a size that doesn't settle it
  { "LF stam bracers", kind = "buyer", confidence = "medium", recipes = { "Enchant Bracer - Superior Stamina" } },

  -- Enchanters advertising
  { "LFW ench 300 crusader fiery", kind = "seller" },
  { "Enchanter LF work, crusader, 9 stam bracer, 25 agi 2h, /w me", kind = "seller" },
  { "WTS enchants: crusader, fiery, 15 agi, 9 int bracers, tips only", kind = "seller" },
  { "Enchanter at your service, all enchants, your mats, tip only", kind = "seller" },

  -- Recipes, not services
  { "WTS crusader recipe", kind = "recipe_sale" },
  { "WTS |cffa335ee|Hitem:16252::::::::60:::::|h[Formula: Enchant Weapon - Crusader]|h|r 400g", kind = "recipe_sale" },
  { "WTB formula: enchant boots - greater agility", kind = "recipe_wanted" },

  -- Links name the enchant exactly
  { "LF |cffffd000|Henchant:20034|h[Enchant Weapon - Crusader]|h|r my mats", kind = "buyer", recipes = { "Enchant Weapon - Crusader" }, confidence = "high" },
  { "LF |cff71d5ff|Hspell:20011:0|h[Enchant Bracer - Superior Stamina]|h|r", kind = "buyer", recipes = { "Enchant Bracer - Superior Stamina" } },

  -- Nothing to do with enchanting (these must not become leads)
  { "LF tank for Barrow Deeps", kind = "none" },
  { "WTB [Large Brilliant Shard] 20g each", kind = "none" },
  { "LF2M BRD, need healer", kind = "none" },

  -- More of how people ask
  { "LFE crusader", kind = "buyer", recipes = { "Enchant Weapon - Crusader" } },
  { "wtb chanter for crusader", kind = "buyer", recipes = { "Enchant Weapon - Crusader" } },
  { "need someone to put crusader on my sword, tipping", kind = "buyer", recipes = { "Enchant Weapon - Crusader" }, tip = true },
  { "LF enchanter, need 9 stam on bracers and 7 agi on gloves, have mats", kind = "buyer",
    recipes = { "Enchant Bracer - Superior Stamina", "Enchant Gloves - Agility" }, materials = "customer" },
  { "any enchanters up for minor speed?", kind = "buyer", recipes = { "Enchant Boots - Minor Speed" } },

  -- Quantities
  { "LF crusader x2", kind = "buyer", recipes = { "Enchant Weapon - Crusader" }, quantities = { 2 } },
  { "LF 2x crusader my mats", kind = "buyer", recipes = { "Enchant Weapon - Crusader" }, quantities = { 2 } },
  { "LF crusader on both weapons", kind = "buyer", recipes = { "Enchant Weapon - Crusader" }, quantities = { 2 } },
  { "LF ench crusader both swords + 9 stam bracer", kind = "buyer",
    recipes = { "Enchant Weapon - Crusader", "Enchant Bracer - Superior Stamina" }, quantities = { 2, 1 } },
  { "LF +9 stam bracers", kind = "buyer", recipes = { "Enchant Bracer - Superior Stamina" }, quantities = { 1 } },
  { "LF +7 agi on a pair of gloves", kind = "buyer", recipes = { "Enchant Gloves - Agility" }, quantities = { 1 } },
  { "LF 25 agi two hand", kind = "buyer", recipes = { "Enchant 2H Weapon - Agility" }, quantities = { 1 } },
  -- Counts that must not be read ("both" about materials or the list; numbers that aren't counts)
  { "lf bracers 9 stam, gloves 7 agi, both my mats", kind = "buyer",
    recipes = { "Enchant Bracer - Superior Stamina", "Enchant Gloves - Agility" }, quantities = { 1, 1 } },
  { "LF both crusader and 15 agi on my weapons", kind = "buyer", quantities = { 1, 1 } },
  { "LF 15 agi x 2 hand", kind = "buyer", quantities = { 1 } },
  { "LF crusader, can pay 2 x 5g", kind = "buyer", recipes = { "Enchant Weapon - Crusader" }, quantities = { 1 } },
  { "need mongoose x2 and crusader", kind = "buyer", recipes = { "Enchant Weapon - Crusader" }, quantities = { 1 } },
  -- A count with a linked enchant
  { "LF |cffffd000|Henchant:20034|h[Enchant Weapon - Crusader]|h|r x2", kind = "buyer", recipes = { "Enchant Weapon - Crusader" }, quantities = { 2 } },
  { "LF |cffffd000|Henchant:20034|h[Enchant Weapon - Crusader]|h|r on both weapons", kind = "buyer", recipes = { "Enchant Weapon - Crusader" }, quantities = { 2 } },
  { "LF +9 stam on bracers x2", kind = "buyer", recipes = { "Enchant Bracer - Superior Stamina" }, quantities = { 2 } },
  { "LF crusader on my sword x2", kind = "buyer", recipes = { "Enchant Weapon - Crusader" }, quantities = { 2 } },
  { "lf 9 str bracers and 7 agi gloves, both", kind = "buyer", quantities = { 1, 1 } },
}
