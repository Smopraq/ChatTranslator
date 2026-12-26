-- ChatTranslator: phrases and whole everyday lines (0.8.43).
-- Slovak / Czech -> English only. Data: Data_phrases.lua (short phrases and
-- words, learnt from translated sentences) and Data_lines.lua (whole lines).
-- CT.matchPhrases runs after the sentence patterns (Natural.lua) and makes
-- one piece of each known phrase; CT.wholeLines looks at the finished line.
local CT = ChatTranslator
local strlower, tgetn, tremove, tconcat = string.lower, table.getn, table.remove, table.concat
local MAX = 6
CT.phraseList = {}
function CT.addPhrases(blob)
    for k, v in CT.gfind(blob, "([^=;]+)=([^;]+)") do CT.phraseList[k] = v end
end
-- Single words nothing else knows (Data_words.lua). They stay in memory as
-- sorted blocks of text and are looked up when needed.
local WB, WN = {}, 0
function CT.addWords(blob)
    local _, _, first = string.find(blob, "^([^=]+)=")
    WN = WN + 1
    WB[WN] = { first, ";" .. blob }
end
function CT.wordOf(k)
    if WN == 0 or k < WB[1][1] or not string.find(k, "^%l+$") then return nil end
    local lo, hi = 1, WN
    while lo < hi do
        local mid = math.floor((lo + hi + 1) / 2)
        if WB[mid][1] <= k then lo = mid else hi = mid - 1 end
    end
    local _, b = string.find(WB[lo][2], ";" .. k .. "=", 1, true)
    if not b then return nil end
    return string.sub(WB[lo][2], b + 1, string.find(WB[lo][2], ";", b, true) - 1)
end
function CT.matchPhrases(pair, toks)
    local L = CT.phraseList
    local w = {}
    local n = tgetn(toks)
    for i = 1, n do
        local t = toks[i]
        w[i] = t.idiom and "\1" or strlower(CT.stripAccents(t.orig or "\1"))
    end
    local i = 1
    while i <= tgetn(toks) do
        local m = tgetn(toks) - i + 1
        if m > MAX then m = MAX end
        while m >= 1 do
            local key = w[i]
            for j = i + 1, i + m - 1 do key = key .. " " .. w[j] end
            local e = L[key] or m == 1 and CT.wordOf(key)
            if e then
                if CT.PHLOG then CT.PHLOG(key) end
                pair.phrases["\2" .. key] = e
                toks[i] = { key = "\2" .. key, phrase = true, idiom = true }
                for j = 1, m - 1 do tremove(toks, i + 1); table.remove(w, i + 1) end
                break
            end
            m = m - 1
        end
        i = i + 1
    end
end

---------------------------------------------------------------------------
-- Whole everyday lines ("o com to hovorite?" = What are you talking about?)
---------------------------------------------------------------------------
-- Keys: no accents, lower case, no punctuation but a "?" at the end. A part
-- between commas can match too ("ahoj, ako to ide?").
local strsub, strfind, strlen, strgsub, strupper = string.sub, string.find, string.len, string.gsub, string.upper
local LINES = {}
function CT.addLines(blob)
    for k, v in CT.gfind(blob, "([^=;]+)=([^;]+)") do LINES[k] = v end
end
local function keyOf(s)
    s = strgsub(strgsub(strlower(CT.stripAccents(s)), "['`]", ""), "[^%w\128-\255]+", " ")
    s = strgsub(strgsub(s, "^ ", ""), " $", "")
    return s
end
local GEN = { he = "he", him = "he", his = "he", she = "she", her = "she", it = "it" }
local function who(s)
    for w in CT.gfind(strlower(s), "%a+") do if GEN[w] and w ~= "it" then return GEN[w] end end
end
local function has(s, g)
    for w in CT.gfind(strlower(s), "%a+") do if GEN[w] == g then return true end end
    return false
end
-- "Hello, how are you? Fine." -> { "Hello, how are you", "? ", "Fine", "." }
local function cut(s, marks)
    local t, n, pos, len = {}, 0, 1, strlen(s)
    while pos <= len do
        local a, b = strfind(s, "%s*[" .. marks .. "]+%s*", pos)
        if not a then a, b = len + 1, len end
        t[n + 1] = strsub(s, pos, a - 1); t[n + 2] = strsub(s, a, b); n = n + 2
        pos = b + 1
        if a > len then break end
    end
    return t, n
end
local function put(e, old, first)
    if first then return strupper(strsub(e, 1, 1)) .. strsub(e, 2) end
    if strfind(old, "^%u") and not strfind(old, "^I[' ]") then return e end
    if strfind(e, "^I[' ]") or strfind(e, "^I$") or strfind(e, "^God") then return e end
    return strlower(strsub(e, 1, 1)) .. strsub(e, 2)
end
function CT.wholeLines(msg, out, opts)
    if strfind(msg, "|", 1, true) or strlen(msg) > 200 then return out end
    if not out then
        -- too little to call the line Slovak or Czech, but it is a whole known
        -- line of three words or more
        local k = keyOf(msg)
        local _, sp = strgsub(k, " ", " ")
        if sp < 1 or sp < 2 and not strfind(msg, "[\128-\255]") and k ~= "na shledanou" and k ~= "dobrou noc" then return out end
        local e = LINES[k .. (strfind(msg, "%?%s*$") and "?" or "")]
        if not e or strfind(strgsub(msg, "[%.!%?%s]+$", ""), "[%.!%?;:]") then return out end
        local _, _, tail = strfind(msg, "([%.!%?]*)%s*$")
        return e .. (tail or "")
    end
    local a, n = cut(msg, "%.!%?")
    local b, m = cut(out, "%.!%?")
    if n ~= m then return out end
    local talk = opts and opts.talk
    local hit = false
    for i = 1, n, 2 do
        local q = strfind(a[i + 1], "?", 1, true) and "?" or ""
        local function ok(e, old)
            if not e then return false end
            -- earlier lines may know better who it is about
            if talk then
                local w = who(e)
                if w and not has(old, w) then return false end
            end
            return true
        end
        local e = LINES[keyOf(a[i]) .. q]
        if ok(e, b[i]) then
            b[i] = put(e, b[i], true); hit = true
        elseif strfind(a[i], ",", 1, true) then
            local c, x = cut(a[i], ",")
            local d, y = cut(b[i], ",")
            local all = true
            for j = 1, x, 2 do if not LINES[keyOf(c[j]) .. (j + 1 >= x and q or "")] then all = false end end
            if x ~= y and all and not talk then
                d, y = {}, x
                for j = 1, x, 2 do d[j] = ""; d[j + 1] = c[j + 1] end
            end
            if x == y then
                local h2 = false
                for j = 1, x, 2 do
                    local k = keyOf(c[j])
                    local e2 = strfind(k, " ", 1, true) and LINES[k .. (j + 1 >= x and q or "")]
                    if ok(e2, d[j]) then d[j] = put(e2, d[j], j == 1); h2 = true end
                end
                if h2 then b[i] = table.concat(d, ""); hit = true end
            end
        end
    end
    if hit then return table.concat(b, "") end
    return out
end
