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
    history = {},
    windowPoint = nil,
    windowX = 0,
    windowY = 0,
}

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

local function SendAnnouncement(message)
    if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
        and C_ChatInfo.InChatMessagingLockdown() then
        print("|cffff5555ForeverLoot:|r Chat is restricted right now. Try the announcement again out of combat.")
        return false
    end
    if not SendChatMessage then
        print("|cffff5555ForeverLoot:|r Chat messaging is unavailable.")
        return false
    end
    local channel = ChatChannel()
    SendChatMessage(message, channel)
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

local function GiveItemTo(slot, targetName)
    if not slot or not targetName then return false, "Missing loot slot or recipient." end
    if testMode then print("|cff33ff99ForeverLoot TEST:|r Simulated award to " .. tostring(targetName) .. ". No real loot moved."); return true end
    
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
            -- GiveMasterLoot signature: GiveMasterLoot(slot, index)
            local ok, err = pcall(GiveMasterLoot, slot, candidate.index)
            if not ok then
                return false, "API error: " .. tostring(err)
            end
            -- If we get here, the pcall succeeded with no error
            -- Assume the award worked (even though it returns nil)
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

local mainFrame, rowsFrame, menuFrame, settingsFrame
local activeRolls = {}  -- Table of rolls indexed by corpseID_slot
local lootSlots = {}
local rollSerial = 0
local activeTab = "loot"  -- "loot" or "history"
local currentCorpseID = nil  -- Current corpse's GUID
local currentCorpseName = nil  -- Current corpse's name
local currentActiveSlot = nil  -- Currently rolling slot (for tracking incoming rolls)
local skinAPI = nil  -- Will hold EllesmereUI's skin API if available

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
        for key, roll in pairs(activeRolls) do
            if key:match("^" .. currentCorpseID .. "_") and not roll.awarded then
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
            for key in pairs(activeRolls) do
                if key:match("^" .. currentCorpseID .. "_") then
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

local function CreateButton(parent, text, width, height)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(width or 100, height or 22)
    b:SetText(text)
    return b
end

local function CloseMenu()
    if menuFrame then menuFrame:Hide() end
end

local function EnsureMenu()
    if menuFrame then return end
    menuFrame = CreateFrame("Frame", "ForeverLootContextMenu", UIParent, "BackdropTemplate")
    menuFrame:SetFrameStrata("DIALOG")
    menuFrame:SetSize(130, 130)
    menuFrame:SetBackdrop({
        bgFile = "Interface/Tooltips/UI-Tooltip-Background",
        edgeFile = "Interface/Tooltips/UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 }
    })
    menuFrame:SetBackdropColor(0.05, 0.05, 0.05, 0.98)
    
    if skinAPI then skinAPI.Panel(menuFrame, {inset = true}) end
    
    menuFrame.buttons = {}
    local labels = {"Main Spec", "Off Spec", "Bank", "Disenchant", "Track This Item"}
    for i, label in ipairs(labels) do
        local b = CreateButton(menuFrame, label, 110, 18)
        b:SetPoint("TOP", 0, -25 - (i - 1) * 20)
        if skinAPI then skinAPI.Button(b) end
        menuFrame.buttons[i] = b
    end
    
    menuFrame:Hide()
end

