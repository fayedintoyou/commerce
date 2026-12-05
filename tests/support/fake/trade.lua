-- Fakes what Adapters/WoW/Trade.lua talks to: the trade window. Set G.tradeWindow to stage a trade.
return function(G, calls)
  calls.tradeClicks = {}
  G.ClickTargetTradeButton = function(slot) table.insert(calls.tradeClicks, slot) end
  G.TRADE_ENCHANT_SLOT = 7
  G.ERR_TRADE_COMPLETE = "Trade complete."
  -- The trade window: what the other side has put up.
  G.tradeWindow = { partner = nil, theirMoney = 0, theirItems = {} }
  G.GetTargetTradeMoney = function() return G.tradeWindow.theirMoney end
  G.GetPlayerTradeMoney = function() return 0 end
  G.GetTradeTargetItemLink = function(slot)
    local item = G.tradeWindow.theirItems[slot]
    return item and ("|cffffffff|Hitem:" .. item[1] .. "::::|h[x]|h|r")
  end
  G.GetTradeTargetItemInfo = function(slot)
    local item = G.tradeWindow.theirItems[slot]
    return "x", 0, item and item[2]
  end
  G.GetTradePlayerItemLink = function() return nil end
end
