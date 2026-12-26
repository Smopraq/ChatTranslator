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
-- 0.8.48: names (list in Data_senses.lua) stay as typed when they start with
-- a capital letter: "Jake je tu" = "Jake is here", not "what is here". Slovak
-- and Czech endings are taken off: "Jakeovi", "Jakea" = Jake.
local NAMES, NOTNAME = {}, {}
function CT.addNames(list)
    for star, w, ask in CT.gfind(list, "(%*?)(%l+)(%??)") do NAMES[w] = star == "*" and 2 or ask == "?" and 3 or 1 end
end
function CT.addNotNames(list)
    for w in CT.gfind(list, "%l+") do NOTNAME[w] = true end
end
local ENDS = { "ovym", "ovom", "ovho", "ovej", "ovi", "ove", "ova", "ovo", "ovu", "ov", "uv", "em", "om", "ho", "mu", "a", "e", "u", "i" }
local ENDS_A = { "inom", "inym", "inej", "ovi", "ina", "ino", "inu", "iny", "in", "ej", "ou", "o", "u", "y", "e", "i" }
local POSS = { ovym = 1, ovom = 1, ovho = 1, ovej = 1, ove = 1, ova = 1, ovo = 1, ovu = 1, ov = 1, uv = 1,
    inom = 1, inym = 1, inej = 1, ina = 1, ino = 1, inu = 1, iny = 1 }
CT.POSS_END = POSS   -- "in" is left out: too many names end in it
local function nameBase(k)
    if NOTNAME[k] then return nil end
    -- "poznas Mirku" = Mirka, not Mirek
    if string.find(k, "u$") and NAMES[string.sub(k, 1, -2) .. "a"] then return string.sub(k, 1, -2) .. "a", "u" end
    for i = 1, tgetn(ENDS) do
        local n = string.len(k) - string.len(ENDS[i])
        if n >= 3 and string.sub(k, n + 1) == ENDS[i] then
            local b = string.sub(k, 1, n)
            if NAMES[b] and not string.find(b, "a$") then return b, ENDS[i] end
            -- Peter -> Petra, Marek -> Marka
            local c = string.sub(b, 1, -2) .. "e" .. string.sub(b, -1)
            if string.find(b, "[^aeiouy][rlkc]$") and NAMES[c] then return c, ENDS[i] end
        end
    end
    for i = 1, tgetn(ENDS_A) do
        local n = string.len(k) - string.len(ENDS_A[i])
        if n >= 2 and string.sub(k, n + 1) == ENDS_A[i] then
            local b = string.sub(k, 1, n) .. "a"
            if NAMES[b] then return b, ENDS_A[i] end
        end
    end
