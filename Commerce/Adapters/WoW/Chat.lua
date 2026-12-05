-- Game adapter, chat: sending whispers and channel posts, finding a channel, and the chat box.
-- Part of ns.WoW (see Client.lua). Every call that might be missing is checked before use.
local _, ns = ...
local WoW = ns.WoW

--- Chat events Commerce listens to, and the channel label each is shown with.
WoW.CHAT_EVENTS = {
  CHAT_MSG_CHANNEL = "channel", CHAT_MSG_SAY = "Say", CHAT_MSG_YELL = "Yell",
  CHAT_MSG_WHISPER = "Whisper", CHAT_MSG_GUILD = "Guild",
}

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
