-- ChatTranslator: UI.lua
-- The small panel (power switch, two toggles, channel list) and click-to-copy.
-- Same file on 1.12 (Lua 5.0) and 1.14 Classic (Lua 5.1):
--  * script handlers never use the 1.12 globals this/event/arg1, except
--    OnUpdate's elapsed time, which 1.12 passes in arg1
--  * calls that differ between the clients are checked before use
--    (SetGradientAlpha, SetClampedToScreen, PlaySound, CopyToClipboard)

local CT = ChatTranslator
local UI = {}
CT.UI = UI

local TEX = "Interface\\Tooltips\\UI-Tooltip-Background" -- plain texture, tinted below
local W = 180   -- panel width
local BW, BH = 84, 22 -- language buttons, side by side

-- colours
local C_BG = { 0.04, 0.05, 0.08, 0.94 }
local C_BORDER = { 0.25, 0.55, 1.0, 0.9 }
local C_TOEN = { 0.25, 0.80, 1.0 }   -- "... > EN": cyan
local C_FROMEN = { 1.0, 0.76, 0.22 } -- "EN > ...": gold
local C_OFF = { 0.45, 0.45, 0.5 }

local frame, power, toggles = nil, nil, {}
local chanBar, chanList = nil, nil

local function db() return ChatTranslatorDB end

local function hex(c)
    return string.format("|cff%02x%02x%02x", math.floor(c[1] * 255), math.floor(c[2] * 255), math.floor(c[3] * 255))
end

local function solid(parent, layer, c, a)
    local t = parent:CreateTexture(nil, layer)
    t:SetTexture(TEX)
    t:SetVertexColor(c[1], c[2], c[3], a or c[4] or 1)
    return t
end

-- left-to-right fade (only where the client has SetGradientAlpha)
local function fade(t, c, a1, a2)
    if t.SetGradientAlpha then
        t:SetVertexColor(1, 1, 1, 1)
        t:SetGradientAlpha("HORIZONTAL", c[1], c[2], c[3], a1, c[1], c[2], c[3], a2)
    else
        t:SetVertexColor(c[1], c[2], c[3], (a1 + a2) / 2)
    end
end

local function click()
    if not PlaySound then return end
    if SOUNDKIT and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON then
        pcall(PlaySound, SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON)
    else
        pcall(PlaySound, "igMainMenuOptionCheckBoxOn")
    end
end

-- all descriptions live in tooltips; the panel shows only short labels.
-- line: one string or a list of strings (no varargs: 1.12 and 1.14 differ)
local function tooltip(owner, title, line)
    GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
    GameTooltip:SetText(title, 1, 1, 1)
    if type(line) == "table" then
        for i = 1, table.getn(line) do GameTooltip:AddLine(line[i], 0.8, 0.8, 0.8, 1) end
    elseif line then
        GameTooltip:AddLine(line, 0.8, 0.8, 0.8, 1)
    end
    GameTooltip:Show()
end

---------------------------------------------------------------------------
-- flash animation: one OnUpdate on the panel, only while something fades
---------------------------------------------------------------------------
local flashing = {}   -- texture -> seconds left
local function animate(self, elapsed)
    elapsed = elapsed or arg1 or 0.02 -- 1.14 passes it, 1.12 puts it in arg1
    local nextT = {}
    local any = false
    for t, left in pairs(flashing) do
        local rest = left - elapsed
        if rest <= 0 then
            t:SetAlpha(0); t:Hide()
        else
            t:SetAlpha(rest / 0.35)
            nextT[t] = rest
            any = true
        end
    end
    flashing = nextT
    if not any then frame:SetScript("OnUpdate", nil) end
end
local function flash(t)
    t:Show(); t:SetAlpha(1)
    flashing[t] = 0.35
    frame:SetScript("OnUpdate", animate)
end

---------------------------------------------------------------------------
-- the two toggles
---------------------------------------------------------------------------
-- each language: its "to English" and "from English" ways (see CT.DIRS)
local LANGS = {
    { code = "CZ", name = "Czech", to = "csen", from = "encs" },
    { code = "SK", name = "Slovak", to = "sken", from = "ensk" },
}

-- "to", "from", "both" (only possible through /ct way) or "none"
local function langState(L)
    local d = db().dirs
    if d[L.to] and d[L.from] then return "both" end
    if d[L.from] then return "from" end
    if d[L.to] then return "to" end
    return "none"