end
function CT.keepNames(pair, msg, ph)
    CT.objName, CT.datNames, CT.keptName = {}, nil, false
    if not string.find(msg, "%l") then return msg end   -- ALL CAPITALS
    local pos, out = 1, ""
    while true do
        local s, e = string.find(msg, "[%w'\128-\255]+", pos)
        if not s then break end
        local w = string.sub(msg, s, e)
        local r = w
        if string.find(w, "^[%u\195\196\197]") and string.find(w, "%l") and string.len(w) >= 3
           and string.sub(msg, s - 1, s - 1) ~= "|" then
            local k = CT.stripAccents(CT.lower(w))
            -- an accented small letter first is no capital
            local cap = CT.lower(w) ~= w and string.sub(CT.lower(w), 1, 2) ~= string.sub(w, 1, 2)
            local first = not string.find(string.sub(msg, 1, s - 1), "[%w,\128-\255][^%w%.!%?:]*$")
            if cap and not string.find(k, "[^%l]") then
                -- Teď, Měl, Jaké: typed with its accent it is the Czech word
                local isWord = pair.phrases[k] or pair.expand[k] or pair.fallback and pair.fallback[k]
                    or pair.fallbackCz and pair.fallbackCz[k]
                if NAMES[k] and not (first and (NAMES[k] == 2 or NAMES[k] == 3 and string.find(msg, "?", 1, true) and string.sub(msg, e + 1, e + 1) ~= ","))
                   and not (isWord and string.find(w, "[\128-\255]")) then
                    r = ph(w); CT.keptName = true
                elseif not NAMES[k] and string.len(k) >= 4 and not (pair.phrases[k] or pair.expand[k] or first and isWord) then
                    local b, en = nameBase(k)
                    if b then
                        -- the typed letters where they are the name's own
                        local shown = string.upper(string.sub(b, 1, 1)) .. string.sub(b, 2)
                        if string.sub(k, 1, string.len(b)) == b and not string.find(w, "[\128-\255]") then shown = string.sub(w, 1, string.len(b)) end
                        -- "Jakeova sestra" = Jake's sister; "pani Gilbertova", "Monica
                        -- Gilbertova", "Gilbertová" = a family name
                        local own = POSS[en] and string.find(msg, "^ +[%l\128-\255]", e + 1) and not string.find(w, "\195[\161\169\186\189][^\128-\255]*$")
                            and not string.find(string.sub(msg, 1, s - 1), "%u[%l\128-\255]+ $")
                            and not string.find(CT.stripAccents(CT.lower(string.sub(msg, 1, s - 1))), "pani $")
                        r = ph(own and shown .. "'s" or shown); CT.keptName = true
                        -- not the form of a subject: "zabil Jakea" = he killed Jake
                        if not POSS[en] then
                            local _, _, key = string.find(r, "(ctph%d+)")
                            if key then CT.objName[key] = true end
                            if en == "ovi" or en == "om" or en == "em" then CT.keptName = 2 end
                            if en == "ovi" then CT.datNames = CT.datNames or {}; CT.datNames[shown] = true end
                        end
                    end
                end
            end
        end
        out = out .. string.sub(msg, pos, s - 1) .. r
        pos = e + 1
    end
    return out .. string.sub(msg, pos)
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
            -- "Petra je chora" = Petra is sick, not "Petra she's sick"
            if e and i > 1 and string.find(w[i - 1], "^ctph%d") and (string.find(e, "^s?he['% ]") or string.find(e, "^it['% ]") or string.find(e, "^they['% ]")) then e = nil end
            if e then
                if CT.PHLOG then CT.PHLOG(key) end
                pair.phrases["\2" .. key] = e
                toks[i] = { key = "\2" .. key, phrase = true, idiom = true, src = m == 1 and key or nil, pnoun = m > 1 and CT.phraseNoun("\2" .. key, e) or nil }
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

