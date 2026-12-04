-- Lines under the selected recipe in the profession window: profit sold to a vendor and at auction, the
-- most to pay for reagents, and what gear made by it disenchants into. They sit under Auctionator's
-- "To Craft / Profit" lines when those are shown, else under the reagents. Hovering shows the breakdown.
-- /cm block turns them off.
local _, ns = ...
local Util, WoW = ns.Util, ns.WoW

local CraftBlock = {}
ns.CraftBlock = CraftBlock

local LINE_HEIGHT, WIDTH, MAX_LINES, GAP = 14, 330, 3, 4
local GREY, GREEN, RED = "|cff9d9d9d", "|cff7fd27f", "|cffe06c6c"
-- Auctionator's frame for its To Craft / Profit lines: only used to sit below it.
local AUCTIONATOR_BLOCK = "AuctionatorCraftingInfoProfessionsFrame"

local function itemName(id)
  local info = WoW.itemInfo(id)
  return info and info.name or ("item " .. tostring(id))
end
CraftBlock.itemName = itemName

--- Money with a colour for its sign; "?" when unknown.
function CraftBlock.signed(copper)
  if not copper then return GREY .. "?|r" end
  return (copper > 0 and GREEN or copper < 0 and RED or "") .. Util.money(copper) .. (copper ~= 0 and "|r" or "")
end

local function profitText(result, kind)
  if result.profit[kind] then return CraftBlock.signed(result.profit[kind]) end
  if kind == "vendor" and result.notBought then return GREY .. "not bought|r" end
  if not result.cost then return GREY .. "?|r" end
  return GREY .. (kind == "auction" and "no price" or "?") .. "|r"
end

