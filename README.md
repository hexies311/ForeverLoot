# ForeverLoot 0.2.0

A first-pass Master Loot helper for World of Warcraft: Forever (Interface 16001).

## Install
1. Extract the `ForeverLoot` folder.
2. Put it in your Forever client's `Interface/AddOns/` directory.
3. Enable ForeverLoot on the character-select AddOns screen (enable out-of-date addons if the client flags it).
4. Log in and type `/fl`.

## Use
- Type `/fl test` to enter a safe simulation with sample loot. Choose MS or OS on a sample item, then use GIVE beside a simulated roll to test award behavior. All simulated awards are print-only and never move real loot.
- Type `/fl live` to leave test mode and return to live loot handling.
- Open a corpse loot window. ForeverLoot opens its own loot list.
- Left-click an item to select it for roll tracking. Start a Main Spec or Off Spec roll to record incoming rolls; the selected row then shows "TRACKING".
- Shift-left-click an item while chat is open to insert its link without changing the selected item. Test-mode sample items are not linkable.
- Use the MS, OS, BANK, and DE buttons beneath an item. BANK and DE immediately attempt to award the item to the configured character.
- MS/OS announces the item and asks for `/roll 100`. A configurable timer (10 seconds by default) announces the remaining time at five-second marks in raid chat; timers under five seconds have no countdown messages. At the deadline, raid warning announces the result. In a party or solo, announcements use party or say instead.
- When time expires, new rolls are ignored and the result uses the current MS or OS priority. Ties are announced for a reroll; an empty roll is reported. The item is not awarded automatically.
- MS rolls rank by lowest +1 count first, then highest roll. OS rolls rank by roll value only. Each roll shows the player's count; tied leaders are highlighted.
- Only the first valid roll from each character is recorded while their entry remains; removing it allows them to roll again.
- Use X on the left to remove a roll or GIVE on the right to award the item. GIVE immediately attempts to award the item. Only an MS award adds +1; OS, BANK, and DE awards do not.
- The MS>OS+1 tab lists players who rolled or received an MS award and their counts. Use +, -, or RESET beside a player to adjust their count (minimum 0), or use CLEAR ALL and CONFIRM to remove the entire list. Records persist until cleared.
- In History, click a player to see their awarded items, then click an item to see its award details. Search or scroll the player dropdown to filter by recipient, or select ALL PLAYERS to see everyone. CLEAR removes all loot history.
- RESET ends the current roll and clears its entries; the item remains selected. Resetting, awarding early, replacing the roll, or clearing the loot slot cancels its timer. Selecting another item stops recording for the original item, but its timer continues and its result warns that tracking was interrupted.
- Open Settings to enter your designated bank and disenchanter character names and set the roll timer in whole seconds. Changes to the timer apply to the next roll. The quality-colored threshold buttons immediately set the group loot threshold.
- `/fl settings` opens settings. `/fl history` opens the addon window with recent history.
- Drag the bottom-right corner to resize the window and its contents proportionally. Its size and position are remembered.

## Feature showcase

### Loot and rolls
Track rolls and award loot from the item list. This example shows an MS roll in test mode, ordered by +1 priority.

![Loot list showing an active main spec roll in test mode](screenshots/loot-roll.png)

### Loot history
Expand a player and an item to see award details, or filter the list by player.

![Loot history showing a player's expanded item and award details](screenshots/loot-history.png)

### MS>OS+1
View and adjust each player's +1 count, or reset the list.

![MS greater than OS plus one tab with player counts and adjustment buttons](screenshots/ms-os-plus-one.png)

### Settings
Configure bank and disenchanter characters, the roll timer, and the loot threshold.

![Settings window showing character fields, roll timer, and loot threshold buttons](screenshots/settings.png)

## Important limitations in this first pass
- **One active roll at a time.** Plain `/roll` system messages do not identify which item they belong to. The addon blocks starting a second roll until the first is resolved/cleared, avoiding cross-attribution.
- **Roll parsing is English-client dependent** and should be tested with the exact system message format on your client.
- **Master loot only.** The recipient must appear in the game's current master-loot candidate list. The addon uses the built-in `GiveMasterLoot` action; it cannot bypass the game's eligibility rules.
- **Protected action / chat restrictions.** Forever may restrict chat messaging or loot actions in some states. If the client blocks an action, perform it after leaving combat or use the game's normal loot UI.
- **Countdown delivery.** Raid warnings require raid leader or assistant; otherwise results fall back to raid chat. Chat restrictions can prevent announcements, and frame delays can skip countdown numbers rather than sending them late. Test mode prints simulated announcements locally.
- **Award confirmation.** A live MS award adds +1 when its pending loot slot clears; the client event does not identify the recipient, so verify the award. If the loot window closes or confirmation times out after 10 seconds, no +1 is added. Test-mode counters are temporary and separate from saved counters.
- **Local records.** +1 records are local to this addon and are not synchronized with other players. Player names are matched case-insensitively without realm suffixes, as with roll tracking.
- The custom list reads the open loot slots. It attempts to hide the stock Blizzard loot frame out of combat so ForeverLoot is the primary visible loot window.
- This is an initial implementation and should be tested in a low-stakes group before raid use.

## Current status
This is a functional starting build, not a verified release. I cannot run the Forever client here, so the in-game event behavior, roll text, master-loot candidate mapping, and assignment action need validation in your client.

- **Precedence limitation:** WoW addons cannot take over or bypass protected Blizzard master-loot functions, nor can they guarantee overriding another addon. ForeverLoot can present its own primary interface and attempt to hide the default loot frame out of combat, but the game's protected loot distribution API remains authoritative.

## Developer testing
Run `lua tests\ui_test.lua` from the addon directory with Lua 5.1. The tests mock the WoW UI and do not replace in-game testing.