local function ShowItemMenu(slot, anchor)
    EnsureMenu()
    
    -- If menu is already open, close it
    if menuFrame:IsShown() then
        CloseMenu()
        return
    end
    
    menuFrame:SetHeight(130)
    
    -- Reset all buttons to default state
    local labels = {"Main Spec", "Off Spec", "Bank", "Disenchant", "Track This Item"}
    for i = 1, 5 do
        menuFrame.buttons[i]:SetText(labels[i])
        menuFrame.buttons[i]:Show()
        menuFrame.buttons[i]:ClearAllPoints()
        menuFrame.buttons[i]:SetPoint("TOP", 0, -25 - (i - 1) * 20)
    end
    
    local actions = {
        function() FL.StartRoll(slot, "MS") end,
        function() FL.StartRoll(slot, "OS") end,
        function()
            local name = ForeverLootDB.bankCharacter
            if name == "" then print("|cffff5555ForeverLoot:|r Set a bank character in Settings first."); return end
            local ok, err = GiveItemTo(slot, name)
            if ok then
                AddHistory({ item = ItemName(slot), recipient = name, method = "Bank", time = date("%m-%d %H:%M") })
                SetActiveRoll(nil)
                FL.Refresh()
            else print("|cffff5555ForeverLoot:|r " .. err) end
        end,
        function()
            local name = ForeverLootDB.disenchanterCharacter
            if name == "" then print("|cffff5555ForeverLoot:|r Set a disenchanter in Settings first."); return end
            local ok, err = GiveItemTo(slot, name)
            if ok then
                AddHistory({ item = ItemName(slot), recipient = name, method = "Disenchant", time = date("%m-%d %H:%M") })
                SetActiveRoll(nil)
                FL.Refresh()
            else print("|cffff5555ForeverLoot:|r " .. err) end
        end,
        function()
            currentActiveSlot = slot
            print("|cff33ff99ForeverLoot:|r Now tracking rolls for " .. ItemName(slot))
            FL.Refresh()
        end,
    }
    for i, action in ipairs(actions) do
        menuFrame.buttons[i]:SetScript("OnClick", function()
            CloseMenu()
            action()
        end)
    end
    menuFrame:ClearAllPoints()
    local x, y = GetCursorPosition()
    local uiScale = UIParent:GetScale()
    menuFrame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / uiScale, y / uiScale)
    menuFrame:Show()
end

local function ShowRollEntryMenu(session, entry, anchor)
    EnsureMenu()
    
    -- If menu is already open, close it
    if menuFrame:IsShown() then
        CloseMenu()
        return
    end
    
    menuFrame.buttons[1]:SetText("Award item")
    menuFrame.buttons[2]:SetText("Remove roll")
    menuFrame.buttons[3]:Hide()
    menuFrame.buttons[4]:Hide()
    menuFrame.buttons[5]:Hide()
    menuFrame:SetHeight(75)
    menuFrame.buttons[1]:ClearAllPoints()
    menuFrame.buttons[1]:SetPoint("TOP", 0, -25)
    menuFrame.buttons[2]:ClearAllPoints()
    menuFrame.buttons[2]:SetPoint("TOP", 0, -45)
    menuFrame.buttons[1]:Show()
    menuFrame.buttons[2]:Show()
    menuFrame.buttons[1]:SetScript("OnClick", function()
        CloseMenu()
        local ok, err = GiveItemTo(session.slot, entry.name)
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
    end)
    menuFrame.buttons[2]:SetScript("OnClick", function()
        CloseMenu()
        for i, v in ipairs(session.rolls) do
            if v == entry then table.remove(session.rolls, i); break end
        end
        FL.Refresh()
    end)
    menuFrame:ClearAllPoints()
    local x, y = GetCursorPosition()
    local uiScale = UIParent:GetScale()
    menuFrame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / uiScale, y / uiScale)
    menuFrame:Show()
end