-- After "of" these stand without "the": a glass of water, a lack of time
-- (counted in the English side of OpenSubtitles). Read by CT.markOf.
CT.noThe = " " .. table.concat({
    "ability abraham absence abuse accomplishment achievement acid acquisition acting action activity adam adjustment admiration admission adrenaline adultery adventure adversity advertising advice affection afghanistan africa again age aggedor aggression agriculture air alaska alcatraz alchemy alcohol ale alignment allah allegiance amber ambition america ammo ammonia ammunition amnesia amusement anarchy ancef anger anguish animal anna another anxiety any anybody anyone anything apollo apologizing apology appeal applause appreciation approval april arabia aragon arc architecture argument argyll arizona armor armour arrangement arrest arrival art arthur ascension ash asia asking asphyxiation aspirin assault assistance atonement atropine attack attention attitude attorney attraction august australia austria authority autumn awesome awkward babel babylon bacon bacteria bad baggage ",
    "bajor balance baltimore bankruptcy barley baseball basketball battle beautiful beauty bed beef beer before behavior behaviour being belief ben berlin betrayal big biology birth bitter black blackmail bleach blood bloodshed bob bobby boe bone booze bordeaux boredom boring boston bother bourbon boxing brandy bravery brazil bread breakdown breakfast breath bringing britain broadway brooklyn brown buckingham buddha buffalo bug bullshit burgundy busy butter cabbage caesar cain cairo cake calcutta california call calling calm camelot canada cancer candy canterbury capital capitalism capt cardassia cardboard care cargo caring cash cattle cause caution caviar cawdor celebration celibacy cement cereal champagne change chap charcoal charge charity charlie charm chastity cheating cheese chemo chicago chicken childhood children china chivalry chocolate choice cholera christ christendom ",
    "christianity chudomo cider cinema cinnamon circulation circumstance civilisation civilization clarity clay cleaning cloth clothing coal cocaine cocoa code coffee cognac coke cold collapse college color colorado colour combat comedy comfort coming command commendation commerce commission commitment communicating communication communism compassion compensation competition complaining complicated compromise concentration concern concrete condition conduct confidence confidentiality conflict confusion connection conquest conscience consent consequence consideration conspiracy contact contamination context contract control convenience conversation cooking cool cooperation corn corruption cotton counsel courage courtesy cover cowardice crack crap crazy cream creation credit creepy crete cruelty crying cuba culture curiosity cute cyanide dad daddy damage dancing danger data date ",
    "david dawn daylight dealing death debt decay decency deception decision decomposition deduction defeat defence defense degree democracy denial denmark departure depression descent design desire despair desperation destiny destruction detail detention detroit devotion dialogue did difference different difficulty dignity dinner diplomacy direction dirt disaster disbelief discipline discovery discretion discussion disguise disgust disrespect distance divorce dna do dodge doing dom doncaster doom dope dough down dr drama drink drinking driving drowning dust duty dying dynamite early ecstasy eden edinburgh education efficiency effort egypt eight either electricity elegance elimination elizabeth embarrassing embarrassment emergency emotion employment encouragement energy engagement engineering england english enlightenment entertainment enthusiasm entry envy epi equipment error ",
    "escape escaping espionage eternity etiquette europe everybody everyone everything evidence evil evolution exchange excitement exciting excrement execution exercise exhaustion exile existence experience expertise explaining explanation exploration exposure expression extinction fabric fact failure faith falling fame familiar fancy fantasy fashion fast fat fate fatigue favor fear february feeling feet fella fellow fever fiction fighting figured filth finance finding finland fire firepower fish fishing five flame flattery flesh flight florence florida flour fluid flying fog food footage football force forgetting form formaldehyde fortune four france frank frankenstein fraud freedom friendship fright fruit frustration ftl fucking fuel fun funny fur furniture gal galilee gallifrey gambling garbage garlic gasoline gaul gay gear generosity gentlemen geography george georgia german ",
    "germany getting gibraltar gin giving glad glory glue go god going gold golf gondor good goodwill gossip got grace graffiti grain grandeur grandpa gratitude gravity gray grease great greece greed green greeting grief grit growth guilt guilty gum gunfire gunpowder habit had hair ham hamlet happened happy hard hardware harlem harm harmony harry harvard hate hatred have having hawaii hay healing health hearing heart heat heaven heavy hell help helping henry heresy herne heroin heroism herself hiding himself history hitler hollywood home homework homicide honesty honey honor honour hooey hope hoping horror hospitality hostility hot humanity humankind humiliation humility humor humour hundred hunger hungry hunting hurt hyperspace hysteria ice iceland identification identity ignorance illusion imagination immortality impact importance important imprisonment income independence ",
    "india industry infection influence information iniquity injury injustice ink innocence inquiry insanity inspiration instinct insurance integrity intellect intelligence intent interest interesting interference interfering interpretation intimacy intrigue introduction invention invisibility iowa iran iraq ireland iron ironic irony isaac islam isolation israel italy ithaca itself ivanhoe jack jail jamaica jane japan java jealousy jelly jericho jerusalem jessie jewellery jewelry joe john joint journalism joy judea judgement judgment juice julia july june junk jupiter justice keeping kent ketchup kidnapping killing kin kingsbridge knocking knowing knowledge kobol korea labor labour lading lager lamb lancre land language laputa lard late latinum laughter laundry laura lavender lead leadership learning leather leaving leisure lemon lemonade lenin letting lettuce leukemia liberation ",
    "liberty lice life light lightning like liquor listening literature living locksley logic london lonely look looking loot losing lost louisiana love loving loxley loyalty lt luck luggage lunch lust luxury lying machinery mad madrid magic mail makeup making malaria malfunction mama manhattan manhood mankind manpower manslaughter manure many marble march marijuana marketing marriage marrying mary maryland material matrimony maturity max may meaning meat medication medicine memory men merchandise mercury mercy merit metal mexico miami mice michael midnight mike milan milk minbari mind mischief misery missouri mistake modesty mogh mom money montferrat mood morality mordor moria mormon morphine mortality moscow mossad motion motive mourning mouth movement moving mr mt muck mud murder muscle music mustard mutiny myself mystery nature navarre nazareth necessity need neglect negligence ",
    "negotiation nerve new newt next nice nick nine nobility nobody noise nonsense normal norway note nothing notice nourishment november novgorod now nowhere nut obedience obligation oblivion observation october odd ohio oil oklahoma old omega omission opinion opium opportunity oppression orbit orden order oregon origin orion ownership oxygen oz pace pain paint panic paper paperwork paradise paranoia parliament parole passage passion patience patriotism paul paying payment peace pearl peladon penicillin pennsylvania perception perfection perfume perjury persecution persia personal personality personnel perspective persuasion pete peter petrol peyrac pharaoh phase philadelphia philosophy phrase pie pity pizza planning plasma plastic playing pleasure plenty pneumonia pocket poetry poison poisoning poker poland police policy polish poo popcorn pork porn port portugal ",
    "poseidon position possession possibility pot potential poverty powder power practice prague praise prayer pregnancy preparation pressure prestige pretending pretty prey pride principle print prison privacy private privilege probability production profit promise promotion proof propaganda property prophecy proportion prosperity protection protein protest protocol prussia psychiatry psychology publicity pull punishment punk purgatory purity purpose pussy putting quality questioning quiet ra racing radiation radio radioactivity rage ragnarok rambo range rank rape rau reach reading reality reasoning rebellion rebirth reckoning recognition recommendation record recording recovery red redemption reference regret rehab rejection relativity relaxation release relief religion remorse repair rescue research residence resignation respect responsibility retirement retribution returning ",
    "revelation revenge revenue rhythm rice richmond right rock rohan romance romania romantic rome rough routine royalty rubber rubbish rubble rum running russia ruth rye sabotage sacrifice sad safety saigon sake sale saline salmon salt salvation sam sand sanitation sanity sarah satan satisfaction sausage saying scared scary scenery schedule school science scotch scotland scrabble screaming scrimmage scum searching seattle secrecy security seduction seeing seizure semen sense separation service seven sex sexy shakespeare shame shanghai shaolin shape sharing sheba sheep sherry sherwood shit shopping short shrapnel sicily sick sight sign silence silk silly silver sin singing sitting six skill skin slavery sleep sleeping slime slow small smell smoke snow soap soccer socialism society soda solidarity solitude solomon some somebody someone something sorrow sound soup space spaghetti ",
    "spain sparta speaking special speculation speech speed spell sperm spirit spit spite spooky sport spring springfield st staff starfleet starvation state static staying steak stealing steam steel step stock storage stormhold strain strange strategy straw strength string stuck study studying stuff stupid stupidity style substance succession suffering suffolk sugar suicide sunlight sunshine superstition supply support surgery surprise surprised surrender surveillance survival surviving suspicion sweat sweden sweet sympathy sync syria tail taking talent talk talking tango tape taste tb tea technique technology teeth television telling temper temptation ten tension tequila territory terror terrorism testing testosterone thee theft therapy think thinking thirst thought thunder tibet time timing tin tired toast tobacco today tokyo tolerance tom tomorrow tonight toothpaste torture ",
    "touch tough town track tradition traffic tragedy training transformation transport transportation trap trash trauma travel traveling treachery treason treatment trick triumph trouble troy truce trust truth trying tuna tune turkey turn twelve tyranny uncertainty understanding underwear uniform unity up urgency urine use using valium valor valour value vampirism vandalism vanity vengeance venice venue vice victory vienna vietnam view violence virginia virtue vision vodka voice vomit voodoo voyager vulcan waiting walking wandering want wanted wanting war warfare warning warp washington waste watching water wax wealth weather wedlock weed weight weird welcome wellington went whack whatever wheat whether whiskey whisky white why wight wind wine winning winter wire wisdom wish wit witchcraft woe women wonder wool work working worry worship wrath wrestling writing wrong xena ",
    "ya yesterday yet yetaxa york yourself youse youth yugoslavia zion ",
})

