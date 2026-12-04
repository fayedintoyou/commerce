-- Runs the whole addon against a fake game client: every file in .toc order, login, chat, the live feed's
-- buttons and the /cm commands. It catches wiring mistakes (nil calls, wrong arguments) before the game does;
-- the real client still has to be checked by hand (docs/platform.md).

local function fakeClient()
  local G = setmetatable({}, { __index = _G })
  local calls = { whispers = {}, invites = {}, prints = {}, sounds = 0 }
  local frames = {}

  local function widget()
    local w = { scripts = {}, shown = true, events = {} }
    return setmetatable(w, { __index = function(t, k)
      if k == "SetScript" then return function(self, name, fn) self.scripts[name] = fn end end
      if k == "RegisterEvent" then return function(self, e) self.events[e] = true end end
      if k == "UnregisterEvent" then return function(self, e) self.events[e] = nil end end
      if k == "Show" then return function(self) self.shown = true end end
      if k == "Hide" then return function(self) self.shown = false end end
      if k == "IsShown" then return function(self) return self.shown end end
      if k == "SetShown" then return function(self, v) self.shown = v end end
      if k == "CreateFontString" then return function() return widget() end end
      if k == "GetPoint" then return function() return "CENTER", nil, "CENTER", 0, 0 end end
      return function() end
    end })
  end

  G.CreateFrame = function() local f = widget() table.insert(frames, f) return f end
  G.UIParent = widget()
  G.GameTooltip = widget()
  G.GameTooltip_Hide = function() end
  G.time = function() return G.clock end
  G.clock = 1000000
  G.GetRealmName = function() return "Lava Lash" end
  G.GetNormalizedRealmName = function() return "LavaLash" end
  G.UnitFactionGroup = function() return "Horde" end
  G.IsInInstance = function() return G.instance end
  G.IsShiftKeyDown = function() return false end
  calls.later = {}
  G.C_Timer = { NewTicker = function() end, After = function(_, fn) table.insert(calls.later, fn) end }
  G.runLater = function() local fns = calls.later calls.later = {} for _, fn in ipairs(fns) do fn() end end
  G.C_ChatInfo = { SendChatMessage = function(msg, kind, _, target) table.insert(calls.whispers, { target, msg, kind }) end }
  G.C_PartyInfo = { InviteUnit = function(name) table.insert(calls.invites, name) end }
  G.PlaySound = function() calls.sounds = calls.sounds + 1 end
  G.SOUNDKIT = { TELL_MESSAGE = 3081 }
  G.print = function(msg) table.insert(calls.prints, msg) end
  G.SlashCmdList = {}
  calls.crafted, calls.tradeClicks = {}, {}
  G.C_TradeSkillUI = {
    GetBaseProfessionInfo = function() return { professionID = 333 } end,
    GetRecipeInfo = function(id) return { learned = id == 20034 or id == 13945 } end,
    CraftRecipe = function(id) table.insert(calls.crafted, id) end,
    GetRecipeLink = function(id) return "|cffffd000|Henchant:" .. id .. "|h[Enchant " .. id .. "]|h|r" end,
    GetTradeSkillListLink = function() return "|cffffd000|Htrade:Player-1:333|h[Enchanting]|h|r" end,
  }
  G.GetChannelList = function() return 1, "General - Orgrimmar", false, 3, "Tradehub", false, 2, "Trade - City", false end
  calls.chatBox = {}
  -- While a typed command runs, the chat box is still open and is cleared right after: anything inserted
  -- then is lost. That's modelled by G.typing.
  G.ChatEdit_InsertLink = function(text)
    if not G.typing then table.insert(calls.chatBox, text) end
    return true
  end
  G.typed = function(command) G.typing = true G.SlashCmdList.COMMERCE(command) G.typing = false end
  G.ClickTargetTradeButton = function(slot) table.insert(calls.tradeClicks, slot) end
  G.TRADE_ENCHANT_SLOT = 7
  G.ERR_TRADE_COMPLETE = "Trade complete."
  G.date = os.date
  -- The trade window: what the other side has put up.
  G.tradeWindow = { partner = nil, theirMoney = 0, theirItems = {} }
  G.UnitName = function(unit)
    if unit == "NPC" then return G.tradeWindow.partner end
    return "Faye"
  end
  G.GetTargetTradeMoney = function() return G.tradeWindow.theirMoney end
  G.GetPlayerTradeMoney = function() return 0 end
  G.GetTradeTargetItemLink = function(slot)
    local item = G.tradeWindow.theirItems[slot]
    return item and ("|cffffffff|Hitem:" .. item[1] .. "::::|h[x]|h|r")
  end
  G.GetTradeTargetItemInfo = function(slot)
    local item = G.tradeWindow.theirItems[slot]
    return "x", 0, item and item[2]
  end
  G.GetTradePlayerItemLink = function() return nil end

  local addonNs = {}
  for line in io.lines("Commerce/Commerce.toc") do
    local path = line:match("^%s*([^#%s][^%s]*%.lua)%s*$")
    if path then
      local chunk = assert(loadfile("Commerce/" .. path:gsub("\\", "/")))
      setfenv(chunk, G)
      chunk("Commerce", addonNs)
    end
  end
  local events = frames[1] -- Bootstrap's event frame is the first frame made at load
  local function fire(event, ...) events.scripts.OnEvent(events, event, ...) end
  return G, addonNs, calls, fire
