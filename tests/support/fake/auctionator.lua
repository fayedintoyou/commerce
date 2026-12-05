-- Fakes Auctionator's public API (Adapters/WoW/Auctionator.lua): set G.auctionPrices[itemId].
return function(G, calls)
  G.auctionPrices = {}
  G.Auctionator = { API = { v1 = {
    GetAuctionPriceByItemID = function(caller, id) assert(caller == "Commerce") return G.auctionPrices[id] end,
    GetAuctionAgeByItemID = function(_, id) return G.auctionPrices[id] and 1 or nil end,
    GetVendorPriceByItemID = function() return nil end,
    RegisterForDBUpdate = function(_, fn) G.auctionatorScanned = fn end,
  } } }
end