local function CreateMainWindow()
    if mainFrame then return end
    mainFrame = CreateFrame("Frame", "ForeverLootFrame", UIParent, "BasicFrameTemplateWithInset")
    mainFrame:SetSize(430, 420)
    mainFrame:SetPoint("CENTER")
    mainFrame:SetMovable(true)
    mainFrame:EnableMouse(true)
    mainFrame:RegisterForDrag("LeftButton")
    mainFrame:SetScript("OnDragStart", mainFrame.StartMoving)
    mainFrame:SetScript("OnDragStop", function(self)
        self:StopMovingOrSizing()
        local point, _, _, x, y = self:GetPoint()
        ForeverLootDB.windowPoint, ForeverLootDB.windowX, ForeverLootDB.windowY = point, x, y
    end)
    mainFrame.title = mainFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    mainFrame.title:SetPoint("LEFT", mainFrame.TitleBg, "LEFT", 5, 0)
    mainFrame.title:SetText("ForeverLoot")
    
    if skinAPI then
        skinAPI.Shell(mainFrame)
    end
    
    local settings = CreateButton(mainFrame, "Settings", 75, 20)
    settings:SetPoint("TOPRIGHT", mainFrame, "TOPRIGHT", -32, -5)
    settings:SetScript("OnClick", function() FL.ToggleSettings() end)
    if skinAPI then skinAPI.Button(settings) end
    
    local lootTab = CreateButton(mainFrame, "Loot", 70, 20)
    lootTab:SetPoint("TOPRIGHT", settings, "TOPLEFT", -4, 0)
    lootTab:SetScript("OnClick", function()
        activeTab = "loot"
        FL.Refresh()
    end)
    if skinAPI then skinAPI.Button(lootTab) end
    
    local historyTab = CreateButton(mainFrame, "History", 70, 20)
    historyTab:SetPoint("TOPRIGHT", lootTab, "TOPLEFT", -4, 0)
    historyTab:SetScript("OnClick", function()
        activeTab = "history"
        FL.Refresh()
    end)
    if skinAPI then skinAPI.Button(historyTab) end

    local scroll = CreateFrame("ScrollFrame", nil, mainFrame, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 12, -34)
    scroll:SetPoint("BOTTOMRIGHT", -30, 12)
    if skinAPI then skinAPI.ScrollBar(scroll.ScrollBar) end
    rowsFrame = CreateFrame("Frame", nil, scroll)
    rowsFrame:SetSize(380, 1)
    scroll:SetScrollChild(rowsFrame)

    if settingsFrame then settingsFrame:SetFrameStrata("DIALOG") end
    if ForeverLootDB.windowPoint then
        mainFrame:ClearAllPoints()
        mainFrame:SetPoint(ForeverLootDB.windowPoint, UIParent, ForeverLootDB.windowPoint,
            ForeverLootDB.windowX or 0, ForeverLootDB.windowY or 0)
    end
    
    mainFrame:Hide()
end

local function CreateSettings()
    if settingsFrame then return end
    settingsFrame = CreateFrame("Frame", "ForeverLootSettings", UIParent, "BasicFrameTemplateWithInset")
    settingsFrame:SetSize(400, 320)
    settingsFrame:SetPoint("CENTER")
    settingsFrame:SetFrameStrata("DIALOG")
    if skinAPI then skinAPI.Panel(settingsFrame) end
    
    settingsFrame.title = settingsFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    settingsFrame.title:SetPoint("LEFT", settingsFrame.TitleBg, "LEFT", 5, 0)
    settingsFrame.title:SetText("ForeverLoot Settings")

    local bankLabel = settingsFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    bankLabel:SetPoint("TOPLEFT", 18, -42)
    bankLabel:SetText("Bank character:")
    local bank = CreateFrame("EditBox", nil, settingsFrame, "InputBoxTemplate")
    bank:SetSize(190, 24)
    bank:SetPoint("TOPLEFT", bankLabel, "BOTTOMLEFT", 0, -5)
    bank:SetAutoFocus(false)
    bank:SetScript("OnEnterPressed", function(self) ForeverLootDB.bankCharacter = self:GetText(); self:ClearFocus() end)
    bank:SetScript("OnEditFocusLost", function(self) ForeverLootDB.bankCharacter = self:GetText() end)
    if skinAPI then skinAPI.EditBox(bank) end

    local deLabel = settingsFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    deLabel:SetPoint("TOPLEFT", bank, "BOTTOMLEFT", 0, -12)
    deLabel:SetText("Disenchanter:")
    local de = CreateFrame("EditBox", nil, settingsFrame, "InputBoxTemplate")
    de:SetSize(190, 24)
    de:SetPoint("TOPLEFT", deLabel, "BOTTOMLEFT", 0, -5)
    de:SetAutoFocus(false)
    de:SetScript("OnEnterPressed", function(self) ForeverLootDB.disenchanterCharacter = self:GetText(); self:ClearFocus() end)
    de:SetScript("OnEditFocusLost", function(self) ForeverLootDB.disenchanterCharacter = self:GetText() end)
    if skinAPI then skinAPI.EditBox(de) end

    local thresholdLabel = settingsFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    thresholdLabel:SetPoint("TOPLEFT", de, "BOTTOMLEFT", 0, -18)
    thresholdLabel:SetText("Loot Threshold:")
    
    local thresholds = {
        {name="Poor", value=0, color="|cff9d9d9d"},
        {name="Common", value=1, color="|cffffffff"},
        {name="Uncommon", value=2, color="|cff1eff00"},
        {name="Rare", value=3, color="|cff0070dd"},
        {name="Epic", value=4, color="|cffa335ee"},
    }
    
    local buttonWidth = 65
    local buttonHeight = 20
    local startX = 18
    local spacing = 3
    
    settingsFrame.thresholdButtons = {}
    for i, threshold in ipairs(thresholds) do
        local btn = CreateButton(settingsFrame, threshold.name, buttonWidth, buttonHeight)
        btn:SetPoint("TOPLEFT", startX + (i-1) * (buttonWidth + spacing), -180)
        if skinAPI then skinAPI.Button(btn) end
        btn:SetScript("OnClick", function()
            if SetLootThreshold then
                local ok, err = pcall(SetLootThreshold, threshold.value)
                if ok then
                    print("|cff33ff99ForeverLoot:|r Loot threshold set to " .. threshold.name)
                else
                    print("|cffff5555ForeverLoot:|r Could not set threshold: " .. tostring(err))
                end
            else
                print("|cffff5555ForeverLoot:|r SetLootThreshold API not available")
            end
        end)
        settingsFrame.thresholdButtons[i] = btn
    end

    local save = CreateButton(settingsFrame, "Save", 80, 22)
    save:SetPoint("BOTTOMRIGHT", -12, 12)
    if skinAPI then skinAPI.Button(save) end
    save:SetScript("OnClick", function()
        ForeverLootDB.bankCharacter = bank:GetText()
        ForeverLootDB.disenchanterCharacter = de:GetText()
        settingsFrame:Hide()
        print("|cff33ff99ForeverLoot:|r Settings saved.")
    end)
    settingsFrame.bankEdit = bank
    settingsFrame.deEdit = de
    settingsFrame:Hide()
