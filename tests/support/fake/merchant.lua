-- Fakes what Adapters/WoW/Merchant.lua talks to: set G.merchant to { { itemId, price, count } }.
return function(G, calls)
  G.merchant = {}
  G.GetMerchantNumItems = function() return #G.merchant end
  G.GetMerchantItemID = function(i) return G.merchant[i][1] end
  G.GetMerchantItemInfo = function(i) local m = G.merchant[i] return "x", 0, m[2], m[3], -1, true, true, false end
end
