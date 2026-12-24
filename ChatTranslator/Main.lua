-- ChatTranslator: Main.lua
-- Game glue: listens to chat events and prints translations.
-- Runs on the 1.12.1 client (Lua 5.0) and the 1.14 Classic client (Lua 5.1).
-- 1.12 event handlers read the globals event, arg1 .. arg9; 1.14 passes
-- (self, event, arg1, arg2 ...) instead. The handlers below accept both.

local CT = ChatTranslator

local DEFAULTS = {
    enabled = true,
    reader = nil,        -- 0.6.0 setting, turned into dirs below
    dirs = nil,          -- which ways to translate: csen, sken, encs, ensk = true/false
    ui = nil,            -- the small window: { shown = true, x = .., y = .. }
    minRatio = 0.3,      -- share of words that must be understood
    noAccents = false,   -- strip č š ž ... if your chat font shows boxes
    frame = 1,           -- ChatFrame number to print in
    showSelf = false,    -- translate your own messages too
    -- chat types translated (0.8.4: only whispers, party, raid and guild
    -- at first; the rest is switched on in the panel's channel list)
    groups = {
        say = false, yell = false, whisper = true, party = true, raid = true,
        guild = true, battleground = false,
    },
    chans = {},          -- numbered channels translated, by name: { worldlfg = true }
}

-- event -> { group, label }
local EVENTS = {
    CHAT_MSG_SAY = { "say", "S" },
    CHAT_MSG_YELL = { "yell", "Y" },
    CHAT_MSG_WHISPER = { "whisper", "W" },
    -- your own whispers: never translated, only read as context
    CHAT_MSG_WHISPER_INFORM = { "whisper", "W", true },
    CHAT_MSG_PARTY = { "party", "P" },
    CHAT_MSG_PARTY_LEADER = { "party", "P" }, -- newer clients only
    CHAT_MSG_RAID = { "raid", "R" },
    CHAT_MSG_RAID_LEADER = { "raid", "RL" },
    CHAT_MSG_RAID_WARNING = { "raid", "RW" },
    CHAT_MSG_GUILD = { "guild", "G" },
    CHAT_MSG_OFFICER = { "guild", "O" },
    CHAT_MSG_CHANNEL = { "channel", nil },
    CHAT_MSG_BATTLEGROUND = { "battleground", "BG" },
    CHAT_MSG_BATTLEGROUND_LEADER = { "battleground", "BG" },
    -- battleground chat on the newer clients (not in 1.12; registering an
    -- event a client does not have is skipped, see pcall below)
    CHAT_MSG_INSTANCE_CHAT = { "battleground", "BG" },
    CHAT_MSG_INSTANCE_CHAT_LEADER = { "battleground", "BG" },
}

local function copyDefaults(src, dst)
    if type(dst) ~= "table" then dst = {} end
    for k, v in pairs(src) do
        if type(v) == "table" then
            dst[k] = copyDefaults(v, dst[k])
        elseif dst[k] == nil then
            dst[k] = v
        end
    end
    return dst
end

local function out(text)
    DEFAULT_CHAT_FRAME:AddMessage("|cff66ccffChatTranslator:|r " .. text)
end

local function targetFrame()
    local f = CT.GetGlobal("ChatFrame" .. (ChatTranslatorDB.frame or 1))
    return f or DEFAULT_CHAT_FRAME
end

-- The four ways the addon can translate. Czech and Slovak lines both go
-- through the "sk-en" pair; Core tells which of the two a line was.
CT.DIRS = {
    { key = "csen", label = "CZ -> EN", tip = "Czech chat shown in English" },
    { key = "encs", label = "EN -> CZ", tip = "English chat shown in Czech" },
    { key = "sken", label = "SK -> EN", tip = "Slovak chat shown in English" },
    { key = "ensk", label = "EN -> SK", tip = "English chat shown in Slovak" },
}
local DIRS = CT.DIRS
local EN_PAIRS = { { "encs", "en-cs" }, { "ensk", "en-sk" } }

-- the /ct lang shortcuts (also how 0.6.0 settings are carried over)
local READER_DIRS = {
    en = { csen = true, sken = true },
    sk = { ensk = true },
    cs = { encs = true },
    both = { csen = true, sken = true, ensk = true },
    bothcs = { csen = true, sken = true, encs = true },
}

local function setDirs(db, set)
    db.dirs = { csen = set.csen and true or false, sken = set.sken and true or false,
                encs = set.encs and true or false, ensk = set.ensk and true or false }
end

-- Words the database does not know are kept as typed, in grey.
local UNKNOWN_START, UNKNOWN_END = "|cff999999", "|cffffffcc"

local function score(ratio, sure)
    if sure then return 2 end
    return ratio
end

-- Translate a line every way that is switched on. Returns a list of
-- { text, ratio, tag, sure, from }; English lines can get two (Czech and
-- Slovak). from: "SK", "CZ", "SK/CZ" (could be either), "EN>CZ" or "EN>SK".
-- 0.8.7: names of the people in the group and of the last people who
-- wrote, so "Dresiku" (a name in a Czech / Slovak form) stays "Dresik"
local recentNames, recentPos = {}, 0
local function seenName(author)
    if type(author) ~= "string" or author == "" then return end
    local n = CT.ShortName and CT.ShortName(author) or author
    for i = 1, table.getn(recentNames) do if recentNames[i] == n then return end end
    recentPos = recentPos + 1
    if recentPos > 60 then recentPos = 1 end
    recentNames[recentPos] = n
end
local function groupNames()
    local t = {}
    for i = 1, table.getn(recentNames) do t[i] = recentNames[i] end
    local function add(n)
        if type(n) == "string" and n ~= "" then table.insert(t, CT.ShortName and CT.ShortName(n) or n) end
    end
    pcall(function()
        for i = 1, 4 do add(UnitName("party" .. i)) end
        local n = 0
        if type(GetNumRaidMembers) == "function" then n = GetNumRaidMembers() or 0
        elseif type(GetNumGroupMembers) == "function" and type(IsInRaid) == "function" and IsInRaid() then n = GetNumGroupMembers() or 0 end
        if type(GetRaidRosterInfo) == "function" then
            for i = 1, n do add((GetRaidRosterInfo(i))) end
        end
    end)
    return t
end

-- 0.8.39: conversations for Context.lua, by whisper partner, group or channel
local talks, talkCount = {}, 0
local function talkOf(kind, author, chanKey)
    local key = kind
    if kind == "whisper" then key = "w:" .. (CT.ShortName(author) or "")
    elseif kind == "channel" then key = "c:" .. chanKey end
    if not talks[key] then
        talkCount = talkCount + 1
        if talkCount > 40 then talks, talkCount = {}, 1 end
        talks[key] = CT.ctxNew(kind == "whisper")
    end
    return talks[key]
end

-- remember a line; a fault here must never cost a translation
local function note(talk, msg, author, res)
    if not talk then return end
    if not pcall(CT.ctxNote, talk, msg, CT.ShortName(author), GetTime and GetTime(), groupNames(), res) then
        CT.ctxErrors = (CT.ctxErrors or 0) + 1
    end
end

local function translateLine(msg, talk, author)
    local db = ChatTranslatorDB
    local d = db.dirs
    local opts = { noAccents = db.noAccents, unknownStart = UNKNOWN_START, unknownEnd = UNKNOWN_END, names = groupNames(),
                   talk = talk, author = CT.ShortName(author), now = GetTime and GetTime() }
    -- read as Slovak/Czech first: also tells if the line is in their language
    local skRes, skRatio, skKnown, skSure, skScore, skAllowed = nil, 0, 0, false, -1, false
    local skSrc = nil
    if CT.pairs["sk-en"] then
        skRes, skRatio, skKnown, skSure = CT.Translate("sk-en", msg, opts)
        skSrc = CT.SourceLang and CT.SourceLang(msg, CT.lastLineCzech)
        if skRes then
            skScore = score(skRatio, skSure)
            -- the Czech button decides for Czech lines, the Slovak one for
            -- Slovak lines; a line that could be either needs one of them
            if skSrc == "CZ" then skAllowed = d.csen
            elseif skSrc == "SK" then skAllowed = d.sken
            else skAllowed = d.csen or d.sken end
        end
    end
    local list = {}
    for i = 1, table.getn(EN_PAIRS) do
        local key, id = EN_PAIRS[i][1], EN_PAIRS[i][2]
        local p = CT.pairs[id]
        if d[key] and p then
            local res, ratio, known, sure = CT.Translate(id, msg, opts)
            if res then
                local s = score(ratio, sure)
                local wins
                if not skRes then
                    wins = true
                elseif skAllowed then
                    -- both ways are on: the better reading wins
                    wins = not (skScore > s or (skScore == s and skKnown > known))
                else
                    -- a line that reads as well as Slovak/Czech is not English
                    wins = s > skScore
                end
                local target = p.tag
                if target == "CS" then target = "CZ" end
                if wins then table.insert(list, { res, ratio, p.tag, sure, "EN>" .. target }) end
            end
        end
    end
    if table.getn(list) == 0 and skRes and skAllowed then
        table.insert(list, { skRes, skRatio, CT.pairs["sk-en"].tag, skSure, skSrc or "SK/CZ" })
    end
    return list, skRes or false
end

-- Translations are printed one screen frame later, so they always appear
-- under the line they belong to (the chat window may get the event after
-- this addon does). They go only to the chat windows (tabs) that showed
-- the original line: every chat window's AddMessage is watched, and a
-- window that printed a line holding the message and its author gets the
-- translation. (Before 0.8.1 everything went to one window, so a channel
-- shown only in its own tab had its translations in the main tab too.)
local queue = {}      -- translations waiting for the next screen frame
local recent = {}     -- the last lines the chat windows printed: { frame, text, time }
local RECENT = 60
local printing = false
local hooked = {}

local function matches(text, it)
    if not string.find(text, it.msg, 1, true) then return false end
    if it.who and it.who ~= "" and not string.find(text, it.who, 1, true) then return false end
    return true
end

local function addFrame(it, f)
    if not it.frames[f] then
        it.frames[f] = true
        table.insert(it.order, f)
    end
end

local function watch(frame, text)
    if printing or type(text) ~= "string" then return end
    table.insert(recent, { frame, text, GetTime and GetTime() })
    if table.getn(recent) > RECENT then table.remove(recent, 1) end
    for i = 1, table.getn(queue) do
        if matches(text, queue[i]) then addFrame(queue[i], frame) end
    end
end

local function hookFrame(f)
    if not f or hooked[f] or not f.AddMessage then return end
    hooked[f] = true
    if hooksecurefunc then
        hooksecurefunc(f, "AddMessage", watch)            -- 1.14: no taint
    else
        local orig = f.AddMessage                          -- 1.12
        f.AddMessage = function(self, text, a, b, c, d, e)
            watch(self, text)
            return orig(self, text, a, b, c, d, e)
        end
    end
end

local function hookChatFrames()
    for i = 1, 20 do hookFrame(CT.GetGlobal("ChatFrame" .. i)) end
end
hookChatFrames()

local flusher = CreateFrame("Frame")
flusher:Hide()
flusher:SetScript("OnUpdate", function()
    local q = queue
    queue = {}
    flusher:Hide()
    printing = true
    for i = 1, table.getn(q) do
        local it = q[i]
        local list = it.order
        -- not seen in any window: a channel stays hidden (its tab is
        -- closed or it is not shown anywhere); whispers, party, guild ...
        -- go to the main window as before
        if table.getn(list) == 0 and not it.channel then list = { targetFrame() } end
        for j = 1, table.getn(list) do
            local ok, err = pcall(list[j].AddMessage, list[j], it.line)
        end
    end
    printing = false
end)

-- 0.8.25: the translated text itself is the copy link (no [copy] any more):
-- click it to copy the text (UI.lua). In quotes, pale yellow.
local function copyText(text)
    if CT.UI and CT.UI.CopyLink then return CT.UI.CopyLink(text) end
    return "|cffffffcc\"" .. text .. "\"|r"
end

-- [SK] [CZ] (cyan: shown in English) or [EN>CZ] [EN>SK] (gold), like the panel
local function fromTag(from)
    if not from then return "" end
    local c = "|cff40ccff"
    if string.sub(from, 1, 2) == "EN" then c = "|cffffc238" end
    return c .. "[" .. from .. "]|r "
end
CT.FromTag = fromTag

local function show(msg, author, translation, from, channel)
    local who = nil
    if author and author ~= "" then who = CT.ShortName(author) end
    -- 0.8.25, short form the user asked for: ^[EN>SK] Brainfever: "text"
    local it = { msg = msg, who = who, frames = {}, order = {},
                 channel = channel,
                 line = "|cff66ccff^|r" .. fromTag(from) .. (who and ("|cff66ccff" .. who .. ":|r ") or "") ..
                        copyText(translation) }
    -- windows that printed the line before this addon got the event (in
    -- the same screen frame: an older line with the same text is another
    -- message)
    local now = GetTime and GetTime()
    for i = 1, table.getn(recent) do
        local r = recent[i]
        if r[3] == now and matches(r[2], it) then addFrame(it, r[1]) end
    end
    table.insert(queue, it)
    flusher:Show()
end

-- Numbered channels ("1. General - Elwynn Forest", "7. WorldLFG") are
-- chosen one by one, by name without the number and zone: key "general",
-- shown as "General".
local seenChannels = {}   -- key -> name, channels that had a line this session
function CT.ChannelKey(chanName)
    if type(chanName) ~= "string" then return nil end
    local name = string.gsub(chanName, "^%s*%d+%.%s*", "")
    name = string.gsub(name, "%s+%-%s+.*$", "")
    name = string.gsub(name, "^%s+", "")
    name = string.gsub(name, "%s+$", "")
    if name == "" then return nil end
    return string.lower(name), name
end

-- the channels to list in the panel: joined now, seen this session, or
-- switched on earlier. Each { key, name, on }, sorted by name.
function CT.ChannelList()
    local db = ChatTranslatorDB
    local names = {}
    if GetChannelName then
        for i = 1, 10 do
            local ok, id, name = pcall(GetChannelName, i)
            if ok and id and id ~= 0 and type(name) == "string" then
                local k, n = CT.ChannelKey(name)
                if k then names[k] = n end
            end
        end
    end
    for k, n in pairs(seenChannels) do names[k] = names[k] or n end
    for k, v in pairs(db.chans) do if v then names[k] = names[k] or k end end
    local list = {}
    for k, n in pairs(names) do table.insert(list, { key = k, name = n, on = db.chans[k] and true or false }) end
    table.sort(list, function(a, b) return a.key < b.key end)
    return list
end

local function handle(ev, msg, author, chanName)
    local db = ChatTranslatorDB
    if not db or not db.enabled then return end
    local info = EVENTS[ev]
    if not info then return end
    seenName(author)
    local chanKey
    if info[1] == "channel" then
        local key, name = CT.ChannelKey(chanName)
        if not key then return end
        if not seenChannels[key] then
            seenChannels[key] = name
            if CT.UI and CT.UI.RefreshChannels then CT.UI.RefreshChannels() end
        end
        if not db.chans[key] then return end
        chanKey = key
    elseif not db.groups[info[1]] then
        return
    end
    local talk = CT.ctxNew and talkOf(info[1], author, chanKey)
    if info[3] then note(talk, msg, UnitName("player")); return end
    if not db.showSelf and CT.ShortName(author) == UnitName("player") then
        note(talk, msg, author)
        return
    end

    hookChatFrames() -- chat windows opened since the last line
    local ok, list, skRes = pcall(translateLine, msg, talk, author)
    if not ok then
        out("error: " .. tostring(list))
        return
    end
    note(talk, msg, author, skRes)
    for i = 1, table.getn(list) do
        local r = list[i]
        if r[2] >= db.minRatio or r[4] then show(msg, author, r[1], r[5], info[1] == "channel") end
    end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
for ev in pairs(EVENTS) do
    pcall(frame.RegisterEvent, frame, ev)
end

frame:SetScript("OnEvent", function(self, ev, a1, a2, a3, a4)
    if not ev then ev, a1, a2, a4 = event, arg1, arg2, arg4 end -- 1.12
    if ev == "ADDON_LOADED" then
        if a1 == "ChatTranslator" then
            ChatTranslatorDB = copyDefaults(DEFAULTS, ChatTranslatorDB)
            local db = ChatTranslatorDB
            -- 0.3.1: the old default 60% hid most real Slovak sentences
            if not db.version and db.minRatio == 0.6 then db.minRatio = 0.3 end
            db.version = 31 -- settings format marker (0.3.1 migration), not the addon version
            -- 0.8.4: channels are chosen one by one; start with only
            -- whispers, party, raid and guild (as the user asked)
            if not db.chanSel then
                db.chanSel = 1
                db.groups = { say = false, yell = false, whisper = true, party = true,
                              raid = true, guild = true, battleground = false }
                db.chans = {}
            end
            db.groups.channel = nil -- before 0.8.4: all numbered channels at once
            if not db.reader and db.pair == "en-sk" then db.reader = "sk" end -- from 0.1.0
            db.pair = nil
            local first = false
            if type(db.dirs) ~= "table" then
                first = not db.reader
                setDirs(db, READER_DIRS[db.reader or "en"] or READER_DIRS.en)
            end
            db.reader = nil
            if type(db.ui) ~= "table" then db.ui = { shown = true } end
            if first then
                out("version " .. CT.VERSION .. " loaded. Czech and Slovak chat is shown in English. Use the panel or |cffffff00/ct ui|r to change it.")
            else
                out("version " .. CT.VERSION .. " loaded. Type |cffffff00/ct ui|r for the panel, |cffffff00/ct|r for commands.")
            end
            if CT.UI then CT.UI.Init() end
        end
        return
    end
    handle(ev, a1, a2, a4)
end)

---------------------------------------------------------------------------
-- Slash command
---------------------------------------------------------------------------

local function onoff(v)
    if v then return "|cff00ff00on|r" end
    return "|cffff0000off|r"
end

local function status()
    local db = ChatTranslatorDB
    local ways = {}
    for i = 1, table.getn(DIRS) do
        table.insert(ways, DIRS[i].label .. " " .. onoff(db.dirs[DIRS[i].key]))
    end
    out("version " .. CT.VERSION .. ", translation " .. onoff(db.enabled) .. ": " .. table.concat(ways, ", ") ..
        ", accents " .. onoff(not db.noAccents) .. ", frame " .. db.frame ..
        ", min understood " .. math.floor(db.minRatio * 100) .. "%")
    local g = {}
    for k, v in pairs(db.groups) do table.insert(g, k .. "=" .. (v and "on" or "off")) end
    table.sort(g)
    out("chat types: " .. table.concat(g, ", "))
    local c = {}
    local list = CT.ChannelList()
    for i = 1, table.getn(list) do table.insert(c, list[i].name .. "=" .. (list[i].on and "on" or "off")) end
    if table.getn(c) == 0 then c = { "none joined" } end
    out("channels: " .. table.concat(c, ", "))
    if CT.UI then CT.UI.Refresh() end
end

local function help()
    out("commands:")
    out("/ct on | off  - turn translation on or off")
    out("/ct ui  - show or hide the panel (on/off, Czech and Slovak buttons); /ct ui reset puts it back in the middle")
    out("/ct minimap  - hide or show the minimap button")
    out("/ct copy  - copy the last translation (or click any translated text in chat)")
    out("/ct way csen | encs | sken | ensk  - switch one way on or off (CZ->EN, EN->CZ, SK->EN, EN->SK)")
    out("/ct lang en | sk | cs | both | bothcs  - quick set (en: Czech/Slovak shown in English, sk: English shown in Slovak, cs: English shown in Czech)")
    out("/ct test <text>  - translate a line now")
    out("/ct accents on | off  - show or strip č š ž ľ (if you see boxes)")
    out("/ct frame <1-7>  - chat window to print in")
    out("/ct ratio <0-100>  - how much of a line must be understood (lines with č š ž ľ ... are always shown)")
    out("/ct type <whisper, party, raid, guild, say, yell or battleground> on | off")
    out("/ct channel <name> on | off  - a numbered channel, e.g. /ct channel WorldLFG on (or use the panel's Channels list)")
    out("/ct self on | off  - translate your own messages too")
    out("/ct status")
end

SLASH_CHATTRANSLATOR1 = "/ct"
SLASH_CHATTRANSLATOR2 = "/chattranslator"
SLASH_CHATTRANSLATOR3 = "/trans" -- old name (0.1 - 0.7.0), kept so it still works
SlashCmdList["CHATTRANSLATOR"] = function(input)
    local db = ChatTranslatorDB
    input = input or ""
    local _, _, cmd, rest = string.find(input, "^%s*(%S*)%s*(.-)%s*$")
    cmd = string.lower(cmd or "")
    rest = rest or ""
    local lrest = string.lower(rest)

    if cmd == "" or cmd == "help" then
        help()
    elseif cmd == "on" then
        db.enabled = true; status()
    elseif cmd == "off" then
        db.enabled = false; status()
    elseif cmd == "status" then
        status()
    elseif cmd == "test" then
        local list = translateLine(rest)
        if table.getn(list) == 0 then out("no translation found for that line (check which ways are on: /ct status)") end
        for i = 1, table.getn(list) do
            local r = list[i]
            local note = math.floor(r[2] * 100) .. "% understood"
            if r[4] then note = note .. ", Slovak/Czech letters" end
            out(fromTag(r[5]) .. "(" .. note .. ") " .. copyText(r[1]))
        end
    elseif cmd == "lang" or cmd == "language" then
        if lrest == "cz" then lrest = "cs" end
        if READER_DIRS[lrest] then setDirs(db, READER_DIRS[lrest]) else out("use: /ct lang en, sk, cs, both or bothcs") end
        status()
    elseif cmd == "way" then
        local key = string.gsub(lrest, "[^%a]", "")
        if key == "czen" then key = "csen" elseif key == "encz" then key = "encs" end
        if db.dirs[key] ~= nil then db.dirs[key] = not db.dirs[key] else out("use: /ct way csen, encs, sken or ensk") end
        status()
    elseif cmd == "copy" then
        if not (CT.UI and CT.UI.CopyLast and CT.UI.CopyLast()) then out("nothing translated yet") end
    elseif cmd == "minimap" then
        if CT.UI and db.minimap then
            db.minimap.hide = not db.minimap.hide
            CT.UI.RefreshMinimap()
            if db.minimap.hide then out("minimap button hidden (/ct minimap brings it back)") else out("minimap button shown") end
        end
    elseif cmd == "ui" then
        if CT.UI then
            if lrest == "reset" then CT.UI.ResetPosition() else CT.UI.Toggle() end
        end
    elseif cmd == "accents" then
        db.noAccents = (lrest == "off"); status()
    elseif cmd == "frame" then
        local n = tonumber(rest)
        if n and n >= 1 and n <= 7 then db.frame = n end
        status()
    elseif cmd == "ratio" then
        local n = tonumber(rest)
        if n and n >= 0 and n <= 100 then db.minRatio = n / 100 end
        status()
    elseif cmd == "self" then
        db.showSelf = (lrest == "on"); status()
    elseif cmd == "channel" or cmd == "chan" then
        local _, _, nm, v = string.find(rest, "^(.-)%s*(%a*)$")
        local lv = string.lower(v or "")
        if lv ~= "on" and lv ~= "off" then nm, lv = rest, "" end
        local key = CT.ChannelKey(nm)
        if key then
            if lv == "" then db.chans[key] = not db.chans[key] else db.chans[key] = (lv == "on") end
            if not db.chans[key] then db.chans[key] = nil end
        else
            out("use: /ct channel <name> on | off")
        end
        status()
    elseif cmd == "type" then
        local _, _, g, v = string.find(lrest, "^(%a+)%s*(%a*)$")
        if g and db.groups[g] ~= nil then
            db.groups[g] = (v ~= "off")
        else
            out("unknown chat type")
        end
        status()
    else
        help()
    end
end
