-- Game adapter, the party: inviting. Part of ns.WoW (see Client.lua).
local _, ns = ...
local WoW = ns.WoW

--- Invites to the group. Only ever called from a click.
function WoW.invite(name)
  if C_PartyInfo and C_PartyInfo.InviteUnit then
    C_PartyInfo.InviteUnit(name)
  elseif InviteUnit then
    InviteUnit(name)
  end
end
