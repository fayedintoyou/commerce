-- Fakes what Adapters/WoW/Party.lua talks to: invites.
return function(G, calls)
  G.C_PartyInfo = { InviteUnit = function(name) table.insert(calls.invites, name) end }
end
