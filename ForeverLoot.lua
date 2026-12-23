-- ForeverLoot 0.1.0
-- Target: World of Warcraft: Forever (Interface 16001), Lua 5.1.
-- This addon manages a single active MS/OS roll at a time. The chat /roll
-- protocol does not identify an item, so overlapping roll sessions cannot
-- be safely attributed to an item.

local ADDON, FL = ...
ForeverLootDB = ForeverLootDB or {}

local defaults = {
    bankCharacter = "",
    disenchanterCharacter = "",
    rollSeconds = 10,
    history = {},
    plusPlayers = {},
    windowPoint = nil,
    windowRelativePoint = nil,
    windowX = 0,
    windowY = 0,
    windowScale = 1,
}

local function ValidRollSeconds(value)
    return type(value) == "number" and value >= 1 and value <= 2147483647 and value == math.floor(value)
end

local function InitDB()
    for k, v in pairs(defaults) do
        if ForeverLootDB[k] == nil then
            if type(v) == "table" then
                ForeverLootDB[k] = {}
            else
                ForeverLootDB[k] = v
            end
        end
    end
    if not ValidRollSeconds(ForeverLootDB.rollSeconds) then
        print("|cffff5555ForeverLoot:|r Invalid saved roll duration; using 10 seconds.")
        ForeverLootDB.rollSeconds = defaults.rollSeconds
    end
end

local function CleanName(name)
    if not name then return nil end
    name = tostring(name)
    return name:match("^([^%-]+)") or name
end

local function SameName(a, b)
    if not a or not b then return false end
    return string.lower(CleanName(a) or "") == string.lower(CleanName(b) or "")
end

local function IsReadable(v)
    if type(issecretvalue) == "function" then
        local ok, secret = pcall(issecretvalue, v)
        if not ok or secret then return false end
    end
    return true
end

local function ChatChannel()
    if IsInRaid and IsInRaid() then return "RAID_WARNING" end
    if IsInGroup and IsInGroup() then return "PARTY" end
    return "SAY"
end

local function SendAnnouncement(message, channel)
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
        and C_ChatInfo.InChatMessagingLockdown() then
        print("|cffff5555ForeverLoot:|r Chat is restricted right now. Try the announcement again out of combat.")
        return false
    end
    if not SendChatMessage then
        print("|cffff5555ForeverLoot:|r Chat messaging is unavailable.")
        return false
    end
    local ok, err = pcall(SendChatMessage, message, channel or ChatChannel())
    if not ok then
        print("|cffff5555ForeverLoot:|r Could not send chat message: " .. tostring(err))
        return false
    end
    return true
end

local function AddHistory(entry)
    table.insert(ForeverLootDB.history, 1, entry)
    while #ForeverLootDB.history > 200 do
        table.remove(ForeverLootDB.history)
    end
end

local function IsMasterLooter()
    if not C_PartyInfo or not C_PartyInfo.GetLootMethod then return false end
    local method, masterPartyID, masterRaidID = C_PartyInfo.GetLootMethod()
    return masterPartyID == 0 or masterRaidID == 0
end

