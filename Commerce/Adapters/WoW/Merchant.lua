-- Game adapter, the merchant window: what the open merchant sells. Part of ns.WoW (see Client.lua).
local _, ns = ...
local WoW = ns.WoW
local ask = WoW.ask

--- What the open merchant sells for plain money: { { itemId, price (for the pack), count } }.
function WoW.merchantItems()
  local slots = {}
  if not GetMerchantNumItems or not GetMerchantItemID then return slots end
  for index = 1, GetMerchantNumItems() or 0 do
    local itemId = GetMerchantItemID(index)
    local info = C_MerchantFrame and C_MerchantFrame.GetItemInfo and ask(C_MerchantFrame, "GetItemInfo", index)
    if type(info) ~= "table" and GetMerchantItemInfo then
      local _, _, price, count, _, purchasable, _, extendedCost = GetMerchantItemInfo(index)
      info = { price = price, stackCount = count, isPurchasable = purchasable, hasExtendedCost = extendedCost }
    end
    if itemId and type(info) == "table" and info.isPurchasable ~= false and not info.hasExtendedCost
      and not info.currencyID and (tonumber(info.price) or 0) > 0 then
      table.insert(slots, { itemId = itemId, price = tonumber(info.price), count = tonumber(info.stackCount) or 1 })
    end
  end
  return slots
end
