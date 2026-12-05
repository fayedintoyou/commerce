-- Commerce's own events, so services and UI don't call each other directly.
-- It's also how areas talk to each other. The names in use are listed in docs/design.md, "Areas".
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