local function GetCandidates(slot)
    local candidates = {}
    if not GetMasterLootCandidate then return candidates end
    if not slot then return candidates end
    
    -- WoW Forever API: GetMasterLootCandidate(slot, index)
    local index = 1
    while true do
        local ok, name = pcall(GetMasterLootCandidate, slot, index)
        if not ok then
            -- Error occurred, stop trying
            break
        end
        if not name or name == "" then
            -- No more candidates for this slot
            break
        end
        if IsReadable(name) then
            candidates[#candidates + 1] = { index = index, name = name }
        end
        index = index + 1
        if index > 20 then break end  -- Safety limit
    end
    return candidates
end

local testMode = false
local testLoot = {}
local testPlusPlayers = {}
local currentCorpseID
local pendingAwards = {}

local function PlusPlayers()
    return testMode and testPlusPlayers or ForeverLootDB.plusPlayers
end

local function PlusRecord(name)
    local clean = CleanName(name)
    local key = string.lower(clean)
    local players = PlusPlayers()
    if not players[key] then players[key] = {name = clean, count = 0} end
    return players[key]
end

local function PlusCount(name)
    local player = PlusPlayers()[string.lower(CleanName(name))]
    return player and player.count or 0
end

local function RecordMSAward(name)
    local player = PlusRecord(name)
    player.count = player.count + 1
    print("|cff33ff99ForeverLoot:|r " .. player.name .. " is now +" .. player.count .. ".")
end

local function CancelPendingAwards()
    for _, award in pairs(pendingAwards) do
        print("|cffff5555ForeverLoot:|r Could not confirm the MS award to " .. award.name .. "; no +1 was added.")
    end
    pendingAwards = {}
end

local function GiveItemTo(slot, targetName, trackMS)
    if not slot or not targetName then return false, "Missing loot slot or recipient." end
    if testMode then
        print("|cff33ff99ForeverLoot TEST:|r Simulated award to " .. tostring(targetName) .. ". No real loot moved.")
        if trackMS then RecordMSAward(targetName) end
        return true
    end
    if pendingAwards[slot] then return false, "An MS award for this slot is awaiting confirmation." end
    
    if not GiveMasterLoot then return false, "Master-loot distribution API (GiveMasterLoot) is unavailable." end
    
    if InCombatLockdown and InCombatLockdown() then
        return false, "Cannot award loot during combat. Wait until combat ends."
    end
    
    local candidates = GetCandidates(slot)
    if #candidates == 0 then 
        return false, "No eligible master-loot recipients found for this item. Try a different slot." 
    end
    
    for _, candidate in ipairs(candidates) do
        if SameName(candidate.name, targetName) then
            local pending
            if trackMS then
                pending = {name = targetName, corpse = currentCorpseID, started = GetTime()}
                pendingAwards[slot] = pending
            end
            -- GiveMasterLoot signature: GiveMasterLoot(slot, index)
            local ok, err = pcall(GiveMasterLoot, slot, candidate.index)
            if not ok then
                if pendingAwards[slot] == pending then pendingAwards[slot] = nil end
                return false, "API error: " .. tostring(err)
            end
            if pending and pendingAwards[slot] == pending then
                print("|cffffcc66ForeverLoot:|r Waiting for the loot slot to clear before adding +1.")
            end
            return true
        end
    end
    
    return false, targetName .. " is not currently an eligible master-loot recipient. Available: " .. table.concat(
        {(function() 
            local names = {}
            for _, c in ipairs(candidates) do table.insert(names, c.name) end
            return table.concat(names, ", ")
        end)()}, "")
end

local function ItemLink(slot)
    if testMode and testLoot[slot] then 
        return testLoot[slot]
    end
    
    if not slot then return nil end
    
    -- Try GetLootSlotLink
    if GetLootSlotLink then
        local ok, link = pcall(GetLootSlotLink, slot)
        if ok and link and link ~= "" then 
            return link 
        end
    end
    
    return nil
end

local function ItemName(slot)
    if testMode and testLoot[slot] then return testLoot[slot] end
    
    local link = ItemLink(slot)
    if link then return link end
    
    if GetLootSlotInfo then
        local ok, icon, name = pcall(GetLootSlotInfo, slot)
        if ok and name and name ~= "" then return name end
    end
    
    return "Unknown item"
end

local mainFrame, rowsFrame, settingsFrame
local confirmClearPlus = false
local activeRolls = {}  -- Table of rolls indexed by corpseID_slot
local lootSlots = {}
local rollSerial = 0
local activeTab = "loot"
local historyPlayer, historyExpandedPlayer, historyItem
local historyPlayerOpen = false
local historyPlayerSearch = ""
local currentCorpseName = nil  -- Current corpse's name
local currentActiveSlot = nil  -- Currently rolling slot (for tracking incoming rolls)
local skinAPI = nil  -- Will hold EllesmereUI's skin API if available
local MIN_WINDOW_SCALE, MAX_WINDOW_SCALE = 0.65, 1.5

local function GetCurrentLootSignature()
    if #lootSlots > 0 then
        -- Use all item names combined to create a signature
        local items = {}
        for _, slotData in ipairs(lootSlots) do
            table.insert(items, ItemName(slotData.slot))
        end
        return table.concat(items, "|")
    end
    return nil
end

local function GetActiveRollForSlot(slot)
    if currentCorpseID and slot then
        local key = currentCorpseID .. "_" .. slot
        return activeRolls[key]
    end
    return nil
end

local function GetActiveRoll()
    -- Returns the first active (non-awarded) roll for the current corpse
    if currentCorpseID then
        local prefix = currentCorpseID .. "_"
        for key, roll in pairs(activeRolls) do
            if key:sub(1, #prefix) == prefix and not roll.awarded then
                return roll
            end
        end
    end
    return nil
end

local function SetActiveRoll(roll)
    if currentCorpseID then
        if roll then
            local key = currentCorpseID .. "_" .. roll.slot
            activeRolls[key] = roll
        else
            -- Clear all rolls for this corpse
            local prefix = currentCorpseID .. "_"
            for key in pairs(activeRolls) do
                if key:sub(1, #prefix) == prefix then
                    activeRolls[key] = nil
                end
            end
        end
    end
end

local function ClearSlotRoll(slot)
    if currentCorpseID and slot then
        local key = currentCorpseID .. "_" .. slot
        activeRolls[key] = nil
    end
end

local function TrackItem(slot)
    if currentActiveSlot == slot then return end
    currentActiveSlot = slot
    if GetActiveRollForSlot(slot) then
        print("|cff33ff99ForeverLoot:|r Now tracking rolls for " .. ItemName(slot))
    else
        local activeRoll = GetActiveRoll()
        if activeRoll then
            if not activeRoll.finished then activeRoll.trackingInterrupted = true end
            print("|cffffcc66ForeverLoot:|r Rolls for " .. activeRoll.item ..
                (activeRoll.finished and " are complete." or " are no longer being tracked; its timer continues."))
        end
        print("|cff33ff99ForeverLoot:|r Selected " .. ItemName(slot) ..
            ". Start a Main Spec or Off Spec roll to record rolls.")
    end
    FL.Refresh()
end

local function CreateButton(parent, text, width, height)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width or 100, height or 22)
    b:SetText(text)
    return b
end

local itemActions = {
    {"MS", "Main Spec", 0.50, 0.85, 0.60, function(slot)
        FL.StartRoll(slot, "MS")
    end, "Start a Main Spec roll"},
    {"OS", "Off Spec", 0.53, 0.73, 0.93, function(slot)
        FL.StartRoll(slot, "OS")
    end, "Start an Off Spec roll"},
    {"BANK", "Bank", 1, 0.78, 0.43, function(slot)
        local name = ForeverLootDB.bankCharacter
        if name == "" then print("|cffff5555ForeverLoot:|r Set a bank character in Settings first."); return end
        local ok, err = GiveItemTo(slot, name)
        if ok then
            AddHistory({ item = ItemName(slot), recipient = name, method = "Bank", time = date("%m-%d %H:%M") })
            SetActiveRoll(nil)
            FL.Refresh()
        else print("|cffff5555ForeverLoot:|r " .. err) end
    end, "Award this item to the configured bank character"},
    {"DE", "Disenchant", 0.79, 0.64, 0.91, function(slot)
        local name = ForeverLootDB.disenchanterCharacter
        if name == "" then print("|cffff5555ForeverLoot:|r Set a disenchanter in Settings first."); return end
        local ok, err = GiveItemTo(slot, name)
        if ok then
            AddHistory({ item = ItemName(slot), recipient = name, method = "Disenchant", time = date("%m-%d %H:%M") })
            SetActiveRoll(nil)
            FL.Refresh()
        else print("|cffff5555ForeverLoot:|r " .. err) end
    end, "Award this item to the configured disenchanter"},
}

local rollActions = {
    {"GIVE", "Award item", 1, 0.78, 0.43, function(session, entry)
        local ok, err = GiveItemTo(session.slot, entry.name, session.kind == "MS")
        if ok then
            AddHistory({
                item = session.item, recipient = entry.name,
                method = session.kind, roll = entry.value,
                time = date("%m-%d %H:%M")
            })
            SetActiveRoll(nil)
            FL.Refresh()
        else
            print("|cffff5555ForeverLoot:|r " .. err)
        end
    end, "Award item to %s"},
    {"X", "Remove roll", 1, 0.47, 0.40, function(session, entry)
        for i, roll in ipairs(session.rolls) do
            if roll == entry then table.remove(session.rolls, i); break end
        end
        FL.Refresh()
    end, "Remove roll for %s"},
}

local resetAction = {"RESET", "Reset roll", 1, 0.47, 0.40}

local plusActions = {
    {"+", nil, 0.50, 0.85, 0.60, function(player)
        RecordMSAward(player.name)
    end, "Add 1 to this player's count"},
    {"-", nil, 1, 0.47, 0.40, function(player)
        player.count = math.max(0, player.count - 1)
    end, "Subtract 1 from this player's count (minimum 0)"},
    {"RESET", nil, 1, 0.47, 0.40, function(player)
        player.count = 0
    end, "Reset this player's count to 0"},
}

local function RunPlusAction(player, action)
    if PlusPlayers()[string.lower(CleanName(player.name))] ~= player then
        print("|cffff5555ForeverLoot:|r This player entry is no longer available.")
        return
    end
    action[6](player)
    FL.Refresh()
end

local function RollPlus(session, entry)
    if session.finished then return entry.finalPlus end
    return PlusCount(entry.name)
end

local function SortRolls(session)
    table.sort(session.rolls, function(a, b)
        if session.kind == "MS" then
            local aPlus, bPlus = RollPlus(session, a), RollPlus(session, b)
            if aPlus ~= bPlus then return aPlus < bPlus end
        end
        if a.value ~= b.value then return a.value > b.value end
        return string.lower(a.name) < string.lower(b.name)
    end)
end

local function SendRollMessage(session, message, warning)
    if session.testMode then
        print("|cff33ff99ForeverLoot TEST:|r " .. message)
        return true
    end
    local channel
    if IsInRaid and IsInRaid() then
        channel = warning and "RAID_WARNING" or "RAID"
        if warning and UnitIsGroupLeader and UnitIsGroupAssistant
            and not UnitIsGroupLeader("player") and not UnitIsGroupAssistant("player")
            and not (IsEveryoneAssistant and IsEveryoneAssistant()) then
            print("|cffff5555ForeverLoot:|r Raid warning requires raid leader or assistant; announcing in raid chat.")
            channel = "RAID"
        end
    elseif IsInGroup and IsInGroup() then
        channel = "PARTY"
    else
        channel = "SAY"
    end
    return SendAnnouncement(message, channel)
end

local function SendRollCountdown(session, remaining)
    if remaining % 5 == 0 and not session.countdownFailed then
        session.countdownFailed = not SendRollMessage(session, tostring(remaining), false)
    end
end

local function FinishRoll(session)
    if session.finished then return end
    for _, entry in ipairs(session.rolls) do entry.finalPlus = PlusCount(entry.name) end
    session.finished = true
    SortRolls(session)
    local prefix = session.kind .. " roll for " .. session.item .. " is over: "
    local leader = session.rolls[1]
    local message
    if not leader then
        message = prefix .. "no rolls were received."
    else
        local tied = {}
        for _, entry in ipairs(session.rolls) do
            if entry.value ~= leader.value
                or (session.kind == "MS" and RollPlus(session, entry) ~= RollPlus(session, leader)) then
                break
            end
            tied[#tied + 1] = entry.name
        end
        if #tied == 1 then
            message = prefix .. leader.name .. " wins with a roll of " .. leader.value .. "."
        else
            local names = {}
            for i = 1, math.min(3, #tied) do names[#names + 1] = tied[i] end
            local others = #tied > 3 and (" and " .. (#tied - 3) .. " others") or ""
            message = prefix .. table.concat(names, ", ") .. others .. " tied with a roll of "
                .. leader.value .. "; reroll."
        end
    end
    if session.trackingInterrupted then message = message .. " Tracking was interrupted; verify rolls manually." end
    if not SendRollMessage(session, message, true) then
        print("|cffff5555ForeverLoot:|r Result was not sent: " .. message)
    end
    FL.Refresh()
end

local function RunRollAction(session, entry, action)
    if GetActiveRollForSlot(session.slot) == session then
        for _, roll in ipairs(session.rolls) do
            if roll == entry then
                action[6](session, entry)
                return
            end
        end
    end
    print("|cffff5555ForeverLoot:|r This roll entry is no longer active.")
end

local function SaveWindowPosition(frame)
    local point, _, relativePoint, x, y = frame:GetPoint()
    ForeverLootDB.windowPoint = point
    ForeverLootDB.windowRelativePoint = relativePoint or point
    ForeverLootDB.windowX, ForeverLootDB.windowY = x, y
end

local function CreateShell(frame, headerHeight)
    frame.shellBackground = frame:CreateTexture(nil, "ARTWORK")
    frame.shellBackground:SetAllPoints()
    frame.shellBackground:SetColorTexture(0.055, 0.06, 0.075, 1)
    frame.header = frame:CreateTexture(nil, "ARTWORK", nil, 1)
    frame.header:SetPoint("TOPLEFT", 1, -1)
    frame.header:SetPoint("TOPRIGHT", -1, -1)
    frame.header:SetHeight(headerHeight)
    frame.header:SetColorTexture(0.09, 0.10, 0.12, 1)
    frame.accent = frame:CreateTexture(nil, "ARTWORK", nil, 2)
    frame.accent:SetPoint("TOPLEFT", 1, -headerHeight - 1)
    frame.accent:SetPoint("TOPRIGHT", -1, -headerHeight - 1)
    frame.accent:SetHeight(1)
    frame.accent:SetColorTexture(0.72, 0.52, 0.25, 1)
    frame.borders = {}
    for _, edge in ipairs({"TOP", "BOTTOM", "LEFT", "RIGHT"}) do
        local border = frame:CreateTexture(nil, "OVERLAY")
        border:SetColorTexture(0.25, 0.27, 0.30, 1)
        if edge == "TOP" or edge == "BOTTOM" then
            border:SetPoint(edge .. "LEFT")
            border:SetPoint(edge .. "RIGHT")
            border:SetHeight(1)
        else
            border:SetPoint("TOP" .. edge)
            border:SetPoint("BOTTOM" .. edge)
            border:SetWidth(1)
        end
        frame.borders[#frame.borders + 1] = border
    end
end

local function ApplyShellSkin(frame)
    skinAPI.Shell(frame, {noBorder = true, noTopBar = true})
    frame.shellBackground:Hide()
    frame.header:SetAlpha(1)
    frame.accent:SetAlpha(1)
    for _, border in ipairs(frame.borders) do border:SetAlpha(1) end
end

local function CreateCloseButton(frame)
    local close = CreateFrame("Button", nil, frame)
    close:SetSize(22, 22)
    close:SetPoint("TOPRIGHT", -8, -6)
    close.text = close:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    close.text:SetPoint("CENTER")
    close.text:SetText("X")
    close:SetScript("OnEnter", function() close.text:SetTextColor(1, 0.78, 0.43) end)
    close:SetScript("OnLeave", function() close.text:SetTextColor(1, 1, 1) end)
    close:SetScript("OnClick", function() frame:Hide() end)
    if skinAPI then
        close.text:Hide()
        skinAPI.CloseButton(close)
    end
    return close
end

local function CreateHeaderButton(parent, text, width, height)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, height)
    button.foreverLootHeaderButton = true
    button.background = button:CreateTexture(nil, "BACKGROUND")
    button.background:SetAllPoints()
    button.background:SetColorTexture(0.10, 0.11, 0.13, 1)
    button.highlight = button:CreateTexture(nil, "HIGHLIGHT")
    button.highlight:SetAllPoints()
    button.highlight:SetColorTexture(0.72, 0.52, 0.25, 0.20)
    button.pressed = button:CreateTexture(nil, "ARTWORK")
    button.pressed:SetAllPoints()
    button.pressed:SetColorTexture(0.72, 0.52, 0.25, 0.28)
    button:SetPushedTexture(button.pressed)
    button.text = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    button.text:SetPoint("CENTER")
    button.text:SetText(text)
    button.text:SetTextColor(0.72, 0.75, 0.80)
    button.indicator = button:CreateTexture(nil, "OVERLAY")
    button.indicator:SetPoint("BOTTOMLEFT", 0, 0)
    button.indicator:SetPoint("BOTTOMRIGHT", 0, 0)
    button.indicator:SetHeight(2)
    button.indicator:SetColorTexture(0.86, 0.65, 0.32, 1)
    button.indicator:Hide()
    return button
end

local function SetHeaderTabSelected(button, selected)
    if selected then
        button.background:SetColorTexture(0.22, 0.18, 0.11, 0.95)
        button.text:SetTextColor(1, 0.78, 0.43)
        button.indicator:Show()
    else
        button.background:SetColorTexture(0.10, 0.11, 0.13, 1)
        button.text:SetTextColor(0.72, 0.75, 0.80)
        button.indicator:Hide()
    end
end

local function CreateMainWindow()
    if mainFrame then return end
    mainFrame = CreateFrame("Frame", "ForeverLootFrame", UIParent)
    mainFrame:SetSize(430, 460)
    mainFrame:SetPoint("CENTER")
    mainFrame:SetMovable(true)
    mainFrame:EnableMouse(true)
    mainFrame:RegisterForDrag("LeftButton")
    mainFrame:SetScript("OnDragStart", mainFrame.StartMoving)
    mainFrame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        SaveWindowPosition(self)
    end)
    local scale = ForeverLootDB.windowScale
    if type(scale) ~= "number" or scale ~= scale then
        print("|cffff5555ForeverLoot:|r Invalid saved window scale; using the default.")
        scale = 1
    end
    mainFrame:SetScale(math.max(MIN_WINDOW_SCALE, math.min(MAX_WINDOW_SCALE, scale)))
    CreateShell(mainFrame, 66)

    mainFrame.title = mainFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    mainFrame.title:SetPoint("TOPLEFT", 16, -12)
    mainFrame.title:SetWidth(108)
    mainFrame.title:SetJustifyH("LEFT")
    mainFrame.title:SetText("|cffffc66dFOREVER|rLOOT")

    mainFrame.subtitle = mainFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    mainFrame.subtitle:SetPoint("TOPLEFT", 136, -14)
    mainFrame.subtitle:SetWidth(125)
    mainFrame.subtitle:SetJustifyH("LEFT")
    mainFrame.subtitle:SetText("LOOT DISTRIBUTION")
    
    if skinAPI then
        ApplyShellSkin(mainFrame)
    end

    mainFrame.closeButton = CreateCloseButton(mainFrame)
    
    local settings = CreateHeaderButton(mainFrame, "Settings", 75, 20)
    mainFrame.settingsButton = settings
    settings:SetPoint("TOPRIGHT", mainFrame, "TOPRIGHT", -38, -7)
    settings.background:SetColorTexture(0.09, 0.10, 0.12, 1)
    settings.highlight:SetColorTexture(0.30, 0.30, 0.30, 0.20)
    settings.pressed:SetColorTexture(0.30, 0.30, 0.30, 0.28)
    settings.text:SetTextColor(1, 0.78, 0.43)
    settings.indicator:Show()
    settings:SetScript("OnClick", function() FL.ToggleSettings() end)
    
    local lootTab = CreateHeaderButton(mainFrame, "Loot", 70, 20)
    mainFrame.lootTab = lootTab
    lootTab:SetPoint("TOPLEFT", 12, -38)
    lootTab:SetScript("OnClick", function()
        activeTab = "loot"
        confirmClearPlus = false
        FL.Refresh()
    end)
    
    local historyTab = CreateHeaderButton(mainFrame, "History", 70, 20)
    mainFrame.historyTab = historyTab
    historyTab:SetPoint("LEFT", lootTab, "RIGHT", 4, 0)
    historyTab:SetScript("OnClick", function()
        activeTab = "history"
        confirmClearPlus = false
        FL.Refresh()
    end)

    local plusTab = CreateHeaderButton(mainFrame, "MS>OS+1", 88, 20)
    mainFrame.plusTab = plusTab
    plusTab:SetPoint("LEFT", historyTab, "RIGHT", 4, 0)
    plusTab:SetScript("OnClick", function()
        activeTab = "plus"
        confirmClearPlus = false
        FL.Refresh()
    end)
    SetHeaderTabSelected(lootTab, activeTab == "loot")
    SetHeaderTabSelected(historyTab, activeTab == "history")
    SetHeaderTabSelected(plusTab, activeTab == "plus")

    local scroll = CreateFrame("ScrollFrame", nil, mainFrame, "UIPanelScrollFrameTemplate")
    mainFrame.scroll = scroll
    scroll:SetPoint("TOPLEFT", 12, -78)
    scroll:SetPoint("BOTTOMRIGHT", -30, 12)
    if skinAPI then skinAPI.ScrollBar(scroll.ScrollBar) end
    rowsFrame = CreateFrame("Frame", nil, scroll)
    rowsFrame:SetSize(380, 1)
    scroll:SetScrollChild(rowsFrame)

    local grip = CreateFrame("Button", nil, mainFrame)
    mainFrame.resizeGrip = grip
    grip:SetSize(18, 18)
    grip:SetPoint("BOTTOMRIGHT", -2, 2)
    grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
    grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
    grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
    grip:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
        GameTooltip:SetText("Drag to resize ForeverLoot")
        GameTooltip:Show()
    end)
    grip:SetScript("OnLeave", function() GameTooltip:Hide() end)
    local resizing = false
    local function StopResize()
        if not resizing then return end
        resizing = false
        grip:SetScript("OnUpdate", nil)
        ForeverLootDB.windowScale = mainFrame:GetScale()
        SaveWindowPosition(mainFrame)
    end
    grip:SetScript("OnMouseDown", function(_, button)
        if button ~= "LeftButton" then return end
        local left, top = mainFrame:GetLeft(), mainFrame:GetTop()
        if not left or not top then
            print("|cffff5555ForeverLoot:|r Cannot resize the window until its position is available.")
            return
        end
        GameTooltip:Hide()
        local startX, startY = GetCursorPosition()
        local startScale = mainFrame:GetScale()
        local parentScale = UIParent:GetEffectiveScale()
        local maxWidthScale = (UIParent:GetWidth() - left * startScale) / mainFrame:GetWidth()
        local maxHeightScale = top * startScale / mainFrame:GetHeight()
        local maxScale = math.min(MAX_WINDOW_SCALE, math.max(startScale, maxWidthScale),
            math.max(startScale, maxHeightScale))
        resizing = true
        grip:SetScript("OnUpdate", function()
            if not IsMouseButtonDown("LeftButton") then StopResize(); return end
            local x, y = GetCursorPosition()
            local dx = (x - startX) / (mainFrame:GetWidth() * parentScale)
            local dy = (startY - y) / (mainFrame:GetHeight() * parentScale)
            local change = math.abs(dx) >= math.abs(dy) and dx or dy
            local newScale = math.max(MIN_WINDOW_SCALE, math.min(maxScale, startScale + change))
            if newScale ~= mainFrame:GetScale() then
                mainFrame:SetScale(newScale)
                mainFrame:ClearAllPoints()
                mainFrame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT",
                    left * startScale / newScale, top * startScale / newScale)
                if settingsFrame then settingsFrame:SetScale(newScale) end
            end
        end)
    end)
    grip:SetScript("OnMouseUp", StopResize)
    grip:SetScript("OnHide", StopResize)

    if settingsFrame then settingsFrame:SetFrameStrata("DIALOG") end
    if ForeverLootDB.windowPoint then
        mainFrame:ClearAllPoints()
        mainFrame:SetPoint(ForeverLootDB.windowPoint, UIParent,
            ForeverLootDB.windowRelativePoint or ForeverLootDB.windowPoint,
            ForeverLootDB.windowX or 0, ForeverLootDB.windowY or 0)
    end
    
    mainFrame:Hide()
end

local function CreateActionButton(parent)
    local button = CreateFrame("Button", nil, parent)
    button.background = button:CreateTexture(nil, "BACKGROUND")
    button.background:SetAllPoints()
    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(1, 1, 1, 0.12)
    button.text = button:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    button.text:SetPoint("CENTER")
    return button
end

local function ConfigureActionButton(button, action, width, height, tooltip, onClick)
    button:SetSize(width, height)
    button.background:SetColorTexture(action[3] * 0.24, action[4] * 0.24, action[5] * 0.24, 1)
    button.text:SetText(action[1])
    button.text:SetTextColor(action[3], action[4], action[5])
    button:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(tooltip)
        GameTooltip:Show()
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
    button:SetScript("OnClick", function()
        GameTooltip:Hide()
        onClick()
    end)
end

local function CreateSettings()
    if settingsFrame then return end
    settingsFrame = CreateFrame("Frame", "ForeverLootSettings", UIParent)
    settingsFrame:SetSize(400, 375)
    settingsFrame:SetPoint("CENTER")
    settingsFrame:SetFrameStrata("DIALOG")
    settingsFrame:EnableMouse(true)
    CreateShell(settingsFrame, 50)
    if skinAPI then ApplyShellSkin(settingsFrame) end
    settingsFrame.closeButton = CreateCloseButton(settingsFrame)

    settingsFrame.title = settingsFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    settingsFrame.title:SetPoint("TOPLEFT", 16, -10)
    settingsFrame.title:SetText("|cffffc66dFOREVER|rLOOT  SETTINGS")
    settingsFrame.subtitle = settingsFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    settingsFrame.subtitle:SetPoint("TOPLEFT", 16, -29)
    settingsFrame.subtitle:SetText("LOOT DISTRIBUTION")

    local function settingsField(label, key, labelY, inputY)
        local title = settingsFrame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        title:SetPoint("TOPLEFT", 18, labelY)
        title:SetText(label)
        local input = CreateFrame("EditBox", nil, settingsFrame)
        input:SetSize(364, 26)
        input:SetPoint("TOPLEFT", 18, inputY)
        input:SetFontObject("GameFontHighlight")
        input:SetTextInsets(8, 8, 0, 0)
        input:SetAutoFocus(false)
        input:EnableMouse(true)
        input.border = input:CreateTexture(nil, "BACKGROUND")
        input.border:SetAllPoints()
        input.border:SetColorTexture(0.25, 0.27, 0.30, 1)
        local background = input:CreateTexture(nil, "BACKGROUND", nil, 1)
        background:SetPoint("TOPLEFT", 1, -1)
        background:SetPoint("BOTTOMRIGHT", -1, 1)
        background:SetColorTexture(0.10, 0.11, 0.13, 1)
        input:SetScript("OnEditFocusGained", function(self)
            self.border:SetColorTexture(0.72, 0.52, 0.25, 1)
        end)
        input:SetScript("OnEditFocusLost", function(self)
            self.border:SetColorTexture(0.25, 0.27, 0.30, 1)
            ForeverLootDB[key] = self:GetText()
        end)
        input:SetScript("OnEnterPressed", function(self)
            ForeverLootDB[key] = self:GetText()
            self:ClearFocus()
        end)
        return input
    end
    local bank = settingsField("Bank character", "bankCharacter", -68, -84)
    local de = settingsField("Disenchanter", "disenchanterCharacter", -119, -135)
    local duration = settingsField("Roll timer (seconds)", "rollSeconds", -170, -186)
    duration:SetScript("OnEditFocusLost", function(self)
        self.border:SetColorTexture(0.25, 0.27, 0.30, 1)
    end)
    local function saveDuration()
        local text = duration:GetText()
        local value = text:match("^%s*%d+%s*$") and tonumber(text)
        if not ValidRollSeconds(value) then
            print("|cffff5555ForeverLoot:|r Roll timer must be a whole number between 1 and 2147483647 seconds.")
            return false
        end
        ForeverLootDB.rollSeconds = value
        duration:SetText(tostring(value))
        return true
    end
    duration:SetScript("OnEnterPressed", function(self)
        if saveDuration() then self:ClearFocus() end
    end)

    local thresholdLabel = settingsFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    thresholdLabel:SetPoint("TOPLEFT", 18, -226)
    thresholdLabel:SetText("Loot threshold")
    local thresholdHelp = settingsFrame:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    thresholdHelp:SetPoint("TOPLEFT", 18, -244)
    thresholdHelp:SetText("Set the minimum item quality for master loot.")
    
    local thresholds = {
        {name = "Poor", value = 0, r = 0.62, g = 0.62, b = 0.62},
        {name = "Common", value = 1, r = 1, g = 1, b = 1},
        {name = "Uncommon", value = 2, r = 0.12, g = 1, b = 0},
        {name = "Rare", value = 3, r = 0.25, g = 0.58, b = 1},
        {name = "Epic", value = 4, r = 0.76, g = 0.40, b = 0.96},
    }

    settingsFrame.thresholdButtons = {}
    for i, threshold in ipairs(thresholds) do
        local selected = threshold
        local btn = CreateActionButton(settingsFrame)
        ConfigureActionButton(btn, {selected.name, nil, selected.r, selected.g, selected.b}, 69, 24,
            "Set loot threshold to " .. selected.name, function()
            if SetLootThreshold then
                local ok, err = pcall(SetLootThreshold, selected.value)
                if ok then
                    print("|cff33ff99ForeverLoot:|r Loot threshold set to " .. selected.name)
                else
                    print("|cffff5555ForeverLoot:|r Could not set threshold: " .. tostring(err))
                end
            else
                print("|cffff5555ForeverLoot:|r SetLootThreshold API not available")
            end
        end)
        btn:SetPoint("TOPLEFT", 18 + (i - 1) * 73, -266)
        settingsFrame.thresholdButtons[i] = btn
    end

    local save = CreateActionButton(settingsFrame)
    settingsFrame.saveButton = save
    ConfigureActionButton(save, {"SAVE", nil, 1, 0.78, 0.43}, 90, 24, "Save settings", function()
        if not saveDuration() then return end
        ForeverLootDB.bankCharacter = bank:GetText()
        ForeverLootDB.disenchanterCharacter = de:GetText()
        settingsFrame:Hide()
        print("|cff33ff99ForeverLoot:|r Settings saved.")
    end)
    save:SetPoint("BOTTOMRIGHT", -18, 16)
    settingsFrame.bankEdit = bank
    settingsFrame.deEdit = de
    settingsFrame.durationEdit = duration
    settingsFrame:Hide()
end

function FL.ToggleSettings()
    CreateSettings()
    if mainFrame then settingsFrame:SetScale(mainFrame:GetScale()) end
    settingsFrame.bankEdit:SetText(ForeverLootDB.bankCharacter or "")
    settingsFrame.deEdit:SetText(ForeverLootDB.disenchanterCharacter or "")
    settingsFrame.durationEdit:SetText(tostring(ForeverLootDB.rollSeconds))
    if settingsFrame:IsShown() then settingsFrame:Hide() else settingsFrame:Show() end
end

local function ClearRows()
    if not rowsFrame then return end
    if rowsFrame.children then
        for _, child in ipairs(rowsFrame.children) do
            child:Hide()
            child:ClearAllPoints()
        end
    end
    rowsFrame.children = {}
    rowsFrame.used = {}
end

local function AcquireRow(kind, create)
    rowsFrame.pool = rowsFrame.pool or {}
    local pool = rowsFrame.pool[kind]
    if not pool then
        pool = {}
        rowsFrame.pool[kind] = pool
    end
    local index = (rowsFrame.used[kind] or 0) + 1
    rowsFrame.used[kind] = index
    local child = pool[index]
    if not child then
        child = create()
        pool[index] = child
    end
    rowsFrame.children[#rowsFrame.children + 1] = child
    child:Show()
    return child
end

local function AddRowButton(text, width, height)
    local button = AcquireRow("button", function()
        local b = CreateButton(rowsFrame, "", width, height)
        if skinAPI then skinAPI.Button(b) end
        return b
    end)
    button:SetSize(width, height)
    button:SetText(text)
    button:SetFrameLevel(rowsFrame:GetFrameLevel() + 2)
    return button
end

local function AddActionButton(kind, action, width, height, tooltip, onClick)
    local button = AcquireRow(kind, function() return CreateActionButton(rowsFrame) end)
    button:SetFrameLevel(rowsFrame:GetFrameLevel() + 2)
    ConfigureActionButton(button, action, width, height, tooltip, onClick)
    return button
end

local function AddLabel(parent, text, y, font)
    local fs = AcquireRow("label", function()
        return parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    end)
    fs:SetFontObject(font or "GameFontNormal")
    fs:SetWidth(0)
    fs:SetPoint("TOPLEFT", 4, y)
    fs:SetJustifyH("LEFT")
    fs:SetText(text)
    return fs
end

local function CreateListRow(kind)
    local row = CreateFrame("Button", nil, rowsFrame)
    row.background = row:CreateTexture(nil, "BACKGROUND")
    row.background:SetAllPoints()
    row.background:SetColorTexture(0.10, 0.11, 0.13, 0.85)
    row.highlight = row:CreateTexture(nil, "HIGHLIGHT")
    row.highlight:SetAllPoints()
    row.highlight:SetColorTexture(0.35, 0.42, 0.50, 0.30)
    row.text = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.text:SetJustifyH("LEFT")
    if kind == "loot" then
        row.selection = row:CreateTexture(nil, "ARTWORK")
        row.selection:SetPoint("TOPLEFT")
        row.selection:SetPoint("BOTTOMLEFT")
        row.selection:SetWidth(3)
        row.selection:SetColorTexture(0.86, 0.65, 0.32, 1)
        row.icon = row:CreateTexture(nil, "ARTWORK")
        row.icon:SetSize(30, 30)
        row.icon:SetPoint("LEFT", 5, 0)
        row.text:SetPoint("LEFT", row.icon, "RIGHT", 8, 0)
        row.text:SetWidth(238)
        row.trackingLabel = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.trackingLabel:SetPoint("RIGHT", -8, 0)
        row.trackingLabel:SetWidth(70)
        row.trackingLabel:SetJustifyH("RIGHT")
        row.trackingLabel:SetTextColor(1, 0.78, 0.43)
        row:RegisterForClicks("LeftButtonUp")
    else
        row.text:SetPoint("LEFT", 47, 0)
        row.text:SetWidth(125)
        row.text:SetWordWrap(false)
        row.plus = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        row.plus:SetPoint("LEFT", 177, 0)
        row.plus:SetWidth(47)
        row.plus:SetJustifyH("RIGHT")
        row.plus:SetTextColor(1, 0.78, 0.43)
        row.score = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.score:SetPoint("LEFT", 228, 0)
        row.score:SetWidth(36)
        row.score:SetJustifyH("RIGHT")
        row:EnableMouse(false)
    end
    return row
end

local function ShowHistoryItemTooltip(frame, item)
    GameTooltip:SetOwner(frame, "ANCHOR_RIGHT")
    if item:match("|Hitem:%d+") and GameTooltip.SetHyperlink then
        GameTooltip:SetHyperlink(item)
    else
        GameTooltip:SetText(item)
    end
    GameTooltip:Show()
end

local function UpdateHistoryDropdown(panel, resetScroll)
    for _, option in ipairs(panel.options) do option:Hide() end
    local count, matches = 0, 0
    local query = string.lower(historyPlayerSearch)
    local function addOption(key, label)
        count = count + 1
        local option = panel.options[count]
        if not option then
            option = CreateActionButton(panel.content)
            option.text:SetWidth(193)
            option.text:SetWordWrap(false)
            panel.options[count] = option
        end
        local color = key == historyPlayer and {1, 0.78, 0.43} or {0.72, 0.75, 0.80}
        ConfigureActionButton(option, {label, nil, color[1], color[2], color[3]}, 203, 21,
            "Show loot history for " .. label, function()
                historyPlayer, historyExpandedPlayer, historyItem, historyPlayerOpen = key, key, nil, false
                historyPlayerSearch = ""
                FL.Refresh()
                mainFrame.scroll:SetVerticalScroll(0)
            end)
        option:ClearAllPoints()
        option:SetPoint("TOPLEFT", 0, -(count - 1) * 23)
        option:Show()
    end
    addOption(nil, "ALL PLAYERS")
    for _, key in ipairs(panel.players) do
        if string.find(key, query, 1, true) then
            addOption(key, panel.playerNames[key])
            matches = matches + 1
        end
    end
    if matches == 0 then
        panel.empty:SetPoint("TOPLEFT", 4, -count * 23 - 3)
        panel.empty:Show()
    else
        panel.empty:Hide()
    end
    local height = count * 23 + (matches == 0 and 22 or 0)
    panel.content:SetHeight(math.max(panel.scroll:GetHeight(), height))
    local maxScroll = math.max(0, panel.content:GetHeight() - panel.scroll:GetHeight())
    local offset = resetScroll and 0 or math.min(panel.scroll:GetVerticalScroll(), maxScroll)
    panel.scroll:SetVerticalScroll(offset)
end

local function CreateHistoryDropdown()
    local panel = CreateFrame("Frame", nil, rowsFrame)
    panel:SetSize(235, 174)
    panel.background = panel:CreateTexture(nil, "BACKGROUND")
    panel.background:SetAllPoints()
    panel.background:SetColorTexture(0.075, 0.085, 0.10, 1)
    panel.search = CreateFrame("EditBox", nil, panel, "InputBoxTemplate")
    panel.search:SetSize(211, 20)
    panel.search:SetPoint("TOPLEFT", 10, -9)
    panel.search:SetAutoFocus(false)
    panel.search:SetTextInsets(5, 5, 0, 0)
    if skinAPI then skinAPI.EditBox(panel.search) end
    panel.placeholder = panel.search:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    panel.placeholder:SetPoint("LEFT", 5, 0)
    panel.placeholder:SetText("Search players...")
    panel.scroll = CreateFrame("ScrollFrame", nil, panel, "UIPanelScrollFrameTemplate")
    panel.scroll:SetPoint("TOPLEFT", 4, -35)
    panel.scroll:SetSize(203, 130)
    if skinAPI then skinAPI.ScrollBar(panel.scroll.ScrollBar) end
    panel.content = CreateFrame("Frame", nil, panel.scroll)
    panel.content:SetSize(203, 130)
    panel.scroll:SetScrollChild(panel.content)
    panel.scroll:EnableMouseWheel(true)
    panel.scroll:SetScript("OnMouseWheel", function(self, delta)
        local maxScroll = math.max(0, panel.content:GetHeight() - self:GetHeight())
        self:SetVerticalScroll(math.max(0, math.min(maxScroll, self:GetVerticalScroll() - delta * 69)))
    end)
    panel.options = {}
    panel.empty = panel.content:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    panel.empty:SetText("No players found.")
    panel.search:SetScript("OnTextChanged", function(self)
        historyPlayerSearch = self:GetText()
        if historyPlayerSearch == "" then panel.placeholder:Show() else panel.placeholder:Hide() end
        UpdateHistoryDropdown(panel, true)
    end)
    panel.search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    panel.search:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    return panel
end

local function CreateHistoryPlayerRow()
    local row = CreateFrame("Button", nil, rowsFrame)
    row.historyPlayer = true
    row.background = row:CreateTexture(nil, "BACKGROUND")
    row.background:SetAllPoints()
    local highlight = row:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(0.35, 0.42, 0.50, 0.30)
    row.selection = row:CreateTexture(nil, "ARTWORK")
    row.selection:SetPoint("TOPLEFT")
    row.selection:SetPoint("BOTTOMLEFT")
    row.selection:SetWidth(3)
    row.selection:SetColorTexture(0.86, 0.65, 0.32, 1)
    row.disclosure = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.disclosure:SetPoint("LEFT", 9, 0)
    row.disclosure:SetTextColor(1, 0.78, 0.43)
    row.text = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    row.text:SetPoint("LEFT", 25, 0)
    row.text:SetWidth(232)
    row.text:SetJustifyH("LEFT")
    row.text:SetWordWrap(false)
    row.count = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    row.count:SetPoint("RIGHT", -10, 0)
    row.count:SetWidth(95)
    row.count:SetJustifyH("RIGHT")
    row.count:SetTextColor(1, 0.78, 0.43)
    row:RegisterForClicks("LeftButtonUp")
    return row
end

local function AddHistoryItems(items, y)
    for _, group in ipairs(items) do
        local selectedGroup = group
        local selected = group.key == historyItem
        local row = AcquireRow("historyItem", function() return CreateListRow("loot") end)
        row:SetSize(353, 40)
        row:SetPoint("TOPLEFT", 6, y)
        row.text:SetWidth(225)
        row.text:SetWordWrap(false)
        row.text:SetText(group.item)
        local icon
        if group.itemID and C_Item and C_Item.GetItemIconByID then
            icon = C_Item.GetItemIconByID(tonumber(group.itemID))
        elseif GetItemIcon then
            icon = GetItemIcon(group.item)
        end
        row.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
        row.background:SetColorTexture(selected and 0.22 or 0.10, selected and 0.18 or 0.11,
            selected and 0.11 or 0.13, selected and 0.95 or 0.85)
        if selected then row.selection:Show() else row.selection:Hide() end
        row.trackingLabel:SetText(#group.entries .. (#group.entries == 1 and " AWARD" or " AWARDS"))
        row.trackingLabel:Show()
        row:SetScript("OnClick", function(_, button)
            if button == "LeftButton" then
                if historyItem == selectedGroup.key then
                    historyItem = nil
                else
                    historyItem = selectedGroup.key
                end
                FL.Refresh()
            end
        end)
        row:SetScript("OnEnter", function(self)
            ShowHistoryItemTooltip(self, selectedGroup.item)
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        y = y - 44

        if selected then
            for _, entry in ipairs(group.entries) do
                local detail = AcquireRow("historyDetail", function()
                    local r = CreateFrame("Frame", nil, rowsFrame)
                    r.background = r:CreateTexture(nil, "BACKGROUND")
                    r.background:SetAllPoints()
                    r.background:SetColorTexture(0.075, 0.085, 0.10, 1)
                    r.player = r:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
                    r.player:SetPoint("TOPLEFT", 8, -5)
                    r.player:SetWidth(135)
                    r.player:SetJustifyH("LEFT")
                    r.player:SetWordWrap(false)
                    r.method = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    r.method:SetPoint("TOPLEFT", 149, -5)
                    r.method:SetWidth(90)
                    r.method:SetJustifyH("LEFT")
                    r.method:SetWordWrap(false)
                    r.roll = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    r.roll:SetPoint("TOPLEFT", 245, -5)
                    r.roll:SetWidth(88)
                    r.roll:SetJustifyH("LEFT")
                    r.time = r:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
                    r.time:SetPoint("BOTTOMLEFT", 8, 5)
                    r.time:SetWidth(95)
                    r.time:SetJustifyH("LEFT")
                    r.time:SetWordWrap(false)
                    r.item = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    r.item:SetPoint("BOTTOMLEFT", 108, 5)
                    r.item:SetWidth(225)
                    r.item:SetJustifyH("LEFT")
                    r.item:SetWordWrap(false)
                    r:EnableMouse(true)
                    return r
                end)
                detail:SetSize(341, 38)
                detail:SetPoint("TOPLEFT", 12, y)
                detail.player:SetText(tostring(entry.recipient or "Unknown"))
                detail.method:SetText(tostring(entry.method or "Unknown"))
                detail.roll:SetText(entry.roll and ("Roll: " .. tostring(entry.roll)) or "No roll")
                detail.time:SetText(tostring(entry.time or "unknown time"))
                local awardedItem = tostring(entry.item or "Unknown item")
                detail.item:SetText(awardedItem)
                detail:SetScript("OnEnter", function(self) ShowHistoryItemTooltip(self, awardedItem) end)
                detail:SetScript("OnLeave", function() GameTooltip:Hide() end)
                y = y - 41
            end
            y = y - 5
        end
    end
    return y
end

function FL.Refresh()
    if not mainFrame then CreateMainWindow() end
    if activeTab ~= "history" then historyPlayerOpen = false end
    local historySearchFocused = historyPlayerOpen and mainFrame.historyDropdown
        and mainFrame.historyDropdown.search:HasFocus()
    ClearRows()
    SetHeaderTabSelected(mainFrame.lootTab, activeTab == "loot")
    SetHeaderTabSelected(mainFrame.historyTab, activeTab == "history")
    SetHeaderTabSelected(mainFrame.plusTab, activeTab == "plus")
    local y = -4
    
    if activeTab == "plus" then
        local players = {}
        for _, player in pairs(PlusPlayers()) do players[#players + 1] = player end
        table.sort(players, function(a, b) return string.lower(a.name) < string.lower(b.name) end)
        local title = AddLabel(rowsFrame, testMode and "MS>OS+1  |cffffc66dTEST MODE|r" or "MS>OS+1 STATUS", y, "GameFontHighlight")
        y = y - 25
        if #players == 0 then
            AddLabel(rowsFrame, "No players recorded yet.", y, "GameFontHighlightSmall")
            y = y - 24
        else
            local clearStyle = {confirmClearPlus and "CONFIRM" or "CLEAR ALL", nil, 1, 0.47, 0.40}
            local clear = AddActionButton("plusClear", clearStyle, 86, 22,
                confirmClearPlus and "Clear all player +1 records" or "Clear all player +1 records (confirmation required)",
                function()
                    if confirmClearPlus then
                        if testMode then testPlusPlayers = {} else ForeverLootDB.plusPlayers = {} end
                        confirmClearPlus = false
                    else
                        confirmClearPlus = true
                    end
                    FL.Refresh()
                end)
            clear:SetPoint("TOPLEFT", rowsFrame, "TOPLEFT", 4, y)
            if confirmClearPlus then
                local cancel = AddActionButton("plusCancel", {"CANCEL", nil, 0.65, 0.68, 0.72}, 70, 22,
                    "Cancel clearing player records", function()
                        confirmClearPlus = false
                        FL.Refresh()
                    end)
                cancel:SetPoint("TOPLEFT", rowsFrame, "TOPLEFT", 96, y)
            end
            y = y - 29
            AddLabel(rowsFrame, "|cff9ba1adAdjust each player's +1 below.|r", y, "GameFontHighlightSmall")
            y = y - 22
            for _, player in ipairs(players) do
                local selected = player
                local row = AcquireRow("plusPlayer", function()
                    local r = CreateFrame("Frame", nil, rowsFrame)
                    r.background = r:CreateTexture(nil, "BACKGROUND")
                    r.background:SetAllPoints()
                    r.background:SetColorTexture(0.10, 0.11, 0.13, 0.85)
                    r.text = r:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                    r.text:SetPoint("LEFT", 8, 0)
                    r.text:SetWidth(155)
                    r.text:SetJustifyH("LEFT")
                    r.text:SetWordWrap(false)
                    r.countBox = r:CreateTexture(nil, "ARTWORK")
                    r.countBox:SetPoint("LEFT", 169, 0)
                    r.countBox:SetSize(43, 21)
                    r.countBox:SetColorTexture(0.18, 0.16, 0.12, 1)
                    r.plus = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    r.plus:SetPoint("CENTER", r.countBox, "CENTER", 0, 0)
                    r.plus:SetWidth(43)
                    r.plus:SetWordWrap(false)
                    r.plus:SetTextColor(1, 0.78, 0.43)
                    return r
                end)
                row:SetSize(365, 25)
                row:SetPoint("TOPLEFT", 0, y)
                row.text:SetText(selected.name)
                row.plus:SetText("+" .. selected.count)
                for i, action in ipairs(plusActions) do
                    local selectedAction = action
                    local button = AddActionButton("plusAction", action, i == 3 and 68 or 33, 21, action[7], function()
                        RunPlusAction(selected, selectedAction)
                    end)
                    button:SetPoint("LEFT", row, "LEFT", 218 + (i - 1) * 37, 0)
                end
                y = y - 28
            end
        end
    elseif activeTab == "history" then
        local players, playerNames, playerEntries, items, itemByKey = {}, {}, {}, {}, {}
        for _, entry in ipairs(ForeverLootDB.history) do
            local player = tostring(entry.recipient or "Unknown")
            local playerKey = string.lower(player)
            if not playerNames[playerKey] then
                playerNames[playerKey] = player
                playerEntries[playerKey] = {}
                players[#players + 1] = playerKey
            end
            playerEntries[playerKey][#playerEntries[playerKey] + 1] = entry
        end
        table.sort(players)
        if historyPlayer and not playerNames[historyPlayer] then historyPlayer = nil end
        if historyExpandedPlayer and (not playerNames[historyExpandedPlayer]
            or (historyPlayer and historyPlayer ~= historyExpandedPlayer)) then
            historyExpandedPlayer, historyItem = nil, nil
        end
        if historyExpandedPlayer then
            for _, entry in ipairs(playerEntries[historyExpandedPlayer]) do
                local item = tostring(entry.item or "Unknown item")
                local itemID = item:match("|Hitem:(%d+)")
                local key = itemID and ("id:" .. itemID) or ("name:" .. item)
                local group = itemByKey[key]
                if not group then
                    group = {key = key, item = item, itemID = itemID, entries = {}}
                    itemByKey[key] = group
                    items[#items + 1] = group
                end
                group.entries[#group.entries + 1] = entry
            end
        end
        if historyItem and not itemByKey[historyItem] then historyItem = nil end

        AddLabel(rowsFrame, "LOOT HISTORY", y, "GameFontHighlight")
        y = y - 25
        local filterLabel = historyPlayer and playerNames[historyPlayer] or "ALL PLAYERS"
        local filter = AddActionButton("historyFilter", {filterLabel, nil, 1, 0.78, 0.43},
            235, 22, "Filter loot history by player", function()
                historyPlayerOpen = not historyPlayerOpen
                historyPlayerSearch = ""
                FL.Refresh()
                if historyPlayerOpen then mainFrame.historyDropdown.search:SetFocus() end
            end)
        filter.text:SetWidth(205)
        filter.text:SetWordWrap(false)
        if not filter.arrow then
            filter.arrow = filter:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            filter.arrow:SetPoint("RIGHT", -8, 0)
            filter.arrow:SetText("v")
            filter.arrow:SetTextColor(1, 0.78, 0.43)
        end
        filter:SetPoint("TOPLEFT", rowsFrame, "TOPLEFT", 0, y)
        local clearBtn = AddActionButton("historyClear", {"CLEAR", nil, 1, 0.47, 0.40}, 115, 22,
            "Clear all loot history", function()
            ForeverLootDB.history = {}
            historyPlayer, historyExpandedPlayer, historyItem, historyPlayerOpen = nil, nil, nil, false
            historyPlayerSearch = ""
            FL.Refresh()
        end)
        clearBtn:SetPoint("TOPLEFT", rowsFrame, "TOPLEFT", 250, y)
        y = y - 27

        if historyPlayerOpen then
            local panel = AcquireRow("historyDropdown", CreateHistoryDropdown)
            mainFrame.historyDropdown = panel
            panel:SetPoint("TOPLEFT", rowsFrame, "TOPLEFT", 0, y)
            panel.players, panel.playerNames = players, playerNames
            if panel.search:GetText() ~= historyPlayerSearch then
                panel.search:SetText(historyPlayerSearch)
            else
                UpdateHistoryDropdown(panel, false)
            end
            if historySearchFocused then panel.search:SetFocus() end
            y = y - 179
        end

        if #ForeverLootDB.history == 0 then
            AddLabel(rowsFrame, "No loot history yet.", y)
            y = y - 24
        else
            AddLabel(rowsFrame, "|cff9ba1adSelect a player, then an item to view its awards.|r", y, "GameFontHighlightSmall")
            y = y - 22
            for _, playerKey in ipairs(players) do
                if not historyPlayer or historyPlayer == playerKey then
                    local selectedPlayer = playerKey
                    local expanded = playerKey == historyExpandedPlayer
                    local row = AcquireRow("historyPlayerRow", CreateHistoryPlayerRow)
                    row:SetSize(365, 30)
                    row:SetPoint("TOPLEFT", 0, y)
                    row.text:SetText(playerNames[playerKey])
                    row.disclosure:SetText(expanded and "v" or ">")
                    local count = #playerEntries[playerKey]
                    row.count:SetText(count .. (count == 1 and " AWARD" or " AWARDS"))
                    row.background:SetColorTexture(expanded and 0.22 or 0.10, expanded and 0.18 or 0.11,
                        expanded and 0.11 or 0.13, expanded and 0.95 or 0.85)
                    if expanded then row.selection:Show() else row.selection:Hide() end
                    row:SetScript("OnClick", function(_, button)
                        if button == "LeftButton" then
                            if historyExpandedPlayer == selectedPlayer then
                                historyExpandedPlayer = nil
                            else
                                historyExpandedPlayer = selectedPlayer
                            end
                            historyItem = nil
                            FL.Refresh()
                        end
                    end)
                    row:SetScript("OnEnter", function(self)
                        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                        GameTooltip:SetText(playerNames[selectedPlayer])
                        GameTooltip:Show()
                    end)
                    row:SetScript("OnLeave", function() GameTooltip:Hide() end)
                    y = y - 34
                    if expanded then y = AddHistoryItems(items, y) end
                end
            end
        end
    else
        -- Loot tab (default)
        local corpseTitle = currentCorpseName or "LOOT"
        local title = AddLabel(rowsFrame, testMode and "TEST MODE — simulated loot; no real items move" or (corpseTitle .. " — left-click to select"), y, "GameFontHighlight")
        y = y - 24

        if #lootSlots == 0 then
            local empty = AddLabel(rowsFrame, "No lootable items currently detected.", y)
            y = y - 24
        end

        for _, slotData in ipairs(lootSlots) do
            local slot = slotData.slot
            local activeRoll = GetActiveRollForSlot(slot)
            local isTracking = currentActiveSlot == slot and activeRoll ~= nil and not activeRoll.finished
            local row = AcquireRow("loot", function() return CreateListRow("loot") end)
            row:SetSize(365, 40)
            row:SetPoint("TOPLEFT", 0, y)
            row.text:SetText(slotData.name or slotData.link or ItemName(slot))
            row.icon:SetTexture(slotData.icon or "Interface\\Icons\\INV_Misc_QuestionMark")
            if currentActiveSlot == slot then
                row.background:SetColorTexture(0.22, 0.18, 0.11, 0.95)
                row.selection:Show()
                row.trackingLabel:SetText(isTracking and "TRACKING" or "SELECTED")
                row.trackingLabel:Show()
            else
                row.background:SetColorTexture(0.10, 0.11, 0.13, 0.85)
                row.selection:Hide()
                row.trackingLabel:Hide()
            end
            row:SetScript("OnEnter", function(self)
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                if not testMode and GameTooltip.SetLootItem then
                    GameTooltip:SetLootItem(slot)
                else
                    GameTooltip:SetText(ItemName(slot))
                end
                GameTooltip:Show()
            end)
            row:SetScript("OnLeave", function() GameTooltip:Hide() end)
            
            row:SetScript("OnClick", function(self, button)
                if button == "LeftButton" then
                    if IsShiftKeyDown and IsShiftKeyDown() then
                        local link = not testMode and ItemLink(slot)
                        if not link then
                            print("|cffff5555ForeverLoot:|r No item link is available.")
                        elseif not ChatEdit_InsertLink then
                            print("|cffff5555ForeverLoot:|r Chat linking is unavailable.")
                        elseif not ChatEdit_InsertLink(link) then
                            print("|cffff5555ForeverLoot:|r Open a chat input before linking an item.")
                        end
                    else
                        TrackItem(slot)
                    end
                end
            end)
            y = y - 44

            for i, action in ipairs(itemActions) do
                local selectedAction = action
                local button = AddActionButton("itemAction", action, 86, 24, action[7], function()
                    selectedAction[6](slot)
                end)
                button:SetPoint("TOPLEFT", row, "BOTTOMLEFT", (i - 1) * 93, -4)
            end
            y = y - 30

            if activeRoll then
                local rowCount = #activeRoll.rolls
                local panel = AcquireRow("rollPanel", function()
                    return rowsFrame:CreateTexture(nil, "BACKGROUND")
                end)
                panel:SetPoint("TOPLEFT", 0, y)
                panel:SetSize(365, 58 + math.max(1, rowCount) * 28)
                panel:SetColorTexture(0.075, 0.085, 0.10, 1)

                local rollLabel = activeRoll.kind == "MS" and "|cff80d997MAIN SPEC|r" or "|cff86b9edOFF SPEC|r"
                local rollStatus = activeRoll.finished and "ROLL COMPLETE"
                    or ("ACTIVE ROLL - " .. math.max(0, math.ceil(activeRoll.deadline - GetTime())) .. "s")
                AddLabel(rowsFrame, rollLabel .. "   |cffffc66d" .. rollStatus .. "|r", y - 8, "GameFontHighlightSmall")

                local resetBtn = AddActionButton("resetAction", resetAction, 69, 21,
                    "End this roll and clear its entries", function()
                        ClearSlotRoll(slot)
                        FL.Refresh()
                    end)
                resetBtn:SetPoint("TOPRIGHT", rowsFrame, "TOPLEFT", 359, y - 4)

                y = y - 30
                local playerHeader = AddLabel(rowsFrame, "|cff9ba1adPLAYER|r", y, "GameFontHighlightSmall")
                playerHeader:ClearAllPoints()
                playerHeader:SetPoint("TOPLEFT", 53, y)
                local plusHeader = AddLabel(rowsFrame, "|cff9ba1ad+1|r", y, "GameFontHighlightSmall")
                plusHeader:ClearAllPoints()
                plusHeader:SetPoint("TOPLEFT", 183, y)
                plusHeader:SetWidth(47)
                plusHeader:SetJustifyH("RIGHT")
                local scoreHeader = AddLabel(rowsFrame, "|cff9ba1adROLL|r", y, "GameFontHighlightSmall")
                scoreHeader:ClearAllPoints()
                scoreHeader:SetPoint("TOPLEFT", 234, y)
                scoreHeader:SetWidth(36)
                scoreHeader:SetJustifyH("RIGHT")
                y = y - 22
                if rowCount == 0 then
                    AddLabel(rowsFrame, "|cff9ba1adWaiting for rolls...|r", y - 4, "GameFontHighlightSmall")
                    y = y - 28
                end
                SortRolls(activeRoll)
                for rank, entry in ipairs(activeRoll.rolls) do
                    local r = AcquireRow("roll", function() return CreateListRow("roll") end)
                    r:SetSize(353, 25)
                    r:SetPoint("TOPLEFT", 6, y)
                    local isLeader = entry.value == activeRoll.rolls[1].value
                        and (activeRoll.kind ~= "MS"
                            or RollPlus(activeRoll, entry) == RollPlus(activeRoll, activeRoll.rolls[1]))
                    if isLeader then
                        r.background:SetColorTexture(0.22, 0.18, 0.11, 0.95)
                    else
                        r.background:SetColorTexture(0.10, 0.11, 0.13, 0.85)
                    end
                    r.text:SetText(string.format("%d. %s", rank, entry.name))
                    r.plus:SetText("+" .. RollPlus(activeRoll, entry))
                    r.score:SetText(tostring(entry.value))
                    for _, action in ipairs(rollActions) do
                        local selectedAction, selectedEntry = action, entry
                        local button = AddActionButton("rollAction", action, 36, 21,
                            string.format(action[7], entry.name), function()
                                RunRollAction(activeRoll, selectedEntry, selectedAction)
                            end)
                        if selectedAction[1] == "X" then
                            button:SetPoint("LEFT", r, "LEFT", 3, 0)
                        else
                            button:SetPoint("RIGHT", r, "RIGHT", -3, 0)
                        end
                    end
                    y = y - 28
                end
                y = y - 12
            end
        end

        local activeRoll = GetActiveRoll()
        if activeRoll and not activeRoll.slot then
            AddLabel(rowsFrame, activeRoll.kind .. " — " .. activeRoll.item, y, "GameFontHighlight")
            y = y - 18
            for rank, entry in ipairs(activeRoll.rolls) do
                AddLabel(rowsFrame, string.format("%d. %s — %d", rank, entry.name, entry.value), y, "GameFontHighlightSmall")
                y = y - 18
            end
        end
    end

    rowsFrame:SetHeight(math.max(1, -y + 10))
end

function FL.StartRoll(slot, kind)
    local duration = ForeverLootDB.rollSeconds
    if not ValidRollSeconds(duration) then
        print("|cffff5555ForeverLoot:|r Invalid roll duration. Set a valid timer in Settings.")
        return
    end
    local activeRoll = GetActiveRoll()
    if activeRoll and not activeRoll.awarded then
        -- If trying to roll on a different slot, clear the old roll first
        if activeRoll.slot ~= slot then
            SetActiveRoll(nil)
        else
            -- Same slot, same roll - user wants to restart it
            SetActiveRoll(nil)
        end
    end
    local link = ItemName(slot)
    if not link or link == "" then
        print("|cffff5555ForeverLoot:|r Could not get item name for slot " .. tostring(slot))
        return
    end
    rollSerial = rollSerial + 1
    currentActiveSlot = slot  -- Track which slot we're currently rolling
    local newRoll = {
        id = rollSerial, slot = slot, item = link, kind = kind,
        rolls = {}, started = time(), awarded = nil, testMode = testMode,
        deadline = GetTime() + duration, lastCountdown = duration
    }
    if testMode then
        newRoll.rolls = {
            {name="TestPlayerA", value=96}, {name="TestPlayerB", value=84},
            {name="TestPlayerC", value=71}, {name="TestPlayerD", value=43},
        }
        for _, entry in ipairs(newRoll.rolls) do PlusRecord(entry.name) end
        print("|cff33ff99ForeverLoot TEST:|r Simulated " .. kind .. " roll. No raid message sent.")
    else
        local announced = SendRollMessage(newRoll, "Roll " .. kind .. " for " .. link .. " — /roll 100", true)
        if announced then print("|cff33ff99ForeverLoot:|r " .. kind .. " roll started for " .. link) end
    end
    SetActiveRoll(newRoll)
    SendRollCountdown(newRoll, duration)
    FL.Refresh()
end

local function ParseRoll(message)
    if not IsReadable(message) or type(message) ~= "string" then return nil end
    -- English system message: "Player rolls 87 (1-100)"
    local name, value = message:match("^(.+) rolls (%d+) %(%d+%-%d+%)")
    if not name then
        name, value = message:match("^(.+) rolls (%d+)")
    end
    if not name or not value then return nil end
    return name, tonumber(value)
end

local function OnSystemMessage(message)
    -- Use currentActiveSlot to get the right roll
    local activeRoll = GetActiveRollForSlot(currentActiveSlot)
    if not activeRoll then return end
    if activeRoll.finished then return end
    if GetTime() >= activeRoll.deadline then
        FinishRoll(activeRoll)
        return
    end
    local name, value = ParseRoll(message)
    if not name or not value then return end
    if value < 1 or value > 100 then return end
    name = CleanName(name)
    for _, existing in ipairs(activeRoll.rolls) do
        if SameName(existing.name, name) then return end
    end
    PlusRecord(name)
    table.insert(activeRoll.rolls, { name = name, value = value })
    SortRolls(activeRoll)
    FL.Refresh()
end

local ScanLoot

local function EnableTestMode()
    CancelPendingAwards()
    confirmClearPlus = false
    testMode = true
    testPlusPlayers = {}
    SetActiveRoll(nil)
    currentCorpseID = "ForeverLootTest"
    currentCorpseName = nil
    currentActiveSlot = nil
    testLoot = {
        [-1] = "|cffa335ee[Thunderfury, Blessed Blade of the Windseeker]|r",
        [-2] = "|cff0070dd[Brutality Blade]|r",
        [-3] = "|cff1eff00[Fiery Core]|r",
    }
    lootSlots = {
        {slot=-1, icon="Interface\\Icons\\INV_Sword_39"},
        {slot=-2, icon="Interface\\Icons\\INV_Sword_25"},
        {slot=-3, icon="Interface\\Icons\\INV_Misc_Gem_Pearl_04"},
    }
    if mainFrame then mainFrame:Show() end
    FL.Refresh()
    print("|cff33ff99ForeverLoot TEST MODE enabled.|r Sample loot loaded; test awards never move real items.")
end

local function DisableTestMode()
    CancelPendingAwards()
    confirmClearPlus = false
    testMode = false
    SetActiveRoll(nil)
    currentCorpseID = nil
    currentCorpseName = nil
    currentActiveSlot = nil
    testLoot = {}
    lootSlots = {}
    ScanLoot()
    if #lootSlots > 0 and UnitGUID and UnitExists and UnitExists("target") then
        currentCorpseID = UnitGUID("target")
        currentCorpseName = UnitName("target")
        FL.Refresh()
    end
    print("|cff33ff99ForeverLoot:|r Test mode disabled.")
end

ScanLoot = function()
    if testMode then FL.Refresh(); return end
    lootSlots = {}
    local count = GetNumLootItems and GetNumLootItems() or 0
    for slot = 1, count do
        local hasItem = true
        if LootSlotHasItem then
            local ok, result = pcall(LootSlotHasItem, slot)
            if ok then hasItem = result end
        end
        if hasItem and ItemName(slot) ~= "Unknown item" then
            local icon = GetLootSlotInfo and GetLootSlotInfo(slot)
            lootSlots[#lootSlots + 1] = { slot = slot, link = ItemLink(slot), name = ItemName(slot), icon = icon }
        end
    end
    if currentActiveSlot then
        local found = false
        for _, slotData in ipairs(lootSlots) do
            if slotData.slot == currentActiveSlot then found = true; break end
        end
        if not found then currentActiveSlot = nil end
    end
    FL.Refresh()
end

local eventFrame = CreateFrame("Frame")
eventFrame:SetScript("OnUpdate", function()
    local roll = GetActiveRoll()
    if (not roll or roll.finished) and not next(pendingAwards) then return end
    local now = GetTime()
    if roll and not roll.finished then
        local remaining = math.ceil(roll.deadline - now)
        if remaining <= 0 then
            FinishRoll(roll)
        elseif remaining < roll.lastCountdown then
            roll.lastCountdown = remaining
            SendRollCountdown(roll, remaining)
            FL.Refresh()
        end
    end
    for slot, award in pairs(pendingAwards) do
        if now - award.started >= 10 then
            pendingAwards[slot] = nil
            print("|cffff5555ForeverLoot:|r Could not confirm the MS award to " .. award.name .. "; no +1 was added.")
        end
    end
end)
local events = {"PLAYER_LOGIN", "LOOT_OPENED", "LOOT_READY", "LOOT_SLOT_CLEARED", "LOOT_CLOSED", "CHAT_MSG_SYSTEM", "GROUP_ROSTER_UPDATE"}
for _, event in ipairs(events) do
    pcall(eventFrame.RegisterEvent, eventFrame, event)
end
eventFrame:SetScript("OnEvent", function(self, event, ...)
    if event == "PLAYER_LOGIN" then
        InitDB()
        CreateMainWindow()
        CreateSettings()
        print("|cff33ff99ForeverLoot loaded.|r Type /fl or /foreverloot to open.")
    elseif event == "LOOT_OPENED" or event == "LOOT_READY" then
        if not testMode and not IsMasterLooter() then
            if mainFrame then mainFrame:Hide() end
            return
        end
        
        ScanLoot()
        if #lootSlots > 0 then
            -- Get the target's GUID as the corpse ID (do this for both events)
            if UnitGUID and UnitExists("target") then
                local targetGUID = UnitGUID("target")
                if targetGUID ~= currentCorpseID then
                    CancelPendingAwards()
                    SetActiveRoll(nil)
                    currentActiveSlot = nil
                end
                currentCorpseID = targetGUID
                currentCorpseName = UnitName("target")
                FL.Refresh()
            else
                print("|cffff5555ForeverLoot:|r Could not get target GUID")
            end
        end
        if mainFrame then mainFrame:Show() end
    elseif event == "LOOT_SLOT_CLEARED" then
        local slot = ...
        local award = slot and pendingAwards[slot]
        if award and award.corpse == currentCorpseID then
            pendingAwards[slot] = nil
            RecordMSAward(award.name)
        end
        ClearSlotRoll(slot)
        if slot == currentActiveSlot then currentActiveSlot = nil end
        ScanLoot()
    elseif event == "LOOT_CLOSED" then
        CancelPendingAwards()
        SetActiveRoll(nil)
        lootSlots = {}
        currentCorpseID = nil
        currentCorpseName = nil
        currentActiveSlot = nil
        if mainFrame then mainFrame:Hide() end
        FL.Refresh()
    elseif event == "CHAT_MSG_SYSTEM" then
        OnSystemMessage(...)
    elseif event == "GROUP_ROSTER_UPDATE" then
        if mainFrame and mainFrame:IsShown() then FL.Refresh() end
    end
end)

SLASH_FOREVERLOOT1 = "/fl"
SLASH_FOREVERLOOT2 = "/foreverloot"
SlashCmdList["FOREVERLOOT"] = function(msg)
    msg = string.lower(msg or "")
    if msg == "settings" then
        FL.ToggleSettings()
    elseif msg == "test" then
        EnableTestMode()
    elseif msg == "live" then
        DisableTestMode()
    elseif msg == "history" then
        if not mainFrame then CreateMainWindow() end
        activeTab = "history"
        confirmClearPlus = false
        mainFrame:Show()
        FL.Refresh()
    elseif msg == "clear" then
        SetActiveRoll(nil)
        FL.Refresh()
        print("|cff33ff99ForeverLoot:|r Active roll cleared.")
    elseif msg == "debug" then
        print("|cff33ff99ForeverLoot DEBUG INFO:|r")
        print("Test Mode: " .. tostring(testMode))
        local activeRoll = GetActiveRoll()
        print("Active Roll: " .. tostring(activeRoll and activeRoll.item or "None"))
        print("Loot Slots: " .. #lootSlots)
        
        -- Detailed group/raid info
        print("\n=== GROUP STATUS ===")
        print("IsInRaid: " .. tostring(IsInRaid and IsInRaid() or "N/A"))
        print("IsInGroup: " .. tostring(IsInGroup and IsInGroup() or "N/A"))
        
        if GetNumGroupMembers then
            print("GetNumGroupMembers(): " .. GetNumGroupMembers())
        end
        if GetNumRaidMembers then
            print("GetNumRaidMembers(): " .. GetNumRaidMembers())
        end
        if GetNumPartyMembers then
            print("GetNumPartyMembers(): " .. GetNumPartyMembers())
        end
        
        -- Check if functions exist
        print("\n=== API AVAILABILITY ===")
        print("GetMasterLootCandidate exists: " .. tostring(GetMasterLootCandidate ~= nil))
        print("GiveMasterLoot exists: " .. tostring(GiveMasterLoot ~= nil))
        print("GetLootSlotLink exists: " .. tostring(GetLootSlotLink ~= nil))
        
        -- Check chat/action lockdown
        print("\n=== LOCKDOWN STATUS ===")
        if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown then
            print("Chat locked: " .. tostring(C_ChatInfo.InChatMessagingLockdown()))
        end
        if InCombatLockdown then
            print("Combat lockdown: " .. tostring(InCombatLockdown()))
        end
        
        -- Try calling GetMasterLootCandidate with proper signature
        print("\n=== TESTING GetMasterLootCandidate(slot, index) ===")
        if #lootSlots > 0 then
            local testSlot = lootSlots[1].slot
            print("Testing with slot " .. testSlot .. ":")
            if GetMasterLootCandidate then
                for i = 1, 10 do
                    local ok, result = pcall(GetMasterLootCandidate, testSlot, i)
                    if ok then
                        if result then
                            print("  Index " .. i .. ": " .. result)
                        else
                            print("  Index " .. i .. ": nil (end of list)")
                            break
                        end
                    else
                        print("  Index " .. i .. ": ERROR - " .. tostring(result))
                        break
                    end
                end
            else
                print("  GetMasterLootCandidate is not available!")
            end
        else
            print("No loot slots available to test. Open a corpse first.")
        end
        
        -- Check master looter
        print("\n=== MASTER LOOT STATUS ===")
        if GetLootMethod then
            local method, masterlooter, threshold = GetLootMethod()
            print("Loot Method: " .. tostring(method))
            print("Master Looter: " .. tostring(masterlooter))
            print("Threshold: " .. tostring(threshold))
        end
        
        -- Check if raid leader
        print("\n=== LEADER STATUS ===")
        print("IsRaidLeader: " .. tostring(IsRaidLeader and IsRaidLeader() or "N/A"))
        print("IsRaidOfficer: " .. tostring(IsRaidOfficer and IsRaidOfficer() or "N/A"))
        print("IsPartyLeader: " .. tostring(IsPartyLeader and IsPartyLeader() or "N/A"))
        
        print("\n=== CORPSE DATA ===")
        -- Check if we can get target GUID
        if UnitGUID then
            if UnitExists("target") then
                print("Target GUID: " .. tostring(UnitGUID("target")))
                print("Target Name: " .. tostring(UnitName("target")))
                print("Target Level: " .. tostring(UnitLevel("target")))
            else
                print("No target selected")
            end
        end
        
        -- Try to get corpse data
        if UnitExists("corpse") then
            print("Corpse exists!")
            if UnitGUID then print("Corpse GUID: " .. tostring(UnitGUID("corpse"))) end
            if UnitName then print("Corpse Name: " .. tostring(UnitName("corpse"))) end
        else
            print("No corpse unit available")
        end
        
        print("\n=== LOOT SLOT INFO ===")
        for _, slotData in ipairs(lootSlots) do
            local slot = slotData.slot
            local name = ItemName(slot)
            local link = ItemLink(slot)
            print("Slot " .. slot .. ":")
            print("  ItemName: " .. tostring(name))
            print("  ItemLink: " .. tostring(link))
            if GetLootSlotInfo then
                local ok, icon, iname, qty, quality = pcall(GetLootSlotInfo, slot)
                if ok then
                    local qualityNames = {
                        [0] = "Poor (Gray)",
                        [1] = "Common (White)",
                        [2] = "Uncommon (Green)",
                        [3] = "Rare (Blue)",
                        [4] = "Epic (Purple)",
                        [5] = "Legendary (Orange)",
                    }
                    local qualityName = qualityNames[quality] or "Unknown (" .. tostring(quality) .. ")"
                    print("  Quality: " .. qualityName .. " (value: " .. tostring(quality) .. ")")
                    print("  Icon: " .. tostring(icon))
                else
                    print("  GetLootSlotInfo error: " .. tostring(iname))
                end
            end
            
            -- Check if this item can be master looted
            if GetLootMethod then
                local method, masterlooter, threshold = GetLootMethod()
                print("  Loot Threshold: " .. tostring(threshold))
            end
        end
        
        print("\n=== TESTING GiveMasterLoot SIGNATURES ===")
        if #lootSlots > 0 and GiveMasterLoot then
            local slot = lootSlots[1].slot
            local candidates = GetCandidates(slot)
            if #candidates > 0 then
                local candidate = candidates[1]
                print("Test slot: " .. slot)
                print("Test recipient: " .. candidate.name .. " (index " .. candidate.index .. ")")
                
                print("  Try GiveMasterLoot(" .. slot .. ", " .. candidate.index .. "):")
                local ok1, result1 = pcall(GiveMasterLoot, slot, candidate.index)
                print("    Success: " .. tostring(ok1) .. ", Result: " .. tostring(result1))
                
                print("  Try GiveMasterLoot(" .. slot .. ", '" .. candidate.name .. "'):")
                local ok2, result2 = pcall(GiveMasterLoot, slot, candidate.name)
                print("    Success: " .. tostring(ok2) .. ", Result: " .. tostring(result2))
                
                print("  Try GiveMasterLoot(" .. candidate.index .. ", " .. slot .. "):")
                local ok3, result3 = pcall(GiveMasterLoot, candidate.index, slot)
                print("    Success: " .. tostring(ok3) .. ", Result: " .. tostring(result3))
            else
                print("No candidates found for testing")
            end
        end
        
        if activeRoll then
            print("\n=== ACTIVE ROLL INFO ===")
            print("  Item: " .. activeRoll.item)
            print("  Kind: " .. activeRoll.kind)
            print("  Slot: " .. tostring(activeRoll.slot))
            print("  Rolls: " .. #activeRoll.rolls)
            for i, r in ipairs(activeRoll.rolls) do
                print("    " .. i .. ". " .. r.name .. " - " .. r.value)
            end
        end
    else
        if not mainFrame then CreateMainWindow() end
        mainFrame:Show()
        FL.Refresh()
    end
end

if EllesmereUI and EllesmereUI.RegisterSkin then
    EllesmereUI.RegisterSkin("ForeverLoot", function(S)
        skinAPI = S
        
        if mainFrame then
            ApplyShellSkin(mainFrame)
            mainFrame.closeButton.text:Hide()
            S.CloseButton(mainFrame.closeButton)
            for _, child in ipairs({mainFrame:GetChildren()}) do
                if child:GetObjectType() == "Button" and child ~= mainFrame.closeButton
                    and child ~= mainFrame.resizeGrip and not child.foreverLootHeaderButton then
                    S.Button(child)
                end
            end
            if mainFrame.ScrollBar then S.ScrollBar(mainFrame.ScrollBar) end
            if rowsFrame and rowsFrame.pool and rowsFrame.pool.button then
                for _, button in ipairs(rowsFrame.pool.button) do S.Button(button) end
            end
        end
        if settingsFrame then
            ApplyShellSkin(settingsFrame)
            settingsFrame.closeButton.text:Hide()
            S.CloseButton(settingsFrame.closeButton)
        end
    end)
end
