-- Fakes what Adapters/WoW/Chat.lua talks to: sending chat, the channel list, the chat box.
return function(G, calls)
  G.C_ChatInfo = { SendChatMessage = function(msg, kind, _, target) table.insert(calls.whispers, { target, msg, kind }) end }
  G.GetChannelList = function() return 1, "General - Orgrimmar", false, 3, "Tradehub", false, 2, "Trade - City", false end
  calls.chatBox = {}
  -- While a typed command runs, the chat box is still open and is cleared right after: anything inserted
  -- then is lost. That's modelled by G.typing.
  G.ChatEdit_InsertLink = function(text)
    if not G.typing then table.insert(calls.chatBox, text) end
    return true
  end
  G.typed = function(command) G.typing = true G.SlashCmdList.COMMERCE(command) G.typing = false end
end
