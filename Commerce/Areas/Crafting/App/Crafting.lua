-- Crafting wiring (craft prices, 0.5): builds the price, recipe and craft services, feeds them the game
-- events they need, and adds their /cm commands. It registers all of that with Core/Modules.lua and
-- reaches the game only through the adapter (ns.WoW).
--
-- Published for other areas: "materialsCost", function(recipeId) -> copper or nil: what an enchant's
-- materials cost the enchanter (the services area quotes orders with it).
local _, ns = ...
local WoW, Util = ns.WoW, ns.Util
local area = ns.Modules:area("crafting")

local Crafting = {}
ns.Crafting = Crafting

local READ_DELAY = 0.8  -- the client sends a profession's list in bursts; read once it has settled
local READ_TRIES = 10

area:start(function(app)
  local db = app.db
  app.prices = ns.PriceService.new({ vendor = db.vendorPrices, overrides = app.marketData.priceOverrides }, db.settings, {
    auction = WoW.auctionPrice, auctionAge = WoW.auctionAge,
    auctionatorVendor = WoW.auctionatorVendorPrice, item = WoW.itemInfo,
  })
  app.crafts = ns.CraftService.new(app.prices)
  app.recipeBook = ns.RecipeBook.new(db.recipes, app.character.professions)
  WoW.onAuctionatorUpdate(function() app.bus:emit("PricesChanged") end)
  for _, ui in ipairs({ ns.CraftBlock, ns.Recipes, ns.ItemTooltip }) do ui:init(app) end
  area:provide("materialsCost", function(recipeId) return Crafting.enchantCost(app, recipeId) end)
end)

--- What an enchant's materials cost when the enchanter brings them, in copper; nil when a price is unknown.
function Crafting.enchantCost(app, recipeId)
  local recipe = app.enchanting.index:get(recipeId)
  if not recipe then return nil end
  return app.crafts:analyse(ns.CraftService.fromCatalog(recipe)).cost
end

--- Reads the open profession window into the recipe book. Returns the read, or nil.
function Crafting.read(app)
  local read = WoW.readOpenProfession()
  local count = app.recipeBook:record(read, app.now())
  if not count then return nil end
  app.bus:emit("RecipesRead", read)
  return read
end

-- Reads once the list has settled; a later event replaces an earlier wait.
function Crafting.readSoon(app)
  Crafting.token = (Crafting.token or 0) + 1
  local token = Crafting.token
  local function attempt(n)
    if token ~= Crafting.token then return end
    if WoW.professionChanging() and n < READ_TRIES then
      return WoW.after(READ_DELAY, function() attempt(n + 1) end)
    end
    Crafting.read(app)
  end
  WoW.after(READ_DELAY, function() attempt(1) end)
end

local function names(list)
  local out = {}
  for _, p in ipairs(list) do table.insert(out, p.name) end
  return table.concat(out, ", ")
end

