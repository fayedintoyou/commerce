-- Commerce's own events, so services and UI don't call each other directly.
-- Names in use: "LeadAdded", "LeadUpdated", "LeadsChanged", "KnowledgeChanged", "AvailabilityChanged".
local _, ns = ...
local EventBus = {}
EventBus.__index = EventBus
ns.EventBus = EventBus

function EventBus.new()
  return setmetatable({ handlers = {} }, EventBus)
end

function EventBus:on(name, handler)
  self.handlers[name] = self.handlers[name] or {}
  table.insert(self.handlers[name], handler)
end

function EventBus:emit(name, ...)
  for _, handler in ipairs(self.handlers[name] or {}) do
    handler(...)
  end
end
