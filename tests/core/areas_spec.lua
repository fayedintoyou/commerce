-- Areas are optional: the addon loads and runs with one left out of the load list, and what it would have
-- provided is simply missing.
local fakeClient = require("support.fake_client")

describe("in a fake client, with an area left out", function()
  it("runs without the crafting area: orders work, a materials cost is unknown", function()
    local G, a, calls, fire = fakeClient({ without = { "^Areas/Crafting/" } })
    fire("ADDON_LOADED", "Commerce")
    fire("PLAYER_LOGIN")
    eq(a.Crafting, nil, "nothing of crafting loaded")
    eq(G.CommerceDB.schema, { core = 0, services = 0 })
    eq(G.CommerceDB.settings.auctionCut, nil, "its settings aren't there")
    eq(a.app.marketData.priceOverrides, nil, "nor its tables")
    eq(a.app:materialsCost(7457), nil, "nobody provides the cost: unknown")

    fire("CHAT_MSG_CHANNEL", "LF ench crusader your mats", "Grimwalker-LavaLash", "", "", "", "", 0, 2, "Trade")
    G.SlashCmdList.COMMERCE("")
    local order = a.app:orderFromLead(a.app.leads:open()[1])
    eq(a.app.orders:quote(order).total, nil, "a quote with the enchanter's materials stays unknown")
    for _, event in ipairs({ "TRADE_SKILL_SHOW", "MERCHANT_SHOW", "GET_ITEM_INFO_RECEIVED" }) do fire(event) end

    calls.prints = {}
    G.SlashCmdList.COMMERCE("recipes") -- not a command now: the help, without crafting's lines
    eq(calls.prints[1], "|cffd8b25bCommerce|r /cm — show or hide the live feed")
    eq(calls.prints[#calls.prints], "|cffd8b25bCommerce|r /cm test [message] — try a chat line")
    for _, line in ipairs(calls.prints) do truthy(not line:find("/cm recipes", 1, true), "no crafting help") end

    local button = a.Minimap.button
    button.scripts.OnClick(button, "LeftButton") -- nothing registered for it: no error
    button.scripts.OnEnter(button)
    a.Live:hide()
    button.scripts.OnClick(button, "RightButton")
    truthy(a.Live:isShown(), "right-click still opens the feed")
  end)

  it("runs without the services area: crafting works alone", function()
    local G, a, calls, fire = fakeClient({ without = { "^Areas/Services/" } })
    fire("ADDON_LOADED", "Commerce")
    fire("PLAYER_LOGIN")
    eq(a.Live, nil, "nothing of services loaded")
    eq(G.CommerceDB.schema, { core = 0, crafting = 0 })
    G.auctionPrices = { [10940] = 100 }
    eq(a.Crafting.enchantCost(a.app, 7457), 200)
    G.merchant = { { 3371, 170, 5 } }
    fire("MERCHANT_SHOW")
    eq(a.app.prices:vendor(3371), 34)
    for _, event in ipairs({ "CHAT_MSG_CHANNEL", "TRADE_SHOW", "PLAYER_LOGOUT" }) do fire(event, "LF ench crusader", "Someone") end
    G.SlashCmdList.COMMERCE("recipes")
    truthy(a.Recipes.frame.shown, "the Recipes window opens")
    calls.prints = {}
    G.SlashCmdList.COMMERCE("") -- the feed isn't there: the help
    eq(calls.prints[1], "|cffd8b25bCommerce|r /cm recipes — your recipes ranked by profit; /cm read — read the next profession")
    local button = a.Minimap.button
    button.scripts.OnClick(button, "RightButton")
    a.Recipes.frame.shown = false
    button.scripts.OnClick(button, "LeftButton")
    truthy(a.Recipes.frame.shown, "left-click still opens Recipes")
  end)

  it("with every area loaded, each registered what the addon had before", function()
    local G, a, calls, fire = fakeClient()
    fire("ADDON_LOADED", "Commerce")
    fire("PLAYER_LOGIN")
    eq(G.CommerceDB.schema, { core = 0, services = 0, crafting = 0 })
    local names = {}
    for _, area in ipairs(a.Modules.areas) do table.insert(names, area.name) end
    eq(names, { "core", "services", "crafting" })
    local words = {}
    for word in pairs(a.Modules.commands) do table.insert(words, word) end
    table.sort(words)
    eq(words, { "", "ad", "advert", "autoinvite", "available", "away", "block", "book", "busy", "customers", "cut", "de",
      "detooltip", "fee", "fees", "guild", "known", "ledger", "link", "live", "manual", "market", "mats", "minimap",
      "note", "orders", "pin", "price", "read", "recipes", "sound", "sync", "test", "thanks", "unignore", "whisper" })
    calls.prints = {}
    G.SlashCmdList.COMMERCE("help")
    eq(#calls.prints, 21, "the help is as long as it was")
    local tabs = {}
    for _, tab in ipairs(a.Modules:tabs()) do table.insert(tabs, tab.id) end
    eq(tabs, { "leads", "orders", "advert" })
    eq(a.Modules:events(), { "ADDON_LOADED", "CHAT_MSG_CHANNEL", "CHAT_MSG_GUILD", "CHAT_MSG_SAY", "CHAT_MSG_WHISPER",
      "CHAT_MSG_YELL", "GET_ITEM_INFO_RECEIVED", "MERCHANT_SHOW", "MERCHANT_UPDATE", "NEW_RECIPE_LEARNED", "PLAYER_ENTERING_WORLD",
      "PLAYER_LOGOUT", "TRADE_ACCEPT_UPDATE", "TRADE_CLOSED", "TRADE_MONEY_CHANGED", "TRADE_PLAYER_ITEM_CHANGED", "TRADE_SHOW",
      "TRADE_SKILL_DATA_SOURCE_CHANGED", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_SHOW", "TRADE_TARGET_ITEM_CHANGED", "TRADE_UPDATE",
      "UI_INFO_MESSAGE", "UNIT_SPELLCAST_SUCCEEDED", "ZONE_CHANGED_NEW_AREA" })
  end)
end)
