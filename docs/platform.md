# WoW Forever platform notes

What Commerce assumes about the Forever client, and whether each assumption has been checked in the game.
Fan sites are the source for most of this (December 2026). Blizzard hasn't published a Forever addon
reference, so check in the client before relying on anything marked *unverified*.

To check the build: `/dump select(4, GetBuildInfo())`. To check that a function exists: `/dump C_TradeSkillUI.GetRecipeInfo`.

| Assumption | Used by | Status |
|---|---|---|
| Interface number is 16001 (client 1.60.1) | `Commerce.toc` | unverified: from Questie's Forever TOC |
| `CHAT_MSG_CHANNEL` reaches addons readable in cities (Trade, General, LFG) | live feed, market | unverified |
| Inside instances chat arrives as secret values; `issecretvalue` exists | `WoW.isSecret` | unverified: Blizzard Discord remark that Midnight's rules apply |
| Addons can't send chat inside instances | Whisper button | unverified; the button is a click outside instances in practice |
| `C_TradeSkillUI.GetBaseProfessionInfo().professionID` is 333 for Enchanting | known-recipe sync | unverified |
| `C_TradeSkillUI.GetRecipeInfo(spellId).learned` is right for every catalog recipe | known-recipe sync | unverified: catalog ids are anvil's spell ids |
| `IsPlayerSpell(spellId)` knows learned enchants without the window open | first sync | unverified; it's a fallback only |
| `C_ChatInfo.SendChatMessage(msg, "WHISPER", nil, name)` from a click | Whisper button | unverified |
| `C_PartyInfo.InviteUnit(name)` from a click | Invite button | unverified |
| `ChatFrame_SendTell` or `ChatFrameUtil.SendTell` opens a whisper box | shift-click Whisper | unverified |
| `C_Timer.NewTicker`, `BackdropTemplate`, `UIPanelButtonTemplate` | UI | unverified (standard on modern clients) |
| `PlaySound(SOUNDKIT.TELL_MESSAGE)`, `FlashClientIcon` | alerts | unverified |

## Trading (0.2)

| Assumption | Used by | Status |
|---|---|---|
| `TRADE_SHOW`, `TRADE_CLOSED`, `TRADE_ACCEPT_UPDATE(mine, theirs)`, `TRADE_MONEY_CHANGED`, `TRADE_TARGET_ITEM_CHANGED` fire | `TradeService` | in the fan index's `C_TradeInfo` events; unverified |
| `UnitName("NPC")` is the trade partner, with no realm for people on ours | trade partner | unverified |
| Chat names senders "Name-Realm", and `GetNormalizedRealmName()` gives the same realm spelling | matching chat to trades (`WoW.fullName`) | unverified; if chat leaves our realm off, `fullName` adds it anyway |
| `GetTargetTradeMoney`, `GetPlayerTradeMoney`, `GetTradeTargetItemLink`, `GetTradeTargetItemInfo` (count is the 3rd return) exist as globals | trade snapshot | not in the fan index (it lists no globals); the trade window itself needs them; unverified |
| `UI_INFO_MESSAGE` carries `ERR_TRADE_COMPLETE` when a trade finishes | trade completion | unverified; a close after both accepted also counts |
| `UNIT_SPELLCAST_SUCCEEDED("player", guid, spellId)` with the enchant's spell id | enchant cast in the trade | unverified |
| `C_TradeSkillUI.CraftRecipe(id)` then `ClickTargetTradeButton(7)` from one click enchants their item | trade bar | unverified, and the weakest guess here: newer clients enchant through `CraftEnchant`, and `IsEnchantTargetValid` exists |
| `GetBaseProfessionInfo()` reflects the open profession window, not the last one opened | `WoW.enchantingOpen` | unverified |
| `TRADE_ACCEPT_UPDATE` sends 1/0 (true/false also accepted) | trade completion | unverified |
| `InviteUnit` works from a whisper event, without a click | `/cm autoinvite` (off by default) | unverified |
| An automatic thank-you whisper is acceptable to Blizzard | `/cm thanks on` (off by default) | unverified |

## Adverts and links (0.3)

| Assumption | Used by | Status |
|---|---|---|
| `GetChannelList()` returns id, name, disabled for each joined channel | finding Trade | unverified |
| `SendChatMessage(msg, "CHANNEL", nil, id)` works from a click or typed command (it's blocked otherwise) | Post button, `/cm ad post` | unverified |
| `C_TradeSkillUI.GetRecipeLink(id)` (or `C_Spell.GetSpellLink`) links an enchant | `/cm link` | unverified |
| `C_TradeSkillUI.GetTradeSkillListLink()` links the open profession | `/cm book`, Link book | unverified |
| `ChatEdit_InsertLink` or `ChatFrameUtil.InsertLink` puts text in the chat box | links | unverified |

## Test in the game

1. `/cm test` adds a fake lead from "Testbuyer". Open the feed with `/cm`.
2. Open the Enchanting window, then `/cm sync`: it should report the recipes you know.
3. In a capital city, watch for real requests in Trade. Anything misread goes in `tests/fixtures/chat.lua`.
4. Enter a dungeon and come out: `/cm market` hours should not count the time inside.
5. With a friend (a trade needs a real player): they say "LF ench crusader my mats". Open Enchanting, trade them, click the enchant on the bar beside the trade window,
   both accept. `/cm orders` should show it done and paid, and `/cm ledger` the gold.
6. `/cm ad`, then **Post to Trade** in a city: the advert should appear in Trade. `/cm link crusader` and
   `/cm book` (with Enchanting open) should put links in the chat box.
7. `/cm market`: the window opens, Escape closes it, rows page, hovering shows materials.
