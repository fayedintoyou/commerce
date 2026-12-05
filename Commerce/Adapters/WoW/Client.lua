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

-- Craft prices (0.5) ---------------------------------------------------------------------------------

local CALLER = "Commerce" -- how Commerce names itself to Auctionator's API

local function auctionator()
  return Auctionator and Auctionator.API and Auctionator.API.v1
end

local function ask(api, name, ...)
  if not api or type(api[name]) ~= "function" then return nil end
  local ok, value = pcall(api[name], ...)
  if ok then return value end
  return nil
end

function WoW.hasAuctionator()
  return auctionator() ~= nil
end

--- Auctionator's last scanned price per unit, in copper; nil if it has none.
function WoW.auctionPrice(itemId)
  local price = ask(auctionator(), "GetAuctionPriceByItemID", CALLER, itemId)
  return type(price) == "number" and price > 0 and price or nil
end

--- Days since Auctionator last saw the item, if it says.
function WoW.auctionAge(itemId)
  local age = ask(auctionator(), "GetAuctionAgeByItemID", CALLER, itemId)
  return type(age) == "number" and age or nil
end

--- What Auctionator recorded a merchant charging, per unit; nil if nothing.
function WoW.auctionatorVendorPrice(itemId)
  local price = ask(auctionator(), "GetVendorPriceByItemID", CALLER, itemId)
  return type(price) == "number" and price > 0 and price or nil
end

--- Calls `fn` whenever an Auctionator scan replaces its prices.
function WoW.onAuctionatorUpdate(fn)
  ask(auctionator(), "RegisterForDBUpdate", CALLER, fn)
end

--- Runs `fn` after `seconds` (at once if the client has no timer).
function WoW.after(seconds, fn)
  if C_Timer and C_Timer.After then C_Timer.After(seconds, fn) else fn() end
end

local itemCache = {}

