-- Game adapter, items: an item's details and the id in a link. Part of ns.WoW (see Client.lua).
local _, ns = ...
local WoW = ns.WoW

local itemCache = {}

--- { name, link, quality, itemLevel, sellPrice, classId } for an item; nil until the client has its details
--- (it fetches them, and GET_ITEM_INFO_RECEIVED says when they've come).
function WoW.itemInfo(itemId)
  if not itemId then return nil end
  local cached = itemCache[itemId]
  if cached then return cached end
  local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if not f then return nil end
  local answers = { pcall(f, itemId) }
  if not answers[1] or not answers[2] then return nil end
  local info = {
    name = answers[2], link = answers[3], quality = tonumber(answers[4]), itemLevel = tonumber(answers[5]),
    sellPrice = tonumber(answers[12]), classId = tonumber(answers[13]),
  }
  itemCache[itemId] = info
  return info
end

--- The item id in a link or a number.
function WoW.itemId(linkOrId)
  return tonumber(linkOrId) or (type(linkOrId) == "string" and tonumber(linkOrId:match("item:(%d+)"))) or nil
end
