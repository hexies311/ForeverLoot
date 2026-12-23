# ForeverLoot 0.2.0

A first-pass Master Loot helper for World of Warcraft: Forever (Interface 16001).

## Install
1. Extract the `ForeverLoot` folder.
2. Put it in your Forever client's `Interface/AddOns/` directory.
3. Enable ForeverLoot on the character-select AddOns screen (enable out-of-date addons if the client flags it).
4. Log in and type `/fl`.

## Use
- Type `/fl test` to enter a safe simulation with sample loot. Right-click a sample item, choose MS or OS, and right-click a simulated roll entry to test award behavior. All simulated awards are print-only and never move real loot.
- Type `/fl live` to leave test mode and return to live loot handling.
- Open a corpse loot window. ForeverLoot opens its own loot list.
- Right-click an item and choose Main Spec, Off Spec, Bank, or Disenchant.
- MS/OS announces the item and asks for `/roll 100`.
- Rolls are sorted highest first. Right-click a roll entry to award the item or remove the entry.
- Open Settings to enter your designated bank and disenchanter character names.
- `/fl settings` opens settings. `/fl history` opens the addon window with recent history.

## Important limitations in this first pass
- **One active roll at a time.** Plain `/roll` system messages do not identify which item they belong to. The addon blocks starting a second roll until the first is resolved/cleared, avoiding cross-attribution.
- **Roll parsing is English-client dependent** and should be tested with the exact system message format on your client.
- **Master loot only.** The recipient must appear in the game's current master-loot candidate list. The addon uses the built-in `GiveMasterLoot` action; it cannot bypass the game's eligibility rules.
- **Protected action / chat restrictions.** Forever may restrict chat messaging or loot actions in some states. If the client blocks an action, perform it after leaving combat or use the game's normal loot UI.
- The custom list reads the open loot slots. It attempts to hide the stock Blizzard loot frame out of combat so ForeverLoot is the primary visible loot window.
- This is an initial implementation and should be tested in a low-stakes group before raid use.

## Current status
This is a functional starting build, not a verified release. I cannot run the Forever client here, so the in-game event behavior, roll text, master-loot candidate mapping, and assignment action need validation in your client.

- **Precedence limitation:** WoW addons cannot take over or bypass protected Blizzard master-loot functions, nor can they guarantee overriding another addon. ForeverLoot can present its own primary interface and attempt to hide the default loot frame out of combat, but the game's protected loot distribution API remains authoritative.