--- { name, link, quality, itemLevel, sellPrice, classId } for an item; nil until the client has its details
--- (it fetches them, and GET_ITEM_INFO_RECEIVED says when they've come).
function WoW.itemInfo(itemId)
  if not itemId then return nil end
  local cached = itemCache[itemId]
  if cached then return cached end
  local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if not f then return nil end
  local answers = { pcall(f, itemId) }
  if not answers[1] or not answers[2] then return nil end
  local info = {
    name = answers[2], link = answers[3], quality = tonumber(answers[4]), itemLevel = tonumber(answers[5]),
    sellPrice = tonumber(answers[12]), classId = tonumber(answers[13]),
  }
  itemCache[itemId] = info
  return info
end

--- The item id in a link or a number.
function WoW.itemId(linkOrId)
  return tonumber(linkOrId) or (type(linkOrId) == "string" and tonumber(linkOrId:match("item:(%d+)"))) or nil
end

--- What the open merchant sells for plain money: { { itemId, price (for the pack), count } }.
function WoW.merchantItems()
  local slots = {}
  if not GetMerchantNumItems or not GetMerchantItemID then return slots end
  for index = 1, GetMerchantNumItems() or 0 do
    local itemId = GetMerchantItemID(index)
    local info = C_MerchantFrame and C_MerchantFrame.GetItemInfo and ask(C_MerchantFrame, "GetItemInfo", index)
    if type(info) ~= "table" and GetMerchantItemInfo then
      local _, _, price, count, _, purchasable, _, extendedCost = GetMerchantItemInfo(index)
      info = { price = price, stackCount = count, isPurchasable = purchasable, hasExtendedCost = extendedCost }
    end
    if itemId and type(info) == "table" and info.isPurchasable ~= false and not info.hasExtendedCost
      and not info.currencyID and (tonumber(info.price) or 0) > 0 then
      table.insert(slots, { itemId = itemId, price = tonumber(info.price), count = tonumber(info.stackCount) or 1 })
    end
  end
  return slots
end

-- Professions ---------------------------------------------------------------------------------------

--- The client is rebuilding the open profession's list (it arrives in bursts).
function WoW.professionChanging()
  local api = C_TradeSkillUI
  return api ~= nil and type(api.IsDataSourceChanging) == "function" and api.IsDataSourceChanging() == true
end

-- False for someone else's list: a linked profession, a guild's, an NPC's. A flag can come back secret,
-- which can't be tested, so any error means "not ours".
local function ownList(api)
  for _, name in ipairs({ "IsNPCCrafting", "IsTradeSkillGuild", "IsTradeSkillLinked" }) do
    if type(api[name]) == "function" then
      local ok, flag = pcall(function() return api[name]() and true or false end)
      if not ok or flag then return false end
    end
  end
  return true
end

-- A schematic's reagents that a craft always uses (optional and finishing slots left out).
local function reagentsOf(schematic)
  local basic = Enum and Enum.CraftingReagentType and Enum.CraftingReagentType.Basic
  local slots = {}
  for _, slot in ipairs(type(schematic.reagentSlotSchematics) == "table" and schematic.reagentSlotSchematics or {}) do
    local qty = tonumber(slot.quantityRequired) or 0
    if qty > 0 and type(slot.reagents) == "table" and (basic == nil or slot.reagentType == nil or slot.reagentType == basic) then
      local ids = {}
      for _, reagent in ipairs(slot.reagents) do
        local id = reagent.itemID or (type(reagent.reagent) == "table" and reagent.reagent.itemID)
        if id then table.insert(ids, id) end
      end
      if #ids > 0 then table.insert(slots, { ids = ids, qty = qty }) end
    end
  end
  return slots
end

--- One recipe as RecipeBook keeps it, from the client's schematic; nil if it has none.
function WoW.recipeData(recipeId, schematic)
  local api = C_TradeSkillUI
  if not api then return nil end
  schematic = type(schematic) == "table" and schematic or ask(api, "GetRecipeSchematic", recipeId, false)
  if type(schematic) ~= "table" then return nil end
  local info = ask(api, "GetRecipeInfo", recipeId)
  local output = schematic.outputItemID
  if not output then
    local data = ask(api, "GetRecipeOutputItemData", recipeId)
    output = type(data) == "table" and data.itemID or nil
  end
  local fewest = tonumber(schematic.quantityMin) or 1
  return {
    name = (type(info) == "table" and info.name) or schematic.name or ("recipe " .. recipeId),
    output = output, made = { fewest, tonumber(schematic.quantityMax) or fewest },
    reagents = reagentsOf(schematic),
  }
end

--- The open profession window, if it's this character's own and its list has settled:
--- { id, name, learned = { recipe ids }, recipes = { [id] = RecipeBook recipe } }.
function WoW.readOpenProfession()
  local api = C_TradeSkillUI
  if not api or type(api.GetRecipeInfo) ~= "function" or WoW.professionChanging() then return nil end
  local list = api.GetAllRecipeIDs or api.GetFilteredRecipeIDs
  local base = ask(api, "GetBaseProfessionInfo")
  if not list or type(base) ~= "table" or not base.professionID or base.professionID == 0 or not ownList(api) then
    return nil
  end
  local read = { id = base.professionID, name = base.professionName or tostring(base.professionID), learned = {}, recipes = {} }
  local ok, ids = pcall(list)
  local seen = {}
  for _, id in ipairs(ok and type(ids) == "table" and ids or {}) do
    if not seen[id] then
      seen[id] = true
      local info = ask(api, "GetRecipeInfo", id)
      -- Gathering entries (Herbalism, Fishing) aren't crafts.
      if type(info) == "table" and info.learned and not info.isDummyRecipe and not info.isGatheringRecipe then
        table.insert(read.learned, id)
        read.recipes[id] = WoW.recipeData(id)
      end
    end
  end
  return read
end

--- The character's professions from the spellbook: { { id = skill line, name } }.
function WoW.characterProfessions()
  local list, seen = {}, {}
  if not GetProfessions or not GetProfessionInfo then return list end
  local slots = { GetProfessions() }
  for i = 1, 5 do
    local index = slots[i]
    if index then
      local values = { pcall(GetProfessionInfo, index) }
      local name, skillLine = values[2], values[8]
      if values[1] and name and skillLine and skillLine ~= 0 and not seen[skillLine] then
        seen[skillLine] = true
        table.insert(list, { id = skillLine, name = name })
      end
    end
  end
  return list
end

--- Opens a profession's window. Only from a click: the client refuses it from a timer.
function WoW.openProfession(skillLine)
  if InCombatLockdown and InCombatLockdown() then return false end
  local api = C_TradeSkillUI
  if not api or type(api.OpenTradeSkill) ~= "function" then return false end
  local ok, opened = pcall(api.OpenTradeSkill, skillLine)
  return ok and opened ~= false
end

--- Opens a recipe in its profession's window. Only from a click.
function WoW.openRecipe(recipeId)
  local api = C_TradeSkillUI
  if not api or type(api.OpenRecipe) ~= "function" then return false end
  return (pcall(api.OpenRecipe, recipeId))
end
