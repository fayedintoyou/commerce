-- A small test runner, so the addon runs outside the game with nothing but LuaJIT (Lua 5.1, like WoW).
-- Run from the repo root: luajit tests/run.lua [pattern]
-- Loads the addon's pure files in .toc order into one namespace, as the client does, then every
-- tests/<area>/*_spec.lua. Specs that need the whole addon, game calls and all, load it into a fake client
-- themselves (tests/support/fake_client.lua).

package.path = "./tests/?.lua;" .. package.path

local ns = {}
local function loadAddonFile(path)
  local chunk = assert(loadfile("Commerce/" .. path))
  chunk("Commerce", ns)
end

-- Files that touch the game (anything under a folder called Adapters, UI or App, and Bootstrap.lua) are left
-- out: tests give services fakes instead.
for line in io.lines("Commerce/Commerce.toc") do
  local path = line:match("^%s*([^#%s][^%s]*%.lua)%s*$")
  if path then
    path = path:gsub("\\", "/")
    local game = path == "Bootstrap.lua"
    for folder in path:gmatch("([^/]+)/") do
      if folder == "Adapters" or folder == "UI" or folder == "App" then game = true end
    end
    if not game then
      loadAddonFile(path)
    end
  end
end

local passed, failed, current = 0, 0, ""
local failures = {}

_G.ns = ns
function _G.describe(name, body)
  local outer = current
  current = (outer ~= "" and (outer .. " ") or "") .. name
  body()
  current = outer
end

function _G.it(name, body)
  local full = current .. " " .. name
  local filter = arg[1]
  if filter and not full:find(filter, 1, true) then return end
  local ok, err = xpcall(body, debug.traceback)
  if ok then
    passed = passed + 1
  else
    failed = failed + 1
    table.insert(failures, full .. "\n    " .. tostring(err):gsub("\n", "\n    "))
  end
end

local function show(v)
  if type(v) == "string" then return string.format("%q", v) end
  if type(v) ~= "table" then return tostring(v) end
  local parts = {}
  for k, x in pairs(v) do table.insert(parts, tostring(k) .. "=" .. show(x)) end
  table.sort(parts)
  return "{" .. table.concat(parts, ", ") .. "}"
end
_G.show = show

local function same(a, b)
  if type(a) ~= type(b) then return false end
  if type(a) ~= "table" then return a == b end
  for k, v in pairs(a) do if not same(v, b[k]) then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end

function _G.eq(actual, expected, what)
  if not same(actual, expected) then
    error((what and (what .. ": ") or "") .. "expected " .. show(expected) .. ", got " .. show(actual), 2)
  end
end

function _G.truthy(value, what)
  if not value then error((what or "value") .. " should be true", 2) end
end

local specs = io.popen("ls tests/*/*_spec.lua"):read("*a")
for file in specs:gmatch("[^\n]+") do
  dofile(file)
end

for _, f in ipairs(failures) do print("FAIL " .. f) end
print(string.format("%d passed, %d failed", passed, failed))
os.exit(failed == 0 and 0 or 1)
