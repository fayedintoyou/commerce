-- Commerce.toc is the load list: every line must be a file, and every file must be on it.

local function tocPaths()
  local paths = {}
  for line in io.lines("Commerce/Commerce.toc") do
    local path = line:match("^%s*([^#%s][^%s]*%.lua)%s*$")
    if path then table.insert(paths, (path:gsub("\\", "/"))) end
  end
  return paths
end

describe("Commerce.toc", function()
  it("lists only files that exist, each once", function()
    local seen = {}
    for _, path in ipairs(tocPaths()) do
      local file = io.open("Commerce/" .. path)
      truthy(file, path .. " exists")
      file:close()
      truthy(not seen[path], path .. " listed once")
      seen[path] = true
    end
  end)

  it("lists every Lua file in the addon", function()
    local listed = {}
    for _, path in ipairs(tocPaths()) do listed[path] = true end
    local missing = {}
    for file in io.popen("find Commerce -name '*.lua' | sort"):read("*a"):gmatch("[^\n]+") do
      local path = file:gsub("^Commerce/", "")
      if not listed[path] then table.insert(missing, path) end
    end
    eq(missing, {}, "files not in the .toc")
  end)

  it("loads Bootstrap.lua last, after everything has registered", function()
    local paths = tocPaths()
    eq(paths[#paths], "Bootstrap.lua")
  end)
end)
