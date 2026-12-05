-- The game adapter: everything that talks to the game client. Services never call the game; they get what
-- they need from here. It's one table, ns.WoW, filled by one file per thing it talks to (Chat, Party,
-- Trade, TradeSkill, Items, Merchant, Auctionator); this file makes the table and holds what belongs to
-- the client itself: the clock, timers, names, realm, instances, printing and the alert sound.
-- Each call that might not exist on WoW Forever is checked before use. See docs/platform.md for what has
-- and hasn't been confirmed in the client.
local _, ns = ...
local WoW = {}
ns.WoW = WoW

function WoW.now()
  return time()
end

--- Every name Commerce stores is "Name-Realm". Chat already names senders that way; the trade window and
--- others leave the realm off for people on ours.
function WoW.fullName(name)
  if not name or name:find("-", 1, true) then return name end
  local realm = GetNormalizedRealmName and GetNormalizedRealmName()
  if not realm or realm == "" then realm = (GetRealmName() or ""):gsub("[%s%-]", "") end
  return name .. "-" .. realm
end

function WoW.playerName()
  return UnitName("player")
end

--- The market this character trades in: its realm and faction (they share Trade chat and an auction house).
function WoW.marketKey()
  return (GetRealmName() or "?") .. "-" .. (UnitFactionGroup("player") or "?")
end

function WoW.characterKey()
  return (UnitName("player") or "?") .. "-" .. (GetRealmName() or "?")
end

function WoW.inInstance()
  local inInstance = IsInInstance()
  return inInstance and true or false
end

--- Inside instances chat reaches addons as secret values (Midnight's rules, which Forever carries).
--- A secret can't be read or compared, so such messages are skipped.
function WoW.isSecret(value)
  return issecretvalue ~= nil and issecretvalue(value) or false
end

--- Calls api[name](...) if it exists, giving its first result; nil if it's missing or throws.
function WoW.ask(api, name, ...)
  if not api or type(api[name]) ~= "function" then return nil end
  local ok, value = pcall(api[name], ...)
  if ok then return value end
  return nil
end

--- Runs `fn` after `seconds` (at once if the client has no timer).
function WoW.after(seconds, fn)
  if C_Timer and C_Timer.After then C_Timer.After(seconds, fn) else fn() end
end

function WoW.alert()
  if PlaySound and SOUNDKIT and SOUNDKIT.TELL_MESSAGE then
    PlaySound(SOUNDKIT.TELL_MESSAGE)
  end
  if FlashClientIcon then FlashClientIcon() end
end

function WoW.print(message)
  print("|cffd8b25bCommerce|r " .. message)
end
