-- Everything that talks to the game client. Services never call the game; they get what they need from here.
-- Each call that might not exist on WoW Forever is checked before use. See docs/platform.md for what has
-- and hasn't been confirmed in the client.
local _, ns = ...
local WoW = {}
ns.WoW = WoW

local ENCHANTING_SKILL_LINE = 333

function WoW.now()
  return time()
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

--- The enchanting window is open: read which of `ids` this character has learned.
--- Returns a set of learned ids, or nil when the open profession isn't Enchanting or the API is missing.
function WoW.readKnownRecipes(ids)
  local api = C_TradeSkillUI
  if not api or not api.GetRecipeInfo or not api.GetBaseProfessionInfo then return nil end
  local base = api.GetBaseProfessionInfo()
  if not base or (base.professionID ~= ENCHANTING_SKILL_LINE and base.parentProfessionID ~= ENCHANTING_SKILL_LINE) then
    return nil
  end
  local known = {}
  for _, id in ipairs(ids) do
    local info = api.GetRecipeInfo(id)
    if info and info.learned then known[id] = true end
  end
  return known
end

--- Without the window open: the recipes the character knows as spells, if the client says so.
function WoW.guessKnownRecipes(ids)
  if not IsPlayerSpell then return nil end
  local known, any = {}, false
  for _, id in ipairs(ids) do
    if IsPlayerSpell(id) then known[id] = true any = true end
  end
  return any and known or nil
end

local function send(message, kind, target)
  local f = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
  f(message, kind, nil, target)
end

--- Sends a whisper. Only ever called from a click.
function WoW.whisper(name, message)
  send(message, "WHISPER", name)
end

--- Opens the chat box with "/w name " ready to type.
function WoW.startWhisper(name)
  if ChatFrame_SendTell then
    ChatFrame_SendTell(name)
  elseif ChatFrameUtil and ChatFrameUtil.SendTell then
    ChatFrameUtil.SendTell(name)
  end
end

--- Invites to the group. Only ever called from a click.
function WoW.invite(name)
  if C_PartyInfo and C_PartyInfo.InviteUnit then
    C_PartyInfo.InviteUnit(name)
  elseif InviteUnit then
    InviteUnit(name)
  end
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

--- Chat events Commerce listens to, and the channel label each is shown with.
WoW.CHAT_EVENTS = {
  CHAT_MSG_CHANNEL = "channel", CHAT_MSG_SAY = "Say", CHAT_MSG_YELL = "Yell",
  CHAT_MSG_WHISPER = "Whisper", CHAT_MSG_GUILD = "Guild",
}
