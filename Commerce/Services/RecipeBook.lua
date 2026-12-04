-- Every profession's known recipes. The client only describes the profession whose window is open, so
-- each read is kept: recipes (what they use and make) account-wide, and which ones each character has
-- learned per profession. Pure Lua; the adapter does the reading.
--
-- A read: { id = skill line, name, learned = { recipe ids }, recipes = { [id] = recipe } }, where a recipe is
-- { name, profession, output = item id or nil (an enchant makes none), made = { fewest, most },
--   reagents = { { ids = { item ids that can fill the slot }, qty } } }.
local _, ns = ...
local RecipeBook = {}
RecipeBook.__index = RecipeBook
ns.RecipeBook = RecipeBook

--- `recipes`: the account-wide recipe table; `professions`: this character's [skill line] = { name, ids, t }.
function RecipeBook.new(recipes, professions)
  return setmetatable({ recipes = recipes, professions = professions }, RecipeBook)
end

--- Keeps a read. An empty list isn't kept: it nearly always means the client's data hasn't arrived.
--- Returns the number of learned recipes kept, or nil.
function RecipeBook:record(read, now)
  if not read or not read.id or not read.learned or #read.learned == 0 then return nil end
  for id, recipe in pairs(read.recipes or {}) do
    recipe.profession = recipe.profession or read.id
    self.recipes[id] = recipe
  end
  local ids = {}
  for _, id in ipairs(read.learned) do table.insert(ids, id) end
  table.sort(ids)
  self.professions[read.id] = { name = read.name, ids = ids, t = now }
  return #ids
end

function RecipeBook:recipe(id)
  local r = self.recipes[id]
  if r then r.id = id end
  return r
end

--- This character's known recipes that have been read, each { recipe, profession name }.
function RecipeBook:known()
  local list, seen = {}, {}
  for _, skillLine in ipairs(ns.Util.sortedKeys(self.professions)) do
    local p = self.professions[skillLine]
    for _, id in ipairs(p.ids or {}) do
      local recipe = self:recipe(id)
      if recipe and not seen[id] then
        seen[id] = true
        table.insert(list, { recipe = recipe, profession = p.name })
      end
    end
  end
  return list
end

--- Professions read so far: { id, name, count, t }, by name.
function RecipeBook:read()
  local list = {}
  for id, p in pairs(self.professions) do
    table.insert(list, { id = id, name = p.name, count = #(p.ids or {}), t = p.t })
  end
  table.sort(list, function(a, b) return tostring(a.name) < tostring(b.name) end)
  return list
end

--- Of the character's professions (the spellbook's { id, name } list), those never read, in its order.
--- Gathering professions have no window to read and aren't asked about (Mining has one: smelting).
local GATHERING = { [182] = true, [393] = true, [356] = true } -- herbalism, skinning, fishing

function RecipeBook:unread(professions)
  local list = {}
  for _, p in ipairs(professions or {}) do
    if not self.professions[p.id] and not GATHERING[p.id] then table.insert(list, p) end
  end
  return list
end
