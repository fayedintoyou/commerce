-- Game adapter, the trade window: who it's with, what's on the table, and casting an enchant onto their
-- item. Part of ns.WoW (see Client.lua). Every call that might be missing is checked before use.
local _, ns = ...
local WoW = ns.WoW

local TRADE_SLOTS = 6 -- the slots that change hands; slot 7 is "will not be traded", where enchants go

--- The other side of the open trade, as "Name" or "Name-Realm".
function WoW.tradePartner()
  local name, realm = UnitName("NPC")
  if not name then return nil end
  return (realm and realm ~= "") and (name .. "-" .. realm:gsub("[%s%-]", "")) or WoW.fullName(name)
end

local function itemsOf(linkOf, infoOf)
  local items = {}
  if not linkOf then return items end
  for slot = 1, TRADE_SLOTS do
    local link = linkOf(slot)
    local id = link and tonumber(link:match("item:(%d+)"))
    if id then
      local count = infoOf and select(3, infoOf(slot)) or 1
      items[id] = (items[id] or 0) + (count or 1)
    end
  end
  return items
end

--- What both sides have put up right now.
function WoW.tradeSnapshot()
  return {
    theirMoney = GetTargetTradeMoney and tonumber(GetTargetTradeMoney()) or 0,
    myMoney = GetPlayerTradeMoney and tonumber(GetPlayerTradeMoney()) or 0,
    theirItems = itemsOf(GetTradeTargetItemLink, GetTradeTargetItemInfo),
    myItems = itemsOf(GetTradePlayerItemLink, GetTradePlayerItemInfo),
  }
end

--- The game's "Trade complete." message, to compare UI_INFO_MESSAGE against.
function WoW.isTradeComplete(message)
  return ERR_TRADE_COMPLETE ~= nil and message == ERR_TRADE_COMPLETE
end

--- Casts an enchant onto the item in the trade's "will not be traded" slot. Only ever called from a click.
--- Returns nil when it went ahead, or a reason it couldn't.
function WoW.enchantTradeItem(recipeId)
  local api = C_TradeSkillUI
  if not api or not api.CraftRecipe then return "This client can't cast enchants for addons." end
  if not WoW.enchantingOpen() then
    if api.OpenTradeSkill then api.OpenTradeSkill(WoW.ENCHANTING_SKILL_LINE) end
    return "Opening Enchanting. Click again once it's open."
  end
  api.CraftRecipe(recipeId)
  if ClickTargetTradeButton then
    ClickTargetTradeButton(TRADE_ENCHANT_SLOT or (TRADE_SLOTS + 1))
  end
  return nil
end
