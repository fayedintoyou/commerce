-- The one object every area's wiring and windows share. Core fills in what belongs to no area:
--   app.bus         the EventBus (areas talk to each other here, or through ns.Modules:find)
--   app.now         the clock (set by Bootstrap.lua from the adapter)
--   app.db          CommerceDB once loaded; app.db.settings holds every area's settings
--   app.enchanting  the Enchanting profession: catalog, vocabulary, index, parser
--   app.marketData  this realm-and-faction's saved table; app.character this character's
-- An area adds its own services and actions to it from its App/ files (app.orders, app:whisper(lead), ...)
-- and uses only its own and Core's: what another area put here is that area's business.
local _, ns = ...
ns.app = { bus = ns.EventBus.new() }
