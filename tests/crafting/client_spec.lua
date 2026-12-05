-- The crafting area in a fake client (tests/support/fake_client.lua): merchants, profession windows, the
-- Recipes window, prices and tooltips.
local fakeClient = require("support.fake_client")

describe("in a fake client", function()
  local VIAL, DUST, ESSENCE, POTION, SHIRT, BRACERS, GLIMMER = 3371, 10940, 10938, 2454, 2575, 6000, 11084
  local ELIXIR, BRACER_RECIPE = 2330, 9000

  -- An Alchemy window open on two recipes, and a Tailoring recipe that makes gear.
  local function alchemyOpen(G)
    G.itemDetails = {
      [VIAL] = { name = "Empty Vial", sellPrice = 1 }, [DUST] = { name = "Strange Dust", sellPrice = 25 },
      [ESSENCE] = { name = "Lesser Magic Essence", sellPrice = 80 }, [POTION] = { name = "Elixir of Lion's Strength", sellPrice = 300 },
      [BRACERS] = { name = "Greenweave Bracers", sellPrice = 900, classId = 4, quality = 3, itemLevel = 28 },
      [GLIMMER] = { name = "Large Glimmering Shard", sellPrice = 0 },
    }
    G.auctionPrices = { [DUST] = 100, [ESSENCE] = 300, [POTION] = 1000, [GLIMMER] = 2000 }
    local schematics = {
      [ELIXIR] = { outputItemID = POTION, quantityMin = 1, quantityMax = 1, reagentSlotSchematics = {
        { quantityRequired = 1, reagents = { { itemID = VIAL } } },
        { quantityRequired = 2, reagents = { { itemID = DUST } } },
        { quantityRequired = 1, reagents = { { itemID = ESSENCE } } } } },
      [2331] = { outputItemID = POTION, quantityMin = 1, reagentSlotSchematics = {
        { quantityRequired = 5, reagents = { { itemID = ESSENCE } } } } },
    }
    local api = G.C_TradeSkillUI
    api.GetBaseProfessionInfo = function() return { professionID = 171, professionName = "Alchemy" } end
    api.GetAllRecipeIDs = function() return { ELIXIR, 2331, 2332 } end
    api.GetRecipeInfo = function(id) return { name = id == ELIXIR and "Elixir of Lion's Strength" or ("Recipe " .. id), learned = id ~= 2332 } end
    api.GetRecipeSchematic = function(id) return schematics[id] end
    G.spellbook = { { 171, "Alchemy" }, { 197, "Tailoring" } }
    return schematics
  end

  it("learns vendor prices at a merchant, per item in a pack", function()
    local G, a, calls, fire = fakeClient()
    fire("ADDON_LOADED", "Commerce")
    fire("PLAYER_LOGIN")
    G.merchant = { { VIAL, 170, 5 }, { DUST, 0, 1 } } -- the second isn't for sale for money
    fire("MERCHANT_SHOW")
    fire("MERCHANT_UPDATE")
    eq(a.app.prices:vendor(VIAL), 34)
    eq(a.app.db.vendorPrices[DUST], nil)
    eq(calls.prints[#calls.prints], "|cffd8b25bCommerce|r Learned 1 vendor price here.", "said once per visit")
  end)

  it("reads the open profession, and shows profit lines under the selected recipe", function()
    local G, a, calls, fire = fakeClient()
    fire("ADDON_LOADED", "Commerce")
    fire("PLAYER_LOGIN")
    alchemyOpen(G)
    G.merchant = { { VIAL, 170, 5 } }
    fire("MERCHANT_SHOW")
    fire("TRADE_SKILL_SHOW")
    G.runLater()
    local alchemy = a.app.character.professions[171]
    eq({ alchemy.name, alchemy.ids }, { "Alchemy", { ELIXIR, 2331 } }, "only learned recipes")
    eq(G.CommerceDB.recipes[ELIXIR].reagents[2], { ids = { DUST }, qty = 2 })

    -- Blizzard_Professions loads; a recipe is selected.
    local reagents = setmetatable({ GetBottom = function() return 100 end, IsShown = function() return true end }, { __index = G.UIParent })
    local form = setmetatable({ Reagents = reagents, OptionalReagents = reagents, Init = function() end,
      GetRecipeInfo = function() return { recipeID = ELIXIR } end, IsVisible = function() return true end },
      { __index = G.UIParent })
    G.ProfessionsFrame = { CraftingPage = { SchematicForm = form } }
    fire("ADDON_LOADED", "Blizzard_Professions")
    form:Init()
    G.runLater()
    local block = a.CraftBlock
    truthy(block.block.shown, "the block shows")
    -- Cost: 34 + 200 + 300 = 534. Vendor 300 - 534; auction 950 - 534.
    eq(block.shown[1], "Profit: vendor |cffe06c6c-2s 34c|r  ·  auction |cff7fd27f4s 16c|r")
    eq(block.shown[2], "Buy below|cff9d9d9d (auction)|r: Strange Dust 3s 8c, Lesser Magic Essence 7s 16c")
    block.block.scripts.OnEnter(block.block) -- the breakdown tooltip builds without an error

    G.SlashCmdList.COMMERCE("block")
    form:Init()
    G.runLater()
    truthy(not block.block.shown, "/cm block hides it")
  end)

  it("ranks known recipes in the Recipes window, opens one on a click, and reads the next profession", function()
    local G, a, calls, fire = fakeClient()
    fire("ADDON_LOADED", "Commerce")
    fire("PLAYER_LOGIN")
    alchemyOpen(G)
    G.merchant = { { VIAL, 170, 5 } }
    fire("MERCHANT_SHOW")
    fire("TRADE_SKILL_SHOW")
    G.runLater()
    G.SlashCmdList.COMMERCE("recipes")
    local r = a.Recipes
    truthy(r.frame.shown, "window shown")
    local result = function(row) return rawget(row, "result") end
    eq(result(r.rows[1]).id, ELIXIR, "the Elixir earns most")
    eq(result(r.rows[2]).id, 2331)
    eq(result(r.rows[3]), nil)
    r.rows[1].scripts.OnClick(r.rows[1])
    eq(calls.openedRecipes, { ELIXIR })
    r.rows[1].scripts.OnEnter(r.rows[1])
    r.sortButtons.vendor.scripts.OnClick(r.sortButtons.vendor)
    eq(r.sort, "vendor")

    r.readButton.scripts.OnClick(r.readButton)
    eq(calls.openedProfessions, { 197 }, "Tailoring is next")
    -- Tailoring opens and is read.
    G.C_TradeSkillUI.GetBaseProfessionInfo = function() return { professionID = 197, professionName = "Tailoring" } end
    G.C_TradeSkillUI.GetAllRecipeIDs = function() return { BRACER_RECIPE } end
    G.C_TradeSkillUI.GetRecipeSchematic = function() return { outputItemID = BRACERS, quantityMin = 1,
      reagentSlotSchematics = { { quantityRequired = 2, reagents = { { itemID = DUST } } } } } end
    fire("TRADE_SKILL_LIST_UPDATE")
    G.runLater()
    eq(#a.app.recipeBook:known(), 3)
    r.readButton.scripts.OnClick(r.readButton)
    eq(calls.openedProfessions, { 197 }, "nothing left to open")
    truthy(calls.prints[#calls.prints]:find("Every profession is read: Alchemy, Tailoring", 1, true), "says so")
    local bracers = a.app.crafts:analyse(a.app.recipeBook:recipe(BRACER_RECIPE))
    eq(bracers.disenchant.auction, 1900, "gear made shows its disenchant value")
  end)

  it("sets a price, the auction cut and the settings from /cm", function()
    local G, a, calls, fire = fakeClient()
    fire("ADDON_LOADED", "Commerce")
    fire("PLAYER_LOGIN")
    alchemyOpen(G)
    G.SlashCmdList.COMMERCE("price |cffffffff|Hitem:10940::|h[Strange Dust]|h|r 1s 50c")
    eq(a.app.prices:override(DUST), 150)
    eq(a.Crafting.enchantCost(a.app, 7457), 300, "an enchant's own materials: 2 Strange Dust at your price")
    G.SlashCmdList.COMMERCE("price 10940 clear")
    eq(a.app.prices:override(DUST), nil)
    eq(a.Crafting.enchantCost(a.app, 7457), 200, "back to the auction price")
    eq(a.app:materialsCost(7457), 200, "orders price the enchanter's own materials with it")
    eq(a.Crafting.enchantCost(a.app, 20034), nil, "Crusader's materials have no price: unknown")
    G.SlashCmdList.COMMERCE("cut 15")
    eq(a.app.prices:cut(), 0.15)
    truthy(a.Minimap.button.shown, "the minimap button is on by default")
    G.SlashCmdList.COMMERCE("minimap")
    truthy(not a.Minimap.button.shown, "and hides")
    a.Minimap.button.scripts.OnClick(a.Minimap.button, "LeftButton")
    truthy(a.Recipes.frame.shown, "left-click opens Recipes")
    for _, c in ipairs({ "help", "price", "price 99999", "de", "de 6000", "read", "detooltip", "recipes" }) do
      G.SlashCmdList.COMMERCE(c)
    end
  end)

  it("adds a disenchant value and verdict to gear tooltips, when turned on", function()
    local G, a, _, fire = fakeClient()
    fire("ADDON_LOADED", "Commerce")
    fire("PLAYER_LOGIN")
    alchemyOpen(G)
    local lines = {}
    local tooltip = setmetatable({ AddLine = function(_, text) table.insert(lines, text) end }, { __index = G.GameTooltip })
    G.GameTooltip = tooltip
    G.itemTooltipHook(tooltip, { id = BRACERS })
    eq(lines, {}, "off by default")
    G.SlashCmdList.COMMERCE("detooltip")
    G.itemTooltipHook(tooltip, { id = BRACERS })
    eq(lines, { "Disenchant: 19s at auction, 0c to a vendor", "Best: disenchant (19s)" })
    lines = {}
    G.itemTooltipHook(tooltip, { id = POTION })
    eq(lines, {}, "a potion can't be disenchanted")
  end)

  it("refreshes prices when Auctionator finishes a scan", function()
    local G, a, _, fire = fakeClient()
    fire("ADDON_LOADED", "Commerce")
    fire("PLAYER_LOGIN")
    local refreshed = false
    a.app.bus:on("PricesChanged", function() refreshed = true end)
    G.auctionatorScanned()
    truthy(refreshed, "told")
  end)
end)