end
UI.LangState = function(i) return langState(LANGS[i]) end

-- 0.8.24: three states per click: X > EN, then EN > X, then off, then back
local function flip(L)
    local d = db().dirs
    local s = langState(L)
    if s == "to" then
        d[L.to] = false; d[L.from] = true
    elseif s == "from" or s == "both" then
        d[L.to] = false; d[L.from] = false
    else
        d[L.to] = true; d[L.from] = false
    end
end

local function makeToggle(i, x)
    local L = LANGS[i]
    local b = CreateFrame("Button", "ChatTranslatorWindow" .. L.code, frame)
    b:SetWidth(BW)
    b:SetHeight(BH)
    b:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -28)
    b:RegisterForClicks("LeftButtonUp")

    b.bg = solid(b, "BACKGROUND", { 0.10, 0.12, 0.18 }, 0.95)
    b.bg:SetAllPoints(b)
    b.glow = b:CreateTexture(nil, "BORDER")
    b.glow:SetTexture(TEX)
    b.glow:SetAllPoints(b)
    b.bar = solid(b, "ARTWORK", C_TOEN, 1)
    b.bar:SetWidth(3)
    b.bar:SetHeight(BH)
    b.bar:SetPoint("LEFT", b, "LEFT", 0, 0)
    b.hover = solid(b, "HIGHLIGHT", { 1, 1, 1 }, 0.07)
    b.hover:SetAllPoints(b)
    b.hover:SetBlendMode("ADD")
    b.flash = solid(b, "OVERLAY", { 1, 1, 1 }, 0.35)
    b.flash:SetAllPoints(b)
    b.flash:SetBlendMode("ADD")
    b.flash:Hide()

    b.label = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    b.label:SetPoint("CENTER", b, "CENTER", 2, 0)

    b:SetScript("OnClick", function()
        flip(L)
        click()
        flash(b.flash)
        UI.Refresh()
    end)
    b:SetScript("OnMouseDown", function() b.label:SetPoint("CENTER", b, "CENTER", 3, -1) end)
    b:SetScript("OnMouseUp", function() b.label:SetPoint("CENTER", b, "CENTER", 2, 0) end)
    b:SetScript("OnEnter", function()
        tooltip(b, L.name, { "Now: " .. (b.desc or ""),
            "Click to go through " .. L.code .. " > EN (" .. L.name ..
            " chat shown in English), EN > " .. L.code .. " (English chat shown in " .. L.name .. ") and off." })
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    b.lang = L
    return b
end

local function paintToggle(b, on)
    local L = b.lang
    local s = langState(L)
    local c, text, sub
    local W1 = "|cffffffff"
    if s == "to" then
        c = C_TOEN
        text = W1 .. L.code .. "|r " .. hex(c) .. ">|r " .. hex(c) .. "EN|r"
        sub = L.name .. " chat shown in English"
    elseif s == "from" then
        c = C_FROMEN
        text = W1 .. "EN|r " .. hex(c) .. ">|r " .. hex(c) .. L.code .. "|r"
        sub = "English chat shown in " .. L.name
    elseif s == "both" then
        c = C_TOEN
        text = W1 .. L.code .. "|r " .. hex(c) .. "<>|r " .. hex(c) .. "EN|r"
        sub = "both ways (set with /ct way)"
    else
        c = C_OFF
        text = hex(c) .. L.code .. " off|r"
        sub = "off"
    end
    if not on then c = C_OFF end
    b.label:SetText(text)
    if not on then sub = sub .. " (translator is off)" end
    b.desc = sub -- shown in the tooltip, not on the panel
    b.bar:SetVertexColor(c[1], c[2], c[3], 1)
    fade(b.glow, c, 0.28, 0)
    b.flash:SetVertexColor(c[1], c[2], c[3], 0.35)
    if on then b:SetAlpha(1) else b:SetAlpha(0.45) end
end

---------------------------------------------------------------------------
-- channel list: which chats are translated. A slim bar under the two
-- buttons ("Channels  W P R G +1") opens a list under the panel with one
-- switch per chat type and per numbered channel (Main.lua: db.groups,
-- db.chans, CT.ChannelList).
---------------------------------------------------------------------------
local GROUPS = {
    { key = "whisper", name = "Whisper", short = "W" },
    { key = "party", name = "Party", short = "P" },
    { key = "raid", name = "Raid", short = "R" },
    { key = "guild", name = "Guild", short = "G" },
    { key = "say", name = "Say", short = "S" },
    { key = "yell", name = "Yell", short = "Y" },
    { key = "battleground", name = "Battleground", short = "BG" },
}
local RW, RH = 84, 15   -- one switch in the list (two per row)
local rows = {}         -- switch buttons, made when first needed

local function paintRow(r, on)
    local c = C_OFF
    if r.on then c = C_TOEN end
    if not on then c = C_OFF end
    r.box:SetVertexColor(c[1], c[2], c[3], 1)
    if r.on then
        r.label:SetText("|cffffffff" .. r.name .. "|r")
        r:SetAlpha(on and 1 or 0.6)
    else
        r.label:SetText(hex(C_OFF) .. r.name .. "|r")
        r:SetAlpha(0.8)
    end
end

local function makeRow(i)
    local r = CreateFrame("Button", "ChatTranslatorChannel" .. i, chanList)
    r:SetWidth(RW)
    r:SetHeight(RH)
    r:RegisterForClicks("LeftButtonUp")
    r.bg = solid(r, "BACKGROUND", { 0.10, 0.12, 0.18 }, 0.9)
    r.bg:SetAllPoints(r)
    r.hover = solid(r, "HIGHLIGHT", { 1, 1, 1 }, 0.08)
    r.hover:SetAllPoints(r)
    r.hover:SetBlendMode("ADD")
    r.box = solid(r, "ARTWORK", C_TOEN, 1)
    r.box:SetWidth(7)
    r.box:SetHeight(7)
    r.box:SetPoint("LEFT", r, "LEFT", 5, 0)
    r.label = r:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    r.label:SetPoint("LEFT", r, "LEFT", 16, 0)
    r:SetScript("OnClick", function()
        local d = db()
        if r.group then
            d.groups[r.key] = not d.groups[r.key]
        else
            if d.chans[r.key] then d.chans[r.key] = nil else d.chans[r.key] = true end
        end
        click()
        UI.Refresh()
        r.tip() -- the mouse is on it: show the new state
    end)
    r.tip = function()
        local what = r.name .. " chat"
        if not r.group then what = "channel " .. r.name end
        local lines = { "Now: " .. (r.on and ("translating " .. what) or ("not translating " .. what)) }
        if not db().enabled then lines[1] = lines[1] .. " (translator is off)" end
        table.insert(lines, "Click to switch it " .. (r.on and "off." or "on."))
        tooltip(r, r.name, lines)
    end
    r:SetScript("OnEnter", function() r.tip() end)
    r:SetScript("OnLeave", function() GameTooltip:Hide() end)
    rows[i] = r
    return r
end

-- fills the list and the bar's summary; called by UI.Refresh
function UI.RefreshChannels()
    if not chanBar then return end
    local d = db()
    local on = d.enabled
    local items = {}
    for i = 1, table.getn(GROUPS) do
        local g = GROUPS[i]
        table.insert(items, { key = g.key, name = g.name, short = g.short, group = true, on = d.groups[g.key] and true or false })
    end
    local chans = CT.ChannelList and CT.ChannelList() or {}
    for i = 1, table.getn(chans) do
        table.insert(items, { key = chans[i].key, name = chans[i].name, on = chans[i].on })
    end
    -- summary on the bar: short names of the chat types on, +N channels
    local parts, nch = {}, 0
    for i = 1, table.getn(items) do
        local it = items[i]
        if it.on then
            if it.group then table.insert(parts, it.short) else nch = nch + 1 end
        end
    end
    if nch > 0 then table.insert(parts, "+" .. nch) end
    local sum = table.concat(parts, " ")
    if sum == "" then sum = "none" end
    local arrow = "v"
    if chanList and chanList:IsShown() then arrow = "^" end
    chanBar.label:SetText(hex(C_OFF) .. "Channels|r")
    if on then
        chanBar.sum:SetText(hex(C_TOEN) .. sum .. "|r  |cff888888" .. arrow .. "|r")
    else
        chanBar.sum:SetText(hex(C_OFF) .. sum .. "  " .. arrow .. "|r")
    end
    chanBar.items = items
    if not chanList or not chanList:IsShown() then return end
    local n = table.getn(items)
    for i = 1, n do
        local r = rows[i] or makeRow(i)
        local it = items[i]
        r.key, r.name, r.group, r.on = it.key, it.name, it.group, it.on
        r:ClearAllPoints()
        local col = (i - 1) - math.floor((i - 1) / 2) * 2 -- no math.mod: it throws on 1.14
        local line = math.floor((i - 1) / 2)
        r:SetPoint("TOPLEFT", chanList, "TOPLEFT", 5 + col * (RW + 2), -5 - line * (RH + 2))
        paintRow(r, on)
        r:Show()
    end
    for i = n + 1, table.getn(rows) do rows[i]:Hide() end
    chanList:SetHeight(10 + math.floor((n + 1) / 2) * (RH + 2) - 2)
end

function UI.ToggleChannels()
    if not chanList then return end
    if chanList:IsShown() then chanList:Hide() else chanList:Show() end
    UI.RefreshChannels()
end

local function makeChannelBar()
    chanBar = CreateFrame("Button", "ChatTranslatorWindowChannels", frame)
    chanBar:SetWidth(W - 10)
    chanBar:SetHeight(14)
    chanBar:SetPoint("TOPLEFT", frame, "TOPLEFT", 5, -53)
    chanBar:RegisterForClicks("LeftButtonUp")
    chanBar.bg = solid(chanBar, "BACKGROUND", { 0.10, 0.12, 0.18 }, 0.6)
    chanBar.bg:SetAllPoints(chanBar)
    chanBar.hover = solid(chanBar, "HIGHLIGHT", { 1, 1, 1 }, 0.07)
    chanBar.hover:SetAllPoints(chanBar)
    chanBar.hover:SetBlendMode("ADD")
    chanBar.label = chanBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    chanBar.label:SetPoint("LEFT", chanBar, "LEFT", 5, 0)
    chanBar.sum = chanBar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    chanBar.sum:SetPoint("RIGHT", chanBar, "RIGHT", -5, 0)
    chanBar.sum:SetJustifyH("RIGHT")
    chanBar:SetScript("OnClick", function() click(); UI.ToggleChannels() end)
    chanBar:SetScript("OnEnter", function()
        local on, off = {}, {}
        local items = chanBar.items or {}
        for i = 1, table.getn(items) do
            if items[i].on then table.insert(on, items[i].name) else table.insert(off, items[i].name) end
        end
        if table.getn(on) == 0 then on = { "nothing" } end
        tooltip(chanBar, "Channels", { "Translated: " .. table.concat(on, ", ") .. ".",
            "Click to choose which chats are translated. A channel you join later shows up in the list." })
    end)
    chanBar:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- the list opens under the panel, in the same style
    chanList = CreateFrame("Frame", "ChatTranslatorChannelList", frame, BackdropTemplateMixin and "BackdropTemplate" or nil)
    chanList:SetWidth(W)
    chanList:SetHeight(40)
    chanList:SetPoint("TOPLEFT", frame, "BOTTOMLEFT", 0, 2)
    chanList:SetBackdrop({
        bgFile = TEX, edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    chanList:SetBackdropColor(C_BG[1], C_BG[2], C_BG[3], C_BG[4])
    chanList:SetBackdropBorderColor(C_BORDER[1], C_BORDER[2], C_BORDER[3], 0.6)
    chanList:EnableMouse(true)
    chanList:Hide()
end

---------------------------------------------------------------------------
-- panel
---------------------------------------------------------------------------
local function savePosition()
    local d = db()
    if not d or not frame then return end
    d.ui.x, d.ui.y = frame:GetLeft(), frame:GetTop()
end

local function place()
    local d = db()
    frame:ClearAllPoints()
    if d.ui.x and d.ui.y then
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", d.ui.x, d.ui.y)
    else
        frame:SetPoint("CENTER", UIParent, "CENTER", 300, 100)
    end
end

function UI.Refresh()
    if not frame then return end
    local on = db().enabled
    if on then
        power.text:SetText("|cff33ff66ON|r")
        power.dot:SetVertexColor(0.2, 1, 0.4, 1)
        frame:SetBackdropBorderColor(C_BORDER[1], C_BORDER[2], C_BORDER[3], C_BORDER[4])
        fade(frame.header, C_BORDER, 0.45, 0)
        frame.line:SetVertexColor(C_BORDER[1], C_BORDER[2], C_BORDER[3], 0.8)
    else
        power.text:SetText("|cffff4444OFF|r")
        power.dot:SetVertexColor(1, 0.25, 0.25, 1)
        frame:SetBackdropBorderColor(0.5, 0.5, 0.55, 0.8)
        fade(frame.header, C_OFF, 0.35, 0)
        frame.line:SetVertexColor(0.5, 0.5, 0.55, 0.6)
    end
    for i = 1, table.getn(toggles) do paintToggle(toggles[i], on) end
    UI.RefreshChannels()
    if UI.RefreshMinimap then UI.RefreshMinimap() end
end

function UI.Init()
    UI.InitMinimap()
    if frame then UI.Refresh(); return end
    -- newer clients need the backdrop template for SetBackdrop; 1.12 has none
    frame = CreateFrame("Frame", "ChatTranslatorWindow", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
    frame:SetWidth(W)
    frame:SetHeight(71)
    frame:SetFrameStrata("MEDIUM")
    frame:SetBackdrop({
        bgFile = TEX, edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 14,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    frame:SetBackdropColor(C_BG[1], C_BG[2], C_BG[3], C_BG[4])
    frame:EnableMouse(true)
    frame:SetMovable(true)
    if frame.SetClampedToScreen then frame:SetClampedToScreen(true) end
    frame:RegisterForDrag("LeftButton")
    frame:SetScript("OnDragStart", function() frame:StartMoving() end)
    frame:SetScript("OnDragStop", function() frame:StopMovingOrSizing(); savePosition() end)

    -- header: fading accent strip, title, thin line under it
    frame.header = frame:CreateTexture(nil, "ARTWORK")
    frame.header:SetTexture(TEX)
    frame.header:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -4)
    frame.header:SetWidth(W - 8)
    frame.header:SetHeight(19)
    frame.line = solid(frame, "ARTWORK", C_BORDER, 0.8)
    frame.line:SetPoint("TOPLEFT", frame, "TOPLEFT", 4, -23)
    frame.line:SetWidth(W - 8)
    frame.line:SetHeight(1)
    local title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", frame, "TOPLEFT", 9, -9)
    title:SetText("|cffffffffChat|r|cff66ccffTranslator|r |cff888888" .. (CT.VERSION or "") .. "|r")

    -- power switch: dot + ON/OFF
    power = CreateFrame("Button", "ChatTranslatorWindowPower", frame)
    power:SetWidth(38)
    power:SetHeight(14)
    power:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -21, -6)
    power:RegisterForClicks("LeftButtonUp")
    power.bg = solid(power, "BACKGROUND", { 0, 0, 0 }, 0.55)
    power.bg:SetAllPoints(power)
    power.dot = solid(power, "ARTWORK", { 0.2, 1, 0.4 }, 1)
    power.dot:SetWidth(6)
    power.dot:SetHeight(6)
    power.dot:SetPoint("LEFT", power, "LEFT", 4, 0)
    power.hover = solid(power, "HIGHLIGHT", { 1, 1, 1 }, 0.12)
    power.hover:SetAllPoints(power)
    power.hover:SetBlendMode("ADD")
    power.text = power:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    power.text:SetPoint("LEFT", power, "LEFT", 13, 0)
    power:SetScript("OnClick", function()
        local d = db()
        d.enabled = not d.enabled
        click()
        UI.Refresh()
    end)
    power:SetScript("OnEnter", function()
        tooltip(power, "Translator on / off", { "Turns all translation on or off.",
            "Click a translated text in chat to copy it. /ct lists the commands." })
    end)
    power:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- close: a small x
    local close = CreateFrame("Button", "ChatTranslatorWindowClose", frame)
    close:SetWidth(14)
    close:SetHeight(14)
    close:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -5, -6)
    close:RegisterForClicks("LeftButtonUp")
    close.hover = solid(close, "HIGHLIGHT", { 1, 0.3, 0.3 }, 0.25)
    close.hover:SetAllPoints(close)
    close.hover:SetBlendMode("ADD")
    close.text = close:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    close.text:SetPoint("CENTER", close, "CENTER", 0, 1)
    close.text:SetText("|cffbbbbbbx|r")
    close:SetScript("OnClick", function() UI.Toggle() end)
    close:SetScript("OnEnter", function() tooltip(close, "Hide panel", "/ct ui brings it back.") end)
    close:SetScript("OnLeave", function() GameTooltip:Hide() end)

    -- the two language buttons side by side under the header
    toggles[1] = makeToggle(1, 5)
    toggles[2] = makeToggle(2, 5 + BW + 2)
    makeChannelBar()

    place()
    if db().ui.shown then frame:Show() else frame:Hide() end
    UI.Refresh()
end

function UI.Toggle()
    if not frame then UI.Init() end
    local d = db()
    if frame:IsShown() then
        frame:Hide(); d.ui.shown = false
    else
        frame:Show(); d.ui.shown = true
    end
end

function UI.ResetPosition()
    if not frame then UI.Init() end
    local d = db()
    d.ui.x, d.ui.y = nil, nil
    place()
    frame:Show(); d.ui.shown = true
end

---------------------------------------------------------------------------
-- minimap button: click shows/hides the panel, drag moves it around the
-- minimap. No libraries; the angle is saved in ChatTranslatorDB.minimap.
---------------------------------------------------------------------------
local mini
local RADIUS = 80

local function placeMini()
    local d = db()
    local a = math.rad(d.minimap.angle or 200)
    mini:ClearAllPoints()
    mini:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * RADIUS, math.sin(a) * RADIUS)
end

local function dragMini()
    local mx, my = Minimap:GetCenter()
    local cx, cy = GetCursorPosition()
    local scale = Minimap:GetEffectiveScale()
    cx, cy = cx / scale, cy / scale
    db().minimap.angle = math.deg(math.atan2(cy - my, cx - mx))
    placeMini()
end

function UI.InitMinimap()
    local d = db()
    if type(d.minimap) ~= "table" then d.minimap = { angle = 200, hide = false } end
    if mini or not Minimap then
        if mini then UI.RefreshMinimap() end
        return
    end
    mini = CreateFrame("Button", "ChatTranslatorMinimapButton", Minimap)
    mini:SetWidth(31)
    mini:SetHeight(31)
    mini:SetFrameStrata("MEDIUM")
    mini:SetFrameLevel(8)
    mini:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    mini:RegisterForDrag("LeftButton")

    local bg = mini:CreateTexture(nil, "BACKGROUND")
    bg:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
    bg:SetWidth(20)
    bg:SetHeight(20)
    bg:SetPoint("TOPLEFT", mini, "TOPLEFT", 7, -5)
    mini.icon = mini:CreateTexture(nil, "ARTWORK")
    mini.icon:SetTexture("Interface\\Icons\\INV_Misc_Note_01")
    mini.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    mini.icon:SetWidth(18)
    mini.icon:SetHeight(18)
    mini.icon:SetPoint("TOPLEFT", mini, "TOPLEFT", 7, -6)
    local border = mini:CreateTexture(nil, "OVERLAY")
    border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
    border:SetWidth(53)
    border:SetHeight(53)
    border:SetPoint("TOPLEFT", mini, "TOPLEFT", 0, 0)
    local hl = mini:CreateTexture(nil, "HIGHLIGHT")
    hl:SetTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
    hl:SetBlendMode("ADD")
    hl:SetAllPoints(mini)

    mini:SetScript("OnClick", function()
        UI.Toggle()
        click()
    end)
    mini:SetScript("OnDragStart", function() mini:SetScript("OnUpdate", dragMini) end)
    mini:SetScript("OnDragStop", function() mini:SetScript("OnUpdate", nil) end)
    mini:SetScript("OnEnter", function()
        local state = "|cffff4444OFF|r"
        if db().enabled then state = "|cff33ff66ON|r" end
        tooltip(mini, "ChatTranslator " .. (CT.VERSION or "") .. "  " .. state, "Click: show or hide the panel. Drag: move this button.")
    end)
    mini:SetScript("OnLeave", function() GameTooltip:Hide() end)
    UI.RefreshMinimap()
end

function UI.RefreshMinimap()
    if not mini then return end
    local d = db()
    placeMini()
    if d.minimap.hide then mini:Hide() else mini:Show() end
    if d.enabled then mini.icon:SetVertexColor(1, 1, 1, 1) else mini.icon:SetVertexColor(0.5, 0.5, 0.5, 1) end
end

---------------------------------------------------------------------------
-- click to copy
-- 0.8.25: the translated text in chat is itself a link. Clicking it:
--  1. tries the game's CopyToClipboard where the client has one (newer
--     clients). If the game blocks it for addons, the addon notices
--     (ADDON_ACTION_BLOCKED / FORBIDDEN) and stops trying;
--  2. always opens a small copy box with the text already selected, so
--     Ctrl+C copies it in any client.
---------------------------------------------------------------------------
local recent, recentN = {}, 0
local KEEP = 100

function UI.CopyLink(text)
    recentN = recentN + 1
    recent[recentN] = text
    recent[recentN - KEEP] = nil
    return "|cffffffcc|Hctcopy:" .. recentN .. "|h\"" .. text .. "|cffffffcc\"|h|r"
end

local function plain(s)
    s = string.gsub(s, "|c%x%x%x%x%x%x%x%x", "")
    s = string.gsub(s, "|r", "")
    return s
end
UI.Plain = plain

local box
local function copyBox(text, copied)
    if not box then
        box = CreateFrame("Frame", "ChatTranslatorCopy", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
        box:SetWidth(420)
        box:SetHeight(64)
        box:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
        box:SetFrameStrata("DIALOG")
        box:SetBackdrop({
            bgFile = TEX, edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
            tile = true, tileSize = 16, edgeSize = 14,
            insets = { left = 3, right = 3, top = 3, bottom = 3 },
        })
        box:SetBackdropColor(C_BG[1], C_BG[2], C_BG[3], 0.97)
        box:SetBackdropBorderColor(C_BORDER[1], C_BORDER[2], C_BORDER[3], 1)
        box.title = box:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        box.title:SetPoint("TOPLEFT", box, "TOPLEFT", 10, -8)
        local e = CreateFrame("EditBox", "ChatTranslatorCopyEdit", box)
        e:SetWidth(400)
        e:SetHeight(24)
        e:SetPoint("BOTTOM", box, "BOTTOM", 0, 8)
        e:SetFontObject(ChatFontNormal)
        if e.SetAutoFocus then e:SetAutoFocus(false) end
        e.bg = solid(e, "BACKGROUND", { 0.12, 0.14, 0.2 }, 1)
        e.bg:SetAllPoints(e)
        e:SetScript("OnEscapePressed", function() e:ClearFocus(); box:Hide() end)
        e:SetScript("OnEnterPressed", function() e:ClearFocus(); box:Hide() end)
        -- typing must not change the text: put it back and select it again
        e:SetScript("OnTextChanged", function()
            if e:GetText() ~= box.text then e:SetText(box.text); e:HighlightText() end
        end)
        box.edit = e
    end
    box.text = text
    if copied then
        box.title:SetText("|cff33ff66Sent to the clipboard.|r |cffaaaaaaCtrl+C here works too. Esc closes.|r")
    else
        box.title:SetText("|cffffffffPress Ctrl+C to copy,|r |cffaaaaaathen Esc to close.|r")
    end
    box:Show()
    box.edit:SetText(text)
    box.edit:SetFocus()
    box.edit:HighlightText()
end

-- direct copy: only where the client has it, and never again once blocked
-- (the game tells addons with ADDON_ACTION_BLOCKED / FORBIDDEN)
local blockedFrame = CreateFrame("Frame")
pcall(blockedFrame.RegisterEvent, blockedFrame, "ADDON_ACTION_BLOCKED")
pcall(blockedFrame.RegisterEvent, blockedFrame, "ADDON_ACTION_FORBIDDEN")
blockedFrame:SetScript("OnEvent", function(self, ev, who)
    if not ev then ev, who = event, arg1 end -- 1.12
    if ev ~= "ADDON_ACTION_BLOCKED" and ev ~= "ADDON_ACTION_FORBIDDEN" then return end
    local d = db()
    if who == "ChatTranslator" and d then d.noDirectCopy = true end
end)

local function directCopy(text)
    local d = db()
    if not CopyToClipboard or (d and d.noDirectCopy) then return false end
    local ok = pcall(CopyToClipboard, text)
    return ok and not (d and d.noDirectCopy)
end

function UI.CopyLast() return UI.Copy(recentN) end

function UI.Copy(id)
    local text = recent[tonumber(id) or 0]
    if not text then return false end
    text = plain(text)
    copyBox(text, directCopy(text))
    return true
end

-- chat links of type "ctcopy:" are ours; every other link goes on as before
local origSetItemRef = SetItemRef
function SetItemRef(link, text, button, chatFrame)
    if link and string.sub(link, 1, 7) == "ctcopy:" then
        UI.Copy(string.sub(link, 8))
        return
    end
    return origSetItemRef(link, text, button, chatFrame)
end
