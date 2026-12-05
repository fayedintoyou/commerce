-- What an item costs and what it sells for. Pure Lua: the game's answers come in as `sources`.
--
-- Buying, per unit:
--   override     a price the player set (/cm price), for this market; wins over everything
--   auction      Auctionator's last scan, through Auctionator.API.v1
--   vendor       learned here at a merchant (what this character was charged, so a reputation discount is
--                in it; a pack counts per item: 5 vials for 170c is 34c each), else what Auctionator
--                recorded at a merchant, through its API
-- A reagent costs the cheapest of these; of two equal prices the vendor's is kept, being the surer buy.
--
-- Selling: to a vendor at the item's sell price (the client's), or at auction for Auctionator's price less
-- the house's cut (a setting: 5%, or 15% at Blackwater's neutral house).
--
-- A price nobody knows is nil, never zero. Pack prices can make a unit price fractional; the recipe math
-- rounds what it reports to whole copper.
local _, ns = ...
local PriceService = {}
PriceService.__index = PriceService
ns.PriceService = PriceService

local function positive(value)
  value = tonumber(value)
  return (value and value > 0) and value or nil
end

local function none() return nil end

--- `store`: { vendor = learned vendor prices, overrides = this market's overrides }.
--- `sources`: { auction(id), auctionAge(id), auctionatorVendor(id), item(id) }, each may answer nil.
function PriceService.new(store, settings, sources)
  sources = sources or {}
  return setmetatable({
    store = store, settings = settings,
    sources = {
      auction = sources.auction or none, auctionAge = sources.auctionAge or none,
      auctionatorVendor = sources.auctionatorVendor or none, item = sources.item or none,
    },
  }, PriceService)
end

--- The auction house's cut, as a fraction.
function PriceService:cut()
  local cut = tonumber(self.settings.auctionCut)
  if not cut or cut < 0 or cut >= 1 then return 0.05 end
  return cut
end

function PriceService:item(id)
  return self.sources.item(id)
end

--- Auctionator's price per unit, and how many days ago it was seen (when Auctionator says).
function PriceService:auction(id)
  return positive(self.sources.auction(id)), tonumber(self.sources.auctionAge(id))
end

--- What one sells for at auction, after the cut; nil when there's no auction price.
function PriceService:auctionSale(id)
  local price = self:auction(id)
  return price and price * (1 - self:cut()) or nil
end

--- The vendor's price per unit and where it came from ("learned" or "auctionator"), or nil.
function PriceService:vendor(id)
  local learned = self.store.vendor[id]
  if learned and positive(learned.price) then return learned.price / (positive(learned.count) or 1), "learned" end
  local recorded = positive(self.sources.auctionatorVendor(id))
  if recorded then return recorded, "auctionator" end
  return nil
end

--- What a vendor pays for one. nil and "not bought" when vendors won't buy it; nil and "unknown" before the
--- client has said.
function PriceService:vendorSale(id)
  local info = self:item(id)
  if not info or info.sellPrice == nil then return nil, "unknown" end
  local price = positive(info.sellPrice)
  if not price then return nil, "not bought" end
  return price
end

function PriceService:override(id)
  return positive(self.store.overrides[id])
end

--- Sets (or, with nil, clears) the player's own price for an item.
function PriceService:setOverride(id, copper)
  self.store.overrides[id] = positive(copper) and math.floor(copper) or nil
end

--- Every price seen for buying an item, and the one a craft should use:
--- { price, source, override, auction, vendor, vendorSource }. price is nil when none is known.
function PriceService:reagent(id)
  local auction = self:auction(id)
  local vendor, vendorSource = self:vendor(id)
  local override = self:override(id)
  local entry = { override = override, auction = auction, vendor = vendor, vendorSource = vendorSource }
  if override then
    entry.price, entry.source = override, "override"
  elseif vendor and (not auction or vendor <= auction) then
    entry.price, entry.source = vendor, "vendor"
  elseif auction then
    entry.price, entry.source = auction, "auction"
  end
  return entry
end

--- Records what an open merchant sells: `slots` is a list of { itemId, price (for the pack), count }.
--- Returns how many prices were new and how many changed.
function PriceService:learnMerchant(slots, now)
  local fresh, changed = 0, 0
  for _, slot in ipairs(slots) do
    local id, price, count = slot.itemId, positive(slot.price), positive(slot.count) or 1
    if id and price then
      local known = self.store.vendor[id]
      if not known then
        fresh = fresh + 1
      elseif known.price / (known.count or 1) ~= price / count then
        changed = changed + 1
      end
      if not known or known.price ~= price or (known.count or 1) ~= count then
        self.store.vendor[id] = { price = price, count = count, t = now }
      end
    end
  end
  return fresh, changed
end

function PriceService:forgetVendor(id)
  self.store.vendor[id] = nil
end