--- "Read next profession": reads what's open, then opens the first profession not read yet. Only from a
--- click or a typed command: the client won't open a profession otherwise.
function Crafting.readNext(app)
  local open = Crafting.read(app)
  if open then WoW.print(open.name .. ": " .. #open.learned .. " recipes read.") end
  local unread = app.recipeBook:unread(WoW.characterProfessions())
  if #unread == 0 then
    local read = app.recipeBook:read()
    return WoW.print(#read > 0 and ("Every profession is read: " .. names(read) .. ".")
      or "No professions found to read. Open a profession window and it's read.")
  end
  local nextUp = table.remove(unread, 1)
  if not WoW.openProfession(nextUp.id) then
    return WoW.print("Couldn't open " .. nextUp.name .. " (not in combat?). Open its window yourself and it's read.")
  end
  WoW.print("Opening " .. nextUp.name .. "; it's read as its list arrives."
    .. (#unread > 0 and (" Still to read: " .. names(unread) .. ".") or ""))
end

--- Opens a recipe in its profession's window. From a click.
function Crafting.openRecipe(app, recipeId)
  if not WoW.openRecipe(recipeId) then WoW.print("The client wouldn't open that recipe. Open its profession first.") end
end

area:on("ADDON_LOADED", function(_, _, addon)
  if addon == "Blizzard_Professions" then ns.CraftBlock:attach() end
end)

area:on({ "MERCHANT_SHOW", "MERCHANT_UPDATE" }, function(app, event)
  if event == "MERCHANT_SHOW" then Crafting.announced = false end
  local fresh, changed = app.prices:learnMerchant(WoW.merchantItems(), app.now())
  if fresh + changed > 0 then
    app.bus:emit("PricesChanged")
    if not Crafting.announced then
      Crafting.announced = true
      WoW.print(string.format("Learned %d vendor price%s here%s.", fresh, fresh == 1 and "" or "s",
        changed > 0 and (", " .. changed .. " changed") or ""))
    end
  end
end)

area:on("GET_ITEM_INFO_RECEIVED", function(app)
  app.bus:emit("ItemInfoReceived")
end)

-- The profession window
area:on({ "TRADE_SKILL_SHOW", "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_DATA_SOURCE_CHANGED", "NEW_RECIPE_LEARNED" }, function(app)
  Crafting.readSoon(app)
  ns.CraftBlock:attach()
end)

-- Money typed as "1g 20s 5c", "75s", "1g20s" or plain copper.
local function parseMoney(text)
  if ns.Util.parseMoney then return ns.Util.parseMoney(text) end
  text = (text or ""):lower():gsub("%s+", "")
  if text:match("^%d+$") then return tonumber(text) end
  local copper = 0
  local rest = text:gsub("(%d+)([gsc])", function(n, unit)
    copper = copper + tonumber(n) * ({ g = 10000, s = 100, c = 1 })[unit]
    return ""
  end)
  return (rest == "" and text ~= "") and copper or nil
end

local function settingToggle(app, key, label)
  app.db.settings[key] = not app.db.settings[key]
  WoW.print(label .. (app.db.settings[key] and " on." or " off."))
  app.bus:emit("CraftSettingsChanged")
end

local function describeItem(app, id)
  local info = WoW.itemInfo(id)
  return info and (info.link or info.name) or ("item " .. id)
end

area:window({ id = "recipes", toggle = function() ns.Recipes:toggle() end,
  minimap = "LeftButton", minimapTip = "Left-click: your recipes by profit" })

-- /cm
area:command("recipes", function() ns.Recipes:toggle() end)
area:command("read", function(app) Crafting.readNext(app) end)
area:command("block", function(app) settingToggle(app, "craftBlock", "Profit lines in the profession window") end)
area:command("detooltip", function(app) settingToggle(app, "disenchantTooltip", "Disenchant value on item tooltips") end)

area:command("cut", function(app, rest)
  local percent = tonumber((rest:gsub("%%", "")))
  if percent and percent >= 0 and percent < 100 then
    app.db.settings.auctionCut = percent / 100
    app.bus:emit("PricesChanged")
  end
  WoW.print(string.format("Auction cut: %g%%. (/cm cut 15 for Blackwater's neutral auction house.)", app.prices:cut() * 100))
end)

area:command("price", function(app, rest)
  local id = WoW.itemId(rest:match("^(%S+)") or "") or WoW.itemId(rest:match("item:%d+") or "")
  if not id then return WoW.print("/cm price <item link or id> [amount | clear] — see or set your own price") end
  local amount = rest:match("|r%s*(.-)%s*$") or rest:match("^%S+%s+(.-)%s*$") or ""
  if amount == "clear" or amount == "off" then
    app.prices:setOverride(id, nil)
    app.bus:emit("PricesChanged")
  elseif amount ~= "" then
    local copper = parseMoney(amount)
    if not copper or copper <= 0 then return WoW.print("Not an amount: " .. amount) end
    app.prices:setOverride(id, copper)
    app.bus:emit("PricesChanged")
  end
  local p = app.prices:reagent(id)
  local sale = app.prices:vendorSale(id)
  WoW.print(string.format("%s: auction %s, vendor %s%s, yours %s; a vendor pays %s.", describeItem(app, id),
    Util.money(p.auction and math.floor(p.auction + 0.5)), Util.money(p.vendor and math.floor(p.vendor + 0.5)),
    p.vendorSource == "auctionator" and " (Auctionator's)" or "", Util.money(p.override), Util.money(sale)))
end)

area:command("de", function(app, rest)
  local id = WoW.itemId(rest:match("item:%d+") or rest:match("^%S+") or "")
  if not id then return WoW.print("/cm de <item link> — disenchant, sell to a vendor, or sell at auction?") end
  local v = ns.Disenchant.verdict(id, app.prices)
  local de = "can't"
  if v.detail then
    de = v.disenchant and Util.money(v.disenchant)
      or (v.detail.atLeast and ("at least " .. Util.money(v.detail.atLeast))) or "?"
  end
  WoW.print(string.format("%s: vendor %s, auction %s (after the cut), disenchant %s.", describeItem(app, id),
    Util.money(v.vendor), Util.money(v.auction), de))
  WoW.print(v.best and ("Best: " .. v.best .. ", " .. Util.money(v.value) .. ".") or "Not enough prices to say.")
end)

for _, line in ipairs({
  "/cm recipes — your recipes ranked by profit; /cm read — read the next profession",
  "/cm price <item> [amount | clear] — prices, and your own; /cm cut <percent> — the auction cut",
  "/cm de <item> — disenchant or sell?; /cm detooltip — disenchant value on tooltips",
  "/cm block — profit lines in the profession window; /cm minimap — the minimap button",
}) do
  area:help(line)
end
