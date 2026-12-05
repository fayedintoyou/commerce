-- Starts Commerce: loads the saved data, then runs whatever the areas registered with Core/Modules.lua
-- (their start hooks, /cm commands and game events). Nothing here knows about any area; a feature
-- registers itself from its own area's files instead of being added here.
local ADDON, ns = ...
local WoW, Modules, app = ns.WoW, ns.Modules, ns.app

app.now = WoW.now

local function start()
  app.db = ns.Database.load(CommerceDB)
  CommerceDB = app.db
  app.enchanting = ns.Registry.get("enchanting")
  app.marketData = ns.Database.market(app.db, WoW.marketKey())
  app.character = ns.Database.character(app.db, WoW.characterKey())
  Modules:start(app)
end

SLASH_COMMERCE1, SLASH_COMMERCE2 = "/commerce", "/cm"
SlashCmdList.COMMERCE = function(input)
  Modules:run(app, input, WoW.print)
end

-- Game events: until login only our own loading matters; after it, each event goes to the areas that
-- asked for it.
local started = false
local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(_, event, ...)
  if started then return Modules:dispatch(app, event, ...) end
  if event == "ADDON_LOADED" then
    if ... == ADDON then frame:RegisterEvent("PLAYER_LOGIN") end
  elseif event == "PLAYER_LOGIN" then
    start()
    started = true
    for _, e in ipairs(Modules:events()) do frame:RegisterEvent(e) end
  end
end)