--- The block's lines for one analysed craft.
function CraftBlock.lines(result)
  local lines = {}
  if not result.output then
    table.insert(lines, "Materials: " .. (result.cost and Util.money(result.cost) or (GREY .. "?|r"))
      .. GREY .. "  (makes no item)|r")
  else
    table.insert(lines, "Profit: vendor " .. profitText(result, "vendor") .. "  ·  auction " .. profitText(result, "auction"))
  end
  if #result.missing > 0 then
    table.insert(lines, GREY .. "No price for " .. itemName(result.missing[1])
      .. (#result.missing > 1 and (" and " .. (#result.missing - 1) .. " more") or "") .. "|r")
  elseif result.profit.bestKind then
    local kind, limits = result.profit.bestKind, {}
    for _, r in ipairs(result.reagents) do
      local limit = r.buyBelow[kind]
      if limit and r.source ~= "vendor" then
        if #limits == 2 then table.insert(limits, "...") break end
        table.insert(limits, itemName(r.itemId) .. " " .. (limit > 0 and Util.money(limit) or (RED .. "never|r")))
      end
    end
    if #limits > 0 then table.insert(lines, "Buy below" .. GREY .. " (" .. kind .. ")|r: " .. table.concat(limits, ", ")) end
  end
  local de = result.disenchant
  if de then
    local made = result.made
    local auction = de.auction and Util.money(math.floor(de.auction * made + 0.5))
      or de.atLeast and ("at least " .. Util.money(math.floor(de.atLeast * made + 0.5))) or "?"
    table.insert(lines, GREY .. "Disenchant: vendor " .. Util.money(de.vendor and math.floor(de.vendor * made + 0.5))
      .. " · auction " .. auction .. "|r")
  end
  return lines
end

local SOURCE = { auction = "auction", vendor = "vendor", override = "your price" }

--- The full breakdown of a craft on GameTooltip, beside `anchor`.
function CraftBlock.tooltip(result, anchor, prices)
  local tip = GameTooltip
  tip:SetOwner(anchor, "ANCHOR_RIGHT")
  tip:SetText(result.name or "?")
  if result.output then
    local sale = prices:vendorSale(result.output)
    tip:AddLine(string.format("One craft makes %s %s. %s", (result.made % 1 == 0) and result.made or string.format("%.1f", result.made),
      itemName(result.output), sale and ("A vendor pays " .. Util.money(sale) .. " each.") or "Vendors don't buy it."), 0.7, 0.7, 0.7, true)
  end
  tip:AddLine(" ")
  tip:AddLine("Reagents, at the cheapest known price", 1, 0.82, 0)
  for _, r in ipairs(result.reagents) do
    tip:AddDoubleLine(r.qty .. " × " .. itemName(r.itemId), r.price and Util.money(math.floor(r.price * r.qty + 0.5)) or "no price", 1, 1, 1, 1, 1, 1)
    local seen = {}
    if r.override then table.insert(seen, "yours " .. Util.money(r.override)) end
    if r.auction then table.insert(seen, "auction " .. Util.money(math.floor(r.auction + 0.5))) end
    if r.vendor then table.insert(seen, "vendor " .. Util.money(math.floor(r.vendor + 0.5)) .. (r.vendorSource == "auctionator" and " (Auctionator's)" or "")) end
    local detail = #seen > 0 and table.concat(seen, ", ") or "no price known"
    if r.source then detail = detail .. "; " .. SOURCE[r.source] .. " used" end
    if r.buyBelow.vendor or r.buyBelow.auction then
      detail = detail .. "; buy below " .. Util.money(r.buyBelow.vendor) .. " (vendor) / " .. Util.money(r.buyBelow.auction) .. " (auction)"
    end
    tip:AddLine("    " .. detail, 0.6, 0.6, 0.6, true)
  end
  tip:AddLine(" ")
  tip:AddDoubleLine("Cost to craft", result.cost and Util.money(result.cost) or "unknown", 1, 1, 1, 1, 1, 1)
  if result.output then
    tip:AddDoubleLine("Sold to a vendor", Util.money(result.revenue.vendor), 1, 1, 1, 1, 1, 1)
    tip:AddDoubleLine("Profit at a vendor", CraftBlock.signed(result.profit.vendor), 1, 1, 1, 1, 1, 1)
    tip:AddDoubleLine(string.format("Sold at auction, after the %g%% cut", prices:cut() * 100), Util.money(result.revenue.auction), 1, 1, 1, 1, 1, 1)
    tip:AddDoubleLine("Profit at auction", CraftBlock.signed(result.profit.auction), 1, 1, 1, 1, 1, 1)
  end
  local de = result.disenchant
  if de then
    tip:AddLine(" ")
    tip:AddLine("Disenchanted (one item, on average)", 1, 0.82, 0)
    tip:AddDoubleLine("Materials sold to a vendor", Util.money(de.vendor), 1, 1, 1, 1, 1, 1)
    tip:AddDoubleLine("Materials sold at auction", de.auction and Util.money(de.auction)
      or de.atLeast and ("at least " .. Util.money(de.atLeast)) or "unknown", 1, 1, 1, 1, 1, 1)
    for _, o in ipairs(de.outcomes) do
      tip:AddLine(string.format("    %g%% %s × %g", o.chance * 100, itemName(o.itemId), o.count), 0.6, 0.6, 0.6)
    end
  end
  if result.cost and #result.reagents > 1 then
    tip:AddLine(" ")
    tip:AddLine("A buy-below price holds while the other reagents keep theirs.", 0.6, 0.6, 0.6, true)
  end
  tip:Show()
end

function CraftBlock:init(app)
  self.app = app
  for _, e in ipairs({ "PricesChanged", "ItemInfoReceived", "RecipesRead", "CraftSettingsChanged" }) do
    app.bus:on(e, function() self:requestRefresh() end)
  end
  self:attach()
end

--- Hooks the profession window's recipe pane, once it exists (Blizzard_Professions loads on demand).
function CraftBlock:attach()
  local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
  local form = page and page.SchematicForm
  if not form or self.form == form or not self.app then return end
  self.form = form
  local block = CreateFrame("Frame", "CommerceCraftBlock", form)
  block:EnableMouse(true)
  block:SetSize(WIDTH, LINE_HEIGHT)
  block.lines = {}
  for i = 1, MAX_LINES do
    local line = block:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    line:SetPoint("TOPLEFT", 0, -(i - 1) * LINE_HEIGHT)
    line:SetSize(WIDTH, LINE_HEIGHT)
    line:SetJustifyH("LEFT")
    block.lines[i] = line
  end
  block:SetScript("OnEnter", function(b) if self.result then CraftBlock.tooltip(self.result, b, self.app.prices) end end)
  block:SetScript("OnLeave", GameTooltip_Hide)
  block:Hide()
  self.block = block
  -- Blizzard rebuilds the pane for each recipe, and moves things again once its items have loaded.
  for _, method in ipairs({ "Init", "UpdateOutputItem" }) do
    if type(form[method]) == "function" and hooksecurefunc then
      hooksecurefunc(form, method, function() self:requestRefresh() end)
    end
  end
  if form.HookScript then form:HookScript("OnShow", function() self:requestRefresh() end) end
end

function CraftBlock:requestRefresh()
  if self.pending or not self.form then return end
  self.pending = true
  WoW.after(0.05, function()
    self.pending = false
    self:refresh()
  end)
end

-- What to hang the block under: Auctionator's lines while shown, else the lowest reagent list.
local function above(form)
  local auctionator = _G[AUCTIONATOR_BLOCK]
  if auctionator and auctionator.GetParent and auctionator:GetParent() == form and auctionator:IsVisible() then
    return auctionator
  end
  local lowest
  for _, frame in ipairs({ form.Reagents, form.OptionalReagents }) do
    if frame and frame:IsShown() then
      local bottom = frame:GetBottom()
      if bottom and (not lowest or bottom < lowest:GetBottom()) then lowest = frame end
    end
  end
  return lowest or form.Reagents or form
end

function CraftBlock:refresh()
  local form, block, app = self.form, self.block, self.app
  if not form or not block then return end
  local info = form.GetRecipeInfo and form:GetRecipeInfo()
  local recipeId = type(info) == "table" and info.recipeID or nil
  local recipe = recipeId and (WoW.recipeData(recipeId, form.recipeSchematic) or app.recipeBook:recipe(recipeId))
  if not recipe or not app.db.settings.craftBlock or not form:IsVisible() then
    self.result = nil
    return block:Hide()
  end
  recipe.id = recipeId
  self.result = app.crafts:analyse(recipe)
  self.shown = CraftBlock.lines(self.result)
  block:ClearAllPoints()
  block:SetPoint("LEFT", form.Reagents or form, "LEFT", 0, 0)
  block:SetPoint("TOP", above(form), "BOTTOM", 0, -GAP)
  for i, line in ipairs(block.lines) do
    line:SetText(self.shown[i] or "")
    line:SetShown(self.shown[i] ~= nil)
  end
  block:SetHeight(LINE_HEIGHT * #self.shown)
  block:Show()
end

