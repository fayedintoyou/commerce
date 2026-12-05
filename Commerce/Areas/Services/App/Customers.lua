-- Services wiring: customers. The Customers window and the player's notes on them.
local _, ns = ...
local WoW, Util, app = ns.WoW, ns.Util, ns.app
local area = ns.Modules:area("services")

--- A customer by name, with or without the realm, any case.
function app:findCustomer(name)
  local want = name:lower()
  for full, customer in pairs(self.marketData.customers) do
    if full:lower() == want or Util.shortName(full):lower() == want then return customer end
  end
end

area:start(function(self)
  ns.Customers:init(self)
end)

area:window({ id = "customers", toggle = function() ns.Customers:toggle() end,
  feedLabel = "Customers", feedWidth = 76 })

area:command("customers", function()
  ns.Customers:toggle()
end)

area:command("note", function(self, rest)
  local name, text = rest:match("^(%S+)%s*(.-)$")
  local customer = name and self:findCustomer(name)
  if not customer then return WoW.print("No customer called " .. (name or "?") .. ".") end
  customer.note = text ~= "" and text or nil
  self.bus:emit("CustomersChanged")
  WoW.print(Util.shortName(customer.name) .. (customer.note and (": " .. customer.note) or ": note cleared."))
end)