-- English word order in longer lines, after everything else (0.8.47).
local MODAL = wset("can could should must will may might can't couldn't shouldn't mustn't won't would wouldn't")
local PRON = wset("i you he she it we they who what which that there to not have be cannot time chance way right reason")
local SLOW = wset("so now also always never only just not still really too then maybe probably finally again even already either soon often")
local PREPS = wset("in on at from to with of for by about under over after before into near through without")
local LEAD = wset("everything anything nothing something all things thing it is was that know tell told me us him them show see understand about on for of place spot spots places exactly")
local function pastOfBase(v) return v == "be" and "was" or CT._enPast and CT._enPast(v) end
-- "would" + base form from a past form: "united" -> "would unite"
local function wouldOf(v)
    if v == "was" or v == "were" then return "would be" elseif v == "wasn't" or v == "weren't" then return "wouldn't be" end
    if v == "could" or v == "would" then return v end
    local b = CT.englishBase and CT.englishBase[v]
    return b and "would " .. b
end
function CT.longEnglish(s, msg)
    -- "daj to Jakeovi" = give it to Jake
    if CT.datNames and string.find(s, " it ", 1, true) then
        for w in pairs(CT.datNames) do s = string.gsub(s, " it " .. w .. "", " it to " .. w) end
    end
    local ask = string.find(s, "?", 1, true) or string.find(msg, "?", 1, true)
    local E = CT.englishSets(CT.pairs["sk-en"])
    -- "moj brat spi" typed without accents = my brother is sleeping
    s = strgsub(s, "^([MYHOT][yohu][%a]* %l+) sleep([%.!]*)$", function(a, e)
        local _, _, d, w = strfind(a, "^(%a+) (%l+)$")
        if (d == "My" or d == "Your" or d == "Our" or d == "His") and not E.plural[w] then return a .. " is sleeping" .. e end
        return a .. " sleep" .. e
    end)
    -- "how much things" = how many things
    if strfind(s, "ow much ", 1, true) then
        s = strgsub(s, "(ow) much (%l+)", function(h, w)
            if w == "people" or not string.find(" costs takes gives helps hurts means weighs needs wants does goes lasts sells loves likes works plays ", " " .. w .. " ", 1, true) and E.plural[w] and not E.noun[w] and w ~= "news" then return h .. " many " .. w end
            return h .. " much " .. w
        end)
    end
    s = strgsub(s, "ow many (%l+) there is%?", "ow many %1 are there?")
    -- "the preschool ones children" = the preschool children
    if strfind(s, " ones? ") then
        s = strgsub(s, "([Tt]he %a+)( ones?) ([\1%a]%a*)", function(a, o, n)
            if strsub(n, 1, 1) == "\1" or E.noun[n] or E.plural[n] then return a .. " " .. n end
            return a .. o .. " " .. n
        end)
    end
    -- "carbs can person to kill" = can kill a person
    if strfind(s, " to ", 1, true) then
        for w in CT.gfind(s, "%S+") do
            if MODAL[w] or strfind(w, "'ll$") then
                local a, b, x, v = strfind(s, " " .. w .. " (%l[%l' ]-) to (%l+)", 1)
                if a and E.verb[v] and not (CT.englishBase[v] and CT.englishBase[v] ~= v) then
                    local _, sp = strgsub(x, " ", " ")
                    local _, _, first = strfind(x, "^(%S+)")
                    local ok, slow = sp <= 2 and (SLOW[first] or not E.verb[first]), true
                    for y in CT.gfind(x, "%S+") do
                        if PRON[y] or MODAL[y] then ok = false end
                        if not (SLOW[y] or strfind(y, "ly$")) then slow = false end
                        if E.verb[y] and not E.noun[y] and not SLOW[y] then ok = false end
                    end
                    if ok then
                        s = strsub(s, 1, a) .. w .. " " .. (slow and x .. " " .. v or v .. " " .. x) .. strsub(s, b + 1)
                    end
                end
            end
        end
    end
    -- "thoughts, which they shape our look" = which shape our look
    if strfind(s, " they ", 1, true) then
        s = strgsub(s, "(%a*)(,? )who they (%a+)", "%1%2who %3")
        s = strgsub(s, "(%a*)(,? )which they (%a+ %S+ %S+)", function(p, c, r)
            if PREPS[p] or strfind(r, "^%a+ to ") then return p .. c .. "which they " .. r end
            return p .. c .. "which " .. r
        end)
    end
    -- "two lines <by> united" = would unite: the "by" of "would" was left over
    if strfind(s, "\1by\2", 1, true) then
        local a, b = strfind(s, " ?\1by\2")
        local rest = strsub(s, b + 1)
        local pre, v, tail
        for n = 0, 2 do
            local _, _, x, y, z = strfind(rest, "^" .. (n == 0 and "( ?)" or n == 1 and "( [%a']+) " or "( [%a']+ [%a']+) ") .. "([%a']+)(.*)$")
            if y then
                x = n == 0 and "" or x
                if y == "didn't" then
                    pre, v, tail = x, "wouldn't", z
                elseif wouldOf(y) then pre, v, tail = x, wouldOf(y), z end
                if v then break end
            end
        end
        if v then s = strsub(s, 1, a - 1) .. pre .. " " .. v .. tail end
    end
    if not ask then
        s = strgsub(s, "^Are it ", "They are "); s = strgsub(s, "^Were it ", "They were ")
        s = strgsub(s, " and are it ", " and they are ")
        -- "forget everything, what did I tell you" = everything I told you
        if strfind(s, " wh%a+ %a+ %a+ ") then
            s = strgsub(s, "(%a+)(,?) (wh%a+) (%a+) (%a+) (%a+)", function(p, c, w, x, who, v)
                local q = strlower(who)
                if (w == "what" or w == "where") and LEAD[strlower(p)] and (q == "i" or q == "you" or q == "he" or q == "she" or q == "we" or q == "they") then
                    if x == "did" then
                        local d = pastOfBase(v)
                        if d then return p .. " " .. w .. " " .. who .. " " .. d end
                    elseif x == "do" or x == "can" or x == "could" or x == "will" or x == "should" or x == "am" or x == "are" then
                        if x == "do" then x = "" else x = x .. " " end
                        return p .. " " .. w .. " " .. who .. " " .. x .. v
                    end
                end
                return p .. (c or "") .. " " .. w .. " " .. x .. " " .. who .. " " .. v
            end)
        end
        for w in CT.gfind("verything nything othing omething", "%S+") do s = strgsub(s, "(" .. w .. ") what ([IYyhstw][ouehy]*[yu]?) ", "%1 %2 ") end
    end
    return s
end
