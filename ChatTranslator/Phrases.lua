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
-- Better meanings of single words (Data_senses.lua), "word=i love|1": kind is
-- 1-6 for the person, past, inf or imp. They go into the dictionary itself, so
-- the grammar steps see them. A past form also gets its helper words ("vloupal
-- jsem", "si vloupal", "vloupal by").
local SENSES, SN = {}, 0
function CT.addSenses(blob) SN = SN + 1; SENSES[SN] = blob end
local function pastForms(P, w, en)
    local _, _, v, rest = string.find(en, "^(%S+)(.*)$")
    local base = v == "was" and "be" or CT.englishBase and CT.englishBase[v] or v == "snuck" and "sneak"
    if not base and string.find(v, "ed$") then
        base = string.sub(v, 1, -3)
        -- shared, moved: with e; missed, passed: without; dropped: one letter less
        if not (CT.pastBase and CT.pastBase[v]) then
            if string.find(base, "([bdgmnprt])%1$") then base = string.sub(base, 1, -2)
            elseif string.find(base, "[vcuzg]$") or string.find(base, "[^aeiou][aiou][rkpt]$") and string.len(base) > 3 then base = base .. "e" end
        end
    end
    base = base or v
    local we = v == "was" and "were" or v
    local pl = string.find(w, "[iy]$")
    for f, who in pairs({ som = "i", si = "you", sme = "we", ste = "you" }) do
        if (f == "sme" or f == "ste") == (pl and true or false) then
            local x = who .. " " .. (f == "som" and v or we) .. rest
            P[w .. " " .. f] = x; P[f .. " " .. w] = x
            P[w .. " by " .. f] = who .. " would " .. base .. rest
        end
    end
    P[w .. " by"] = "would " .. base .. rest
end
function CT.applySenses()
    local pair = CT.pairs and CT.pairs["sk-en"]
    if not pair then return end
    for i = 1, SN do
        for w, v in CT.gfind(SENSES[i], "([^=;]+)=([^;]+)") do
            local _, _, en, k = string.find(v, "^(.-)|(.+)$")
            en = en or v
            local kind = k and k ~= "inf" and tonumber(k) or k   -- (Lua 5.0 reads "inf" as a number)
            pair.phrases[w] = en
            pair.verbKind[w] = kind
            pair.infinitive[w] = kind == "inf" or nil
            if kind == "past" then pastForms(pair.phrases, w, en) end
            if pair.czechOverlay and rawget(pair.czechOverlay, w) then
                pair.czechOverlay[w] = en
                if pair.czechKinds then pair.czechKinds[w] = kind end
                if pair.czechInf then pair.czechInf[w] = kind == "inf" or nil end
            end
            if pair.expand then pair.expand[w] = nil end
            if pair.czechExpand then pair.czechExpand[w] = nil end
        end
    end
    SENSES, SN = {}, 0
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
-- "ako / jako" that compares = like / as, not how ("si ako ryba", "pracuje
-- jako lekar"). Czech "jako" is never "how". Slovak "ako" is, when a verb
-- follows ("viem, ako to ide") or when it asks ("ako dlho?").
local function wset(s) local t = {}; for w in CT.gfind(s, "%S+") do t[w] = true end return t end
local ASKS = wset("dlho dlouho casto daleko velmi moc vela rychlo hlboko vysoko velky velka velke stary stara davno inak jinak sa se si to ho mu ti mi dobre zle ze na z zo s do pre pro tam tu asi")
local JUST = wset("rovnako stejne presne podobne")
local NOOB = wset("noob nub noobi blazon blazen debil idiot blbec retard kreten dement prasa prase vzdy")
local SAME = wset("rovnaky rovnaka rovnake rovnaku stejny stejna stejne stejnej isty ista iste")
local WHO = { ja = "me", ty = "you", on = "him", ona = "her", my = "us", vy = "you", oni = "them", ony = "them",
    tento = "this", tato = "this", toto = "this", tohle = "this", tenhle = "this", tahle = "this", tieto = "these", tyhle = "these", tyto = "these" }
local function put1(pair, toks, i, en)
    local k = "\2~" .. en
    pair.phrases[k] = en
    toks[i] = { key = k, phrase = true, idiom = true, orig = toks[i].orig }
end
local function finite(pair, t)
    local k = pair.verbKind[t.key]
    if k then return k ~= "inf" and k ~= "imp" end
    if pair.pastAux and pair.pastAux[t.key] and t.key ~= "si" then return true end
    local e = pair.phrases[t.key]
    return type(e) == "string" and (string.find(e, "^i ") or string.find(e, "^i'") or string.find(e, "^we[ ']") or string.find(e, "^you[ ']")
        or string.find(e, "^they[ ']") or string.find(e, "^will "))
end
-- a word that compares ("silnejsi", "viac"): "ako" after it is than
local MORE = wset("viac viacej vic vice menej mene lepsi lepsia lepsie lepe lepsiu horsi horsia horsie hure vacsi vacsia vacsie vetsi mensi radsej radeji skor skorej drive iny ina ine jiny jina jine inak jinak")
function CT.likeWords(pair, toks)
    for i = 1, tgetn(toks) do
        local t, nx, p0 = toks[i], toks[i + 1], toks[i - 1]
        if not t then break end   -- (tokens were joined)
        local r = strlower(CT.stripAccents(t.orig or ""))
        if nx and not t.idiom and not nx.idiom and (r == "jako" or r == "ako") then
            local x = strlower(CT.stripAccents(nx.orig or ""))
            local pw = p0 and strlower(CT.stripAccents(p0.orig or "")) or ""
            local pe = p0 and pair.phrases[p0.key] or ""
            if type(pe) ~= "string" then pe = "" end
            -- "jako je tato" = like this
            if (x == "je" or x == "su" or x == "jsou") and toks[i + 2] and not toks[i + 2].idiom and not (i == 1 and pair.sepAsk) then
                local y = strlower(CT.stripAccents(toks[i + 2].orig or ""))
                if y == "tato" or y == "tento" or y == "toto" or y == "tyto" or y == "tieto" or r == "jako" and y ~= "to" and not finite(pair, toks[i + 2]) then
                    tremove(toks, i + 1); nx = toks[i + 1]; x = y
                end
            end
            local verb, inf = false, false
            for j = i + 1, tgetn(toks) do
                if j > i + 1 and pair.clauseBreak and pair.clauseBreak[toks[j].key] then break end
                if finite(pair, toks[j]) then verb = true end
                if pair.infinitive[toks[j].key] then inf = true end
            end
            -- "ako healer potrebujem manu" = as a healer I need mana
            local role = i == 1 and not finite(pair, nx) and not WHO[x] and not ASKS[x] and not string.find(x, "^ak") and toks[i + 2]
                and (pair.verbKind[toks[i + 2].key] == 1 or toks[i + 2].key == "som") and string.find(x, "[^oey]$")
            local than = false
            for j = math.max(1, i - 3), i - 1 do
                local o = strlower(CT.stripAccents(toks[j].orig or ""))
                if MORE[o] or string.find(o, "ejsi[aeumc]?h?$") or string.find(o, "[dhkgrz]si[aeu]?$") and string.len(o) > 4 then than = true end
            end
            than = than or string.find(pe, "er$") or string.find(pe, "^more") or string.find(pe, "^less") or string.find(pe, "other") or string.find(pe, "different")
            if x == "vzdy" or x == "vzdycky" or x == "obvykle" or x == "obycajne" or x == "zvycajne" then
                put1(pair, toks, i, "as"); if x == "obvykle" or x == "obycajne" or x == "zvycajne" then put1(pair, toks, i + 1, "usual") end
            elseif x == "keby" or x == "kdyby" or x == "by" and r == "jako" then
                put1(pair, toks, i, "as if"); tremove(toks, i + 1)
                break
            elseif not than and (r == "jako" or role or not verb and not inf and not ASKS[x] and not (i == 1 and pair.sepAsk)) and x ~= "ze" and x ~= "aj" and x ~= "prvy" and x ~= "prvni" and x ~= "prva" and pw ~= "nieco"
                and (tgetn(toks) > 2 or pair.phrases[nx.key]) then
                local en = "like"
                if pw == "tak" or pw == "taky" or pw == "taka" or pw == "takove" or SAME[pw] and not JUST[pw] then en = "as"
                else
                    for j = 1, i - 1 do
                        local o = strlower(CT.stripAccents(toks[j].orig or ""))
                        if string.find(o, "^prac") or string.find(o, "^sluz") or string.find(o, "^slouz") or string.find(o, "pouzi") or string.find(o, "^vnim")
                           or string.find(o, "defin") or string.find(o, "oznac") or string.find(o, "znam") or string.find(o, "^hra") then en = "as" end
                    end
                    if role then en = "as" end
                    if NOOB[x] then en = "like" end
                end
                if WHO[x] and (not verb or r == "jako" and toks[i + 2] and not (finite(pair, toks[i + 2]) and WHO[x] ~= "him")) then put1(pair, toks, i + 1, WHO[x]) end
                if JUST[pw] then
                    put1(pair, toks, i, pw == "podobne" and "similar to" or pw == "presne" and "exactly like" or "just like"); tremove(toks, i - 1)
                    break
                end
                put1(pair, toks, i, en)
            end
        end
    end
end
function CT.matchPhrases(pair, toks)
    CT.likeWords(pair, toks)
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
