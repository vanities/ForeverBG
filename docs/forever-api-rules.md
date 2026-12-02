# What addons may do on WoW Forever (client 1.60.1)

Source of truth: Blizzard's own UI code for this exact build, mirrored at
https://github.com/Gethe/wow-ui-source/tree/forever (local clone: `~/src/wow-ui-forever`).
The generated API docs in `Interface/AddOns/Blizzard_APIDocumentationGenerated/` mark every function's
restrictions. `/api` in game shows the same docs. Check new API use against them **before** testing in game.

## 1. Restriction states (C_RestrictedActions)

The client has six named addon-restriction states (`Enum.AddOnRestrictionType`):

| Type | Active when |
|---|---|
| Combat (0) | you are actively affecting combat |
| Encounter (1) | you are in an instance boss encounter |
| ChallengeMode (2) | in an active, unfinished keystone dungeon |
| PvPMatch (3) | in an active, unfinished PvP match (battlegrounds) |
| Map (4) | on a map that applies addon restrictions |
| Chat (5) | addon chat communication is restricted |

- `C_RestrictedActions.IsAddOnRestrictionActive(type)` / `GetAddOnRestrictionState(type)`
  (states: Inactive, Activating, Active).
- Event `ADDON_RESTRICTION_STATE_CHANGED(type, state)` fires *before* a restriction turns on and *after* it
  turns off. Use it instead of polling.
- `C_ChatInfo.InChatMessagingLockdown()` = "API security restrictions regarding chat messaging are in effect".
  On: boss encounters, keystone runs, active PvP matches (battlegrounds), restricted maps (dungeons/raids).
  **Confirmed on Forever:** in battlegrounds it returned true (ForeverBG v1.2.1 took its "locked" branch).
- **Test without a BG:** `/console addonChatRestrictionsForced 1` forces chat lockdown until the client restarts.

## 2. Secret values

A secret value can be passed around and displayed by the game's own widgets, but addon code can't do
arithmetic, compare it, concatenate it, or use it as a table key. Doing that throws
"attempt to perform arithmetic on a secret number value (execution tainted by '<addon>')".
Allowed: storing, passing to functions, `..` / `string.format` (the result is secret too), `if x then`, `type(x)`.
Not allowed: arithmetic, comparisons, `#`, indexing, table keys, `tonumber`. Secrets saved to SavedVariables
come back as nil. Guard with `issecretvalue(v)` / `canaccessvalue(v)` (our `ns.safe` / `M.safe`).
Also secret: `UnitHealth` (always); every `CHAT_MSG_*` event payload during chat lockdown; creature
names/GUIDs in instances. `GetTime` is never secret. Forever 1.60.1 also obfuscates realm/spawn parts of
GUIDs and returns empty `GetRealmName`.

When return values become secret (doc flags, with counts in this build):

| Flag | Count | Meaning |
|---|---|---|
| SecretInChatMessagingLockdown | 100 | secret while chat lockdown is on (chat, guild, calendar, club, LFG list) |
| SecretWhenUnitStatsRestricted | 63 | unit stats (e.g. GetUnitSpeed) |
| SecretWhenUnitIdentityRestricted | 35 | UnitGUID, UnitClass, ... |
| SecretWhenUnitNameIdentityRestricted | 1 | UnitName |
| SecretWhenUnitAuraRestricted | 23 | auras |
| SecretWhenAnchoringSecret | 23 | frame geometry (GetRight, GetWidth, GetStringWidth...) once a frame's anchoring is secret |
| SecretWhenUnitSpellCastRestricted | 21 | UnitCastingInfo / UnitChannelInfo |
| SecretWhenCooldownsRestricted | 15 | cooldowns |
| SecretInActivePvPMatch | 2 | C_PvP.GetScoreInfo / GetScoreInfoByPlayerGuid |
| SecretWhenInCombat | 4 | damage meter sessions |

`SecretArguments = AllowedWhenUntainted / AllowedWhenTainted / NotAllowed` is about *passing* secrets
**into** a function, not about what it returns.

### What our addons read

- **ForeverBG:** `C_UIWidgetManager`, `C_AreaPoiInfo`, `C_Map`, `C_PvP.GetActiveMatchDuration`,
  `GetBattlefield*`, `GetAreaSpiritHealerTime`, `GetCorpseRecoveryDelay`, `UnitFactionGroup`, `UnitIsDeadOrGhost`.
  None of these has a secret-return flag. Keep `ns.safe` anyway; the legacy globals are undocumented.
