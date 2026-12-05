-- How players write about enchants in chat: slot words, effect words and their shorthand.
-- The chat parser reads requests through this table. When a request is misread, add the missing words
-- here and add the message to tests/services/fixtures/chat.lua.
local _, ns = ...
ns.Vocabularies = ns.Vocabularies or {}

local V = {}
ns.Vocabularies.enchanting = V

-- Words that name the item being enchanted. "weapon" also allows a two-hander (see weaponSlots).
V.slots = {
  bracer = "bracer", bracers = "bracer", wrist = "bracer", wrists = "bracer", bracelet = "bracer", bracelets = "bracer",
  chest = "chest", robe = "chest", ["chest piece"] = "chest",
  cloak = "cloak", cape = "cloak", back = "cloak",
  boots = "boots", boot = "boots", feet = "boots",
  gloves = "gloves", glove = "gloves", hands = "gloves", gauntlets = "gloves",
  shield = "shield",
  weapon = "weapon", wep = "weapon", weap = "weapon", wpn = "weapon", ["1h"] = "weapon", mh = "weapon",
  ["main hand"] = "weapon", mainhand = "weapon", ["one hand"] = "weapon", dagger = "weapon", sword = "weapon",
  mace = "weapon", axe = "weapon",
  ["2h"] = "2h", ["2hand"] = "2h", ["2 hand"] = "2h", ["two hand"] = "2h", ["2hander"] = "2h", ["two hander"] = "2h",
  ["2h weapon"] = "2h", ["two handed"] = "2h", ["2 handed"] = "2h", staff = "2h",
  offhand = "offhand", ["off hand"] = "offhand", oh = "offhand",
  neck = "neck", necklace = "neck", ammy = "neck", amulet = "neck", necky = "neck",
}

-- A request for a "weapon" enchant may be for either kind of weapon; a one-hander is the likelier reading.
V.weaponSlots = { weapon = { "weapon", "2h" } }

-- Grades in enchant names. Players use them ("greater stats chest") as often as numbers ("+4 stats").
V.tiers = {
  minor = "minor", lesser = "lesser", greater = "greater", superior = "superior", major = "major",
  mighty = "mighty", excellent = "excellent",
}

-- Shorthand for effects, to the stem a recipe's effect is reduced to (see effectStems).
V.effects = {
  stam = "stamina", sta = "stamina", stamina = "stamina", stm = "stamina",
  agi = "agility", agil = "agility", agility = "agility",
  str = "strength", stre = "strength", strength = "strength",
  int = "intellect", intel = "intellect", intellect = "intellect", inte = "intellect",
  spi = "spirit", spirit = "spirit", spr = "spirit",
  stats = "stats", stat = "stats", ["all stats"] = "stats", ["all stat"] = "stats",
  def = "defense", defense = "defense", defence = "defense", deflect = "defense", deflection = "defense",
  armor = "armor", armour = "armor", protection = "armor",
  dmg = "damage", damage = "damage", impact = "damage", striking = "damage", ["weapon damage"] = "damage",
  sp = "spellpower", spellpower = "spellpower", ["spell power"] = "spellpower", ["spell dmg"] = "spellpower",
  ["spell damage"] = "spellpower", spelldmg = "spellpower", spellblasting = "spellpower",
  healing = "healing", heal = "healing", heals = "healing", ["healing power"] = "healing",
  mp5 = "mp5", ["mana regen"] = "mp5", ["mana regeneration"] = "mp5", regen = "mp5",
  speed = "speed", ms = "speed", ["run speed"] = "speed", runspeed = "speed", ["movement speed"] = "speed",
  ["move speed"] = "speed",
  resist = "resistance", resistance = "resistance", resistances = "resistance", ["all res"] = "resistance",
  ["all resist"] = "resistance", ["all resistance"] = "resistance",
  ["fire res"] = "fire resistance", ["fire resist"] = "fire resistance", ["fire resistance"] = "fire resistance",
  fr = "fire resistance",
  ["nature res"] = "nature resistance", ["nature resist"] = "nature resistance",
  ["nature resistance"] = "nature resistance", nr = "nature resistance",
  ["frost res"] = "frost resistance", ["frost resist"] = "frost resistance", ["frost resistance"] = "frost resistance",
  ["shadow res"] = "shadow resistance", ["shadow resist"] = "shadow resistance",
  ["shadow resistance"] = "shadow resistance",
  haste = "haste", crit = "critical strike", ["critical strike"] = "critical strike",
  dodge = "dodge", threat = "threat", subtlety = "subtlety", stealth = "stealth", block = "block",
  ["fire power"] = "fire power", ["fire dmg"] = "fire power", ["frost power"] = "frost power",
  ["frost dmg"] = "frost power", ["shadow power"] = "shadow power", ["shadow dmg"] = "shadow power",
  ["holy power"] = "holy power", ["arcane power"] = "arcane power", ["nature power"] = "natural power",
  ["natural power"] = "natural power",
  crusader = "crusader", crus = "crusader", crusa = "crusader", crussader = "crusader", crusador = "crusader",
  ["grand crusader"] = "grand crusader", ["grand crus"] = "grand crusader",
  ["grand sorcerer"] = "grand sorcerer", ["grand arcanist"] = "grand arcanist",
  ["grand inquisitor"] = "grand inquisitor",
  fiery = "fiery", ["fiery weapon"] = "fiery", ["icy chill"] = "icy chill", icy = "icy chill",
  lifesteal = "lifestealing", lifestealing = "lifestealing", unholy = "unholy",
  demonslaying = "demonslaying", demonslayer = "demonslaying",
  beastslayer = "beastslayer", beastslaying = "beastslayer", ["elemental slayer"] = "elemental slayer",
  ["winters might"] = "winter's might", ["winter's might"] = "winter's might",
  mining = "mining", herbalism = "herbalism", herb = "herbalism", fishing = "fishing", skinning = "skinning",
  riding = "riding skill", ["riding skill"] = "riding skill", ["mount speed"] = "riding skill",
  absorption = "absorption", absorb = "absorption",
  insight = "insight", recovery = "recovery", revelation = "revelation", dismantle = "dismantle",
  ["law of nature"] = "law of nature", wisdom = "wisdom", retricutioner = "retricutioner",
  ["lotus claw"] = "lotus claw", lotus = "lotus claw",
}

