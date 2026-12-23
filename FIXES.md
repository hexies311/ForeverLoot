# ForeverLoot - Bug Fixes

## Issue: Cannot Assign Loot to Players

### Root Causes Fixed:

1. **Missing error handling in `GetCandidates()`**
   - Now wraps `GetMasterLootCandidate()` calls in `pcall()` to prevent silent failures
   - Added check for empty string names
   - Better validation of candidate data

2. **Inadequate error reporting in `GiveItemTo()`**
   - Now properly checks the return value of `GiveMasterLoot()` 
   - Provides detailed error messages including:
     - Whether the API is available
     - If there are any eligible recipients
     - If the target player is not in the candidate list
     - Which players ARE eligible (for debugging)
   - Better separation of error conditions

### How to Troubleshoot:

1. **Enable debug output:**
   ```
   /fl debug
   ```
   This will show:
   - Whether you're in a group
   - How many eligible master-loot candidates are available
   - Current active roll info
   - All candidate names and their indices

2. **Check requirements:**
   - You must be the **raid leader** or **raid officer** to distribute loot
   - The recipient must be in the **same group/raid**
   - You must have opened a corpse with loot
   - The loot must still be available (not already distributed)

3. **Test in safe mode:**
   ```
   /fl test
   ```
   This loads simulated loot. Try awarding to test UI without affecting real loot.

4. **Check the error messages:**
   When you try to award loot and it fails, the error message now clearly states:
   - If the recipient isn't in the candidate list
   - Which names ARE eligible
   - If the API isn't available
   - If you're not raid leader

### What Changed in the Code:

**Before:** 
- Silent failures if `GetMasterLootCandidate()` errored
- Assumed `GiveMasterLoot()` worked if `pcall()` didn't error
- Generic error messages

**After:**
- Explicit error checking for each operation
- Detailed error messages for each failure mode
- Lists eligible candidates for debugging
- `/fl debug` command for troubleshooting

## Next Steps:

1. Reload the addon or restart WoW
2. Open a corpse with loot in your raid group
3. Try to award loot to a player
4. If it fails, run `/fl debug` and share the output
5. The error message in chat will now tell you exactly what went wrong
