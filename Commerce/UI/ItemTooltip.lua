-- Opt-in (/cm detooltip): on the tooltip of gear that can be disenchanted, what its materials fetch and
-- whether it's better sold to a vendor, at auction, or disenchanted. Hooked once; the setting is read each
-- time, so turning it on or off needs no reload.
local _, ns = ...
local Util = ns.Util

local ItemTooltip = {}
ns.ItemTooltip = ItemTooltip

local VERDICT = { vendor = "sell to a vendor", auction = "sell at auction", disenchant = "disenchant" }

--- The lines for an item, or nil when it can't be disenchanted.
function ItemTooltip.lines(itemId, prices)
  local v = ns.Disenchant.verdict(itemId, prices)
  local de = v.detail
  if not de then return nil end
  local deText = de.auction and Util.money(de.auction) or de.atLeast and ("at least " .. Util.money(de.atLeast)) or "?"
  local lines = { "Disenchant: " .. deText .. " at auction, " .. Util.money(de.vendor) .. " to a vendor" }
  if v.best then
    table.insert(lines, "Best: " .. VERDICT[v.best] .. " (" .. Util.money(v.value) .. ")")
  end
  return lines
end

function ItemTooltip:init(app)
  self.app = app
  if self.hooked then return end
  local function add(tooltip, itemId)
    if not self.app.db.settings.disenchantTooltip or not itemId then return end
    if tooltip.IsForbidden and tooltip:IsForbidden() then return end
    local lines = ItemTooltip.lines(itemId, self.app.prices)
    for _, line in ipairs(lines or {}) do tooltip:AddLine(line, 0.65, 0.65, 0.65) end
    if lines then tooltip:Show() end
  end
  local itemType = Enum and Enum.TooltipDataType and Enum.TooltipDataType.Item
  if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and itemType then
    TooltipDataProcessor.AddTooltipPostCall(itemType, function(tooltip, data)
      if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
      add(tooltip, type(data) == "table" and tonumber(data.id) or nil)
    end)
    self.hooked = true
  elseif GameTooltip and GameTooltip.HookScript then
    GameTooltip:HookScript("OnTooltipSetItem", function(tooltip)
      local _, link = tooltip:GetItem()
      add(tooltip, ns.WoW.itemId(link))
    end)
    self.hooked = true
  end
end