-- Reduces a recipe's effect ("Superior Stamina", "Fiery Weapon") to the stems a request can name.
-- Grades are dropped so "+9 stam" and "superior stam" both reach Superior Stamina.
local stemOverrides = {
  ["deflect"] = { "defense" }, ["deflection"] = { "defense" },
  ["defense"] = { "armor", "defense" }, -- the cloak's Defense enchants add armor; players say "def cloak"
  ["protection"] = { "armor" },
  ["impact"] = { "damage" }, ["striking"] = { "damage" },
  ["spell power"] = { "spellpower" }, ["spellpower"] = { "spellpower" }, ["spellblasting"] = { "spellpower" },
  ["healing power"] = { "healing" },
  ["mana regeneration"] = { "mp5" },
  ["fiery weapon"] = { "fiery" }, ["unholy weapon"] = { "unholy" },
  ["advanced mining"] = { "mining" }, ["advanced herbalism"] = { "herbalism" }, ["advanced skinning"] = { "skinning" },
}

function V.effectStems(effect)
  local e = effect:lower()
  for tier in pairs(V.tiers) do
    e = e:gsub("^" .. tier .. " ", "")
  end
  return stemOverrides[e] or { e }
end

function V.effectTier(effect)
  local first = effect:lower():match("^(%a+) ")
  return first and V.tiers[first] or nil
end

-- What the buyer says about materials.
V.customerMats = {
  ["my mats"] = true, ["own mats"] = true, ["have mats"] = true, ["got mats"] = true, ["with mats"] = true,
  ["w mats"] = true, ["mats ready"] = true, ["have the mats"] = true, ["have all mats"] = true,
  ["i have mats"] = true, ["my own mats"] = true, ["bringing mats"] = true, ["mats in hand"] = true,
  ["have mat"] = true, ["my mat"] = true,
}
V.sellerMats = {
  ["no mats"] = true, ["your mats"] = true, ["ur mats"] = true, ["need mats"] = true, ["without mats"] = true,
  ["dont have mats"] = true, ["don't have mats"] = true, ["no mat"] = true, ["you supply mats"] = true,
  ["u supply mats"] = true, ["mats included"] = true, ["w o mats"] = true,
}

-- Words that mean an enchanter is wanted even when no enchant is named ("LF ench").
V.professionWords = {
  ench = true, enchanter = true, enchant = true, enchants = true, enchanting = true, enchanters = true,
  enchanted = false, enchantment = true, enchantments = true, chanter = true, ["ench's"] = true, enchs = true,
}

-- Recipe items: "WTS Formula: Enchant Weapon - Crusader" sells the recipe, not the service.
V.recipeWords = { formula = true, formulas = true, recipe = true, recipes = true, fml = true, schematic = true }
