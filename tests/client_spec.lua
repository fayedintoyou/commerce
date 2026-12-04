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
  G.UnitName = function() return "Faye" end
  G.GetRealmName = function() return "Lava Lash" end
  G.UnitFactionGroup = function() return "Horde" end
  G.IsInInstance = function() return G.instance end
  G.IsShiftKeyDown = function() return false end
  G.C_Timer = { NewTicker = function() end }
  G.C_ChatInfo = { SendChatMessage = function(msg, kind, _, target) table.insert(calls.whispers, { target, msg, kind }) end }
  G.C_PartyInfo = { InviteUnit = function(name) table.insert(calls.invites, name) end }
  G.PlaySound = function() calls.sounds = calls.sounds + 1 end
  G.SOUNDKIT = { TELL_MESSAGE = 3081 }
  G.print = function(msg) table.insert(calls.prints, msg) end
  G.SlashCmdList = {}
  G.C_TradeSkillUI = {
    GetBaseProfessionInfo = function() return { professionID = 333 } end,
    GetRecipeInfo = function(id) return { learned = id == 20034 or id == 13945 } end,
  }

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
    eq(G.CommerceDB.schema, 1, "saved data made")
    truthy(a.app.character.known[20034], "Crusader read as known")

    fire("CHAT_MSG_CHANNEL", "LF ench crusader my mats", "Grimwalker-LavaLash", "", "2. Trade - City", "", "", 0, 2, "Trade")
    local leads = a.app.leads:open()
    eq(#leads, 1, "one lead")
    eq(leads[1].channel, "Trade")
    eq(calls.sounds, 1, "alerted")

    G.SlashCmdList.COMMERCE("") -- open the feed
    local live = a.Live
    truthy(live:isShown(), "feed shown")
    live.rows[1].whisper.scripts.OnClick(live.rows[1].whisper)
    eq(calls.whispers[1], { "Grimwalker-LavaLash", "Hi! I can do Weapon - Crusader. Want an invite?", "WHISPER" })
    live.rows[1].invite.scripts.OnClick(live.rows[1].invite)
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
end)
