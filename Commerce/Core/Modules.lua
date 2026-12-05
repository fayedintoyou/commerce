-- The module registry: how an area plugs itself into the addon. Each area (services, crafting, ...) asks
-- for its entry with `ns.Modules:area("name")` and registers what it brings; Bootstrap.lua then runs
-- whatever is registered and knows nothing about any area. Pure Lua, so it runs in tests.
--
--   local area = ns.Modules:area("crafting")
--   area:defaults({ auctionCut = 0.05 })                 -- settings filled in when missing
--   area:migration(1, function(db) ... end)              -- this area's own numbered list (Core/Database.lua)
--   area:marketTables(function(m) m.x = m.x or {} end)   -- its tables in a new market / character
--   area:characterTables(function(c) ... end)
--   area:command("cut", function(app, rest, word) ... end)  -- /cm cut; a list of words shares one handler
--   area:help("/cm cut <percent> — the auction cut")     -- a line of /cm help, in the order registered
--   area:on("MERCHANT_SHOW", function(app, event, ...) end) -- a game event; a list shares one handler
--   area:start(function(app) ... end)                    -- at login: build services, init windows
--   area:ready(function(app) ... end)                    -- after every area has started
--   area:window({ id = "recipes", toggle = fn, ... })    -- a window others can list (minimap, feed header)
--   area:tab({ id = "orders", label = "Orders", ... })   -- a tab of the live feed
--   area:provide("materialsCost", fn)                    -- a function another area may look up
--
-- Areas meet only here and on the EventBus: `ns.Modules:find("materialsCost")` gives the published
-- function, or nil when the area providing it isn't loaded. Everything registers while files load, in
-- .toc order, and that order is the order things run and show in.
local _, ns = ...

local Modules = {}
Modules.__index = Modules

local Area = {}
Area.__index = Area

--- A new, empty registry. The addon uses one (`ns.Modules`); tests make their own.
function Modules.new()
  return setmetatable({
    areas = {}, byName = {}, commands = {}, commandOwner = {}, helpLines = {}, helpLastLines = {},
    handlers = {}, defaultOwner = {}, windowList = {}, tabList = {}, published = {},
  }, Modules)
end

--- The area called `name`, made on first use. Several files may add to the same area.
function Modules:area(name)
  local area = self.byName[name]
  if not area then
    area = setmetatable({ name = name, registry = self, settings = {}, migrations = {},
      marketHooks = {}, characterHooks = {}, startHooks = {}, readyHooks = {} }, Area)
    self.byName[name] = area
    table.insert(self.areas, area)
  end
  return area
end

local function each(value, fn)
  if type(value) == "table" then
    for _, v in ipairs(value) do fn(v) end
  else
    fn(value)
  end
end

function Area:defaults(settings)
  local owner = self.registry.defaultOwner
  for key, value in pairs(settings) do
    if owner[key] and owner[key] ~= self.name then
      error("setting " .. key .. " already belongs to " .. owner[key], 2)
    end
    owner[key] = self.name
    self.settings[key] = value
  end
end

--- Adds this area's migration number `version`. They're numbered from 1 with no gaps; never edit an old one.
function Area:migration(version, fn)
  if version ~= #self.migrations + 1 then
    error(self.name .. " migration " .. tostring(version) .. " is out of turn: the next is " .. (#self.migrations + 1), 2)
  end
  self.migrations[version] = fn
end

function Area:marketTables(fn)
  table.insert(self.marketHooks, fn)
end

function Area:characterTables(fn)
  table.insert(self.characterHooks, fn)
end

--- A /cm word (or a list of words) and its handler(app, rest, word). A word can have one owner only.
function Area:command(words, handler)
  local registry = self.registry
  each(words, function(word)
    word = word:lower()
    if registry.commands[word] then
      error("/cm " .. word .. " already belongs to " .. registry.commandOwner[word], 3)
    end
    registry.commands[word], registry.commandOwner[word] = handler, self.name
  end)
end

--- A line of /cm help. `last` puts it after every area's ordinary lines.
function Area:help(line, last)
  table.insert(last and self.registry.helpLastLines or self.registry.helpLines, line)
end

--- A game event (or a list) and its handler(app, event, ...). Several areas may want the same event.
function Area:on(events, handler)
  local handlers = self.registry.handlers
  each(events, function(event)
    handlers[event] = handlers[event] or {}
    table.insert(handlers[event], handler)
  end)
end

function Area:start(fn)
  table.insert(self.startHooks, fn)
end

function Area:ready(fn)
  table.insert(self.readyHooks, fn)
end

--- A window: { id, toggle = function(), ... }. What else it carries says where it's offered:
--- `minimap = "LeftButton"` and `minimapTip` on the minimap button; `feedLabel`, `feedWidth` and `tip` as a
--- button in the live feed's header.
function Area:window(def)
  table.insert(self.registry.windowList, def)
end

--- A tab of the live feed: { id, label, ... }; Areas/Services/UI/Live.lua says what a tab can carry.
function Area:tab(def)
  table.insert(self.registry.tabList, def)
end

--- Publishes a function for other areas, by name. One provider per name.
function Area:provide(name, fn)
  local published = self.registry.published
  if published[name] and published[name].area ~= self.name then
    error(name .. " is already provided by " .. published[name].area, 2)
  end
  published[name] = { area = self.name, fn = fn }
end

--- The function published as `name`, or nil when no loaded area provides it.
function Modules:find(name)
  local entry = self.published[name]
  return entry and entry.fn or nil
end

function Modules:windows()
  return self.windowList
end

function Modules:window(id)
  for _, def in ipairs(self.windowList) do
    if def.id == id then return def end
  end
end

function Modules:tabs()
  return self.tabList
end

--- Every area's default settings in one table.
function Modules:defaultSettings()
  local all = {}
  for _, area in ipairs(self.areas) do
    for key, value in pairs(area.settings) do all[key] = value end
  end
  return all
end

--- Each area's latest migration number: { core = n, services = n, ... }.
function Modules:versions()
  local versions = {}
  for _, area in ipairs(self.areas) do versions[area.name] = #area.migrations end
  return versions
end

--- The /cm help, line by line.
function Modules:help()
  local lines = {}
  for _, line in ipairs(self.helpLines) do table.insert(lines, line) end
  for _, line in ipairs(self.helpLastLines) do table.insert(lines, line) end
  return lines
end

--- Runs what was typed after /cm. A word nobody registered prints the help.
function Modules:run(app, input, print)
  local word, rest = (input or ""):match("^%s*(%S*)%s*(.-)%s*$")
  word = word:lower()
  local handler = self.commands[word]
  if handler then return handler(app, rest, word) end
  for _, line in ipairs(self:help()) do print(line) end
end

--- The game events any area asked for, sorted.
function Modules:events()
  local list = {}
  for event in pairs(self.handlers) do table.insert(list, event) end
  table.sort(list)
  return list
end

function Modules:dispatch(app, event, ...)
  for _, handler in ipairs(self.handlers[event] or {}) do handler(app, event, ...) end
end

--- Login: every area's start hooks in order, then every ready hook.
function Modules:start(app)
  for _, kind in ipairs({ "startHooks", "readyHooks" }) do
    for _, area in ipairs(self.areas) do
      for _, hook in ipairs(area[kind]) do hook(app) end
    end
  end
end

ns.Modules = Modules.new()
