local enchanting = ns.Registry.get("enchanting")
local parser, index = enchanting.parser, enchanting.index
local fixtures = dofile("tests/services/fixtures/chat.lua")

local function names(obs)
  local list = {}
  for _, r in ipairs(obs.requests) do
    if r.recipeId then table.insert(list, index:get(r.recipeId).name) end
  end
  table.sort(list)
  return list
end

describe("the chat parser reads", function()
  for _, f in ipairs(fixtures) do
    it(string.format("%q", f[1]), function()
      local obs = parser:parse(f[1])
      eq(obs.kind, f.kind, "kind")
      if f.recipes then
        local want = {}
        for _, n in ipairs(f.recipes) do table.insert(want, n) end
        table.sort(want)
        eq(names(obs), want, "enchants")
      end
      if f.materials then eq(obs.materials, f.materials, "materials") end
      if f.confidence then eq(obs.confidence, f.confidence, "confidence") end
      if f.unresolved ~= nil then eq(obs.unresolved == true, f.unresolved, "unresolved") end
      if f.tip ~= nil then eq(obs.tip, f.tip, "tip") end
      if f.offerCopper then eq(obs.offerCopper, f.offerCopper, "offer") end
      if f.quantities then
        local q = {}
        for _, r in ipairs(obs.requests) do table.insert(q, r.quantity or 1) end
        eq(q, f.quantities, "quantities")
      end
    end)
  end
end)

describe("the catalog", function()
  it("has every enchant's slot and a size for stat enchants", function()
    local enchants, sized = 0, 0
    for _, r in ipairs(enchanting.catalog.recipes) do
      if r.slot then
        enchants = enchants + 1
        if r.amount then sized = sized + 1 end
      end
    end
    truthy(enchants >= 170, "at least 170 enchants (" .. enchants .. ")")
    truthy(sized >= enchants - 15, "nearly all have a size (" .. sized .. " of " .. enchants .. ")")
  end)

  it("names the reagents enchants take", function()
    for _, r in ipairs(enchanting.catalog.recipes) do
      for _, reagent in ipairs(r.reagents) do
        truthy(enchanting.catalog.items[reagent[1]], r.name .. " reagent " .. reagent[1] .. " has a name")
      end
    end
  end)
end)