- **WFVendor:** `UnitName`, `UnitGUID`, `UnitClass`, `UnitCastingInfo`, `UnitChannelInfo`, `GetUnitSpeed` **can be
  secret**. Every use must go through `M.safe`. Scoreboard data (`C_PvP.GetScoreInfo*`) is secret during a match.

## 3. Combat log

`COMBAT_LOG_EVENT_UNFILTERED` and `COMBAT_LOG_EVENT` are marked `HasRestrictions`: addons can't register them
on this client (retail 12.0 fires `ADDON_ACTION_FORBIDDEN` when you register them). Don't use them. Check with
`/dump C_CombatLog.IsCombatLogRestricted()`. Nearest substitutes: `UNIT_DIED`, `PARTY_KILL`, `C_DamageMeter`.

## 4. Chat: never touch the chat box from addon code

Taint: anything addon code writes is marked as coming from that addon. When Blizzard's code later reads it,
Blizzard's code runs "tainted", and tainted code is blocked from restricted actions.

- `ChatFrameUtil.OpenChat` / `ChatFrame_OpenChat` called by an addon stores the edit box in the global
  `ACTIVE_CHAT_EDIT_BOX` from tainted code. From then on, every chat activation, link insert and send
  runs tainted. During lockdown `UpdateHeader` reads frame geometry (`header:GetRight()`), which is now secret.
  It errors (`ChatFrameEditBox.lua:713 ... tainted by 'ForeverBG'`), and sends/links fail **for the rest of the
  session**. Only `/reload` clears it.
  (Seen 2026-12-02 with ForeverBG v1.2.1. OneForAll's "Message history" does the same kind of thing with
  `editBox:SetAttribute("chatType")` and `SetText`.)
- `SendChatMessage` / `C_ChatInfo.SendChatMessage` is `HasRestrictions` and is blocked while chat lockdown is
  on. Capping (BigWigsMods) hits the same wall: issue #189, "Blizzard restricted this".
- **Rules:**
  - Check `C_ChatInfo.InChatMessagingLockdown()` (or the Chat restriction state) before sending.
  - While locked, show the text to the player only (print). Never hand it to the chat box.
  - Never call `OpenChat`, `ActivateChat`, `editBox:SetText`, or `editBox:SetAttribute` from addon code.
  - `hooksecurefunc` on chat functions is fine only if the hook doesn't write to the edit box.
  - Inserting an item link: `ChatFrameUtil.InsertLink(link)` (`ChatEdit_InsertLink` is its deprecated alias) only
    inserts into a chat box the player already opened; it doesn't activate one. Blizzard's own buttons use it.
    Only call it from a click, and don't fall back to `OpenChat` when it returns false.

- The old names (`ChatFrame_OpenChat`, `ChatEdit_InsertLink`, ...) live in `Deprecated_ChatFrame.lua` and only
  exist with the `loadDeprecationFallbacks` setting. Call `ChatFrameUtil.*`.

## 5. Blocked-action events

`ADDON_ACTION_BLOCKED(addon, func)` / `ADDON_ACTION_FORBIDDEN(addon, func)` fire when an addon's call is
refused. Both addons log these (`ns.db.lastBlocked`, `/wfm blocked`). Check the log
(`_forever_/Logs/General.log`, lines with "tainted by") before guessing.

## Sources

- Blizzard UI code, forever branch: https://github.com/Gethe/wow-ui-source/tree/forever
- https://warcraft.wiki.gg/wiki/Secret_Values
- https://warcraft.wiki.gg/wiki/Patch_12.0.0/API_changes/notes
- https://warcraft.wiki.gg/wiki/Patch_12.0.5/API_changes/notes
- https://warcraft.wiki.gg/wiki/API_C_ChatInfo.InChatMessagingLockdown
- https://warcraft.wiki.gg/wiki/ADDON_RESTRICTION_STATE_CHANGED
- https://warcraft.wiki.gg/wiki/COMBAT_LOG_EVENT_UNFILTERED
- Capping issue #189 (Shift/Ctrl-click to chat does nothing on Forever): https://github.com/BigWigsMods/Capping/issues/189
- Edit box taint discussion: https://wowinterface.com/forums/showthread.php?p=345282
- Forever 1.60.1 addon changes: https://www.warcrafttavern.com/forever/news/layer-hopping-functionality-will-be-reduced-for-addons-in-wow-forever/
