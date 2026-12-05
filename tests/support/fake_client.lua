-- A fake game client: enough of the game's API to load every file in the .toc and run the addon through
-- login, chat, clicks and /cm commands. It catches wiring mistakes (nil calls, wrong arguments) before the
-- game does; the real client still has to be checked by hand (docs/platform.md).
--
-- This file is the client itself (frames, the clock, timers, names, printing, sound). What each adapter
-- port talks to is faked in tests/support/fake/<port>.lua, one file per Adapters/WoW/<Port>.lua; a new
-- port adds a file there and nothing here changes.
--
--   local fakeClient = require("support.fake_client")
--   local G, ns, calls, fire = fakeClient()                -- the whole addon
--   fakeClient({ without = { "^Areas/Crafting/" } })       -- leaving some .toc lines out
--
-- G is the game's globals (set G.clock, G.instance, G.tradeWindow... to stage things), ns the addon's
-- namespace, calls what the addon did to the game, fire(event, ...) sends a game event.

local ports = {}
for file in io.popen("ls tests/support/fake/*.lua"):read("*a"):gmatch("[^\n]+") do
  table.insert(ports, dofile(file))
end

return function(options)
  options = options or {}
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
      if k == "CreateFontString" or k == "CreateTexture" then return function() return widget() end end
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
  G.PlaySound = function() calls.sounds = calls.sounds + 1 end
  G.SOUNDKIT = { TELL_MESSAGE = 3081 }
  G.print = function(msg) table.insert(calls.prints, msg) end
  G.SlashCmdList = {}
  G.date = os.date
  G.UnitName = function(unit)
    if unit == "NPC" then return G.tradeWindow.partner end -- the trade partner (fake/trade.lua)
    return "Faye"
  end
  G._G = G
  G.Minimap = widget()
  G.hooksecurefunc = function(t, name, fn)
    local original = t[name]
    t[name] = function(...) local r = original(...) fn(...) return r end
  end

  for _, install in ipairs(ports) do install(G, calls) end

  local addonNs = {}
  for line in io.lines("Commerce/Commerce.toc") do
    local path = line:match("^%s*([^#%s][^%s]*%.lua)%s*$")
    path = path and path:gsub("\\", "/")
    for _, pattern in ipairs(options.without or {}) do
      if path and path:match(pattern) then path = nil end
    end
    if path then
      local chunk = assert(loadfile("Commerce/" .. path))
      setfenv(chunk, G)
      chunk("Commerce", addonNs)
    end
  end
  local events = frames[1] -- Bootstrap's event frame is the first frame made at load
  local function fire(event, ...) events.scripts.OnEvent(events, event, ...) end
  return G, addonNs, calls, fire
end