end

describe("in a fake client", function()
  it("starts, finds a buyer in Trade, and the buttons whisper and invite", function()
    local G, a, calls, fire = fakeClient()
    fire("ADDON_LOADED", "Commerce")
    fire("PLAYER_LOGIN")
    eq(G.CommerceDB.schema, 3, "saved data made")
    truthy(a.app.character.known[20034], "Crusader read as known")

    fire("CHAT_MSG_CHANNEL", "LF ench crusader my mats", "Grimwalker-LavaLash", "", "2. Trade - City", "", "", 0, 2, "Trade")
    local leads = a.app.leads:open()
    eq(#leads, 1, "one lead")
    eq(leads[1].channel, "Trade")
    eq(calls.sounds, 1, "alerted")

    G.SlashCmdList.COMMERCE("") -- open the feed
    local live = a.Live
    truthy(live:isShown(), "feed shown")
    local buttons = live.rows[1].buttons -- Invite, Whisper, Order, Dismiss
    buttons[2].scripts.OnClick(buttons[2])
    eq(calls.whispers[1], { "Grimwalker-LavaLash", "Hi! I can do Weapon - Crusader. Want an invite?", "WHISPER" })
    buttons[1].scripts.OnClick(buttons[1])
    eq(calls.invites[1], "Grimwalker-LavaLash")
    eq(a.app.leads:open()[1].status, "invited")
  end)

  it("ignores its own messages, adverts, and anything while away", function()
    local G, a, _, fire = fakeClient()
    fire("ADDON_LOADED", "Commerce")
    fire("PLAYER_LOGIN")
    fire("CHAT_MSG_CHANNEL", "LF ench crusader", "Faye", "", "", "", "", 0, 2, "Trade")
    fire("CHAT_MSG_CHANNEL", "LFW ench 300 crusader fiery", "Seller", "", "", "", "", 0, 2, "Trade")
    G.SlashCmdList.COMMERCE("away")
    fire("CHAT_MSG_SAY", "LF ench crusader", "Someone")
    eq(#a.app.leads:open(), 0)
  end)

  it("skips chat that arrives secret inside an instance", function()
    local G, a, _, fire = fakeClient()
    G.issecretvalue = function(v) return v == "SECRET" end
    fire("ADDON_LOADED", "Commerce")
    fire("PLAYER_LOGIN")
    fire("CHAT_MSG_CHANNEL", "SECRET", "Someone", "", "", "", "", 0, 2, "Trade")
    eq(#a.app.leads:open(), 0)
  end)

  it("counts only time outside instances as watched", function()
    local G, a, _, fire = fakeClient()
    fire("ADDON_LOADED", "Commerce")
    fire("PLAYER_LOGIN")             -- watching from 1,000,000
    G.clock = G.clock + 1800
    G.instance = true
    fire("PLAYER_ENTERING_WORLD")    -- into a raid: stop
    G.clock = G.clock + 3600
    G.instance = false
    fire("PLAYER_ENTERING_WORLD")    -- back out: watching again
    G.clock = G.clock + 1800
    local _, hours = a.app.market:demand(G.clock, 86400)
    eq(hours, 1, "an hour watched out of two")
  end)

  it("answers every /cm command without an error", function()
    local G, _, calls, fire = fakeClient()
    fire("ADDON_LOADED", "Commerce")
    fire("PLAYER_LOGIN")
    for _, c in ipairs({ "help", "market", "market 30", "sync", "whisper", "whisper Hey, %s for you? 100% tips",
      "unignore Bob", "sound", "known", "test", "test LF 9 stam bracers", "busy", "guild", "manual", "available", "" }) do
      G.SlashCmdList.COMMERCE(c)
    end
    truthy(#calls.prints > 10, "printed")
  end)

  it("runs an order through a trade: auto order, enchant bar, payment, thanks", function()
    local G, a, calls, fire = fakeClient()
    fire("ADDON_LOADED", "Commerce")
    fire("PLAYER_LOGIN")
    G.SlashCmdList.COMMERCE("thanks on")
    fire("CHAT_MSG_CHANNEL", "LF ench crusader my mats", "Grimwalker", "", "", "", "", 0, 2, "Trade")

    G.tradeWindow.partner = "Grimwalker"
    fire("TRADE_SHOW")
    local order = a.app.orders:openFor("Grimwalker-LavaLash")
    truthy(order, "trading someone who asked starts their order")
    eq(a.app.leads:open()[1], nil, "their lead became the order")

    G.tradeWindow.theirItems = { { 14344, 4 }, { 12811, 2 } }
    fire("TRADE_TARGET_ITEM_CHANGED", 1)
    local bar = a.TradeBar
    truthy(bar.frame.shown, "trade bar shown")
    bar.buttons[1].scripts.OnClick(bar.buttons[1])
    eq(calls.crafted, { 20034 }, "cast Crusader")
    eq(calls.tradeClicks, { 7 }, "onto the will-not-be-traded slot")
    fire("UNIT_SPELLCAST_SUCCEEDED", "player", "cast-guid", 20034)

    G.tradeWindow.theirMoney = 70000
    fire("TRADE_MONEY_CHANGED")
    fire("TRADE_ACCEPT_UPDATE", 1, 1)
    G.tradeWindow = { partner = nil, theirMoney = 0, theirItems = {} } -- the window empties as it closes
    fire("UI_INFO_MESSAGE", 0, "Trade complete.")
    fire("TRADE_CLOSED")
    fire("TRADE_CLOSED") -- the game sends it twice

    eq(order.status, "completed")
    eq(order.paidCopper, 70000)
    eq(#a.app.marketData.transactions, 1)
    eq(calls.whispers[#calls.whispers], { "Grimwalker-LavaLash", "Thanks, enjoy your enchants!", "WHISPER" })
    truthy(not bar.frame.shown, "trade bar hidden")
    G.SlashCmdList.COMMERCE("ledger")
  end)

  it("whispers the materials still owed from the Orders tab", function()
    local G, a, calls, fire = fakeClient()
    fire("ADDON_LOADED", "Commerce")
    fire("PLAYER_LOGIN")
    fire("CHAT_MSG_CHANNEL", "LF ench crusader my mats", "Grimwalker", "", "", "", "", 0, 2, "Trade")
    G.SlashCmdList.COMMERCE("")
    local buttons = a.Live.rows[1].buttons
    buttons[3].scripts.OnClick(buttons[3]) -- Order
    eq(a.Live.tab, "orders")
    buttons = a.Live.rows[1].buttons      -- now Invite, Mats, Done, Cancel
    buttons[2].scripts.OnClick(buttons[2])
    eq(calls.whispers[1], { "Grimwalker-LavaLash", "For your enchants please bring: 2 Righteous Orb, 4 Large Brilliant Shard.", "WHISPER" })
  end)

  it("invites on \"inv\" only when turned on, and only people with a request", function()
    local G, a, calls, fire = fakeClient()
    fire("ADDON_LOADED", "Commerce")
    fire("PLAYER_LOGIN")
    fire("CHAT_MSG_CHANNEL", "LF ench crusader", "Grimwalker", "", "", "", "", 0, 2, "Trade")
    fire("CHAT_MSG_WHISPER", "inv pls", "Grimwalker")
    eq(#calls.invites, 0, "off by default")
    G.SlashCmdList.COMMERCE("autoinvite")
    fire("CHAT_MSG_WHISPER", "inv", "Stranger")
    eq(#calls.invites, 0, "not strangers")
    fire("CHAT_MSG_WHISPER", "inv pls!", "Grimwalker")
    eq(calls.invites, { "Grimwalker-LavaLash" })
  end)

  it("matches a trade partner on our realm to the same person in chat", function()
    -- Chat names senders "Grimwalker-LavaLash"; the trade window says "Grimwalker".
    local G, a, _, fire = fakeClient()
    fire("ADDON_LOADED", "Commerce")
    fire("PLAYER_LOGIN")
    fire("CHAT_MSG_CHANNEL", "LF ench crusader my mats", "Grimwalker-LavaLash", "", "", "", "", 0, 2, "Trade")
    G.tradeWindow.partner = "Grimwalker"
    fire("TRADE_SHOW")
    local order = a.app.orders:openFor("Grimwalker-LavaLash")
    truthy(order, "their order started")
    G.tradeWindow.theirMoney = 70000
    fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 20034)
    fire("TRADE_ACCEPT_UPDATE", 1, 1)
    fire("TRADE_CLOSED")
    eq(order.status, "completed", "the trade landed on that order")
    eq(a.app.marketData.transactions[1].customer, "Grimwalker-LavaLash")
  end)

  it("doesn't copy a finished order when the customer trades again", function()
    local G, a, _, fire = fakeClient()
    fire("ADDON_LOADED", "Commerce")
    fire("PLAYER_LOGIN")
    fire("CHAT_MSG_CHANNEL", "LF ench crusader", "Grimwalker-LavaLash", "", "", "", "", 0, 2, "Trade")
    G.tradeWindow.partner = "Grimwalker"
    fire("TRADE_SHOW")
    G.tradeWindow.theirMoney = 70000
    fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 20034)
    fire("TRADE_ACCEPT_UPDATE", 1, 1)
    fire("TRADE_CLOSED")
    G.tradeWindow.theirMoney = 10000 -- a tip, a minute later
    fire("TRADE_SHOW")
    eq(a.app.orders:open(), {}, "no new order")
    fire("TRADE_ACCEPT_UPDATE", 1, 1)
    fire("TRADE_CLOSED")
    eq(a.app.orders:earnedSince(0), 80000, "the tip still counts")
  end)

  it("keeps what was on the table when the window empties before it closes", function()
    -- No TRADE_ACCEPT_UPDATE(1, 1): the second accept can finish the trade at once.
    local G, a, _, fire = fakeClient()
    fire("ADDON_LOADED", "Commerce")
    fire("PLAYER_LOGIN")
    G.tradeWindow.partner = "Grimwalker"
    fire("TRADE_SHOW")
    G.tradeWindow.theirMoney = 50000
    fire("TRADE_MONEY_CHANGED")
    fire("TRADE_ACCEPT_UPDATE", 1, 0)
    G.tradeWindow.theirMoney = 0
    fire("TRADE_MONEY_CHANGED")
    fire("UI_INFO_MESSAGE", 0, "Trade complete.")
    fire("TRADE_CLOSED")
    eq(a.app.marketData.transactions[1].receivedCopper, 50000)
  end)

  it("sends no thank-you inside an instance, where addons can't whisper", function()
    local G, a, calls, fire = fakeClient()
    fire("ADDON_LOADED", "Commerce")
    fire("PLAYER_LOGIN")
    G.SlashCmdList.COMMERCE("thanks on")
    a.app.orders:create("Grimwalker-LavaLash", { 20034 }, "customer", 0)
    G.instance = true
    G.tradeWindow.partner = "Grimwalker"
    fire("TRADE_SHOW")
    G.tradeWindow.theirMoney = 1000
    fire("TRADE_ACCEPT_UPDATE", 1, 1)
    fire("TRADE_CLOSED")
    eq(#calls.whispers, 0)
  end)

  it("brings back someone with an order who asks for something new", function()
    local G, a, calls, fire = fakeClient()
    fire("ADDON_LOADED", "Commerce")
    fire("PLAYER_LOGIN")
    fire("CHAT_MSG_CHANNEL", "LF ench crusader", "Grimwalker-LavaLash", "", "", "", "", 0, 2, "Trade")
    a.app:orderFromLead(a.app.leads:open()[1])
    fire("CHAT_MSG_WHISPER", "inv", "Grimwalker-LavaLash") -- autoinvite off: just chat
    G.SlashCmdList.COMMERCE("autoinvite")
    fire("CHAT_MSG_WHISPER", "inv", "Grimwalker-LavaLash")
    eq(calls.invites, { "Grimwalker-LavaLash" }, "invited: they have an order")
    eq(#a.app.leads:open(), 0, "and their lead stays with the order")
    fire("CHAT_MSG_CHANNEL", "also need 9 stam bracers", "Grimwalker-LavaLash", "", "", "", "", 0, 2, "Trade")
    eq(#a.app.leads:open(), 1, "a new ask shows again")
  end)

  it("posts the advert to Trade from the Advert tab, with pins first", function()
    local G, a, calls, fire = fakeClient()
    fire("ADDON_LOADED", "Commerce")
    fire("PLAYER_LOGIN")       -- knows Crusader and Greater Stamina bracer (see GetRecipeInfo above)
    G.SlashCmdList.COMMERCE("pin 7 stam bracer")
    G.SlashCmdList.COMMERCE("ad best")
    G.SlashCmdList.COMMERCE("ad")
    eq(a.Live.tab, "advert")
    a.Live.advert.post.scripts.OnClick(a.Live.advert.post)
    eq(calls.whispers[1], { 2, "Enchanter LFW: +7 Stam Bracer, Crusader /w me!", "CHANNEL" })
    truthy(a.app.db.settings.adPosted, "remembers when")
    G.SlashCmdList.COMMERCE("ad channel LookingForGroup")
    G.SlashCmdList.COMMERCE("ad post")
    eq(#calls.whispers, 1, "not in that channel: nothing sent")
  end)

  it("links an enchant or the whole book into the chat box", function()
    local G, a, calls, fire = fakeClient()
    fire("ADDON_LOADED", "Commerce")
    fire("PLAYER_LOGIN")
    G.typed("link crusader")
    G.typed("book")
    G.typed("link nothing like this")
    G.runLater()
    eq(calls.chatBox, { "|cffffd000|Henchant:20034|h[Enchant 20034]|h|r", "|cffffd000|Htrade:Player-1:333|h[Enchanting]|h|r" })
  end)

  it("doesn't link another profession's book, or post to a channel that's off", function()
    local G, a, calls, fire = fakeClient()
    fire("ADDON_LOADED", "Commerce")
    fire("PLAYER_LOGIN")
    G.C_TradeSkillUI.GetBaseProfessionInfo = function() return { professionID = 197 } end -- Tailoring open
    G.typed("book")
    G.runLater()
    eq(calls.chatBox, {}, "no Tailoring link")
    G.GetChannelList = function() return 2, "Trade - City", true end -- listed but inactive outside a city
    G.SlashCmdList.COMMERCE("ad post")
    eq(#calls.whispers, 0)
    eq(a.app.db.settings.adPosted, nil)
  end)

  it("pins the version of an enchant this character knows", function()
    local G, a, _, fire = fakeClient()
    fire("ADDON_LOADED", "Commerce")
    fire("PLAYER_LOGIN") -- knows Greater Stamina bracer (+7), not Superior (+9)
    G.SlashCmdList.COMMERCE("pin stam bracer")
    truthy(a.app.db.settings.pinned[13945], "the known +7 is pinned, not the unknown +9")
  end)

  it("shows the market by period and filter, and pages through it", function()
    local G, a, _, fire = fakeClient()
    fire("ADDON_LOADED", "Commerce")
    fire("PLAYER_LOGIN") -- knows Crusader and +7 Stam bracer
    local asks = { "LF ench crusader", "LF lotus claw", "LF 7 stam bracer", "LF fiery", "LF icy chill", "LF +4 stats chest",
      "LF 15 agi 2h", "LF +7 agi gloves", "LF mp5 bracers", "LF healing weapon", "LF spell power weapon",
      "LF 70 armor cloak", "LF +5 str neck", "LF boots speed", "LF 1% dodge cloak", "LF grand crusader" }
    for i, text in ipairs(asks) do
      fire("CHAT_MSG_CHANNEL", text, "Buyer" .. i, "", "", "", "", 0, 2, "Trade")
    end
    G.SlashCmdList.COMMERCE("market")
    local m = a.Market
    truthy(m.frame.shown, "window shown")
    -- Fake widgets answer any missing field with a stub, so read row ids with rawget.
    local id = function(row) return rawget(row, "recipeId") end
    local shown = 0
    for _, row in ipairs(m.rows) do if id(row) then shown = shown + 1 end end
    eq(shown, 14, "a full first page")
    m.nextButton.scripts.OnClick(m.nextButton)
    eq(m.page, 2)
    m.filterButtons.learn.scripts.OnClick(m.filterButtons.learn)
    eq(m.page, 1, "back to the first page")
    for _, row in ipairs(m.rows) do
      truthy(not id(row) or not a.app:knows(id(row)), "to learn lists only unknown enchants")
    end
    m.filterButtons.known.scripts.OnClick(m.filterButtons.known)
    local known = {}
    for _, row in ipairs(m.rows) do if id(row) then table.insert(known, id(row)) end end
    table.sort(known)
    eq(known, { 13945, 20034 })
    m.periodButtons.day.scripts.OnClick(m.periodButtons.day)
    eq(m.period, "day")
    m.filterButtons.all.scripts.OnClick(m.filterButtons.all)
    fire("CHAT_MSG_CHANNEL", "LF ench crusader pls", "Newbuyer", "", "", "", "", 0, 2, "Trade")
    G.runLater() -- same second as the last refresh: it catches up a second later
    local top = a.app.market:report(a.app.now(), 86400, a.app.character.known, a.app.enchanting.index).rows[1]
    eq(id(m.rows[1]), top.recipeId, "a new ask shows while the window is open")
  end)

  it("sets fees, quotes them in whispers and orders, and keeps tips apart", function()
    local G, a, calls, fire = fakeClient()
    fire("ADDON_LOADED", "Commerce")
    fire("PLAYER_LOGIN")
    G.SlashCmdList.COMMERCE("fee crusader 5g")
    G.SlashCmdList.COMMERCE("fee 7 stam bracer 1g 50s")
    G.SlashCmdList.COMMERCE("fee crusader banana")   -- not money: refused, the 5g stays
    eq(a.app.db.settings.fees, { [20034] = 50000, [13945] = 15000 })
    G.SlashCmdList.COMMERCE("fee bracer stam 9 5g")  -- the 9 belongs to the enchant: the price is 5g, not 95g
    eq(a.app.db.settings.fees[13945], 50000)
    G.SlashCmdList.COMMERCE("fee 7 stam bracer 1g 50s")
    G.SlashCmdList.COMMERCE("fees")

    fire("CHAT_MSG_CHANNEL", "LF ench crusader my mats", "Grimwalker-LavaLash", "", "", "", "", 0, 2, "Trade")
    G.SlashCmdList.COMMERCE("")
    local buttons = a.Live.rows[1].buttons
    buttons[2].scripts.OnClick(buttons[2])
    eq(calls.whispers[1][2], "Hi! I can do Weapon - Crusader (5g). Want an invite?")
    fire("CHAT_MSG_CHANNEL", "LF crusader on both weapons", "Twohander-LavaLash", "", "", "", "", 0, 2, "Trade")
    local lead2 = a.app.leads:findOpen("Twohander-LavaLash", a.app.now())
    a.app:whisper(lead2)
    eq(calls.whispers[2][2], "Hi! I can do Weapon - Crusader x2 (5g each). Want an invite?")

    G.tradeWindow.partner = "Grimwalker"
    fire("TRADE_SHOW")
    G.tradeWindow.theirMoney = 70000
    fire("UNIT_SPELLCAST_SUCCEEDED", "player", "g", 20034)
    fire("TRADE_ACCEPT_UPDATE", 1, 1)
    fire("TRADE_CLOSED")
    local order = a.app.marketData.orders[1]
    eq(order.lines[1].feeCopper, 50000)
    eq(order.tipCopper, 20000, "7g paid on a 5g quote: 2g tip")

    G.SlashCmdList.COMMERCE("note grimwalker always tips")
    eq(a.app.marketData.customers["Grimwalker-LavaLash"].note, "always tips")
    G.SlashCmdList.COMMERCE("customers")
    local row = a.Customers.rows[1]
    eq(rawget(row, "customer").name, "Grimwalker-LavaLash")
    row.scripts.OnEnter(row)
    row.scripts.OnClick(row, "RightButton")
    eq(calls.invites[#calls.invites], "Grimwalker-LavaLash")
  end)
end)