end

function FL.ToggleSettings()
    CreateSettings()
    settingsFrame.bankEdit:SetText(ForeverLootDB.bankCharacter or "")
    settingsFrame.deEdit:SetText(ForeverLootDB.disenchanterCharacter or "")
    if settingsFrame:IsShown() then settingsFrame:Hide() else settingsFrame:Show() end
end

local function ClearRows()
    if not rowsFrame then return end
    if rowsFrame.children then
        for _, child in ipairs(rowsFrame.children) do child:Hide(); child:SetParent(nil) end
    end
    rowsFrame.children = {}
end

local function AddLabel(parent, text, y, font)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormal")
    fs:SetPoint("TOPLEFT", 4, y)
    fs:SetJustifyH("LEFT")
    fs:SetText(text)
    return fs
end

function FL.Refresh()
    if not mainFrame then CreateMainWindow() end
    ClearRows()
    local y = -4
    
    if activeTab == "history" then
        -- History tab
        local clearBtn = CreateButton(rowsFrame, "Clear History", 100, 20)
        clearBtn:SetPoint("TOPLEFT", 10, y)
        clearBtn:SetScript("OnClick", function()
            ForeverLootDB.history = {}
            FL.Refresh()
        end)
        rowsFrame.children[#rowsFrame.children + 1] = clearBtn
        y = y - 26
        
        local title = AddLabel(rowsFrame, "LOOT HISTORY", y, "GameFontHighlight")
        rowsFrame.children[#rowsFrame.children + 1] = title
        y = y - 24
        
        if #ForeverLootDB.history == 0 then
            local empty = AddLabel(rowsFrame, "No loot history yet.", y)
            rowsFrame.children[#rowsFrame.children + 1] = empty
            y = y - 24
        else
            for i, h in ipairs(ForeverLootDB.history) do
                local rollStr = h.roll and ("Roll: " .. h.roll) or ""
                
                -- Item name line
                local itemLine = AddLabel(rowsFrame,
                    string.format("[%d] %s", i, tostring(h.item)),
                    y, "GameFontNormal")
                rowsFrame.children[#rowsFrame.children + 1] = itemLine
                y = y - 16
                
                -- Recipient and method line
                local recipientLine = AddLabel(rowsFrame,
                    string.format("     - %s (%s)", tostring(h.recipient), tostring(h.method)),
                    y, "GameFontNormal")
                rowsFrame.children[#rowsFrame.children + 1] = recipientLine
                y = y - 16
                
                -- Roll and time line
                local timeStr = tostring(h.time or "unknown time")
                local detailsLine = AddLabel(rowsFrame,
                    rollStr ~= "" and ("     - " .. rollStr .. " - " .. timeStr) or ("     - " .. timeStr),
                    y, "GameFontNormal")
                rowsFrame.children[#rowsFrame.children + 1] = detailsLine
                y = y - 20
            end
        end
    else
        -- Loot tab (default)
        local corpseTitle = currentCorpseName or "LOOT"
        local title = AddLabel(rowsFrame, testMode and "TEST MODE — simulated loot; no real items move" or (corpseTitle .. " — right-click an item"), y, "GameFontHighlight")
        rowsFrame.children[#rowsFrame.children + 1] = title
        y = y - 24

        if #lootSlots == 0 then
            local empty = AddLabel(rowsFrame, "No lootable items currently detected.", y)
            rowsFrame.children[#rowsFrame.children + 1] = empty
            y = y - 24
        end

        for _, slotData in ipairs(lootSlots) do
            local slot = slotData.slot
            local row = CreateFrame("Button", nil, rowsFrame)
            row:SetSize(300, 25)
            row:SetPoint("TOPLEFT", 0, y)
            row:RegisterForClicks("RightButtonUp")
            row.text = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            row.text:SetPoint("LEFT", 5, 0)
            row.text:SetWidth(285)
            row.text:SetJustifyH("LEFT")
            row.text:SetText(slotData.name or slotData.link)
            
            local trackBtn = CreateButton(rowsFrame, "Track", 60, 18)
            trackBtn:SetPoint("TOPRIGHT", rowsFrame, "TOPLEFT", 365, y - 4)
            trackBtn:RegisterForClicks("LeftButtonUp")
            trackBtn:SetScript("OnClick", function()
                currentActiveSlot = slot
                print("|cff33ff99ForeverLoot:|r Now tracking rolls for " .. (slotData.name or slotData.link))
                FL.Refresh()
            end)
            
        row:SetScript("OnClick", function(self, button)
            if button == "RightButton" then ShowItemMenu(slot, self) end
        end)
        rowsFrame.children[#rowsFrame.children + 1] = row
        rowsFrame.children[#rowsFrame.children + 1] = trackBtn
        y = y - 26

        local activeRoll = GetActiveRollForSlot(slot)
        if activeRoll then
            local header = AddLabel(rowsFrame,
                activeRoll.kind .. " — " .. activeRoll.item ..
                (activeRoll.awarded and (" |cff33ff99(Awarded: " .. activeRoll.awarded .. ")|r") or ""),
                y, "GameFontHighlightSmall")
            rowsFrame.children[#rowsFrame.children + 1] = header
            
            local clearBtn = CreateButton(rowsFrame, "Clear Roll", 80, 18)
            clearBtn:SetPoint("TOPRIGHT", rowsFrame, "TOPLEFT", 365, y - 3)
            clearBtn:SetScript("OnClick", function()
                ClearSlotRoll(slot)
                FL.Refresh()
            end)
            rowsFrame.children[#rowsFrame.children + 1] = clearBtn
            
            y = y - 18
            for rank, entry in ipairs(activeRoll.rolls) do
                local r = CreateFrame("Button", nil, rowsFrame)
                r:SetSize(355, 19)
                r:SetPoint("TOPLEFT", 12, y)
                r:RegisterForClicks("RightButtonUp")
                r.text = r:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                r.text:SetPoint("LEFT", 2, 0)
                r.text:SetText(string.format("%d. %s — %d", rank, entry.name, entry.value))
                r:SetScript("OnClick", function(self, button)
                    if button == "RightButton" then ShowRollEntryMenu(activeRoll, entry, self) end
                end)
                rowsFrame.children[#rowsFrame.children + 1] = r
                y = y - 19
            end
            y = y - 6
        end
    end

    local activeRoll = GetActiveRoll()
    if activeRoll and not activeRoll.slot then
        local header = AddLabel(rowsFrame, activeRoll.kind .. " — " .. activeRoll.item, y, "GameFontHighlight")
        rowsFrame.children[#rowsFrame.children + 1] = header
        y = y - 20
        for rank, entry in ipairs(activeRoll.rolls) do
            local r = AddLabel(rowsFrame, string.format("%d. %s — %d", rank, entry.name, entry.value), y, "GameFontHighlightSmall")
            rowsFrame.children[#rowsFrame.children + 1] = r
            y = y - 18
        end
    end
    end

    rowsFrame:SetHeight(math.max(1, -y + 10))
end

function FL.StartRoll(slot, kind)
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
        rolls = {}, started = time(), awarded = nil
    }
    if testMode then
        newRoll.rolls = {
            {name="TestPlayerA", value=96}, {name="TestPlayerB", value=84},
            {name="TestPlayerC", value=71}, {name="TestPlayerD", value=43},
        }
        print("|cff33ff99ForeverLoot TEST:|r Simulated " .. kind .. " roll. No raid message sent.")
    else
        local announced = SendAnnouncement("Roll " .. kind .. " for " .. link .. " — /roll 100")
        if announced then print("|cff33ff99ForeverLoot:|r " .. kind .. " roll started for " .. link) end
    end
    SetActiveRoll(newRoll)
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
    local name, value = ParseRoll(message)
    if not name or not value then return end
    if value < 1 or value > 100 then return end
    name = CleanName(name)
    for _, existing in ipairs(activeRoll.rolls) do
        if SameName(existing.name, name) then
            existing.value = value
            table.sort(activeRoll.rolls, function(a, b) return a.value > b.value end)
            FL.Refresh()
            return
        end
    end
    table.insert(activeRoll.rolls, { name = name, value = value })
    table.sort(activeRoll.rolls, function(a, b)
        if a.value == b.value then return string.lower(a.name) < string.lower(b.name) end
        return a.value > b.value
    end)
    FL.Refresh()
end

local function EnableTestMode()
    testMode = true
    SetActiveRoll(nil)
    testLoot = {
        [-1] = "|cffa335ee[Thunderfury, Blessed Blade of the Windseeker]|r",
        [-2] = "|cff0070dd[Brutality Blade]|r",
        [-3] = "|cff1eff00[Fiery Core]|r",
    }
    lootSlots = {{slot=-1}, {slot=-2}, {slot=-3}}
    if mainFrame then mainFrame:Show() end
    FL.Refresh()
    print("|cff33ff99ForeverLoot TEST MODE enabled.|r Sample loot loaded; test awards never move real items.")
end

local function DisableTestMode()
    testMode = false
    SetActiveRoll(nil)
    testLoot = {}
    lootSlots = {}
    ScanLoot()
    print("|cff33ff99ForeverLoot:|r Test mode disabled.")
end

local function ScanLoot()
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
            lootSlots[#lootSlots + 1] = { slot = slot, link = ItemLink(slot), name = ItemName(slot) }
        end
    end
    FL.Refresh()
end

local eventFrame = CreateFrame("Frame")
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
            CloseMenu()
            return
        end
        
        ScanLoot()
        if #lootSlots > 0 then
            -- Get the target's GUID as the corpse ID (do this for both events)
            if UnitGUID and UnitExists("target") then
                local targetGUID = UnitGUID("target")
                -- Only close menu if this is a different corpse
                if targetGUID ~= currentCorpseID then
                    CloseMenu()
                    SetActiveRoll(nil)
                end
                currentCorpseID = targetGUID
                currentCorpseName = UnitName("target")
            else
                print("|cffff5555ForeverLoot:|r Could not get target GUID")
            end
        else
            CloseMenu()
        end
        if mainFrame then mainFrame:Show() end
    elseif event == "LOOT_SLOT_CLEARED" then
        ScanLoot()
    elseif event == "LOOT_CLOSED" then
        lootSlots = {}
        currentCorpseID = nil
        currentCorpseName = nil
        if mainFrame then mainFrame:Hide() end
        CloseMenu()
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
            S.Shell(mainFrame)
            local lootTab, historyTab, settings
            for _, child in ipairs({mainFrame:GetChildren()}) do
                if child:GetObjectType() == "Button" then
                    S.Button(child)
                end
            end
            if mainFrame.ScrollBar then S.ScrollBar(mainFrame.ScrollBar) end
        end
        if settingsFrame then
            S.Panel(settingsFrame)
            for _, child in ipairs({settingsFrame:GetChildren()}) do
                if child:GetObjectType() == "Button" then
                    S.Button(child)
                elseif child:GetObjectType() == "EditBox" then
                    S.EditBox(child)
                end
            end
        end
        if menuFrame then
            S.Panel(menuFrame, {inset = true})
            for _, button in ipairs(menuFrame.buttons or {}) do
                S.Button(button)
            end
        end
    end)
end
