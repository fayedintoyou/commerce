-- Game adapter, Auctionator: prices from its scans. Only ever through Auctionator.API.v1 (its code isn't
-- read or copied), and only if it's installed. Part of ns.WoW (see Client.lua).
local _, ns = ...
local WoW = ns.WoW
local ask = WoW.ask

local CALLER = "Commerce" -- how Commerce names itself to Auctionator's API

local function auctionator()
  return Auctionator and Auctionator.API and Auctionator.API.v1
end

function WoW.hasAuctionator()
  return auctionator() ~= nil
end

--- Auctionator's last scanned price per unit, in copper; nil if it has none.
function WoW.auctionPrice(itemId)
  local price = ask(auctionator(), "GetAuctionPriceByItemID", CALLER, itemId)
  return type(price) == "number" and price > 0 and price or nil
end

--- Days since Auctionator last saw the item, if it says.
function WoW.auctionAge(itemId)
  local age = ask(auctionator(), "GetAuctionAgeByItemID", CALLER, itemId)
  return type(age) == "number" and age or nil
end

--- What Auctionator recorded a merchant charging, per unit; nil if nothing.
function WoW.auctionatorVendorPrice(itemId)
  local price = ask(auctionator(), "GetVendorPriceByItemID", CALLER, itemId)
  return type(price) == "number" and price > 0 and price or nil
end

--- Calls `fn` whenever an Auctionator scan replaces its prices.
function WoW.onAuctionatorUpdate(fn)
  ask(auctionator(), "RegisterForDBUpdate", CALLER, fn)
end
