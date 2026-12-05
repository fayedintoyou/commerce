-- Fakes what Adapters/WoW/Items.lua talks to (set G.itemDetails), and the item tooltip hook.
return function(G, calls)
  G.itemDetails = {}
  G.C_Item = { GetItemInfo = function(id)
    local i = G.itemDetails[id]
    if not i then return nil end
    return i.name, "|cffffffff|Hitem:" .. id .. "::|h[" .. i.name .. "]|h|r", i.quality or 1, i.itemLevel or 1, 0, "", "", 1, "", 0, i.sellPrice or 0, i.classId or 0
  end }
  G.Enum = { TooltipDataType = { Item = 0 } }
  G.TooltipDataProcessor = { AddTooltipPostCall = function(_, fn) G.itemTooltipHook = fn end }
end
