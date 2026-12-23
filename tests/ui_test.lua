local frames, named = {}, {}
local methods = {}
local mt = {__index = methods}

for _, name in ipairs({
    "SetMovable", "EnableMouse", "RegisterForDrag", "SetFrameStrata",
    "SetFrameLevel", "SetBackdrop", "SetBackdropColor", "SetBackdropBorderColor", "SetAutoFocus",
    "RegisterEvent", "SetScrollChild", "SetAllPoints",
    "SetJustifyH", "SetFontObject",
    "SetNormalFontObject", "SetOwner", "SetNormalTexture", "SetHighlightTexture",
    "SetPushedTexture", "SetWordWrap", "SetTextInsets", "EnableMouseWheel",
}) do methods[name] = function() end end

local function object(kind, name, parent)
    local o = setmetatable({kind = kind, parent = parent, shown = true, scripts = {}}, mt)
    frames[#frames + 1] = o
    if name then named[name] = o end
    return o
end

function methods:SetScript(name, fn) self.scripts[name] = fn end
function methods:EnableMouse(value) self.mouseEnabled = value end
function methods:CreateFontString() return object("FontString", nil, self) end
function methods:CreateTexture(_, layer)
    local texture = object("Texture", nil, self)
    texture.layer = layer
    return texture
end
function methods:SetText(text)
    self.label = text
    if self.kind == "EditBox" and self.scripts.OnTextChanged then self.scripts.OnTextChanged(self, false) end
end
function methods:GetText() return self.label or "" end
function methods:RegisterForClicks(...) self.clicks = {...} end
function methods:SetPoint(...) self.point = {...} end
function methods:ClearAllPoints() self.point = nil end
function methods:SetSize(width, height) self.width, self.height = width, height end
function methods:SetWidth(width) self.width = width end
function methods:SetHeight(height) self.height = height end
function methods:SetVerticalScroll(offset) self.scrollOffset = offset end
function methods:GetVerticalScroll() return self.scrollOffset or 0 end
function methods:SetFocus() self.focused = true end
function methods:ClearFocus() self.focused = false end
function methods:HasFocus() return self.focused or false end
function methods:GetWidth() return self.width end
function methods:GetHeight() return self.height end
function methods:SetTexture(texture) self.texture = texture end
function methods:SetTextColor(r, g, b, a) self.textColor = {r, g, b, a} end
function methods:SetClampedToScreen(value) self.clamped = value end
function methods:IsMouseOver() return self.mouseOver or false end
function methods:SetAlpha(alpha) self.alpha = alpha end
function methods:SetScale(scale) self.scale = scale end
function methods:SetColorTexture(r, g, b, a) self.color = {r, g, b, a} end
function methods:Show() self.shown = true end
function methods:Hide()
    self.shown = false
    if self.search then self.search:ClearFocus() end
end
function methods:IsShown() return self.shown end
function methods:GetFrameLevel() return 1 end
function methods:GetScale() return self.scale or 1 end
function methods:GetEffectiveScale()
    return self.effectiveScale or (self.parent and self.parent:GetEffectiveScale() * self:GetScale()) or self:GetScale()
end
function methods:GetPoint()
    if self.point and self.point[2] == UIParent then return unpack(self.point) end
    return "CENTER", UIParent, "CENTER", 0, 0
end
function methods:GetLeft()
    if self.point and self.point[3] == "BOTTOMLEFT" then return self.point[4] end
    return 100
end
function methods:GetTop()
    if self.point and self.point[3] == "BOTTOMLEFT" then return self.point[5] end
    return 900
end
function methods:GetObjectType() return self.kind end
function methods:GetChildren()
    local children = {}
    for _, child in ipairs(frames) do
        if child.parent == self and child.kind ~= "FontString" and child.kind ~= "Texture" then
            children[#children + 1] = child
        end
    end
    return unpack(children)
end

UIParent = object("Frame", "UIParent")
UIParent:SetSize(1920, 1080)
UIParent.effectiveScale = 0.8
GameTooltip = object("GameTooltip")
SlashCmdList = {}
function CreateFrame(kind, name, parent, template)
    local o = object(kind, name, parent)
    o.template = template
    if template == "BasicFrameTemplateWithInset" then o.TitleBg = object("Texture") end
    if template == "UIPanelScrollFrameTemplate" then o.ScrollBar = object("Slider") end
    return o
end
local cursorX, cursorY, mouseDown = 100, 100, false
local clock = 0
function GetTime() return clock end
function GetCursorPosition() return cursorX, cursorY end
function IsMouseButtonDown() return mouseDown end
function time() return 100 end
function date() return "now" end
function GetNumLootItems() return 0 end
function UnitExists() return false end

local applySkin
EllesmereUI = {RegisterSkin = function(_, callback) applySkin = callback end}
local FL = {}
local loadAddon = assert(loadfile("ForeverLoot.lua"))
loadAddon("ForeverLoot", FL)

local eventFrame
for _, frame in ipairs(frames) do
    if frame.scripts.OnEvent then eventFrame = frame end
end
assert(eventFrame, "event frame missing")
eventFrame.scripts.OnEvent(eventFrame, "PLAYER_LOGIN")
assert(named.ForeverLootFrame.shellBackground.shown, "custom shell missing without a skin")
local window = named.ForeverLootFrame
assert(not window.template, "stock frame trim is still present")
assert(window.title.point[2] >= 10 and window.title.point[3] <= -10, "title is not inset")
assert(window.title.point[2] + window.title.width < window.subtitle.point[2], "title overlaps subtitle")
assert(#window.borders == 4, "window border is incomplete")
for _, button in ipairs({window.lootTab, window.historyTab, window.plusTab, window.settingsButton}) do
    assert(not button.template and button.background.color[4] > 0
        and button.highlight.layer == "HIGHLIGHT" and button.highlight.color[4] > 0,
        "header button is not using the custom theme")
end
assert(window.lootTab.text.label == "Loot" and window.historyTab.text.label == "History"
    and window.plusTab.text.label == "MS>OS+1" and window.settingsButton.text.label == "Settings",
    "header button labels changed")
assert(window.lootTab.indicator.shown and not window.historyTab.indicator.shown
    and not window.plusTab.indicator.shown and window.settingsButton.indicator.shown,
    "initial header button states are incorrect")
for channel = 1, 4 do
    assert(window.settingsButton.background.color[channel] == window.header.color[channel],
        "settings background does not blend into the header")
end
assert(window.settingsButton.text.textColor[1] > window.settingsButton.text.textColor[3]
    and window.settingsButton.indicator.color[1] > window.settingsButton.indicator.color[3]
    and window.settingsButton.highlight.color[1] == window.settingsButton.highlight.color[3]
    and window.settingsButton.pressed.color[1] == window.settingsButton.pressed.color[3],
    "settings accents or interaction backgrounds have the wrong color")

local function isVisible(frame)
    while frame do
        if not frame.shown then return false end
        frame = frame.parent
    end
    return true
end

local function visibleButton(label)
    for _, frame in ipairs(frames) do
        if frame.kind == "Button" and isVisible(frame) and frame.label == label then return frame end
    end
end

local function visibleText(fragment)
    for _, frame in ipairs(frames) do
        if frame.kind == "FontString" and isVisible(frame) and type(frame.label) == "string"
            and frame.label:find(fragment, 1, true) then
            return frame
        end
    end
end

local function rollRow(name)
    for _, frame in ipairs(frames) do
        if frame.kind == "Button" and isVisible(frame) and frame.score and frame.text.label:find(name, 1, true) then
            return frame
        end
    end
end

local function lootRow(name)
    for _, frame in ipairs(frames) do
        if frame.kind == "Button" and isVisible(frame) and frame.selection
            and frame.text.label:find(name, 1, true) then
            return frame
        end
    end
end

local function historyPlayerRow(name)
    for _, frame in ipairs(frames) do
        if frame.kind == "Button" and isVisible(frame) and frame.historyPlayer and frame.text.label == name then
            return frame
        end
    end
end

local function itemButtons(row)
    local buttons = {}
    for _, frame in ipairs(frames) do
        if frame.kind == "Button" and isVisible(frame) and frame.point and frame.point[2] == row then
            buttons[#buttons + 1] = frame
        end
    end
    table.sort(buttons, function(a, b) return a.point[4] < b.point[4] end)
    return buttons
end

local function rollButton(row, label)
    for _, button in ipairs(itemButtons(row)) do
        if button.text.label == label then return button end
    end
end

local function statusRow(name)
    for _, frame in ipairs(frames) do
        if frame.kind == "Frame" and isVisible(frame) and frame.countBox
            and frame.text.label == name then return frame end
    end
end

local function actionButton(label)
    for _, frame in ipairs(frames) do
        if frame.kind == "Button" and isVisible(frame) and frame.text and frame.text.label == label then
            return frame
        end
    end
end

local function historyOption(label)
    local dropdown = window.historyDropdown
    if dropdown and isVisible(dropdown) then
        for _, option in ipairs(dropdown.options) do
            if isVisible(option) and option.text.label == label then return option end
        end
    end
end

local function historyDetails()
    local details = {}
    for _, frame in ipairs(frames) do
        if frame.kind == "Frame" and isVisible(frame) and frame.player and frame.method and frame.roll and frame.time then
            details[#details + 1] = frame
        end
    end
    table.sort(details, function(a, b) return a.point[3] > b.point[3] end)
    return details
end

SlashCmdList.FOREVERLOOT("test")
window.settingsButton.scripts.OnClick()
local settings = named.ForeverLootSettings
assert(settings.shown, "custom settings button did not open settings")
do
    assert(not settings.template and settings.shellBackground.shown and #settings.borders == 4
        and settings.header.color[1] == window.header.color[1],
        "settings shell does not match the main window")
    assert(not settings.bankEdit.template and not settings.deEdit.template
        and settings.bankEdit.mouseEnabled and settings.deEdit.mouseEnabled
        and settings.bankEdit.width == settings.deEdit.width,
        "settings character fields are not themed consistently")
    settings.bankEdit.scripts.OnEditFocusGained(settings.bankEdit)
    assert(settings.bankEdit.border.color[1] == 0.72, "focused settings field is not highlighted")
    settings.bankEdit:SetText("BankAlt")
    settings.bankEdit.scripts.OnEditFocusLost(settings.bankEdit)
    settings.deEdit:SetText("DisenchanterAlt")
    settings.deEdit.scripts.OnEnterPressed(settings.deEdit)
    assert(ForeverLootDB.bankCharacter == "BankAlt" and ForeverLootDB.disenchanterCharacter == "DisenchanterAlt",
        "settings character fields did not save on focus loss or Enter")
    settings.saveButton.scripts.OnClick()
    assert(not settings.shown, "settings save did not close the window")
    window.settingsButton.scripts.OnClick()
    assert(settings.bankEdit:GetText() == "BankAlt" and settings.deEdit:GetText() == "DisenchanterAlt",
        "settings character fields did not restore saved values")
    do
        local previousPrint, errors = print, {}
        print = function(message) errors[#errors + 1] = message end
        for _, invalid in ipairs({"", "0", "-1", "1.5", "2147483648"}) do
            settings.durationEdit:SetText(invalid)
            settings.saveButton.scripts.OnClick()
            assert(settings.shown and ForeverLootDB.rollSeconds == 10
                and errors[#errors]:find("whole number", 1, true), "invalid timer was accepted or not reported")
        end
        print = previousPrint
        settings.durationEdit:SetText("30")
        settings.durationEdit.scripts.OnEnterPressed(settings.durationEdit)
        assert(ForeverLootDB.rollSeconds == 30, "timer was not saved on Enter")
    end
    settings.closeButton.scripts.OnClick()
    assert(not settings.shown, "settings close button did not close the window")
    window.settingsButton.scripts.OnClick()
    assert(settings.durationEdit:GetText() == "30", "timer duration did not persist when reopening settings")
    settings.durationEdit:SetText("10")
    settings.durationEdit.scripts.OnEnterPressed(settings.durationEdit)
    ForeverLootDB.bankCharacter, ForeverLootDB.disenchanterCharacter = "", ""
    settings.bankEdit:SetText("")
    settings.deEdit:SetText("")

    local names = {"Poor", "Common", "Uncommon", "Rare", "Epic"}
    local colors = {{0.62, 0.62, 0.62}, {1, 1, 1}, {0.12, 1, 0}, {0.25, 0.58, 1}, {0.76, 0.40, 0.96}}
    local oldThreshold, oldPrint, selected = SetLootThreshold, print
    local messages = {}
    SetLootThreshold = function(value) selected = value end
    print = function(message) messages[#messages + 1] = message end
    for i, button in ipairs(settings.thresholdButtons) do
        assert(not button.template and button.text.label == names[i] and button.background.color[4] == 1,
            "threshold button is missing its themed label or background")
        for channel = 1, 3 do
            assert(button.text.textColor[channel] == colors[i][channel]
                and math.abs(button.background.color[channel] - colors[i][channel] * 0.24) < 0.00001,
                "threshold button does not match its item quality")
        end
        if i > 1 then
            local previous = settings.thresholdButtons[i - 1]
            assert(previous.point[2] + previous.width < button.point[2], "threshold buttons overlap")
        end
        button.scripts.OnClick()
        assert(selected == i - 1, "threshold button selected the wrong quality")
    end
    SetLootThreshold = function() error("blocked") end
    settings.thresholdButtons[1].scripts.OnClick()
    assert(messages[#messages]:find("Could not set threshold", 1, true), "threshold API failure was hidden")
    SetLootThreshold = nil
    settings.thresholdButtons[1].scripts.OnClick()
    assert(messages[#messages]:find("API not available", 1, true), "missing threshold API was hidden")
    SetLootThreshold, print = oldThreshold, oldPrint
end
mouseDown = true
window.resizeGrip.scripts.OnMouseDown(window.resizeGrip, "LeftButton")
window.resizeGrip.scripts.OnUpdate()
assert(window:GetScale() == 1, "resize click moved the window")
cursorX, cursorY = 186, 8
window.resizeGrip.scripts.OnUpdate()
assert(math.abs(window:GetScale() - 1.25) < 0.00001, "window did not scale proportionally")
assert(math.abs(window:GetLeft() * window:GetScale() - 100) < 0.00001, "resize moved the left edge")
assert(math.abs(window:GetTop() * window:GetScale() - 900) < 0.00001, "resize moved the top edge")
assert(settings:GetScale() == window:GetScale(), "settings did not follow window scale")
cursorX, cursorY = 10000, -10000
window.resizeGrip.scripts.OnUpdate()
assert(window:GetScale() == 1.5, "resize exceeded maximum scale")
cursorX, cursorY = -10000, 10000
window.resizeGrip.scripts.OnUpdate()
assert(window:GetScale() == 0.65, "resize exceeded minimum scale")
cursorX, cursorY = 186, 8
window.resizeGrip.scripts.OnUpdate()
mouseDown = false
window.resizeGrip.scripts.OnMouseUp()
assert(not window.resizeGrip.scripts.OnUpdate, "resize did not stop")
assert(ForeverLootDB.windowScale == window:GetScale(), "window scale was not saved")
assert(ForeverLootDB.windowRelativePoint == "BOTTOMLEFT", "resize anchor was not saved")
window.settingsButton.scripts.OnClick()
assert(not settings.shown, "custom settings button did not close settings")
window.closeButton.scripts.OnClick()
assert(not window.shown, "close button did not hide the window")
SlashCmdList.FOREVERLOOT("")
assert(window.shown, "window did not reopen")
assert(visibleText("TEST MODE"), "test-mode warning missing")
assert(visibleText("Thunderfury"), "sample loot missing")
assert(not visibleButton("Track") and not visibleButton("Actions"), "obsolete item buttons remain")
local firstItem = lootRow("Thunderfury")
local secondItem = lootRow("Brutality Blade")
local firstActions = itemButtons(firstItem)
local secondActions = itemButtons(secondItem)
local labels = {"MS", "OS", "BANK", "DE"}
for _, item in ipairs({firstItem, secondItem, lootRow("Fiery Core")}) do
    local buttons = itemButtons(item)
    assert(#buttons == #labels, "item is missing action buttons")
    local spacing = buttons[2].point[4] - buttons[1].point[4]
    for i, button in ipairs(buttons) do
        assert(button.text.label == labels[i], "incorrect action label")
        assert(button.width == buttons[1].width, "action buttons are not equally sized")
        assert(button.point[4] == (i - 1) * spacing, "action buttons are not evenly spaced")
        for channel = 1, 3 do
            assert(button.background.color[channel] > 0, "action background is missing")
            assert(math.abs(button.background.color[channel] / button.text.textColor[channel]
                - button.background.color[1] / button.text.textColor[1]) < 0.00001,
                "action background does not match its label color")
        end
    end
    assert(buttons[#buttons].point[4] + buttons[#buttons].width == item.width,
        "action row does not fit the item width")
end
firstActions[3].scripts.OnEnter(firstActions[3])
assert(GameTooltip.label:find("Award", 1, true), "bank tooltip does not explain the award")
firstActions[3].scripts.OnLeave()
assert(#firstItem.clicks == 1 and firstItem.clicks[1] == "LeftButtonUp",
    "loot row still registers right-clicks")
firstItem.scripts.OnClick(firstItem, "LeftButton")
assert(firstItem.selection.shown and firstItem.trackingLabel.label == "SELECTED",
    "left click did not select the item")
secondItem.scripts.OnClick(secondItem, "LeftButton")
assert(secondItem.selection.shown and not firstItem.selection.shown,
    "selecting another item did not update the highlight")
firstItem.scripts.OnClick(firstItem, "LeftButton")
secondItem.scripts.OnClick(secondItem, "LeftButton")
assert(secondItem.selection.shown and not firstItem.selection.shown,
    "item row did not select its own item")
firstItem.scripts.OnClick(firstItem, "RightButton")
assert(not named.ForeverLootContextMenu and secondItem.selection.shown and not firstItem.selection.shown,
    "right click opened a menu or changed the selected item")
firstActions[1].scripts.OnClick()
assert(visibleText("ACTIVE ROLL"), "active roll panel missing")
assert(firstItem.selection.shown and firstItem.trackingLabel.label == "TRACKING",
    "starting a roll did not select and track the item")
assert(#itemButtons(firstItem) == 4 and #itemButtons(secondItem) == 4,
    "tracking state added an extra item button")
assert(rollRow("TestPlayerA"), "ranked roll missing")
assert(rollRow("TestPlayerA").background.color[1] > rollRow("TestPlayerB").background.color[1],
    "leader is not highlighted")

secondItem.scripts.OnClick(secondItem, "LeftButton")
eventFrame.scripts.OnEvent(eventFrame, "CHAT_MSG_SYSTEM", "TestPlayerZ rolls 70 (1-100)")
assert(not rollRow("TestPlayerZ"), "roll was recorded for an unselected item")
firstItem.scripts.OnClick(firstItem, "LeftButton")
eventFrame.scripts.OnEvent(eventFrame, "CHAT_MSG_SYSTEM", "TestPlayerE rolls 101 (1-100)")
assert(not rollRow("TestPlayerE"), "out-of-range roll was recorded")
eventFrame.scripts.OnEvent(eventFrame, "CHAT_MSG_SYSTEM", "TestPlayerE rolls 96 (1-100)")
assert(rollRow("TestPlayerE").score.label == "96", "selected item did not receive a new player's roll")
eventFrame.scripts.OnEvent(eventFrame, "CHAT_MSG_SYSTEM", "testplayere-Example rolls 40 (1-100)")
assert(rollRow("TestPlayerE").score.label == "96", "repeat roll replaced the first roll")
eventFrame.scripts.OnEvent(eventFrame, "CHAT_MSG_SYSTEM", "TestPlayerC rolls 70 (1-100)")
assert(rollRow("TestPlayerC").score.label == "71", "sample player's first roll was replaced")
eventFrame.scripts.OnEvent(eventFrame, "CHAT_MSG_SYSTEM", "TestPlayerB rolls 96 (1-100)")
assert(rollRow("TestPlayerB").score.label == "84", "repeat roll replaced the sample player's first roll")
assert(rollRow("TestPlayerA").background.color[1] == rollRow("TestPlayerE").background.color[1],
    "tied leaders should both be highlighted")
eventFrame.scripts.OnEvent(eventFrame, "CHAT_MSG_SYSTEM", "TestPlayerB rolls 95 (1-100)")
local removed = rollRow("TestPlayerD")
assert(removed.mouseEnabled == false and not removed.scripts.OnClick,
    "roll row still responds to clicks")
rollButton(removed, "X").scripts.OnClick()
assert(not rollRow("TestPlayerD") and #ForeverLootDB.history == 0, "remove action awarded loot")
local removedDirectly = rollRow("TestPlayerC")
local removeButton = rollButton(removedDirectly, "X")
local giveButton = rollButton(removedDirectly, "GIVE")
assert(#itemButtons(removedDirectly) == 2 and removeButton and giveButton, "roll action buttons are missing")
assert(removeButton.point[1] == "LEFT" and removeButton.point[3] == "LEFT"
    and removeButton.point[4] >= 0
    and removeButton.point[4] + removeButton.width <= removedDirectly.text.point[2],
    "remove button is not on the left of the player name")
assert(removedDirectly.text.point[2] + removedDirectly.text.width <= removedDirectly.score.point[2],
    "player name overlaps the roll score")
assert(giveButton.point[1] == "RIGHT" and giveButton.point[3] == "RIGHT"
    and removedDirectly.width + giveButton.point[4] - giveButton.width
    >= removedDirectly.score.point[2] + removedDirectly.score.width, "GIVE overlaps the score")
removeButton.scripts.OnEnter(removeButton)
assert(GameTooltip.label == "Remove roll for TestPlayerC", "remove tooltip is missing")
removeButton.scripts.OnClick()
assert(not rollRow("TestPlayerC") and rollRow("TestPlayerA") and rollRow("TestPlayerB")
    and #ForeverLootDB.history == 0, "X removed the wrong roll or awarded loot")
eventFrame.scripts.OnEvent(eventFrame, "CHAT_MSG_SYSTEM", "TestPlayerD rolls 99 (1-100)")
eventFrame.scripts.OnEvent(eventFrame, "CHAT_MSG_SYSTEM", "testplayerc-Realm rolls 99 (1-100)")
assert(rollRow("TestPlayerD") and rollRow("TestPlayerD").score.label == "99"
    and rollRow("testplayerc") and rollRow("testplayerc").score.label == "99",
    "removing an entry did not allow a new roll")
eventFrame.scripts.OnEvent(eventFrame, "CHAT_MSG_SYSTEM", "TestPlayerC rolls 10 (1-100)")
assert(rollRow("testplayerc").score.label == "99", "reroll replaced the new first roll")
local count = #frames
for i = 1, 10 do FL.Refresh() end
assert(#frames == count, "refresh allocated additional UI objects")

for _, frame in ipairs(frames) do
    assert(not (frame.kind == "Button" and isVisible(frame) and frame.icon
        and frame.icon.texture == "Interface\\Cursor\\LootAll"), "loot-bag button remains")
end
local selectedRoll = rollRow("TestPlayerB")
local rollButtons = {rollButton(selectedRoll, "GIVE"), rollButton(selectedRoll, "X")}
for _, button in ipairs(rollButtons) do
    for channel = 1, 3 do
        assert(button.background.color[channel] > 0, "roll action background is missing")
        assert(math.abs(button.background.color[channel] / button.text.textColor[channel]
            - button.background.color[1] / button.text.textColor[1]) < 0.00001,
            "roll action background does not match its label color")
    end
end
local awardButton = rollButtons[1]
awardButton.scripts.OnEnter(awardButton)
assert(GameTooltip.label == "Award item to TestPlayerB", "award tooltip missing")
awardButton.scripts.OnClick()
assert(#ForeverLootDB.history == 1 and ForeverLootDB.history[1].recipient == "TestPlayerB"
    and ForeverLootDB.history[1].roll == 84, "direct GIVE awarded the wrong player or roll")
assert(next(ForeverLootDB.plusPlayers) == nil, "simulated awards changed saved +1 records")
window.plusTab.scripts.OnClick()
assert(window.plusTab.indicator.shown and not window.lootTab.indicator.shown
    and not window.historyTab.indicator.shown, "+1 tab did not show the selected state")
assert(statusRow("TestPlayerB") and statusRow("TestPlayerB").plus.label == "+1",
    "simulated MS award did not update test-mode status")
assert(statusRow("TestPlayerA") and statusRow("TestPlayerA").plus.label == "+0",
    "test-mode participants were not listed")
rollButton(statusRow("TestPlayerB"), "+").scripts.OnClick()
assert(statusRow("TestPlayerB").plus.label == "+2" and next(ForeverLootDB.plusPlayers) == nil,
    "manual test-mode +1 changed saved counters")
window.lootTab.scripts.OnClick()
assert(window.lootTab.indicator.shown and not window.plusTab.indicator.shown,
    "returning to loot did not update the selected state")

local originalHistory = ForeverLootDB.history
ForeverLootDB.history = {}
secondActions[2].scripts.OnClick()
assert(secondItem.selection.shown and secondItem.trackingLabel.label == "TRACKING"
    and visibleText("OFF SPEC"), "OS button did not start a roll for its item")
eventFrame.scripts.OnEvent(eventFrame, "CHAT_MSG_SYSTEM", "TestPlayerE rolls 55 (1-100)")
assert(rollRow("TestPlayerE") and rollRow("TestPlayerE").score.label == "55",
    "character's first roll was not accepted for a different item")
secondActions[3].scripts.OnClick()
assert(#ForeverLootDB.history == 0, "BANK awarded without a configured character")
ForeverLootDB.bankCharacter = "TestBank"
secondActions[3].scripts.OnClick()
assert(#ForeverLootDB.history == 1 and ForeverLootDB.history[1].recipient == "TestBank"
    and ForeverLootDB.history[1].method == "Bank"
    and ForeverLootDB.history[1].item:find("Brutality Blade", 1, true), "BANK action used the wrong item")
ForeverLootDB.disenchanterCharacter = "TestDisenchanter"
firstActions[4].scripts.OnClick()
assert(#ForeverLootDB.history == 2 and ForeverLootDB.history[1].recipient == "TestDisenchanter"
    and ForeverLootDB.history[1].method == "Disenchant"
    and ForeverLootDB.history[1].item:find("Thunderfury", 1, true), "DE action used the wrong item")
ForeverLootDB.bankCharacter, ForeverLootDB.disenchanterCharacter = "", ""
ForeverLootDB.history = originalHistory
FL.Refresh()
named.ForeverLootFrame.historyTab.scripts.OnClick()
assert(window.historyTab.indicator.shown and not window.lootTab.indicator.shown
    and not window.plusTab.indicator.shown
    and window.historyTab.background.color[1] > window.lootTab.background.color[1],
    "history tab did not show the selected state")
assert(historyPlayerRow("TestPlayerB") and not lootRow("Thunderfury"), "history player did not start collapsed")
historyPlayerRow("TestPlayerB").scripts.OnClick(historyPlayerRow("TestPlayerB"), "LeftButton")
assert(lootRow("Thunderfury") and #historyDetails() == 0, "history player did not reveal their item")
lootRow("Thunderfury").scripts.OnClick(lootRow("Thunderfury"), "LeftButton")
assert(visibleText("TestPlayerB") and visibleText("84"), "history item did not reveal its award")

local historyBeforeViewTest = ForeverLootDB.history
local historyLink = "|cffa335ee|Hitem:19019:0:0:0|h[History Sword]|h|r"
local historyLinkVariant = "|cffa335ee|Hitem:19019:1:0:0|h[History Sword]|h|r"
local otherLink = "|cff0070dd|Hitem:18832:0:0:0|h[History Blade]|h|r"
ForeverLootDB.history = {
    {item = historyLink, recipient = "Alice", method = "MS", roll = 77, time = "first"},
    {item = historyLinkVariant, recipient = "Bob", method = "OS", roll = 12, time = "second"},
    {item = otherLink, recipient = "Alice", method = "Bank", time = "third"},
    {item = historyLink, recipient = "alice", method = "Disenchant", time = "fourth"},
    {item = otherLink, recipient = "Alice-Realm", method = "MS", roll = 22, time = "fifth"},
}
FL.Refresh()
assert(historyPlayerRow("Alice") and historyPlayerRow("Bob") and historyPlayerRow("Alice-Realm")
    and historyPlayerRow("Alice").count.label == "3 AWARDS"
    and not lootRow("History Sword") and not lootRow("History Blade") and #historyDetails() == 0,
    "history did not group players or reset the previous selection")
historyPlayerRow("Alice").scripts.OnClick(historyPlayerRow("Alice"), "RightButton")
assert(not lootRow("History Sword"), "right-click expanded a history player")
historyPlayerRow("Alice").scripts.OnClick(historyPlayerRow("Alice"), "LeftButton")
assert(lootRow("History Sword") and lootRow("History Blade")
    and lootRow("History Sword").trackingLabel.label == "2 AWARDS" and #historyDetails() == 0,
    "expanding a player did not show only their grouped items")
assert(lootRow("History Sword").point[2] > historyPlayerRow("Alice").point[2]
    and lootRow("History Sword").point[2] + lootRow("History Sword").width <= historyPlayerRow("Alice").width,
    "history items are not indented within the player row")
lootRow("History Sword").scripts.OnClick(lootRow("History Sword"), "LeftButton")
local details = historyDetails()
assert(#details == 2 and details[1].player.label == "Alice" and details[1].method.label == "MS"
    and details[1].roll.label == "Roll: 77" and details[1].time.label == "first"
    and details[2].player.label == "alice" and details[2].method.label == "Disenchant"
    and details[2].roll.label == "No roll",
    "expanded item did not show the player's award data in history order")
assert(details[1].point[2] > lootRow("History Sword").point[2]
    and details[1].point[2] + details[1].width <= lootRow("History Sword").point[2] + lootRow("History Sword").width,
    "history award details are not indented within the item row")
assert(historyPlayerRow("Alice").selection.shown and lootRow("History Sword").selection.shown
    and historyPlayerRow("Alice").disclosure.label == "v" and historyPlayerRow("Bob").disclosure.label == ">"
    and not historyPlayerRow("Bob").selection.shown and not lootRow("History Blade").selection.shown,
    "history player and item selections were not highlighted")
lootRow("History Sword").scripts.OnClick(lootRow("History Sword"), "LeftButton")
assert(#historyDetails() == 0 and not lootRow("History Sword").selection.shown,
    "clicking an expanded history item did not collapse it")
lootRow("History Blade").scripts.OnClick(lootRow("History Blade"), "LeftButton")
assert(#historyDetails() == 1 and historyDetails()[1].time.label == "third",
    "history selection opened the wrong item")
historyPlayerRow("Bob").scripts.OnClick(historyPlayerRow("Bob"), "LeftButton")
assert(not historyPlayerRow("Alice").selection.shown and historyPlayerRow("Bob").selection.shown
    and lootRow("History Sword") and not lootRow("History Blade") and #historyDetails() == 0,
    "selecting another player did not replace the expanded entries")
lootRow("History Sword").scripts.OnClick(lootRow("History Sword"), "LeftButton")
details = historyDetails()
assert(#details == 1 and details[1].player.label == "Bob" and details[1].item.label == historyLinkVariant,
    "player expansion exposed another recipient's award")
function GameTooltip:SetHyperlink(link) self.link = link end
details[1].scripts.OnEnter(details[1])
assert(GameTooltip.link == historyLinkVariant, "history award tooltip did not show the specific item variant")
details[1].scripts.OnLeave()
historyPlayerRow("Bob").scripts.OnClick(historyPlayerRow("Bob"), "LeftButton")
assert(not lootRow("History Sword") and #historyDetails() == 0,
    "collapsing a player did not hide their items and details")

actionButton("ALL PLAYERS").scripts.OnClick()
assert(historyOption("Alice") and historyOption("Bob") and historyOption("Alice-Realm")
    and historyOption("ALL PLAYERS"), "history dropdown did not list recipients")
assert(not historyOption("alice"), "history dropdown duplicated a case-insensitive recipient")
historyOption("Bob").scripts.OnClick()
assert(window.scroll.scrollOffset == 0 and actionButton("Bob") and historyPlayerRow("Bob")
    and not historyPlayerRow("Alice") and lootRow("History Sword")
    and not lootRow("History Blade") and #historyDetails() == 0, "player filter did not restrict items")
lootRow("History Sword").scripts.OnClick(lootRow("History Sword"), "LeftButton")
details = historyDetails()
assert(#details == 1 and details[1].player.label == "Bob" and details[1].method.label == "OS"
    and details[1].roll.label == "Roll: 12" and details[1].time.label == "second",
    "player filter exposed another recipient's award")
actionButton("Bob").scripts.OnClick()
historyOption("Alice").scripts.OnClick()
assert(lootRow("History Sword") and lootRow("History Blade") and #historyDetails() == 0,
    "changing player did not reset the expanded item")
lootRow("History Sword").scripts.OnClick(lootRow("History Sword"), "LeftButton")
assert(#historyDetails() == 2 and historyDetails()[2].player.label == "alice",
    "player filter did not include case variants")
actionButton("Alice").scripts.OnClick()
historyOption("Alice-Realm").scripts.OnClick()
assert(not lootRow("History Sword") and lootRow("History Blade"),
    "player filter merged distinct realm-qualified recipients")
actionButton("Alice-Realm").scripts.OnClick()
historyOption("ALL PLAYERS").scripts.OnClick()
assert(historyPlayerRow("Alice") and historyPlayerRow("Bob") and not lootRow("History Sword"),
    "all-players filter did not restore collapsed player entries")

for i = 1, 20 do
    ForeverLootDB.history[#ForeverLootDB.history + 1] = {
        item = historyLink, recipient = string.format("Member%02d", i), method = "MS", roll = i, time = "more"
    }
end
FL.Refresh()
actionButton("ALL PLAYERS").scripts.OnClick()
local dropdown = window.historyDropdown
assert(dropdown.search:HasFocus() and dropdown.placeholder.shown,
    "opening the dropdown did not focus the empty search")
assert(dropdown:GetHeight() == 174 and dropdown.scroll:GetHeight() == 130
    and dropdown.content:GetHeight() > dropdown.scroll:GetHeight(),
    "the player list is not bounded and scrollable")
dropdown.scroll.scripts.OnMouseWheel(dropdown.scroll, -1)
assert(dropdown.scroll:GetVerticalScroll() > 0, "mouse wheel did not scroll the dropdown")
dropdown.search:SetText("mEmBeR1")
assert(dropdown.scroll:GetVerticalScroll() == 0 and historyOption("Member10") and historyOption("Member19")
    and not historyOption("Member01") and not historyOption("Alice") and not dropdown.placeholder.shown,
    "player search did not filter case-insensitively or reset the scroll position")
dropdown.search:SetText("%")
assert(dropdown.empty.shown and historyOption("ALL PLAYERS") and not historyOption("Member10"),
    "literal no-match search did not show the empty state")
dropdown.search:SetText("alice-r")
FL.Refresh()
assert(dropdown.search:HasFocus() and dropdown.search:GetText() == "alice-r"
    and historyOption("Alice-Realm") and not historyOption("Alice"),
    "refresh interrupted the active search or changed its results")
historyOption("Alice-Realm").scripts.OnClick()
assert(actionButton("Alice-Realm") and not lootRow("History Sword") and lootRow("History Blade"),
    "selecting a search result did not apply the player filter")
actionButton("Alice-Realm").scripts.OnClick()
assert(dropdown.search:GetText() == "" and dropdown.placeholder.shown and historyOption("Member20"),
    "reopening the dropdown did not reset the search")
for i = 1, 20 do dropdown.scroll.scripts.OnMouseWheel(dropdown.scroll, -1) end
assert(dropdown.scroll:GetVerticalScroll() == dropdown.content:GetHeight() - dropdown.scroll:GetHeight(),
    "dropdown scrolling did not reach or clamp at the last player")
historyOption("Member20").scripts.OnClick()
assert(actionButton("Member20") and lootRow("History Sword") and not lootRow("History Blade"),
    "selecting a player from the end of the list failed")
actionButton("Member20").scripts.OnClick()
historyOption("ALL PLAYERS").scripts.OnClick()
local historyFrameCount = #frames
for i = 1, 5 do FL.Refresh() end
assert(#frames == historyFrameCount, "history refresh allocated additional UI objects")
actionButton("CLEAR").scripts.OnClick()
assert(#ForeverLootDB.history == 0 and visibleText("No loot history yet.")
    and actionButton("ALL PLAYERS"), "clearing history did not reset the view")
ForeverLootDB.history = historyBeforeViewTest
window.lootTab.scripts.OnClick()
SlashCmdList.FOREVERLOOT("history")
assert(historyPlayerRow("TestPlayerB") and visibleText("LOOT HISTORY"), "/fl history did not open the history tab")
local skin = {Shell = function(frame, opts)
        assert(opts.noBorder and opts.noTopBar, "skin added overlapping window trim")
        frame.header:SetAlpha(0)
        frame.accent:SetAlpha(0)
        for _, border in ipairs(frame.borders) do border:SetAlpha(0) end
    end,
    Panel = function() end,
    Button = function(button)
        assert(not button.foreverLootHeaderButton, "optional skin replaced a custom header button")
    end, CloseButton = function() end,
    EditBox = function() end, ScrollBar = function() end}
applySkin(skin)
assert(not named.ForeverLootFrame.shellBackground.shown, "custom shell obscures optional skin")
assert(window.header.alpha == 1 and window.accent.alpha == 1, "skin hid the custom header")
for _, border in ipairs(window.borders) do
    assert(border.alpha == 1, "skin hid the custom border")
end
assert(not window.closeButton.text.shown, "custom and skinned close glyphs overlap")
assert(window.historyTab.indicator.shown and window.settingsButton.indicator.shown,
    "optional skin hid custom header states")
assert(not settings.shellBackground.shown and settings.header.alpha == 1 and settings.accent.alpha == 1
    and not settings.closeButton.text.shown and settings.thresholdButtons[3].text.textColor[2] == 1,
    "optional skin obscured the custom settings window")

SlashCmdList.FOREVERLOOT("live")
assert(#ForeverLootDB.history == 1, "leaving test mode lost history")
function GetNumLootItems() return 1 end
function GetLootSlotInfo() return "test-icon", "Live Item" end
local liveItemLink = "|cffa335ee|Hitem:19019:0:0:0|h[Live Item]|h|r"
function GetLootSlotLink() return liveItemLink end
function UnitExists(unit) return unit == "target" end
function UnitGUID() return "live-corpse" end
function UnitName() return "Live Boss" end
local liveAwards = 0
function GetMasterLootCandidate(slot, index)
    if slot == 1 and index == 1 then return "LivePlayer" end
end
function GiveMasterLoot() liveAwards = liveAwards + 1 end
SlashCmdList.FOREVERLOOT("test")
named.ForeverLootFrame.lootTab.scripts.OnClick()
local sampleItem = lootRow("Thunderfury")
function IsShiftKeyDown() return true end
local oldPrint, messages = print, {}
print = function(message) messages[#messages + 1] = message end
sampleItem.scripts.OnClick(sampleItem, "LeftButton")
assert(not sampleItem.selection.shown and messages[#messages]:find("No item link", 1, true),
    "shift-click treated a sample item as a real link")
print = oldPrint
SlashCmdList.FOREVERLOOT("live")
named.ForeverLootFrame.lootTab.scripts.OnClick()
local liveItem = lootRow("Live Item")
local shiftDown, chatOpen, insertedLink = true, true, nil
function IsShiftKeyDown() return shiftDown end
function ChatEdit_InsertLink(link)
    if not chatOpen then return false end
    insertedLink = link
    return true
end
liveItem.scripts.OnClick(liveItem, "LeftButton")
assert(insertedLink == liveItemLink and not liveItem.selection.shown,
    "shift-click did not link the item without selecting it")
liveItem.scripts.OnClick(liveItem, "RightButton")
assert(not named.ForeverLootContextMenu and not liveItem.selection.shown,
    "shift-right-click opened a menu or selected the item")
messages = {}
print = function(message) messages[#messages + 1] = message end
insertedLink, chatOpen = nil, false
liveItem.scripts.OnClick(liveItem, "LeftButton")
assert(not insertedLink and not liveItem.selection.shown and messages[#messages]:find("Open a chat input", 1, true),
    "shift-click without open chat did not report the problem")
liveItemLink = nil
liveItem.scripts.OnClick(liveItem, "LeftButton")
assert(not liveItem.selection.shown and messages[#messages]:find("No item link", 1, true),
    "shift-click with no item link did not report the problem")
liveItemLink = "|cffa335ee|Hitem:19019:0:0:0|h[Live Item]|h|r"
local insertLink = ChatEdit_InsertLink
ChatEdit_InsertLink = nil
liveItem.scripts.OnClick(liveItem, "LeftButton")
assert(not liveItem.selection.shown and messages[#messages]:find("Chat linking is unavailable", 1, true),
    "shift-click with no chat API did not report the problem")
ChatEdit_InsertLink, print, shiftDown = insertLink, oldPrint, false
FL.StartRoll(1, "MS")
assert(visibleText("Waiting for rolls"), "empty roll state missing")
eventFrame.scripts.OnEvent(eventFrame, "CHAT_MSG_SYSTEM", "LivePlayer rolls 80 (1-100)")
assert(rollRow("LivePlayer"), "live roll was not tracked after leaving test mode")
local liveRow = rollRow("LivePlayer")
local resetLabel = visibleText("RESET")
assert(resetLabel and resetLabel.label == "RESET", "reset button is missing")
local resetButton = resetLabel.parent
local removeColor = rollButton(liveRow, "X").text.textColor
for channel = 1, 3 do
    assert(resetLabel.textColor[channel] == removeColor[channel]
        and resetButton.background.color[channel] > 0, "reset button is not styled like a destructive action")
end
resetButton.scripts.OnEnter(resetButton)
assert(GameTooltip.label == "End this roll and clear its entries", "reset tooltip is missing")
resetButton.scripts.OnClick()
assert(not visibleText("ACTIVE ROLL") and not rollRow("LivePlayer")
    and liveItem.selection.shown and liveItem.trackingLabel.label == "SELECTED",
    "reset did not end the roll and keep the item selected")
eventFrame.scripts.OnEvent(eventFrame, "CHAT_MSG_SYSTEM", "LivePlayer rolls 80 (1-100)")
assert(not rollRow("LivePlayer"), "reset roll continued tracking new entries")
FL.StartRoll(1, "MS")
eventFrame.scripts.OnEvent(eventFrame, "CHAT_MSG_SYSTEM", "LivePlayer rolls 65 (1-100)")
liveRow = rollRow("LivePlayer")
assert(liveRow and liveRow.score.label == "65", "a new first roll was not accepted after reset")
local staleDirectAward = rollButton(liveRow, "GIVE").scripts.OnClick
local staleDirectRemove = rollButton(liveRow, "X").scripts.OnClick
FL.StartRoll(1, "OS")
staleDirectAward()
assert(#ForeverLootDB.history == 1 and liveAwards == 0, "stale roll button awarded loot")
eventFrame.scripts.OnEvent(eventFrame, "CHAT_MSG_SYSTEM", "LivePlayer rolls 92 (1-100)")
staleDirectRemove()
assert(rollRow("LivePlayer") and rollRow("LivePlayer").score.label == "92",
    "new roll was not accepted or a stale action removed it")
eventFrame.scripts.OnEvent(eventFrame, "LOOT_SLOT_CLEARED")
eventFrame.scripts.OnEvent(eventFrame, "LOOT_SLOT_CLEARED", 1)
assert(not lootRow("Live Item").selection.shown, "cleared loot remained selected")
eventFrame.scripts.OnEvent(eventFrame, "LOOT_CLOSED")
C_PartyInfo = {GetLootMethod = function() return "master", 0 end}
eventFrame.scripts.OnEvent(eventFrame, "LOOT_OPENED")
assert(not lootRow("Live Item").selection.shown, "selection leaked to a new loot window")

local candidateName = "LivePlayer"
function GetMasterLootCandidate(slot, index)
    if slot == 1 and index == 1 then return candidateName end
end
local function roll(name, value)
    eventFrame.scripts.OnEvent(eventFrame, "CHAT_MSG_SYSTEM", name .. " rolls " .. value .. " (1-100)")
end
local function startAndGive(name, value, kind)
    FL.StartRoll(1, kind)
    roll(name, value)
    candidateName = name
    rollButton(rollRow(name), "GIVE").scripts.OnClick()
end
startAndGive("LivePlayer", 100, "MS")
assert(ForeverLootDB.plusPlayers.liveplayer.count == 0, "MS award counted before confirmation")
eventFrame.scripts.OnEvent(eventFrame, "LOOT_SLOT_CLEARED", 2)
assert(ForeverLootDB.plusPlayers.liveplayer.count == 0, "unrelated loot slot confirmed an award")
eventFrame.scripts.OnEvent(eventFrame, "LOOT_SLOT_CLEARED", 1)
eventFrame.scripts.OnEvent(eventFrame, "LOOT_SLOT_CLEARED", 1)
assert(ForeverLootDB.plusPlayers.liveplayer.count == 1, "MS award was not counted exactly once")
startAndGive("LivePlayer", 90, "MS")
eventFrame.scripts.OnEvent(eventFrame, "LOOT_SLOT_CLEARED", 1)
startAndGive("Challenger", 70, "MS")
eventFrame.scripts.OnEvent(eventFrame, "LOOT_SLOT_CLEARED", 1)
assert(ForeverLootDB.plusPlayers.liveplayer.count == 2 and ForeverLootDB.plusPlayers.challenger.count == 1,
    "multiple MS awards did not accumulate separately")

FL.StartRoll(1, "MS")
roll("LivePlayer", 100)
roll("Fresh", 1)
assert(rollRow("Fresh").text.label:find("^1%.") and rollRow("LivePlayer").text.label:find("^2%."),
    "MS rolls did not prioritize the lower +1")

startAndGive("PendingPlayer", 40, "MS")
startAndGive("SecondPlayer", 50, "MS")
assert(ForeverLootDB.plusPlayers.secondplayer.count == 0, "a second award replaced a pending award")
eventFrame.scripts.OnEvent(eventFrame, "LOOT_SLOT_CLEARED", 1)
assert(ForeverLootDB.plusPlayers.pendingplayer.count == 1 and ForeverLootDB.plusPlayers.secondplayer.count == 0,
    "pending award was credited to the wrong player")
startAndGive("TimeoutPlayer", 50, "MS")
clock = 11
eventFrame.scripts.OnUpdate(eventFrame)
eventFrame.scripts.OnEvent(eventFrame, "LOOT_SLOT_CLEARED", 1)
assert(ForeverLootDB.plusPlayers.timeoutplayer.count == 0, "timed-out award added +1")

local giveMasterLoot = GiveMasterLoot
GiveMasterLoot = function() error("blocked") end
startAndGive("ErrorPlayer", 50, "MS")
eventFrame.scripts.OnEvent(eventFrame, "LOOT_SLOT_CLEARED", 1)
assert(ForeverLootDB.plusPlayers.errorplayer.count == 0, "failed award added +1")
GiveMasterLoot = giveMasterLoot
startAndGive("Unconfirmed", 50, "MS")
eventFrame.scripts.OnEvent(eventFrame, "LOOT_CLOSED")
eventFrame.scripts.OnEvent(eventFrame, "LOOT_SLOT_CLEARED", 1)
assert(ForeverLootDB.plusPlayers.unconfirmed.count == 0, "unconfirmed award added +1")
eventFrame.scripts.OnEvent(eventFrame, "LOOT_OPENED")
GiveMasterLoot = function()
    liveAwards = liveAwards + 1
    eventFrame.scripts.OnEvent(eventFrame, "LOOT_SLOT_CLEARED", 1)
end
startAndGive("SyncPlayer", 40, "MS")
eventFrame.scripts.OnEvent(eventFrame, "LOOT_SLOT_CLEARED", 1)
assert(ForeverLootDB.plusPlayers.syncplayer.count == 1, "synchronous slot clear was missed or counted twice")
GiveMasterLoot = giveMasterLoot

FL.StartRoll(1, "OS")
roll("LivePlayer", 100)
roll("Challenger", 1)
roll("Fresh", 100)
roll("Equal", 1)
assert(rollRow("Fresh").text.label:find("^1%.") and rollRow("LivePlayer").text.label:find("^2%.")
    and rollRow("Challenger").text.label:find("^3%.") and rollRow("Equal").text.label:find("^4%."),
    "OS rolls were not ranked by roll value")
assert(rollRow("LivePlayer").plus.label == "+2" and rollRow("Challenger").plus.label == "+1"
    and rollRow("Fresh").plus.label == "+0", "roll rows do not show player +1 counts")
assert(rollRow("LivePlayer").background.color[1] == rollRow("Fresh").background.color[1]
    and rollRow("Fresh").background.color[1] > rollRow("Challenger").background.color[1],
    "OS leader highlighting used +1 instead of the roll value")
window.plusTab.scripts.OnClick()
assert(statusRow("Challenger") and statusRow("Challenger").plus.label == "+1",
    "saved player status was not displayed")
local challengerRow = statusRow("Challenger")
local statusButtons = itemButtons(challengerRow)
assert(#statusButtons == 3 and statusButtons[1].text.label == "+" and statusButtons[2].text.label == "-"
    and statusButtons[3].text.label == "RESET", "status controls are missing or out of order")
assert(challengerRow.plus.point[2] == challengerRow.countBox and challengerRow.countBox.color[4] > 0,
    "status count is not displayed in its own box")
assert(challengerRow.text.point[2] + challengerRow.text.width <= challengerRow.countBox.point[2]
    and challengerRow.countBox.point[2] + challengerRow.countBox.width <= statusButtons[1].point[4],
    "status name, count, and controls overlap")
for i, button in ipairs(statusButtons) do
    assert(button:GetEffectiveScale() == window:GetEffectiveScale(), "status controls did not follow window scale")
    assert(button.background.color[4] > 0, "status action background is missing")
    for channel = 1, 3 do
        assert(math.abs(button.background.color[channel] / button.text.textColor[channel]
            - button.background.color[1] / button.text.textColor[1]) < 0.00001,
            "status action background does not match its label color")
    end
    if i < #statusButtons then
        assert(button.point[4] + button.width < statusButtons[i + 1].point[4],
            "status controls overlap")
    else
        assert(button.point[4] + button.width <= challengerRow.width, "status controls exceed the row")
    end
end
assert(statusButtons[1].text.textColor[2] > statusButtons[1].text.textColor[1]
    and statusButtons[2].text.textColor[1] > statusButtons[2].text.textColor[2]
    and statusButtons[3].text.textColor[1] > statusButtons[3].text.textColor[2],
    "status action colors are incorrect")
assert(statusButtons[2].point[4] - statusButtons[1].point[4] - statusButtons[1].width
    == statusButtons[3].point[4] - statusButtons[2].point[4] - statusButtons[2].width,
    "status controls are not evenly spaced")
local statusFrameCount = #frames
for i = 1, 5 do FL.Refresh() end
assert(#frames == statusFrameCount, "status refresh allocated additional UI objects")
statusButtons[1].scripts.OnClick()
assert(ForeverLootDB.plusPlayers.challenger.count == 2 and statusRow("Challenger").plus.label == "+2"
    and ForeverLootDB.plusPlayers.liveplayer.count == 2, "manual +1 changed the wrong status")
rollButton(statusRow("Challenger"), "+").scripts.OnClick()
assert(ForeverLootDB.plusPlayers.challenger.count == 3, "repeated increment did not add one")
rollButton(statusRow("Challenger"), "-").scripts.OnClick()
assert(ForeverLootDB.plusPlayers.challenger.count == 2, "decrement did not subtract one")
window.lootTab.scripts.OnClick()
assert(rollRow("Challenger").text.label:find("^3%.") and rollRow("Challenger").plus.label == "+2"
    and rollRow("LivePlayer").text.label:find("^2%."), "manual +1 changed OS priority")
window.plusTab.scripts.OnClick()
rollButton(statusRow("Challenger"), "RESET").scripts.OnClick()
assert(ForeverLootDB.plusPlayers.challenger.count == 0
    and ForeverLootDB.plusPlayers.liveplayer.count == 2, "player reset changed the wrong status")
rollButton(statusRow("Challenger"), "-").scripts.OnClick()
assert(ForeverLootDB.plusPlayers.challenger.count == 0 and statusRow("Challenger").plus.label == "+0",
    "decrement dropped below zero")
window.lootTab.scripts.OnClick()
assert(rollRow("Challenger").text.label:find("^3%.") and rollRow("Challenger").plus.label == "+0",
    "reset changed OS priority or did not update its displayed count")
candidateName = "Challenger"
rollButton(rollRow("Challenger"), "GIVE").scripts.OnClick()
eventFrame.scripts.OnEvent(eventFrame, "LOOT_SLOT_CLEARED", 1)
assert(ForeverLootDB.plusPlayers.challenger.count == 0, "OS award added +1")

FL.StartRoll(1, "MS")
roll("Challenger", 100)
roll("Fresh", 1)
assert(rollRow("Challenger").text.label:find("^1%."), "MS roll order was incorrect before manual +1")
window.plusTab.scripts.OnClick()
rollButton(statusRow("Challenger"), "+").scripts.OnClick()
window.lootTab.scripts.OnClick()
assert(rollRow("Fresh").text.label:find("^1%.") and rollRow("Challenger").text.label:find("^2%."),
    "manual +1 did not update MS roll priority")
window.plusTab.scripts.OnClick()
rollButton(statusRow("Challenger"), "-").scripts.OnClick()
window.lootTab.scripts.OnClick()
assert(rollRow("Challenger").text.label:find("^1%."), "decrement did not update MS roll priority")

ForeverLootDB.bankCharacter = "LivePlayer"
candidateName = "LivePlayer"
itemButtons(lootRow("Live Item"))[3].scripts.OnClick()
ForeverLootDB.disenchanterCharacter = "LivePlayer"
itemButtons(lootRow("Live Item"))[4].scripts.OnClick()
eventFrame.scripts.OnEvent(eventFrame, "LOOT_SLOT_CLEARED", 1)
assert(ForeverLootDB.plusPlayers.liveplayer.count == 2, "BANK or DE award added +1")
ForeverLootDB.bankCharacter, ForeverLootDB.disenchanterCharacter = "", ""
window.plusTab.scripts.OnClick()
rollButton(statusRow("Fresh"), "+").scripts.OnClick()
assert(statusRow("Fresh").plus.label == "+1", "manual +1 was not shown")
actionButton("CLEAR ALL").scripts.OnClick()
assert(actionButton("CONFIRM") and statusRow("LivePlayer") and ForeverLootDB.plusPlayers.liveplayer.count == 2,
    "clear all did not request confirmation")
actionButton("CANCEL").scripts.OnClick()
assert(actionButton("CLEAR ALL") and ForeverLootDB.plusPlayers.liveplayer.count == 2,
    "canceling clear all removed player records")

do
    local oldRaid, oldGroup, oldLeader, oldAssistant = IsInRaid, IsInGroup, UnitIsGroupLeader, UnitIsGroupAssistant
    local oldChat, oldChatInfo, oldPrint = SendChatMessage, C_ChatInfo, print
    local chat, errors = {}, {}
    local leader = true
    IsInRaid = function() return true end
    IsInGroup = function() return true end
    UnitIsGroupLeader = function() return leader end
    UnitIsGroupAssistant = function() return false end
    SendChatMessage = function(message, channel) chat[#chat + 1] = {message = message, channel = channel} end
    C_ChatInfo = nil
    ForeverLootDB.rollSeconds = 4
    window.lootTab.scripts.OnClick()
    local function start(kind, at)
        clock = at
        FL.StartRoll(1, kind)
    end
    local function lastChat() return chat[#chat] end
    local awardsBefore = liveAwards
    start("MS", 100)
    assert(lastChat().channel == "RAID_WARNING" and visibleText("ACTIVE ROLL - 4s"),
        "short countdown did not start correctly")
    roll("LivePlayer", 100)
    roll("Fresh", 1)
    ForeverLootDB.rollSeconds = 2
    local sent = #chat
    clock = 100.5
    eventFrame.scripts.OnUpdate(eventFrame)
    assert(#chat == sent, "countdown repeated within the same second")
    for remaining = 3, 1, -1 do
        clock = 104 - remaining
        eventFrame.scripts.OnUpdate(eventFrame)
        assert(#chat == sent, "short countdown sent a non-five-second mark")
    end
    ForeverLootDB.rollSeconds = 4
    clock = 104
    roll("LatePlayer", 100)
    assert(lastChat().channel == "RAID_WARNING" and lastChat().message:find("Live Item", 1, true)
        and lastChat().message:find("Fresh wins with a roll of 1", 1, true)
        and not rollRow("LatePlayer") and visibleText("ROLL COMPLETE") and liveAwards == awardsBefore,
        "MS timer did not announce the correct winner, reject late rolls, or avoid awarding automatically")
    ForeverLootDB.plusPlayers.fresh.count = 999
    FL.Refresh()
    assert(rollRow("Fresh").text.label:find("^1%.") and rollRow("Fresh").plus.label == "+1",
        "completed MS priority changed after the winner was announced")
    ForeverLootDB.plusPlayers.fresh.count = 1
    sent = #chat
    eventFrame.scripts.OnUpdate(eventFrame)
    roll("LatePlayer", 99)
    assert(#chat == sent and not rollRow("LatePlayer"), "completed roll announced twice or accepted a late roll")

    ForeverLootDB.rollSeconds = 12
    start("OS", 110)
    sent = #chat
    clock = 111
    eventFrame.scripts.OnUpdate(eventFrame)
    assert(#chat == sent, "non-multiple duration announced before a five-second mark")
    clock = 112
    eventFrame.scripts.OnUpdate(eventFrame)
    assert(#chat == sent + 1 and lastChat().channel == "RAID" and lastChat().message == "10",
        "countdown did not send a concise 10-second mark")
    clock = 117
    eventFrame.scripts.OnUpdate(eventFrame)
    assert(#chat == sent + 2 and lastChat().channel == "RAID" and lastChat().message == "5",
        "countdown did not send a concise 5-second mark")
    clock = 122
    eventFrame.scripts.OnUpdate(eventFrame)
    assert(#chat == sent + 3 and lastChat().channel == "RAID_WARNING"
        and lastChat().message:find("no rolls were received", 1, true),
        "five-second countdown changed the final warning")
    ForeverLootDB.rollSeconds = 10
    start("OS", 130)
    assert(lastChat().channel == "RAID" and lastChat().message == "10",
        "countdown did not announce an initial five-second mark")
    sent = #chat
    for remaining = 9, 1, -1 do
        clock = 140 - remaining
        eventFrame.scripts.OnUpdate(eventFrame)
        if remaining == 5 then
            assert(#chat == sent + 1 and lastChat().message == "5" and lastChat().channel == "RAID",
                "countdown missed its five-second mark")
        elseif remaining > 5 then
            assert(#chat == sent, "countdown sent a non-five-second mark")
        else
            assert(#chat == sent + 1, "countdown sent a non-five-second mark")
        end
    end
    clock = 140
    eventFrame.scripts.OnUpdate(eventFrame)
    assert(#chat == sent + 2 and lastChat().channel == "RAID_WARNING",
        "countdown did not finish with a raid warning")
    ForeverLootDB.rollSeconds = 4

    start("OS", 200)
    roll("LivePlayer", 100)
    roll("Fresh", 1)
    clock = 204
    eventFrame.scripts.OnUpdate(eventFrame)
    assert(lastChat().channel == "RAID_WARNING"
        and lastChat().message:find("LivePlayer wins with a roll of 100", 1, true),
        "OS winner incorrectly used +1 priority")
    start("OS", 300)
    roll("LivePlayer", 77)
    roll("Fresh", 77)
    clock = 304
    eventFrame.scripts.OnUpdate(eventFrame)
    assert(lastChat().message:find("Fresh", 1, true) and lastChat().message:find("LivePlayer", 1, true)
        and lastChat().message:find("tied with a roll of 77", 1, true)
        and lastChat().message:find("reroll", 1, true), "tied rolls announced an arbitrary winner")
    start("MS", 400)
    clock = 404
    eventFrame.scripts.OnUpdate(eventFrame)
    assert(lastChat().channel == "RAID_WARNING" and lastChat().message:find("no rolls were received", 1, true),
        "empty roll did not report that there was no winner")

    start("MS", 500)
    actionButton("RESET").scripts.OnClick()
    sent = #chat
    clock = 505
    eventFrame.scripts.OnUpdate(eventFrame)
    assert(#chat == sent, "reset roll continued announcing")
    start("MS", 600)
    start("OS", 601)
    sent = #chat
    clock = 604
    eventFrame.scripts.OnUpdate(eventFrame)
    assert(#chat == sent, "restarting a roll did not cancel the old timer")
    eventFrame.scripts.OnEvent(eventFrame, "LOOT_SLOT_CLEARED", 1)
    sent = #chat
    clock = 606
    eventFrame.scripts.OnUpdate(eventFrame)
    assert(#chat == sent, "cleared loot continued announcing a roll")
    ForeverLootDB.rollSeconds = 10
    start("OS", 700)
    clock = 706.2
    sent = #chat
    eventFrame.scripts.OnUpdate(eventFrame)
    assert(#chat == sent,
        "delayed frame replayed expired countdown ticks")
    clock = 710
    eventFrame.scripts.OnUpdate(eventFrame)
    assert(lastChat().channel == "RAID_WARNING", "delayed countdown did not finish")
    ForeverLootDB.rollSeconds = 4
    start("MS", 750)
    eventFrame.scripts.OnEvent(eventFrame, "LOOT_CLOSED")
    sent = #chat
    clock = 755
    eventFrame.scripts.OnUpdate(eventFrame)
    eventFrame.scripts.OnEvent(eventFrame, "LOOT_OPENED")
    eventFrame.scripts.OnUpdate(eventFrame)
    assert(#chat == sent and not visibleText("ACTIVE ROLL"), "closing and reopening loot revived an old timer")

    leader = false
    print = function(message) errors[#errors + 1] = message end
    start("OS", 800)
    roll("LivePlayer", 33)
    clock = 804
    eventFrame.scripts.OnUpdate(eventFrame)
    assert(lastChat().channel == "RAID" and lastChat().message:find("LivePlayer wins", 1, true)
        and errors[#errors]:find("Raid warning requires", 1, true),
        "missing raid-warning permission did not report and use raid chat")
    leader = true
    IsInRaid = function() return false end
    ForeverLootDB.rollSeconds = 5
    start("OS", 850)
    assert(lastChat().channel == "PARTY" and lastChat().message == "5", "party countdown used the wrong channel")
    clock = 855
    eventFrame.scripts.OnUpdate(eventFrame)
    assert(lastChat().channel == "PARTY" and lastChat().message:find("no rolls", 1, true),
        "party result used the wrong channel")
    IsInGroup = function() return false end
    start("OS", 860)
    assert(lastChat().channel == "SAY" and lastChat().message == "5", "solo countdown used the wrong channel")
    clock = 865
    eventFrame.scripts.OnUpdate(eventFrame)
    assert(lastChat().channel == "SAY", "solo result used the wrong channel")
    IsInRaid = function() return true end
    IsInGroup = function() return true end
    ForeverLootDB.rollSeconds = 1
    start("OS", 870)
    assert(lastChat().channel == "RAID_WARNING" and not visibleText("ROLL COMPLETE"),
        "one-second timer sent an extra countdown message or did not start")
    clock = 871
    eventFrame.scripts.OnUpdate(eventFrame)
    assert(lastChat().channel == "RAID_WARNING" and lastChat().message:find("no rolls", 1, true),
        "one-second timer did not finish")
    ForeverLootDB.rollSeconds = 10
    start("OS", 900)
    roll("LivePlayer", 42)
    C_ChatInfo = {InChatMessagingLockdown = function() return true end}
    sent = #chat
    local errorCount = #errors
    clock = 905
    eventFrame.scripts.OnUpdate(eventFrame)
    clock = 906
    eventFrame.scripts.OnUpdate(eventFrame)
    assert(#chat == sent and #errors == errorCount + 1, "blocked countdown did not report once and stop retrying")
    clock = 910
    eventFrame.scripts.OnUpdate(eventFrame)
    assert(errors[#errors]:find("Result was not sent", 1, true)
        and errors[#errors]:find("LivePlayer wins with a roll of 42", 1, true),
        "blocked result was not reported locally")
    C_ChatInfo = nil
    sent = #chat
    SlashCmdList.FOREVERLOOT("test")
    ForeverLootDB.rollSeconds = 4
    clock = 1000
    FL.StartRoll(-1, "MS")
    lootRow("Brutality Blade").scripts.OnClick(lootRow("Brutality Blade"), "LeftButton")
    clock = 1004
    eventFrame.scripts.OnUpdate(eventFrame)
    assert(#chat == sent and errors[#errors]:find("Tracking was interrupted", 1, true),
        "test-mode timer sent chat or failed to flag interrupted tracking")
    SlashCmdList.FOREVERLOOT("live")
    IsInRaid, IsInGroup, UnitIsGroupLeader, UnitIsGroupAssistant = oldRaid, oldGroup, oldLeader, oldAssistant
    SendChatMessage, C_ChatInfo, print = oldChat, oldChatInfo, oldPrint
    ForeverLootDB.rollSeconds = 10
end

local oldCount = #frames
ForeverLootDB.rollSeconds = 27
loadAddon("ForeverLoot", {})
applySkin(skin)
local reloadEvent
for i = oldCount + 1, #frames do
    if frames[i].scripts.OnEvent then reloadEvent = frames[i] end
end
reloadEvent.scripts.OnEvent(reloadEvent, "PLAYER_LOGIN")
local restored = named.ForeverLootFrame
assert(ForeverLootDB.rollSeconds == 27, "timer duration did not persist across reload")
restored.settingsButton.scripts.OnClick()
assert(named.ForeverLootSettings.durationEdit:GetText() == "27", "saved timer was not restored in settings")
restored.settingsButton.scripts.OnClick()
assert(not restored.lootTab.template and restored.lootTab.indicator.shown
    and restored.settingsButton.indicator.shown, "early skin loading replaced the custom header")
assert(not named.ForeverLootSettings.shellBackground.shown
    and named.ForeverLootSettings.thresholdButtons[5].text.textColor[3] == 0.96,
    "early skin loading replaced the custom settings window")
assert(restored:GetScale() == ForeverLootDB.windowScale, "saved scale was not restored")
assert(restored.point[3] == "BOTTOMLEFT", "saved relative anchor was not restored")
assert(math.abs(restored:GetLeft() * restored:GetScale() - 100) < 0.00001,
    "window position changed after reload")
SlashCmdList.FOREVERLOOT("")
restored.plusTab.scripts.OnClick()
assert(restored.plusTab.indicator.shown and not restored.lootTab.indicator.shown,
    "skinned window did not update its selected tab")
assert(statusRow("LivePlayer") and statusRow("LivePlayer").plus.label == "+2"
    and statusRow("Challenger") and statusRow("Challenger").plus.label == "+0"
    and statusRow("Fresh") and statusRow("Fresh").plus.label == "+1",
    "+1 records did not survive reload")
local stalePlayer = ForeverLootDB.plusPlayers.fresh
local staleAction = rollButton(statusRow("Fresh"), "+").scripts.OnClick
actionButton("CLEAR ALL").scripts.OnClick()
actionButton("CONFIRM").scripts.OnClick()
assert(next(ForeverLootDB.plusPlayers) == nil and visibleText("No players recorded yet."),
    "confirmed clear all did not remove the records")
staleAction()
assert(next(ForeverLootDB.plusPlayers) == nil and stalePlayer.count == 1,
    "stale status action modified a cleared player")
print("ForeverLoot UI tests passed")
