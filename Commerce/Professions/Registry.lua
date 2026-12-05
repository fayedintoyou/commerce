-- The professions Commerce can sell. Each brings a catalog (generated), a vocabulary (how chat names its
-- recipes), and gets an index and a parser built from them. Only Enchanting so far.
local _, ns = ...
local Registry = {}
ns.Registry = Registry

local built = {}

function Registry.get(id)
  if built[id] then return built[id] end
  local catalog, vocabulary = ns.Catalogs[id], ns.Vocabularies[id]
  if not catalog or not vocabulary then return nil end
  local index = ns.RecipeIndex.new(catalog, vocabulary)
  -- The chat parser belongs to the services area; without that area there's no parser.
  local parser = ns.ChatParser and ns.ChatParser.new(index) or nil
  built[id] = { id = id, catalog = catalog, vocabulary = vocabulary, index = index, parser = parser }
  return built[id]
end
