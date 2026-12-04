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

## For 0.2

| Question | Why |
|---|---|
| Trade window: which `TRADE_*` events fire, and how to read the other side's items and money (`C_TradeInfo` has only 4 functions; the old `GetTargetTradeMoney` / `GetTradeTargetItemInfo` aren't in the fan index) | order fulfilment, ledger |
| Can `C_TradeSkillUI.CraftEnchant` / `CraftRecipe` cast onto the "will not be traded" slot from a click? `IsEnchantTargetValid` exists | trade-window enchant bar |
| Is `InviteUnit` allowed from a whisper event (no click)? | opt-in auto-invite on "inv" |
| Blizzard's policy on automatic whispers (thank-you on payment) | opt-in thank-you |

## Test in the game

1. `/cm test` adds a fake lead from "Testbuyer". Open the feed with `/cm`.
2. Open the Enchanting window, then `/cm sync`: it should report the recipes you know.
3. In a capital city, watch for real requests in Trade. Anything misread goes in `tests/fixtures/chat.lua`.
4. Enter a dungeon and come out: `/cm market` hours should not count the time inside.
