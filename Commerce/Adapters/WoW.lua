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

-- Trading ------------------------------------------------------------------------------------------

local TRADE_SLOTS = 6 -- the slots that change hands; slot 7 is "will not be traded", where enchants go

--- The other side of the open trade, as "Name" or "Name-Realm".
function WoW.tradePartner()
  local name, realm = UnitName("NPC")
  if not name then return nil end
  return (realm and realm ~= "") and (name .. "-" .. realm:gsub("[%s%-]", "")) or WoW.fullName(name)
end

local function itemsOf(linkOf, infoOf)
  local items = {}
  if not linkOf then return items end
  for slot = 1, TRADE_SLOTS do
    local link = linkOf(slot)
    local id = link and tonumber(link:match("item:(%d+)"))
    if id then
      local count = infoOf and select(3, infoOf(slot)) or 1
      items[id] = (items[id] or 0) + (count or 1)
    end
  end
  return items
end

--- What both sides have put up right now.
function WoW.tradeSnapshot()
  return {
    theirMoney = GetTargetTradeMoney and tonumber(GetTargetTradeMoney()) or 0,
    myMoney = GetPlayerTradeMoney and tonumber(GetPlayerTradeMoney()) or 0,
    theirItems = itemsOf(GetTradeTargetItemLink, GetTradeTargetItemInfo),
    myItems = itemsOf(GetTradePlayerItemLink, GetTradePlayerItemInfo),
  }
end

--- The game's "Trade complete." message, to compare UI_INFO_MESSAGE against.
function WoW.isTradeComplete(message)
  return ERR_TRADE_COMPLETE ~= nil and message == ERR_TRADE_COMPLETE
end

function WoW.enchantingOpen()
  local api = C_TradeSkillUI
  local base = api and api.GetBaseProfessionInfo and api.GetBaseProfessionInfo()
  return base ~= nil and (base.professionID == ENCHANTING_SKILL_LINE or base.parentProfessionID == ENCHANTING_SKILL_LINE)
end

--- Casts an enchant onto the item in the trade's "will not be traded" slot. Only ever called from a click.
--- Returns nil when it went ahead, or a reason it couldn't.
function WoW.enchantTradeItem(recipeId)
  local api = C_TradeSkillUI
  if not api or not api.CraftRecipe then return "This client can't cast enchants for addons." end
  if not WoW.enchantingOpen() then
    if api.OpenTradeSkill then api.OpenTradeSkill(ENCHANTING_SKILL_LINE) end
    return "Opening Enchanting. Click again once it's open."
  end
  api.CraftRecipe(recipeId)
  if ClickTargetTradeButton then
    ClickTargetTradeButton(TRADE_ENCHANT_SLOT or (TRADE_SLOTS + 1))
  end
  return nil
end

-- Adverts and links ----------------------------------------------------------------------------------

--- The number of the active channel called `name`: "Trade" finds "Trade - City", not "Tradehub", and not
--- a channel that's listed but off (Trade outside a city).
function WoW.findChannel(name)
  if not GetChannelList then return nil end
  local list = { GetChannelList() }
  local want = name:lower()
  for i = 1, #list, 3 do
    local id, channelName, disabled = list[i], list[i + 1], list[i + 2]
    if type(channelName) == "string" and not disabled then
      local base = channelName:lower():match("^(.-)%s+%-%s+") or channelName:lower()
      if base == want or channelName:lower() == want then return id end
    end
  end
  return nil
end

--- Posts to a numbered channel. Only ever called from a click or a typed command (the game requires it).
function WoW.postToChannel(message, channelId)
  send(message, "CHANNEL", channelId)
end

function WoW.recipeLink(id)
  if C_TradeSkillUI and C_TradeSkillUI.GetRecipeLink then
    local link = C_TradeSkillUI.GetRecipeLink(id)
    if link then return link end
  end
  if C_Spell and C_Spell.GetSpellLink then return C_Spell.GetSpellLink(id) end
  if GetSpellLink then return GetSpellLink(id) end
  return nil
end

--- A link to the enchanting book, which others click to browse your recipes. Needs Enchanting open
--- (the link is of whichever profession window is open).
function WoW.professionLink()
  if not WoW.enchantingOpen() then return nil end
  if C_TradeSkillUI and C_TradeSkillUI.GetTradeSkillListLink then return C_TradeSkillUI.GetTradeSkillListLink() end
  return nil
end

--- Puts text (usually a link) into the chat box, opening it if needed. Done on the next frame: a typed
--- command runs while its own chat box is still open, and the game clears that box right after.
function WoW.insertIntoChat(text)
  local function insert()
    local into = ChatEdit_InsertLink or (ChatFrameUtil and ChatFrameUtil.InsertLink)
    if into and into(text) then return end
    local open = ChatFrame_OpenChat or (ChatFrameUtil and ChatFrameUtil.OpenChat)
    if open then open(text) end
  end
  if C_Timer and C_Timer.After then C_Timer.After(0, insert) else insert() end
end
