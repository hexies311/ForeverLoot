# ForeverLoot 0.2.0

A Master Loot helper for World of Warcraft: Forever (Interface 16001). This is a starting build; test it in a low-stakes group before using it in a raid.

## Table of contents
- [Feature showcase](#feature-showcase)
- [Installation](#installation)
- [Getting started](#getting-started)
- [Using ForeverLoot](#using-foreverloot)
  - [Loot and rolls](#loot-and-rolls)
  - [MS>OS+1 tracking](#msos1-tracking)
  - [History and settings](#history-and-settings)
- [Important limitations](#important-limitations)
- [Developer testing](#developer-testing)

## Feature showcase

### Active rolls
Track rolls and award loot from the item list. This example shows an MS roll in test mode, ordered by +1 priority.

![Loot list showing an active main spec roll in test mode](screenshots/loot-roll.png)

### Award history
Expand a player and an item to see award details, or filter the list by player.

![Loot history showing a player's expanded item and award details](screenshots/loot-history.png)

### Loot priority
View and adjust each player's +1 count, or reset the list.

![MS greater than OS plus one tab with player counts and adjustment buttons](screenshots/ms-os-plus-one.png)

### Settings window
Configure bank and disenchanter characters, the roll timer, and the loot threshold.

![Settings window showing character fields, roll timer, and loot threshold buttons](screenshots/settings.png)

## Installation
1. Extract the `ForeverLoot` folder into your Forever client's `Interface/AddOns/` directory.
2. Enable ForeverLoot on the character-select AddOns screen. Enable out-of-date addons if the client flags it.
3. Log in and type `/fl`.

## Getting started
- Use `/fl test` to try simulated loot. Choose MS or OS on a sample item, then use GIVE beside a simulated roll. Test-mode awards are print-only and never move real loot.
- Use `/fl live` to return to live loot handling. Test-mode counters are temporary and separate from saved counters.
- Open a corpse's loot window to display ForeverLoot's loot list. The addon attempts to hide the stock loot frame out of combat.
- Drag the bottom-right corner of the window to resize it. Its size and position are remembered.

## Using ForeverLoot

### Loot and rolls
1. Left-click an item to select it for tracking, then use MS or OS to start a Main Spec or Off Spec roll. The selected row shows "TRACKING".
2. Players use `/roll 100`. MS rolls are ranked by lowest +1 count first, then highest roll; OS rolls are ranked by roll value only. Each entry shows the player's count, and tied leaders are highlighted.
3. Use GIVE beside an entry to attempt to award the item, or X to remove that roll. The first valid roll from each character is recorded while their entry remains; removing it allows them to roll again.

MS and OS announce the item and start a configurable timer (10 seconds by default). In a raid, the remaining time is announced in raid chat at five-second marks, and the result is announced via raid warning at the deadline. Timers under five seconds have no countdown messages. In a party or solo, announcements use party or say instead.

After time expires, new rolls are ignored. Ties are announced for a reroll, and an empty roll is reported; the item is not awarded automatically. See [Important limitations](#important-limitations) for announcement and award restrictions.

- Use BANK or DE beneath an item to immediately attempt to award it to the configured character.
- Shift-left-click an item while chat is open to insert its link without changing the selection. Test-mode sample items are not linkable.
- RESET ends the current roll and clears its entries, leaving the item selected. Resetting, awarding early, replacing the roll, or clearing the loot slot cancels its timer. Selecting another item stops recording for the original item, but its timer continues and its result warns that tracking was interrupted.

### MS>OS+1 tracking
Only Main Spec awards can add +1; OS, BANK, and DE awards do not. The MS>OS+1 tab lists players who rolled or received an MS award. Use +, -, or RESET beside a player to adjust their count (minimum 0), or use CLEAR ALL and CONFIRM to remove the entire list. Records persist until cleared.

### History and settings
- In History, click a player to see their awarded items, then click an item to see its award details. Search or scroll the player dropdown to filter by recipient, or select ALL PLAYERS to see everyone. CLEAR removes all loot history.
- Open Settings to configure the bank and disenchanter characters and the roll timer in whole seconds. Timer changes apply to the next roll. The quality-colored threshold buttons immediately set the group loot threshold.
- Use `/fl history` to open History or `/fl settings` to open Settings.

## Important limitations
- **One active roll at a time.** Plain `/roll` system messages do not identify which item they belong to. The addon blocks starting a second roll until the first is resolved/cleared, avoiding cross-attribution.
- **Roll parsing is English-client dependent** and should be tested with the exact system message format on your client.
- **Master loot only.** The recipient must appear in the game's current master-loot candidate list. The addon uses the built-in `GiveMasterLoot` action; it cannot bypass the game's eligibility rules.
- **Protected action / chat restrictions.** Forever may restrict chat messaging or loot actions in some states. If the client blocks an action, perform it after leaving combat or use the game's normal loot UI.
- **Countdown delivery.** Raid warnings require raid leader or assistant; otherwise results fall back to raid chat. Chat restrictions can prevent announcements, and frame delays can skip countdown numbers rather than sending them late. Test mode prints simulated announcements locally.
- **Award confirmation.** A live MS award adds +1 when its pending loot slot clears; the client event does not identify the recipient, so verify the award. If the loot window closes or confirmation times out after 10 seconds, no +1 is added. Test-mode counters are temporary and separate from saved counters.
- **Local records.** +1 records are local to this addon and are not synchronized with other players. Player names are matched case-insensitively without realm suffixes, as with roll tracking.
- The custom list reads the open loot slots. It attempts to hide the stock Blizzard loot frame out of combat so ForeverLoot is the primary visible loot window.
- **Addon precedence.** Addons cannot bypass protected master-loot functions or guarantee overriding another addon. The game's loot distribution API remains authoritative.
- **Client verification.** In-game events, roll text, master-loot candidate mapping, and assignment actions need validation on your client.

## Developer testing
Run `lua tests\ui_test.lua` from the addon directory with Lua 5.1. The tests mock the WoW UI and do not replace in-game testing.
