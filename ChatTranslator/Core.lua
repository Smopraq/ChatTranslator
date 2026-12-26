-- ChatTranslator: Core.lua
-- Pure translation logic. No WoW API calls in this file, so it can be
-- tested outside the game. Written for Lua 5.0 (WoW 1.12.1):
-- no '#', no string.match/gmatch, no select(), no '...' varargs.

ChatTranslator = ChatTranslator or {}
local CT = ChatTranslator

CT.pairs = CT.pairs or {}          -- registered language pairs, by id
CT.shared = CT.shared or {}        -- language-neutral data (dungeons, etc.)
CT.MAX_PHRASE = 7                  -- longest phrase (in words) we look up

---------------------------------------------------------------------------
-- Small helpers
---------------------------------------------------------------------------

local strfind, strsub, strgsub, strlower, strupper, strlen =
      string.find, string.sub, string.gsub, string.lower, string.upper, string.len
local tinsert, tgetn, tconcat = table.insert, CT.getn or table.getn, table.concat
local tremove = table.remove
local gfind = CT.gfind or string.gfind  -- see Compat.lua

-- Lower-case ASCII, plus Latin-1 capitals encoded as UTF-8 (C3 80..C3 9E).
function CT.lower(s)
    s = strlower(s)
    s = strgsub(s, "\195([\128-\158])", function(c)
        local b = string.byte(c)
        if b == 151 then return "\195" .. c end -- multiplication sign
        return "\195" .. string.char(b + 32)
    end)
    return s
end

-- Remove Slovak/Czech accents (for clients whose font lacks the glyphs).
local ACCENTS = {
    ["á"]="a", ["ä"]="a", ["č"]="c", ["ď"]="d", ["é"]="e", ["ě"]="e",
    ["í"]="i", ["ĺ"]="l", ["ľ"]="l", ["ň"]="n", ["ó"]="o", ["ô"]="o",
    ["ŕ"]="r", ["ř"]="r", ["š"]="s", ["ť"]="t", ["ú"]="u", ["ů"]="u",
    ["ý"]="y", ["ž"]="z",
    ["Á"]="A", ["Ä"]="A", ["Č"]="C", ["Ď"]="D", ["É"]="E", ["Ě"]="E",
    ["Í"]="I", ["Ĺ"]="L", ["Ľ"]="L", ["Ň"]="N", ["Ó"]="O", ["Ô"]="O",
    ["Ŕ"]="R", ["Ř"]="R", ["Š"]="S", ["Ť"]="T", ["Ú"]="U", ["Ů"]="U",
    ["Ý"]="Y", ["Ž"]="Z",
}
function CT.stripAccents(s)
    return (strgsub(s, "[\195-\197][\128-\191]", function(c)
        return ACCENTS[c] or c
    end))
end

local function isNumber(k)
    return strfind(k, "^%d+$") ~= nil
end

local function isPlaceholder(k, subject)
    -- 0.8.48: "Jakea" is Jake, but never the one who does it
    if subject and CT.objName and CT.objName[k] then return false end
    return strfind(k, "^ctph%d+$") ~= nil
end

---------------------------------------------------------------------------
-- Tokenizing
---------------------------------------------------------------------------

-- "character" / "characters": the same word, the Slovak reading stays
local function pluralOnly(a, b)
    if type(a) ~= "string" or type(b) ~= "string" then return false end
    return a == b .. "s" or b == a .. "s" or a == b .. "es" or b == a .. "es"
end

-- on a Czech line the verb tables read Czech first; a word that was
-- rewritten into Slovak (zpátky -> späť) keeps the Slovak reading
local function VK(pair, t)
    -- 0.8.35: "ma" read as "me" (see CT.markTwins) is no verb
    if t.nov then return nil end
    -- a word read as typed with its accents (see accExact)
    if t.acc and pair.verbKind[t.acc] then return pair.verbKind[t.acc] end
    if t.exp and pair.baseVerbKind then return pair.baseVerbKind[t.key] end
    return pair.verbKind[t.key]
end
local function INF(pair, t)
    if t.exp and pair.baseInfinitive then return pair.baseInfinitive[t.key] end
    return pair.infinitive[t.key]
end

-- Split text into raw word tokens. Letters, digits, apostrophes and any
-- UTF-8 byte count as word characters.
local function rawWords(text)
    local out = {}
    -- "auricula-judae" stays one word here; CT.tokenize decides whether to split it
    for w in gfind(text, "[%w'\128-\255%-]+") do
        w = strgsub(strgsub(w, "^%-+", ""), "%-+$", "")
        if w ~= "" then tinsert(out, w) end
    end
    return out
end

-- Normalize one word into lookup keys, applying the pair's "expand" rules
-- (contractions, slang, "lf2m" -> "lf 2 m"). Returns a list of keys.
local expandWordImpl
expandWordImpl = function(pair, w)
    local k
    if pair.foldAccents then
        -- Slovak players often type without accents: match both ways
        k = CT.lower(CT.stripAccents(w))
    else
        k = CT.lower(w)
    end
    k = strgsub(k, "^'+", "")
    k = strgsub(k, "'+$", "")
    if k == "" then return {} end
    local rep = pair.expand and pair.expand[k]
    if not rep then
        -- pattern rules, e.g. {"^lf(%d+)m$", "lf %1 m"}
        local rules = pair.expandPatterns
        if rules then
            for i = 1, tgetn(rules) do
                local r = rules[i]
                if strfind(k, r[1]) then
                    rep = strgsub(k, r[1], r[2])
                    break
                end
            end
        end
    end
    local out = {}
    if rep then
        if pair.foldAccents then rep = CT.lower(CT.stripAccents(rep)) end
        for w2 in gfind(rep, "%S+") do
            tinsert(out, w2)
        end
    else
        tinsert(out, (strgsub(k, "'", "")))
    end
    return out
end

-- The word itself, lower-cased (and accent-folded), before any expand
-- rule. Weak words are looked up by this, so that "pls" (weak, English
-- too) does not make "prosím" weak.
local function rawKey(pair, w)
    local k = CT.lower(w)
    if pair.foldAccents then k = CT.lower(CT.stripAccents(w)) end
    k = strgsub(k, "^'+", "")
    k = strgsub(k, "'+$", "")
    return k
end

-- Tokens: list of { key = lookup key, orig = original text or nil }.
-- orig is kept only when one input word maps to exactly one key, so
-- unknown words (player names etc.) are echoed back unchanged.
-- 0.8.19: forms the word lists do not hold: the converb ("stojac",
-- "čakajúc", "robiac" = standing, waiting, doing; made from the 3rd person
-- plural) and a passive participle on its own ("nesený" = carried)
local ING_DBL = " sit run stop get put swim begin cut shop win plan let set hit dig "
function CT.unknownForm(pair, k, known)
    local base = nil
    if strfind(k, "iac$") or strfind(k, "uc$") or strfind(k, "ac$") then base = strsub(k, 1, -2) end
    if base and strlen(base) > 2 and known(base) then
        local v = pair.phrases[base] or (pair.basePhrases and pair.basePhrases[base])
        if type(v) == "string" and (pair.verbKind[base] == 6 or strfind(v, "^they")) then
            v = strgsub(v, "^they're ", "")
            v = strgsub(v, "^they ", "")
            local _, _, w = strfind(v, "^(%a+)$")
            if w then
                if strfind(w, "ing$") then return w end
                if strfind(w, "ie$") then return strsub(w, 1, -3) .. "ying" end
                if strfind(w, "[^e]e$") then return strsub(w, 1, -2) .. "ing" end
                if strfind(ING_DBL, " " .. w .. " ", 1, true) then return w .. strsub(w, -1) .. "ing" end
                return w .. "ing"
            end
        end
    end
    local L = pair.lemmas
    if L and L.sk and L.sk.pp and strfind(k, "[nt][yaeio]$") then
        local c = strsub(k, 1, -2) .. "y"
        local en = L.sk.pp[c] or (L.cs and L.cs.pp and L.cs.pp[c])
        if en and not strfind(en, " ") then return en end
    end
end

function CT.tokenize(pair, text)
    local toks = {}
    local raw = rawWords(text)
    local words = {}
    for i = 1, tgetn(raw) do
        local w = raw[i]
        if strfind(w, "-", 1, true) then
            -- a hyphenated word is split unless no part of it is known (then it
            -- is a name or a Latin word: echoed as typed, hyphen and all)
            local parts, anyKnown = {}, false
            for part in gfind(w, "[^%-]+") do
                tinsert(parts, part)
                local k = rawKey(pair, part)
                if (pair.phrases and pair.phrases[k]) or (pair.expand and pair.expand[k])
                   or (pair.fallback and pair.fallback[k]) or isNumber(k) then anyKnown = true end
            end
            if anyKnown or not pair.phrases then
                for j = 1, tgetn(parts) do tinsert(words, parts[j]) end
            else
                tinsert(words, w)
            end
        else
            tinsert(words, w)
        end
    end
    for i = 1, tgetn(words) do
        local keys = expandWordImpl(pair, words[i])
        local n = tgetn(keys)
        -- 0.8.12: colloquial Czech "we" forms drop the last e: pojedem,
        -- budem, můžem = pojedeme, budeme, můžeme. Used when the word is
        -- not known otherwise (or on a Czech line, where "budem" is not
        -- Slovak "I will be")
        -- 0.8.17: ý / í typed the wrong way ("blýžim" = blížim, "mislim" =
        -- myslím): an unknown word is read with y and i swapped when that
        -- spelling is a known word
        if pair.inLine and n == 1 and strlen(keys[1]) > 3 and pair.phrases[keys[1]] == nil and pair.verbKind[keys[1]] == nil
           and not (pair.fallback and pair.fallback[keys[1]]) and not (pair.enWords and pair.enWords[keys[1]]) then
            local k = keys[1]
            local function known(v)
                if pair.phrases[v] ~= nil or pair.verbKind[v] ~= nil or (pair.fallback and pair.fallback[v])
                   or (pair.fallbackCz and pair.fallbackCz[v]) then return true end
                if CT.Analyze and pair.lemmas and CT.Analyze(pair, v) then return pair.phrases[v] ~= nil or (pair.basePhrases and pair.basePhrases[v] ~= nil) end
            end
            local cands = {}
            if strfind(k, "y") then tinsert(cands, (strgsub(k, "y", "i"))) end
            -- each i on its own (mislim -> myslim)
            local pos = 1
            while tgetn(cands) < 4 do
                local a = strfind(k, "i", pos, true)
                if not a then break end
                tinsert(cands, strsub(k, 1, a - 1) .. "y" .. strsub(k, a + 1))
                pos = a + 1
            end
            -- not when the word as typed is a form the dictionary knows
            if not known(k) and not (pair.fallbackCz and pair.fallbackCz[k]) then
                for c = 1, tgetn(cands) do
                    if known(cands[c]) then keys = { cands[c] }; break end
                end
                -- 0.8.19: "čakajúc" = waiting, "nesený" = carried
                if keys[1] == k then
                    local v = CT.unknownForm(pair, k, known)
                    if v then pair.phrases["\3w:" .. v] = v; keys = { "\3w:" .. v }; pair.wraw = k end
                end
            end
        end
        local pw = words[i - 1] and rawKey(pair, words[i - 1])
        if pair.inLine and n == 1 and strfind(keys[1], "em$") and strlen(keys[1]) > 4
           and not (pw and strfind(" s se so za pod nad pred mezi medzi ", " " .. pw .. " ", 1, true)) then
            local k = keys[1]
            local vk = pair.verbKind[k]
            -- only a word typed as it is (not a Czech word read the Slovak
            -- way: nerozumím -> nerozumiem); "budem" is Slovak "I will be"
            -- except on a Czech line
            if k == rawKey(pair, words[i]) and ((pair.phrases[k] == nil and vk == nil) or (pair.czLine and k == "budem")) then
                local ck = expandWordImpl(pair, words[i] .. "e")
                local c = tgetn(ck) == 1 and ck[1]
                if c and pair.phrases[c] == nil and CT.Analyze and pair.lemmas then CT.Analyze(pair, c) end
                local ph = c and pair.phrases[c]
                if c and (pair.verbKind[c] == 4 or (type(ph) == "string" and (strfind(ph, "^we ") or strfind(ph, "^let's ")))) then
                    keys = ck
                end
            end
        end
        for j = 1, n do
            local orig = nil
            local weak = pair.weak and pair.weak[keys[j]] or false
            if n == 1 then
                orig = words[i]
                weak = weak or (pair.weak and pair.weak[rawKey(pair, words[i])]) or false
            end
            tinsert(toks, { key = keys[j], orig = orig or keys[j], weak = weak,
                            exp = (n > 1 or keys[j] ~= rawKey(pair, words[i])) or nil,
                            wraw = n == 1 and pair.wraw or nil })   -- 0.8.26: key before unknownForm, for idioms
        end
        pair.wraw = nil
    end
    return toks
end

---------------------------------------------------------------------------
-- Dictionary preparation (normalizes keys written by hand in data files)
---------------------------------------------------------------------------

local function keyOf(pair, text)
    local toks = CT.tokenize(pair, text)
    local ks = {}
    for i = 1, tgetn(toks) do ks[i] = toks[i].key end
    return tconcat(ks, " "), tgetn(ks)
end

local function normalizeTable(pair, src)
    local dst, from, maxn = {}, {}, 1
    for k, v in pairs(src) do
        local nk, n = keyOf(pair, k)
        if nk ~= "" then
            -- two keys can become the same once accents are folded
            -- (má / ma): pick one by a fixed rule, never by table order
            local o = from[nk]
            if not o or strlen(k) < strlen(o) or (strlen(k) == strlen(o) and k < o) then
                dst[nk] = v
                from[nk] = k
            end
            if n > maxn then maxn = n end
        end
    end
    return dst, maxn
end

-- Compile template strings into token lists.
-- Syntax: literal words, <slot> placeholders, (word) = optional literal.
local function compileTemplate(pair, src, dst)
    local parts = {}
    for piece in gfind(src, "%S+") do
        local _, _, slot = strfind(piece, "^<(%a+)>$")
        local _, _, opt = strfind(piece, "^%((.+)%)$")
        if slot then
            tinsert(parts, { slot = slot })
        elseif opt then
            local toks = CT.tokenize(pair, opt)
            for i = 1, tgetn(toks) do
                tinsert(parts, { lit = toks[i].key, optional = true })
            end
        else
            local toks = CT.tokenize(pair, piece)
            for i = 1, tgetn(toks) do
                tinsert(parts, { lit = toks[i].key })
            end
        end
    end
    return { parts = parts, out = dst, src = src }
end

-- see accExact in RegisterPair
function CT.AccExact(pair, P, k, v)
    if strfind(k, " ") or not strfind(k, "[\128-\255]") then return end
    local fk = keyOf(pair, k)
    if P[fk] ~= nil and P[fk] ~= v then
        local ak = "\3" .. k
        P[ak] = v
        pair.verbKind[ak] = "imp"
        pair.accExact = pair.accExact or {}
        pair.accExact[k] = ak
    end
end

function CT.RegisterPair(def)
    local pair = def
    pair.expand = pair.expand or {}
    -- expand keys are matched against lower-cased words with apostrophes
    local ex = {}
    for k, v in pairs(pair.expand) do
        -- never assign to k itself: in Lua 5.0 that breaks pairs() and
        -- loops forever (this froze the loading screen in 0.2.0)
        local nk = k
        if pair.foldAccents then nk = CT.stripAccents(nk) end
        ex[CT.lower(nk)] = v
    end
    pair.expand = ex

    local rawPhrases = def.phrases or {}

    -- Which words belong to only one of Slovak and Czech (langOf: 1 = only
    -- Slovak, 2 = only Czech). Used to tag a translation with the language
    -- it came from (CT.SourceLang). Data_lang.lua holds the lists:
    --   sk / cz: words common in one language and absent from the 50,000
    --            most common words of the other (FrequencyWords lists)
    --   both:    words of both lists, never counted
    -- Words of this addon's own lists that neither frequency list has are
    -- added: hand-made Slovak-only (CT.slovakOnly) and Czech-only words
    -- (Data_csSK.lua), unless a Slovak list of this addon has them too.
    local LW = CT.langWords
    if LW and CT.czech and CT.czech[pair.id] then
        local lo = {}
        local seen = {}
        for w in gfind(LW.both or "", "%S+") do seen[rawKey(pair, w)] = true end
        for w in gfind(LW.sk or "", "%S+") do local k = rawKey(pair, w); seen[k] = true; lo[k] = 1 end
        for w in gfind(LW.cz or "", "%S+") do local k = rawKey(pair, w); seen[k] = true; lo[k] = 2 end
        local function mark(list, v)
            for k in pairs(list or {}) do
                if not strfind(k, " ") then
                    local rk = rawKey(pair, k)
                    if not seen[rk] then
                        local cur = lo[rk]
                        if cur == nil then lo[rk] = v elseif cur ~= v then lo[rk] = 3 end
                    end
                end
            end
        end
        mark(CT.slovakOnly, 1)
        mark(CT.extraExpand and CT.extraExpand[pair.id], 2)
        mark(CT.czechOnlyExpand and CT.czechOnlyExpand[pair.id], 2)
        -- a Czech form that the Slovak lists also have is not Czech-only
        local function unmark(list)
            for k in pairs(list or {}) do
                if not strfind(k, " ") then
                    local rk = rawKey(pair, k)
                    if not seen[rk] and lo[rk] == 2 then lo[rk] = 3 end
                end
            end
        end
        unmark(rawPhrases)
        unmark(CT.generated and CT.generated[pair.id])
        unmark(CT.fallback and CT.fallback[pair.id])
        local keep = {}
        for k, v in pairs(lo) do if v ~= 3 then keep[k] = v end end
        pair.langOf = keep
        -- English words (Data_lang.lua en / enmix): 1 = clearly English,
        -- 2 = about as common in Slovak or Czech (to, a, no). CT.EnglishLine
        pair.enWords = {}
        for w in gfind(LW.enmix or "", "%S+") do pair.enWords[rawKey(pair, w)] = 2 end
        for w in gfind(LW.en or "", "%S+") do pair.enWords[rawKey(pair, w)] = 1 end
        CT.langWords = nil
    end
    -- extra spellings from other files (Data_csSK.lua: Czech -> Slovak).
    -- Never used for a word this language already has, and the result is
    -- passed through this pair's own expand rules once.
    -- Czech words of the Czech -> Slovak list (jsem, kdo, potřebuju ...)
    -- mark a line as Czech; so do the letters ř ě ů
    pair.czechSignal = {}
    pair.czechOnlyWords = {}   -- Czech forms Slovak does not have
    local extra = CT.extraExpand and CT.extraExpand[pair.id]
    if extra then
        local function fk(w)
            local k = CT.lower(w)
            if pair.foldAccents then k = CT.lower(CT.stripAccents(w)) end
            return k
        end
        local own = {}
        for k in pairs(rawPhrases) do if not strfind(k, " ") then own[fk(k)] = true end end
        local gen0 = CT.generated and CT.generated[pair.id] or {}
        for k in pairs(gen0) do if not strfind(k, " ") then own[fk(k)] = true end end
        local function conv(v)
            local parts = {}
            for w2 in gfind(v, "%S+") do
                tinsert(parts, ex[fk(w2)] or w2)
            end
            return tconcat(parts, " ")
        end
        pair.czechExpand = {}
        for k, v in pairs(extra) do
            local nk = fk(k)
            if ex[nk] == nil and not own[nk] then
                ex[nk] = conv(v)
                pair.czechSignal[nk] = true
            elseif ex[nk] == nil or own[nk] then
                -- a Slovak word too: the Czech reading only on Czech lines
                pair.czechExpand[nk] = conv(v)
            end
        end
        local co = CT.czechOnlyExpand and CT.czechOnlyExpand[pair.id] or {}
        for k, v in pairs(co) do pair.czechExpand[fk(k)] = conv(v) end
    end
    pair.phrases, pair.maxPhrase = normalizeTable(pair, rawPhrases)
    -- generated forms (e.g. Data_skVerbs.lua) fill only the gaps: a
    -- hand-written phrase always wins
    local gen = CT.generated and CT.generated[pair.id]
    if gen then
        local g, gmax = normalizeTable(pair, gen)
        -- 0.8.5: the verb reading of the trade words (predám = I'll sell)
        pair.generatedVerb = {}
        for _, w in ipairs({ "predam", "kupim", "vymenim", "predavam", "kupujem" }) do pair.generatedVerb[w] = g[w] end
        -- a generated form that is also a word of the other language
        -- ("more", "pet") is left out: it would make English lines look
        -- Slovak. One that is the same in both ("quest") is weak.
        local other = def.otherPair and CT.pairs[def.otherPair]
        pair.genWeak = {}
        local fromGen = {}
        for k, v in pairs(g) do
            if pair.phrases[k] == nil and not (other and other.phrases[k]) then
                pair.phrases[k] = v
                fromGen[k] = true
                if k == v then pair.genWeak[k] = true end
            end
        end
        -- where two generated forms differ only by accents, the present
        -- form wins over the imperative (cisti = čistí "cleans", not čisti)
        local gk = CT.generatedKinds and CT.generatedKinds[pair.id]
        if gk then
            for k, v in pairs(gen) do
                local kind = gk[k]
                if type(kind) == "number" then
                    local fk = keyOf(pair, k)
                    if fromGen[fk] and gk[k] then pair.phrases[fk] = v end
                end
            end
        end
        if gmax > pair.maxPhrase then pair.maxPhrase = gmax end
    end
    -- verb forms (from the generated list): used to put object pronouns
    -- after the verb, as English does
    pair.verbKind = {}
    local kinds = CT.generatedKinds and CT.generatedKinds[pair.id]
    if kinds then
        for k, kind in pairs(kinds) do
            local fk = keyOf(pair, k)
            -- a present form keeps its kind over an imperative (see above)
            if not (kind == "imp" and type(pair.verbKind[fk]) == "number") then pair.verbKind[fk] = kind end
        end
    end
    local av = def.auxVerbs or {}
    for i = 1, tgetn(av) do pair.verbKind[keyOf(pair, av[i])] = "aux" end
    -- an imperative that differs from a present form only by accents
    -- (čisti = clean! / čistí = cleans) is read as typed when typed with
    -- accents
    if gen and kinds then
        pair.accExact = {}
        for k, v in pairs(gen) do
            if kinds[k] == "imp" then CT.AccExact(pair, pair.phrases, k, v) end
        end
    end
    -- infinitives (one word ending in the pair's infinitive mark, e.g.
    -- Slovak -ť): translated as "to go", "to kill" ...
    pair.infinitive = {}
    pair.aspectUnknown = {}   -- forms of verbs whose aspect is not known (0.8.5)
    if def.infinitiveEnding then
        local notInf = {}
        local ni = def.notInfinitive or {}
        for i = 1, tgetn(ni) do notInf[ni[i]] = true end
        local e = def.infinitiveEnding
        local function scan(tbl)
            for k in pairs(tbl) do
                -- 0.8.15: nouns in -osť (radosť, schopnosť) are not verbs
                if not notInf[k] and not strfind(k, " ") and strsub(k, -strlen(e)) == e and strsub(k, -strlen(e) - 2) ~= "os" .. e then
                    -- only if this verb won the key ("brať" loses "brat" to brother)
                    local nk = keyOf(pair, k)
                    -- 0.8.19: number words in -ť (dvadsaťpäť = twenty-five) are not verbs
                    local v = tbl[k]
                    if pair.phrases[nk] == v and not (type(v) == "string" and (strfind(v, "^%a+ty%-") or strfind(v, " times$")
                       or strfind(v, "teen$") or strfind(v, "hundred$") or strfind(v, "thousand$") or v == "eleven" or v == "twelve"
                       or strfind(" five six nine ten twenty thirty forty fifty sixty seventy eighty ninety ", " " .. v .. " ", 1, true))) then
                        pair.infinitive[nk] = true
                    end
                end
            end
        end
        scan(rawPhrases)
        if gen then scan(gen) end
    end
    local function set(list)
        if not list then return nil end
        local t = {}
        for i = 1, tgetn(list) do t[keyOf(pair, list[i])] = true end
        return t
    end
    pair.subjectClitics = set(def.subjectClitics)
    pair.dropAfterVerb = set(def.dropAfterVerb)
    pair.pastAux = set(def.pastAux)
    pair.clauseBreak = set(def.clauseBreak)
    -- past forms that are not generated from the verb list ("bol" = was)
    local pw = def.pastWords
    if pw and pair.verbKind then
        for i = 1, tgetn(pw) do
            local k = keyOf(pair, pw[i])
            if pair.verbKind[k] == nil then pair.verbKind[k] = "past" end
        end
    end
    local cl = def.clitics or {}   -- read before pair.clitics replaces it (pair == def)
    pair.clitics = {}
    for i = 1, tgetn(cl) do pair.clitics[keyOf(pair, cl[i])] = true end
    -- overlays: alternative word forms used by some template slots
    -- (<acc> = object case, <verb> = infinitive); checked before phrases
    pair.overlayTables = {}
    for name, t in pairs(def.overlays or {}) do
        local nt, m = normalizeTable(pair, t)
        pair.overlayTables[name] = nt
        if m > pair.maxPhrase then pair.maxPhrase = m end
    end
    pair.slotTables = {}
    for name, t in pairs(def.slots or {}) do
        pair.slotTables[name] = normalizeTable(pair, t)
    end
    -- shared dungeon names are available as the <dungeon> slot
    if CT.shared.dungeons and not pair.slotTables.dungeon then
        pair.slotTables.dungeon = normalizeTable(pair, CT.shared.dungeons)
    end
    pair.neutral = normalizeTable(pair, CT.shared.neutral or {})
    -- weak words: translated, but they do not prove the line is in the
    -- source language (words both languages use: tank, ok, a, no ...)
    local wl = def.weak or {}
    pair.weak = pair.genWeak or {}
    for i = 1, tgetn(wl) do
        local k = rawKey(pair, wl[i])
        if k ~= "" then pair.weak[k] = true end
    end
    if pair.slotTables.dungeon then
        pair.dungeonMax = 1
        for k in pairs(pair.slotTables.dungeon) do
            local _, n = strgsub(k, " ", "")
            if n + 1 > pair.dungeonMax then pair.dungeonMax = n + 1 end
        end
    end

    -- Czech forms (Data_csVerbs.lua, Data_csWords.lua) for the Slovak pair:
    -- they fill gaps like generated forms. Where a Czech form is spelled
    -- like a different Slovak word (spát "to sleep" / späť "back", both
    -- "spat" without accents), the Czech meaning is kept in czechOverlay
    -- and used only on lines that are clearly Czech.
    local cz = CT.czech and CT.czech[pair.id]
    if cz then
        local oth = def.otherPair and CT.pairs[def.otherPair]
        local czk = CT.czechKinds and CT.czechKinds[pair.id] or {}
        -- a form spelled like a word of the expand list never reaches the
        -- lookup (it is rewritten first): leave it out
        local czf = {}
        for k, v in pairs(cz) do
            local rk = rawKey(pair, k)
            if strfind(k, " ") or not pair.expand[rk] then czf[k] = v end
        end
        -- "běž" (run!) and "bez" (without) are both "bez" without accents:
        -- the plain spelling keeps the key, the accented word is read as
        -- typed (accExact)
        pair.accExact = pair.accExact or {}
        for k, v in pairs(cz) do
            local rk = rawKey(pair, k)
            if czf[k] and not strfind(k, " ") and k ~= rk and cz[rk] ~= nil and cz[rk] ~= v then
                czf[k] = nil
                local ak = "\3" .. k
                pair.phrases[ak] = v
                if czk[k] then pair.verbKind[ak] = czk[k] end
                pair.accExact[k] = ak
            end
        end
        local nt = normalizeTable(pair, czf)
        pair.czechOverlay, pair.czechKinds, pair.czechInf = {}, {}, {}
        local czOnly = {}
        pair.czechFormWords = czOnly
        for k, v in pairs(nt) do
            if pair.phrases[k] == nil then
                if not (oth and oth.phrases[k]) then
                    pair.phrases[k] = v
                    if not strfind(k, " ") then czOnly[k] = true; pair.czechOnlyWords[k] = true end
                end
            elseif pair.phrases[k] ~= v and not strfind(k, " ") and (not pluralOnly(pair.phrases[k], v)
                   or (CT.lemmas and CT.lemmas.cs and CT.lemmas.cs.animAcc and CT.lemmas.cs.animAcc[k])) then
                pair.czechOverlay[k] = v
            end
        end
        for k, kind in pairs(czk) do
            local nk = keyOf(pair, k)
            if pair.accExact[k] then
                -- read as typed only (above)
            elseif pair.phrases[nk] == nt[nk] then
                if pair.verbKind[nk] == nil then pair.verbKind[nk] = kind end
                if kind == "inf" then pair.infinitive[nk] = true end
            elseif pair.czechOverlay[nk] then
                pair.czechKinds[nk] = kind
                if kind == "inf" then pair.czechInf[nk] = true end
                -- 0.8.5: "napíšu" is Czech "I'll write", Slovak "they'll
                -- write": read the line as Czech, like budu / najdu
                if kind == 1 and strfind(nk, "^%a+u$") and pair.verbKind[nk] == 6 and CT.czech1sg then
                    CT.czech1sg[nk] = true
                end
            end
        end
    end

    -- fallback words (Data_skWiki.lua, from Wiktionary): used only for a
    -- word that nothing else knows, after typo tolerance, so a line that
    -- was translated without them stays exactly the same
    pair.fallback, pair.fallbackInf, pair.fallbackMax = {}, {}, 1
    local fb = CT.fallback and CT.fallback[pair.id]
    if fb then
        local oth = def.otherPair and CT.pairs[def.otherPair]
        local nt, fm = normalizeTable(pair, fb)
        for k, v in pairs(nt) do
            if pair.phrases[k] == nil and not (oth and oth.phrases[k]) and not pair.neutral[k] then
                pair.fallback[k] = v
            end
        end
        pair.fallbackMax = fm
        local fk = CT.fallbackKinds and CT.fallbackKinds[pair.id] or {}
        for k, kind in pairs(fk) do
            local nk = keyOf(pair, k)
            if pair.fallback[nk] then
                if pair.verbKind[nk] == nil then pair.verbKind[nk] = kind end
                if kind == "inf" then pair.fallbackInf[nk] = true end
            end
        end
    end
    -- Czech words from Wiktionary (Data_csWiki.lua): after the Slovak ones,
    -- before them on a Czech line
    local fbc = CT.fallbackCz and CT.fallbackCz[pair.id]
    pair.fallbackCz, pair.fallbackCzInf = {}, {}
    if fbc then
        local oth = def.otherPair and CT.pairs[def.otherPair]
        local nt, fm = normalizeTable(pair, fbc)
        for k, v in pairs(nt) do
            if pair.phrases[k] == nil and not (oth and oth.phrases[k]) and not pair.neutral[k] then
                pair.fallbackCz[k] = v
                if not strfind(k, " ") and not pair.fallback[k] then pair.czechOnlyWords[k] = true end
            end
        end
        if fm > pair.fallbackMax then pair.fallbackMax = fm end
        local fk = CT.fallbackCzKinds and CT.fallbackCzKinds[pair.id] or {}
        for k, kind in pairs(fk) do
            local nk = keyOf(pair, k)
            if pair.fallbackCz[nk] then
                if pair.verbKind[nk] == nil and not pair.fallback[nk] then pair.verbKind[nk] = kind end
                if kind == "inf" then pair.fallbackCzInf[nk] = true end
            end
        end
    end

    -- the raw lists are no longer needed: free the memory
    if CT.fallback then CT.fallback[pair.id] = nil end
    if CT.fallbackKinds then CT.fallbackKinds[pair.id] = nil end
    if CT.fallbackCz then CT.fallbackCz[pair.id] = nil end
    if CT.fallbackCzKinds then CT.fallbackCzKinds[pair.id] = nil end
    if CT.czech then CT.czech[pair.id] = nil end
    if CT.czechKinds then CT.czechKinds[pair.id] = nil end
    if CT.generated then CT.generated[pair.id] = nil end
    if CT.generatedKinds then CT.generatedKinds[pair.id] = nil end
    -- Czech forms of the hand-made Czech lists that Slovak has nowhere
    -- (not even in the Slovak Wiktionary words) also mark a Czech line
    if pair.czechFormWords then
        for k in pairs(pair.czechFormWords) do
            if not pair.fallback[k] then pair.czechSignal[k] = true end
        end
        pair.czechFormWords = nil
    end
    -- Czech-only words that are also English words: weak
    if pair.czechSignal and CT.czechWeak then
        for k in pairs(CT.czechWeak) do
            if pair.czechSignal[k] or pair.czechOnlyWords[k] then pair.weak[k] = true end
        end
    end

    local function keyset(list)
        local t = {}
        for i = 1, tgetn(list or {}) do t[keyOf(pair, list[i])] = true end
        return t
    end
    if def.timePrep then
        local tp = {}
        for k, v in pairs(def.timePrep) do tp[keyOf(pair, k)] = v end
        pair.timePrep = tp
        pair.numberWords = keyset(def.numberWords)
        pair.timeWords = keyset(def.timeWords)
    end

    local compiled = {}
    local tpl = def.templates or {}
    for i = 1, tgetn(tpl) do
        tinsert(compiled, compileTemplate(pair, tpl[i][1], tpl[i][2]))
    end
    pair.compiledTemplates = compiled
    -- 0.8.26: words that mean something else when they are the whole line
    -- or part ("Morning" = Good morning, "on it" = I'm on it)
    pair.lineOnly = normalizeTable(pair, def.lineOnly or {})
    -- 0.8.26: idioms ("padám na hubu" = I'm dead tired). Matched on the
    -- words as typed, before the grammar passes change them
    -- (CT.matchIdioms); kept a second time as a Czech line reads them
    -- ("máš to u mě": u -> pri, mě -> ma)
    local idiomSrc = def.idioms   -- (pair is def: read it before it is replaced)
    pair.idioms, pair.maxIdiom = {}, 1
    if idiomSrc then
        local function addIdioms()
            for k, v in pairs(idiomSrc) do
                local nk, n = keyOf(pair, k)
                if nk ~= "" and pair.idioms[nk] == nil then
                    pair.idioms[nk] = v
                    if n > pair.maxIdiom then pair.maxIdiom = n end
                    if pair.phrases[nk] == nil then pair.phrases[nk] = v end
                    if n > pair.maxPhrase then pair.maxPhrase = n end
                end
            end
        end
        addIdioms()
        if pair.czechExpand and next(pair.czechExpand) then
            local base = pair.expand
            pair.expand = setmetatable(pair.czechExpand, { __index = base })
            pair.czLine = true
            addIdioms()
            pair.czLine = false
            pair.expand = base
            setmetatable(pair.czechExpand, nil)
        end
    end
    -- dictionary forms for the word-form engine (CT.Analyze)
    if def.morph and CT.lemmas then
        pair.lemmas = {}
        for _, lang in ipairs({ "sk", "cs" }) do
            local src = CT.lemmas[lang] or {}
            local dst = { v = {}, a = {}, n = {} }
            for _, p in ipairs({ "v", "a", "n" }) do
                for k, v in pairs(src[p] or {}) do dst[p][rawKey(pair, k)] = v end
            end
            -- 0.8.5: verb aspect (pf / impf) and masculine animacy (anim,
            -- animPl = nominative plural -> noun, animAcc = accusative
            -- singular -> noun); keys and nouns are without accents
            for _, p in ipairs({ "pf", "impf", "anim", "animPl", "animAcc", "pp" }) do
                dst[p] = {}
                for k, v in pairs(src[p] or {}) do dst[p][k] = v end
            end
            pair.lemmas[lang] = dst
        end
        -- the hand-made Slovak nouns and adjectives win over Wiktionary
        local h = CT.handLemmas
        if h then
            for _, p in ipairs({ "n", "a" }) do
                for k, v in pairs(h[p]) do pair.lemmas.sk[p][rawKey(pair, k)] = v end
            end
        end
        CT.lemmas = nil
        CT.handLemmas = nil
    end
    CT.pairs[pair.id] = pair
    return pair
end

---------------------------------------------------------------------------
-- Word forms that no list holds (upratoval, nazbierala, francúzske):
-- the form is traced back to a dictionary word (upratovať, francúzsky),
-- then the forms of that word are added once, while the game runs.
-- Slovak and Czech endings; keys are without accents.
---------------------------------------------------------------------------

-- English verb forms
local EN_PAST = {}
local isEnPast
do
    local irr = "be=was become=became begin=began bite=bit blow=blew break=broke bring=brought build=built " ..
        "buy=bought catch=caught choose=chose come=came cost=cost cut=cut deal=dealt dig=dug do=did draw=drew " ..
        "drink=drank drive=drove eat=ate fall=fell feed=fed feel=felt fight=fought find=found fly=flew " ..
        "forget=forgot forgive=forgave freeze=froze get=got give=gave go=went grow=grew hang=hung have=had " ..
        "hear=heard hide=hid hit=hit hold=held hurt=hurt keep=kept know=knew lay=laid lead=led leave=left " ..
        "lend=lent let=let lose=lost make=made mean=meant meet=met pay=paid put=put quit=quit read=read " ..
        "ride=rode ring=rang rise=rose run=ran say=said see=saw sell=sold send=sent set=set shake=shook " ..
        "shine=shone shoot=shot shut=shut sing=sang sink=sank sit=sat sleep=slept slide=slid speak=spoke " ..
        "spend=spent stand=stood steal=stole stick=stuck strike=struck swear=swore sweep=swept swim=swam " ..
        "swing=swung take=took teach=taught tear=tore tell=told think=thought throw=threw understand=understood " ..
        "wake=woke wear=wore win=won write=wrote bend=bent bet=bet bind=bound bleed=bled breed=bred flee=fled " ..
        "forbid=forbade grind=ground kneel=knelt light=lit seek=sought shrink=shrank spin=spun spit=spat " ..
        "split=split spread=spread sting=stung stink=stank upset=upset weep=wept wind=wound withdraw=withdrew " ..
        "arise=arose awake=awoke overcome=overcame undertake=undertook rebuild=rebuilt mislead=misled " ..
        "can=could will=would shall=should may=might"
    for b, p in gfind(irr, "(%a+)=(%a+)") do EN_PAST[b] = p end
    EN_PAST["must"] = "had to"
end
local function splitFirst(en)
    local _, _, w, rest = strfind(en, "^(%S+)(.*)$")
    return w or en, rest or ""
end
local function enPast(en)
    local w, rest = splitFirst(en)
    local p = EN_PAST[w]
    if not p then
        if strfind(w, "e$") then p = w .. "d"
        elseif strfind(w, "[^aeiou]y$") then p = strsub(w, 1, -2) .. "ied"
        elseif strlen(w) <= 4 and strfind(w, "^[^aeiou]") and strfind(w, "[^aeiou][aeiou][bdgklmnprt]$") then
            p = w .. strsub(w, -1) .. "ed"
        else p = w .. "ed" end
    end
    return p .. rest
end
local EN_PAST_SET = {}
for _, p in pairs(EN_PAST) do EN_PAST_SET[p] = true end
-- is this English word a past form? (had, bought, cleaned)
isEnPast = function(v)
    local b = CT.englishBase and CT.englishBase[v]
    if b and b ~= v then return true end
    return EN_PAST_SET[v] or (strlen(v) > 4 and strfind(v, "ed$") ~= nil)
end
local function enS(w)
    if w == "be" then return "is" elseif w == "have" then return "has" elseif w == "do" then return "does"
    elseif w == "go" then return "goes" end
    if strfind(w, "[sxz]$") or strfind(w, "[cs]h$") then return w .. "es" end
    if strfind(w, "[^aeiou]y$") then return strsub(w, 1, -2) .. "ies" end
    return w .. "s"
end
local function en3(en)
    local w, rest = splitFirst(en)
    return enS(w) .. rest
end
-- English plural of a noun
local EN_PLURAL = {}
do
    local irr = "man=men woman=women child=children person=people mouse=mice foot=feet tooth=teeth goose=geese " ..
        "fish=fish sheep=sheep deer=deer potato=potatoes tomato=tomatoes hero=heroes echo=echoes volcano=volcanoes " ..
        "torpedo=torpedoes veto=vetoes knife=knives wife=wives life=lives leaf=leaves wolf=wolves thief=thieves " ..
        "half=halves elf=elves shelf=shelves loaf=loaves calf=calves self=selves werewolf=werewolves dwarf=dwarves " ..
        "staff=staves policeman=policemen ox=oxen louse=lice armor=armor gear=gear loot=loot money=money gold=gold " ..
        "info=info"
    for b, p in gfind(irr, "(%a+)=(%a+)") do EN_PLURAL[b] = p end
end
function CT.enPlural(en)
    local _, _, head, w = strfind(en, "^(.-)(%a+)$")
    if not w then return en end
    local p = EN_PLURAL[w]
    if not p then
        if strfind(w, "man$") and strlen(w) > 4 then p = strsub(w, 1, -4) .. "men"
        else p = enS(w) end
    end
    return head .. p
end

-- endings -> dictionary form. Each rule: ending, replacement (a list)
local SK_VERB = {
    { "ujeme", { "ovat" } }, { "ujete", { "ovat" } }, { "ujem", { "ovat" } }, { "ujes", { "ovat" } },
    { "ujte", { "ovat" } }, { "uje", { "ovat" } }, { "uju", { "ovat" } }, { "uj", { "ovat" } },
    { "ajte", { "at" } }, { "ame", { "at" } }, { "ate", { "at" } }, { "aju", { "at" } }, { "am", { "at" } },
    { "as", { "at" } }, { "aj", { "at" } },
    { "ime", { "it", "iet" } }, { "ite", { "it", "iet" } }, { "im", { "it", "iet" } }, { "is", { "it", "iet" } },
    { "ia", { "it", "iet" } },
    { "neme", { "nut" } }, { "nete", { "nut" } }, { "nem", { "nut" } }, { "nes", { "nut" } }, { "nu", { "nut" } },
}
local CS_VERB = {
    { "ujeme", { "ovat" } }, { "ujete", { "ovat" } }, { "ujou", { "ovat" } }, { "ujes", { "ovat" } },
    { "ujte", { "ovat" } }, { "uju", { "ovat" } }, { "uji", { "ovat" } }, { "uje", { "ovat" } }, { "uj", { "ovat" } },
    { "ejte", { "at", "et" } }, { "ame", { "at" } }, { "ate", { "at" } }, { "aji", { "at" } }, { "am", { "at" } },
    { "as", { "at" } }, { "ej", { "at", "et" } },
    { "ime", { "it", "et" } }, { "ite", { "it", "et" } }, { "im", { "it", "et" } }, { "is", { "it", "et" } },
    { "neme", { "nout" } }, { "nete", { "nout" } }, { "nou", { "nout" } }, { "nes", { "nout" } }, { "nu", { "nout" } },
    { "ne", { "nout" } },   -- 0.8.7: chytne (3rd person)
}
local SK_PREFIX = { "roz", "pre", "pri", "nad", "pod", "vy", "na", "po", "za", "od", "do", "ob", "zo", "vz", "u", "z", "s", "o", "v" }
local CS_PREFIX = { "roz", "pre", "pri", "nad", "pod", "vy", "na", "po", "za", "od", "do", "ob", "ze", "vz", "u", "z", "s", "o", "v" }
-- words after which a noun is expected (prepositions, my/your/this ...),
-- Slovak and Czech, without accents
local NOUN_CTX = {}
for w in gfind("v vo na do z zo s so od k ku pre za po pri o bez cez u ve ze ke pod nad pred medzi mezi "
    .. "moj moju moja moje moji tvoj tvoju tvoja tvoje tvoji svoj svoju svoja svoje svoji svou mou tvou "
    .. "nas nasu nasa nase vas vasu vasa vase jeho jej ich ten tu ta to tie tento tuto tato toto tuhle tenhle "
    .. "nejaku nejaky nejaka nejake nejakou novu novy nova nove novou", "%S+") do NOUN_CTX[w] = true end

-- hard (pekný) and soft (cudzí, páví) adjective endings, without accents
local ADJ_END = { "ejma", "ieho", "iemu", "ejch", "yho", "ymu", "ymi", "imi", "eho", "emu", "iho", "imu", "ych", "ich", "ym", "im", "ej", "ou", "om", "em",
    "ia", "iu", "ie", "y", "a", "e", "u", "i" }
-- words after which "otcov" is "of fathers", not "father's"
local QUANT = {}
for w in gfind("vela malo niekolko par dost plno kopa vsetkych ziadnych dvoch troch styroch "
    .. "hodne malo nekolik mnoho spousta vsech zadnych", "%S+") do QUANT[w] = true end
-- possessive adjectives: matkin (mother's), otcov (father's), Czech otcův
local POSS_END = { "", "a", "o", "e", "i", "u", "y", "ho", "ej", "mu", "om", "ym", "ou", "ych", "ymi" }
local NOUN_END = { "iach", "ami", "ach", "och", "ov", "om", "ou", "ia", "ie", "iu", "a", "u", "e", "y", "i" }
local NOUN_PLURAL = { iach = true, ami = true, ach = true, och = true, ov = true }

-- infinitive candidates for a verb form (past, present, imperative)
local function verbCands(w, cz)
    local c = {}
    local _, _, x = strfind(w, "^(..+)l[aoiy]?$")
    if x then
        if cz then
            if strfind(x, "nu$") then tinsert(c, strsub(x, 1, -3) .. "nout") end
            tinsert(c, x .. "t")
            if strfind(x, "[^aeiouy]$") then tinsert(c, x .. "nout") end   -- spadl -> spadnout
        else
            tinsert(c, x .. "t")
            if strfind(x, "e$") then tinsert(c, strsub(x, 1, -2) .. "iet") end
            if strfind(x, "[^aeiou]o$") then
                local y = strsub(x, 1, -2)
                tinsert(c, y .. "nut"); tinsert(c, y .. "t")
            end
        end
    end
    local rules = cz and CS_VERB or SK_VERB
    for i = 1, tgetn(rules) do
        local e = rules[i][1]
        local n = strlen(w) - strlen(e)
        if n >= 2 and strsub(w, -strlen(e)) == e then
            local base = strsub(w, 1, n)
            for j = 1, tgetn(rules[i][2]) do tinsert(c, base .. rules[i][2][j]) end
        end
    end
    if strfind(w, "[^aeiouy]$") and strlen(w) >= 3 then tinsert(c, w .. "it") end -- oprav -> opravit
    if strfind(w, "t$") then tinsert(c, w) end
    return c
end

-- the verb list entry (Data_skVerbs format) for an infinitive key
local function verbEntry(inf, en, cz)
    local e3, ep = en3(en), enPast(en)
    local function cut(n) return strsub(inf, 1, -n - 1) end
    local forms, past, pf, pp, czImp
    if cz then
        local x, ps, pr
        if strfind(inf, "ovat$") then x = cut(4); pr = { "uju", "ujes", "uje", "ujeme", "ujete", "ujou" }; ps = x .. "oval"; czImp = x .. "uj"
        elseif strfind(inf, "nout$") then
            x = cut(4); pr = { "nu", "nes", "ne", "neme", "nete", "nou" }
            if strfind(x, "[aeiouy]$") then ps = x .. "nul" else ps = x .. "l" end
        elseif strfind(inf, "at$") then x = cut(2); pr = { "am", "as", "a", "ame", "ate", "aji" }; ps = x .. "al"; czImp = x .. "ej"
        elseif strfind(inf, "it$") then x = cut(2); pr = { "im", "is", "i", "ime", "ite", "i" }; ps = x .. "il"
        elseif strfind(inf, "et$") then x = cut(2); pr = { "im", "is", "i", "ime", "ite", "i" }; ps = x .. "el"
        elseif strfind(inf, "[sz]t$") then x = cut(1); ps = x .. "l"          -- odnést -> odnesl
        else return nil end
        if pr then
            forms = {}
            for i = 1, 6 do forms[i] = x .. pr[i] end
        else
            forms = false
        end
        past = ps
    else
        local x
        if strfind(inf, "ovat$") then x = cut(4); return { inf, x, "uje", x .. "oval", { en, e3, ep } }
        elseif strfind(inf, "iet$") then x = cut(3); return { inf, x, "i", x .. "el", { en, e3, ep } }
        elseif strfind(inf, "nut$") then
            x = cut(3)
            if strfind(x, "[aeiouy]$") then return { inf, x, "nu", x .. "nul", { en, e3, ep } } end
            return { inf, x, "nu", x .. "ol", { en, e3, ep }, pastF = x .. "la", pastPl = x .. "li" }
        elseif strfind(inf, "at$") then x = cut(2); return { inf, x, "a", x .. "al", { en, e3, ep } }
        elseif strfind(inf, "it$") then x = cut(2); return { inf, x, "i", x .. "il", { en, e3, ep } }
        elseif strfind(inf, "[sz]t$") then
            x = cut(1); return { inf, false, nil, x .. "ol", { en, e3, ep }, pastF = x .. "la", pastPl = x .. "li" }
        end
        return nil
    end
    return { inf, forms, nil, past, { en, e3, ep }, imp = czImp }
end
-- for Data_forms.lua
CT._en3 = en3
CT._enPast = enPast

local function cleanEn(v)
    if type(v) ~= "string" then return nil end
    v = strgsub(v, "^to ", "")
    if v == "" then return nil end
    return v
end

-- English of a verb's dictionary form, from any list (cz: Czech lists first)
local function verbLemma(pair, k, cz)
    local L = pair.lemmas
    local v
    if cz then v = L.cs.v[k] or (pair.fallbackCzInf and pair.fallbackCzInf[k] and pair.fallbackCz[k])
    else
        v = L.sk.v[k]
        if not v and pair.infinitive[k] then v = (pair.basePhrases or pair.phrases)[k] end
        if not v and pair.fallbackInf and pair.fallbackInf[k] then v = pair.fallback[k] end
    end
    return cleanEn(v)
end

-- 0.8.5: aspect of a verb's dictionary form (no accents): "pf"
-- (perfective: urobiť, its present is a future), "impf" or nil (unknown).
-- The line's own language first, then the other one (Slovak Wiktionary
-- marks fewer verbs; the folded infinitives are mostly the same).
local function aspectOf(pair, inf, cz)
    local L = pair.lemmas
    if not L then return nil end
    local A, B = L.sk, L.cs
    if cz then A, B = L.cs, L.sk end
    if A.pf[inf] then return "pf" end
    if A.impf[inf] then return "impf" end
    if B.pf[inf] then return "pf" end
    if B.impf[inf] then return "impf" end
    return nil
end
CT.AspectOf = aspectOf

local function findVerb(pair, w, cz, third)
    local c = verbCands(w, cz)
    if third then
        -- 0.8.41: "he / she / it does" forms have no ending of their own
        -- (prichadza -> prichadzat, trapi -> trapit, vracia -> vracat)
        c = {}
        if strfind(w, "ia$") then tinsert(c, strsub(w, 1, -3) .. "at") end
        if strfind(w, "a$") then tinsert(c, w .. "t")
        elseif strfind(w, "i$") then
            local b = strsub(w, 1, -2)
            tinsert(c, b .. "it"); tinsert(c, b .. (cz and "et" or "iet"))
        end
    end
    for i = 1, tgetn(c) do
        local en = verbLemma(pair, c[i], cz)
        if en then return c[i], en end
    end
    -- a guessed "he does" form never goes on to a guessed prefix as well
    -- (ostava is not o + stavat)
    if third then return nil end
    -- nazbierať: na + zbierať
    local pre = cz and CS_PREFIX or SK_PREFIX
    for i = 1, tgetn(c) do
        for j = 1, tgetn(pre) do
            local p = pre[j]
            if strsub(c[i], 1, strlen(p)) == p and strlen(c[i]) - strlen(p) >= 4 then
                local en = verbLemma(pair, strsub(c[i], strlen(p) + 1), cz)
                -- third value: found through its prefix (na + zbierať)
                if en then return c[i], en, true end
            end
        end
    end
    return nil
end

-- 0.8.28: habitual verbs, made from a plain imperfective one: písavať <-
-- písať, chodievať <- chodiť, Czech psávat <- psát. Their past is "used to
-- write". HABIT_EN: other vowel, or the word list gives another meaning
-- (mávať = wave). HABIT_NOT: verbs with a meaning of their own that only
-- look made this way.
local HABIT_EN = { mavat = "have", mivat = "have", sedavat = "sit", jedavat = "eat", citavat = "read" }
local HABIT_NOT = {}
for w in gfind("byvat davat divat plavat plivat zivat zuvat snivat stavat stretavat zarikavat pachavat pocuvat "
    .. "nasavat prosivat tocivat umivat bozkavat", "%S+") do HABIT_NOT[w] = true end
function CT.habitual(pair, w, cz)
    local c = verbCands(w, cz)
    for i = 1, tgetn(c) do
        local inf = c[i]
        local _, _, x = strfind(inf, "^(..+[aiey])vat$")
        if x and not HABIT_NOT[inf] then
            if HABIT_EN[inf] then return inf, HABIT_EN[inf] end
            local b = { x .. "t" }
            if strfind(x, "ie$") then
                tinsert(b, strsub(x, 1, -3) .. "it"); tinsert(b, x .. "t")
            elseif strfind(x, "i$") then tinsert(b, strsub(x, 1, -2) .. "et") end
            for j = 1, tgetn(b) do
                local asp = aspectOf(pair, b[j], cz)
                -- verbs of the hand list (farmiť) are marked by pastImpf
                local en = (asp == "impf" or (not asp and CT.pastImpf[strsub(b[j], 1, -2) .. "l"])) and verbLemma(pair, b[j], cz)
                if en then return inf, en end
            end
        end
    end
end

local function put(pair, P, k, v, kind)
    if P[k] == nil and v then
        P[k] = v
        if kind and pair.verbKind[k] == nil then pair.verbKind[k] = kind end
        return true
    end
end

-- possessive: otcovho -> otec -> "father's", matkinej -> matka -> "mother's"
local function possOf(L, w)
    for i = 1, tgetn(POSS_END) do
        local e = POSS_END[i]
        local n = strlen(w) - strlen(e)
        if n >= 4 and strsub(w, -strlen(e)) == e or e == "" then
            local x = strsub(w, 1, n)
            local m, stem = strsub(x, -2), strsub(x, 1, -3)
            local cands
            if (m == "ov" or (m == "uv" and e == "")) and strlen(stem) >= 2 then
                cands = { stem, stem .. "o", stem .. "a" }
                -- otc -> otec, chlapc -> chlapec
                local _, _, c1, c2 = strfind(stem, "^(.-)([^aeiouy])$")
                if c1 and strfind(c1, "[^aeiouy]$") then tinsert(cands, c1 .. "e" .. c2) end
            elseif m == "in" and strlen(stem) >= 2 then
                cands = { stem .. "a" }
                -- Czech matčin -> matka
                if strsub(stem, -1) == "c" then tinsert(cands, strsub(stem, 1, -2) .. "ka") end
            end
            if cands then
                for j = 1, tgetn(cands) do
                    local s = L.n[cands[j]]
                    if s and not strfind(s, " ") then return s .. "'s" end
                end
            end
        end
    end
end

-- a noun case form (horách -> hora): the English, plural for plural endings
local function nounOf(L, w)
    -- 0.8.5: masculine animate nouns from the Wiktionary tables:
    -- nominative plural (vojaci, orkové -> soldiers, orcs) and accusative
    -- singular (koně -> horse; the same spelling as a plural: singular)
    if L.animAcc then
        local a = L.animAcc[w]
        if a and L.n[a] then return L.n[a] end
        a = L.animPl[w]
        if a and L.n[a] then return CT.enPlural(L.n[a]) end
    end
    for i = 1, tgetn(NOUN_END) do
        local e = NOUN_END[i]
        local n = strlen(w) - strlen(e)
        if n >= 3 and strsub(w, -strlen(e)) == e then
            local b = strsub(w, 1, n)
            local cands = { b, b .. "a", b .. "o", b .. "e", b .. "ia", b .. "ie", b .. "um" }
            for j = 1, tgetn(cands) do
                local s = L.n[cands[j]]
                if s then
                    if NOUN_PLURAL[e] then s = CT.enPlural(s) end
                    return s
                end
            end
        end
    end
end

-- an adjective (francúzske -> francúzsky) or a noun case form (horách ->
-- hora); plural endings give an English plural. Returns the English or nil.
local function adjOnly(L, w)
    for i = 1, tgetn(ADJ_END) do
        local e = ADJ_END[i]
        local n = strlen(w) - strlen(e)
        if n >= 3 and strsub(w, -strlen(e)) == e then
            local b = strsub(w, 1, n)
            if L.a[b .. "y"] or L.a[b .. "i"] then return true end
        end
    end
end
local function nounAdj(L, w)
    for i = 1, tgetn(ADJ_END) do
        local e = ADJ_END[i]
        local n = strlen(w) - strlen(e)
        if n >= 3 and strsub(w, -strlen(e)) == e then
            local b = strsub(w, 1, n)
            local a = L.a[b .. "y"] or L.a[b .. "i"]
            if a then return a end
        end
    end
    local s = nounOf(L, w)
    if s then return s end
    return possOf(L, w)
end

-- a habitual verb's past: "used to write"; its base form is "write" (after
-- by / aby and in questions)
function CT.habitEntry(e)
    local base = e[5][1]
    e[5][3] = "used to " .. base
    e.aspectUnknown = true
    if CT.englishBase then CT.englishBase[e[5][3]] = base end
end

-- Add the forms of the word behind w. Returns true when w is now known.
-- nounCtx: the word before is a preposition or "my/your/this", so a
-- noun reading wins over a present-tense verb (tvoju ponuku = your offer)
function CT.Analyze(pair, w, known, nounCtx)
    local cache = pair.morphSeen
    if not cache then cache = {}; pair.morphSeen = cache end
    local ck = (pair.czLine and "c:" or "s:") .. w
    if cache[ck] ~= nil then return cache[ck] end
    cache[ck] = false
    if strlen(w) < 4 or strfind(w, "[^a-z]") or not pair.lemmas then return false end
    if pair.enWords and pair.enWords[w] then return false end
    local cz = pair.czLine and true or false
    -- Slovak entries go to the shared tables, Czech ones to the Czech
    -- overlay (pair.phrases while a Czech line is read)
    local P = pair.phrases
    if not cz and pair.basePhrases then P = pair.basePhrases end
    -- a verb (also ne- forms)
    local neg = strsub(w, 1, 2) == "ne" and strsub(w, 3) or nil
    -- a word the Wiktionary list knows (dopis = letter) is only taken as a
    -- verb when it is a past form (dopísal), never as a present form
    if known and not strfind(w, "l[aoiy]?$") then return false end
    if nounCtx and not known and not strfind(w, "l[aoiy]?$") then
        local v = nounAdj(cz and pair.lemmas.cs or pair.lemmas.sk, w)
        if v then put(pair, P, w, v); cache[ck] = true; return true end
    end
    -- 0.8.41: a form that Wiktionary's own tables list (Data_forms.lua)
    if not known and CT.formLookup then
        local fv, fk = CT.formLookup(pair, w, cz)
        if fv then
            put(pair, P, w, fv, fk)
            if fk == "inf" then pair.infinitive[w] = true end
            -- no "is doing" guesses for a form that comes as it is
            if type(fk) == "number" then pair.aspectUnknown[w] = true end
            cache[ck] = true
            return true
        end
    end
    local inf, en, viaPrefix = findVerb(pair, w, cz)
    if not inf and neg then inf, en, viaPrefix = findVerb(pair, neg, cz) end
    local hInf, hEn = CT.habitual(pair, w, cz)
    if not hInf and neg then hInf, hEn = CT.habitual(pair, neg, cz) end
    if hInf then inf, en, viaPrefix = hInf, hEn, nil end
    -- 0.8.41: "prichadza" = he comes: a dictionary verb's third person, only
    -- for a word that has no noun or adjective reading and does not follow
    -- a preposition or "my / this"
    local third, thirdNeg
    if not inf and not known and not nounCtx and strlen(w) >= 5 and strfind(w, "[ai]$")
       and not nounAdj(cz and pair.lemmas.cs or pair.lemmas.sk, w) then
        inf, en, viaPrefix = findVerb(pair, w, cz, true)
        if not inf and neg and strlen(neg) >= 5 then
            inf, en, viaPrefix = findVerb(pair, neg, cz, true)
            thirdNeg = inf and true or nil
        end
        third = inf and true or nil
        -- a Slovak verb on a line that was read as Czech ("otvara sa
        -- brana"): only this one form is added
        if not inf and cz and not neg then
            local si, se = findVerb(pair, w, false, true)
            local e = si and verbEntry(si, se, false)
            if e then
                local asp = aspectOf(pair, si, false)
                put(pair, P, w, asp == "pf" and ("will " .. e[5][1]) or e[5][2], 3)
                if asp ~= "impf" then pair.aspectUnknown[w] = true end
                cache[ck] = true
                return true
            end
        end
    end
    if inf and CT.ExpandVerbs then
        local e = verbEntry(inf, en, cz)
        if e then
            if hInf then CT.habitEntry(e) end
            -- 0.8.5: a perfective verb's present is a future (vyčistím =
            -- I'll clean). Not in the dictionary but made with a prefix
            -- (na + zbierať) and not an -ávať/-ovať/-ívať form: perfective
            local asp = aspectOf(pair, inf, cz)
            if not asp and viaPrefix and not strfind(inf, "[aiyu]vat$") and not strfind(inf, "ovat$")
               and not strfind(inf, "ievat$") then
                asp = "pf"
            end
            if hInf then asp = nil end   -- "hrávam" = I play, never "I'm playing"
            if asp == "pf" then e.perf = true elseif not asp then e.aspectUnknown = true end
            if CT.englishBase and not strfind(e[5][3], " ") then CT.englishBase[e[5][3]] = e[5][1] end
            local out, info = {}, {}
            CT.ExpandVerbs({ e }, out, info)
            -- 0.8.41: after two consonants the command ends in -i like "he
            -- will ..." without its accent (nakresli, pusti, skonci). For
            -- a perfective verb chat means the command
            if e.perf then
                for k, v in pairs(out) do
                    if info[k] == "imp" and strfind(k, "[bcdfghjklmnprstvz][bcdfghjklmnprstvz]i$") then
                        put(pair, P, keyOf(pair, k), v, "imp")
                    end
                    -- typed with its accent (nakreslí) it is "he will draw"
                    if info[k] == 3 and strfind(k, "[bcdfghjklmnprstvz][bcdfghjklmnprstvz]\195\173$") then
                        local ak = "\3" .. k
                        P[ak] = v
                        pair.verbKind[ak] = 3
                        pair.accExact = pair.accExact or {}
                        pair.accExact[k] = ak
                    end
                end
            end
            -- present forms first, so they win over an imperative spelled
            -- the same without accents
            for pass = 1, 2 do
                for k, v in pairs(out) do
                    if (type(info[k]) == "number") == (pass == 1) then
                        local nk = keyOf(pair, k)
                        if put(pair, P, nk, v, info[k]) and info[k] == "inf" then pair.infinitive[nk] = true end
                        -- no "I'm doing" for a verb of unknown aspect
                        if e.aspectUnknown and type(info[k]) == "number" then pair.aspectUnknown[nk] = true end
                    end
                end
            end
            for k, v in pairs(out) do
                if info[k] == "imp" then CT.AccExact(pair, P, k, v) end
            end
            -- 0.8.41: a third person the endings above do not make (vracia)
            if third and P[w] == nil then
                local b = e[5][1]
                if thirdNeg then put(pair, P, w, e.perf and ("won't " .. b) or ("doesn't " .. b), 3)
                else put(pair, P, w, e.perf and ("will " .. b) or e[5][2], 3) end
                if e.aspectUnknown then pair.aspectUnknown[w] = true end
            end
            if P[w] then cache[ck] = true; return true end
        end
    end
    -- a Czech verb on a line that is not marked Czech ("uklízel jsem
    -- pokoj"): only this one form is added, so Slovak words stay as they are
    if not cz and not known and CT.ExpandVerbs then
        local ci, ce = findVerb(pair, w, true)
        if not ci and neg then ci, ce = findVerb(pair, neg, true) end
        local hi, he = CT.habitual(pair, w, true)
        if not hi and neg then hi, he = CT.habitual(pair, neg, true) end
        if hi then ci, ce = hi, he end
        local e = ci and verbEntry(ci, ce, true)
        if e then
            if hi then CT.habitEntry(e) end
            local out, info = {}, {}
            CT.ExpandVerbs({ e }, out, info)
            for k, v in pairs(out) do
                local nk = keyOf(pair, k)
                if nk == w or strsub(nk, 1, strlen(w) + 1) == w .. " " then
                    put(pair, P, nk, v, info[k])
                    if info[k] == "inf" then pair.infinitive[nk] = true end
                end
            end
            if P[w] then cache[ck] = true; return true end
        end
    end
    if known then return false end   -- the Wiktionary word list has this exact form
    local v = nounAdj(cz and pair.lemmas.cs or pair.lemmas.sk, w)
    -- the Czech lists as a second choice, for this one form only
    if not v and not cz then v = nounAdj(pair.lemmas.cs, w) end
    if v then put(pair, P, w, v); cache[ck] = true; return true end
    return false
end

---------------------------------------------------------------------------
-- Typo tolerance: a word that is not in the list is compared with known
-- words that are one keyboard slip away (neighbour key, two letters
-- swapped, a letter doubled, missing or extra). It is used only when the
-- slip leads to exactly one meaning; otherwise the word is left as typed.
---------------------------------------------------------------------------

local LAYOUTS = {
    -- rows of keys, with the x offset of each row (staggered keyboard)
    sk = { { 1, "+ľščťžýáíé" }, { 1.5, "qwertzuiopúä" }, { 1.75, "asdfghjklôň" }, { 2.25, "yxcvbnm" } },
    en = { { 1, "1234567890" }, { 1.5, "qwertyuiop" }, { 1.75, "asdfghjkl" }, { 2.25, "zxcvbnm" } },
}

local function chars(s)
    local t = {}
    for c in gfind(s, "[\1-\127\192-\255][\128-\191]*") do tinsert(t, c) end
    return t
end

local neighbourCache = {}
local function neighbours(layout)
    if neighbourCache[layout] then return neighbourCache[layout] end
    local pos = {}
    local rows = LAYOUTS[layout] or LAYOUTS.en
    for r = 1, tgetn(rows) do
        local cs = chars(rows[r][2])
        for i = 1, tgetn(cs) do
            tinsert(pos, { c = cs[i], x = rows[r][1] + i - 1, y = r })
        end
    end
    local nb = {}
    for a = 1, tgetn(pos) do
        local pa = pos[a]
        nb[pa.c] = nb[pa.c] or {}
        for b = 1, tgetn(pos) do
            local pb = pos[b]
            local dx, dy = math.abs(pa.x - pb.x), math.abs(pa.y - pb.y)
            if pa.c ~= pb.c and ((dy == 0 and dx == 1) or (dy == 1 and dx <= 0.75)) then
                tinsert(nb[pa.c], pb.c)
            end
        end
    end
    -- QWERTY / QWERTZ mix-up
    tinsert(nb["y"], "z"); tinsert(nb["z"], "y")
    neighbourCache[layout] = nb
    return nb
end

local ALPHABET = chars("abcdefghijklmnopqrstuvwxyz")
local expandWord = expandWordImpl

-- Looks a candidate spelling up as one whole entry. Returns text or nil.
local function lookupWord(pair, w)
    local keys = expandWord(pair, w)
    if tgetn(keys) == 0 then return nil end
    local key = tconcat(keys, " ")
    if pair.weak[rawKey(pair, w)] then return nil end
    return pair.phrases[key]
end

-- 0.8.26: every spelling that gives a different meaning, so that a typo
-- with two possible fixes can be decided by the words around it
-- (CT.typoContext). One meaning only = the old rule, unchanged.
local function collect(pair, list)
    local out, seen = {}, {}
    for i = 1, tgetn(list) do
        local v = lookupWord(pair, list[i])
        if v and not seen[v] then
            seen[v] = true
            tinsert(out, { w = list[i], v = v, k = tconcat(expandWord(pair, list[i]), " ") })
        end
    end
    return out
end

local function fuzzyRaw(pair, word)
    local w = CT.lower(word)
    if strfind(w, "[^%a\128-\255]") then return nil end -- letters only
    -- 0.8.41: a real word we have no English for (Data_forms.lua: Wiktionary
    -- lists this exact form) is not a typo of another word ("pátek" is not
    -- "látek"); it stays as typed
    if CT.realForm and CT.realForm[CT.stripAccents(w)] then return nil end
    -- a correct word of the other language is not a typo
    local other = pair.otherPair and CT.pairs[pair.otherPair]
    if other and other.phrases[w] then return nil end
    local cs = chars(w)
    local L = tgetn(cs)
    if L < 5 or L > 15 then return nil end
    local nb = neighbours(pair.keyboard or "en")
    local function join(t) return tconcat(t, "") end

    -- tier 1: neighbour key, swapped letters, doubled letter
    local list = {}
    for i = 1, L do
        local orig = cs[i]
        local n = nb[orig] or nb[CT.stripAccents(orig)] or {}
        for j = 1, tgetn(n) do
            cs[i] = n[j]; tinsert(list, join(cs))
        end
        cs[i] = orig
        if i < L and cs[i] ~= cs[i + 1] then
            cs[i], cs[i + 1] = cs[i + 1], cs[i]; tinsert(list, join(cs))
            cs[i], cs[i + 1] = cs[i + 1], cs[i]
        end
        if i < L and cs[i] == cs[i + 1] then
            tinsert(list, tconcat(cs, "", 1, i) .. tconcat(cs, "", i + 2, L))
        end
    end
    local cl = collect(pair, list)
    if tgetn(cl) == 1 then return cl[1].v end
    if L < 6 then
        if tgetn(cl) >= 2 then return nil, cl end
        return nil
    end
    local multi1 = tgetn(cl) >= 2 and cl

    -- tier 2: one letter missing or one letter too many. Never at the very
    -- end: Slovak endings carry meaning (hovoríš "you say" is not hovorí)
    list = {}
    for i = 1, L - 1 do
        tinsert(list, tconcat(cs, "", 1, i - 1) .. tconcat(cs, "", i + 1, L))
    end
    for i = 0, L - 1 do
        local a, b = tconcat(cs, "", 1, i), tconcat(cs, "", i + 1, L)
        for j = 1, tgetn(ALPHABET) do tinsert(list, a .. ALPHABET[j] .. b) end
    end
    cl = collect(pair, list)
    -- 0.8.26: two fixes of one key already: the old rule stops here; the
    -- fixes with a letter missing or extra are added for the context check
    if multi1 then
        local seen = {}
        for i = 1, tgetn(multi1) do seen[multi1[i].v] = true end
        for i = 1, tgetn(cl) do
            if not seen[cl[i].v] then seen[cl[i].v] = true; tinsert(multi1, cl[i]) end
        end
        return nil, multi1
    end
    if tgetn(cl) == 1 then return cl[1].v end
    if tgetn(cl) >= 2 then return nil, cl end
    return nil
end

-- cached, since chat repeats the same words a lot
local function fuzzy(pair, word)
    if not pair.typos then return false end
    -- Czech lines read some words differently, so they keep their own cache
    local ck = pair.czLine and "fuzzyCacheCz" or "fuzzyCache"
    pair[ck] = pair[ck] or {}
    local cache = pair[ck]
    local hit = cache[word]
    if hit == nil then
        -- at most 8 new words per line, so a long line of junk stays cheap
        if (pair.fuzzyBudget or 0) <= 0 then return false end
        pair.fuzzyBudget = pair.fuzzyBudget - 1
        if (pair.fuzzyCount or 0) > 3000 then
            pair.fuzzyCache, pair.fuzzyCacheCz, pair.fuzzyCount = {}, {}, 0
            pair.fuzzyMulti, pair.fuzzyMultiCz = {}, {}
            cache = pair[ck]
        end
        local multi
        hit, multi = fuzzyRaw(pair, word)
        hit = hit or false
        cache[word] = hit
        local mk = pair.czLine and "fuzzyMultiCz" or "fuzzyMulti"
        pair[mk] = pair[mk] or {}
        pair[mk][word] = multi or false
        pair.fuzzyCount = (pair.fuzzyCount or 0) + 1
    end
    return hit
end

---------------------------------------------------------------------------
-- 0.8.26: a typo with several possible fixes ("dobte": dobre / dobté ...)
-- was left grey. Now the words around it decide:
--  1. the fix that makes a known phrase with the word before or after it
--     (or the two before / after) wins;
--  2. else a verb form that fits the subject on the line (ja ... -m,
--     ty ... -š, my ... -me);
--  3. else the fix that is far more common in Slovak / Czech chat
--     (FrequencyWords order, Data_lang.lua; at least TYPO_RATIO times).
-- Nothing decides, or the typed word is itself a common word we do not
-- know: the word stays grey, as before. Runs before the grammar passes,
-- so the fixed word is read like any other known word.
---------------------------------------------------------------------------
local TYPO_RATIO = 30
local SUBJ_KIND = { ja = 1, ty = 2, on = 3, ona = 3, ono = 3, my = 4, vy = 5, oni = 6, ony = 6 }
-- after a preposition comes no verb ("na bosss" is not a verb form)
local TYPO_PREP = {}
for w in gfind("v vo na do z zo s so od k ku pre za po pri o bez cez u ve ze ke pod nad pred medzi mezi pro", "%S+") do TYPO_PREP[w] = true end
CT.typoRatio = TYPO_RATIO

-- position of a word in the frequency list of the line's language (the
-- other language counts three times further down); nil = not listed
local function freqPos(pair, w)
    local F = CT.freqText
    if not F then
        local src = CT.freqWords
        if not src then return nil end
        F = { sk = " " .. strgsub(src.sk or "", "%s+", " ") .. " ", cs = " " .. strgsub(src.cs or "", "%s+", " ") .. " " }
        CT.freqText, CT.freqWords = F, nil
    end
    local a, b = F.sk, F.cs
    if pair.czLine then a, b = F.cs, F.sk end
    local k = " " .. w .. " "
    local p = strfind(a, k, 1, true)
    if p then return p end
    p = strfind(b, k, 1, true)
    if p then return p * 3 end
    return nil
end

local function chooseTypo(pair, toks, i, cands, typed)
    local P = pair.phrases
    local p1, p2, n1, n2 = toks[i - 1], toks[i - 2], toks[i + 1], toks[i + 2]
    local subj, subjN = nil, 0
    for j = 1, tgetn(toks) do
        local sk = j ~= i and SUBJ_KIND[toks[j].key]
        if sk and sk ~= subj then subj = sk; subjN = subjN + 1 end
    end
    if subjN ~= 1 then subj = nil end
    local list, top = {}, 0
    for c = 1, tgetn(cands) do
        local d = cands[c]
        local ck = d.k
        if ck ~= "" and not strfind(ck, " ") and P[ck] ~= nil then
            local ph = 0
            if p1 and P[p1.key .. " " .. ck] then ph = ph + 1 end
            if n1 and P[ck .. " " .. n1.key] then ph = ph + 1 end
            if p1 and p2 and P[p2.key .. " " .. p1.key .. " " .. ck] then ph = ph + 1 end
            if p1 and n1 and P[p1.key .. " " .. ck .. " " .. n1.key] then ph = ph + 1 end
            if n1 and n2 and P[ck .. " " .. n1.key .. " " .. n2.key] then ph = ph + 1 end
            local ag = 0
            local vk = pair.verbKind[ck]
            if p1 and TYPO_PREP[p1.key] and (vk or pair.infinitive[ck]) then ag = -2 end
            if subj and type(vk) == "number" and vk >= 1 and vk <= 6 then
                if vk == subj then ag = 1 else ag = -1 end
            end
            tinsert(list, { d = d, ph = ph, ag = ag })
            if ph > top then top = ph end
        end
    end
    if tgetn(list) == 0 then return nil, "none" end
    -- 1. phrase with the neighbours
    local g = {}
    for c = 1, tgetn(list) do if list[c].ph == top then tinsert(g, list[c]) end end
    if top > 0 and tgetn(g) == 1 then return g[1].d, "phrase" end
    -- 2. verb form that fits the subject; no verb after a preposition
    local agree, keep = {}, {}
    for c = 1, tgetn(g) do
        if g[c].ag == 1 then tinsert(agree, g[c]) end
        if g[c].ag > -2 then tinsert(keep, g[c]) end
    end
    if tgetn(keep) == 1 and tgetn(g) > 1 then return keep[1].d, "preposition" end
    if tgetn(keep) >= 1 then g = keep end
    if tgetn(agree) == 1 then
        local others = true
        for c = 1, tgetn(g) do if g[c] ~= agree[1] and g[c].ag >= 0 then others = false end end
        if others then return agree[1].d, "subject" end
    end
    -- 3. by far the more common word; an English game word (mount, boss)
    -- is rare in the list's everyday speech, so it never loses that way
    local other = pair.otherPair and CT.pairs[pair.otherPair]
    for c = 1, tgetn(g) do
        if other and other.phrases[CT.lower(g[c].d.w)] then return nil, "gameword" end
    end
    local best, bp, second = nil, nil, nil
    for c = 1, tgetn(g) do
        local fp = freqPos(pair, CT.lower(CT.stripAccents(g[c].d.w)))
        if fp then
            if not bp or fp < bp then second = bp; best, bp = g[c], fp
            elseif not second or fp < second then second = fp end
        end
    end
    if not best then return nil, "nofreq" end
    -- a common word we do not know is not a typo
    local tp = freqPos(pair, CT.lower(CT.stripAccents(typed)))
    if tp and tp < bp * TYPO_RATIO then return nil, "typedword" end
    -- every fix must be in the list: game words (mount, pullnem) are rare
    -- in the list's everyday speech, so an unlisted fix may be the one meant
    for c = 1, tgetn(g) do
        if not freqPos(pair, CT.lower(CT.stripAccents(g[c].d.w))) then return nil, "unlisted" end
    end
    CT.lastTypoRatio = second and (second / bp) or 999
    if second and second >= bp * TYPO_RATIO then return best.d, "frequency" end
    return nil, "close"
end

-- 0.8.26: an idiom of several words becomes one token, so no grammar
-- rule takes it apart ("je mi to ukradnuté" = I don't care)
function CT.matchIdioms(pair, toks)
    local I = pair.idioms
    if not I or (pair.maxIdiom or 1) < 2 then return end
    local i = 1
    while i < tgetn(toks) do
        local n = tgetn(toks) - i + 1
        if n > pair.maxIdiom then n = pair.maxIdiom end
        while n >= 2 do
            local ks = {}
            for j = i, i + n - 1 do ks[j - i + 1] = toks[j].wraw or toks[j].key end
            local key = tconcat(ks, " ")
            -- (0.8.42: "bez teba by sme to nedali" is "would", not the idiom)
            if I[key] and not (toks[i - 1] and toks[i - 1].key == "by") then
                toks[i] = { key = key, phrase = true, idiom = true }
                for j = 1, n - 1 do tremove(toks, i + 1) end
                break
            end
            n = n - 1
        end
        i = i + 1
    end
end

function CT.typoContext(pair, toks)
    if not pair.typos then return end
    local mk = pair.czLine and "fuzzyMultiCz" or "fuzzyMulti"
    for i = 1, tgetn(toks) do
        local t = toks[i]
        local k = t.key
        if t.orig and k ~= "" and pair.phrases[k] == nil and not (t.acc and pair.phrases[t.acc])
           and not isNumber(k) and not isPlaceholder(k) and not pair.neutral[k] and not strfind(k, " ")
           and not (pair.fallback and pair.fallback[k]) and not (pair.fallbackCz and pair.fallbackCz[k])
           and not (pair.enWords and pair.enWords[rawKey(pair, t.orig)])
           and not (toks[i - 1] and pair.phrases[toks[i - 1].key .. " " .. k])
           and not (toks[i + 1] and pair.phrases[k .. " " .. toks[i + 1].key]) then
            local slot = false
            for _, tbl in pairs(pair.slotTables) do if tbl[k] then slot = true end end
            if not slot then fuzzy(pair, t.orig) end
            local cands = not slot and pair[mk] and pair[mk][t.orig]
            if cands then
                local d, why = chooseTypo(pair, toks, i, cands, t.orig)
                if CT.DEBUGTYPO then CT.DEBUGTYPO(pair, t.orig, d and d.k, cands, why) end
                if d then
                    t.key = d.k
                    t.typo = true
                    t.exp = nil
                end
            end
        end
    end
end

---------------------------------------------------------------------------
-- Word / phrase fallback (greedy longest match)
---------------------------------------------------------------------------

-- Translate toks[first..last]. Returns text, known, unknown.
-- 0.8.30: "buff plz" is not "buff prosím": plz / pls is English shorthand as
-- much as Slovak, so with only weak words around it (words both languages
-- type) it does not prove a Slovak line
local PLZ = { plz = true, pls = true }
function PLZ.only(toks, a, b)
    local hit = false
    for i = a, b do
        local t = toks[i]
        if not t.weak then return false end
        if PLZ[strlower(t.orig or "")] then hit = true end
    end
    return hit
end

local function greedy(pair, toks, first, last, overlay)
    local out, known, unknown = {}, 0, 0
    local maxn = pair.maxPhrase or 1
    local i = first
    while i <= last do
        local done = false
        local n = last - i + 1
        if n > maxn then n = maxn end
        -- "za 10 minút" / "za deset minut" = "in 10 minutes" (but "za 5g"
        -- stays "for 5g"): only before a number and a word of time
        local tp = pair.timePrep and pair.timePrep[toks[i].key]
        if tp and i + 2 <= last then
            local nk = toks[i + 1].key
            local t4 = toks[i + 4]
            -- 0.8.13: not "ve tři čtvrtě na deset" (a clock time phrase)
            if (isNumber(nk) or pair.numberWords[nk]) and pair.timeWords[toks[i + 2].key]
               and not (t4 and pair.phrases[nk .. " " .. toks[i + 2].key .. " " .. toks[i + 3].key .. " " .. t4.key]) then
                tinsert(out, tp)
                known = known + 1
                i = i + 1
                n = 0
                done = true
            end
        end
        -- 0.8.27: a word the grammar step put in its form (or dropped);
        -- phrases of several words never start on such a word
        if toks[i].gdrop and not done then
            known = known + 1
            i = i + 1
            n = 0
            done = true
        elseif toks[i].gv and not done then
            tinsert(out, toks[i].gv)
            -- a game word the same in both languages (boss, quest) proves nothing
            if not (pair.neutral[toks[i].key] or toks[i].gv == toks[i].key) then known = known + 1 end
            i = i + 1
            n = 0
            done = true
        end
        -- no phrase of several words over a word the grammar step changed
        if n > 1 then
            for j = i + 1, i + n - 1 do
                if toks[j].gv or toks[j].gdrop then n = j - i; break end
            end
        end
        while n >= 1 and not done do
            local ks = {}
            for j = i, i + n - 1 do tinsert(ks, toks[j].key) end
            local key = tconcat(ks, " ")
            local v = (overlay and overlay[key]) or pair.phrases[key]
            -- on a Czech line, a word that was rewritten into Slovak
            -- (nebyl -> nebol) keeps its Slovak meaning
            if n == 1 and toks[i].exp and pair.basePhrases then
                v = (overlay and overlay[key]) or pair.basePhrases[key]
            end
            if n == 1 and toks[i].acc and pair.phrases[toks[i].acc] then v = pair.phrases[toks[i].acc] end
            if v and n == 1 and INF(pair, toks[i]) and pair.infinitivePrefix
               and strsub(v, 1, strlen(pair.infinitivePrefix)) ~= pair.infinitivePrefix then
                v = pair.infinitivePrefix .. v
            end
            if v then
                if v ~= "" then tinsert(out, v) end
                if n > 1 and not PLZ.only(toks, i, i + n - 1) then toks[i].phrase = true end
                if not (n == 1 and toks[i].weak) then
                    known = known + n
                end
                i = i + n
                done = true
            elseif pair.slotTables.dungeon and pair.slotTables.dungeon[key]
                   and not (n == 1 and pair.phrases[key] == nil and toks[i].weak) then
                tinsert(out, pair.slotTables.dungeon[key])
                i = i + n
                done = true
            end
            n = n - 1
        end
        if not done then
            local t = toks[i]
            if isNumber(t.key) or isPlaceholder(t.key) or pair.neutral[t.key] then
                tinsert(out, t.orig)
            else
                -- a form the Wiktionary lists hold as typed is not a typo
                local v
                if not ((pair.fallback and pair.fallback[t.key]) or (pair.fallbackCz and pair.fallbackCz[t.key])) then
                    v = fuzzy(pair, t.orig)
                end
                local fv, fn = nil, 0
                if not v and pair.fallback then
                    -- Slovak Wiktionary first, Czech second (the other way
                    -- round on a Czech line)
                    local A, AI, B, BI = pair.fallback, pair.fallbackInf, pair.fallbackCz, pair.fallbackCzInf
                    if pair.czLine then A, AI, B, BI = B, BI, A, AI end
                    local m = pair.fallbackMax or 1
                    if m > last - i + 1 then m = last - i + 1 end
                    while m >= 1 and not fv do
                        local ks = {}
                        for j = i, i + m - 1 do tinsert(ks, toks[j].key) end
                        local key = tconcat(ks, " ")
                        local inf
                        fv, inf = A[key], AI[key]
                        if not fv and B then fv, inf = B[key], BI[key] end
                        if fv then
                            fn = m
                            if m == 1 and inf and pair.infinitivePrefix
                               and strsub(fv, 1, strlen(pair.infinitivePrefix)) ~= pair.infinitivePrefix then
                                fv = pair.infinitivePrefix .. fv
                            end
                        end
                        m = m - 1
                    end
                end
                if v then
                    if v ~= "" then tinsert(out, v) end
                    known = known + 1
                    t.typo = true
                elseif fv then
                    if fv ~= "" then tinsert(out, fv) end
                    known = known + fn
                    t.typo = true   -- counts as proof the line is in this language
                    i = i + fn - 1
                else
                    -- unknown: kept exactly as typed, between \1 and \2
                    -- marks so the caller can colour it
                    tinsert(out, "\1" .. t.orig .. "\2")
                    unknown = unknown + 1
                end
            end
            i = i + 1
        end
    end
    return tconcat(out, " "), known, unknown
end

---------------------------------------------------------------------------
-- Template matching
---------------------------------------------------------------------------

local matchParts -- forward

local function slotLookup(pair, slot, toks, i, n)
    local tbl = pair.slotTables[slot]
    if not tbl then return nil end
    local ks = {}
    for j = i, i + n - 1 do tinsert(ks, toks[j].key) end
    return tbl[tconcat(ks, " ")]
end

-- Returns a list of captures (strings) or nil; also known/unknown counts.
matchParts = function(pair, parts, p, toks, i, caps, stats)
    local np, nt = tgetn(parts), tgetn(toks)
    if p > np then
        if i > nt then return caps, stats end
        return nil
    end
    local part = parts[p]
    if part.lit then
        if i <= nt and toks[i].key == part.lit then
            local r, s = matchParts(pair, parts, p + 1, toks, i + 1, caps,
                { stats[1] + 1, stats[2], (stats[3] or "") .. i .. "," })
            if r then return r, s end
        end
        if part.optional then
            return matchParts(pair, parts, p + 1, toks, i, caps, stats)
        end
        return nil
    end

    local slot = part.slot
    local function try(value, used, k, u)
        local c2 = {}
        for x = 1, tgetn(caps) do c2[x] = caps[x] end
        tinsert(c2, value)
        return matchParts(pair, parts, p + 1, toks, i + used, c2,
            { stats[1] + k, stats[2] + u, stats[3] })
    end

    if i > nt then return nil end
    if slot == "n" then
        if isNumber(toks[i].key) then return try(toks[i].key, 1, 0, 0) end
        return nil
    elseif slot == "name" then
        return try(toks[i].orig, 1, 0, 0)
    elseif slot == "rest" or pair.overlayTables[slot] then
        -- one or more tokens, translated with the fallback
        local overlay = pair.overlayTables[slot]
        for len = nt - i + 1, 1, -1 do
            local txt, k, u = greedy(pair, toks, i, i + len - 1, overlay)
            local r, s = try(txt, len, k, u)
            if r then return r, s end
        end
        return nil
    elseif slot == "word" then
        local txt, k, u = greedy(pair, toks, i, i)
        return try(txt, 1, k, u)
    else
        -- table slot (dungeon, class, role, ...): may span several words
        local maxlen = 1
        if slot == "dungeon" then maxlen = pair.dungeonMax or 1 end
        if maxlen > nt - i + 1 then maxlen = nt - i + 1 end
        for len = maxlen, 1, -1 do
            local v = slotLookup(pair, slot, toks, i, len)
            if v then
                local r, s = try(v, len, len, 0)
                if r then return r, s end
            end
        end
        return nil
    end
end

local function fillTemplate(out, caps)
    return (strgsub(out, "{(%d)}", function(d)
        return caps[tonumber(d)] or ""
    end))
end

local function tryTemplates(pair, toks)
    -- a whole part that is a known phrase beats any template
    local ks = {}
    for i = 1, tgetn(toks) do ks[i] = toks[i].key end
    local whole = pair.phrases[tconcat(ks, " ")]
    if tgetn(toks) == 1 and toks[1].acc and pair.phrases[toks[1].acc] then whole = pair.phrases[toks[1].acc] end
    -- 0.8.26: a line-only meaning beats both (and proves the language)
    local lo = pair.lineOnly[tconcat(ks, " ")]
    if lo then
        whole = lo
        for i = 1, tgetn(toks) do toks[i].phrase = true end
    end
    if whole and whole ~= "" then
        if tgetn(toks) > 1 and not PLZ.only(toks, 1, tgetn(toks)) then toks[1].phrase = true end
        if tgetn(toks) == 1 and toks[1].weak then return whole, 0, 0 end
        return whole, tgetn(toks), 0
    end
    -- templates are for short chat lines; long parts go word by word
    -- (keeps the cost of a spammy 255-character line small)
    if tgetn(toks) > 14 then return nil end
    -- longest known phrase at the start of the line ("mám rád" ...)
    local lead = 0
    local nt = tgetn(toks)
    for n = 2, math.min(pair.maxPhrase or 1, nt) do
        local kk = {}
        for i = 1, n do kk[i] = toks[i].key end
        if pair.phrases[tconcat(kk, " ")] then lead = n end
    end
    local list = pair.compiledTemplates
    for t = 1, tgetn(list) do
        -- "mám <rest>" must not eat the phrase "mám rád": skip a template
        -- whose fixed words are fewer than that phrase and then take <rest>
        local parts = list[t].parts
        local lits = 0
        while parts[lits + 1] and parts[lits + 1].lit and not parts[lits + 1].optional do lits = lits + 1 end
        local nextp = parts[lits + 1]
        local skip = lead > lits and lits > 0 and nextp and (nextp.slot == "rest" or (pair.grammarLang and nextp.slot == "verb"))
        -- 0.8.5: "predám ti to" is not a trade ad (see markAspect)
        if toks[1].noTrade and parts[1] and parts[1].lit == toks[1].key then skip = true end
        local caps, stats
        if not skip then caps, stats = matchParts(pair, parts, 1, toks, 1, {}, { 0, 0 }) end
        if caps then
            CT.tplLits = stats[3] or ""
            return fillTemplate(list[t].out, caps), stats[1], stats[2]
        end
    end
    return nil
end

-- 0.8.27: how many words at the start of the part are the fixed words of the
-- template that matches it (the English grammar step leaves those alone);
-- the whole part when it is one phrase
function CT.TemplateLits(pair, toks)
    CT.tplLits = nil
    -- a dry run: the marks it leaves on the words are put back
    local keep = {}
    for i = 1, tgetn(toks) do keep[i] = { toks[i].phrase, toks[i].typo } end
    local r = tryTemplates(pair, toks)
    for i = 1, tgetn(toks) do toks[i].phrase, toks[i].typo = keep[i][1], keep[i][2] end
    if not r then return nil end
    if not CT.tplLits then return true end
    local pos = {}
    for d in gfind(CT.tplLits, "(%d+),") do pos[tonumber(d)] = true end
    return pos
end

---------------------------------------------------------------------------
-- Public: translate one chat line
---------------------------------------------------------------------------

-- Things protected from tokenizing and put back unchanged afterwards.
local SMILEYS = { ":%)", ":%-%)", ":D", ":%(", ":%-%(", ";%)", ":P", ":p",
                  "xD", "XD", "<3", ":O", ":o" }

-- 0.8.40: "ho ho ho!" is laughter, not "him him him". CT.soundRuns finds
-- the runs in a line and gives each one to fn, which returns what to put
-- there. A run is two or more "ho" (HO, hooo, hoho) with only spaces and
-- signs between them. In "zabi ho! ho ho ho" the first one is a real "him":
-- it stands right after a Slovak or Czech word and a sign follows it.
do
local function isHo(w) return strfind(w, "^[Hh][Oo]+$") end
-- a word of the language that English does not have
local function slavic(pair, w)
    local k = rawKey(pair, w)
    if pair.enWords and pair.enWords[k] == 1 or strfind(k, "^ctph") then return false end
    return pair.phrases[k] or pair.expand[k] or (pair.fallback and pair.fallback[k]) or strfind(w, "[\128-\255]")
end
function CT.soundRuns(pair, msg, fn)
    if not strfind(msg, "[Hh][Oo]") then return msg end
    local ws = {}
    for a, w, b in gfind(msg, "()([%w'\128-\255]+)()") do tinsert(ws, { w = w, a = a, b = b }) end
    local function gap(i) return strsub(msg, ws[i].b, ws[i + 1].a - 1) end
    local out, pos, i, n = {}, 1, 1, tgetn(ws)
    while i <= n do
        local w = ws[i].w
        -- hoho, hohoho, Hohohooo
        local joined = strfind(strgsub(strlower(w), "o+", "o"), "^hoho[ho]*$") and not strfind(strlower(w), "hh")
        if isHo(w) or joined then
            local j = i
            while j < n and not joined and isHo(ws[j + 1].w) and strfind(gap(j), "^[%s%p]+$") and not strfind(gap(j), "|", 1, true) do j = j + 1 end
            local a, b = i, j
            if b > a then
                if a > 1 and strfind(gap(a), "%p") and not strfind(gap(a), "^%-") and strfind(gap(a - 1), "^%s+$") and slavic(pair, ws[a - 1].w) then a = a + 1 end
                if b < n and strfind(gap(b - 1), "[%.,!%?;:]") and strfind(gap(b), "^%s+$") and slavic(pair, ws[b + 1].w) then b = b - 1 end
            end
            if joined or b > a then
                tinsert(out, strsub(msg, pos, ws[a].a - 1))
                tinsert(out, fn(strsub(msg, ws[a].a, ws[b].b - 1)))
                pos = ws[b].b
            end
            i = j
        end
        i = i + 1
    end
    tinsert(out, strsub(msg, pos))
    return tconcat(out)
end
-- Other sounds that are also small Slovak or Czech words ("da da da",
-- "ta ta ta", "nom nom"): said twice in a row they do not prove the
-- language. Real words people do repeat (ano ano, ne ne, pa pa) are not here.
local SOUND = {}
for w in gfind("ak az ba bum ci da ja ju ke ku lala mu nom nu od po su ta ul vi vo vy za zo", "%S+") do SOUND[w] = true end
function CT.soundWords(pair, msg)
    local found, last, stop, ho, other = nil, nil, 0, nil, false
    for a, w, b in gfind(msg, "()([%w'\128-\255]+)()") do
        local k = strlower(w)
        -- "what a ho", "ho hey ho": a "ho" with no Slovak or Czech word near it
        if isHo(w) then ho = k elseif slavic(pair, w) then other = true end
        if k == last and SOUND[k] and strfind(strsub(msg, stop, a - 1), "^[%s%p]+$") then
            found = found or {}
            found[k] = true
        end
        last, stop = k, b
    end
    if ho and not other then found = found or {} found[ho] = true end
    return found
end
end

local protectNames
local function protect(msg, store, pair, names)
    if pair then msg = protectNames(pair, msg, store, names) end
    local function ph(s)
        tinsert(store, s)
        return " ctph" .. tgetn(store) .. " "
    end
    -- item, spell, quest, enchant and player links
    msg = strgsub(msg, "|c%x%x%x%x%x%x%x%x|H.-|h.-|h|r", ph)
    msg = strgsub(msg, "|H.-|h.-|h", ph)
    -- stray colour codes
    msg = strgsub(msg, "|c%x%x%x%x%x%x%x%x", "")
    msg = strgsub(msg, "|r", "")
    for i = 1, tgetn(SMILEYS) do
        msg = strgsub(msg, SMILEYS[i], ph)
    end
    if pair and pair.englishGrammar then msg = CT.soundRuns(pair, msg, ph) end
    if pair and pair.englishGrammar and CT.keepNames and not CT.noNames then msg = CT.keepNames(pair, msg, ph) end
    if pair and CT.keepSlang then msg = CT.keepSlang(pair, msg, ph) end
    -- 0.8.15: words in quotes keep their quotes ("pažravosť" -> "gluttony")
    if pair and pair.englishGrammar then
        local _, nq = strgsub(msg, '"', '"')
        if nq == 2 then
            msg = strgsub(msg, '"([^"]+)"', function(inner) return ph('"\6') .. inner .. ph('\6"') end)
        end
    end
    -- 0.8.9: "snehulienka + 7 tupajzlíkov": keep a "+" that stands alone
    -- (Slovak / Czech to English only)
    if pair and pair.englishGrammar then
        msg = strgsub(" " .. msg .. " ", "%s%+%s", function() return ph("+") end)
    end
    return msg
end

-- 0.8.7: names of players in the group / chat, also in the forms Czech and
-- Slovak give them ("kam letíš, Dresiku" = "where are you flying, Dresik";
-- Marek -> Marku, Thalisa -> Thaliso). They are kept as the name, never
-- translated. Short forms that are also words (mám, som) are left alone.
local NAME_END = { "u", "e", "i", "a", "ovi", "em", "om", "ove", "ovia" }
local NAME_END_A = { "o", "u", "y", "e", "ou", "i" }
local function nameForms(pair, names)
    local forms = {}
    if not names then return forms end
    local function add(f, name)
        if strlen(f) < 3 or forms[f] then return end
        local known = pair.phrases[f] or pair.expand[f]
        if (known and strlen(f) <= 4) or (pair.enWords and pair.enWords[f] == 1) then return end
        forms[f] = name
    end
    for _, name in pairs(names) do
        if type(name) == "string" and strlen(name) >= 3 then
            local b = rawKey(pair, name)
            add(b, name)
            if strfind(b, "a$") then
                local st = strsub(b, 1, -2)
                for i = 1, tgetn(NAME_END_A) do add(st .. NAME_END_A[i], name) end
            elseif strfind(b, "[bcdfghjklmnpqrstvwxz]$") then
                local st = b
                -- Marek -> Marku, Kubec -> Kubci
                if strfind(b, "[^aeiouy]ek$") then st = strsub(b, 1, -3) .. "k"
                elseif strfind(b, "[^aeiouy]ec$") then st = strsub(b, 1, -3) .. "c"; add(strsub(b, 1, -3) .. "ce", name) end
                for i = 1, tgetn(NAME_END) do add(st .. NAME_END[i], name) end
                if st ~= b then for i = 1, tgetn(NAME_END) do add(b .. NAME_END[i], name) end end
            end
        end
    end
    return forms
end
CT.NameForms = nameForms

protectNames = function(pair, text, store, names)
    if not names or not next(names) then return text end
    local forms = nameForms(pair, names)
    if not next(forms) then return text end
    return (strgsub(text, "[%w'\128-\255]+", function(w)
        local n = forms[rawKey(pair, w)]
        if n then
            tinsert(store, n)
            return "ctph" .. tgetn(store)
        end
        return w
    end))
end

local function restore(text, store)
    text = strgsub(text, "[Cc]tph(%d+)", function(d)   -- "Ctph1" at the start of a sentence
        return store[tonumber(d)] or ""
    end)
    -- quote marks (see protect): no space on the inner side
    text = strgsub(strgsub(text, '"\6%s*', '"'), '%s*\6"', '"')
    return text
end

local UPPER2 = {
    ["á"]="Á", ["ä"]="Ä", ["č"]="Č", ["ď"]="Ď", ["é"]="É", ["í"]="Í", ["ĺ"]="Ĺ", ["ľ"]="Ľ",
    ["ň"]="Ň", ["ó"]="Ó", ["ô"]="Ô", ["ŕ"]="Ŕ", ["š"]="Š", ["ť"]="Ť", ["ú"]="Ú", ["ý"]="Ý", ["ž"]="Ž",
    ["ě"]="Ě", ["ř"]="Ř", ["ů"]="Ů",
}
local LOWER2 = {}
for k, v in pairs(UPPER2) do LOWER2[v] = k end
local function lowerFirst(s)
    local two = strsub(s, 1, 2)
    if LOWER2[two] then return LOWER2[two] .. strsub(s, 3) end
    -- keep "I" and abbreviations such as "LFG", "WTS" as they are
    if strfind(s, "^I[%s']") or strfind(s, "^%u%u") then return s end
    return (strgsub(s, "^(%u)", strlower))
end
local function upperFirst(s)
    local two = strsub(s, 1, 2)
    if UPPER2[two] then return UPPER2[two] .. strsub(s, 3) end
    return (strgsub(s, "^(%l)", strupper))
end

---------------------------------------------------------------------------
-- English grammar pass (0.8.4), for pairs with englishGrammar = true.
-- Slovak and Czech have no articles and a free word order; this puts
-- "a/an/the" in, plural after numbers, "there is/are", and moves a few
-- words to where English wants them. It works on the English words only,
-- with word lists made from the dictionaries (nouns, adjectives, verbs).
---------------------------------------------------------------------------

local function wordSet(s)
    local t = {}
    for w in gfind(s, "%S+") do t[w] = true end
    return t
end

local DET = wordSet("a an the my your his her its our their this that these those some any no every each all "
    .. "another other one two three four five six seven eight nine ten eleven twelve twenty thirty forty fifty "
    .. "hundred few several many much more most enough which what whose such both either neither half lot "
    .. "less least whole same own last next first second third")
local NUMPL = wordSet("two three four five six seven eight nine ten eleven twelve fifteen twenty thirty forty "
    .. "fifty hundred few several many these those")
-- contractions that are not possessives
local CONTR = wordSet("that's it's there's what's he's she's who's here's where's let's how's")
-- "the" before a place: in the cave, near the bank
local PLACE = wordSet("in on at into near from behind under above by through inside outside around across "
    .. "toward towards onto to about over along alongside")
-- "a" after these: with a healer, as a mage
local PREP_A = wordSet("with without as like")
-- prepositions after which a noun gets no article
local PREP_NONE = wordSet("of until till per")
-- places and words that take no article after a preposition
local NOART = wordSet("quarter half home town school work bed time lunch dinner breakfast night midnight morning evening "
    .. "noon today tomorrow yesterday tonight church class court sea hand foot fire mind line hold sale stock "
    .. "half fun use place order care charge chat mail phone email whisper level lvl cooldown")
-- uncountable: no "a"
local UNCOUNT = wordSet("hundred thousand million dozen shopping fishing hunting mushroom gold silver copper money xp exp experience loot gear armor armour cloth leather ore wool "
    .. "silk linen mageweave runecloth water food help work damage health mana fun luck advice information "
    .. "equipment stuff bread meat honor honour reputation rep grass sand wood iron mithril thorium tin music "
    .. "weather fire ice poison blood milk beer wine coffee tea sugar salt traffic internet lag time homework "
    .. "pizza rice soup cheese chocolate meat fish news progress knowledge space air light dps tanking healing "
    .. "pvp pve aggro threat respect peace war love hate sleep payment rain snow money")
-- English verbs that are also nouns are read as verbs unless an
-- adjective or a preposition comes before them
local EXTRA_VERBS = wordSet("have has had get got go went come came need want make made take took see saw know "
    .. "knew think thought say said tell told give gave find found buy bought sell sold play played kill killed "
    .. "help heal tank run walk fly ride sit stand wait look looking going coming doing playing waiting is are was "
    .. "were be been am do does did can could will would should must may might let lets join invite trade loot "
    .. "pull wipe farm craft lost lose win won fight attack call called")
local ADJ_EXTRA = wordSet("bugged new old good bad nice big small great best better worse worst long short high low strong "
    .. "weak fast slow cheap expensive rare epic blue green purple full empty free whole huge enormous dark hard "
    .. "easy heavy dead alive ready real true main quick little cool fine dried strange random last next first "
    .. "only single same other own french")
local STOPN = wordSet("i you he she it we they me him her us them this that there here now then today tomorrow "
    .. "yesterday something anything nothing everything someone anyone everyone nobody one ones home way time "
    .. "a an the and or but if so no yes not too very just also still already only even well back up down out "
    .. "off away again soon later never always often sometimes where what who how why when which whom whose "
    .. "right left forward backward ahead together alone else instead")
-- game words the dictionaries do not hold as nouns
local GAME_NOUNS = wordSet("movie buff healer tank boss quest raid dungeon group guild mount item weapon sword shield helmet "
    .. "bag reward bank inn instance party player character pet trainer vendor merchant key horse wolf cave forest "
    .. "town city road way auction house mob elite drop recipe potion flask scroll ring necklace bow staff "
    .. "trinket healthstone debuff ticket event class noob gm lane "
    .. "wand dagger mace axe spell skill talent level zone portal boat ship zeppelin")
-- nouns that are nearly always "the" after a verb: killed the boss
local DEF_PREF = wordSet("boss way road key door room bank inn raid world server game end rest password account flag")
-- with the guild, with the group (not "with a guild")
local DEF_WITH = wordSet("guild group party raid team")
-- after these the next word is a verb: "must feed", "can buy"
local MODAL = wordSet("must can could will would should might may don't didn't won't can't let's please")
-- after "am / is / was" only a role ("a warrior") or an adjective + noun
-- ("a hard boss") gets "a": "I am poor" stays as it is
local BE = wordSet("am is are was were i'm you're we're they're he's she's it's that's 's be been")
local ROLE = wordSet("warrior mage priest rogue hunter paladin shaman druid warlock player healer tank noob "
    .. "newbie beginner friend leader officer member main alt gnome dwarf human elf orc troll tauren undead")
-- plural "the" only for these: in the mountains (not "on the repairs")
local PLACE_PL = wordSet("in near into inside through across around")
-- English plurals that do not end in s
local IRREG_PL = wordSet("people children men women feet teeth mice police sheep fish deer")
local HAVE = wordSet("have has had got get need needs want wants buy sell find found lost bought sold took take "
    .. "see saw is are was were")
local SUBJ = wordSet("i you we they he she it who to will can can't won't don't didn't would could should must")
-- the "I" form given as "-ing" in the dictionary: "going home" -> "I'm going home"
local ING_START = wordSet("going waiting looking coming playing leaving heading doing sitting standing staying")
local THERE_START = wordSet("a an the some many much few several no two three four five six seven eight nine ten lots")
local CLASS = wordSet("warrior mage priest rogue hunter paladin shaman druid warlock healer tank")
local PLACES = { "ironforge", "stormwind", "orgrimmar", "undercity", "darnassus", "thunder bluff", "booty bay",
    "gadgetzan", "ratchet", "westfall", "duskwood", "stranglethorn", "tanaris", "the barrens", "ashenvale",
    "azeroth", "kalimdor", "ragnaros", "onyxia", "nefarian", "kronos", "elwynn", "redridge", "teldrassil",
    "durotar", "mulgore", "tirisfal", "silverpine", "hillsbrad", "arathi", "badlands", "felwood", "winterspring",
    "silithus", "feralas", "desolace", "darkshore", "loch modan", "dun morogh", "wetlands", "searing gorge",
    "burning steppes", "blackrock", "molten core", "blackwing lair", "zul'gurub", "naxxramas", "scholomance",
    "stratholme", "deadmines", "wailing caverns", "shadowfang", "gnomeregan", "uldaman", "maraudon",
    "zul'farrak", "sunken temple", "dire maul", "alterac", "warsong" }

local EN -- the word lists, made on first use
local CLAUSE_END = wordSet("and but because so that when if or then while")
local function englishSets(pair)
    if EN then return EN end
    EN = { noun = {}, plural = {}, adj = {}, verb = {} }
    local function addNoun(v)
        if type(v) == "string" and strfind(v, "^%l+$") and not STOPN[v] then
            EN.noun[v] = true
            local p = CT.enPlural(v)
            if p ~= v then EN.plural[p] = v end
        end
    end
    local function addAdj(v)
        if type(v) == "string" and strfind(v, "^%l+$") then EN.adj[v] = true end
    end
    local L = pair.lemmas or {}
    for _, lang in ipairs({ "sk", "cs" }) do
        if L[lang] then
            for _, v in pairs(L[lang].n) do addNoun(v) end
            for _, v in pairs(L[lang].a) do addAdj(v) end
        end
    end
    -- Wiktionary glosses adjectives like mečový as "sword": a word that is
    -- a noun stays a noun, except the plain adjectives listed above
    for w in pairs(EN.noun) do EN.adj[w] = nil end
    for w in pairs(ADJ_EXTRA) do EN.adj[w] = true; EN.noun[w] = nil end
    for p, b in pairs(CT.englishBase or {}) do EN.verb[p] = true; EN.verb[b] = true end
    for w in pairs(EXTRA_VERBS) do EN.verb[w] = true end
    -- 0.8.34: mostly nouns in chat (going to the raid)
    EN.verb.raid, EN.verb.enchant = nil, nil

    -- glosses like "killed", "sold" are verbs here, not adjectives
    for w in pairs(EN.adj) do
        if (EN.verb[w] or isEnPast(w) or STOPN[w]) and not ADJ_EXTRA[w] then EN.adj[w] = nil end
    end
    for w in pairs(GAME_NOUNS) do EN.noun[w] = true; EN.adj[w] = nil; EN.plural[CT.enPlural(w)] = w end
    for w in pairs(STOPN) do EN.noun[w] = nil; EN.plural[w] = nil end
    for w in pairs(DET) do EN.noun[w] = nil; EN.adj[w] = nil; EN.plural[w] = nil end
    -- prepositions and other small words are never nouns or adjectives
    for _, set in ipairs({ PLACE, PREP_A, PREP_NONE, CLAUSE_END, SUBJ, HAVE, CONTR }) do
        for w in pairs(set) do EN.noun[w] = nil; EN.adj[w] = nil; EN.plural[w] = nil end
    end
    for _, w in ipairs({ "for", "and", "or", "not", "too", "very", "just", "than", "then", "there", "here" }) do
        EN.noun[w] = nil; EN.adj[w] = nil
    end
    setmetatable(EN.adj, { __index = CT.extraAdj })
    -- 0.8.5: "helping", "cleaning" are verbs ("I'm helping a friend"),
    -- unless they are nouns or adjectives here (summoning stone, fishing)
    for _, g in pairs(CT.progIng or {}) do
        if not strfind(g, " ") and not EN.noun[g] and not EN.adj[g] and not EN.plural[g] then EN.verb[g] = true end
    end
    return EN
end

local function article(w)
    local l = strlower(w)
    if strfind(l, "^[aeiou]") and not strfind(l, "^uni") and not strfind(l, "^use") and not strfind(l, "^usu")
       and not strfind(l, "^eu") and not strfind(l, "^one") then return "an" end
    if strfind(l, "^hour") or strfind(l, "^honest") or strfind(l, "^honou?r") then return "an" end
    return "a"
end

-- moves the words after position i (up to the end of the clause) in front
-- of the words i..j: "had for lunch fries" -> "had fries for lunch"
local function moveAfterObject(ws, i, j)
    local k = j + 1
    local last = nil
    while ws[k] and not CLAUSE_END[ws[k].core] do
        last = k
        if ws[k].punct ~= "" then break end
        k = k + 1
    end
    if not last then return false end
    -- the moved words take the clause's punctuation with them
    local p = ws[last].punct
    ws[last].punct = ""
    local moved = {}
    for m = i, j do tinsert(moved, ws[m]) end
    for m = i, j do tremove(ws, i) end
    local at = last - (j - i + 1) + 1
    for m = tgetn(moved), 1, -1 do tinsert(ws, at, moved[m]) end
    ws[at + tgetn(moved) - 1].punct = ws[at + tgetn(moved) - 1].punct .. p
    return true
end

local GR = { DET = DET, NUMPL = NUMPL, CONTR = CONTR, PLACE = PLACE, PREP_A = PREP_A, PREP_NONE = PREP_NONE, NOART = NOART, UNCOUNT = UNCOUNT, EXTRA_VERBS = EXTRA_VERBS, ADJ_EXTRA = ADJ_EXTRA, STOPN = STOPN, GAME_NOUNS = GAME_NOUNS, DEF_PREF = DEF_PREF, DEF_WITH = DEF_WITH, MODAL = MODAL, BE = BE, ROLE = ROLE, PLACE_PL = PLACE_PL, IRREG_PL = IRREG_PL, HAVE = HAVE, SUBJ = SUBJ, ING_START = ING_START, THERE_START = THERE_START, CLASS = CLASS, PLACES = PLACES, CLAUSE_END = CLAUSE_END }

function CT.FixEnglish(pair, s)
    local DET, NUMPL, CONTR, PLACE, PREP_A, PREP_NONE, NOART, UNCOUNT, EXTRA_VERBS, ADJ_EXTRA, STOPN, GAME_NOUNS, DEF_PREF, DEF_WITH, MODAL, BE, ROLE, PLACE_PL, IRREG_PL, HAVE, SUBJ, ING_START, THERE_START, CLASS, PLACES, CLAUSE_END =
        GR.DET, GR.NUMPL, GR.CONTR, GR.PLACE, GR.PREP_A, GR.PREP_NONE, GR.NOART, GR.UNCOUNT, GR.EXTRA_VERBS, GR.ADJ_EXTRA, GR.STOPN, GR.GAME_NOUNS, GR.DEF_PREF, GR.DEF_WITH, GR.MODAL, GR.BE, GR.ROLE, GR.PLACE_PL, GR.IRREG_PL, GR.HAVE, GR.SUBJ, GR.ING_START, GR.THERE_START, GR.CLASS, GR.PLACES, GR.CLAUSE_END
    local E = englishSets(pair)
    CT.EN = E
    -- words with their punctuation; \1 \2 mark words not understood
    local ws = {}
    for w in gfind(s, "%S+") do
        local _, _, core, punct = strfind(w, "^(.-)([%.,!%?;:]*)$")
        tinsert(ws, { w = core, core = strlower(core), punct = punct })
    end
    -- 0.8.5: "I'm cleaning a weapon": an -ing form after I'm / is / are
    -- is the verb, even when the word lists also have it as a noun
    local PS = CT.progIngSet or {}
    for k = 2, tgetn(ws) do
        local c0 = ws[k - 1].core
        if PS[ws[k].core] and ws[k - 1].punct == "" and (c0 == "i'm" or c0 == "you're" or c0 == "we're" or c0 == "they're"
           or c0 == "is" or c0 == "are" or c0 == "am" or c0 == "was" or c0 == "were" or c0 == "not") then
            ws[k].prog = true
        end
        -- "my sister plays a mage": the verb, not the noun "plays"
        if E.plural[ws[k].core] and ws[k - 1].punct == "" and (CT.PRON3[c0] or CT.FAM[c0]) and CT.isVerb3(E, ws[k].core, ws[k - 1]) then ws[k].prog = true end
    end
    -- "zavolaj mága" = call a mage: the order at the start is no noun
    if pair.firstVK == "imp" and ws[1] and ws[2] and E.verb[ws[1].core] and not CT.finiteAfter(E, ws, 2) then ws[1].imp = true end
    local function isNoun(i)
        local c = ws[i] and ws[i].core
        if c and ws[i].imp then return nil end
        if not c or strfind(c, "[\1\2]") or ws[i].prog then return nil end
        if E.noun[c] then return "sg" end
        if E.plural[c] then return "pl" end
    end
    local function isAdj(i)
        local c = ws[i] and ws[i].core
        if not c or ws[i].prog then return nil end
        if E.adj[c] then return true end
        -- 0.8.6: "a stronger shield": comparatives of known adjectives
        if strfind(c, "er$") and (E.adj[strsub(c, 1, -3)] or E.adj[strsub(c, 1, -2)]
           or (strfind(c, "ier$") and E.adj[strsub(c, 1, -4) .. "y"])) then return true end
        return nil
    end
    -- order: "had for lunch fries" -> "had fries for lunch"; "cleaned up
    -- at home something" -> "cleaned up something at home"
    local MEAL = wordSet("lunch dinner breakfast")
    local i = 1
    while i < tgetn(ws) do
        local a, b = ws[i], ws[i + 1]
        local prev = ws[i - 1]
        local afterVerb = prev and prev.punct == "" and (E.verb[prev.core] or isEnPast(prev.core)
            or ((prev.core == "up" or prev.core == "out") and ws[i - 2] and isEnPast(ws[i - 2].core)))
        if a.core == "for" and MEAL[b.core] and a.punct == "" and b.punct == "" and (afterVerb or i == 1) then
            if i == 1 then
                -- "for lunch I had pizza" -> "I had pizza for lunch"
                if moveAfterObject(ws, 1, 2) then i = 0 end
            elseif moveAfterObject(ws, i, i + 1) then i = i + 1 end
        elseif a.core == "at" and b.core == "home" and a.punct == "" and b.punct == "" and afterVerb then
            moveAfterObject(ws, i, i + 1)
            i = i + 1
        end
        i = i + 1
    end
    -- "čakám pri banke" = "I'm waiting near the bank" (the "I" form of a
    -- verb that the dictionary gives as "waiting")
    if pair.firstVK == 1 and ws[1] and ING_START[ws[1].core] then
        tinsert(ws, 1, { w = "I'm", core = "i'm", punct = "" })
    end
    -- articles and plurals, one noun group at a time
    i = 1
    while i <= tgetn(ws) do
        local j = i
        while ws[j] and ws[j].punct == "" and (isAdj(j) or isNoun(j)) and ws[j + 1] and (isAdj(j + 1) or isNoun(j + 1)) do
            j = j + 1
        end
        local kind = isNoun(j)
        local startsGroup = isAdj(i) or isNoun(i)
        -- "I need", "we play": a verb after a subject is not a noun
        if ws[i - 1] and SUBJ[ws[i - 1].core] and E.verb[ws[i].core] then startsGroup = false end
        if startsGroup and kind then
            local w0 = ws[i - 1]
            local c0 = w0 and w0.core
            local headWord = ws[j].core
            -- already plural (people, minutes): no article, no extra s
            if kind == "sg" and (IRREG_PL[headWord] or (strfind(headWord, "s$") and E.noun[strsub(headWord, 1, -2)])) then
                kind = "pl"
            end
            -- "level 40": the number belongs to the noun
            local nextNum = ws[j + 1] and strfind(ws[j + 1].core, "^%d")
            local beforeNum = w0 and strfind(c0, "^%d") and ws[i - 2]
                and (ws[i - 2].core == "level" or ws[i - 2].core == "lvl")
            -- a verb spelled like a noun ("quest", "bank") is a noun after a
            -- preposition other than "to"
            local verbLike = E.verb[headWord] and i == j
            if verbLike and w0 and w0.punct == "" and (PLACE[c0] or PREP_A[c0] or c0 == "for") and c0 ~= "to" then
                verbLike = false
            end
            local insert
            local boundary = not w0 or w0.punct ~= "" or CLAUSE_END[c0] or CT.LEAD_ADV[c0]
            -- "tank is dead", "today healer left": a verb after the noun
            -- makes it the subject, also when it could be a verb itself
            local fin = boundary and ws[j].punct == "" and CT.finiteAfter(E, ws, j + 1)
            if fin then verbLike = false end
            if nextNum or (w0 and w0.punct == "" and MODAL[c0]) then
                -- nothing
            elseif w0 and w0.punct == "" and (DET[c0] or strfind(c0, "%d") or (strfind(c0, "'s$") and not CONTR[c0])) then
                -- a number or "two/three/few" before a singular noun: plural
                if kind == "sg" and (NUMPL[c0] or (strfind(c0, "^%d+$") and c0 ~= "1")) and not UNCOUNT[headWord]
                   and not beforeNum then
                    ws[j].w = CT.enPlural(ws[j].w)
                end
            elseif boundary then
                -- "road is long" -> "the road is long"
                local nx = ws[j + 1]
                if kind == "sg" and not UNCOUNT[headWord] and not verbLike and nx
                   and (nx.core == "is" or nx.core == "was" or nx.core == "has" or nx.core == "will" or fin) and not (NOART[headWord] and w0 and w0.punct == "" and CT.LEAD_ADV[c0]) then
                    insert = "the"
                end
            elseif PLACE[c0] then
                if not NOART[headWord] and not verbLike and not (UNCOUNT[headWord] and i == j) then
                    if kind == "sg" or PLACE_PL[c0] then insert = "the" end
                end
            elseif PREP_A[c0] then
                if kind == "sg" and not UNCOUNT[headWord] and not verbLike and not NOART[headWord] then
                    insert = DEF_WITH[headWord] and "the" or "a"
                end
            elseif c0 == "for" then
                if kind == "sg" and not UNCOUNT[headWord] and not verbLike and not NOART[headWord] then
                    local cm = ws[i - 2] and ws[i - 2].core
                    insert = (cm == "looking" or cm == "searching" or cm == "lf") and "a" or "the"
                end
            elseif PREP_NONE[c0] then
                -- nothing
            elseif (c0 == "you" or c0 == "me" or c0 == "him" or c0 == "her" or c0 == "us" or c0 == "them")
                   and ws[i - 2] and ws[i - 2].punct == "" and (E.verb[ws[i - 2].core] or isEnPast(ws[i - 2].core)
                       or (CT.progIngSet and CT.progIngSet[ws[i - 2].core]))
                   and not BE[ws[i - 2].core] and not MODAL[ws[i - 2].core] and not CONTR[ws[i - 2].core]
                   and not ({ are = 1, is = 1, am = 1, was = 1, were = 1, ["do"] = 1, does = 1, did = 1, have = 1, has = 1, had = 1 })[ws[i - 2].core] then
                -- 0.8.5: "I'll give you a sword", "bought him a horse"
                if kind == "sg" and not UNCOUNT[headWord] and not verbLike and not NOART[headWord] then
                    insert = "a"
                end
            elseif E.verb[c0] or CT.isVerb3(E, c0, ws[i - 2]) or (w0 and w0.prog) or isEnPast(c0) or CONTR[c0] or c0 == "up" or c0 == "out" or c0 == "away" or c0 == "i'm"
                   or c0 == "you're" or c0 == "we're" or c0 == "they're" then
                -- after "lost", "have", "bought" the next word is the thing, even
                -- when English also has it as a verb ("key", "farm")
                if verbLike and (isEnPast(c0) or HAVE[c0] or (strfind(c0, "ing$") and E.verb[c0])) then verbLike = false end
                -- "I am poor" stays; "I am a warrior", "that was a hard boss"
                local beOk = not BE[c0] or ROLE[headWord] or i < j
                if kind == "sg" and not UNCOUNT[headWord] and not verbLike and not NOART[headWord] and beOk then
                    -- "there is a bank" but "I killed the boss"
                    local exist = c0 == "is" or c0 == "are" or c0 == "was" or c0 == "were" or CONTR[c0]
                    insert = (DEF_PREF[headWord] and not exist) and "the" or "a"
                    -- "where is the bank", not "a bank"
                    if c0 == "ask" and w0.imp then insert = "the" end
                    if exist and ws[i - 2] and ws[i - 2].core == "where" then insert = "the" end
                end
            end
            -- 0.8.9: no article before a name ("I see Snow White")
            if insert and i > 1 and strfind(ws[i].w or "", "^%u") then insert = nil end
            -- mom, dad and the raid marks (kill skull first) take none
            if insert and i == j and CT.NO_THE[headWord] then insert = not boundary and "my" or nil end
            -- "brat hrá", "s bratom": my brother; "kamarát píše": my friend
            if insert and (i == j or i == j - 1 and ws[i].core == "female") and not CT.NO_THE[headWord] and (CT.FAM[headWord] or boundary and CT.FRIENDS[headWord])
               and (boundary and (fin or strfind(" is was has will ", " " .. (ws[j + 1] and ws[j + 1].core or "") .. " ", 1, true)) or not boundary and strfind(" with to for from about without ", " " .. c0 .. " ", 1, true)) then insert = "my" end
            if insert and i == j and ws[i - 1] and ws[i - 1].imp and CT.MARKS[headWord] then insert = nil end
            if insert == "a" and headWord == "house" and ws[j - 1] and ws[j - 1].core == "auction" and w0 and w0.imp then insert = "the" end
            if insert then
                if insert == "a" then insert = article(ws[i].core) end
                tinsert(ws, i, { w = insert, core = insert, punct = "" })
                j = j + 1
            end
            i = j + 1
        else
            i = i + 1
        end
    end
    -- Czech "prodal jsem je" = "I sold them", not "sold is"
    for k = 2, tgetn(ws) do
        if ws[k].core == "is" and isEnPast(ws[k - 1].core) and ws[k - 1].punct == ""
           and (not ws[k + 1] or ws[k].punct ~= "" or CLAUSE_END[ws[k + 1].core]) then
            ws[k].w, ws[k].core = "them", "them"
        end
    end
    -- "it already is late" = it is already late
    for k = 1, tgetn(ws) - 2 do
        local a, m, v = ws[k], ws[k + 1], ws[k + 2]
        if CT.PRON3[a.core] and CT.MIDV[m.core] and CT.AUXV[v.core] and a.punct == "" and m.punct == "" then
            ws[k + 1], ws[k + 2] = v, m
            v.punct, m.punct = m.punct, v.punct
        end
    end
    -- "waited for us hour", "in the guild year" = for an hour, for a year
    do
        local z = tgetn(ws)
        local a, t = ws[z - 1], ws[z]
        if a and a.punct == "" and strfind(" hour minute day week month year ", " " .. t.core .. " ", 1, true)
           and (strfind(" us me him her them here there guild group ", " " .. a.core .. " ", 1, true) or isEnPast(a.core) or strfind(a.core, "ing$")) then
            t.w = "for " .. article(t.core) .. " " .. t.w
        end
    end
    -- back to text
    local parts = {}
    for k = 1, tgetn(ws) do
        local w = ws[k].w
        if CLASS[strlower(w)] and k > 1 then w = strlower(w) end
        tinsert(parts, w .. ws[k].punct)
    end
    s = " " .. tconcat(parts, " ") .. " "
    -- "in the forest are wolves" -> "there are wolves in the forest"
    local _, _, prep, np, verb, rest = strfind(s, "^ (%a+) (.-) (are) (.-) $")
    if not prep then _, _, prep, np, verb, rest = strfind(s, "^ (%a+) (.-) (is) (.-) $") end
    local fw = rest and strlower(strsub(rest, 1, (strfind(rest, " ") or 0) - 1))
    local fw2 = rest and strlower(strsub(rest, (strfind(rest, " ") or strlen(rest)) + 1))
    fw2 = fw2 and strsub(fw2, 1, (strfind(fw2, " ") or 0) - 1)
    local nounFirst = fw and (THERE_START[fw] or strfind(fw, "^%d") or E.plural[fw] or E.noun[fw]
        or (E.adj[fw] and fw2 and (E.noun[fw2] or E.plural[fw2])))
    if prep and (prep == "in" or prep == "on" or prep == "at" or prep == "near") and not strfind(np, " is ")
       and not strfind(np, " are ") and not strfind(rest, "[%?]") and not strfind(np, "[,%.;]")
       and not strfind(np, "there$") and nounFirst then
        local n = 0
        for _ in gfind(np, "%S+") do n = n + 1 end
        local first = strfind(rest, "^%a")
        if n <= 4 and first and not strfind(rest, "^there ") and not strfind(rest, "^%a+ing ") then
            local _, _, body, p = strfind(rest, "^(.-)([%.,!]*)$")
            -- "there is bank" -> "there is a bank"
            if verb == "is" and E.noun[fw] and not UNCOUNT[fw] then body = article(fw) .. " " .. body end
            s = " there " .. verb .. " " .. body .. " " .. prep .. " " .. np .. p .. " "
        end
    end
    s = strgsub(s, " here are ([^,%.%?!]-)( ?[,%.%?!]* )$", " there are %1 here%2")
    -- "need a healer to the group" = "for the group" (do skupiny after need/looking for)
    local function forGroup(a, b)
      if DEF_WITH[b] and not strfind(a, "^need to ") then return a.." for the "..b end
      return a.." to the "..b
    end
    s = strgsub(s, "(need[^,%.%?!]-) to the (%a+)", forGroup)
    s = strgsub(s, "(looking for[^,%.%?!]-) to the (%a+)", forGroup)
    s = strgsub(s, "([Rr]ecruiting[^,%.%?!]-) to the (%a+)", forGroup)
    -- "Random player killed me" = "A random player ..."
    -- "hovorí, že" = says that, "řekl, že" = said that
    s = strgsub(s, " ([Ii])n night([%s%p])", function(i, c) return (i == "I" and " At" or " at") .. " night" .. c end)
    s = strgsub(s, " (matters?) on ", " depends on ")
    s = strgsub(s, " it looks fine([%s%p])", " it looks good%1")
    s = strgsub(s, " stopped to (%a+)", function(v)
        if not E.verb[v] then return " stopped to " .. v end
        return " stopped " .. (CT.progIng and CT.progIng[v] or v .. "ing")
    end)
    s = strgsub(s, " went (eat)([%s%p])", " went to %1%2")
    s = strgsub(s, " went (sleep)([%s%p])", " went to %1%2")
    s = strgsub(s, " (do[esn]*'t %a+) already ([^%.,!%?]-) $", " %1 %2 anymore ")
    s = strgsub(s, " didn't have a mood([%s%p])", " wasn't in the mood%1")
    -- "mal pravdu" = was right
    if strfind(s, " a truth", 1, true) then s = CT.isRight(s) end
    s = strgsub(s, " (go[es]*) sleep([%s%p])", " %1 to sleep%2")
    s = strgsub(s, " for (horde)([%s%p])", " for the %1%2")
    s = strgsub(s, " for (alliance)([%s%p])", " for the %1%2")
    -- "všetko zlato" = all the gold
    s = strgsub(s, " everything (%a+)", function(n)
        if E.noun[n] or UNCOUNT[n] then return " all the " .. n end
        return " everything " .. n
    end)
    s = strgsub(s, " speak(s?) that ", " say%1 that ")
    s = strgsub(s, " told that ", " said that ")
    s = strgsub(s, "^ ([Rr])andom player ", function(r) return " "..(r == "R" and "A" or "a").." random player " end)
    -- "didn't know to find" = "couldn't find"
    s = strgsub(s, " didn't know to (%a+)", " couldn't %1")
    s = strgsub(s, " don't know to (%a+)", " can't %1")
    -- 0.8.5: "vojaci čakajú" = "soldiers they're waiting" -> "soldiers are
    -- waiting": a plural noun is the subject, "they" goes
    s = strgsub(s, " (%a+) they're (%a+ing) ", function(n, g)
        if E.plural[strlower(n)] then return " " .. n .. " are " .. g .. " " end
        return " " .. n .. " they're " .. g .. " "
    end)
    -- Czech "útočí" is "attacks" and "attack": after a plural noun, "are"
    s = strgsub(s, " (%a+) is (%a+ing) ", function(n, g)
        if E.plural[strlower(n)] then return " " .. n .. " are " .. g .. " " end
        return " " .. n .. " is " .. g .. " "
    end)
    -- 0.8.20: also before a full stop ("Deti sa hrajú.")
    s = strgsub(s, " (%a+) they (%a+)([%s%.!%?,])", function(n, v, c)
        if E.plural[strlower(n)] and E.verb[v] then return " " .. n .. " " .. v .. c end
        return " " .. n .. " they " .. v .. c
    end)
    -- "každý deň" = "every day", not "everyone day"
    s = strgsub(s, "([Ee])veryone (%a+)", function(e, n)
        if E.noun[strlower(n)] then return e .. "very " .. n end
        return e .. "veryone " .. n
    end)
    -- "vždy kupujem" = "I always buy": the adverb goes after the subject
    s = strgsub(s, " ([Aa]lways) ([iI]) ", function(a, i) return " " .. i .. " " .. strlower(a) .. " " end)
    for _, adv in ipairs({ "often", "usually", "sometimes", "never" }) do
        s = strgsub(s, " " .. adv .. " ([iI]) ", " %1 " .. adv .. " ")
        s = strgsub(s, " " .. adv .. " (we) ", " %1 " .. adv .. " ")
        s = strgsub(s, " " .. adv .. " (you) ", " %1 " .. adv .. " ")
    end
    -- "hneď to opravím" = "I'll repair it right away"
    s = strgsub(s, " ([Rr])ight now ([iI])'ll (%a+) (%a+) ", function(r, i, v, o)
        if o == "it" or o == "him" or o == "her" or o == "them" or o == "you" then
            return " " .. i .. "'ll " .. v .. " " .. o .. " right away "
        end
        return " " .. r .. "ight now " .. i .. "'ll " .. v .. " " .. o .. " "
    end)
    -- "už nehrá wow" = he doesn't play wow anymore
    s = strgsub(s, " already (do[esn]*'t [^%.,!%?]-) $", " %1 anymore ")
    -- 0.8.6: "slovensky je to bôčik" = "in Slovak it is pork belly": "is it"
    -- is a question only in a sentence that ends in "?"
    s = strgsub(s, "[^%.!%?]+[%.!%?]*", function(part)
        if not strfind(part, "%?") then
            part = strgsub(part, " is it ", " it is ")
            part = strgsub(part, "^(%s*)Is it ", "%1It is ")
            -- 0.8.22: "nie je to pravda" = "it's not true"
            part = strgsub(part, " is not it ", " it's not ")
            part = strgsub(part, "^(%s*)Is not it ", "%1It's not ")
        else
            part = strgsub(part, " is not it ", " isn't it ")
            part = strgsub(part, "^(%s*)Is not it ", "%1Isn't it ")
        end
        return part
    end)
    for _, lang in ipairs({ "english", "slovak", "czech", "german", "hungarian", "russian", "french", "spanish", "italian" }) do
        s = strgsub(s, "([%s%p])" .. lang .. "([%s%p])", "%1" .. strupper(strsub(lang, 1, 1)) .. strsub(lang, 2) .. "%2")
    end
    -- "spravil si to dobre" = "you did it well", "hráš dobre" = "you play well"
    s = strgsub(s, " (%a+) (%a+) fine([%s%p])", function(v, o, e)
        if (isEnPast(v) or E.verb[v]) and (o == "it" or o == "that" or o == "this" or o == "them") then return " " .. v .. " " .. o .. " well" .. e end
        return " " .. v .. " " .. o .. " fine" .. e
    end)
    s = strgsub(s, " ([%a']+) (%a+) fine([%s%p])", function(sj, v, e)
        if (sj == "you" or sj == "i" or sj == "I" or sj == "we" or sj == "they" or sj == "he" or sj == "she") and (isEnPast(v) or E.verb[v]) and not BE[v] then
            return " " .. sj .. " " .. v .. " well" .. e
        end
        return " " .. sj .. " " .. v .. " fine" .. e
    end)
    -- "kde to dostanem" = "where can I get it", not "where will I get it"
    s = strgsub(s, " ([Ww]here) will ([iI]) ", " %1 can %2 ")
    s = strgsub(s, " ([Hh]ow) will ([iI]) ", " %1 can %2 ")
    s = strgsub(s, " ([Ww]here) will we ", " %1 can we ")
    -- "sedím" = "I'm sitting"
    s = strgsub(s, " ([iI]) sit([%s%p])", " %1'm sitting%2")
    s = strgsub(s, " ([iI]) stand([%s%p])", " %1'm standing%2")
    s = strgsub(s, " ([iI]) wait([%s%p])", " %1'm waiting%2")
    s = strgsub(s, " ([iI]) lie([%s%p])", " %1'm lying%2")
    -- "herbs what I gathered" -> "herbs that I gathered"
    s = strgsub(s, " (%a+) what (%a+) ", function(n, p)
        if (E.noun[strlower(n)] or E.plural[strlower(n)]) and (p == "i" or p == "I" or p == "you" or p == "we"
           or p == "they" or p == "he" or p == "she") then
            return " " .. n .. " that " .. p .. " "
        end
        return " " .. n .. " what " .. p .. " "
    end)
    -- names of places
    for k = 1, tgetn(PLACES) do
        local pl = PLACES[k]
        local up = strgsub(pl, "(%a)(%a*)", function(a, b) return strupper(a) .. b end)
        up = strgsub(up, "^The ", "the ")
        s = strgsub(s, "([%s])" .. pl .. "([%s%p])", "%1" .. up .. "%2")
    end
    return strsub(s, 2, -2)
end

-- Does the line hold at least one word that belongs to this language
-- only? Abbreviations, dungeon names, numbers, weak words and words of
-- the other language do not count ("lf1m ubrs" is not Slovak).
-- Slovak puts short object pronouns before the verb ("už to viem",
-- "môžeš mi pomôcť"); English after it. Move them behind the verb.
-- "to" before a he/she/it form is the subject ("to funguje"): left alone.
-- A reflexive "si" right after a verb ("zober si to") is dropped.
local function reorder(pair, toks)
    local n = tgetn(toks)
    local pass = 0
    local moved = true
    while moved and pass < 3 do
        moved = false
        pass = pass + 1
        for i = 1, n - 1 do
            local a, b = toks[i], toks[i + 1]
            local kind = VK(pair, b)
            if INF(pair, b) then kind = kind or "inf" end
            if kind and kind ~= "past" then
                local swap = pair.clitics[a.key]
                if not swap and pair.subjectClitics and pair.subjectClitics[a.key] then
                    swap = kind ~= 3
                    -- 0.8.29: "to bude dobré" = it will be good ("to budem
                    -- robiť" = I'll do it)
                    local f = toks[i + 2]
                    if (b.key == "bude" or b.key == "nebude") and not (f and INF(pair, f)
                        and not strfind(" trvat stacit fungovat stat vyzerat vypadat bolet boliet ", " " .. f.key .. " ", 1, true)) then swap = false end
                    -- "kamarát to chce kúpiť" = a friend wants to buy it: the
                    -- subject is named, so "to" is the object
                    local s0 = toks[i - 1]
                    if kind == 3 and s0 and b.key ~= "je" and b.key ~= "nie je" and b.key ~= "neni" and b.key ~= "bude" and b.key ~= "nebude" and pair.lemmas
                       and not VK(pair, s0) and (isPlaceholder(s0.key) or strfind(" on ona nikto nikdo niekto nekdo kazdy ludi lidi ludia lidia hracov hracu ", " " .. s0.key .. " ", 1, true)
                       or pair.lemmas.sk.anim[s0.key] or pair.lemmas.cs.anim[s0.key]) then swap = true end
                end
                -- keep word order that is already a known phrase ("daj mi vedieť")
                if swap then
                    local ph = pair.phrases
                    local p0 = toks[i - 1]
                    local ab = a.key .. " " .. b.key
                    if ph[ab] or (p0 and (ph[p0.key .. " " .. a.key] or ph[p0.key .. " " .. ab])) then
                        swap = false
                    end
                end
                if swap then
                    toks[i], toks[i + 1] = b, a
                    moved = true
                end
            end
        end
    end
    -- "potom som ešte doma niečo upratoval": the past verb is far from its
    -- helper word "som"; bring it next to it ("som upratoval" = "I cleaned").
    -- Only inside one clause (stops at a comma, "a", "ale", "že" ... or at
    -- another verb).
    if pair.pastAux and pair.clauseBreak then
        for i = 1, n - 2 do
            local t = toks[i]
            if pair.pastAux[t.key] and t.key ~= "si" and not t.pre and VK(pair, toks[i + 1]) ~= "past" then
                local j = i + 1
                local passed = false
                while j <= n and j <= i + 6 do
                    local u = toks[j]
                    -- "som si ho zmenil": small pronouns between are passed over
                    local skip = (u.key == "si" or u.key == "sa" or pair.clitics[u.key]) and not u.pre
                    if skip then passed = true end
                    if not skip and (u.pre or pair.clauseBreak[u.key] or pair.pastAux[u.key]) then break end
                    local k = VK(pair, u)
                    if k == "past" then
                        -- keep it when the words as typed are a known phrase
                        -- ("nikdy som tam nebol" = "I've never been there")
                        local key = toks[i].key
                        for m = i + 1, j do key = key .. " " .. toks[m].key end
                        local keep = pair.phrases[key]
                            or (toks[i - 1] and pair.phrases[toks[i - 1].key .. " " .. key])
                        if not keep then
                            tremove(toks, j)
                            -- with pronouns in between, the verb goes first:
                            -- "som si ho zmenil" -> "zmenil som si ho"
                            if passed then tinsert(toks, i, u) else tinsert(toks, i + 1, u) end
                        end
                        break
                    end
                    if not skip and (k or INF(pair, u)) then break end
                    j = j + 1
                end
            end
        end
    end
    -- "healer ma zachránil" -> "healer zachránil ma" (saved me): object
    -- pronouns go after a past verb too
    if pair.pastAux then
        local i = 1
        while i < n do
            -- (a word before that is only an infinitive by spelling, like
            -- "brat" = brother / brať, does not stop it)
            local p0 = toks[i - 1]
            local pk = p0 and VK(pair, p0)
            if pk == "inf" then pk = nil end
            if pair.clitics[toks[i].key] and not (p0 and (pair.pastAux[p0.key] or pk)) then
                local j = i
                while j <= n and pair.clitics[toks[j].key] do j = j + 1 end
                if j <= n and VK(pair, toks[j]) == "past" then
                    local v = tremove(toks, j)
                    tinsert(toks, i, v)
                    i = j
                end
            end
            i = i + 1
        end
    end
    -- "kde si kúpil" -> "kde kúpil si": the helper word goes after the
    -- past verb so "kúpil si" (you bought) is found, not "kde si" (where are you)
    if pair.pastAux then
        for i = 1, n - 1 do
            if pair.pastAux[toks[i].key] and VK(pair, toks[i + 1]) == "past" then
                local p0 = toks[i - 1]
                -- not when word + helper is a phrase that ends in the
                -- subject ("zatiaľ som" = "so far i")
                local ph = p0 and pair.phrases[p0.key .. " " .. toks[i].key]
                local subj = ph and (strfind(ph, " i$") or strfind(ph, " we$") or strfind(ph, " you$"))
                    and not strfind(ph, " are ") and not strfind(ph, " am ")
                if p0 and not VK(pair, p0) and not subj then
                    toks[i], toks[i + 1] = toks[i + 1], toks[i]
                end
            end
        end
    end
    if pair.dropAfterVerb then
        for i = 2, n do
            local kind = VK(pair, toks[i - 1])
            local p2 = toks[i - 2]
            if not kind and pair.pastAux and pair.pastAux[toks[i - 1].key] and p2
               and VK(pair, p2) == "past" then
                kind = "afteraux"                       -- "kúpil som si"
            end
            -- reflexive "si" right before an infinitive ("musím si sadnúť") or
            -- before an I/he/we/they form ("najprv si dokončím")
            local nx = toks[i + 1]
            if not kind and nx and toks[i].key == "si" then
                local nk = VK(pair, nx)
                if INF(pair, nx) or (nk and nk ~= 2 and nk ~= 5 and nk ~= "past" and nk ~= "aux") then
                    kind = "beforeverb"
                end
            end
            -- keep it when verb + "si" is a phrase of its own ("kúpim si")
            if kind and kind ~= "beforeverb" and pair.phrases[toks[i - 1].key .. " " .. toks[i].key] then kind = nil end
            -- 0.8.13: or verb + "si" + word ("robíš si srandu")
            if kind and nx then
                local pk = toks[i - 1].key .. " " .. toks[i].key
                for m = 1, 3 do
                    local u = toks[i + m]
                    if not u then break end
                    pk = pk .. " " .. u.key
                    if pair.phrases[pk] then kind = nil; break end
                end
            end
            if pair.dropAfterVerb[toks[i].key] and kind and kind ~= "past" then
                toks[i].key = "ctempty"
            end
        end
    end
end

-- English questions: "you are ready?" -> "are you ready?",
-- "you write in slovak?" -> "do you write in slovak?"
local AUX = { ["are"] = true, ["will"] = true, ["can"] = true, ["can't"] = true, ["won't"] = true,
    ["don't"] = true, ["didn't"] = true, ["do"] = true, ["did"] = true, ["must"] = true, ["should"] = true,
    ["could"] = true, ["were"] = true, ["have to"] = true, ["you"] = true, ["too"] = true, ["all"] = true }
local WH = { "how much", "how many", "how long", "what", "where", "when", "why", "how", "who", "which" }

local function fixQuestion(q)
    -- q: one question without its "?", lower case first letter
    local lead = ""
    local _, _, sp, rest = strfind(q, "^(%s*)(.*)$")
    q = rest
    -- "a kde je?" = and where is he? the first small word stays in front
    for i = 1, 2 do
        local _, _, a, w, p = strfind(q, "^(%a+) (%a+) (%a+)")
        if (a == "so" or a == "and" or a == "but" or a == "well") and (p == "he" or p == "she" or p == "it" or p == "they" or w == "and" or w == "but" or w == "so")
           and strfind(q, " wh%a+ %a+") or a and (a == "so" or a == "and" or a == "but") and w == "how" and (p == "he" or p == "she" or p == "it" or p == "they") then
            sp, q = sp .. a .. " ", strsub(q, strlen(a) + 2)
        end
    end
    local pre = ""
    for i = 1, tgetn(WH) do
        local w = WH[i]
        if strsub(q, 1, strlen(w) + 1) == w .. " " then
            pre = w .. " "
            q = strsub(q, strlen(w) + 2)
            break
        end
    end
    -- "how much dkp you have" -> "how much dkp do you have"
    if pre ~= "" then
        local _, _, obj, w, t = strfind(q, "^([%a]+) you ([%a']+)(.*)$")
        if obj and not AUX[obj] and obj ~= "is" and obj ~= "did" and obj ~= "have" and obj ~= "has"
           and obj ~= "had" and obj ~= "was" and obj ~= "does" and obj ~= "would" and not AUX[w] and w ~= "are" and w ~= "were" and w ~= "will" and w ~= "you'll" then
            local base = CT.englishBase and CT.englishBase[w]
            if base and base ~= w then
                return sp .. pre .. obj .. " did you " .. base .. t
            end
            return sp .. pre .. obj .. " do you " .. w .. t
        end
    end
    -- 0.8.7: "je živý?" = "is he alive?", "mohol by?" = "could he?"
    do
        local _, _, sj, au, tl = strfind(q, "^(%a+) (%a+)(.*)$")
        if (sj == "he" or sj == "she" or sj == "they") and (au == "is" or au == "was" or au == "are" or au == "were"
           or au == "would" or au == "could" or au == "should" or au == "will" or au == "can") then
            if au == "can" then tl = strgsub(tl, "^ to (%a)", " %1") end
            return sp .. pre .. au .. " " .. sj .. tl
        end
    end
    -- "he came?" = "did he come?", "what he wants" = "what does he want?"
    if CT.askHe then
        local x = CT.askHe(q)
        if x then return sp .. pre .. x end
    end
    -- 0.8.28: "čo znamená X" = "what does X mean?"
    if pre == "what " then
        local _, _, x = strfind(q, "^means (.-)%s*$")
        if x then return sp .. "what does " .. x .. " mean" end
    end
    -- 0.8.35: "kde je tank?" = where is the tank, "where is sold ore" = where is ore sold
    if pre == "where " then
        local _, _, x = strfind(q, "^is an? (.+)$")
        if x then return sp .. "where is the " .. x end
        _, _, x = strfind(q, "^is (%l+)$")
        if x and CT.EN and CT.EN.noun[x] then return sp .. "where is the " .. x end
        local _, _, be, w, x2 = strfind(q, "^(%a+) (%a+) (.+)$")
        if (be == "is" or be == "are") and strfind(" sold bought found made done hidden kept used given ", " " .. w .. " ", 1, true) then
            return sp .. "where " .. be .. " " .. x2 .. " " .. w
        end
    end
    -- 0.8.6: "ako sa to volá" = "how is it called?"
    if pre ~= "" and pre ~= "who " and strfind(q, "^it will ") then return sp .. pre .. "will it " .. strsub(q, 9) end
    if pre ~= "" and strfind(q, "^it is ") then return sp .. pre .. "is it " .. strsub(q, 7) end
    local _, _, prs, ptail = strfind(q, "^(%a+)'re (%a+ing.*)$")
    if prs == "you" or prs == "we" or prs == "they" then return sp .. pre .. "are " .. prs .. " " .. ptail end
    local _, _, word, tail = strfind(q, "^you ([%a']+)(.*)$")
    if word then
        if word == "are" or word == "were" then q = word .. " you" .. tail
        elseif word == "will" or word == "can" or word == "can't" or word == "won't" or word == "should"
            or word == "could" or word == "must" or word == "didn't" or word == "don't" then
            q = word .. " you" .. tail
        elseif word == "you'll" then q = "will you" .. tail
        elseif not AUX[word] and pre ~= "who " then
            local base = CT.englishBase and CT.englishBase[word]
            if base and base ~= word then
                q = "did you " .. base .. tail          -- "you bought" -> "did you buy"
            elseif strsub(word, -2) == "ed" then
                -- past tense we have no base form for: leave it
            else
                q = "do you " .. word .. tail
            end
        end
    else
        local _, _, rest2 = strfind(q, "^you'll(.*)$")
        if rest2 then q = "will you" .. rest2
        else
            -- "where i'll get" -> "where will i get", "we play?" -> "do we play?"
            local _, _, subj, rest3 = strfind(q, "^(%a+)'ll(.*)$")
            if subj == "i" or subj == "we" then q = "will " .. subj .. rest3
            else
                local _, _, subj2, w2, tail2 = strfind(q, "^(%a+) ([%a']+)(.*)$")
                if (subj2 == "i" or subj2 == "we") and not AUX[w2] and w2 ~= "am" and w2 ~= "have" and w2 ~= "need"
                   and strsub(w2, -2) ~= "ed" and w2 ~= "should" and w2 ~= "still" and w2 ~= "already" and w2 ~= "too" then
                    if pre ~= "" or subj2 == "we" then q = "do " .. subj2 .. " " .. w2 .. tail2 end
                end
            end
        end
    end
    return sp .. pre .. q
end

local function fixQuestions(text)
    -- each sentence that ends in "?"
    return (strgsub(text, "([^%.!%?,]+)%?", function(q)
        local first = strsub(q, 1, 1)
        local lead = strfind(q, "^%s*%u") ~= nil
        local _, _, sp, body = strfind(q, "^(%s*)(.*)$")
        local low = lowerFirst(body)
        -- 0.8.28: "btw still do you want" -> "btw do you still want"
        local head, still = "", false
        if strfind(low, "^btw ") then head = "btw "; low = strsub(low, 5) end
        if strfind(low, "^still ") then still = true; low = strsub(low, 7) end
        for i = 1, tgetn(WH) do
            local w = WH[i] .. " still "
            if strsub(low, 1, strlen(w)) == w then still = true; low = WH[i] .. " " .. strsub(low, strlen(w) + 1); break end
        end
        local fixed = fixQuestion(sp .. low)
        if still then
            local _, _, a, sj, r = strfind(fixed, "^%s*([%a']+) (%a+) (.*)$")
            local wh = ""
            local _, _, w0, r0 = strfind(fixed, "^%s*(%a+) (.*)$")
            if w0 and strfind(" what where when why how who ", " " .. w0 .. " ", 1, true) then
                wh = w0 .. " "
                _, _, a, sj, r = strfind(r0, "^([%a']+) (%a+) (.*)$")
            end
            if a and AUX[a] and strfind(" i you we they he she it ", " " .. sj .. " ", 1, true) and sj ~= "still" then
                fixed = sp .. wh .. a .. " " .. sj .. " still " .. r
            else
                fixed = sp .. "still " .. strgsub(fixed, "^%s+", "")
            end
            low = "\1"   -- always differs from "fixed"
        end
        fixed = sp .. head .. strgsub(fixed, "^%s+", "")
        low = head .. low
        if fixed == sp .. low then return q .. "?" end
        if lead then
            local _, _, sp2, b2 = strfind(fixed, "^(%s*)(.*)$")
            fixed = sp2 .. upperFirst(b2)
        end
        return fixed .. "?"
    end))
end

local function hasEvidence(pair, toks)
    local other = pair.otherPair and CT.pairs[pair.otherPair]
    for i = 1, tgetn(toks) do
        local t = toks[i]
        if not t.sound then   -- 0.8.40: "da da da", see CT.soundWords
        if t.typo or t.phrase then return true end
        -- 0.8.19: a known word typed with Slovak / Czech letters ("päť")
        if t.orig and strfind(t.orig, "[\128-\255]") and pair.phrases[t.key] and not isPlaceholder(t.key) then return true end
        -- a word read as typed with its accents, or a possessive (otcův)
        -- (0.8.35: not a small word read by its neighbours, but "ma" = has)
        if t.acc and pair.phrases[t.acc] and (not t.twin or t.sure) then return true end
        -- two words in a row that form a known phrase of this language
        local nx = toks[i + 1]
        if nx and not PLZ.only(toks, i, i + 1) and pair.phrases[t.key .. " " .. nx.key] and not (other and other.phrases[t.key .. " " .. nx.key]) then
            return true
        end
        -- a dungeon abbreviation is not evidence even where it is also a
        -- word ("wc" = toilet, but "lfg wc" = Wailing Caverns; "ony")
        local dg = pair.slotTables.dungeon
        if not t.weak and not isNumber(t.key) and not isPlaceholder(t.key)
           and not (other and other.phrases[t.key]) and not (dg and dg[t.key]) then
            -- 0.8.30: a word that stays as it is ("arcane") proves nothing
            if (pair.phrases[t.key] and pair.phrases[t.key] ~= t.key) or (pair.expand[t.key] and pair.expand[t.key] ~= t.key) then
                return true
            end
            for name, tbl in pairs(pair.slotTables) do
                if name ~= "dungeon" and tbl[t.key] then return true end
            end
        end
        end
    end
    return false
end

-- 0.8.31: "ze co je s rizzu a ntouki?" has only short words that count as
-- weak, one by one, and two names. Two of them that English does not have
-- (one of them clear: je, ze, co ...) make a Slovak or Czech line, and so
-- does "kto" / "kdo" on its own ("kdo heal").
local SHORT_CLEAR, SHORT_WORD = {}, {}
for w in gfind("je ze co kto ako uz aj tam", "%S+") do SHORT_CLEAR[w] = true; SHORT_WORD[w] = true end
for w in gfind("si sa ma mi ti na tu tie len", "%S+") do SHORT_WORD[w] = true end
-- st: { n, clear, sure, seen } over all parts of the line; returns the
-- number of weak words that were understood in this part
local function shortWords(pair, toks, st)
    local weak = 0
    for i = 1, tgetn(toks) do
        local t = toks[i]
        if t.weak and not t.phrase and not isNumber(t.key) and not isPlaceholder(t.key) and pair.phrases[t.key] then weak = weak + 1 end
        local tk = t.twin or t.key
        if SHORT_WORD[tk] and not st[tk] then
            st[tk] = true
            st.n = st.n + 1
            if SHORT_CLEAR[tk] then st.clear = true end
            if tk == "kto" then st.sure = true end
        end
    end
    return weak
end

-- Returns translation, ratio (known share 0..1), known count, sure (the
-- line has letters only the source language uses); or nil.
local translateImpl

---------------------------------------------------------------------------
-- 0.8.5: verb aspect. A perfective present is already a future in the
-- verb lists ("urobím" = I'll do). An imperfective present is an action
-- going on: "pomáham" = "I'm helping", unless the line says it happens
-- regularly (vždy, často, každý deň ...). Only verbs listed in PROG get
-- the -ing form (help, kill, sell ...); "I have", "I know", "I play" stay.
-- An imperfective past with "celý deň" / "dlho" is "was doing".
---------------------------------------------------------------------------
local PROG = {}
local PROG3 = {}   -- "helps" -> "help"
do
    local list = "do=doing make=making help=helping give=giving kill=killing sell=selling buy=buying " ..
        "write=writing wait=waiting search=searching farm=farming level=leveling cook=cooking read=reading " ..
        "fight=fighting run=running work=working clean=cleaning collect=collecting gather=gathering try=trying " ..
        "travel=traveling tank=tanking heal=healing loot=looting craft=crafting quest=questing pull=pulling " ..
        "grind=grinding fish=fishing attack=attacking watch=watching eat=eating drink=drinking sleep=sleeping " ..
        "learn=learning train=training prepare=preparing build=building come=coming leave=leaving bring=bringing " ..
        "carry=carrying chase=chasing ride=riding fly=flying listen=listening study=studying send=sending " ..
        "invite=inviting teach=teaching repair=repairing fix=fixing wash=washing buff=buffing summon=summoning " ..
        "swim=swimming walk=walking hunt=hunting mine=mining skin=skinning dance=dancing shoot=shooting " ..
        "drive=driving chat=chatting stream=streaming record=recording upgrade=upgrading call=calling lag=lagging kite=kiting bake=baking " ..
        -- 0.8.34: gamer slang
        "cast=casting decurse=decursing silence=silencing sheep=sheeping spawn=spawning respawn=respawning damage=damaging enrage=enraging reset=resetting equip=equipping shackle=shackling growl=growling aggro=aggroing feed=feeding gank=ganking afk=afking cheat=cheating relog=relogging switch=switching roleplay=roleplaying progress=progressing troll=trolling join=joining whisper=whispering skip=skipping inspect=inspecting delete=deleting interrupt=interrupting slow=slowing sap=sapping assist=assisting dismount=dismounting regroup=regrouping zerg=zerging solo=soloing"
    for b, g in gfind(list, "(%a+)=(%a+)") do PROG[b] = g end
    PROG["look for"] = "looking for"
    for b in pairs(PROG) do PROG3[en3(b)] = b end
    CT.progIng = PROG
    CT.progIngSet = {}
    for _, g in pairs(PROG) do CT.progIngSet[g] = true end
end
-- trade words: "predám ti to" is "I'll sell it to you", not "WTS"
local TRADE = {}
for w in gfind("predam kupim vymenim predavam kupujem prodam koupim vymenim prodavam kupuju kupuji", "%S+") do TRADE[w] = true end
local OBJ_PRON = {}
for w in gfind("ti vam mu jej im ta vas ho ich ju te", "%S+") do OBJ_PRON[w] = true end
-- words that say an action is regular, not going on now (no accents)
local HABIT = {}
for w in gfind("vzdy vzdycky casto castejsie castejsi kazdy kazdu kazde kazda kazdou kazdym kazdeho kazdej "
    .. "zvycajne zvycajne obvykle obcas niekedy nekdy nikdy vacsinou vetsinou denne zriedka zridka "
    .. "rad rada radi rady rado obcas "
    -- 0.8.28: habitual by itself ("spávam málo" = I sleep little)
    .. "spavam spavas spava spavame spavate spavaju "
    -- "píšeš po slovensky?" = "do you write in Slovak?" (an ability)
    .. "slovensky anglicky cesky nemecky polsky madarsky rusky", "%S+") do HABIT[w] = true end
-- "celý deň", "dlho": an action that went on for a while
local DUR_ALL = {}
for w in gfind("cely celu cele celou celej", "%S+") do DUR_ALL[w] = true end
local DUR_WORD = {}
for w in gfind("dlho dlouho", "%S+") do DUR_WORD[w] = true end

local function progressiveOf(v, kind)
    local neg, rest = false, nil
    local subj = ({ "i", "you", nil, "we", "you", "they" })[kind]
    if kind == 3 then
        local _, _, r = strfind(v, "^doesn't (.+)$")
        if r then neg = true; rest = r else rest = PROG3[v] end
    elseif subj then
        local _, _, r = strfind(v, "^" .. subj .. " don't (.+)$")
        if r then neg = true; rest = r
        else _, _, rest = strfind(v, "^" .. subj .. " (.+)$") end
    end
    local g = rest and PROG[rest]
    if not g then return nil end
    local be = ({ "i'm", "you're", "is", "we're", "you're", "they're" })[kind]
    if neg then be = ({ "i'm not", "you aren't", "isn't", "we aren't", "you aren't", "they aren't" })[kind] end
    return be .. " " .. g
end


---------------------------------------------------------------------------
-- 0.8.6: comparatives and superlatives (rýchlejší, najrýchlejšie, Czech
-- rychleji, nejtěžší), language adverbs (slovensky = in Slovak, but
-- "nerozumiem česky" = I don't understand Czech), "ako" after a
-- comparative (= than), "ráno" after a verb (= in the morning)
---------------------------------------------------------------------------
CT.extraAdj = CT.extraAdj or {}
local EN_CMP_IRR = { good = { "better", "best" }, bad = { "worse", "worst" }, far = { "farther", "farthest" },
    little = { "less", "least" }, many = { "more", "most" }, much = { "more", "most" }, well = { "better", "best" } }
-- English comparative (sup = false) or superlative (sup = true) of an adjective
local function enCompare(a, sup)
    local n = sup and 2 or 1
    if EN_CMP_IRR[a] then return EN_CMP_IRR[a][n] end
    if strfind(a, "[^%a]") then return (sup and "most " or "more ") .. a end
    local core = strgsub(a, "([^e])e$", "%1")
    local _, syl = strgsub(core, "[aeiouy]+", "")
    if strfind(a, "y$") then _, syl = strgsub(strsub(a, 1, -2), "[aeiou]+", "") end
    if syl <= 1 then
        if strfind(a, "[^aeiou]y$") then return strsub(a, 1, -2) .. (sup and "iest" or "ier") end
        if strfind(a, "e$") then return a .. (sup and "st" or "r") end
        if strfind(a, "^[^aeiou]*[aeiou][bdgmnpt]$") then a = a .. strsub(a, -1) end
        return a .. (sup and "est" or "er")
    end
    return (sup and "most " or "more ") .. a
end
CT.EnCompare = enCompare
local CMP_END = { "ieho", "iemu", "imi", "iho", "imu", "ich", "ia", "ie", "iu", "ej", "im", "i" }
-- stems that change (väčší = bigger, menší = smaller ...), no accents
local CMP_IRR = { vac = "velky", vet = "velky", men = "maly", lep = "dobry", hor = "zly", vys = "vysoky", niz = "nizky",
    uz = "uzky", bliz = "blizky", krat = "kratky", sir = "siroky", hlub = "hluboky", hlb = "hlboky", dals = "daleky" }
-- w (no accents) -> English, "sup" or "cmp", adverb-like ending
local function compareOf(pair, w)
    local L = pair.lemmas
    if not L or strlen(w) < 5 or strfind(w, "[^a-z]") then return nil end
    local sup = false
    local x = w
    if strfind(x, "^naj") or strfind(x, "^nej") then sup = true; x = strsub(x, 4) end
    local bases, adv = {}, false
    -- Czech adverb: rychleji, pomaleji (also nejrychleji)
    if strfind(x, "eji$") and strlen(x) >= 6 then tinsert(bases, strsub(x, 1, -4)); adv = true end
    for i = 1, tgetn(CMP_END) do
        local e = CMP_END[i]
        if strsub(x, -strlen(e)) == e then
            local r = strsub(x, 1, -strlen(e) - 1)
            if strfind(r, "ejs$") then tinsert(bases, strsub(r, 1, -4))
            elseif strfind(r, "s$") then tinsert(bases, strsub(r, 1, -2)) end
            if e == "ie" then adv = true end
        end
    end
    local A, B = L.sk, L.cs
    if pair.czLine then A, B = L.cs, L.sk end
    for i = 1, tgetn(bases) do
        local b = bases[i]
        local cands
        if CMP_IRR[b] then cands = { CMP_IRR[b] }
        elseif strlen(b) >= 3 then cands = { b .. "y", b .. "i", b .. "ky", b .. "oky" } end
        for j = 1, tgetn(cands or {}) do
            local a = A.a[cands[j]] or B.a[cands[j]]
            if a and not strfind(a, " ") then return a, sup, adv end
        end
    end
    return nil
end
local LANG_ADV = { slovensky = "Slovak", anglicky = "English", cesky = "Czech", nemecky = "German", polsky = "Polish",
    madarsky = "Hungarian", rusky = "Russian", francuzsky = "French", spanielsky = "Spanish", spanelsky = "Spanish",
    taliansky = "Italian", italsky = "Italian" }
local CAN_WORDS = {}
for w in gfind("viem mozem vladzem umim muzu mozu dokazem zvladnem zvladnu", "%S+") do CAN_WORDS[w] = true end
local function tokEnglish(pair, t)
    if t.acc and pair.phrases[t.acc] then return pair.phrases[t.acc] end
    if t.exp and pair.basePhrases then return pair.basePhrases[t.key] end
    return pair.phrases[t.key]
end
local function setTok(pair, t, v, kind)
    local ak = "\3w:" .. v
    pair.phrases[ak] = v
    if kind then pair.verbKind[ak] = kind end
    t.acc = ak
end

---------------------------------------------------------------------------
-- 0.8.7: conditional (by + past form: "mohol by si mi pomôcť" = "could you
-- help me", "urobil by som to" = "I would do it"), "ať / nech" + verb
-- ("ať nechytne aggro" = "so he doesn't pull aggro"), "s mojou / s mojí"
-- with no noun after it (= with my wife), and he / she for a sentence
-- whose verb has no subject ("musí si myslet, že je dôležitá" = "she has
-- to think that she is important"), from the gender of a past form or of
-- an adjective after "je".
---------------------------------------------------------------------------
local function keySet(s)
    local t = {}
    for w in gfind(s, "%S+") do t[w] = true end
    return t
end
local ABY_SUBJ = { abych = "i", abys = "you", abychom = "we", abyste = "you", abysme = "we" }
local COND_SUBJ = { bych = "i", bychom = "we", byste = "you", bys = "you", bysme = "we" }
local COND_AUX = { som = "i", si = "you", sme = "we", ste = "you", jsem = "i", jsi = "you", jsme = "we", jste = "you" }
local PAST_AUX = keySet("som si sme ste jsem jsi jsme jste")
local CLAUSE_W = keySet("ze a ale aby ked kdyz lebo protoze pretoze nebo alebo ci jestli ak")
local SUBJ_W = keySet("ja ty on ona ono my vy oni ony to ten ta tamten tamto kto kdo nikto nikdo niekto nekdo nieco neco "
    .. "vsetci vsichni kazdy vsetko vsechno nikto nic")
-- "je tam boss" = "there is a boss"
local THERE_W = keySet("tam tu tady")
local AT_W = keySet("at nech")
-- 0.8.14: words that sit between "budem" and the infinitive ("budem teda písať")
local AUX_FILL = keySet("teda tiez taky asi uz potom vlastne este stale len urcite mozno zajtra dnes potom")
local HEY_NEXT = keySet("ty vy vsetci vsichni lidi ludia chlapci kluci decka holky baby partia")
local MOJ_W = { moji = true, mojou = true, mou = true, mojej = true, moju = true }
local PRON = { { "i", "me" }, { "you", "you" }, { "he", "him" }, { "we", "us" }, { "you", "you" }, { "they", "them" } }
local function wordsKey(toks, a, b)
    local t = {}
    for j = a, b do tinsert(t, toks[j].key) end
    return tconcat(t, " ")
end
local function setKey(pair, t, v, kind)
    setTok(pair, t, v, kind)
    t.key = t.acc
end
-- gender of a past form (urobil / urobila / urobilo / urobili)
local function pastGender(k)
    if strfind(k, "l[iy]$") then return "they" end
    if strfind(k, "la$") then return "she" end
    if strfind(k, "lo$") then return "it" end
    if strfind(k, "l$") then return "he" end
end
local function enBase(v)
    if type(v) ~= "string" then return nil end
    if v == "could" or v == "was able to" then return "could" end
    local B = CT.englishBase
    if B and B[v] then return B[v] end
    local _, _, w, rest = strfind(v, "^(%a+)( .*)$")
    if w and B and B[w] then return B[w] .. rest end
    return nil
end
-- English of a present-tense verb without its subject: neg, base
local function presentBase(v, kind)
    if type(v) ~= "string" then return nil end
    v = strgsub(v, "^i ", ""); v = strgsub(v, "^you ", ""); v = strgsub(v, "^we ", ""); v = strgsub(v, "^they ", "")
    local _, _, r = strfind(v, "^won't (.+)$")
    if r then return true, r end
    _, _, r = strfind(v, "^do[esn']*t (.+)$")
    if r then return true, r end
    _, _, r = strfind(v, "^will (.+)$")
    if r then return false, r end
    if strfind(v, "'") or strfind(v, "^am ") or strfind(v, "^is ") or strfind(v, "^are ") then return nil end
    if kind == 3 then
        if PROG3[v] then return false, PROG3[v] end
        local B = CT.englishBase
        local _, _, w, rest = strfind(v, "^(%a+)(.*)$")
        if w then
            if strfind(w, "ies$") then return false, strsub(w, 1, -4) .. "y" .. rest end
            if strfind(w, "[sxz]es$") or strfind(w, "[cs]hes$") then return false, strsub(w, 1, -3) .. rest end
            if strfind(w, "s$") then return false, strsub(w, 1, -2) .. rest end
        end
        return nil
    end
    return false, v
end

-- 0.8.16: passive participles after a form of "be" (called from markMore)
function CT.markPassive(pair, toks, n)
    -- 0.8.16: passive: "telo bolo nájdené" = "the body was found", "koláč je
    -- pečený" = "the cake is baked", Czech "byl nalezen" (tools/passive)
    local LS, LC = pair.lemmas and pair.lemmas.sk, pair.lemmas and pair.lemmas.cs
    if LS and LS.pp then
        for i = 2, n do
            local t, p0 = toks[i], toks[i - 1]
            local be = strfind(" je su bol bola bolo boli bude budu byt som sme ste jsou byl byla bylo byli budou jsem jsme jste ", " " .. p0.key .. " ", 1, true)
            if not be and i > 2 and strfind(" uz tiez uplne celkom dobre zle ", " " .. p0.key .. " ", 1, true) then
                be = strfind(" je su bol bola bolo boli bude budu jsou byl byla bylo byli budou ", " " .. toks[i - 2].key .. " ", 1, true)
            end
            local k = t.key
            -- "kúpil som jeden meč": "som" after a past form is the past tense, and
            -- number words are not participles
            if be and strfind(" som sme ste jsem jsme jste ", " " .. p0.key .. " ", 1, true) and i > 2 and VK(pair, toks[i - 2]) == "past"
               and not strfind(" bol bola bolo boli byl byla bylo byli ", " " .. toks[i - 2].key .. " ", 1, true) then be = nil end
            if pair.numberWords and pair.numberWords[k] then be = nil end
            if be then
                local en
                for _, e in ipairs({ "eho", "emu", "ych", "ymi", "ym", "ej", "om", "ou", "y", "a", "e", "i", "u", "o", "" }) do
                    if strsub(k, -strlen(e) - 1) == "n" .. e or strsub(k, -strlen(e) - 1) == "t" .. e then
                        local c = strsub(k, 1, strlen(k) - strlen(e)) .. "y"
                        -- 0.8.20: a Slovak adjective is not read as a Czech participle
                        -- ("je zelené" = green, not Czech "želený")
                        en = LS.pp[c] or (LC and LC.pp and not adjOnly(LS, k) and LC.pp[c])
                        if en then break end
                    end
                end
                if en then
                    setKey(pair, t, en)
                    -- 0.8.21: "doručený kuriérom" = delivered by courier (the
                    -- doer in the instrumental after the participle)
                    local ag = toks[i + 1]
                    if ag and not ag.acc and (strfind(ag.key, "om$") or strfind(ag.key, "ou$") or strfind(ag.key, "mi$") or strfind(ag.key, "em$")) then
                        local ne = nounOf(LS, ag.key) or (LC and nounOf(LC, ag.key))
                        if ne and not strfind(ne, " ") then setKey(pair, ag, "by " .. ne) end
                    end
                    -- "bol zabitý" alone = "he was killed", "je zlomený" = "it is broken"
                    local sj = ({ bol = "he", byl = "he", bola = "she", byla = "she", bolo = "it", bylo = "it",
                        boli = "they", byli = "they", je = "it", su = "they", jsou = "they" })[p0.key]
                    local pe = tokEnglish(pair, p0)
                    if i == 2 and sj and type(pe) == "string" and not strfind(pe, " ") then setKey(pair, p0, sj .. " " .. pe) end
                end
            end
        end
    end
end

-- 0.8.18: reflexive passive: "to sa píše s ý" = "it is written with ý",
-- "tu sa predáva mäso" = "meat is sold here" (3rd person + sa, no person as subject)
local PP_IRR = {}
for b, p in gfind("write=written eat=eaten give=given take=taken see=seen speak=spoken break=broken choose=chosen "
    .. "drive=driven forget=forgotten steal=stolen do=done go=gone know=known show=shown throw=thrown grow=grown "
    .. "draw=drawn fly=flown fall=fallen ride=ridden bite=bitten hide=hidden wake=woken wear=worn tear=torn sing=sung "
    .. "drink=drunk begin=begun swim=swum ring=rung run=run come=come become=become freeze=frozen shake=shaken "
    .. "rise=risen forgive=forgiven beat=beaten", "(%a+)=(%a+)") do PP_IRR[b] = p end
-- 0.8.20: "never didn't see" -> "never saw", "never don't" -> "never"
function CT.fixNever(s)
    s = strgsub(s, "([Nn]ever) didn't (%a+)", function(nv, v) return nv .. " " .. (enPast(v) or v) end)
    s = strgsub(s, "([Nn]ever) don't (%a+)", "%1 %2")
    s = strgsub(s, "([Nn]ever) won't (%a+)", "%1 %2")
    s = strgsub(s, "([Nn]ever) can't (%a+)", "can %1 %2")
    s = strgsub(s, " an others", " others")
    -- 0.8.23: "bojí sa pavúkov" = afraid of spiders, "neboj, ..." = don't be afraid
    if not strfind(s, "[Ww]hat [aw]%a+ %a+") and not strfind(s, "[Ww]ho [aw]%a+ %a+") then s = strgsub(s, " afraid of([,%.!%?])", " afraid%1") end
    s = strgsub(s, " afraid (%a+)", function(w)
        if strfind(" of to that so because and but or too again now anymore at all for when if there here ", " " .. w .. " ", 1, true) then return " afraid " .. w end
        return " afraid of " .. w
    end)
    s = strgsub(s, " afraid of the whole time", " afraid the whole time")
    s = strgsub(s, " mad on (%a+)", " mad at %1")
    s = strgsub(s, "^(%s*)[Nn]aturally, that ", "%1Of course ")
    -- 0.8.22: "akorát som prišiel" = "I just came"
    s = strgsub(s, "^(%s*)([Jj])ust right ([Ii]) (%a+)", function(sp, j, i, v)
        if isEnPast(strlower(v)) then return sp .. "I just " .. v end
        return sp .. j .. "ust right " .. i .. " " .. v
    end)
    return s
end

-- 0.8.19: paired conjunctions (leitus.sk spojky): "aj ty aj ja" = both you
-- and I, "ani ty ani ja" = neither you nor I (either / or after a negated
-- verb), "buď dnes alebo zajtra" = either today or tomorrow; "si" after a
-- plural past form is "self", not "you are" ("zabudli si doma" = they forgot
-- at home)
function CT.markConj(pair, toks, n)
    for i = 2, n do
        local t, p = toks[i], toks[i - 1]
        if t.key == "si" and not t.acc and VK(pair, p) == "past" and strfind(p.key, "l[iy]$") then setKey(pair, t, "") end
        -- 0.8.21: "ona si včera čítala", "Lenka si čítala": with a 3rd person
        -- subject before it, "si" is "self", not "you are"
        if t.key == "si" and not t.acc and (strfind(" on ona ono ten ta ", " " .. p.key .. " ", 1, true) or isPlaceholder(p.key)
           or (i == 2 and p.orig and strfind(p.orig, "^[A-Z]") and not tokEnglish(pair, p))) then
            for j = i + 1, (i + 3 <= n and i + 3 or n) do
                if VK(pair, toks[j]) == "past" and not strfind(toks[j].key, "l[iy]$") then setKey(pair, t, ""); break end
            end
        end
    end
    local negLine = false
    for i = 1, n do
        local k = toks[i].key
        if strsub(k, 1, 2) == "ne" and VK(pair, toks[i]) then negLine = true end
    end
    -- 0.8.21: "z postele", "z tašky", "s otcom": after a preposition with the
    -- genitive or instrumental, the -y / -e / -om form is singular (from the
    -- bed, with father), not the plural it is spelled like
    local LS, LC = pair.lemmas and pair.lemmas.sk, pair.lemmas and pair.lemmas.cs
    if LS then
        for i = 2, n do
            local t, p = toks[i], toks[i - 1]
            local k = t.key
            local gen = strfind(" z zo do bez od u okolo vedla blizko kvoli podla spred zpod mimo ", " " .. p.key .. " ", 1, true)
            local ins = (p.key == "s" or p.key == "so" or p.key == "se")
            local e = nil
            if gen then
                if strfind(k, "[yei]$") then e = 1 end
            elseif ins then
                if strfind(k, "om$") or strfind(k, "ou$") or strfind(k, "em$") then e = 2 end
            end
            if e and not t.acc and not (toks[i + 1] and pair.phrases[k .. " " .. toks[i + 1].key]) and not pair.phrases[p.key .. " " .. k] then
                local b = strsub(k, 1, -1 - e)
                if pair.phrases[k] == nil and CT.Analyze then CT.Analyze(pair, k) end
                -- the Wiktionary word list holds the plural for these spellings
                local fb = pair.fallback and pair.fallback[k]
                local cur = (type(fb) == "string" and fb) or tokEnglish(pair, t) or nounOf(LS, k) or (LC and nounOf(LC, k))
                -- "z kostí" (typed í) is the plural
                if e == 1 and t.orig and strsub(t.orig, -2) == "\195\173" then cur = nil end
                if type(cur) == "string" and not strfind(cur, " ") then
                    local cands = { strsub(cur, 1, -2), strsub(cur, 1, -3), strsub(cur, 1, -4) .. "y", strsub(cur, 1, -4) .. "f", strsub(cur, 1, -4) .. "fe" }
                    local IRR = { men = "man", women = "woman", children = "child", kids = "kid", feet = "foot", teeth = "tooth", mice = "mouse", geese = "goose", people = "person" }
                    if IRR[cur] then cands = { IRR[cur] } end
                    for _, sg in ipairs(cands) do
                        if sg ~= "" and sg ~= cur and CT.enPlural(sg) == cur then setKey(pair, t, sg); break end
                    end
                end
            end
        end
    end
    -- 0.8.20 (pravopisne.sk): "pán doktor" = doctor, "pán Novák" = Mr. Novák,
    -- "pani" alone = ma'am; "kým" + verb = while, + negated verb = until;
    -- svoj / svůj = my, your, his ... by the clause's verb
    local POSS = { "my", "your", "his", "our", "your", "their" }
    local AUXP = { som = "my", si = "your", sme = "our", ste = "your", jsem = "my", jsi = "your", jsme = "our", jste = "your" }
    for i = 1, n do
        local t, nx = toks[i], toks[i + 1]
        local k = t.key
        -- "taký dobrý" = so good, "taký meč" = such a sword
        if t.acc and strfind(" taky taka take taku ", " " .. k .. " ", 1, true) and nx
           and (adjOnly(pair.lemmas.sk, nx.key) or adjOnly(pair.lemmas.cs, nx.key)) then
            local nn = toks[i + 2]
            if not (nn and not CLAUSE_W[nn.key] and (nounOf(pair.lemmas.sk, nn.key) or nounOf(pair.lemmas.cs, nn.key))) then setKey(pair, t, "so") end
        end
        if (k == "pan" or k == "pani") and not t.acc then
            local ne = nx and tokEnglish(pair, nx)
            if nx and not ne and pair.lemmas and not isPlaceholder(nx.key)
               and (nounOf(pair.lemmas.sk, nx.key) or nounOf(pair.lemmas.cs, nx.key) or (pair.fallback and pair.fallback[nx.key]) or (pair.fallbackCz and pair.fallbackCz[nx.key])) then ne = "noun" end
            if nx and type(ne) == "string" and ne ~= "" and not isPlaceholder(nx.key) and not CLAUSE_W[nx.key] then setKey(pair, t, "")
            elseif nx and not ne then setKey(pair, t, k == "pan" and "Mr." or "Mrs.")
            elseif not nx then setKey(pair, t, k == "pan" and "sir" or "ma'am") end
        elseif (k == "kym" or k == "pokym") and not t.acc then
            for j = i + 1, (i + 4 < n and i + 4 or n) do
                local v = VK(pair, toks[j])
                if v and v ~= "aux" then
                    local neg = strsub(toks[j].key, 1, 2) == "ne"
                    setKey(pair, t, neg and "until" or "while")
                    -- "kým neprídem" = until I come
                    local e = tokEnglish(pair, toks[j])
                    if neg and type(e) == "string" then
                        local e2 = strgsub(e, "won't ", "")
                        e2 = strgsub(e2, "don't ", "")
                        e2 = strgsub(e2, "doesn't (%a+)", "%1s")
                        if e2 ~= e then setTok(pair, toks[j], e2); toks[j].key = toks[j].acc end
                    end
                    break
                end
            end
        elseif strfind(" svoj svoja svoje svoju svojho svojej svojmu svojom svojim svojou svoji svojich svojimi svuj svou sveho svemu svem svym sve svych svymi ", " " .. k .. " ", 1, true)
           and not t.acc and not (nx and pair.phrases[k .. " " .. nx.key]) and not (toks[i - 1] and pair.phrases[toks[i - 1].key .. " " .. k]) then
            local a, b = i, i
            while a > 1 and not CLAUSE_W[toks[a - 1].key] do a = a - 1 end
            while b < n and not CLAUSE_W[toks[b + 1].key] do b = b + 1 end
            local ps = nil
            for j = a, b do
                local v = VK(pair, toks[j])
                if type(v) == "number" then ps = POSS[v]; break end
                if v == "past" then
                    -- "kúpil som svoj meč" = my; the aux next to the past form
                    local au = (toks[j + 1] and AUXP[toks[j + 1].key]) or (toks[j - 1] and AUXP[toks[j - 1].key])
                    local g = pastGender(toks[j].key)
                    ps = au or ({ he = "his", she = "her", it = "its", they = "their" })[g]
                    break
                end
            end
            if ps then setKey(pair, t, ps) end
        end
    end
    -- 0.8.20: "kto to urobil" = who did it ("to" after a past verb), and
    -- "nikto to nepočul" = nobody heard it (no double negative in English)
    local function covered(j)
        for a = (j > 3 and j - 3 or 1), j do
            for b = j, (j + 3 <= n and j + 3 or n) do
                if b > a and pair.phrases[wordsKey(toks, a, b)] then return true end
            end
        end
    end
    for i = 2, n - 1 do
        local t, nx, pv = toks[i], toks[i + 1], toks[i - 1]
        local nk = VK(pair, nx)
        if t.key == "to" and not t.acc and (nk == "past" or nk == 1 or nk == 2 or nk == 3 or nk == 4 or nk == 5 or nk == 6) and not VK(pair, pv) and not CLAUSE_W[pv.key]
           and not strfind(" je su bude budu jsou neni nie byva ", " " .. nx.key .. " ", 1, true)
           and (SUBJ_W[pv.key] or isPlaceholder(pv.key) or (pair.lemmas and (nounOf(pair.lemmas.sk, pv.key) or nounOf(pair.lemmas.cs, pv.key))))
           and not strfind(" bol bola bolo boli byl byla bylo byli som si sme ste jsem jsi jsme jste by na do za po v vo s so z zo k ku o od pre pri ", " " .. pv.key .. " ", 1, true)
           and not strfind(" bol bola bolo boli byl byla bylo byli ", " " .. nx.key .. " ", 1, true) and not covered(i) and not covered(i + 1) then
            toks[i], toks[i + 1] = nx, t
            setKey(pair, t, "it")
        end
    end
    local hasNo = false
    for i = 1, n do
        if strfind(" nikto nikdo nikdy ", " " .. toks[i].key .. " ", 1, true) then hasNo = true end
    end
    if hasNo then
        -- "nikto nič nevie" = nobody knows anything
        local seen = false
        local ANY = { nic = "anything", nikto = "anybody", nikdo = "anybody", nikde = "anywhere", nikdy = "ever", nikomu = "anyone" }
        local i = 1
        while i <= n do
            local k = toks[i].key
            if ANY[k] and not toks[i].acc then
                if seen and not covered(i) then
                    setKey(pair, toks[i], ANY[k])
                    -- the object goes after the verb ("nič nevie" = knows anything)
                    if k ~= "nikdy" and k ~= "nikde" then
                        local j = i + 1
                        while j <= n and ANY[toks[j].key] do j = j + 1 end
                        if j <= n and type(VK(pair, toks[j])) == "number" then
                            local t = tremove(toks, i)
                            tinsert(toks, j, t)
                            i = i - 1
                        end
                    end
                end
                seen = true
            end
            i = i + 1
        end
        for i = 1, n do
            local t = toks[i]
            local e = tokEnglish(pair, t)
            local kind = VK(pair, t)
            if type(e) == "string" and strsub(t.key, 1, 2) == "ne" and kind and not covered(i) then
                local pre = ""
                local _, _, s1, r1 = strfind(e, "^(%a+) (%a+n't.*)$")
                if s1 then pre = s1 .. " "; e = r1 end
                local out = nil
                local _, _, x = strfind(e, "^didn't (%a+)$")
                if x then out = enPast(x) or x end
                _, _, x = strfind(e, "^won't (%a+)$")
                if x then out = "will " .. x end
                _, _, x = strfind(e, "^don't (%a+)$")
                if x then out = x end
                _, _, x = strfind(e, "^doesn't (%a+)$")
                if x then
                    if strfind(x, "[sxo]$") or strfind(x, "[cs]h$") then out = x .. "es"
                    elseif strfind(x, "[^aeiou]y$") then out = strsub(x, 1, -2) .. "ies"
                    elseif x == "have" then out = "has"
                    else out = x .. "s" end
                end
                _, _, x = strfind(e, "^can't (%a+)$")
                if x then out = "can " .. x end
                if e == "isn't" or e == "wasn't" or e == "aren't" or e == "weren't" then out = strsub(e, 1, -4) end
                if e == "can't" or e == "cannot" or e == "doesn't be able to" or e == "don't be able to" then out = "can" end
                if e == "won't" then out = "will" end
                -- "nič som nedostal": the past tense with som / si ... is left to its template
                local aux = false
                for j = (i > 2 and i - 2 or 1), (i + 2 <= n and i + 2 or n) do
                    if PAST_AUX[toks[j].key] or COND_AUX[toks[j].key] and kind == "past" then aux = true end
                end
                if kind == "past" and aux then out = nil end
                if out then setTok(pair, t, pre .. out, kind); t.key = t.acc end
            end
        end
    end
    for a = 1, n - 3 do
        local ka = toks[a].key
        if (ka == "aj" or ka == "i" or ka == "ani") and not toks[a].acc then
            for b = a + 2, (a + 4 < n and a + 4 or n - 1) do
                local kb = toks[b].key
                if CLAUSE_W[kb] then break end
                if kb == ka and not toks[b].acc and toks[b + 1].key ~= "tak" and toks[b + 1].key ~= "to" then
                    if ka == "ani" then
                        setKey(pair, toks[a], negLine and "either" or "neither")
                        setKey(pair, toks[b], negLine and "or" or "nor")
                    else
                        setKey(pair, toks[a], "both")
                        setKey(pair, toks[b], "and")
                    end
                    break
                end
            end
        elseif ka == "bud" and not toks[a].acc then
            for b = a + 2, (a + 6 < n and a + 6 or n - 1) do
                local kb = toks[b].key
                if kb == "alebo" or kb == "nebo" then setKey(pair, toks[a], "either"); break end
            end
        end
    end
    -- 0.8.23: the pair split by a comma: "buď prídeš, alebo nie", "nedostal
    -- ani jednotku, ani dvojku" (the line is cut into parts at commas)
    local line = pair.lineText
    if line then
        local cnt, at = 0, nil
        for i = 1, n do
            if toks[i].key == "ani" and not toks[i].acc then cnt = cnt + 1; at = i end
        end
        if cnt == 1 and pair.conjAni then
            setKey(pair, toks[at], pair.conjAni)
            pair.conjAni = nil
        elseif cnt == 1 and at < n and strfind(line, ",%s*ani%s") then
            local _, e1 = strfind(line, "ani%s")
            if e1 and strfind(line, ",%s*ani%s", e1) then
                setKey(pair, toks[at], negLine and "either" or "neither")
                pair.conjAni = negLine and "or" or "nor"
            end
        end
        if n >= 2 and toks[1].key == "bud" and not toks[1].acc and n < 7 and not pair.phrases[toks[1].key .. " " .. toks[2].key]
           and (VK(pair, toks[2]) or strfind(" ja ty on ona ono my vy oni to dnes zajtra teraz potom tu tam ", " " .. toks[2].key .. " ", 1, true)) then
            local hasOr = false
            for i = 2, n do
                if toks[i].key == "alebo" or toks[i].key == "nebo" then hasOr = true end
            end
            if not hasOr and (strfind(line, ",%s*alebo%s") or strfind(line, ",%s*nebo%s")) then setKey(pair, toks[1], "either") end
        end
    end
end

function CT.markReflPassive(pair, toks, n)
    local L = pair.lemmas
    for i = 1, n do
        local t = toks[i]
        local kind = VK(pair, t)
        if kind == 3 or kind == 6 then
            -- "sa" right before or after the verb (also "sa tam píše", "sa to píše")
            local s = nil
            for j = i - 3, i + 1 do
                local u = toks[j]
                if u and j ~= i and (u.key == "sa" or u.key == "se") then s = j end
            end
            if s and s < i then
                for j = s + 1, i - 1 do
                    if not strfind(" tam tu to tak uz este casto vzdy ", " " .. toks[j].key .. " ", 1, true) then s = nil; break end
                end
            end
            local P = pair.phrases
            if s and (P[t.key .. " sa"] or P["sa " .. t.key]) then s = nil end
            -- a hand phrase with these words in it ("nech sa páči") wins
            if s then
                local lo, hi = (s < i) and s or i, (s < i) and i or s
                for a = (lo > 2 and lo - 2 or 1), lo do
                    for b = hi, (hi + 2 <= n and hi + 2 or n) do
                        if b > a and (a < lo or b > hi or b - a >= 1) and P[wordsKey(toks, a, b)] then s = nil end
                    end
                end
            end
            if s then
                -- a person in the clause makes it a real reflexive verb
                local a, b = i, i
                while a > 1 and not CLAUSE_W[toks[a - 1].key] do a = a - 1 end
                while b < n and not CLAUSE_W[toks[b + 1].key] do b = b + 1 end
                for j = a, b do
                    local k = toks[j].key
                    if strfind(" ja ty on ona ono my vy oni ony kto kdo niekto nekdo nikto nikdo kazdy vsetci ", " " .. k .. " ", 1, true)
                       or isPlaceholder(k) or (L and L.sk.anim and (L.sk.anim[k] or (L.sk.animPl and L.sk.animPl[k])))
                       or strfind(" kid kids child children people player players guys girl girls boy boys man men woman women friend friends ",
                           " " .. tostring(tokEnglish(pair, toks[j])) .. " ", 1, true) then
                        s = nil; break
                    end
                end
            end
            if s then
                local neg, base = presentBase(tokEnglish(pair, t), kind)
                if base and not strfind(base, " ") and not strfind(" be have play learn laugh fear sit lie stand wash dress feel call teach ", " " .. base .. " ", 1, true) then
                    local pp = (base == "tell" and "said") or PP_IRR[base] or enPast(base)
                    local be = (kind == 3) and (neg and "isn't" or "is") or (neg and "aren't" or "are")
                    setKey(pair, t, be .. " " .. pp)
                    setKey(pair, toks[s], "")
                    -- "nepíše sa to tak": "to" is the subject: "it isn't written like that"
                    for j = i + 1, (i + 2 <= n and i + 2 or n) do
                        if toks[j].key == "to" and j > s then
                            local u = tremove(toks, j)
                            setKey(pair, u, "it")
                            tinsert(toks, i, u)
                            break
                        end
                    end
                end
            end
        end
    end
end

-- 0.8.28: the subject named inside an "aby" clause with a 3rd person verb:
-- right after "aby" ("aby healer prišiel") or, for people, right after the
-- verb ("aby prišiel Marek"). Its token is emptied, its English returned.
-- "aby prišiel aj on" = him to come too.
local ABY_PRON = { on = "him", ona = "her", oni = "them", ony = "them", niekto = "someone", nekdo = "someone",
    nikto = "nobody", nikdo = "nobody", vsetci = "everyone", vsichni = "everyone" }
local ABY_ROLE = keySet("tank healer dps leader mage hunter rogue priest druid warlock warrior paladin shaman")
function CT.abySubject(pair, toks, i, p)
    local L = pair.lemmas
    local at
    for j = i + 1, tgetn(toks) do if toks[j] == p then at = j; break end end
    if not at then return nil end
    local nx, nx2 = toks[at + 1], toks[at + 2]
    if nx and nx2 and (nx.key == "aj" or nx.key == "i" or nx.key == "tiez" or nx.key == "taky") and ABY_PRON[nx2.key] then
        local v = ABY_PRON[nx2.key]
        setKey(pair, nx, "too"); setKey(pair, nx2, "")
        return v
    end
    local function name(u, after)
        if not u then return nil end
        if ABY_PRON[u.key] then return ABY_PRON[u.key] end
        if isPlaceholder(u.key) then return u.orig or u.key end
        if VK(pair, u) or INF(pair, u) or pair.clitics[u.key] then return nil end
        if ABY_ROLE[u.key] then return "the " .. u.key end
        local e = tokEnglish(pair, u)
        if e == nil and not after and strfind(u.orig or "", "^%u%l+$") then return u.orig end
        if type(e) ~= "string" or e == "" or not L then return nil end
        if after and not (L.sk.anim[u.key] or L.cs.anim[u.key]) then return nil end
        if L.sk.n[u.key] or L.cs.n[u.key] or L.sk.anim[u.key] or L.cs.anim[u.key] then
            if not strfind(e, " ") and not strfind(e, "^%u") then e = "the " .. e end
            return e
        end
    end
    local a = i + 1
    while a < at and pair.clitics[toks[a].key] do a = a + 1 end
    local u = a < at and toks[a]
    local v = u and name(u)
    if not v then u = nx; v = name(u, true) end
    if v then setKey(pair, u, "") end
    return v
end

-- 0.8.28: "od slova písať" = from the word "to write": after "slovo" an
-- infinitive is the word talked about. A noun in -o has the same spelling for
-- "of the word" and "words"; after od / do / z / bez ... it is singular.
local GEN_SG = keySet("od do z zo ze bez beze u okolo vedla vedle podla podle namiesto misto kolem ohladom toho tohto tohoto "
    .. "kazdeho jedneho jednoho tvojho mojho")
function CT.markWordTalk(pair, toks)
    local L = pair.lemmas
    for i = 1, tgetn(toks) do
        local t, p0, nx = toks[i], toks[i - 1], toks[i + 1]
        local word = strfind(" slovo slova slovu slove slovom slovem ", " " .. t.key .. " ", 1, true)
        if p0 and GEN_SG[p0.key] and strfind(t.key, "a$") and strsub(t.orig or "", -2) ~= "\195\161" then
            local b = strsub(t.key, 1, -2) .. "o"
            local s = L.sk.n[b] or L.cs.n[b]
            if s and not strfind(s, " ") and tokEnglish(pair, t) == CT.enPlural(s) then setTok(pair, t, s) end
        end
        -- "to slovo" = that word
        if word and p0 and p0.key == "to" then setKey(pair, p0, "that") end
        if word and nx and INF(pair, nx) then
            local e = tokEnglish(pair, nx)
            if type(e) == "string" then setKey(pair, nx, '"to ' .. strgsub(e, "^to ", "") .. '"') end
        end
        -- "pořád hraješ?" = do you still play; "ještě pořád" = still
        if t.key == "porad" and ((p0 and p0.key == "este") or strfind(pair.lineText or "", "?", 1, true)) then
            setKey(pair, t, "still")
            if p0 and p0.key == "este" then setKey(pair, p0, "") end
        end
    end
end

-- 0.8.29: a noun followed by a noun in the genitive needs "of": "konec
-- světa" = the end of the world, "väčšina hráčov" = most of the players.
-- Only after these words, where the next noun can hardly be anything else.
local OF_HEAD = {}
-- English of a token, also from the word lists that are only looked at last
local function anyEnglish(pair, t)
    local e = tokEnglish(pair, t)
    if e == nil and pair.czLine and pair.fallbackCz then e = pair.fallbackCz[t.key] end
    if e == nil and pair.fallback then e = pair.fallback[t.key] end
    if e == nil and pair.fallbackCz then e = pair.fallbackCz[t.key] end
    return e
end
local function anyInf(pair, t)
    return INF(pair, t) or (pair.fallbackInf and pair.fallbackInf[t.key]) or (pair.fallbackCzInf and pair.fallbackCzInf[t.key])
end
CT.ofHead = OF_HEAD   -- also read by CT.markClauses
for en, list in pairs({
    ["the end of"] = "konec koniec konca konce konci koncu", ["the beginning of"] = "zaciatok zaciatku zacatek zacatku",
    ["the meaning of"] = "zmysel smysl", ["the middle of"] = "stred stredu", ["the king of"] = "kral",
    ["the price of"] = "cena cenu", ["the name of"] = "meno jmeno nazov nazev", ["most of"] = "vacsina vacsinu vetsina vetsinu",
    ["part of"] = "cast", ["a piece of"] = "kus kousek kusok", ["the rest of"] = "zvysok zbytek", ["a waste of"] = "strata ztrata",
    ["the question of"] = "otazka otazku", ["a lack of"] = "nedostatok nedostatek", ["the number of"] = "pocet" }) do
    for w in gfind(list, "%S+") do OF_HEAD[w] = en end
end
-- what stands after these is one certain thing: the end of the road
local OF_THE = { ["the end of"] = true, ["the beginning of"] = true, ["the middle of"] = true, ["the king of"] = true,
    ["the name of"] = true, ["the rest of"] = true }
function CT.markOf(pair, toks)
    local L = pair.lemmas
    local A, B = L.sk, L.cs
    if pair.czLine then A, B = B, A end
    local function genitive(u)
        local k = u and u.key
        if not k or VK(pair, u) or INF(pair, u) or isPlaceholder(k) or isNumber(k) or NOUN_CTX[k] or pair.clitics[k] then return false end
        -- the dictionary form is a new subject or object, not "of"
        if A.n[k] then return false end
        if k == "penez" or k == "penazi" or k == "peniazi" then return type(anyEnglish(pair, u)) == "string" end
        if nounOf(A, k) or nounOf(B, k) then return type(anyEnglish(pair, u)) == "string" end
        -- hry, zlata, života: endings nounOf does not try
        local _, _, st, e = strfind(k, "^(..+)([aeiyu])$")
        if not st then return false end
        for _, D in ipairs({ A, B }) do
            if (e == "a" and (D.n[st] or D.n[st .. "o"])) or (e ~= "a" and (D.n[st] or D.n[st .. "a"])) then
                return type(anyEnglish(pair, u)) == "string"
            end
        end
        return false
    end
    -- "cesty", "hry", "mesta": of one road; "of roads" has other endings
    -- (ciest, hráčov, ľudí)
    local function single(u)
        local g = anyEnglish(pair, u)
        if strfind(u.key, "[aeyu]$") and strfind(g, "[^s]s$") and CT.enPlural(strsub(g, 1, -2)) == g then return strsub(g, 1, -2) end
        return g
    end
    for i = 1, tgetn(toks) - 1 do
        local h = OF_HEAD[toks[i].key]
        local nx = toks[i + 1]
        if h and not pair.phrases[toks[i].key .. " " .. nx.key]
           and not (toks[i - 1] and pair.phrases[toks[i - 1].key .. " " .. toks[i].key .. " " .. nx.key]) then
            local ok = genitive(nx)
            if not ok and toks[i + 2] and (strfind(nx.key, "[ey]ho$") or strfind(nx.key, "ej$") or strfind(nx.key, "[yi]ch$"))
               and tokEnglish(pair, nx) and (adjOnly(A, nx.key) or adjOnly(B, nx.key)) then ok = genitive(toks[i + 2]) end
            if ok then
                local p0 = toks[i - 1]
                -- "tvoja otázka", "základní otázka": no second article
                if p0 and (NOUN_CTX[p0.key] and strfind(p0.key, "^[mts]v?oj") or adjOnly(A, p0.key) or adjOnly(B, p0.key)) then
                    h = strgsub(strgsub(h, "^the ", ""), "^a ", "")
                end
                toks[i].ofKey = toks[i].key
                setKey(pair, toks[i], h)
                local base = OF_HEAD[toks[i].ofKey]
                local many = base == "most of" or base == "the number of"
                local g = single(nx)
                if base == "most of" and g == "people" then
                    setKey(pair, toks[i], "most")                 -- most people
                elseif (many and base == "most of") or OF_THE[base] then
                    if not strfind(g, "^the ") and not strfind(g, "^%u") and g ~= "life" and g ~= "people" then g = "the " .. g end
                end
                setKey(pair, nx, g)
                -- "na konci" = at the end
                if p0 and p0.key == "na" and (base == "the end of" or base == "the beginning of") then setKey(pair, p0, "at") end
            end
        elseif not h and CT.noThe then CT.genOf(pair, toks, i, A, B)
        end
    end
end

-- 0.8.47: "farba noveho mecha" = color of the new sword, "teoria evolucie" =
-- theory of evolution: a noun right after a noun, in a form that says "of".
function CT.genOf(pair, toks, i, A, B)
    local t = toks[i]
    local function key(u) return u and (u.src or u.key) end
    -- a dictionary form: from the noun lists, or a word whose English is a noun
    local function noun(k)
        if A.n[k] or B.n[k] then return true end
        if pair.verbKind[k] or strlen(k) < 3 then return false end
        local w = anyEnglish(pair, { key = k }) or CT.phraseList and CT.phraseList[k] or CT.wordOf and CT.wordOf(k)
        return type(w) == "string" and CT.englishSets(pair).noun[w]
    end
    local function plain(u)
        local k = u and u.key
        return k and not VK(pair, u) and not INF(pair, u) and not isPlaceholder(k) and not isNumber(k) and not NOUN_CTX[k]
            and not pair.clitics[k] and not (pair.pastAux and pair.pastAux[k]) and (not u.idiom or u.src)
    end
    local function word(u)
        local e = anyEnglish(pair, u)
        if type(e) == "string" and strfind(e, "^%a+$") then return e end
    end
    local function adj(k) return adjOnly(A, k) or adjOnly(B, k) end
    local hk = key(t)
    if not plain(t) or strlen(hk) < 3 or strfind(hk, "ovi$") or strfind(hk, "om$") or strfind(hk, "mi$") or strfind(hk, "ej$") or strfind(hk, "[ey]ho$") or strfind(hk, "[ei]mu$")
        or strfind(hk, "[yi]ch$") or strfind(hk, "ckem$") or strfind(hk, "nem$") or adj(hk) then return end
    if hk == "rada" or pair.verbKind[hk] or not (A.n[hk] or B.n[hk] or nounOf(A, hk) or nounOf(B, hk)) then return end
    local he = word(t)
    if not he and t.src then he = anyEnglish(pair, t); if type(he) ~= "string" or not strfind(he, "^the %a+$") then he = nil end end
    if not he or strfind(" all every each both some any enough much many more most several same such other next last this that these those one what who which everything nothing something anything someone nobody hundred thousand first second time times today tomorrow yesterday two three four five six seven eight nine ten once twice up down over here there where how then now also only just people thanks thank player million millions thousands hundreds billion billions ", " " .. strlower(he) .. " ", 1, true) then return end
    local j, nx = i + 1, toks[i + 1]
    if plain(nx) and word(nx) and (strfind(key(nx), "[ey]ho$") or strfind(key(nx), "ej$") or strfind(key(nx), "[yi]ch$")) and adj(key(nx)) then j = i + 2; nx = toks[j] end
    if not plain(nx) or (nx.cl ~= t.cl) then return end
    local k = key(nx)
    local pk = toks[i - 1] and key(toks[i - 1])
    if pair.phrases[hk .. " " .. k] or pk and pair.phrases[pk .. " " .. hk .. " " .. k] or pair.verbKind[k] or he == "lag" or hk == "pol" or k == "lide" or k == "ludia" then return end
    if A.n[k] or adj(k) then return end
    local e = word(nx)
    if not e then return end
    local E, b = CT.englishSets(pair), CT.englishBase
    if b and b[strlower(he)] or not (E.noun[strlower(he)] or E.plural[strlower(he)] or he == "half" or strfind(he, "^the ")) then return end
    -- the ending: one thing or many
    local many
    local _, _, st, x = strfind(k, "^(..+)(ov)$")
    if st and (noun(st) or noun(st .. "a") or nounOf(A, k) or nounOf(B, k)) then many = true
    else
        _, _, st, x = strfind(k, "^(..+)([aeiyu])$")
        if not st then return end
        if (x == "y" or x == "e") and noun(st .. "a") then many = false
        elseif x == "a" and (noun(st) or noun(st .. "o")) then many = false
        elseif x == "u" and noun(st) and not (A.n[st .. "a"] or B.n[st .. "a"]) then many = strfind(nx.orig or "", "\197\175$") and true or false
        elseif x == "i" and strfind(st, "ost$") and noun(st) then many = false end
        if many == nil then return end
    end
    if not many then
        local one = strfind(e, "[^s]s$") and not strfind(e, "ics$") and strsub(e, 1, -2)
        if strfind(e, "[^aeiou]ies$") then one = strsub(e, 1, -4) .. "y" elseif strfind(e, "[sxc]h?es$") and not strfind(e, "[aeiou]ses$") then one = strsub(e, 1, -3) end
        local w = CT.englishSets(pair).plural[e]
        if e == "people" then many = true elseif type(w) == "string" then e = w elseif one and CT.enPlural(one) == e then e = one end
        if j == i + 1 and not strfind(CT.noThe, " " .. strlower(e) .. " ", 1, true) and strfind(e, "^%l") then e = "the " .. e
        elseif j == i + 2 and not strfind(CT.noThe, " " .. strlower(e) .. " ", 1, true) and not strfind(word(toks[i + 1]), "^the ") then
            local ae = word(toks[i + 1]); toks[i + 1].src = key(toks[i + 1]); setKey(pair, toks[i + 1], "the " .. ae)
        end
    end
    nx.src = k; setKey(pair, nx, e)
    t.src = hk; setKey(pair, t, he .. " of")
end

-- 0.8.29: "bude se muset psát" = it will have to be written: nobody is
-- named, so what is done to a thing is passive. Only for verbs done to things
-- ("bude se muset učit" = he'll have to study stays).
local IMP_DO = keySet("write do make fix repair change solve buy sell pay finish clean cook open close translate find check "
    .. "update add remove explain test kill farm restore build rewrite edit improve repeat postpone cancel move collect split")
local IMP_AUX = { bude = "will have to be", nebude = "won't have to be", muselo = "had to be", musela = "had to be", musel = "had to be",
    nemuselo = "didn't have to be" }
local IMP_ONE = { bude = "will be", nebude = "won't be" }
function CT.markImpersonal(pair, toks)
    local i = 1
    while i <= tgetn(toks) do
        local t = toks[i]
        local fin = IMP_AUX[t.key]
        if fin then
            local j, refl, it, must = i + 1, nil, nil, nil
            local pv = toks[i - 1]
            if pv and (pv.key == "sa" or pv.key == "se") then refl = pv end
            while toks[j] and j <= i + 4 do
                local u = toks[j]
                if u.key == "sa" or u.key == "se" then refl = u
                elseif u.key == "to" then it = u
                elseif u.key == "muset" or u.key == "musiet" then must = u
                else break end
                j = j + 1
            end
            local v = toks[j]
            local e = v and anyInf(pair, v) and anyEnglish(pair, v)
            e = type(e) == "string" and strgsub(e, "^to ", "")
            local be = fin
            if not must and strfind(t.key, "bude$") then be = IMP_ONE[t.key] end
            if refl and e and IMP_DO[e] then
                local s = i - 1
                if refl == pv then s = i - 2 end
                local sj = toks[s]
                -- the thing itself stands before it: "zbraň se bude muset opravit"
                local own = sj and (sj.key == "to" or (tokEnglish(pair, sj) and (pair.lemmas.sk.n[sj.key] or pair.lemmas.cs.n[sj.key])))
                -- a thing after it is the subject too: "bude sa opravovať most"
                local af = toks[j + 1]
                -- "koupit nový meč": the adjective goes along
                local af2 = toks[j + 2]
                local two = af and af2 and (adjOnly(pair.lemmas.sk, af.key) or adjOnly(pair.lemmas.cs, af.key))
                    and (pair.lemmas.sk.n[af2.key] or pair.lemmas.cs.n[af2.key]) and not VK(pair, af2)
                local late = two and not own and not it and af or not own and not it and af and (pair.lemmas.sk.n[af.key] or pair.lemmas.cs.n[af.key])
                    and not VK(pair, af) and not (af.key == "to") and af
                if sj and sj.key == "to" then setKey(pair, sj, "it") end
                local out = be .. " " .. (PP_IRR[e] or enPast(e))
                if not own and not late then out = "it " .. out end
                for m = i, j - 1 do setKey(pair, toks[m], "") end
                setKey(pair, refl, "")
                setKey(pair, v, out)
                if late then
                    if tokEnglish(pair, af) == nil then setKey(pair, af, pair.lemmas.sk.n[af.key] or pair.lemmas.cs.n[af.key]) end
                    tremove(toks, j + 1); tinsert(toks, j, af)
                    if two then tremove(toks, j + 2); tinsert(toks, j + 1, af2) end
                end
                -- "písať jednoduchšie": how, not what kind
                local how = toks[j + 1]
                if how and how.key == "jednoduchsie" then setKey(pair, how, "more simply") end
                i = j
            end
        elseif INF(pair, t) and toks[i + 1] and toks[i + 1].key == "jednoduchsie" then
            setKey(pair, toks[i + 1], "more simply")
        end
        -- "to nebude lehké" = it won't be easy
        if t.key == "nebude" then
            local inf = false
            for m = i + 1, (i + 4 <= tgetn(toks) and i + 4 or tgetn(toks)) do
                if CLAUSE_W[toks[m].key] then break end
                if anyInf(pair, toks[m]) then inf = true end
            end
            if not inf and toks[i + 1] and not pair.phrases["nebude " .. toks[i + 1].key] then setKey(pair, t, "won't be") end
        end
        -- "chce to cvik / čas / víc lidí" = it takes practice / time / more people
        if t.key == "chce" and toks[i + 1] and toks[i + 1].key == "to" and toks[i + 2]
           and not (toks[i - 1] and (toks[i - 1].key == "on" or toks[i - 1].key == "ona" or isPlaceholder(toks[i - 1].key))) then
            local u = toks[i + 2]
            local v = tokEnglish(pair, u)
            local L = pair.lemmas
            if QUANT[u.key] or strfind(" viac vic vice trochu trosku ", " " .. u.key .. " ", 1, true) or ((L.sk.n[u.key] or L.cs.n[u.key]) and not L.sk.anim[u.key] and not L.cs.anim[u.key]
               and not VK(pair, u) and not INF(pair, u)) then
                setKey(pair, t, "it takes"); setKey(pair, toks[i + 1], "")
                if v == nil then setKey(pair, u, L.cs.n[u.key] or L.sk.n[u.key]) end
            end
        end
        i = i + 1
    end
end

-- 0.8.32: "báť sa" = to be afraid and "diať sa" = to be going on, in any
-- word order ("uz som sa bal ze cosi sa deje"), Slovak and Czech. Without
-- sa / se the same letters mean other things: bal = packed, dej = give.
local FEAR = { bal = "he", bala = "she", balo = "it", bali = "they" }
local FEAR_NOW = { bojim = "I", bojis = "you", boji = "he", bojime = "we", bojite = "you", boja = "they" }
local FEAR_AUX = { som = "I", sem = "I", jsem = "I", si = "you", jsi = "you", ses = "you", sme = "we", jsme = "we", ste = "you", jste = "you" }
local GO_ON = { deje = "is", deju = "are", dialo = "was", diali = "were", delo = "was", dely = "were" }
-- these go between "was" and "afraid" / "going on"
local MID_ADV = { uz = "already", stale = "still", furt = "still", porad = "still", vzdy = "always", vzdycky = "always", nikdy = "never",
    velmi = "very", moc = "very", strasne = "really", fakt = "really", naozaj = "really", trochu = "a bit", trosku = "a bit", tiez = "also", taky = "also", vlastne = "actually",
    len = "only", iba = "only", jen = "only", jenom = "only",
    zase = "", zas = "", prave = "", teraz = "", ted = "" }
local AFTER_ADV = { zase = "again", zas = "again", prave = "right now", teraz = "now", ted = "now" }
local GO_SUBJ = { nieco = "something", neco = "something", cosi = "something", nic = "nothing", co = "what", cokolvek = "anything", vsetko = "everything", to = "that" }
local GO_DAT = { mne = "me", mna = "me", tebe = "you", ti = "you", mi = "me", mu = "him", jej = "her", im = "them", nam = "us", vam = "you" }
local FEAR_OBJ = { ma = "me", mna = "me", me = "me", ta = "you", teba = "you", tebe = "you", te = "you", ho = "him", neho = "him", nej = "her", jej = "her",
    ich = "them", nich = "them", jich = "them", nas = "us", vas = "you", toho = "that" }
local BE_NOW = { I = "am", he = "is", she = "is", it = "is" }
local OPENS = keySet("tak lebo pretoze protoze ze aby ked kdyz ak ci jestli nebo alebo a ale")
function CT.markReflexive(pair, toks)
    local afterPast = pair.linePast
    local i = 1
    while i <= tgetn(toks) do
        local t = toks[i]
        local k, neg = t.key, false
        if strsub(k, 1, 2) == "ne" and (FEAR[strsub(k, 3)] or FEAR_NOW[strsub(k, 3)] or GO_ON[strsub(k, 3)]) then k, neg = strsub(k, 3), true end
        local kind = FEAR[k] and "was" or FEAR_NOW[k] and "now" or GO_ON[k] and "go"
        if not kind and not CLAUSE_W[k] and VK(pair, t) == "past" then afterPast = true end
        if kind then
            -- the clause around the verb
            local a, b = i, i
            while toks[a - 1] and toks[a - 1].cl == t.cl and not OPENS[toks[a - 1].key] do a = a - 1 end
            while toks[b + 1] and toks[b + 1].cl == t.cl and not OPENS[toks[b + 1].key] do b = b + 1 end
            local refl, aux
            for m = a, b do
                local u = toks[m].key
                if u == "sa" or u == "se" or u == "ses" then refl = m end
                if FEAR_AUX[u] and kind == "was" then aux = m end
            end
            if refl and refl > i + 3 then refl = nil end
            if refl and kind == "go" then
                local op = toks[a - 1]
                CT.goingOn(pair, toks, i, a, b, k, neg, afterPast and op and op.key == "ze")
                afterPast = false
            elseif refl then
                CT.beAfraid(pair, toks, i, a, b, k, neg, aux)
                if kind == "was" then afterPast = true end
            elseif aux and kind == "was" and strlower(t.orig or "") == (neg and "ne" or "") .. k then
                -- "bal som darčeky" = I packed gifts
                setKey(pair, toks[aux], FEAR_AUX[toks[aux].key])
                setKey(pair, t, neg and "didn't pack" or "packed")
                if aux > i then toks[i], toks[aux] = toks[aux], toks[i] end
            end
        end
        i = i + 1
    end
    pair.linePast = afterPast
end
function CT.beAfraid(pair, toks, i, a, b, k, neg, aux)
    local who = aux and FEAR_AUX[toks[aux].key] or FEAR[k] or FEAR_NOW[k]
    local past = FEAR[k]
    local mids, front, back, objs = "", {}, {}, {}
    local named, ask, pron, atAll
    for m = a, b do
        local u = toks[m]
        local key = u.key
        if m == i or key == "sa" or key == "se" or key == "ses" or m == aux then
            if m ~= i then setKey(pair, u, "") end
        elseif key == "vobec" or key == "vubec" then atAll = true; setKey(pair, u, "")
        elseif MID_ADV[key] and MID_ADV[key] ~= "" and (m < i or m == i + 1 or m == i + 2) then
            local w = MID_ADV[key]
            if key == "uz" and neg then w = "anymore"; atAll = "anymore"
            else mids = mids .. " " .. w end
            if key == "nikdy" then neg = false end
            setKey(pair, u, "")
        elseif AFTER_ADV[key] then tinsert(back, u); setKey(pair, u, AFTER_ADV[key])
        elseif m < i then
            if key == "coho" or key == "ceho" then ask = "what"; setKey(pair, u, "")
            elseif key == "koho" then ask = "who"; setKey(pair, u, "") end
            if ask then
                -- "neviem čoho sa bojíš": what stood before it stays before it
                for x = 1, tgetn(objs) do tinsert(front, objs[x]) end
                objs = {}
            elseif key == "ja" or key == "ty" or key == "my" or key == "vy" or key == "on" or key == "ona" or key == "oni" then
                if key == "ona" then who = "she" end
                setKey(pair, u, "")
            elseif key == "toho" and m + 1 < i and toks[m + 1].key ~= "sa" and toks[m + 1].key ~= "se" then
                setKey(pair, u, "that"); tinsert(objs, u)
            elseif FEAR_OBJ[key] then pron = FEAR_OBJ[key]; setKey(pair, u, "")
            elseif key == "vsetci" or key == "vsichni" then who = "he"; named = true; tinsert(front, u)
            elseif key == "nikto" or key == "nikdo" then neg = false; named = true; setKey(pair, u, "nobody"); tinsert(front, u)
            elseif strfind(" preco proc ako jak kedy kdy tak no hej btw potom vtedy tehdy preto proto tam tu tady vcera dnes ", " " .. key .. " ", 1, true) then
                tinsert(front, u)
            -- "ja sa pavúkov nebojím": the subject is known, so this is the object
            elseif aux or (not past and who ~= "he" and who ~= "they") then tinsert(objs, u)
            else named = true; tinsert(front, u) end
        else tinsert(back, u) end
    end
    if aux or FEAR_NOW[k] and who ~= "he" and who ~= "they" then named = false end
    local be = past and ((who == "I" or who == "he" or who == "she" or who == "it") and "was" or "were") or BE_NOW[who] or "are"
    local no = neg and " not" or ""
    local fear = mids .. " afraid"
    local out
    local q = strfind(pair.lineText or "", "?", 1, true)
    local first = toks[a] == toks[1]
    local wh = front[1] and not front[2] and strfind(" preco proc kedy kdy ", " " .. front[1].key .. " ", 1, true)
    if ask then
        out = ask .. " " .. ((not front[1] or not VK(pair, front[1]) and not strfind(tostring(tokEnglish(pair, front[1])), "know")) and be .. " " .. who or who .. " " .. be) .. no .. fear .. " of"
    elseif not named and first and (wh or not front[1]) and (q or (not past and who == "you")) then
        if neg then out = be .. "n't " .. who .. fear
            if be == "am" then out = "am " .. who .. " not" .. fear end
        else out = be .. " " .. who .. fear end
    elseif named then
        out = be .. (neg and "n't" or "") .. fear
    elseif neg and be == "am" then out = "I'm not" .. fear
    elseif neg then out = who .. " " .. be .. "n't" .. fear
    elseif be == "am" then out = "I'm" .. fear
    else out = who .. " " .. be .. fear end
    if type(atAll) == "string" then out = out .. " " .. atAll elseif atAll then out = out .. (neg and " at all" or "") end
    if pron then out = out .. " of " .. pron end
    for m = tgetn(objs), 1, -1 do tinsert(back, 1, objs[m]) end
    -- "bála se tam jít" = afraid to go there
    if back[1] and back[2] and strfind(" tam tu tady ", " " .. back[1].key .. " ", 1, true) and anyInf(pair, back[2]) then
        back[1], back[2] = back[2], back[1]
    end
    -- "bojím sa ho zabiť" = afraid to kill him
    if back[1] and back[2] and FEAR_OBJ[back[1].key] and anyInf(pair, back[2]) then
        setKey(pair, back[1], FEAR_OBJ[back[1].key])
        back[1], back[2] = back[2], back[1]
    end
    -- what it is afraid of
    local nx = back[1]
    if nx and not pron and not ask then
        if FEAR_OBJ[nx.key] and not (tgetn(back) > 1 and nx.key == "jej") then setKey(pair, nx, "of " .. FEAR_OBJ[nx.key])
        elseif nx.key == "o" then setKey(pair, nx, "for")
        elseif not anyInf(pair, nx) and (not isPlaceholder(nx.key) or objs[1]) and not VK(pair, nx)
           and not strfind(" tam tu tady v vo na pri ked kdyz so s z zo pred po do dnes vcera zajtra zitra ist jit no lol a i aj cely celu cele tak ", " " .. nx.key .. " ", 1, true) then
            local w = { key = "of", orig = "of", cl = nx.cl }
            local A, B = pair.lemmas.sk.animAcc, pair.lemmas.cs.animAcc
            setKey(pair, w, (A and A[nx.key] or B and B[nx.key]) and "of the" or "of")
            tinsert(back, 1, w)
        end
    end
    setKey(pair, toks[i], out)
    local list, vt = {}, toks[i]
    for m = 1, tgetn(front) do tinsert(list, front[m]) end
    tinsert(list, vt)
    for m = 1, tgetn(back) do tinsert(list, back[m]) end
    CT.relay(toks, a, b, list)
end
-- tokens a..b become the list; what is left over goes
function CT.relay(toks, a, b, list)
    for m = b, a, -1 do tremove(toks, m) end
    for m = 1, tgetn(list) do tinsert(toks, a + m - 1, list[m]) end
end
function CT.goingOn(pair, toks, i, a, b, k, neg, afterPast)
    local L = pair.lemmas
    local front, mid, back, subj, to, uz, long, often = {}, "", {}, nil, nil, false, nil, false
    for m = a, b do
        local u = toks[m]
        local key = u.key
        if m == i then -- the verb itself
        elseif key == "sa" or key == "se" or isPlaceholder(key) and tokEnglish(pair, u) == "" then setKey(pair, u, "")
        elseif GO_SUBJ[key] and not subj then subj = GO_SUBJ[key]
            -- "niečo zvláštne": what kind of thing, not how
            local v = toks[m + 1]
            local kind = m < b and m + 1 ~= i and not isPlaceholder(v.key) and not VK(pair, v) and (subj == "something" or subj == "nothing") and strfind(v.key, "[eo]$") and (nounAdj(L.sk, v.key) or nounAdj(L.cs, v.key))
            if kind then subj = subj .. " " .. (kind == "special" and "strange" or kind); setKey(pair, v, "") end
        elseif key == "to" and subj == "what" then setKey(pair, u, "")
        elseif key == "dlho" or key == "dlouho" then long = " for a long time"; setKey(pair, u, "")
        elseif GO_DAT[key] and m < i + 3 then to = GO_DAT[key]; setKey(pair, u, "")
        elseif strfind(" casto obcas niekedy nekdy vzdy vzdycky kazdy bezne ", " " .. key .. " ", 1, true) and k ~= "dialo" and k ~= "delo" then
            often = true; tinsert(back, u)
        elseif AFTER_ADV[key] then
            if key ~= "prave" then tinsert(back, u); setKey(pair, u, AFTER_ADV[key]) else setKey(pair, u, "") end
        elseif key == "uz" then uz = true; setKey(pair, u, "")
        elseif MID_ADV[key] and MID_ADV[key] ~= "" then mid = mid .. " " .. MID_ADV[key]; setKey(pair, u, "")
        elseif key == "tu" or key == "tam" or key == "tady" or key == "vcera" or key == "dnes" then tinsert(back, u)
        elseif m < i then tinsert(front, u)
        else tinsert(back, u) end
    end
    local be = GO_ON[k]
    if afterPast then
        if be == "is" then be = "was" elseif be == "are" then be = "were" end
    end
    if subj == "nothing" then neg = false end
    if strfind(subj or "", "^nothing ") then neg = false end
    if neg and subj == "something" then subj = "nothing"; neg = false end
    if uz then
        if long then uz = nil
        elseif neg or strfind(subj or "", "^nothing") then long = " anymore"
        else mid = " already" .. mid end
    end
    if long == " for a long time" and strfind(be, "^[ai]") then be = be == "is" and "has been" or "have been" end
    local on = subj and subj ~= "that" and not to and "going on" or "happening"
    local list = {}
    local q = strfind(pair.lineText or "", "?", 1, true) and toks[a] == toks[1]
    local not_ = neg and "n't" or ""
    local out
    if subj then
        if often and (be == "is" or be == "was") and subj == "that" then
            out = subj .. (neg and " doesn't happen" or be == "is" and " happens" or " happened")
        elseif subj == "what" and be == "is" and not neg then out = "what's" .. mid .. " " .. on
        elseif q and subj ~= "what" and (not front[1] or not front[2] and strfind(" preco proc kedy kdy ", " " .. front[1].key .. " ", 1, true)) then out = be .. not_ .. " " .. subj .. mid .. " " .. on
        else out = subj .. " " .. be .. not_ .. mid .. " " .. on end
    else out = be .. not_ .. mid .. " " .. on end
    if to then out = out .. " to " .. to end
    if long then out = out .. long end
    for m = 1, tgetn(front) do tinsert(list, front[m]) end
    -- "deju sa cudne veci" = strange things are happening
    if not subj and not front[1] then
        while back[1] and not CLAUSE_W[back[1].key] and (L.sk.n[back[1].key] or L.cs.n[back[1].key] or nounOf(L.sk, back[1].key) or nounOf(L.cs, back[1].key)
           or adjOnly(L.sk, back[1].key) or adjOnly(L.cs, back[1].key) or QUANT[back[1].key] or tokEnglish(pair, back[1]) == nil) do
            tinsert(list, tremove(back, 1))
        end
    end
    for m = 1, tgetn(list) do if list[m].key == "veci" then setKey(pair, list[m], "things") end end
    setKey(pair, toks[i], out)
    tinsert(list, toks[i])
    for m = 1, tgetn(back) do tinsert(list, back[m]) end
    CT.relay(toks, a, b, list)
end

-- 0.8.33: "až mi mailbox vypíše 404 z 900" = until the mailbox shows me 404
-- of 900. A small pronoun that stands before a named subject goes after the
-- verb; after až / kým / keď a future verb is present in English; a number,
-- z and a number is "of"; cca is "around".
do
local OBJ_CL = { mi = "me", ma = "me", mne = "me", me = "me", ti = "you", ta = "you", te = "you", mu = "him", ho = "him", nam = "us", nas = "us", vam = "you", vas = "you", im = "them" }
local WHEN = { az = "until", kym = "until", pokym = "until", dokud = "until", dokym = "until", ked = "when", kdyz = "when", kdy = "when" }
local THE_SUBJ = keySet("mailbox mail boss healer tank server vendor npc mob addon raid leader guild bank trader priest mage warrior rogue hunter druid shaman paladin warlock")
local COMES_FIRST = keySet("come die drop return arrive respawn spawn end start finish leave fall happen appear reset open log go stop begin")
local NOT_SUBJ = keySet("sa se si to tu tam tady uz este jeste stale len jen aj i tiez taky v vo na do z zo od k ku o po pri pred s so za pre pro bez som sem sme ste jsem jsme jste ja ty my vy bude budem budes")
local function theNoun(pair, u)
    if isPlaceholder(u.key) then return nil end
    local L = pair.lemmas
    local e = anyEnglish(pair, u)
    if type(e) ~= "string" and THE_SUBJ[u.key] then e = u.key end
    if type(e) == "string" and not strfind(e, " ") and (THE_SUBJ[e] or ((L.sk.n[u.key] or L.cs.n[u.key]) and not L.sk.anim[u.key] and not L.cs.anim[u.key]
        and not strfind(" mom mum mother dad father brother sister wife girlfriend gold mana food water ", " " .. e .. " ", 1, true)))
        and not strfind(u.orig or "", "^%u") then return "the " .. e end
end
local function nounLike(pair, u)
    if not u or NOT_SUBJ[u.key] or OBJ_CL[u.key] or CLAUSE_W[u.key] or QUANT[u.key] or isNumber(u.key) then return false end
    if isPlaceholder(u.key) then return true end
    if strfind(" nikto nikdo niekto nekdo nieco neco on ona kazdy vsetci vsichni ", " " .. u.key .. " ", 1, true) then return true end
    local L = pair.lemmas
    if L.sk.n[u.key] or L.cs.n[u.key] or THE_SUBJ[u.key] then return true end
    local e = tokEnglish(pair, u)
    if type(e) == "string" and THE_SUBJ[e] then return true end
    return e == nil and not VK(pair, u) and not INF(pair, u) and (nounOf(L.sk, u.key) or nounOf(L.cs, u.key)) and true or false
end
function CT.markObjFirst(pair, toks)
    for i = 1, tgetn(toks) - 2 do
        local t = toks[i]
        local p = toks[i - 1]
        -- "keď mi zomrie tank": the subject comes last
        local w1, w2 = toks[i + 1], toks[i + 2]
        if OBJ_CL[t.key] and p and WHEN[p.key] and w2.cl == t.cl and nounLike(pair, w2) and VK(pair, w1) == 3 then
            local _, _, base = strfind(tostring(anyEnglish(pair, w1)), "^will (%a+)$")
            if base and COMES_FIRST[base] then toks[i + 1], toks[i + 2] = w2, w1 end
        end
        local a, b, v = toks[i + 1], nil, nil
        if OBJ_CL[t.key] and not t.pre and not (t.key == "ma" and strfind(t.orig or "", "\195")) and (not p or CLAUSE_W[p.key] and p.key ~= "aby" or WHEN[p.key] or p.cl ~= t.cl)
           and not pair.phrases[t.key .. " " .. a.key] and not VK(pair, a) then
            local j = i + 1
            if (adjOnly(pair.lemmas.sk, a.key) or adjOnly(pair.lemmas.cs, a.key) or strfind(" moj moja tvoj tvoja ten ta nas vas jeho muj tvuj ", " " .. a.key .. " ", 1, true)) and nounLike(pair, toks[i + 2]) then j = i + 2 end
            v = toks[j + 1]
            local k = v and VK(pair, v)
            local e = v and anyEnglish(pair, v)
            if (nounLike(pair, toks[j]) or (strfind(toks[j].orig or "", "^%u") and tokEnglish(pair, toks[j]) == nil)) and v and v.cl == t.cl and type(e) == "string" and (k == 3 or k == "past" or (not k and strfind(e, "^%a+s$") and not nounLike(pair, v)))
               and not (toks[j + 2] and strfind(" som si sme ste jsem jsi jsme jste ", " " .. toks[j + 2].key .. " ", 1, true)) then
                if j == i + 1 then local e2 = theNoun(pair, toks[j])
                    local en = anyEnglish(pair, toks[j])
                    if type(en) == "string" and strfind(" friend mate brother sister dog wife girlfriend boyfriend buddy cat ", " " .. en .. " ", 1, true) then
                        e2 = ((OBJ_CL[t.key] == "me" and "my ") or (OBJ_CL[t.key] == "you" and "your ") or "the ") .. en
                    end
                    if e2 then setKey(pair, toks[j], e2) end end
                local who = OBJ_CL[t.key]
                setKey(pair, t, who)
                -- "až mi boss dá" = gives, not is giving
                if p and WHEN[p.key] and k == 3 and strfind(e, "^%a+s$") then setKey(pair, v, e) end
                if (e == "shows" or e == "will show" or e == "showed") and toks[j + 2] and toks[j + 2].key == "chybu" then setKey(pair, toks[j + 2], "an error") end
                -- "keď ti zomrie healer" = your healer dies, "príde mi pošta" = comes to me
                if strfind(e, "^will die") or e == "dies" or e == "died" or strfind(e, "^will crash") or e == "crashed" or strfind(e, "^will fall") or e == "fell" then
                    local en = anyEnglish(pair, toks[j]) or toks[j].key
                    if j == i + 1 and not isPlaceholder(toks[j].key) and not strfind(toks[j].orig or "", "^%u") then
                        setKey(pair, toks[j], ({ me = "my ", you = "your ", him = "his ", us = "our ", them = "their " })[who] .. strgsub(strgsub(en, "^the ", ""), "^my ", ""))
                        setKey(pair, t, "")
                    end
                elseif strfind(e, "^will come") or e == "comes" or e == "came" or strfind(e, "^will arrive") or e == "arrived" then setKey(pair, t, "to " .. who) end
                if e == "said" then setKey(pair, v, "told") end
                tremove(toks, i); tinsert(toks, j + 1, t)
            end
        end
    end
end
-- "will write" -> "writes", "I'll come" -> "I come", "won't come" ->
-- "doesn't come"; pos: drop the "not" (kým nepríde = until he comes)
local function nowOf(e, pos)
    local _, _, s, r = strfind(e, "^(%a+)'ll (.+)$")
    if not s then _, _, s, r = strfind(e, "^(%a+) will (.+)$") end
    if s and strfind(" i you we they ", " " .. strlower(s) .. " ", 1, true) then
        local w, rest = splitFirst(r)
        if w == "be" then return s .. (strlower(s) == "i" and " am" or " are") .. rest end
        return s .. " " .. r
    end
    -- "will you come" (prídeš alone is read as a question)
    _, _, s, r = strfind(e, "^will (%a+) (.+)$")
    if s and strfind(" i you we they ", " " .. s .. " ", 1, true) then return s .. " " .. r end
    _, _, r = strfind(e, "^will (.+)$")
    if r then return en3(r), true, r end
    _, _, s, r = strfind(e, "^(%a+) won't (.+)$")
    if s then return s .. (pos and " " or " don't ") .. r end
    _, _, r = strfind(e, "^won't (.+)$")
    if r then
        if r == "be" and not pos then return "isn't", true, r end
        return pos and en3(r) or "doesn't " .. r, true, r end
end
function CT.markWhen(pair, toks)
    local i = 1
    while i < tgetn(toks) do
        local o = toks[i]
        local w = WHEN[o.key]
        if w and not (o.key == "kdy" and i == 1) then
            local b = i
            -- "počkaj kým dá buff" = wait until
            if w == "until" and o.key ~= "az" and toks[i - 1] and strfind(tostring(anyEnglish(pair, toks[i - 1])), "wait") then setKey(pair, o, w) end
            while toks[b + 1] and toks[b + 1].cl == o.cl and not CLAUSE_W[toks[b + 1].key] do b = b + 1 end
            local vi, e
            for m = i + 1, b do
                if pair.phrases[toks[m].key] == nil and CT.Analyze then CT.Analyze(pair, toks[m].key) end
                local x = tokEnglish(pair, toks[m])
                if type(x) == "string" and (strfind(x, "^will ") or strfind(x, "'ll ") or strfind(x, "^%a+ will ") or strfind(x, "won't ")) then vi, e = m, x; break end
                if VK(pair, toks[m]) then break end
            end
            -- "keď dropne meč" = when the sword drops
            local d, s = toks[i + 1], toks[i + 2]
            if not vi and s and s.cl == o.cl and nounLike(pair, s) then
                local x = tokEnglish(pair, d)
                if type(x) == "string" and strfind(x, "s$") and COMES_FIRST[strsub(x, 1, -2)] then
                    setKey(pair, s, theNoun(pair, s) or anyEnglish(pair, s) or s.key); setKey(pair, d, x)
                    toks[i + 1], toks[i + 2] = s, d
                end
            end
            local neg = vi and strsub(toks[vi].key, 1, 2) == "ne"
            local after = toks[vi and vi + 1 or 0]
            local future = false
            if vi and strfind(e, "be$") then
                for m = i + 1, b do if anyInf(pair, toks[m]) then future = true end end
            end
            -- "až budeš mať čas" = until you have time, "dojdem domov" = I get home
            local nx = vi and toks[vi + 1]
            if future and w == "until" and nx and anyInf(pair, nx) and not neg then
                local now, third = nowOf(e)
                local inf = anyEnglish(pair, nx)
                if third and type(inf) == "string" and (nounLike(pair, toks[vi - 1]) or vi == i + 1) then
                    setKey(pair, toks[vi], vi == i + 1 and "he" or ""); setKey(pair, nx, en3((strgsub(inf, "^to ", ""))))
                elseif now and not third then
                    local _, _, s = strfind(now, "^(%a+)")
                    setKey(pair, toks[vi], s .. " " .. strgsub(tostring(inf), "^to ", "")); setKey(pair, nx, "")
                end
            elseif nx and nx.cl == o.cl and vi == i + 1 then
                local ph = pair.phrases[toks[vi].key .. " " .. nx.key]
                local now, third = nowOf(type(ph) == "string" and ph or "")
                if now and not third then setKey(pair, toks[vi], now); setKey(pair, nx, ""); vi = nil end
            end
            if vi and not future and not (after and after.cl == o.cl and pair.phrases[toks[vi].key .. " " .. after.key])
               and not pair.phrases[toks[vi - 1].key .. " " .. toks[vi].key] then
                local now, third, base = nowOf(e, neg and w == "until" and o.key ~= "az")
                if now then
                    -- "až mi napíše": the pronoun goes behind the verb
                    if OBJ_CL[toks[vi - 1].key] and vi - 1 > i then
                        local q = tremove(toks, vi - 1)
                        setKey(pair, q, OBJ_CL[q.key])
                        tinsert(toks, vi, q); vi = vi - 1
                    end
                    if w == "until" and o.key == "az" then
                        if i == 1 and strfind(pair.lineText or "", "^%s*a") and (strfind(pair.lineText or "", "%S%s*,") or strfind(pair.lineText or "", " tak ", 1, true)) then w = "when" end
                    end
                    if w ~= WHEN[o.key] or o.key ~= "az" and w == "until" then setKey(pair, o, w) end
                    if third then
                        local sub, late
                        for m = i + 1, b do
                            if m ~= vi and (nounLike(pair, toks[m]) or strfind(toks[m].orig or "", "^%u") and tokEnglish(pair, toks[m]) == nil) or strfind(toks[m].key, "^\3w:the ") or strfind(toks[m].key, "^\3w:my ") or strfind(toks[m].key, "^\3w:your ") or strfind(toks[m].key, "^\3w:our ") or strfind(" to ten kto kdo ktory ktery ", " " .. toks[m].key .. " ", 1, true) then
                                if m < vi then sub = m elseif not late then late = m end
                            end
                        end
                        local _, _, first = strfind(base, "^(%a+)")
                        if not sub and late == vi + 1 then
                            if base == "be" and not neg then now = "there's"; sub = late
                            elseif COMES_FIRST[first] then
                                local s = toks[late]
                                local t2 = theNoun(pair, s)
                                if t2 then setKey(pair, s, t2) end
                                tremove(toks, late); tinsert(toks, vi, s)
                                vi = vi + 1; sub = vi - 1
                            end
                        elseif sub == vi - 1 then
                            local t2 = theNoun(pair, toks[sub])
                            if t2 then setKey(pair, toks[sub], t2) end
                        end
                        if not sub then now = ((base == "be" or base == "rain" or base == "snow") and "it " or "he ") .. now end
                    end
                    setKey(pair, toks[vi], now)
                end
            end
        end
        i = i + 1
    end
end
-- "došli mi potky" = I ran out of potions (but "došli mi maily" = arrived)
local RUN_OUT = keySet("potky potiony sipy sipky naboje mana peniaze penize prachy goldy jedlo voda bandaze reagencie")
function CT.markAmount(pair, toks)
    local n = tgetn(toks)
    for i = 1, n - 2 do
        if strfind(" dosli dosly dosla dosiel dosel doslo ", " " .. toks[i].key .. " ", 1, true) and OBJ_CL[toks[i + 1].key] == "me" and RUN_OUT[toks[i + 2].key] then
            if toks[i - 1] and strfind(toks[i - 1].key, "^\3w:%a+$") then setKey(pair, toks[i - 1], "") end
            setKey(pair, toks[i], "I ran out of"); setKey(pair, toks[i + 1], "")
        end
    end
    -- "404 z 900 potiek", "3 zo 4"
    for i = 2, n - 1 do
        if (toks[i].key == "z" or toks[i].key == "zo" or toks[i].key == "ze") and isNumber(toks[i - 1].key) and isNumber(toks[i + 1].key) then setKey(pair, toks[i], "of") end
    end
    -- "z 5 na 10" = from 5 to 10
    for i = 1, n - 3 do
        if toks[i].key == "z" and isNumber(toks[i + 1].key) and toks[i + 2].key == "na" and isNumber(toks[i + 3].key) then setKey(pair, toks[i + 2], "to") end
    end
    if n > 3 and (toks[1].key == "z" or toks[1].key == "zo") and isNumber(toks[2].key) and VK(pair, toks[3]) and isNumber(toks[4].key) then setKey(pair, toks[1], "of") end
    for i = n, 1, -1 do
        if toks[i].key == "cca" or toks[i].key == "circa" then
            local c = toks[i]
            setKey(pair, c, "around")
            -- "cca o 8" = around 8
            if toks[i + 1] and toks[i + 1].key == "o" then setKey(pair, toks[i + 1], "") end
            -- "20 minut cca": before the number
            if not (toks[i + 1] and (isNumber(toks[i + 1].key) or toks[i + 1].key == "\3w:")) then
                local first
                for m = i - 1, (i > 6 and i - 6 or 1), -1 do
                    if toks[m].cl ~= c.cl or VK(pair, toks[m]) then break end
                    if isNumber(toks[m].key) then first = m end
                end
                if first then tremove(toks, i); tinsert(toks, first, c) end
            end
        end
    end
end
end

-- 0.8.29: words English puts elsewhere.
local ON_PRON = keySet("to toho teba tebe mna mne me neho nej nu ni nas vas nich ne")
function CT.markOrder(pair, toks)
    -- 0.8.31: "že čo je s ...?" repeats a question: the "že" is not "that"
    if toks[1] and toks[2] and toks[1].key == "ze" and not toks[1].pre
       and strfind(" co kto kde kedy preco ako kolko kam ", " " .. toks[2].key .. " ", 1, true)
       and strfind(pair.lineText or "", "^%s*%S+%s+%S+") and strfind(pair.lineText or "", "?", 1, true) then
        setKey(pair, toks[1], "")
    end
    local L = pair.lemmas
    local n = tgetn(toks)
    local function noun(u) return u and not VK(pair, u) and (L.sk.n[u.key] or L.cs.n[u.key]) end
    -- "má postava umřela", "má téměř každá věta začíná": Czech "má" = my
    -- when the clause has its verb elsewhere
    for i = 1, n - 1 do
        if toks[i].key == "ma" and (pair.czLine or strsub(toks[i].orig or "", -2) == "\195\161") and (i == 1 or CLAUSE_W[toks[i - 1].key]) then
            local j = i + 1
            if strfind(" temer skoro ", " " .. toks[j].key .. " ", 1, true) and toks[j + 1] then j = j + 1 end
            local every = (toks[j].key == "kazda") and toks[j]
            if every and toks[j + 1] then j = j + 1 end
            local u = toks[j]
            if noun(u) and strfind(u.key, "a$") and (every or j == i + 1) then
                local verb, past_clause = false, false
                for m = j + 1, n do
                    local k = VK(pair, toks[m])
                    if CLAUSE_W[toks[m].key] then past_clause = true end
                    if (k == 3 and (every or not past_clause)) or (k == "past" and not past_clause) or (toks[m].key == "je" and not past_clause) then verb = true end
                end
                if verb then
                    local e = anyEnglish(pair, u)
                    if type(e) == "string" then
                        if every then
                            setKey(pair, toks[i], ""); setKey(pair, every, "every"); setKey(pair, u, e .. " of mine")
                        else
                            if e == "woman" then e = "wife" end
                            setKey(pair, toks[i], "my"); setKey(pair, u, e) end
                    end
                end
            end
        end
    end
    -- "má dobrý meč" = has a good sword: "ma" (me) never starts a clause; it
    -- stands before a verb ("ma zabil")
    for i = 1, n - 1 do
        local nx = toks[i + 1]
        -- "Marek má dobrý meč": no other verb in the clause
        local bare = true
        for m = i - 1, 1, -1 do
            if CLAUSE_W[toks[m].key] then break end
            if VK(pair, toks[m]) or toks[m].key == "je" or toks[m].key == "som" or toks[m].key == "si" or toks[m].key == "na" then bare = false end
        end
        if i > 1 and pair.phrases[toks[i - 1].key .. " ma"] then bare = false end
        if toks[i].key == "ma" and not toks[i].nov and bare and not VK(pair, nx) and not anyInf(pair, nx)
           and not pair.phrases["ma " .. nx.key] and not (toks[i + 2] and pair.phrases[wordsKey(toks, i, i + 2)])
           and (noun(nx) or nounOf(L.sk, nx.key) or nounOf(L.cs, nx.key) or adjOnly(L.sk, nx.key) or adjOnly(L.cs, nx.key)
                or isNumber(nx.key) or QUANT[nx.key] or (pair.numberWords and pair.numberWords[nx.key])) then
            -- the verb comes later: "ma hra bavi" = the game amuses me
            local later = false
            for m = i + 2, n do
                if CLAUSE_W[toks[m].key] then break end
                if VK(pair, toks[m]) then later = true end
            end
            if not later then setKey(pair, toks[i], "has") end
        end
    end
    -- Slovak "pečú" = they bake; without the accent it is Czech "I bake"
    for i = 1, n do
        if toks[i].key == "pecu" and strsub(toks[i].orig or "", -2) == "\195\186" then setKey(pair, toks[i], i == 1 and "they're baking" or "bake") end
    end
    -- "něco napsat" = write something
    for i = 1, n - 1 do
        local k = toks[i].key
        if (k == "nieco" or k == "neco" or k == "nic") and anyInf(pair, toks[i + 1])
           and not pair.phrases[k .. " " .. toks[i + 1].key]
           and not (toks[i - 1] and toks[i - 1].key == "na") then
            toks[i], toks[i + 1] = toks[i + 1], toks[i]
        end
    end
    -- "začíná Já" = starts with "I": a word talked about
    for i = 1, n - 1 do
        if (toks[i].key == "zacina" or toks[i].key == "konci") and toks[i + 1].key == "ja" and i + 1 == n then
            setKey(pair, toks[i + 1], 'with "I"')
        end
    end
    -- "jsem na tebe hrdý", "nemám na to nervy": "na tebe" goes last
    for i = 2, n - 2 do
        local p0, q = toks[i - 1], toks[i + 2]
        if toks[i].key == "na" and ON_PRON[toks[i + 1].key] and strfind(" som nie jsem nejsem je neni si jsi sme jsme ste jste mam mas ma mame mate maju nemam nemas nema nemame nemate nemaju ", " " .. p0.key .. " ", 1, true)
           and not (toks[i - 2] and VK(pair, toks[i - 2]) == "past")
           and not VK(pair, q) and not anyInf(pair, q)
           and (noun(q) or nounOf(L.sk, q.key) or nounOf(L.cs, q.key) or adjOnly(L.sk, q.key) or adjOnly(L.cs, q.key))
           and not pair.phrases[wordsKey(toks, i - 1, i + 2)] and not pair.phrases[wordsKey(toks, i - 1, i + 1)] then
            local a, b = toks[i], toks[i + 1]
            toks[i], toks[i + 1], toks[i + 2] = q, a, b
        end
    end
end

-- 0.8.35: small words with two meanings, mostly because chat is typed
-- without accents. The words around them decide:
--   ma  = me (ma) / has (má)            ty  = you / those
--   ti  = you, to you / those (tí)      ta  = you (ťa) / that (tá, Czech ta)
--   tu  = here / that (tú)              nas, vas = us, you / our, your
--   je  = is / Czech them               ze  = that (že) / from (Czech ze)
--   pod = come (poď) / under            mala = had / small (malá)
--   malo = few, little / it should      hra = game / plays (hrá)
--   ich = them / their                  mi, vi = me / misspelt we, you
--   sem = here / Czech "I am"           se  = oneself / Czech with
--   dal = gave / on (ďalej, Czech dál)
-- Runs first in markWords. A word it cannot decide stays as it was.
-- (a function of its own: Core.lua is at Lua's limit of 200 locals)
;(function()
local BREAK = keySet("ze a ale aby ked kdyz lebo protoze pretoze nebo alebo ci jestli ak kto kdo co ktory ktora ktore ktori kteri ktery kde kam preco kedy kym az ako jak kolko")
BREAK["\2~like"], BREAK["\2~as"], BREAK["\2~as if"], BREAK["\2~just like"] = true, true, true, true   -- CT.likeWords
local WHW = keySet("kto kdo co kde kam preco kedy ako jak kolko")
local PREP = keySet("na pre o za u bez od do k ku s so z zo v vo pri po nad pred cez pro ve")
local COP = keySet("je su som si sme ste bol bola bolo boli nie bude budu nebol nebola")
local CLIT = keySet("mi ti ta mu ho ju jej ich nas vas nam vam im to sa se si te me mne")
local ADVS = keySet("vzdy stale uz este dnes vcera zajtra teraz potom prave zase zas znova nikdy furt porad iba len aj asi mozno vobec tam tu tiez hned rychlo niekto nikto niekde nieco nic vsetci kazdy nekdo nikdo nieje snad vraj urcite")
local CLASSY = keySet("tank tanka healer heal boss mob priest mag mage paladin pala warrior rogue hunter druid saman shaman warlock lock leader rl gm hrac clovek kamarat kamos brat server raid vendor trader noob")
local CASUAL = keySet("dnes vcera zajtra teraz este uz tam tu stale len iba")
local INTRANS = keySet("die died come came go went sleep sleeps slept leave left arrive arrived fall fell be was is are has have had want wants need needs can must know knows run runs ran play plays played stand stands crash crashed disconnect disconnected start starts started begin begins began end ends ended meet meets raid raids recruit recruiting quit return returned respawn respawns afk lag lagging sleeping going coming playing say says said")
local FEM = keySet("noc vec moc pomoc cast zbran zbroj smrt lod krv sol kost postel mys skusenost moznost miestnost chut lubost")
local OBJ_VERB = keySet("see take took kill killed buy bought sell sold want need find found give gave have know understand hear heard send sent use used leave left put invite invited get got pull pulled bring brought like loot looted")

local function bounds(toks, i)
    local a, b, n = i, i, tgetn(toks)
    while a > 1 and not BREAK[toks[a - 1].key] and toks[a - 1].key ~= "\3w:who" do a = a - 1 end
    while b < n and not BREAK[toks[b + 1].key] do b = b + 1 end
    return a, b
end
-- a known phrase of several words holds this word
local function covered(pair, toks, i)
    local n = tgetn(toks)
    for a = (i > 3 and i - 3 or 1), i do
        for b = (i > a and i or a + 1), (a + 3 < n and a + 3 or n) do
            if pair.phrases[wordsKey(toks, a, b)] then return true end
        end
    end
    return false
end
local function lemmaN(pair, k)
    local L = pair.lemmas
    return L.sk.n[k] or L.cs.n[k]
end
local function caseN(pair, k)
    local L = pair.lemmas
    return nounOf(L.sk, k) or nounOf(L.cs, k)
end
local function isAdj(pair, k)
    local L = pair.lemmas
    return adjOnly(L.sk, k) or adjOnly(L.cs, k)
end
local function isNoun(pair, u)
    if not u or CLIT[u.key] or ADVS[u.key] or PREP[u.key] or COP[u.key] or BREAK[u.key] then return false end
    if isPlaceholder(u.key) or CLASSY[u.key] or lemmaN(pair, u.key) then return true end
    if pair.lemmas.sk.animPl[u.key] or pair.lemmas.cs.animPl[u.key] then return true end
    if VK(pair, u) or INF(pair, u) or isAdj(pair, u.key) then return false end
    if caseN(pair, u.key) then return true end
    local e = tokEnglish(pair, u)
    return type(e) == "string" and GAME_NOUNS[strgsub(strgsub(e, "^an? ", ""), "s$", "")] and true or false
end
-- the English plural of a plural noun (moby, questy, mece), else nil
local function pluralN(pair, u)
    if not u or CLIT[u.key] or ADVS[u.key] or PREP[u.key] or COP[u.key] or BREAK[u.key] then return nil end
    if not strfind(u.key, "[yiea]$") then return nil end
    local k = u.key
    if CLASSY[k] then return nil end
    local e = anyEnglish(pair, u)
    local ani = pair.lemmas.sk.animPl[k] or pair.lemmas.cs.animPl[k]
    if type(e) == "string" and not strfind(e, " ") then
        if ani and strfind(e, "[^s]s$") then return e end
        if e == "money" and strfind(k, "y$") then return e end
        if e == "people" or e == "men" or e == "women" or e == "children" then return e end
        if strfind(e, "[^s]s$") and not (lemmaN(pair, k) and lemmaN(pair, k) ~= e) and not VK(pair, u) and e ~= "yes" and not isAdj(pair, k) then return e end
    end
    if VK(pair, u) or INF(pair, u) then return nil end
    if lemmaN(pair, k) then return nil end
    local c = caseN(pair, k)
    if c and not isAdj(pair, k) then
        if strfind(c, "[^s]s$") then return c end
        if strfind(k, "[yei]$") and not strfind(k, "ie$") then return CT.enPlural(c) end
    end
    if e == nil and strfind(k, "y$") and strlen(k) > 4 and not (pair.enWords and pair.enWords[k] and k ~= "daily") then return k == "daily" and "dailies" or k end
    return nil
end
-- "nove questy", "dva moby", "moby": where the noun is, and its English
local function pluralAhead(pair, toks, i)
    local j = i
    if toks[j] and (isNumber(toks[j].key) or (pair.numberWords and pair.numberWords[toks[j].key])) then j = j + 1 end
    local e = pluralN(pair, toks[j])
    if e then return j, e end
    if toks[j] and isAdj(pair, toks[j].key) and strfind(toks[j].key, "[yei]$") then
        e = pluralN(pair, toks[j + 1])
        if e then return j + 1, e end
    end
end
-- the English of a token without "to " / "they "
local function bare(pair, u, cut)
    local e = anyEnglish(pair, u)
    if type(e) == "string" then setKey(pair, u, (strgsub(e, cut, ""))) end
end
local function those(pair, toks, i, j, e)
    setKey(pair, toks[i], e == "money" and "that" or "those")
    local cur = tokEnglish(pair, toks[j])
    if cur ~= e then setKey(pair, toks[j], e) end
end
-- a feminine noun after this place: ending "a" (nominative) or "u" (object)
local function femAhead(pair, toks, i, e)
    for j = i, i + 1 do
        local u = toks[j]
        if not u or CLIT[u.key] or COP[u.key] or PREP[u.key] or BREAK[u.key] or ADVS[u.key] then return nil end
        local k = u.key
        if FEM[k] then return j end
        if strfind(k, e .. "$") and strlen(k) > 2 and VK(pair, u) ~= "past" then
            local b = strsub(k, 1, -2)
            if lemmaN(pair, b .. "a") or lemmaN(pair, b .. "e") then return j end
            if not VK(pair, u) and not isAdj(pair, k) and isNoun(pair, u) and not lemmaN(pair, k) and not lemmaN(pair, b) then return j end
        end
        if not isAdj(pair, k) then return nil end
    end
end

local function finite(pair, u)
    if COP[u.key] or CLIT[u.key] or u.key == "malo" then return nil end
    -- "brat", "hra": a noun first
    local k = VK(pair, u)
    if k == "inf" or k == "aux" and INF(pair, u) then return nil end
    if k and (lemmaN(pair, u.key) or CLASSY[u.key]) and k ~= "past" then return nil end
    return k
end

-- me or has; nil = leave it
local function readMa(pair, toks, i)
    local t = toks[i]
    local o = t.orig or ""
    local a, b = bounds(toks, i)
    local p, nx = toks[i - 1], toks[i + 1]
    -- typed with its accent: never "me"
    if strfind(o, "\195[\161\129]$") then
        for m = i + 1, b do
            if finite(pair, toks[m]) then return "has" end
            if anyInf(pair, toks[m]) and not isNoun(pair, toks[m]) then return "should" end
        end
        return "has"
    end
    if p and PREP[p.key] then return "me" end
    if nx and nx.key == "ma" then return "has" end
    if nx and strfind(" rad rada radi rady ", " " .. nx.key .. " ", 1, true) then
        if p and strfind(" nema maju nemaju mal mala mali nemal nemala nemali mas nemas ma mate ", " " .. p.key .. " ", 1, true) then return "me" end
        return "has"
    end
    -- "ty ma healuj", "ja ma ..."; "mama ma vola"
    for m = a, i - 1 do
        if strfind(" ja ty my vy som si sme ste ", " " .. toks[m].key .. " ", 1, true) then
            -- ("ja ma mount": mám typed short, no other verb)
            local verb = not (nx and isNoun(pair, nx))
            for q = a, b do if q ~= i and (VK(pair, toks[q]) or toks[q].key == "som") then verb = true end end
            if verb then return "me" end
        end
    end
    -- ("ma level 40", "ma buff": the game word, not a command)
    if nx and VK(pair, nx) == "imp" and tokEnglish(pair, nx) ~= nx.key and not GAME_NOUNS[tostring(tokEnglish(pair, nx))] then return "me" end
    if p and strfind(" pod podte podme prid pridte skus skuste ", " " .. p.key .. " ", 1, true) then return "me" end
    if nx and type(VK(pair, nx)) == "number" and nx.key ~= "hra" and not CLASSY[nx.key] then return "me" end
    if nx and VK(pair, nx) == "past" and nx.key ~= "malo" and nx.key ~= "mala" and nx.key ~= "mal" then return "me" end
    if nx and not isNoun(pair, nx) and not ADVS[nx.key] and strfind(tostring(tokEnglish(pair, nx)), "^%l+[^s]s$") and strfind(nx.key, "[iae]$") and not pluralN(pair, nx) then return "me" end
    for m = a, i - 1 do if strfind(" bude budu budem budes ", " " .. toks[m].key .. " ", 1, true) then return "me" end end
    if i > a and (finite(pair, p) or anyInf(pair, p) and not isNoun(pair, p)) then return "me" end
    local inf, later, before
    for m = a, b do
        if m ~= i then
            local k = finite(pair, toks[m])
            if k then if m < i then before = m elseif not later then later = m end end
            if not k and m > i and anyInf(pair, toks[m]) and not isNoun(pair, toks[m]) then inf = m end
            if strfind(" treba mozem moze chce ide idu nech at ", " " .. toks[m].key .. " ", 1, true) and m < i then before = m end
        end
    end
    -- "rogue je tam ma mount": the verb before is of another sentence
    if before and i - before > 3 and nx and isNoun(pair, nx) and not later and not inf then before = nil end
    if before then return "me" end
    if later then
        local obj, k = false, finite(pair, toks[later])
        for m = i + 1, later - 1 do
            local u = toks[m]
            if isNumber(u.key) or QUANT[u.key] or strfind(u.key, "u$") and isNoun(pair, u) then obj = true end
            if isNoun(pair, u) and (k == 1 or k == 2 or k == 4 or k == 5) then obj = true end
        end
        return obj and "has" or "me"
    end
    if inf then return "should" end
    -- no other verb, and the player types accents: má would have one
    if not nx and p and not isNoun(pair, p) and not ADVS[p.key] then return nil end
    return "has"
end

local function insertAfter(pair, toks, j, v)
    local nt = { key = "ctx", orig = v, weak = true, twin = "ctx" }
    setKey(pair, nt, v)
    tinsert(toks, j + 1, nt)
end
-- subject right after "má": "má každá guilda banku", "má tank manu"
local function subjAfter(pair, toks, i, b)
    local j = i + 1
    local u = toks[j]
    if not u then return nil end
    local every = strfind(" kazda kazdy nejaky nejaka tvoj tvoja vas vasa nas nasa jeho jej ten ta ", " " .. u.key .. " ", 1, true) and true or false
    if every then j = j + 1; u = toks[j] end
    if not u or j >= b then return nil end
    if CLASSY[u.key] or isPlaceholder(u.key) or strfind(" on ona niekto nekdo ", " " .. u.key .. " ", 1, true) then return j end
    if every and isNoun(pair, u) then return j end
    -- "kde ma guilda banku": subject in -a, object in -u
    if strfind(u.key, "a$") and lemmaN(pair, u.key) and strfind(toks[b].key, "u$") and isNoun(pair, toks[b]) then return j end
    return nil
end
local function doMa(pair, toks, i)
    local r = readMa(pair, toks, i)
    local t = toks[i]
    if not r then return end
    local nx = toks[i + 1]
    if r == "me" then
        t.nov = true
        local p, v = toks[i - 1], toks[i - 1]
        if v and (v.key == "si" or v.key == "som" or v.key == "ste" or v.key == "sme" or v.key == "tu" or v.key == "tam") then v = toks[i - 2] end
        -- "cakal si ma" = waited for me
        setTok(pair, t, v and strfind(v.key, "^[npo]*e?cak") and VK(pair, v) and "for me" or "me")
        -- "kto ma pozve": not "who has"
        local k = nx and VK(pair, nx)
        if p and p.key == "kto" and k and not pair.phrases["ma " .. nx.key] then toks[i], toks[i + 1] = nx, t end
        return
    end
    local a, b = bounds(toks, i)
    -- "má téměř každá věta začíná": CT.markOrder too
    if nx and strfind(" temer skoro kazda ", " " .. nx.key .. " ", 1, true) then
        for m = i + 2, tgetn(toks) do if VK(pair, toks[m]) == 3 and toks[m].key ~= "ma" then return end end
    end
    -- Czech "má postava umřela": CT.markOrder
    if nx and strfind(nx.key, "a$") and r == "has" and lemmaN(pair, nx.key) and not CLASSY[nx.key] then
        for m = i + 2, tgetn(toks) do
            if BREAK[toks[m].key] then break end
            local k = VK(pair, toks[m])
            if k == 3 or k == "past" or toks[m].key == "je" then return end
        end
    end
    -- "co ma to stat", "kolko ma stat" = how much should it cost
    if toks[b].key == "stat" and i > 1 and b - i <= 2 and strfind(" co kolko ", " " .. toks[i - 1].key .. " ", 1, true) then
        setKey(pair, toks[i - 1], "how much should it cost")
        for m = i, b do setKey(pair, toks[m], "") end
        return
    end
    if covered(pair, toks, i) then return end
    if nx and i == 1 and (nx.key == "niekto" or nx.key == "nekdo") and r == "has" then return end
    if r == "should" then
        local s = toks[b]
        local wh = toks[i - 1] and WHW[toks[i - 1].key] and toks[i - 1].key ~= "kto" and toks[i - 1].key ~= "kdo"
        setKey(pair, t, "should", 3)
        for m = i + 1, b do if anyInf(pair, toks[m]) and not isNoun(pair, toks[m]) then
            -- "ma to spravit": the pronoun goes behind
            local c = toks[m - 1]
            if m - 1 > i and CLIT[c.key] and c.key ~= "sa" and c.key ~= "se" then toks[m - 1], toks[m] = toks[m], c; m = m - 1; if c.key == "to" then setKey(pair, c, "it") end end
            bare(pair, toks[m], "^to "); break end end
        if wh and nx then
            if b > i + 1 and isNoun(pair, s) and (CLASSY[s.key] or isPlaceholder(s.key)) then tremove(toks, b); tinsert(toks, i + 1, s)
            elseif isNoun(pair, nx) and not strfind(nx.key, "^\3w:") then return
            else insertAfter(pair, toks, i, "he") end
        end
        return
    end
    local j = subjAfter(pair, toks, i, b)
    local q = strfind(pair.lineText or "", "?", 1, true)
    local p = toks[i - 1]
    if j and p and p.key == "kolko" and b == j + 1 then
        -- "kolko ma boss hp?" = how much hp does the boss have
        local o = tremove(toks, b)
        setKey(pair, t, "does"); insertAfter(pair, toks, j, "have")
        tinsert(toks, i, o)
        return
    end
    if p and p.key == "kolko" and b == i + 1 and not isNoun(pair, toks[b - 2]) then
        -- "kolko ma hp?" = how much hp does he have
        local o = tremove(toks, b)
        setKey(pair, t, "does he have"); tinsert(toks, i, o)
        return
    end
    if j and (p == nil and q or p and strfind(" kde preco kedy odkial ", " " .. p.key .. " ", 1, true)) then
        if toks[i + 1].key == "kazda" or toks[i + 1].key == "kazdy" then setKey(pair, toks[i + 1], "every") end
        for m = j + 1, b do if strfind(" vlastnu vlastny vlastni ", " " .. toks[m].key .. " ", 1, true) then setKey(pair, toks[m], "its own") end end
        setKey(pair, t, "does"); insertAfter(pair, toks, j, "have")
        return
    end
    setKey(pair, t, "has", 3)
    -- "boss ma este 20 percent" = still has
    if nx and p and toks[i + 2] and strfind(" este stale uz vzdy ", " " .. nx.key .. " ", 1, true) and not (nx.key == "este" and p.key == "kto") then
        toks[i], toks[i + 1] = nx, t
        if nx.key == "este" then setKey(pair, nx, "still") end
    end
end

local function doTy(pair, toks, i)
    if covered(pair, toks, i) and not pluralN(pair, toks[i + 1]) then return end
    local nx, n2 = toks[i + 1], toks[i + 2]
    if nx and nx.key == "dvere" then those(pair, toks, i, i + 1, "doors"); return end
    local j, e = pluralAhead(pair, toks, i + 1)
    if j then those(pair, toks, i, j, e); return end
    if nx and n2 and nx.key == "co" and VK(pair, n2) == 6 then setKey(pair, toks[i], "those"); setKey(pair, nx, "who"); bare(pair, n2, "^they ") end
end
local function doTi(pair, toks, i)
    local p = toks[i - 1]
    local acc = strfind(toks[i].orig or "", "\195\173$")
    local nx, n2 = toks[i + 1], toks[i + 2]
    if not (acc or not p or BREAK[p.key] or p.key == "su" or p.key == "boli" or p.key == "nie su" or p.key == "vsetci") then return end
    local j, e = pluralAhead(pair, toks, i + 1)
    if j then those(pair, toks, i, j, e)
    elseif nx and n2 and nx.key == "co" and VK(pair, n2) == 6 then setKey(pair, toks[i], "those"); setKey(pair, nx, "who"); bare(pair, n2, "^they ")
    elseif acc then setKey(pair, toks[i], "those") end
end
local function doTa(pair, toks, i)
    if strfind(toks[i].orig or "", "\197\165") then return end
    local p = toks[i - 1]
    -- "cakam ta v meste" = waiting for you
    if p and strfind(p.key, "^[npo]*e?cak") and VK(pair, p) and not pair.phrases[p.key .. " ta"] then setKey(pair, toks[i], "for you"); return end
    local j = femAhead(pair, toks, i + 1, "a")
    local u = j and toks[j]
    -- "ta mama vola": a noun behind it, so it is not "you" at the start
    if j and not (VK(pair, u) == 3 and not lemmaN(pair, u.key) and u.key ~= "potka") then
        if u.key == "potka" and not (toks[j + 1] or toks[i - 1]) then return end
        setKey(pair, toks[i], "that")
        if u.key == "potka" then setKey(pair, u, "potion") elseif VK(pair, u) then setKey(pair, u, anyEnglish(pair, u)) end
    elseif strfind(toks[i].orig or "", "\195\161$") or (not toks[i - 1] and toks[i + 1] and strfind(" je bola nie bude ", " " .. toks[i + 1].key .. " ", 1, true)) then setKey(pair, toks[i], "that") end
end
local function doTu(pair, toks, i)
    local j = femAhead(pair, toks, i + 1, "u")
    if j and not covered(pair, toks, i) then
        setKey(pair, toks[i], "that")
        -- "a guild" as a word of its own
        local e = tokEnglish(pair, toks[j])
        if type(e) == "string" then
            local c = strgsub(strgsub(e, "^an? ", ""), "^the ", "")
            if c ~= e then setKey(pair, toks[j], c) end
        end
    end
end
local function doNas(pair, toks, i)
    local t, p, nx, n2 = toks[i], toks[i - 1], toks[i + 1], toks[i + 2]
    local our = t.key == "nas" and "our" or "your"
    local o = t.orig or ""
    if strfind(o, "\195\161") then t.us = true; return end
    if strfind(o, "\197\161") then setKey(pair, t, our); return end
    if not nx or VK(pair, nx) or not isNoun(pair, nx) or strfind(nx.key, "[aouyei]$") then return end
    if p and (PREP[p.key] and t.key == "nas" or finite(pair, p) and VK(pair, p) ~= "imp") and not (p.key == "na" or p.key == "za" or p.key == "pre") then return end
    if p and (CLIT[p.key] and p.key ~= "nam" and p.key ~= "vam") then return end
    local k = n2 and VK(pair, n2)
    if k then
        local e = anyEnglish(pair, n2)
        local hit = false
        if type(e) == "string" then for w in gfind(e, "%a+") do if INTRANS[w] then hit = true end end end
        if not hit then return end
    end
    setKey(pair, t, our)
end
local function doJe(pair, toks, i)
    local p, nx = toks[i - 1], toks[i + 1]
    if not p or covered(pair, toks, i) then return end
    if nx and (nx.key == "to" or nx.key == "tam" or isAdj(pair, nx.key) or VK(pair, nx) or nx.key == "tu" or nx.key == "tady") then return end
    local v = p
    -- "koupil jsem je": the helper word stands between
    if (p.key == "som" or p.key == "sme" or p.key == "si") and toks[i - 2] and VK(pair, toks[i - 2]) == "past" then v = toks[i - 2]
    elseif CLIT[p.key] or COP[p.key] then return end
    if isNoun(pair, v) or not VK(pair, v) then return end
    local e = anyEnglish(pair, v)
    if type(e) ~= "string" then return end
    for w in gfind(e, "%a+") do if OBJ_VERB[w] then setKey(pair, toks[i], "them"); return end end
end
local function doZe(pair, toks, i)
    local o = toks[i].orig or ""
    if strfind(o, "\197\190") or covered(pair, toks, i) then return end
    local nx = toks[i + 1]
    if not nx or VK(pair, nx) or not strfind(nx.key, "^[szk]") or not strfind(nx.key, "[uyei]$") or lemmaN(pair, nx.key) then return end
    if not (caseN(pair, nx.key) or pair.czLine) or isAdj(pair, nx.key) then return end
    local _, b = bounds(toks, i + 1)
    for m = i + 2, b do if VK(pair, toks[m]) or COP[toks[m].key] then return end end
    setKey(pair, toks[i], "from")
end
local function doPod(pair, toks, i)
    local o = toks[i].orig or ""
    if strfind(o, "\196\143") or covered(pair, toks, i) then return end
    local nx, n2 = toks[i + 1], toks[i + 2]
    if not nx or PREP[nx.key] or ADVS[nx.key] or VK(pair, nx) then return end
    if strfind(" tym tou nim nou mnou nami vami tebou tento tuto ", " " .. nx.key .. " ", 1, true) or strfind(nx.key, "[oe]m$") or strfind(nx.key, "ou$") or strfind(nx.key, "ami$")
       or (strfind(nx.key, "u$") and isNoun(pair, nx)) or (n2 and isAdj(pair, nx.key) and strfind(nx.key, "ym$")) then
        setKey(pair, toks[i], "under")
    end
end
local COUNTLESS = keySet("mana gold silver time xp money water food damage gear aggro experience luck health space work help fun honor")
local function doMal(pair, toks, i)
    local t, p, nx = toks[i], toks[i - 1], toks[i + 1]
    if not nx then return end
    if t.key == "malo" then
        if nx.key == "by" then
            setKey(pair, t, "should"); setKey(pair, nx, "")
            local to = toks[i + 2]
            if to and to.key == "to" then tremove(toks, i + 2); setKey(pair, to, "it"); tinsert(toks, i, to)
            elseif not p then insertAfter(pair, toks, 0, "it") end
            return
        end
        if covered(pair, toks, i) or COP[nx.key] or CLIT[nx.key] or VK(pair, nx) then return end
        local e = anyEnglish(pair, nx)
        if nx.key == "hp" or nx.key == "zivotov" or nx.key == "zivotu" or e == "hp" or e == "mana" then setKey(pair, t, "low")
        elseif type(e) == "string" and not COUNTLESS[e] and (e == "people" or strfind(e, "[^s]s$")) then setKey(pair, t, "few") end
        return
    end
    -- "mala postava" = a small character; "had" takes "postavu"
    if covered(pair, toks, i) then return end
    if strfind(nx.key, "a$") and femAhead(pair, toks, i + 1, "a") and not CLASSY[nx.key] and VK(pair, nx) ~= "past" then
        for m = 1, tgetn(toks) do if toks[m].key == "som" or toks[m].key == "si" or toks[m].key == "ona" then return end end
        setKey(pair, t, "small")
    end
end
-- "kto hra tanka" = plays, "ta hra je dobra", "hra spadla" = game
local function doHra(pair, toks, i)
    local t, p, nx = toks[i], toks[i - 1], toks[i + 1]
    if strfind(t.orig or "", "\195\161$") then setKey(pair, t, "plays", 3); return end
    if covered(pair, toks, i) then return end
    if not nx then
        if p and (CLASSY[p.key] or isPlaceholder(p.key) or strfind(" kto kdo on ona ", " " .. p.key .. " ", 1, true)) then setKey(pair, t, "plays", 3) end
        return
    end
    if p and (isAdj(pair, p.key) or PREP[p.key] or CLIT[p.key] and p.key ~= "sa" or strfind(" moja tvoja nasa vasa tato tahle ta nova ktora aka jaka dobra je bola ", " " .. p.key .. " ", 1, true) or p.key == "\3w:that") then return end
    local a, b = bounds(toks, i)
    for m = a, b do if m ~= i and (finite(pair, toks[m]) or toks[m].key == "je" or toks[m].key == "bola" or toks[m].key == "bude") then return end end
    local pn = p and (isNoun(pair, p) or p.pnoun or strfind(" kto kdo on ona nikto nikdo niekto nekdo kazdy ", " " .. p.key .. " ", 1, true) or ADVS[p.key])
    if pn or strfind(" za dobre zle s so ", " " .. nx.key .. " ", 1, true) or (isNoun(pair, nx) and strfind(nx.key, "[aou]$")) then setKey(pair, t, "plays", 3) end
end
local function doIch(pair, toks, i)
    local p, nx, n2 = toks[i - 1], toks[i + 1], toks[i + 2]
    if not nx or not isNoun(pair, nx) or VK(pair, nx) or covered(pair, toks, i) then return end
    -- "ich boss zabil" = the boss killed them
    if n2 and VK(pair, n2) then
        local e, hit = anyEnglish(pair, n2), false
        if type(e) == "string" then for w in gfind(e, "%a+") do if INTRANS[w] then hit = true end end end
        if not hit then return end
    end
    if p and finite(pair, p) and (CLASSY[nx.key] or not (VK(pair, p) == "past" or type(VK(pair, p)) == "number")) then return end
    setKey(pair, toks[i], "their")
end
-- "mi sme", "vi ste", "mi ideme": y typed as i
local function doMiVi(pair, toks, i, raw)
    local we = raw == "mi"
    local nx = toks[i + 1]
    local p = toks[i - 1]
    if not nx or p and not BREAK[p.key] then return end
    local want = we and 4 or 5
    if nx.key == (we and "sme" or "ste") or nx.key == (we and "mame" or "mate") or VK(pair, nx) == want then
        toks[i].key = we and "my" or "vy"; toks[i].orig = toks[i].key; toks[i].acc, toks[i].exp = nil, nil
        -- "we" is in the verb already
        local e = tokEnglish(pair, nx)
        if type(e) == "string" and (strfind(e, "^we") or strfind(e, "^you") or strfind(e, "^let's")) then tremove(toks, i) end
    end
end
local function doSem(pair, toks, i)
    local p, nx = toks[i - 1], toks[i + 1]
    if covered(pair, toks, i) then return end
    local am = false
    if p and (p.key == "ja" or VK(pair, p) == "past") then am = true
    elseif (not p or BREAK[p.key]) and nx and (VK(pair, nx) == "past" or VK(pair, nx) == nil and (PREP[nx.key] and nx.key ~= "k" or isNoun(pair, nx) or isAdj(pair, nx.key) or strfind(" tu tady tam uz zpet spat doma ", " " .. nx.key .. " ", 1, true))) then am = true
    elseif nx and VK(pair, nx) == "past" then am = true
    elseif nx and (nx.key == "sa" or nx.key == "si" or nx.key == "ti" or nx.key == "mu" or nx.key == "to" or nx.key == "ho") and toks[i + 2] and VK(pair, toks[i + 2]) == "past" then am = true end
    -- "prisiel sem" = he came here
    if am and p and VK(pair, p) == "past" and not nx then am = false end
    if am and p and strfind(" prisiel prisla prisli dosiel dosla prisel dosel ", " " .. p.key .. " ", 1, true) then am = false end
    if am then toks[i].key = "som"; toks[i].orig = "som"; toks[i].acc = nil end
end
local function doSe(pair, toks, i)
    local nx = toks[i + 1]
    if not nx or covered(pair, toks, i) or not strfind(nx.key, "^[szm]") then return end
    if nx.key == "mnou" or nx.key == "psem" or nx.key == "mnu" then setKey(pair, toks[i], "with"); return end
    if strfind(nx.key, "ou$") and lemmaN(pair, strsub(nx.key, 1, -3) .. "a") then
        local e = lemmaN(pair, strsub(nx.key, 1, -3) .. "a")
        setKey(pair, toks[i], "with")
        if VK(pair, nx) or type(anyEnglish(pair, nx)) ~= "string" or strfind(anyEnglish(pair, nx), "^they ") then setKey(pair, nx, e == "woman" and "my wife" or e) end
        return
    end
    if VK(pair, nx) or not (strfind(nx.key, "[eo][mu]$") or strfind(nx.key, "[ay]mi$")) or lemmaN(pair, nx.key) then return end
    if caseN(pair, nx.key) or isAdj(pair, nx.key) then setKey(pair, toks[i], "with") end
end
-- "mam novy byt" = a new flat (byť = to be)
local function doByt(pair, toks, i)
    local p = toks[i - 1]
    if p and (isAdj(pair, p.key) and strfind(p.key, "y$") or strfind(" moj tvoj nas vas jeho jej ten jeden ", " " .. p.key .. " ", 1, true)) and not strfind(toks[i].orig or "", "\197\165") then setKey(pair, toks[i], "flat") end
end
-- "hrac co ma mount" = the player who has a mount
local function doCo(pair, toks, i)
    local p, nx, n2 = toks[i - 1], toks[i + 1], toks[i + 2]
    if not p or not nx or not isNoun(pair, p) then return end
    local v = nx
    if CLIT[nx.key] and n2 then v = n2 end
    local k = VK(pair, v)
    if not (k == 3 or k == 6 or k == "past" or v.key == "je" or v.key == "su" or v.key == "ma") or v.key == "maju" and not n2 then return end
    if strfind(pair.lineText or "", "?", 1, true) and i > tgetn(toks) - 2 then return end
    local ani = pair.lemmas.sk.anim[p.key] or pair.lemmas.cs.anim[p.key] or pair.lemmas.sk.animPl[p.key] or pair.lemmas.cs.animPl[p.key]
    if CLASSY[p.key] and p.key ~= "raid" and p.key ~= "server" or ani or isPlaceholder(p.key) or p.key == "ludia" or p.key == "lidi" then setKey(pair, toks[i], "who") else setKey(pair, toks[i], "that") end
    if k == 6 then bare(pair, v, "^they ") end
end
local function doDal(pair, toks, i)
    local p = toks[i - 1]
    if toks[i + 1] or not p then return end
    local k = VK(pair, p)
    if p.key == "pod" or p.key == "podme" or p.key == "chod" then k = "imp" end
    if k and k ~= "past" then
        if p.key == "pod" or p.key == "chod" then setKey(pair, p, ""); setKey(pair, toks[i], "go on"); return end
        setKey(pair, toks[i], (p.key == "pokracuj" or p.key == "pokracujte") and "" or "on") end
end

function CT.markTwins(pair, toks)
    if not pair.lemmas then return end
    local i = 1
    for m = 1, tgetn(toks) do toks[m].k0 = toks[m].key end
    -- "som nevedel" = "nevedel som" (I didn't know; was "I am didn't know")
    for m = 1, tgetn(toks) - 1 do
        local x, v = toks[m], toks[m + 1]
        if strfind(" som sem sme ste ", " " .. x.key .. " ", 1, true) and (m == 1 or BREAK[toks[m - 1].key]) and VK(pair, v) == "past" and strfind(v.key, "^ne") then
            if x.key == "sem" then x.key = "som"; x.orig = "som"; x.acc = nil end
            if not pair.phrases["som " .. v.key] and pair.phrases[v.key .. " " .. x.key] then toks[m], toks[m + 1] = v, x end
        end
    end
    while i <= tgetn(toks) do
        local t = toks[i]
        local k = t.key
        local raw = rawKey(pair, t.orig or "")
        if not t.acc or k == "nas" or k == "tu" then
            if raw == "mi" or raw == "vi" then doMiVi(pair, toks, i, raw)
            elseif raw == "sou" then toks[i].key = "su"; toks[i].orig = "su"; toks[i].acc, toks[i].exp = nil, nil
            elseif k == "ty" then doTy(pair, toks, i)
            elseif k == "ti" then doTi(pair, toks, i)
            elseif raw == "ta" then doTa(pair, toks, i)
            elseif k == "tu" then doTu(pair, toks, i)
            elseif k == "nas" or k == "vas" then doNas(pair, toks, i)
            elseif k == "ich" then doIch(pair, toks, i)
            elseif k == "je" then doJe(pair, toks, i)
            elseif k == "ze" then doZe(pair, toks, i)
            elseif k == "pod" then doPod(pair, toks, i)
            elseif k == "mala" or k == "malo" then doMal(pair, toks, i)
            elseif k == "sem" then doSem(pair, toks, i)
            elseif raw == "se" then doSe(pair, toks, i)
            elseif k == "byt" then doByt(pair, toks, i)
            elseif k == "co" then doCo(pair, toks, i)
            elseif raw == "mila" then setKey(pair, t, "nice")
            elseif k == "dal" then doDal(pair, toks, i) end
        end
        if k == "hra" then doHra(pair, toks, i); if t.key == "hra" then t.nov = true end end
        i = i + 1
    end
    -- "ma" last: the words around it are read by now
    i = 1
    while i <= tgetn(toks) do
        local t = toks[i]
        -- (Czech "me" = mě is always "me")
        if t.key == "ma" and rawKey(pair, t.orig or "") == "ma" then doMa(pair, toks, i); if t.key ~= "ma" and i > 1 and (isNoun(pair, toks[i - 1]) or toks[i - 1].twin) then t.sure = true end end
        i = i + 1
    end
    for m = 1, tgetn(toks) do
        local t = toks[m]
        if t.k0 and (t.k0 ~= t.key or t.nov) then t.twin = t.k0; if t.k0 == "hra" then t.sure = true end end
        t.k0 = nil
    end
    for m = 1, tgetn(toks) do
        if toks[m].twin and toks[m].nov and toks[m].key == "ma" then
            -- "on ma vzdy ganknul", "moze ma niekto invitnut": next to the verb
            local j = m + 1
            while toks[j] and ADVS[toks[j].key] do j = j + 1 end
            local k = toks[j] and (VK(pair, toks[j]) or anyInf(pair, toks[j]) and "inf")
            if j > m + 1 and k and k ~= "imp" then local c = tremove(toks, m); tinsert(toks, j - 1, c) end
            break
        end
    end
    local HAVE = " mam mas ma mame mate maju nemam nemas nema nemame nemate nemaju \3w:has "
    -- "nikto ma nema rad", "ona ta ma rada"
    for m = 1, tgetn(toks) - 2 do
        local c, h, r = toks[m], toks[m + 1], toks[m + 2]
        if (CLIT[c.key] or c.key == "ma") and strfind(HAVE, " " .. h.key .. " ", 1, true) and strfind(" rad rada radi ", " " .. r.key .. " ", 1, true) then
            toks[m], toks[m + 1] = h, c
            if h.key == "ma" then h.nov = nil end
            if c.key == "ma" then c.nov = true; setTok(pair, c, "me") end
            local p = toks[m - 1]
            if h.key == "nema" and p and (p.key == "nikto" or p.key == "nikdo") then h.key, h.acc = "ma", nil end
        end
    end
    -- "ma ta rad" = likes you: the pronoun goes behind
    for m = 2, tgetn(toks) - 1 do
        local h, c, r = toks[m - 1], toks[m], toks[m + 1]
        if CLIT[c.key] or c.key == "ma" then
            if strfind(" rad rada radi ", " " .. r.key .. " ", 1, true) and strfind(" \3w:has mam mas ma mame mate maju nemam nemas nema nemame nemate nemaju ", " " .. h.key .. " ", 1, true) and (h.key ~= "\3w:has" or r.key ~= "radi") then
                if h.key == "\3w:has" then h.key, h.acc = "ma", nil end
                toks[m], toks[m + 1] = r, c
                if c.key == "ma" then c.nov = true; setTok(pair, c, "me") end
            end
        end
    end
end
end)()

-- 0.8.35: word order. A clause that is not in English order (a question, or
-- the object / place before the verb) is taken apart into question word,
-- subject, verb, objects, places and times and put together the English way:
-- "ake mas staty?" = What stats do you have?, "kedy ti kamarat pride?" =
-- When will your friend come?, "zlato ti poslem zajtra" = I'll send you the
-- gold tomorrow. A clause with anything in it that is not understood, and one
-- that a hand phrase or template covers, is left as it was.
do
local Q = {
    WHO = { kto = "who", kdo = "who", koho = "who", komu = "who" },
    WHAT = { co = "what", com = "what", cem = "what", coho = "what", ceho = "what", cim = "what", comu = "what", cemu = "what" },
    WHERE = { kde = "where", kam = "where", kedy = "when", kdy = "when", preco = "why", proc = "why", ako = "how", jak = "how", odkial = "where", odkud = "where" },
    WPREP = { na = "on", o = "about", s = "with", so = "with", se = "with", za = "for", z = "from", zo = "from", ze = "from", od = "from", ["do"] = "to", v = "in", ve = "in", vo = "in", pre = "for", pro = "for", k = "to", ke = "to", ku = "to", proti = "against", bez = "without" },
    -- the preposition English wants after a certain verb
    VPREP = { ["wait na"] = "for", ["wait za"] = "for", ["look na"] = "at", ["watch na"] = "", ["ask na"] = "about", ["think na"] = "about", ["think o"] = "about", ["play na"] = "on",
        ["go na"] = "to", ["say o"] = "about", ["talk o"] = "about", ["talk s"] = "to", ["go za"] = "to", ["need na"] = "for", ["need k"] = "for", ["have na"] = "for", ["listen na"] = "to", ["use na"] = "for", ["collect na"] = "for", ["farm na"] = "for", ["save na"] = "for", ["heal na"] = "on", ["go po"] = "for", ["come pre"] = "for", ["come pro"] = "for", ["play za"] = "as", ["forget na"] = "about", ["attack na"] = "", ["leave z"] = "", ["leave zo"] = "", ["sell za"] = "for", ["buy za"] = "for" },
    CL = { mi = "me", mne = "me", ti = "you", mu = "him", nam = "us", vam = "you", im = "them", jim = "them", jej = "her", ma = "me", mna = "me", me = "me", ta = "you", te = "you", teba = "you", tebe = "you", tebou = "you", ho = "him", ju = "her", nas = "us", vas = "you", ich = "them", je = "them", to = "it", toto = "this", nikoho = "anyone", nikomu = "anyone", niekoho = "someone", nekoho = "someone", niekomu = "someone", nekomu = "someone" },
    DAT = keySet("nikomu niekomu nekomu mi mne ti mu nam vam im jim jej tebe"),
    ACC = keySet("nikoho niekoho nekoho ma mna me ta te teba tebe ho ju nas vas ich"),
    POSS = { me = "my", you = "your", him = "his", her = "her", us = "our", them = "their" },
    SPRON = { ja = "i", ty = "you", on = "he", ona = "she", my = "we", vy = "you", oni = "they", ony = "they" },
    NOBODY = { nikto = "nobody", nikdo = "nobody", niekto = "someone", nekdo = "someone", vsetci = "everyone", vsichni = "everyone" },
    -- verbs with "somebody something"
    DITR = keySet("give send tell show sell write bring buy lend offer pay promise make find craft say explain steal take"),
    PLAINDAT = keySet("help trust believe thank answer whisper invite heal write"),
    -- "zomrel mi tank" = my tank died
    OWN = keySet("die crash fall disconnect leave come arrive escape disappear break respawn"),
    INTR = keySet("go come die arrive leave fall sleep wait work live start end begin finish crash respawn spawn happen appear disappear run log sit stand lag drop"),
    TIME = keySet("spolu dnes dneska zajtra zitra vcera teraz ted neskor neskorsie pozdeji potom vecer rano hned znova znovu opat zase nakoniec nakonec dnes pozajtra doteraz nabuduce konecne neskoro pozde brzo brzy"),
    LOC = keySet("tu tam tady sem domov domu doma niekde nekde vonku venku"),
    MID = { asi = "probably", stale = "still", porad = "still", furt = "still", vlastne = "actually", vzdy = "always", vzdycky = "always", casto = "often", naozaj = "really", opravdu = "really", prave = "just" },
    SKIP = keySet("tak teda tedy potom no vlastne"),
    DET = keySet("tou tej tom tym touto tymto tomto ten ta tie ty toho tu tomu tych tento tato tieto tuto tohoto tejto toto tenhle tahle tuhle tohle tohohle ti tito tyto ziadny ziaden ziadnu ziadne zadny zadnou zadne zadneho ziadneho nejaky nejaku nejake nejakou nejakeho nejaka kazdy kazdu kazdeho kazdou kazda "
        .. "moj moja moje moju mojho moji mojich muj mou meho mych tvoj tvoja tvoje tvoju tvojho tvoji tvojich tvuj tva tvou tveho tvych tve nas nasa nase nasu nasho vas vasa vase vasu jeho jej ich jeden jedna jednu jedno jedneho dva dve tri styri ctyri pat vela veľa vsetky vsetkych vsechny vsech par"),
    ACCDET = keySet("toho tohoto tohohle tu tuto tuhle mojho meho tvojho tveho tvoju tvou moju mou nasu nasho vasu nejaku nejakou nejakeho ziadnu zadnou zadneho ziadneho kazdu kazdou kazdeho jednu jedneho"),
    BE3 = { je = "is", ["nie je"] = "isn't", neni = "isn't", neje = "isn't", su = "are", jsou = "are", nejsou = "aren't", ["nie su"] = "aren't", bol = "was", bola = "was", bolo = "was", byl = "was", byla = "was", bylo = "was", boli = "were", byli = "were", byly = "were",
        nebol = "wasn't", nebola = "wasn't", nebolo = "wasn't", nebyl = "wasn't", nebyla = "wasn't", neboli = "weren't", nebyli = "weren't" },
    WILL = { budem = "i", budes = "you", bude = "", budeme = "we", budete = "you", budu = "they", nebudem = "i", nebudes = "you", nebude = "", nebudeme = "we", nebudete = "you", nebudu = "they" },
    PERS = { "i", "you", nil, "we", "you", "they" },
    BEP = { i = "am", you = "are", we = "are", they = "are" },
    NOTHE = keySet("money time mana fun help work experience xp water food gold aggro threat ore loot gear mana"),
    KIN = keySet("kid kids child children friend brother sister dog wife girlfriend boyfriend buddy mom mum mother dad father mate cat son daughter husband"),
    MODAL = { can = "can", must = "must", could = "could", should = "should", may = "may" },
    ROLE = keySet("mob monster dragon elite bot boss healer tank mage priest rogue hunter paladin shaman druid warlock warrior player friend leader officer guy man woman vendor trainer npc enemy ganker"),
    MASS = keySet("money gold time mana xp exp dkp loot gear help silver food water dps threat aggro damage experience health space trash hp hpcok hpcka"),
    STOP = keySet("btw predtym predtim akorat kdys skoro temer sice len jen iba sa se kym az ked kdyz ze aby aj i ani nez ak kebych keby by bych bys nech at li cize lebo pretoze protoze ktory ktora ktore ktere ktera"),
    IRR = { lie = "lying", die = "dying", get = "getting", put = "putting", stop = "stopping", plan = "planning", say = "saying", win = "winning", sit = "sitting", hit = "hitting", talk = "talking", miss = "missing", play = "playing", go = "going", live = "living" },
}
Q.DAYS = keySet("pondelok pondeli utorok utery stredu streda stvrtok ctvrtek piatok patek sobotu sobota nedelu nedele nedeli")
Q.THINGS = keySet("stats gear loot items wow")
Q.PLEASE = keySet("prosim plz pls plis pliz prosimta prosimte prosimvas")
Q.KINDOF = { i = 1, we = 4, they = 6 }
Q.BASE = { ha = "have", doe = "do", goe = "go" }
Q.OURS = { nas = "our", vas = "your", ich = "their", ti = "those" }
Q.STATIVE = keySet("have know want need be like own understand")
Q.SAOK = keySet("return come play look meet")
Q.ADVT = { dobre = "well", zle = "badly", spatne = "badly", rychlo = "fast", rychle = "fast", pomaly = "slowly", pomalu = "slowly", sam = "alone", sama = "alone", sami = "alone", skvele = "great" }
Q.THIS = { tu = "that", ta = "that", ten = "that", to = "that", toho = "that", tomu = "that", tento = "this", tato = "this", tuto = "this", tou = "that", tej = "that", tom = "that", tym = "that", touto = "this", tymto = "this", tomto = "this", toto = "this", tohoto = "this", tejto = "this", tenhle = "this", tuhle = "this", tahle = "this", tohle = "this", tohohle = "this" }
Q.MISS = keySet("chyba chybaju chybal chybala chybali chybalo chybi chybel chybela chybeli")
-- a thing does not do these: "kde predavaju runy" = where do they sell runes
Q.AGENT = keySet("have sell buy give send tell show write bring kill heal want know farm find see hear understand craft loot invite say eat drink take pay collect learn need steal play use look")
-- "opravuje gear", "musí mať mic", "potrebuje ress": what comes after is the object
Q.TAKES = keySet("restore repair fix use try")
CT.orderTables = Q
function Q.ingOf(b)
    local w, rest = splitFirst(b)
    local g = Q.IRR[w] or PROG[w]
    if not g then
        if strfind(w, "[^aeioy]e$") then g = strsub(w, 1, -2) .. "ing" else g = w .. "ing" end
    end
    return g .. (rest or "")
end
-- the English of one verb token -> { base, tense = pres / past / fut / mod, neg, prog, who }
function Q.verbInfo(pair, t, own)
    local kind = VK(pair, t)
    local raw = t.key
    -- hrá = plays, not the game
    if kind == "inf" or kind == "aux" or COND_AUX[raw] or Q.PLEASE[raw] then return nil end
    if raw == "ma" and strlower(t.orig or "") ~= "ma" and strsub(t.orig or "", -2) ~= "\195\161" then return nil end
    local e = tokEnglish(pair, t)
    if e == nil and kind then e = anyEnglish(pair, t) or fuzzy(pair, t.orig) end
    if own then e = own; if strfind(own, "^s?he ") or strfind(own, "^it ") then return nil end end
    if raw == "ideme" or raw == "jdeme" then kind = 4 end
    if not kind and type(e) == "string" then
        -- hand entries with their subject: "nejdem" = I'm not going
        local _, _, s = strfind(e, "^(%a+)['%s].")
        kind = s and Q.KINDOF[s] or nil
        if strfind(e, "^will %a+$") then kind = 3 end
    end
    if raw == "nepojde" or raw == "nepujde" or raw == "hra" or raw == "stoji" and pair.orderWhere then kind = 3 end
    if not kind then return nil end
    if type(e) ~= "string" or e == "" then return nil end
    if strfind(raw, "^chyba") and Q.MISS[raw] then return { kind = kind, base = "miss", word = "missed", tense = kind == "past" and "past" or "pres" } end
    if raw == "ma" then e = "has" elseif raw == "hra" then e = "plays" end
    if raw == "nepojde" or raw == "nepujde" then e = "won't go" end
    local v = { kind = kind }
    local _, _, q, r = strfind(e, "^(%a+[n't]*) you (.+)$")
    if q and (q == "do" or q == "are" or q == "can" or q == "will" or q == "don't" or q == "did") then
        if q == "do" then e = r else e = q .. " " .. r end
    end
    e = strgsub(e, "^i ", ""); e = strgsub(e, "^you ", ""); e = strgsub(e, "^we ", ""); e = strgsub(e, "^they ", "")
    e = strgsub(e, "^i'm ", "am "); e = strgsub(e, "^%a+'re ", "are "); e = strgsub(e, "^%a+'ll ", "will ")
    if kind == "past" then
        local _, _, n = strfind(e, "^didn't (.+)$")
        v.tense = "past"
        if n then v.neg = true; v.base = n
        elseif strfind(e, "^could") then v.tense = "mod"; v.base = "could"; v.neg = strfind(e, "n't") and true
        elseif strfind(e, "^was") or strfind(e, "^were") or strfind(e, "^used to") then return nil
        else v.base = enBase(e) end
        if not v.base or strfind(v.base, "'") then return nil end
        v.word = e
        return v
    end
    if type(kind) ~= "number" then return nil end
    local _, _, n = strfind(e, "^won't (.+)$")
    if n then v.tense = "fut"; v.neg = true; v.base = n; return v end
    _, _, n = strfind(e, "^will (.+)$")
    if n then
        if n == "be" or strfind(n, "^be ") then return nil end
        v.tense = "fut"; v.base = n; return v
    end
    if e == "can't" or e == "cannot" then v.tense = "mod"; v.base = "can"; v.neg = true; return v end
    if e == "have to" or e == "has to" then e = "must" end
    if Q.MODAL[e] then v.tense = "mod"; v.base = e; return v end
    v.tense = "pres"
    local b, a, g
    _, _, b, a, g = strfind(e, "^(%a+)( ?n?o?t?) (%a+ing.*)$")
    if not (b == "am" or b == "are" or b == "is") then
        _, _, b, g = strfind(e, "^(%a+)n't (%a+ing.*)$")
        a = b and "n't"
    end
    if g and (b == "am" or b == "are" or b == "is") then
        local gw, gr = splitFirst(g)
        for x, y in pairs(PROG) do if y == gw then v.base = x .. (gr or "") end end
        for x, y in pairs(PROG) do if y == g then v.base = x end end
        if not v.base then
            -- raiding -> raid, trading -> trade
            local st, VB = strsub(gw, 1, -4), englishSets(pair).verb
            for _, x in ipairs({ st, st .. "e", strsub(st, 1, -2) }) do
                if not v.base and strlen(x) > 1 and (VB[x] or CT.progIng and x == "raid") then v.base = x .. (gr or "") end
            end
        end
        if gw == "going" then v.base = "go" .. (gr or "") end
        if not v.base then return nil end
        v.prog = true; v.neg = a ~= "" and a ~= nil and true or nil
        return v
    end
    if raw == "ideme" or raw == "jdeme" then e = "go" end
    local neg, base = presentBase(e, kind)
    if (raw == "stoji" or raw == "stoja") and pair.orderWhere then base = "stand"; v.prog = true end
    base = Q.BASE[base or ""] or base
    for x, y in pairs(PROG) do if y == base then base = x; v.prog = true; break end end
    if (raw == "ideme" or raw == "jdeme") then base = "go"; v.neg = nil end
    if base == "wipe" or base == "die" then v.prog = not pair.orderHabit end
    if base == "go" then v.prog = not pair.orderHabit end
    if base == "play" and pair.orderNow then v.prog = true end
    if not base or strfind(base, "'") then return nil end
    v.neg = neg or nil; v.base = base
    if base == "be" then return nil end
    if PROG[base] and not pair.orderHabit and not pair.aspectUnknown[raw] then v.prog = true end
    if base == "say" then v.prog = true end
    return v
end
function Q.nounish(pair, t)
    if Q.STOP[t.key] or Q.CL[t.key] and not Q.DET[t.key] or Q.TIME[t.key] or Q.LOC[t.key] or Q.MID[t.key] or Q.WPREP[t.key] or Q.WHERE[t.key] or CLAUSE_W[t.key] or COND_AUX[t.key] or Q.SKIP[t.key] then return nil end
    if isPlaceholder(t.key) then return not strfind(t.key, "\3w:", 1, true) end
    if Q.NOBODY[t.key] or t.key == "nieco" or t.key == "neco" or t.key == "nic" then return true end
    if Q.DAYS[t.key] then return true end
    local L = pair.lemmas
    local e = tokEnglish(pair, t)
    local E = englishSets(pair)
    if INF(pair, t) and not L.sk.anim[t.key] and not L.cs.anim[t.key] then return nil end
    if type(e) == "string" then
        if strfind(e, "ly$") and not E.noun[e] then return nil end
        local _, _, last = strfind(e, "(%a+)$")
        if last and (E.noun[last] or E.plural[last]) and not strfind(e, "^to ") then return true end
        -- a word both languages share (gear, wow)
        if GR.UNCOUNT[e] then return true end
        if (e == t.key or Q.THINGS[e]) and not VK(pair, t) and not E.adj[e] then return true end
        if (L.sk.n[t.key] or L.cs.n[t.key]) and not strfind(e, " ") and not E.adj[e] then return true end
        return nil
    end
    -- a word that is not known: a name or a game word (healer, nick)
    if e == nil then return true end
end
function Q.adjish(pair, t)
    if Q.STOP[t.key] or isPlaceholder(t.key) and not t.cmp then return nil end
    local L, e = pair.lemmas, tokEnglish(pair, t)
    if t.cmp then return true end
    if type(e) ~= "string" or VK(pair, t) or Q.TIME[t.key] then return nil end
    if GR.ADJ_EXTRA[e] and not Q.ADVT[t.key] then return true end
    return (adjOnly(L.sk, t.key) or adjOnly(L.cs, t.key) or englishSets(pair).adj[e]) and strfind(t.key, "[yeiaouhm]$") and true
end
-- one noun group from position p: { a, b, head, prep }
function Q.nounGroup(pair, toks, p, b)
    local g = { a = p }
    local t = toks[p]
    if Q.WPREP[t.key] or strfind(" pri u po pod nad pred cez pres okolo medzi mezi ", " " .. t.key .. " ", 1, true) then
        g.prep = t.key; p = p + 1
        if p > b then return nil end
        if Q.DAYS[toks[p].key] and p == g.a + 1 then g.day = true end
        if strfind(" nas vas ", " " .. toks[p].key .. " ", 1, true) and strfind(strlower(toks[p].orig or ""), "\195\161s$") then g.b = p; g.pron = true; return g end
        -- "s tebou", "na to"
        if Q.CL[toks[p].key] and not (Q.DET[toks[p].key] and toks[p + 1] and p < b and (Q.nounish(pair, toks[p + 1]) or Q.adjish(pair, toks[p + 1]))) or strfind(" tom tym nom nej nich tomto tomhle mnou nim nou nimi nami vami ", " " .. toks[p].key .. " ", 1, true) then
            g.b = p; g.pron = true; return g
        end
    end
    while p <= b and (Q.DET[toks[p].key] or isNumber(toks[p].key)) do
        -- "ti", "ta", "ty", "nas" on their own are pronouns
        if Q.CL[toks[p].key] and not (toks[p + 1] and p + 1 <= b and (Q.nounish(pair, toks[p + 1]) or Q.adjish(pair, toks[p + 1]))) then return nil end
        g.det = toks[p].key; g.deti = p; p = p + 1
    end
    while p < b and Q.adjish(pair, toks[p]) and (Q.nounish(pair, toks[p + 1]) or Q.adjish(pair, toks[p + 1])) do g.adj = p; p = p + 1 end
    if p > b or not Q.nounish(pair, toks[p]) then return nil end
    if VK(pair, toks[p]) and not (pair.lemmas.sk.anim[toks[p].key] or pair.lemmas.cs.anim[toks[p].key]) and VK(pair, toks[p]) ~= "inf" and VK(pair, toks[p]) ~= "imp" and p ~= g.a then return nil end
    g.head = p; g.b = p
    -- "zmysel hry", "cislo domu": a second noun that is not in its basic form
    local u = toks[p + 1]
    local L = pair.lemmas
    if u and p + 1 <= b and not Q.NOBODY[toks[p].key] and not isPlaceholder(u.key) and not isPlaceholder(toks[p].key) and Q.nounish(pair, u) and not VK(pair, u) and not L.sk.n[u.key] and not L.cs.n[u.key]
       and tokEnglish(pair, u) and strfind(u.key, "[ayuiov]$") and tokEnglish(pair, toks[p]) then
        local w = strsub(u.key, 1, -2)
        -- "guilda banku", "guilda healera" are two things
        if not CT.ofHead[toks[p].key] and (strfind(u.key, "u$") and (L.sk.n[w .. "a"] or L.cs.n[w .. "a"])
           or strfind(u.key, "a$") and (Q.ROLE[tokEnglish(pair, u)] or L.sk.anim[w] or L.cs.anim[w])) then return g end
        g.gen = p + 1; g.b = p + 1
    end
    return g
end
function Q.headEnglish(pair, t)
    local e = tokEnglish(pair, t)
    if type(e) ~= "string" then e = anyEnglish(pair, t) end
    if type(e) ~= "string" and GR.GAME_NOUNS[t.key] then e = t.key end
    return e
end
function Q.isPlural(pair, g, toks)
    local e = Q.headEnglish(pair, toks[g.head])
    local k = toks[g.head].key
    if k == "vsetci" or k == "vsichni" then return true end
    if type(e) ~= "string" then return strfind(k, "[yi]$") and true end
    if e == "people" or e == "money" and strfind(k, "e$") then return true end
    local _, _, last = strfind(e, "(%a+)$")
    return last and (englishSets(pair).plural[last] or GR.IRREG_PL[last]) and true
end
function Q.singular(pair, e)
    local x = englishSets(pair).plural[e]
    return type(x) == "string" and x or nil
end
-- how well a noun group fits as the subject
function Q.subjScore(pair, g, toks, v, question)
    if g.prep then return -9 end
    local t = toks[g.head]
    local k = t.key
    if Q.NOBODY[k] then return 5 end
    if k == "nic" then return -3 end
    local L, s = pair.lemmas, 0
    local name = isPlaceholder(k) or strfind(t.orig or "", "^%u") and tokEnglish(pair, t) == nil
    local pl = Q.isPlural(pair, g, toks)
    local e = Q.headEnglish(pair, t)
    local lemma = L.sk.n[k] or L.cs.n[k] or L.sk.anim[k] or L.cs.anim[k]
    if g.det and Q.ACCDET[g.det] then s = s - 5 end
    if name then s = s + (CT.objName and CT.objName[k] and -4 or 1.5) elseif lemma then s = s + 1 end
    if not name and not lemma and type(e) == "string" and not pl then
        if strfind(k, "u$") or strfind(k, "[ou]u$") then s = s - 4
        elseif strfind(k, "a$") and (L.sk.n[strsub(k, 1, -2)] or L.cs.n[strsub(k, 1, -2)] or L.sk.n[strsub(k, 1, -3) .. "e" .. strsub(k, -2, -2)] or Q.ROLE[e]) then s = s - 4 end
    end
    if type(e) == "string" then
        local _, _, last = strfind(e, "(%a+)$")
        if Q.ROLE[last or e] or Q.KIN[last or e] then s = s + 1.5 end
    elseif Q.ROLE[k] then s = s + 1.5 end
    local vk = v.key
    if v.kind == 6 or v.kind == "past" and strfind(vk, "l[iy]$") then if not pl then s = s - 4 else s = s + 0.5 end
    elseif v.kind == 3 and pl and pair.czLine and strfind(vk, "i$") then s = s + 0.5   -- orkové útočí
    elseif v.kind == 3 or v.kind == "past" then if pl then s = s - 4 end end
    if v.kind == "past" and not name and not pl then
        if strfind(vk, "la$") then if lemma and not strfind(k, "[aeiou]$") and (Q.ROLE[e or k] or strfind(k, "[bdgklmnrhpzf]$")) then s = s - 3 else s = s + 0.5 end
        elseif strfind(vk, "lo$") then if not strfind(k, "[oe]$") then s = s - 4 end
        elseif strfind(vk, "l$") then if strfind(k, "[aoe]$") and not Q.KIN[e or ""] and not Q.ROLE[e or k] then s = s - 3 end end
    end
    if Q.AGENT[v.base or ""] and not name and type(e) == "string" or Q.AGENT[v.base or ""] and pl and e == nil then
        local _, _, last = strfind(type(e) == "string" and e or k, "(%a+)$")
        last = last or ""   -- a word that ends in a digit or a sign
        if not (Q.ROLE[last] or Q.KIN[last] or L.sk.anim[k] or L.cs.anim[k] or strfind(k, "ci$") or strfind(" people group guild players they ", " " .. last .. " ", 1, true)) and (v.base ~= "have" or g.a > v.i) then s = s - 3 end
    elseif Q.AGENT[v.base or ""] and e == nil and not name and not Q.ROLE[k] and v.dat and g.a > v.i then s = s - 3 end
    -- "stratil meč" = he lost the sword ("stratil sa meč" = it got lost, CT.markSaSi)
    if CT.saForm and CT.saForm(vk) and not name and g.a > v.i and not v.acc and not v.refl and not question
       and not Q.ROLE[k] and not L.sk.anim[k] and not L.cs.anim[k] then
        local _, _, last = strfind(type(e) == "string" and e or k, "(%a+)$")
        last = last or ""
        if not (Q.ROLE[last] or Q.KIN[last] or strfind(k, "ci$") or strfind(" people group guild players monster mob boss ", " " .. last .. " ", 1, true)) then s = s - 5 end
    end
    if not question and g.a > v.i and not name and not pl and not v.acc and not v.refl and not v.dat and not Q.ROLE[k]
       and not L.sk.anim[k] and not L.cs.anim[k] then
        local b = string.gsub(v.inf or v.base or "", "^must ", "")
        local _, _, last = strfind(type(e) == "string" and e or k, "(%a+)$")
        if (Q.TAKES[b] or Q.AGENT[b] and (e == nil or b ~= v.base)) and not Q.ROLE[last] and not Q.KIN[last] then s = s - 3 end
    end
    if v.acc then s = s + 3 end
    if question and g.a > v.i then s = s + 0.5 end
    if v.what or v.refl then s = s + 3 end
    return s
end
function Q.newTok(pair, v, cl)
    local t = { key = "\3w:" .. v, orig = v, cl = cl }
    pair.phrases[t.key] = v
    return t
end
-- the group's words, with "the" where it has none
function Q.emitGroup(pair, toks, g, list, the, poss)
    local cl = toks[g.a].cl
    local t = toks[g.head]
    local e = Q.headEnglish(pair, t)
    local pl = Q.isPlural(pair, g, toks)
    local name = isPlaceholder(t.key) or strfind(t.orig or "", "^%u") and tokEnglish(pair, t) == nil
    local det
    if CT.ofHead[t.key] and strfind(CT.ofHead[t.key], "^the ") then det = nil
    elseif g.any then det = nil
    elseif g.det then
        if Q.NOBODY[t.key] then det = nil end
    elseif not Q.NOBODY[t.key] and t.key ~= "nic" and t.key ~= "nieco" and t.key ~= "neco" and not name and not g.prep then
        local _, _, last = strfind(type(e) == "string" and e or t.key, "(%a+)$")
        if type(e) == "string" and (strfind(e, "^the ") or strfind(e, "^my ") or strfind(e, "^your ") or strfind(e, "^an? ")) then det = nil
        elseif poss then det = poss
        elseif Q.KIN[last] and the then det = pair.orderAsk and "your" or "my"
        elseif the and not pl and not (Q.NOTHE[last] and (last ~= "gold" or not the)) and (type(e) == "string" or GR.GAME_NOUNS[t.key] or Q.ROLE[t.key]) then det = "the" end
    end
    if g.prep then tinsert(list, toks[g.a]) end
    if det then tinsert(list, Q.newTok(pair, det, cl)) end
    for m = g.prep and g.a + 1 or g.a, g.b do
        if m == g.gen and not pair.phrases[toks[g.head].key .. " " .. toks[m].key] then
            local h = CT.ofHead[toks[g.head].key]
            if h then setKey(pair, toks[g.head], h) else tinsert(list, Q.newTok(pair, "of", cl)) end
            local e2 = Q.headEnglish(pair, toks[m])
            -- "hry" after a noun is one game
            local one = type(e2) == "string" and strfind(toks[m].key, "[yi]$") and (pair.lemmas.sk.n[strsub(toks[m].key, 1, -2) .. "a"] or pair.lemmas.cs.n[strsub(toks[m].key, 1, -2) .. "a"]) and Q.singular(pair, e2)
            if one then e2 = one; setKey(pair, toks[m], one) end
            if type(e2) == "string" and not englishSets(pair).plural[e2] and not GR.UNCOUNT[e2] and not GR.IRREG_PL[e2] then tinsert(list, Q.newTok(pair, "the", cl)) end
        end
        if m == g.deti and Q.THIS[toks[m].key] then
            local w = Q.THIS[toks[m].key]
            setKey(pair, toks[m], pl and (w == "that" and "those" or "these") or w)
        elseif m == g.deti and Q.CL[toks[m].key] and tokEnglish(pair, toks[m]) then
            setKey(pair, toks[m], Q.OURS[toks[m].key] or tokEnglish(pair, toks[m]))   -- "nas leader": our, not us
        end
        if m == g.head and (g.det or det) and type(e) == "string" and strfind(e, "^an? ") then setKey(pair, toks[m], (strgsub(e, "^an? ", ""))) end
        if Q.NOBODY[toks[m].key] then setKey(pair, toks[m], Q.NOBODY[toks[m].key]) end
        -- the noun, not a verb or phrase that is spelled alike
        if m == g.head and VK(pair, toks[m]) and type(e) == "string" then
            local L = pair.lemmas
            setKey(pair, toks[m], L.sk.n[toks[m].key] or L.cs.n[toks[m].key] or e)
        end
        tinsert(list, toks[m])
    end
end
function Q.why(s) if CT.ORDERDEBUG then CT.ORDERDEBUG(s) end return false end

function Q.oneClause(pair, toks, a, b, first)
    if b - a < 1 or b - a > 11 then return false end
    local ask = pair.sepAsk and b == tgetn(toks)
    local L = pair.lemmas
    local cl = toks[a].cl
    -- a hand phrase or template for the whole part wins
    for m = a, b do
        local t = toks[m]
        if (strfind(t.key, "^\3w:") or t.phrase or t.pre or t.gv) and not t.natinf then return Q.why("marked " .. m) end
        if t.ord then return Q.why("built " .. m) end    -- CT.markSaSi put it in order
    end
    if CT.orderKeep[wordsKey(toks, a, b)] then return Q.why("keep") end
    -- 0.8.42: "by" makes the past form "would" (kúpil by som = I would buy)
    local by
    for m = a, b do if toks[m].key == "by" or toks[m].key == "bych" or toks[m].key == "bys" then by = by and -1 or m end end
    if by == -1 then return Q.why("two by") end
    -- question word
    local p = a
    while p < b and Q.SKIP[toks[p].key] and not Q.TIME[toks[p].key] do p = p + 1 end
    local lead = p
    local wh = nil
    local k = toks[p].key
    local kn = toks[p + 1] and p < b and toks[p + 1].key
    local function which(x) return strfind(x, "^ak[yeauo]") and x ~= "ako" and x ~= "akorat" and strlen(x) <= 6 and x ~= "aku" and "what" or x == "aku" and "what" or strfind(x, "^jak[yeaou]") and strlen(x) <= 7 and x ~= "jako" and "what" or strfind(x, "^kt[oe]r[yeauio]") and "which" or (x == "kolko" or x == "kolik") and "many" or nil end
    pair.orderWhere = k == "kde"
    if Q.WHO[k] or Q.WHAT[k] or Q.WHERE[k] then
        wh = { en = Q.WHO[k] or Q.WHAT[k] or Q.WHERE[k], k = k }; p = p + 1
        if k == "odkial" or k == "odkud" then wh.strand = "from" end
        if k == "komu" then wh.dat = true end
        if (k == "ako" or k == "jak") and kn then
            if kn == "dlho" or kn == "dlouho" then wh.en = "how long"; p = p + 1
            elseif kn == "casto" then wh.en = "how often"; p = p + 1
            elseif kn == "daleko" or Q.adjish(pair, toks[p]) then return Q.why("how adj") end
        end
        if k == "preco" or k == "proc" then wh.why = true end
    elseif which(k) then wh = { en = which(k), k = k, det = p }; p = p + 1
    elseif Q.WPREP[k] and kn and (kn == "kym" or kn == "kom" or Q.WHO[kn] or Q.WHAT[kn] or kn == "kolko" or kn == "kolik" or which(kn)) then
        wh = { prep = k, k = kn }
        if kn == "kolko" or kn == "kolik" then wh.en = "how much"
            if k == "v" or k == "o" then wh.en = "what time"; wh.prep = nil end
        elseif which(kn) then wh.en = which(kn); wh.det = p + 1
        else wh.en = (kn == "kym" or kn == "kom" or Q.WHO[kn]) and "who" or "what" end
        p = p + 2
    end
    if wh and not ask and not first then return Q.why("indirect") end
    if wh and (wh.k == "kto" or wh.k == "kdo") then return Q.why("kto") end
    if p > b then return false end
    -- the verb
    local vi, amb, inf, refl, reflEn
    -- "vrati sa", "bojis sa": the verb with sa / se has a meaning of its own
    for m = p, b do
        local x = toks[m].key
        if x == "sa" or x == "se" and not (toks[m + 1] and m < b and Q.CL[toks[m + 1].key] and pair.phrases["se " .. toks[m + 1].key]) then
            if refl then return Q.why("two sa") end
            refl = m
        end
    end
    if refl then
        for m = p, b do
            local x = toks[m].key
            if type(VK(pair, toks[m])) == "number" or VK(pair, toks[m]) == "past" then
                local e = pair.phrases["sa " .. x] or pair.phrases[x .. " sa"] or pair.phrases["se " .. x] or pair.phrases[x .. " se"]
                local i = Q.verbInfo(pair, toks[m])
                if type(e) == "string" and e ~= "" then reflEn = e; vi = m
                elseif i and Q.SAOK[i.base] then reflEn = false; vi = m end
            end
        end
        if not vi then return Q.why("stop sa") end
        if reflEn and not Q.verbInfo(pair, toks[vi], reflEn) then return Q.why("sa verb") end
        vi = nil
    end
    for m = p, b do
        local t = toks[m]
        local x = t.key
        if Q.STOP[x] and not (refl and m == refl) and m ~= by then return Q.why("stop " .. x) end
        if Q.BE3[x] and not (x == "je" and vi) or Q.WILL[x] then
            if vi and not amb then return Q.why("two verbs") end
            vi = m; amb = false
        elseif INF(pair, t) and not L.sk.anim[x] and not L.cs.anim[x] then
            if inf then return Q.why("two inf") end
            inf = m
        elseif Q.verbInfo(pair, t) then
            local acc = strfind(strsub(t.orig or "", -2), "[\194-\197][\128-\191]")
            local am = (x == "ma" or (L.sk.n[x] or L.cs.n[x])) and not acc
            if not vi or (amb and not am) then vi = m; amb = am
            elseif am then -- a noun or "me"
            else return Q.why("two verbs " .. x) end
        end
    end
    -- "kde hra tvoj brat?" typed without the accent: plays
    if not vi and wh and not wh.det and toks[p].key == "hra" and p < b then vi = p end
    -- byt as the only verb: som / si / sme / ste
    local v, who
    if not vi then
        for m = p, b do
            local x = toks[m].key
            if COND_AUX[x] then vi = m end
        end
        if not vi then return Q.why("no verb") end
        v = { be = Q.BEP[COND_AUX[toks[vi].key]], i = vi, key = toks[vi].key, kind = 1 }
        who = COND_AUX[toks[vi].key]
        if not (wh and (wh.prep or wh.det) and vi) then return Q.why("copula 1/2") end
        if toks[vi - 1].key == "nie" then return Q.why("nie som") end
    else
        local x = toks[vi].key
        if Q.WILL[x] then
            v = { tense = "fut", neg = strsub(x, 1, 2) == "ne" or nil, kind = 3, willbe = not inf }
            who = Q.WILL[x] ~= "" and Q.WILL[x] or nil
            if x == "budu" or x == "nebudu" then
                local _, _, o = strfind(toks[vi].orig or "", "(..)$")
                if pair.czLine and o ~= "\195\186" then who = "i" end
                if who == "they" then v.kind = 6; who = nil end
            end
            if inf then
                local e = tokEnglish(pair, toks[inf])
                if type(e) ~= "string" then return Q.why("inf?") end
                v.base = strgsub(e, "^to ", ""); v.used = inf; inf = nil
            end
        elseif Q.BE3[x] then
            v = { be = Q.BE3[x], kind = (Q.BE3[x] == "are" or strfind(Q.BE3[x], "^were") or Q.BE3[x] == "aren't") and 6 or 3 }
            if strfind(x, "l[aoiy]?$") then
                v.kind = "past"
                for m = p, b do if COND_AUX[toks[m].key] then return Q.why("was + aux") end end
            end
            if inf then return Q.why("be + inf") end
        else
            v = Q.verbInfo(pair, toks[vi], reflEn or nil)
            if reflEn and v.tense == "past" and not v.neg then v.word = reflEn end
            if type(v.kind) == "number" then who = Q.PERS[v.kind]; if v.kind == 6 then who = nil end end
        end
        v.key = x; v.i = vi
    end
    if by then
        if v.kind ~= "past" or v.refl or not v.base then return Q.why("by") end
        if v.tense == "past" then
            if v.base == "have" and inf then v.base = "should"
            else
                if inf then return Q.why("by + inf") end
                inf = nil; v.inf = strgsub(v.base, "^to ", ""); v.base = "would"; v.used = by
            end
            v.tense = "mod"; v.word = nil
        end
        v.would = true
        if toks[by].key == "bych" then who = "i" elseif toks[by].key == "bys" then who = "you" end
    end
    -- "mám počkať?" = should I wait, "nemáš tam chodiť" = you shouldn't go there
    if v.base == "have" and inf and v.tense == "pres" and (v.neg or wh or ask) then v.base = "should"; v.tense = "mod"; v.prog = nil end
    pair.orderAsk = (wh or ask) and true or false
    -- the rest of the words
    local groups, clit, time, loc, mid, pps = {}, {}, {}, {}, {}, {}
    local late, whnoun, aux
    local tail = {}
    local m = p
    -- "ake staty mas"
    if wh and wh.det and not (Q.BE3[toks[m].key] and not wh.prep) and m ~= vi then
        local g = Q.nounGroup(pair, toks, m, vi > m and vi - 1 or b)
        if g and not g.prep and not g.det then whnoun = g; m = g.b + 1 end
    end
    while m <= b do
        local t = toks[m]
        local x = t.key
        if m == vi or m == v.used or m == refl or m == by then m = m + 1
        -- 0.8.42: "ako ja", "nez vcera": the rest is compared, it stays last
        elseif (x == "ako" or x == "jako" or x == "nez" or strfind(x or "", "^\2~")) and m > vi and m < b then v.rest = m; m = b + 1
        elseif (x == "velmi" or x == "moc" or x == "strasne" or x == "hrozne" or x == "fakt" or x == "dost" or x == "celkom" or x == "docela") and toks[m + 1] and m < b and Q.ADVT[toks[m + 1].key] then
            setKey(pair, t, x == "dost" and "pretty" or (x == "fakt" and "really") or (x == "celkom" or x == "docela") and "quite" or "very")
            setKey(pair, toks[m + 1], Q.ADVT[toks[m + 1].key]); tinsert(loc, m); tinsert(loc, m + 1); v.adv = true; m = m + 2
        elseif (x == "velmi" or x == "moc" or x == "strasne" or x == "hrozne") and not (toks[m + 1] and m < b and (Q.adjish(pair, toks[m + 1]) or Q.nounish(pair, toks[m + 1]))) then
            v.tail = (x == "velmi" or x == "moc") and "very much" or "terribly"; m = m + 1
        elseif x == "skoro" and m == vi - 1 and v.tense == "past" then tinsert(mid, "almost"); m = m + 1
        elseif x == "predtym" or x == "predtim" then setKey(pair, t, "before"); tinsert(time, m); m = m + 1
        elseif m == inf then m = m + 1
        elseif COND_AUX[x] and v.kind == "past" and not (x == "si" and aux) then
            if x == "si" and pair.czLine and strlower(t.orig or "") == "si" then -- for oneself
            else aux = m; who = COND_AUX[x] end
            m = m + 1
        elseif x == "si" then m = m + 1
        elseif Q.TIME[x] then tinsert(time, m); m = m + 1
        elseif Q.ADVT[x] and m > vi and not Q.nounGroup(pair, toks, m, b) then setKey(pair, t, Q.ADVT[x]); tinsert(loc, m); m = m + 1
        elseif Q.LOC[x] and not (x == "tu" and Q.nounGroup(pair, toks, m, b)) then tinsert(loc, m); m = m + 1
        elseif Q.PLEASE[x] then v.please = true; m = m + 1
        elseif x == "uz" then v.uz = true; m = m + 1
        elseif x == "este" or x == "jeste" then
            if m == vi - 1 or v.neg then v.este = true else return Q.why("este") end
            m = m + 1
        elseif x == "tiez" or x == "taky" or x == "take" then v.too = true; m = m + 1
        elseif Q.MID[x] then tinsert(mid, Q.MID[x]); m = m + 1
        elseif Q.SPRON[x] and not (x == "ty" and Q.nounGroup(pair, toks, m, b)) then
            if who and who ~= Q.SPRON[x] then return Q.why("pronoun") end
            who = Q.SPRON[x]; m = m + 1
        elseif Q.SKIP[x] and m == a then m = m + 1
        else
            local g = Q.nounGroup(pair, toks, m, (m < vi and vi - 1) or b)
            -- "ma" / "ta" before a noun they do not belong to
            if g and g.deti == g.a and Q.CL[toks[g.a].key] and not g.prep and not toks[g.a].det and strfind(" ti ta nas vas ich jej to ", " " .. toks[g.a].key .. " ", 1, true) then
                local dk, h = toks[g.a].key, toks[g.head]
                local fem = strfind(h.key, "a$") and not Q.isPlural(pair, g, toks)
                local o = strlower(toks[g.a].orig or "")
                if (dk == "nas" or dk == "vas") and strfind(o, "\195\161s$") and g.a > vi then g = nil
                elseif (dk == "ti" and not (Q.isPlural(pair, g, toks) and not (g.adj))) or (dk == "ta" and not fem) or dk == "ich" or dk == "jej"
                   or ((dk == "nas" or dk == "vas") and (v.base or "") ~= "" and v.base ~= "have" and not Q.INTR[v.base] and g.a < vi) or dk == "to" and not strfind(h.key, "[oe]$") then g = nil end
            end
            if g then
                local he = g.head and Q.headEnglish(pair, toks[g.head])
                if type(he) == "string" and not g.prep and strfind(" day days hour hours minute minutes week weeks month months year years ", " " .. strgsub(he, "^an? ", "") .. " ", 1, true)
                   and (g.det and (isNumber(g.det) or strfind(" dva dve tri styri ctyri pat par vela jeden jednu jednu ", " " .. g.det .. " ", 1, true)) or strfind(toks[g.head].key, "[uo]$") or strfind(toks[g.head].key, "en$")) then
                    if g.adj or not g.det and not v.uz then return Q.why("duration") end
                    if v.dur or wh and Q.WHAT[wh.k] then return Q.why("two durations") end
                    v.dur = g; if g.a < vi then v.front = true end
                elseif g.pron or g.prep then tinsert(pps, g) else tinsert(groups, g) end
                m = g.b + 1
            elseif Q.CL[x] and x ~= "je" then
                if m < vi and strfind(" teba tebe mna mne ", " " .. x .. " ", 1, true) then v.front = true end
                tinsert(clit, m); m = m + 1
            elseif v.be and wh and x == "dalsi" and m == b then setKey(pair, t, "next"); Q.keepEdit = m; return Q.why("next")
            -- 0.8.42: "už mám lepší" = I already have a better one
            elseif m == b and m > vi and (t.cmp or Q.adjish(pair, t) or strfind(x, "[sj]s?i$") and type(tokEnglish(pair, t)) == "string" and not VK(pair, t)) and not Q.ADVT[x] and strfind(x, "[yiuea]$") and v.base == "have" and tgetn(groups) == 0 then
                local e = strgsub(tostring(tokEnglish(pair, t)), "^the ", "")
                setKey(pair, t, article(e) .. " " .. e .. " one"); tinsert(loc, 1, m); v.adv = true; m = m + 1
            else return Q.why("word " .. x) end
        end
    end
    -- 0.8.42: "za chvíľu to začína": the thing starts, "it" is no object
    if not who and tgetn(groups) == 0 and (not v.inf or v.would) and not inf and (v.kind == 3 or v.kind == "past" and strfind(v.key, "lo$")) and v.base and Q.INTR[splitFirst(v.inf or v.base)] and not wh then
        for i = 1, tgetn(clit) do if toks[clit[i]].key == "to" then tremove(clit, i); who = "it"; v.adv = true; break end end
    end
    if inf then
        local e = tokEnglish(pair, toks[inf])
        if type(e) ~= "string" or not v.base then return Q.why("inf") end
        if v.base == "go" and v.prog then e = "to " .. strgsub(e, "^to ", "") end
        v.inf = strgsub(e, "^to ", "")
        if v.base == "know" then v.base = "can"; v.tense = v.tense == "pres" and "mod" or v.tense; v.prog = nil; if v.tense ~= "mod" then return Q.why("know past") end end
        if not (v.tense == "mod" or strfind(" have to want need try like go start stop come forget plan ", " " .. v.base .. " ", 1, true)) then return Q.why("inf after " .. v.base) end
    elseif v.tense == "mod" then return Q.why("modal alone") end
    if v.kind == "past" and not who and strfind(v.key, "l[iy]$") == nil then v.third = true end
    -- the noun that belongs to the question word: "aku mas zbran", "v akej si guilde"
    if wh and wh.det and not whnoun and not (v.be and not wh.prep) then
        for i = 1, tgetn(groups) do
            local g = groups[i]
            if not g.det and g.a > vi and not whnoun then whnoun = g; tremove(groups, i); break end
        end
        local u = whnoun and whnoun.a > vi and groups[1]
        if u and not u.det and u.a == whnoun.b + 1 and (tokEnglish(pair, toks[whnoun.head]) or toks[whnoun.head].key) == toks[whnoun.head].key then
            whnoun.b = u.b; whnoun.head = u.head; tremove(groups, 1)
        end
        if not whnoun and wh.en ~= "many" then return Q.why("which what") end
    end
    for i = 1, tgetn(clit) do
        local x = toks[clit[i]].key
        if Q.DAT[x] then v.dat = true elseif x ~= "to" and x ~= "toto" then v.acc = true end
        if (x == "to" or x == "toto") and tgetn(clit) > 1 and not who and tgetn(groups) == 0 and not wh then return Q.why("to + clitic") end
    end
    -- two nouns side by side before the verb: one is a part of the other
    for i = 2, tgetn(groups) do if groups[i].b < vi and groups[i].a == groups[i - 1].b + 1 then return Q.why("side by side") end end
    -- a hand phrase around the verb ("mi spadol internet") wins
    for i = a, b - 1 do
        for j = i + 1, (i + 5 < b and i + 5 or b) do
            if i <= vi and j >= vi and pair.phrases[wordsKey(toks, i, j)] then
                local nouns = j - i >= 2
                for x = 1, tgetn(groups) do if groups[x].head >= i and groups[x].head <= j then nouns = true end end
                local f = pps[1]
                if nouns and f and f.a == a and f.b == i - 1 and j == b and not wh and not ask then
                    -- "na questy nemam cas" = I don't have time for quests
                    if strfind(wordsKey(toks, i, j), " cas$") and f.prep == "na" then setKey(pair, toks[a], "for") end
                    local list = {}
                    for x = i, b do tinsert(list, toks[x]) end
                    for x = a, i - 1 do tinsert(list, toks[x]) end
                    CT.relay(toks, a, b, list)
                    return b - a + 1
                end
                if nouns then return Q.why("phrase " .. wordsKey(toks, i, j)) end
            end
        end
    end
    v.refl = refl
    v.what = wh and not wh.prep and (wh.k == "co" or whnoun)
    -- "mobky sa respawnuju": without its accent -uju could be the Czech "I"
    if who == "i" and v.kind == 1 and strfind(v.key, "ju$") then
        for i = 1, tgetn(groups) do if groups[i].a < vi and Q.isPlural(pair, groups[i], toks) and not groups[i].prep and refl then who = nil; v.kind = 6 end end
    end
    -- who does it
    local subj, best, second = nil, -99, -99
    if not who then
        for i = 1, tgetn(groups) do
            local s = Q.subjScore(pair, groups[i], toks, v, wh or ask)
            if CT.ORDERDEBUG then Q.why("  score " .. toks[groups[i].head].key .. " " .. s) end
            if s > best then second = best; best = s; subj = i elseif s > second then second = s end
        end
        if best <= -1.5 then subj = nil end
        if subj and best - second < 0.5 then return Q.why("tie") end
        if whnoun and not wh.prep then
            v.what = nil
            local s = Q.subjScore(pair, whnoun, toks, v, nil)
            -- "ktory boss dropuje": the asked thing is the subject
            if not subj and s > -1.5 then return Q.why("wh subject") end
        end
        if subj then subj = tremove(groups, subj) end
    end
    if subj then for i = 1, tgetn(groups) do if Q.NOBODY[toks[groups[i].head].key] then return Q.why("nobody obj") end end end
    local n = tgetn(groups)
    if n > 1 then return Q.why("objects") end
    -- does it need any change?
    if not wh and not ask then
        local moved = v.front or v.too or v.would or v.tail or v.adv or v.base == "should"
        for i = 1, n do if groups[i].a < vi then moved = true end end
        for i = 1, tgetn(pps) do if pps[i].a < vi and not (subj and pps[i].a > subj.a) and (who or subj and subj.a > vi or toks[pps[i].a + 1].key == "tebou" or pps[i].pron) then moved = true end end
        if subj and subj.a > vi then moved = true end
        -- 0.8.42: "dnes to už nestihnem", "nepoznám tu nikoho"
        for i = 1, tgetn(clit) do
            if clit[i] < vi - 1 and (tgetn(time) > 0 or v.uz) and who then moved = true end
            for j = 1, tgetn(loc) do if loc[j] > vi and clit[i] > loc[j] then moved = true end end
        end
        if v.be then return Q.why("copula statement") end
        if v.willbe then return Q.why("will be statement") end
        if not moved and v.key == "hra" and subj and subj.b < vi and tokEnglish(pair, toks[subj.head]) then
            Q.keepEdit = vi; setKey(pair, toks[vi], (v.prog and "is playing" or "plays") .. (toks[vi + 1] and tokEnglish(pair, toks[vi + 1]) == "well" and vi + 1 == b and " well" or ""))
            if strfind(toks[vi].key, " well$") then toks[vi + 1].key = "\3w:"; toks[vi + 1].acc = nil; Q.keepEdit = vi + 0.5 end
        end
        -- "nas healer ma zly gear": our healer, though the order is right
        if not moved and not Q.keepEdit and subj and subj.b < vi and Q.OURS[subj.det or ""] and strfind(" nas vas ", " " .. subj.det .. " ", 1, true) then
            Q.keepEdit = subj.deti; setKey(pair, toks[subj.deti], Q.OURS[subj.det])
        end
        if not moved then return Q.why("order is fine") end
        -- "dropol mec": an intransitive verb first is told by other steps
        if vi == a and b == vi + 1 and not Q.NOBODY[toks[b].key] and not subj then return Q.why("short") end
    elseif not wh then
        -- yes / no question: only a named subject needs the work
        if not subj and not v.would and v.base ~= "should" and not (n > 0 and (groups[1].a < vi or v.uz and v.tense == "past")) then return Q.why("plain question") end
        if v.be and tgetn(pps) + tgetn(loc) + n == 0 then return Q.why("be question") end
    end
    -- pronouns: what they are to the verb
    local base = v.inf or v.base
    local dat, acc, poss, exper
    for i = 1, tgetn(clit) do
        local x = toks[clit[i]].key
        local e = Q.CL[x]
        local hasObj = n > 0 or whnoun and not wh.prep or wh and (Q.WHAT[wh.k] and not wh.prep) or acc
        if x == "ho" and base and strfind(" sell buy have use drop craft open finish want see find loot give send get make cook ", " " .. base .. " ", 1, true) then e = "it" end
        if x == "ju" and base and strfind(" sell buy have use drop craft open finish want find loot give send get make cook ", " " .. base .. " ", 1, true) then e = "it" end
        if x == "to" or x == "toto" then
            if acc then return Q.why("two acc") end
            acc = e
        elseif Q.DAT[x] and not (Q.ACC[x] and not hasObj) or x == "jej" then
            if dat then return Q.why("two dat") end
            dat = e
        else
            if acc then return Q.why("two acc") end
            acc = e
        end
    end
    if dat then
        if base == "miss" and not v.inf then
            -- "chyba nam healer" = we're missing a healer
            if subj or whnoun or wh then
                exper = true
                if subj then tinsert(groups, subj); subj = nil; n = n + 1 end
                who = ({ me = "i", you = "you", him = "he", her = "she", us = "we", them = "they" })[dat]
                dat = nil; v.kind = 1; v.prog = v.tense == "pres"
            else return Q.why("miss") end
        elseif base == "fall" and subj and Q.headEnglish(pair, toks[subj.head]) == "internet" then
            v.base = "go down"; v.word = "went down"; poss = Q.POSS[dat]; dat = nil
        elseif base and Q.OWN[splitFirst(base)] then
            if subj and not subj.det and not isPlaceholder(toks[subj.head].key) then poss = Q.POSS[dat]; dat = nil else return Q.why("own") end
        elseif base == "drop" or base == "fall" then return Q.why("dropped for")
        elseif not base then return Q.why("dat be") end
    end
    -- say -> tell somebody / talk about
    if v.base == "say" and not v.inf then
        if dat then v.base = "tell"; v.word = "told"; v.prog = v.tense == "pres"
        elseif wh and wh.prep == "o" then v.base = "talk"; v.word = "talked" end
        for i = 1, tgetn(pps) do if (pps[i].prep == "o" or pps[i].prep == "s" or pps[i].prep == "so") and not dat then v.base = "talk"; v.word = "talked" end end
    end
    base = v.inf or v.base
    if v.base == "say" and wh and wh.prep then return Q.why("say prep") end
    -- "co hovoris na ten server" = what do you think about
    if wh and wh.k == "co" and v.base == "say" and pps[1] and pps[1].prep == "na" and not pps[1].pron then
        v.base = "think"; v.word = "thought"; v.prog = nil; setKey(pair, toks[pps[1].a], "about")
    end
    -- no subject at all
    local sj, plural
    if who then sj = who
    elseif subj then plural = Q.isPlural(pair, subj, toks) and not Q.NOBODY[toks[subj.head].key]
    elseif v.be or v.willbe then return Q.why("be without subject")
    elseif wh and wh.k == "co" and base and Q.INTR[splitFirst(base)] then return Q.why("what subject")
    elseif v.kind == 6 or v.kind == "past" and strfind(v.key, "l[iy]$") then sj = "they"
    elseif v.kind == "past" then sj = pastGender(v.key); if sj == "it" then return Q.why("it") end
    else sj = "he" end
    if wh and wh.k == "co" and (n > 0 or acc) then return Q.why("what + object") end
    if sj and not who and not wh and not ask and acc == "it" then return Q.why("to subject?") end
    -- "nikto nehealuje", "nic nemam"
    if subj and Q.NOBODY[toks[subj.head].key] == "nobody" then
        if v.neg and v.tense == "past" then v.word = enPast(v.base) end
        v.neg = nil; if v.be then return Q.why("nobody be") end end
    if n > 0 and toks[groups[1].head].key == "nic" then
        if v.neg then setKey(pair, toks[groups[1].head], "anything"); groups[1].any = true else return Q.why("nic") end
    end
    if whnoun and strfind(wh.k, "ej$") then
        local t = toks[whnoun.head]
        local e = Q.singular(pair, tokEnglish(pair, t))
        if e then setKey(pair, t, e) end
    end
    -- "ten boss ma vzdy zabije" = always kills
    if v.tense == "fut" and v.base and not Q.WILL[v.key] and tgetn(mid) > 0 and (mid[1] == "always" or mid[1] == "often") then v.tense = "pres"; v.prog = nil end
    if v.tense == "pres" and tgetn(mid) > 0 and (mid[1] == "always" or mid[1] == "often") then v.prog = nil end
    -- together
    local list = {}
    local function put(s) if s and s ~= "" then tinsert(list, Q.newTok(pair, s, cl)) end end
    local function putSubj() if sj then put(sj) else Q.emitGroup(pair, toks, subj, list, true, poss) end end
    local question = wh or ask
    for i = a, lead - 1 do tinsert(list, toks[i]) end
    -- times at the front of a statement stay there
    local front = {}
    if not question then
        for i = 1, tgetn(time) do if time[i] == a + i - 1 then front[time[i]] = true; tinsert(list, toks[time[i]]) end end
    end
    if v.este and v.neg then v.tail = "yet"; v.este = nil elseif v.este then v.pre = "still" end
    if v.uz then
        if v.neg then v.tail = "anymore" elseif question and v.tense == "past" then v.tail = "yet"
        elseif v.tense == "fut" then v.tail = nil else v.pre = "already" end
    end
    if wh then
        local en = wh.en
        if en == "many" then
            en = "how much"
            if whnoun then
                local e = Q.headEnglish(pair, toks[whnoun.head])
                local _, _, last = strfind(type(e) == "string" and e or "x", "(%a+)$")
                if type(e) ~= "string" then last = toks[whnoun.head].key end
                if not Q.MASS[strlower(last or "x")] and (type(e) ~= "string" or Q.isPlural(pair, whnoun, toks) or englishSets(pair).noun[last]) then
                    en = "how many"
                    if englishSets(pair).noun[last] and not englishSets(pair).plural[last] and not GR.IRREG_PL[last] and type(e) == "string" then setKey(pair, toks[whnoun.head], CT.enPlural(e)) end
                end
            end
        end
        put(en)
        if whnoun then for i = whnoun.a, whnoun.b do tinsert(list, toks[i]) end end
    end
    local plurS = plural or sj == "they" or sj == "we" or sj == "you"
    local bew = sj == "i" and "am" or plurS and "are" or "is"
    local neg = v.neg
    local midw = tconcat(mid, " ")
    if v.pre then midw = midw == "" and v.pre or v.pre .. " " .. midw end
    -- "how long have you been playing"
    if wh and wh.en == "how long" and v.tense == "pres" and not v.neg then midw = strgsub(midw, "already", "") end
    local dur = wh and wh.en == "how long" and v.tense == "pres" and not v.inf and v.base
    if v.be then
        local w = v.be
        if w == "is" and plural then w = "are" end
        put(w); putSubj(); put(midw)
        for i = 1, n do Q.emitGroup(pair, toks, groups[i], list, false) end
    elseif question then
        local X
        if v.willbe then
            local after = subj and pps[1] and pps[1].a == subj.b + 1
            local hd = subj and Q.headEnglish(pair, toks[subj.head]) or subj and toks[subj.head].key
            if subj and (Q.ROLE[hd] or Q.KIN[hd] or isPlaceholder(toks[subj.head].key) or subj.det or strfind(toks[subj.head].orig or "", "^%u")) then after = "who" end
            if (not wh and after ~= "who" or after == true and wh.k ~= "co") and subj and not sj then
                -- "bude zajtra raid?" = will there be a raid tomorrow
                put(neg and "won't there be" or "will there be")
                if not subj.det and not Q.isPlural(pair, subj, toks) and not GR.UNCOUNT[tostring(Q.headEnglish(pair, toks[subj.head]))] then
                    put(article(tostring(Q.headEnglish(pair, toks[subj.adj or subj.head]) or "x"))) end
                Q.emitGroup(pair, toks, subj, list, false)
            else put(neg and "won't" or "will"); putSubj(); put(midw); put("be"); for i = 1, n do Q.emitGroup(pair, toks, groups[i], list, false) end end
        else
            local main = v.base
            if v.tense == "fut" then X = neg and "won't" or "will"
            elseif v.tense == "past" then X = neg and "didn't" or "did"
            elseif v.tense == "mod" then X = neg and (({ can = "can't", must = "mustn't", could = "couldn't", should = "shouldn't", would = "wouldn't" })[v.base]) or v.base; main = nil
            elseif dur then X = plurS and "have" or sj == "i" and "have" or "has"; main = "been " .. Q.ingOf(v.base)
                if v.base == "have" or v.base == "know" or v.base == "be" then return Q.why("dur") end
            elseif v.prog then X = neg and (bew == "am" and "aren't" or bew .. "n't") or bew; main = Q.ingOf(v.base)
            else X = (plurS or sj == "i") and "do" or "does"; if neg then X = X .. "n't" end end
            -- "čomu si sa divil?": were you surprised, not "did you be"
            local _, _, st = strfind(main or "", "^be (%a+.*)$")
            if st and v.tense == "past" then X = (plurS and "were" or "was") .. (neg and "n't" or ""); main = st end
            put(X); putSubj(); put(midw); put(main)
            if v.inf then put(((v.tense == "mod" or v.base and strfind(v.base, " to$")) and "" or "to ") .. v.inf) end
        end
    else
        putSubj()
        local modal = v.tense == "mod"
        if v.tense == "fut" then
            if sj and sj ~= "he" and sj ~= "she" or sj then
                if neg then put("won't") else list[tgetn(list)] = Q.newTok(pair, sj .. "'ll", cl) end
            else put(neg and "won't" or "will") end
            put(midw); put(v.base)
        elseif v.tense == "past" then
            if neg then put("didn't"); put(midw); put(v.base) else put(midw); put(v.word) end
        elseif modal then put(neg and (({ can = "can't", must = "mustn't", could = "couldn't", should = "shouldn't", would = "wouldn't" })[v.base]) or v.base); put(midw)
        elseif v.dur and v.uz and not neg and not v.inf and not Q.STATIVE[v.base] then
            local h = (plurS or sj == "i") and "have" or "has"
            if sj then list[tgetn(list)] = Q.newTok(pair, sj .. (h == "have" and "'ve" or "'s"), cl) else put(h) end
            put("been " .. Q.ingOf(v.base))
        elseif v.prog then
            if sj then list[tgetn(list)] = Q.newTok(pair, sj .. (bew == "am" and "'m" or bew == "are" and "'re" or "'s"), cl); if neg then put("not") end
            else put(neg and bew .. "n't" or bew) end
            put(midw); put(Q.ingOf(v.base))
        else
            local third = not (plurS or sj == "i")
            if neg then put(third and "doesn't" or "don't"); put(midw); put(v.base)
            else put(midw); put(third and en3(v.base) or v.base) end
        end
        if v.inf then put(((modal or strfind(v.base, " to$")) and "" or "to ") .. v.inf) end
    end
    if v.rest then for x = v.rest, b do tinsert(tail, toks[x]) end end
    -- what comes after the verb
    local ditr = base and Q.DITR[splitFirst(base)]
    if dat and not acc and n > 0 and base == "return" then
        for i = 1, n do Q.emitGroup(pair, toks, groups[i], list, true) end
        put("to " .. dat); dat = nil; n = 0
    end
    if dat and not acc and (ditr or Q.PLAINDAT[splitFirst(base)]) then put(dat); dat = nil end
    if acc then
        put(acc)
        if dat then put((strfind(" buy make find craft bring cook open farm ", " " .. splitFirst(base) .. " ", 1, true) and "for " or "to ") .. dat); dat = nil end
    end
    if not v.be and not v.willbe then for i = 1, n do Q.emitGroup(pair, toks, groups[i], list, groups[i].a < vi and v.base ~= "need" and v.base ~= "look for" and v.base ~= "miss") end end
    if dat then put((Q.INTR[splitFirst(base)] and "to " or "for ") .. dat) end
    for i = 1, tgetn(loc) do tinsert(list, toks[loc[i]]) end
    -- the question's preposition goes last
    if wh and wh.prep then
        local pr = base and Q.VPREP[splitFirst(base) .. " " .. (wh.prep == "so" and "s" or wh.prep)] or Q.WPREP[wh.prep]
        if (wh.prep == "na" or wh.prep == "za") and wh.k == "co" and not (base and Q.VPREP[splitFirst(base) .. " " .. wh.prep]) then return Q.why("na co") end
        wh.strand = pr
    elseif wh and (wh.dat or wh.k == "komu") and not (base and Q.PLAINDAT[splitFirst(base)] and base ~= "write") then wh.strand = "to" end
    if wh and wh.strand and tgetn(pps) == 0 then
        put(wh.strand)
    end
    for i = 1, tgetn(pps) do
        local g = pps[i]
        if g.day and (g.prep == "v" or g.prep == "ve" or g.prep == "vo") then
            local e = strgsub(tostring(Q.headEnglish(pair, toks[g.head])), "^on ", "")
            if toks[g.head].key == "stredu" then e = "wednesday" end   -- 0.8.41: alone it is "middle"
            setKey(pair, toks[g.a], "on"); setKey(pair, toks[g.head], strupper(strsub(e, 1, 1)) .. strsub(e, 2))
        end
        local w = base and g.prep and Q.VPREP[splitFirst(base) .. " " .. g.prep]
        if w and pair.phrases[wordsKey(toks, g.a, g.a + 1)] and w == "" and not g.pron and g.b == g.a + 1 then
            local e = strgsub(tostring(Q.headEnglish(pair, toks[g.head])), "^the ", "")
            setKey(pair, toks[g.head], "the " .. (strfind(toks[g.head].key, "y$") and Q.singular(pair, e) or e))
        end
        if w and (w == "" or g.pron or g.b == g.a + 1 and not pair.phrases[wordsKey(toks, g.a, g.b)]) then setKey(pair, toks[g.a], w) end
        if w == "" and g.head and strfind(toks[g.head].key, "y$") then
            local one = Q.singular(pair, tokEnglish(pair, toks[g.head]))
            if one then setKey(pair, toks[g.head], one) end
        end
        for x = g.a, g.b do tinsert(list, toks[x]) end
    end
    if v.dur then
        put("for")
        if v.dur.deti == nil and not v.dur.adj then local e = strgsub(tostring(Q.headEnglish(pair, toks[v.dur.head])), "^an? ", ""); put(article(e)); setKey(pair, toks[v.dur.head], e) end
        for x = v.dur.a, v.dur.b do tinsert(list, toks[x]) end
    end
    if wh and wh.strand and tgetn(pps) > 0 then put(wh.strand) end
    if v.please then tinsert(time, "please") end
    if v.too then put("too") end
    if v.tail then put(v.tail) end
    for i = 1, tgetn(time) do if time[i] == "please" then put("please") elseif not front[time[i]] then tinsert(list, toks[time[i]]) end end
    for i = 1, tgetn(tail) do tinsert(list, tail[i]) end
    if CT.ORDERDEBUG then Q.why("ok") end
    CT.relay(toks, a, b, list)
    toks.ordered = true
    return tgetn(list)
end

-- CT.markTwins has read the small words with two meanings: the clause is
-- taken apart with what it found (ma = has, ty = those ...). Returns the new
-- end of the clause.
function Q.untwin(pair, toks, a, b)
    -- "kde ma guilda banku" was already made "does ... have"
    for m = b, a, -1 do
        if toks[m].twin == "ctx" and tokEnglish(pair, toks[m]) == "have" then
            for i = a, m do
                if toks[i].twin == "ma" and tokEnglish(pair, toks[i]) == "does" then
                    setKey(pair, toks[i], "has", 3); tremove(toks, m); b = b - 1
                    break
                end
            end
            break
        end
    end
    for m = a, b do
        local t = toks[m]
        local k, e = t.twin, tokEnglish(pair, t)
        if k and k ~= "ctx" and type(e) == "string" and strfind(t.key, "^\3w:") then
            if k == "ma" and e == "has" then t.key = k; t.orig = "m\195\161"
            elseif k == "hra" and e == "plays" then t.key = k; t.orig = "hr\195\161"
            elseif (k == "nas" or k == "vas") and (e == "our" or e == "your") then t.key = k; t.nov = true; t.orig = k == "nas" and "n\195\161\197\161" or "v\195\161\197\161"
            elseif e == "that" and k ~= "co" or e == "those" or e == "their" then t.key = k; t.nov = true; t.det = true
            elseif k == "ze" and e == "from" then t.key = "z"
            elseif k == "se" and e == "with" then t.key = "s"
            elseif k == "pod" and e == "under" or k == "este" and e == "still" then t.key = k; t.nov = true
            elseif strlen(k) > 3 and k ~= "malo" and (englishSets(pair).noun[e] or englishSets(pair).plural[e]) then t.key = k; t.nov = true end
        end
    end
    return b
end
CT.orderKeep = {}
function CT.markClauses(pair, toks)
    local n = tgetn(toks)
    if n < 2 or n > 24 or not pair.englishGrammar or CT.plainRetry then return end
    local keep = {}
    for i = 1, n do keep[i] = { toks[i].phrase, toks[i].typo } end
    CT.tplLits = nil
    local tpl = tryTemplates(pair, toks)
    for i = 1, n do toks[i].phrase, toks[i].typo = keep[i][1], keep[i][2] end
    -- proof of the language comes from the words as typed
    local asked = false
    for i = 1, n do if Q.WHERE[toks[i].key] or Q.WHAT[toks[i].key] then asked = true end end
    if not hasEvidence(pair, toks) and not (asked and pair.sepAsk) then return end
    for i = 1, n do toks[i].phrase, toks[i].typo = keep[i][1], keep[i][2] end
    if tpl then if CT.ORDERDEBUG then Q.why("template " .. tostring(tpl)) end return end
    pair.orderHabit, pair.orderNow = false, false
    if strfind(pair.lineText or "", "asu na .as") then pair.orderHabit = true end   -- z casu na cas
    for i = 1, n do if strfind(" dnes dneska teraz ted prave ", " " .. toks[i].key .. " ", 1, true) then pair.orderNow = true end end
    -- "v guilde sa nieco deje": the place goes last
    for m = 3, n do
        local e = strfind(toks[m].key, "^\3w:") and tokEnglish(pair, toks[m])
        if type(e) == "string" and (strfind(e, " going on$") or strfind(e, " happening$")) and not strfind(e, "^what") and not pair.sepAsk then
            local x = m - 1
            while x > 1 and tokEnglish(pair, toks[x]) == "" do x = x - 1 end
            local g = Q.nounGroup(pair, toks, 1, x)
            if g and g.prep and g.b == x and strfind(" v vo ve na pri u ", " " .. g.prep .. " ", 1, true) then
                local t = tremove(toks, m)
                tinsert(toks, 1, t)
                return
            end
        end
    end
    for i = 1, n do if HABIT[toks[i].key] then pair.orderHabit = true end end
    local a = 1
    while a <= tgetn(toks) do
        local b = a
        local N = tgetn(toks)
        while b < N and not CLAUSE_W[toks[b + 1].key] do b = b + 1 end
        -- the clause word itself is not part of the clause
        local s = a
        if CLAUSE_W[toks[a].key] then s = a + 1 end
        -- "ze kdy ideme?" asks again: told by CT.markOrder
        if a == 1 and toks[1].key == "ze" and toks[2] and (Q.WHERE[toks[2].key] or Q.WHAT[toks[2].key]) then s = b + 1 end
        if strfind(" ked kdyz ak ", " " .. toks[a].key .. " ", 1, true) then s = b + 1 end
        local old, all = {}, {}
        local count = tgetn(toks)
        for i = 1, count do all[i] = toks[i] end
        for i = s, b do local t = toks[i]; old[i] = { t.key, t.acc, t.orig, t.nov } end
        Q.keepEdit = nil
        local e = s <= b and Q.untwin(pair, toks, s, b) or b
        local r = s <= b and Q.oneClause(pair, toks, s, e, s == 1 and not pair.prevVerb)
        -- not taken: the words are as they were
        if not r then
            local keep = Q.keepEdit and e == b and Q.keepEdit
            -- (tinsert, not toks[i] = ...: Lua 5.0 keeps the length on its own)
            for i = tgetn(toks), 1, -1 do tremove(toks, i) end
            for i = 1, count do tinsert(toks, all[i]) end
            for i = s, b do
                local t = toks[i]
                if not (keep and (i == keep or i == keep - 0.5 or i == keep + 0.5)) then t.key, t.acc, t.orig, t.nov = old[i][1], old[i][2], old[i][3], old[i][4] end
            end
        end
        if r then
            b = s + r - 1
            for i = s, b do if toks[i] then toks[i].ord = true end end   -- for CT.markSubject
        end
        a = b + 1
    end
end
end

-- A sentence whose verb has no subject gets one: "bez slova odišiel" =
-- without a word he left, "nechce ísť" = he doesn't want to go, "už odišli"
-- = they already left, "trvá to" = it takes. The past form tells he / she /
-- it / they; a present form is "he" unless the line says otherwise or the
-- verb is said of things. The pronoun is a token of its own (key "\3w:he";
-- guess = true when nothing on the line tells the gender), so a later step
-- can change it. Also "the" for a person in the dative (povedz tankovi =
-- tell the tank).
-- All of it is inside one function: Core.lua is at Lua's limit of 200 local
-- names, and W holds the word lists because a function may use only 32
-- outside names.
CT.getEN = englishSets
CT.lib = { strfind, strsub, gfind, tinsert, tgetn, PROG, PROG3, CLASS, ROLE }
function CT.initSubject()
local strfind, strsub, gfind, tinsert, tgetn, PROG, PROG3, CLASS, ROLE = CT.lib[1], CT.lib[2], CT.lib[3], CT.lib[4], CT.lib[5], CT.lib[6], CT.lib[7], CT.lib[8], CT.lib[9]
CT.lib = nil
local tremove, strlower, strgsub = table.remove, string.lower, string.gsub
local W = {}
W.PREP = keySet("v vo na do z zo ze od odo k ku ke o po pri pred s so za pre pro bez beze u nad pod cez skrz medzi mezi kvoli kvuli okolo vedla vedle podla podle proti mimo okrem krome namiesto misto")
for w in gfind("like at with to about of in for on", "%S+") do W.PREP["\3w:" .. w] = true end    -- set by CT.markSaSi
W.BREAK = keySet("ze a i ale aby ked kdyz lebo protoze pretoze nebo alebo ci jestli ak jak ako kde kam kedy kdy preco proc co kto kdo kolko kolik ktory ktora ktore ktori ktery kteri kterou ktoru ktoreho ktereho kym nez kdyby keby pokial pokud odkial odkud takze tak zatial zatim az")
W.BREAK["\2~like"], W.BREAK["\2~as"], W.BREAK["\2~as if"], W.BREAK["\2~just like"] = true, true, true, true   -- CT.likeWords
W.ADV = keySet("hned teraz ted potom zajtra dnes vcera rano vecer rychlo skoro neskoro pomaly sam sama sami spolu vonku doma domov tam tu tady hore dole znova zase opat")
W.SAME = keySet("mailbox npc offline online leader")
W.CLIT = keySet("mi ti mu jej im nam vam ho ju ich ma ta to nas vas me te ji")
W.WHO = keySet("kto kdo ktory ktora ktore ktori ktery kteri")
W.AND = keySet("a i alebo nebo")
-- object pronouns: with one of these the noun after the verb is the subject
W.ACC = keySet("ma ta me te ho ju ich nas vas")
-- small words that stay between the subject and the verb
W.MID = keySet("uz este jeste stale furt tiez taky take len jen iba prave vzdy nikdy casto nie asi urcite")
-- "to" and nouns next to these are the object: he doesn't know that
W.KNOWS = keySet("know understand want remember need believe have buy sell do say see hear get find forget learn play make like love hate read write kill take give try")
-- the noun after these is the subject: padol meč, prišiel healer
W.INTR = keySet("come arrive die drop fall leave return respawn spawn start begin end finish happen appear disappear crash sleep live run work go stand sit wait log help be remain stay break burn open close attack shine hurt matter look")
W.HUMAN = keySet("come arrive leave sleep live run work stand sit wait log help die attack return")
-- with "to" after these it is the object: vráti to = he will return it
W.TAKES = keySet("return leave drop break burn open close attack help finish")
W.IT = {}
for w in gfind("funguj trva stac zalez vad prs snez zavis plat znamen oplat respawn spawnu spawne dropuj dropn lagu lagn hrmi blysk hori horel zda bugn", "%S+") do tinsert(W.IT, w) end
-- with sa / se nobody in particular does it
W.NOBODY = keySet("da neda dalo nedalo ide nejde slo neslo jde hovori hovorilo rika rikalo vravi pise robi dela smie smi moze muze")
W.TIME = keySet("time week year day hour minute second month evening morning night today tomorrow yesterday weekend moment while noon afternoon home winter summer spring autumn monday tuesday wednesday thursday friday saturday sunday")
W.SHE = keySet("mother mom mum sister girl girlfriend wife woman daughter grandmother grandma aunt princess queen priestess witch lady")
W.FAMILY = keySet("mom mum mother dad father brother sister grandmother grandfather grandma grandpa wife husband son daughter uncle aunt")
W.FRIEND = keySet("friend mate buddy colleague classmate neighbour neighbor")
W.HAS_SUBJ = keySet("i you he she it we they i'm you're he's she's it's we're they're i'll you'll he'll she'll it'll we'll they'll there there's that that's this let let's so who what someone nobody everyone")
W.AUX = keySet("is isn't was wasn't were weren't are aren't has doesn't didn't will won't can can't could couldn't must mustn't should shouldn't may")

CT.LEAD_ADV = keySet("today yesterday tomorrow now then finally suddenly already unfortunately maybe apparently probably here there")
CT.NO_THE = keySet("mom mum mother dad father grandmother grandfather grandma grandpa god santa")
CT.FAM, CT.FRIENDS = W.FAMILY, W.FRIEND
CT.MARKS = keySet("skull moon star cross square triangle diamond circle x")
CT.PRON3 = keySet("he she it they")
CT.MIDV = keySet("already still also always never probably only just")
CT.AUXV = keySet("is isn't are aren't was wasn't were weren't will won't can can't could couldn't must")

-- "wants" -> "want"
local function verbS(w)
    if strfind(w, "ies$") then return strsub(w, 1, -4) .. "y" end
    if strfind(w, "[sxz]es$") or strfind(w, "[cs]hes$") or w == "goes" or w == "does" then return strsub(w, 1, -3) end
    if strfind(w, "[^s]s$") then return strsub(w, 1, -2) end
end
-- "plays" is a verb after its subject (he plays a mage)
function CT.isVerb3(E, c, p)
    local b = verbS(c)
    return b and b ~= "take" and E.verb[b] and not E.noun[c] and (not E.plural[c] or p and (CT.PRON3[p.core] or E.noun[p.core]) and p.punct == "")
end
-- FixEnglish: is word k a verb whose subject is the noun before it?
function CT.finiteAfter(E, ws, k)
    local c = ws[k] and ws[k].core
    if not c then return false end
    -- "boss still has 20 percent"
    if ws[k + 1] and ws[k].punct == "" and (c == "still" or c == "already" or c == "also" or c == "just" or c == "always" or c == "never") then
        k = k + 1
        c = ws[k].core
    end
    if W.AUX[c] then return c ~= "are" and c ~= "were" end
    if strfind(" leaves plays drops needs works attacks looks stops starts ends fights ", " " .. c .. " ", 1, true) and k > 1 and not E.plural[ws[k - 1].core] then return true end
    -- "tank needed" is no sentence
    if E.noun[c] or c == "needed" or c == "wanted" or c == "found" then return false end
    local b = verbS(c)
    return (isEnPast(c) or (b and E.verb[b] and not E.plural[c])) and true or false
end
-- question order: "he came" -> "did he come", "she wants" -> "does she want"
function CT.askHe(q)
    local _, _, sj, w, tl = strfind(q, "^(%a+) ([%a']+)(.*)$")
    if not sj or not CT.PRON3[sj] then return nil end
    -- "it will be to work" is "it will work" (the last step says it so)
    if w == "will" then tl = strgsub(tl, "^ be to (%a)", " %1") end
    if w == "won't" or w == "can" or w == "can't" or w == "must" then tl = strgsub(tl, "^ to (%a)", " %1") end
    if W.AUX[w] and w ~= "has" or w == "don't" then return w .. " " .. sj .. tl end
    local mid = ""
    if w == "already" or w == "still" or w == "also" then
        local _, _, w2, t2 = strfind(tl, "^ ([%a']+)(.*)$")
        if not w2 then return nil end
        if W.AUX[w2] and w2 ~= "has" then return w2 .. " " .. sj .. " " .. w .. t2 end
        mid, w, tl = " " .. w, w2, t2
    end
    if w == "has" then return "does " .. sj .. mid .. " have" .. tl end
    local B = CT.englishBase
    if B and B[w] and B[w] ~= w then return "did " .. sj .. mid .. " " .. B[w] .. tl end
    if sj == "they" then return "do they" .. mid .. " " .. w .. tl end
    local b = verbS(w)
    if b then return "does " .. sj .. mid .. " " .. b .. tl end
end

-- "he had a truth" (mal pravdu) = he was right
function CT.isRight(s)
    local function say(p, past, neg)
        local l = strlower(p)
        local many = l == "they" or l == "we" or l == "you"
        local v = past and (many and "were" or "was") or (l == "i" and "am" or many and "are" or "is")
        if neg then v = v == "am" and "am not" or v .. "n't" end
        return " " .. p .. " " .. v .. " right"
    end
    s = strgsub(s, " (%a+) (d[%a']+) have a truth", function(p, d) return say(p, d == "didn't", true) end)
    return (strgsub(s, " (%a+) (ha[dsve]+) a truth", function(p, h)
        if strfind(" will can must should would could to not ", " " .. strlower(p) .. " ", 1, true) then return " " .. p .. " be right" end
        return say(p, h == "had", false)
    end))
end
-- "didn't come" -> come, "will leave" -> leave, "is waiting" -> wait
local function baseOf(ev)
    if ev == "is" or ev == "was" then return "be" end
    for w in gfind(ev, "[%a']+") do
        if not W.AUX[w] then
            if CT.progIngSet and CT.progIngSet[w] then
                for x, g in pairs(PROG) do if g == w then return x end end
            end
            if w == "going" then return "go" end
            return (CT.englishBase and CT.englishBase[w]) or PROG3[w] or verbS(w) or w
        end
        if w == "has" then return "have" end
    end
    return "be"
end
-- puts an English word on a token; the line does not count as Slovak for it
local function put(pair, t, v)
    local weak = t.weak
    setTok(pair, t, v)
    t.key, t.acc, t.exp, t.weak = t.acc, nil, nil, weak
end
local function number(pair, k) return isNumber(k) or (pair.numberWords and pair.numberWords[k]) end

-- "moja zena" as one learnt piece ("my wife"): its noun, "zena"
function CT.phraseNoun(k, e)
    if strsub(k, 1, 1) ~= "\2" or type(e) ~= "string" then return nil end
    local _, _, d = strfind(e, "^(%a+) %a+")
    if not d or not strfind(" my your his her our their the this that ", " " .. d .. " ", 1, true) then return nil end
    local _, _, last = strfind(k, " (%l+)$")
    local L = CT.pairs["sk-en"].lemmas
    return last and L and (L.sk.n[last] or L.cs.n[last] or nounOf(L.sk, last) or nounOf(L.cs, last)) and last or nil
end
-- a name kept as typed (0.8.48) or the word itself
function CT.nameOf(pair, t)
    local _, _, d = strfind(t.key or "", "^ctph(%d+)$")
    return d and pair.store and pair.store[tonumber(d)] or t.orig or ""
end
-- what a noun can be in the sentence, and its English: "nom" (subject
-- form), "obl" (another case), "pl" (plural subject form), "name" (a word
-- not known); nil for other words
local role
role = function(pair, t)
    local k = t.key
    if isPlaceholder(k) then return CT.objName and CT.objName[k] and "obl" or "name" end
    if isNumber(k) or W.ADV[k] or W.PREP[k] or W.BREAK[k] or W.MID[k] or OBJ_PRON[k] then return nil end
    local e = anyEnglish(pair, t)
    -- 0.8.49: a learnt phrase that is a noun with its "my" ("moja zena" = my wife)
    local pn = type(e) == "string" and t.pnoun
    if pn then
        local r = role(pair, { key = pn, orig = pn })
        local _, _, x = strfind(e, "(%a+)$")
        return r, x
    end
    if strsub(k, 1, 3) == "\3w:" then
        if type(e) ~= "string" then return nil end
        local _, _, x = strfind(e, "(%a+)$")
        if strfind(e, "^the %a+$") or GAME_NOUNS[e] or e == "mailbox" or e == "npc" or e == "leader" then return "nom", x end
        return nil
    end
    if type(e) == "string" and W.TIME[e] then return nil end
    -- "mage" is also a case of "mág"
    if CLASS[k] and (e == nil or e == k) then return "nom", k end
    local A, B = pair.lemmas.sk, pair.lemmas.cs
    if pair.czLine then A, B = B, A end
    -- "tank" is a noun and a verb
    if (VK(pair, t) or anyInf(pair, t)) and not GAME_NOUNS[k] and k ~= "brat" and k ~= "byt" then return nil end
    local E = CT.getEN(pair)
    if (adjOnly(A, k) or adjOnly(B, k)) and not A.n[k] and not B.n[k] and not E.plural[e or ""] or t.cmp then return nil end
    -- hranie, čakání
    if strfind(k, "[ae]nie$") or strfind(k, "[ae]ni$") then
        return "nom", type(e) == "string" and e or nil
    end
    if (A.animPl and A.animPl[k] or B.animPl and B.animPl[k]) and not (A.animAcc and A.animAcc[k]) then return "pl", e end
    if A.n[k] or B.n[k] or GAME_NOUNS[k] then
        return "nom", e or k
    end
    if nounOf(A, k) or nounOf(B, k) then return "obl", e end
    if type(e) == "string" then
        if E.plural[e] then return "pl", e end
        if E.noun[e] or CLASS[e] or strfind(e, "^%u%a+$") or strfind(" english slovak czech german french ", " " .. e .. " ", 1, true) and strfind(k, "ina$") then
            if strfind(k, "u$") or strfind(k, "ovi$") or strfind(k, "[oe]m$") or strfind(k, "a$") and (CLASS[e] or ROLE[e] or GAME_NOUNS[e]) then return "obl", e end
            return "nom", e
        end
        return nil
    end
    if e == nil then
        if strfind(k, "u$") or strfind(k, "ovi$") then return "obl" end
        return "name"
    end
end
local function animate(pair, t, e)
    local S, C = pair.lemmas.sk.anim, pair.lemmas.cs.anim
    e = e or ""
    return S and S[t.key] or C and C[t.key] or ROLE[e] or CLASS[e] or e == "boss" or e == "mob"
end
local function isPerson(x)
    if strfind(x, " ") then x = strgsub(x, "^.* ", "") end
    return ROLE[x] or CLASS[x] or W.FAMILY[x] or W.FRIEND[x] or W.SHE[x]
end
-- does a preposition go with word i?
local function governed(pair, toks, i, s)
    local L = pair.lemmas
    for j = i - 1, s, -1 do
        local k = toks[j].key
        if W.PREP[k] then return true end
        if not (adjOnly(L.sk, k) or adjOnly(L.cs, k) or number(pair, k)
           or strfind(" ten ta to toho tej tom tomu tu moj moja moje mojej mojho muj svoj svojej svojho svou svuj jeho jej nas nasej nasom tvoj tvojej ", " " .. k .. " ", 1, true))
           -- "z guildy hordy": a noun after a noun
           and role(pair, toks[j]) ~= "obl" then return false end
    end
    return false
end

-- is this token a he / she / it / they verb with no subject in its English?
-- Returns the English and 3, 6 or "past".
local function finite(pair, t)
    local ev = tokEnglish(pair, t)
    if type(ev) ~= "string" or ev == "" then return nil end
    local _, _, w = strfind(ev, "^([%a']+)")
    if not w or W.HAS_SUBJ[strlower(w)] then return nil end
    -- "dál" = further, not "gave"
    if t.orig and CT.lower(t.orig) == "d\195\161l" then return nil end
    local tk, k = t.key, VK(pair, t)
    if tk == "je" or tk == "neni" then return ev, 3 end
    if tk == "su" or tk == "jsou" or tk == "nejsou" then return ev, 6 end
    if strsub(tk, 1, 3) == "\3w:" then
        if ev == "has" or ev == "is" or ev == "was" or ev == "asks" or ev == "plays" or k == 3 and (w == "will" or w == "won't") then return ev, 3 end
        return nil
    end
    if tk == "ma" and ev ~= "has" then
        if strfind(t.orig or "", "\195\161") then return "has", 3 end
        return nil
    end
    if k == "past" then
        -- "nebolí" with its accent is "doesn't hurt"
        if w == "hurts" or w == "doesn't" or w == "won't" or w == "will" or w == "can't" then return ev, 3 end
        if (W.AUX[w] or isEnPast(w) or w == "ninja'd") and pastGender(tk) then return ev, "past" end
    elseif k == "aux" then
        if tk == "bude" or tk == "nebude" then return ev, 3 end
        if tk == "budou" or tk == "nebudou" or tk == "budu" and not pair.czLine then return ev, 6 end
    elseif k == 6 or k == 3 and (W.AUX[w] or verbS(w)) then
        return ev, k
    end
end

local function isIt(k)
    if strsub(k, 1, 2) == "ne" then k = strsub(k, 3) end
    for i = 1, tgetn(W.IT) do
        if strsub(k, 1, strlen(W.IT[i])) == W.IT[i] then return true end
    end
    return false
end
local function isPassive(ev) return strfind(ev, "^is %a+") and not strfind(ev, "^is %a+ing") end

-- "môže to opraviť" = he can repair it: the English and the word of the
-- infinitive after can / must, and where it is
function W.modal(pair, toks, e, v, ev)
    if not (W.AUX[ev] or ev == "doesn't be able to" or toks[v].key == "bude") or ev == "is" or ev == "was" or ev == "has" then return nil end
    for j = v + 1, (v + 3 < e and v + 3 or e) do
        local x = anyInf(pair, toks[j])
        if x then
            x = strgsub(tostring(type(x) == "string" and x or tokEnglish(pair, toks[j])), "^to ", "")
            return strgsub(x, " .*$", "") .. "", toks[j].key, j
        end
    end
end
-- does the clause s..e name the subject of its verb v?
local function hasSubject(pair, toks, s, e, v, ev, kind, asks)
    local base = baseOf(ev)
    local g = kind == "past" and pastGender(toks[v].key) or (kind == 6 and "they")
    local mb, mk = W.modal(pair, toks, e, v, ev)
    local vkey = mk or toks[v].key
    base = mb or base
    -- "rozbil meč" = he broke the sword (with sa it is CT.markSaSi's verb)
    local trans = not mk and CT.saForm and CT.saForm(vkey)
    local intr = not trans and (W.INTR[base] or isPassive(ev))
    -- "bude mať čas" = will have time: that is not "be"
    local be = base == "be" and not (toks[v + 1] and v < e and (toks[v].key == "bude" or toks[v].key == "nebude") and anyInf(pair, toks[v + 1]))
    for j = s, e do
        local t = toks[j]
        local k = t.key
        local free = j ~= v and not governed(pair, toks, j, s)
        if free then
            local en = tokEnglish(pair, t)
            if type(en) ~= "string" then en = nil end
            local r, x = role(pair, t)
            if be and j < v and (t.cmp or en and (en == "best" or en == "worst" or strfind(en, "^the "))) then return true end
            if strfind(" ja ty on ona ono my vy oni ony nikto nikdo niekto nekdo vsetci vsichni kazdy ten tento tenhle tamten tato tahle toto tohle tieto tyto jeden jedna ", " " .. k .. " ", 1, true) then
                -- "ten meč" after the verb: the noun decides
                if not (toks[j + 1] and j < e and role(pair, toks[j + 1])) or j < v or be then return true end
            elseif k == "to" and strfind(toks[v].key, "^n?e?paci") or k == "to" and strfind(toks[v].key, "^n?e?libi") then
                return true
            elseif k == "to" then
                if W.TAKES[base] and g ~= "it" and not isIt(vkey) and not strfind(vkey, "^n?e?[su]konc") then
                    -- he will return it
                elseif g == "it" and j < v or be or not (g == "he" or g == "she" or g == "they") and (isIt(vkey) or intr) or (not g and not W.KNOWS[base] and j < v) then return true end
            elseif k == "nic" or k == "nieco" or k == "neco" or k == "vsetko" or k == "vsechno" then
                if g == "it" or be or (not g and not W.KNOWS[base]) then return true end
            elseif j < v - 1 and strfind(" moj tvoj muj tvuj nas vas moja tvoja nasa vasa ", " " .. k .. " ", 1, true) and (g ~= "they") and (strlen(k) > 3 or k == "moj" or k == "muj" or en == "our" or en == "your") then
                return true     -- "proč tvůj pet útočí"
            elseif not r and g == "she" and W.INTR[base] and j == v + 1 and en and strfind(k, "..[^aeiou]a$") and not W.PREP[k] and not VK(pair, t) and strfind(en, "^%l+$")
                   and not W.ADV[k] and not W.TIME[en] and not CT.getEN(pair).adj[en] then
                return true     -- "zo steny spadla polička"
            elseif strsub(k, 1, 3) == "\3w:" and en and en ~= "" and not r then
                local _, _, w = strfind(en, "^([%a']+)")
                w = w or ""
                local mine = t.own or trans and j > v
                if W.HAS_SUBJ[w] or not mine and (w == "my" or w == "your" or w == "our" or w == "the") then return true end
                if j < v and strfind(" most every all some many a an ", " " .. w .. " ", 1, true) then return true end
            elseif be and j > v and strfind(" vela hodne malo kopa par dost ", " " .. k .. " ", 1, true) then
                return true
            elseif j > v and (be and en and strfind(" time night evening morning winter summer spring autumn weekend ", " " .. en .. " ", 1, true) or (be or intr) and number(pair, k)) then
                return true
            elseif r == "name" then
                -- "zabil Marek" can be read both ways: left as it is
                if j < v or intr or be or isPlaceholder(k) or strfind(t.orig or "", "^%u") then return true end
            elseif r == "pl" then
                if g == "they" or j < v and not g then return true end
            elseif r == "nom" then
                local fem = strfind(k, "a$")
                local neu = strfind(k, "o$") or strfind(k, "ie$")
                local an = animate(pair, t, x)
                local fits = not (g == "they" or g == "he" and (fem and not an or neu) or g == "she" and (neu or not fem and an))
                local acc = toks[j - 1] and W.ACC[toks[j - 1].key] or toks[v + 1] and W.ACC[toks[v + 1].key] or toks[v - 1] and W.ACC[toks[v - 1].key]
                if g == "they" and j < v then return true end
                if trans and j > v and not an and not asks and not strfind(pair.lineText or "", "?", 1, true) then -- the object
                elseif be and j > v and neu and CT.getEN(pair).adj[x or ""] then
                    -- "bolo chladno" = it was cold
                elseif be and kind ~= "past" and j == v + 1 and j == e and ROLE[x or ""] and not asks and not W.PREP[toks[s].key] and not (toks[s].phrase or strfind(toks[s].key, "^\3w:under")) then
                    -- "je tank" = he is a tank (but "pod stromom je elf" = there is)
                elseif fits and (j < v or be or intr or acc or fem or an) then return true end
            elseif r == "obl" and not x and (j < v or be) then return true
            elseif r == "obl" and g == "they" and not strfind(k, "[au]$") and not strfind(k, "o[uv]$") then
                if j < v or intr or be then return true end
            end
        end
    end
    return false
end

-- a phrase of several words with the verb in it, and where it starts
local function phraseOver(pair, toks, s, e, v)
    for a = (v - 4 > s and v - 4 or s), v do
        for b = (e < v + 4 and e or v + 4), v, -1 do
            if b > a then
                local ph = pair.phrases[wordsKey(toks, a, b)]
                if type(ph) == "string" then return ph, a end
            end
        end
    end
end

-- healer, guild ...: spelled the same in all three languages
local function gameWords(pair, toks)
    local P = pair.phrases
    -- only in a sentence with a verb (not "lf1m wc healer")
    local verb = false
    for i = 1, tgetn(toks) do
        local k = toks[i].key
        if strlen(k) > 2 and VK(pair, toks[i]) or k == "je" or k == "su" then verb = true end
    end
    -- a template needs the words as they are ("chýba nám healer" = we still
    -- need a healer)
    if not verb or type(CT.TemplateLits(pair, toks)) == "table" then return end
    for i = 1, tgetn(toks) do
        local t, a, b = toks[i], toks[i - 1], toks[i + 1]
        if GAME_NOUNS[t.key] and t.weak and (a or b) and anyEnglish(pair, t) == nil and not pair.neutral[t.key]
           and not (a and P[a.key .. " " .. t.key]) and not (b and P[t.key .. " " .. b.key])
           and not (a and b and P[a.key .. " " .. t.key .. " " .. b.key])
           and not (a and toks[i - 2] and P[toks[i - 2].key .. " " .. a.key .. " " .. t.key])
           and not (b and toks[i + 2] and P[t.key .. " " .. b.key .. " " .. toks[i + 2].key]) then
            put(pair, t, t.key)
        elseif W.SAME[t.key] and anyEnglish(pair, t) == nil then
            put(pair, t, t.key)
            t.weak = true
        end
    end
end
-- "povedz tankovi" = tell the tank, "daj to healerovi" = give it to the healer
local function datives(pair, toks)
    -- "povedz mu nech príde" = tell him to come
    for i = 3, tgetn(toks) do
        local a, m, x = tokEnglish(pair, toks[i - 2]), toks[i - 1].key, toks[i]
        if (m == "mu" or m == "jej" or m == "im" or m == "ji") and type(a) == "string" and (a == "tell" or a == "ask") and strsub(x.key, 1, 3) == "\3w:" then
            local w = pair.phrases[x.key]
            local _, _, r = strfind(w, "^let %a+ (.+)$")
            if r then put(pair, x, "to " .. r) end
            _, _, r = strfind(w, "^so %a+ do[esn']+t (.+)$")
            if r then put(pair, x, "not to " .. r) end
        end
    end
    for i = 2, tgetn(toks) do
        local t, p = toks[i], toks[i - 1]
        local e = tokEnglish(pair, t)
        -- "daj warriorovi buff": to him, not "warrior's"
        if t.key == "masterovi" and (p.key == "guild" or p.key == "\3w:guild") then
            put(pair, p, "the guild")
            put(pair, t, "master")
        elseif (e == nil or type(e) == "string" and strfind(e, "'s$")) and strfind(t.key, "..ovi$") then
            local st = strsub(t.key, 1, -4)
            if ROLE[st] or GAME_NOUNS[st] or st == "master" then e = st end
        end
        if strfind(t.key, "..ovi$") and type(e) == "string" and strfind(e, "^%l+$") and not strfind(t.orig or "", "^%u")
           and not VK(pair, t) and not W.PREP[p.key] and not pair.phrases[p.key .. " " .. t.key]
           and (VK(pair, p) or OBJ_PRON[p.key] or p.key == "to" or p.key == "ma" or p.key == "mi") then
            local pe = tokEnglish(pair, p)
            local out = (W.FAMILY[e] and "my " or W.FRIEND[e] and "a " or "the ") .. e
            if p.key == "to" or OBJ_PRON[p.key] and not VK(pair, p) then out = "to " .. out end
            put(pair, t, out)
            -- "tell the tank let him wait" = to wait
            local nx = toks[i + 1]
            if type(pe) == "string" and (strfind(pe, "tell") or strfind(pe, "ask")) and nx and strsub(nx.key, 1, 3) == "\3w:" then
                local ne = pair.phrases[nx.key]
                local _, _, r = strfind(ne, "^let %a+ (.+)$")
                if r then put(pair, nx, "to " .. r) end
                _, _, r = strfind(ne, "^so %a+ do[esn']+t (.+)$")
                if r then put(pair, nx, "not to " .. r) end
            end
        end
    end
end

-- he, she, it or they; second value: nothing on the line tells which
local function pronoun(pair, toks, e, v, ev, kind, first, last)
    local mb, mk = W.modal(pair, toks, e, v, ev)
    local base = mb or baseOf(ev)
    local L = pair.lemmas
    local g = kind == "past" and pastGender(toks[v].key)
    if g == "they" or kind == 6 then return "they" end
    if isPassive(ev) and not strfind(toks[v].key, "\3r:be ", 1, true) then return "it" end    -- "hnevá sa" = he is mad
    -- "kúpil som meč, ale bol drahý": the sword was
    if pair.subjObj and last == nil and not first and (base == "be" or W.INTR[base] and not W.HUMAN[base]) then return "it" end
    if g then return g end
    if isIt(mk or toks[v].key) then return "it" end
    if base == "hurt" or base == "matter" then return "it" end
    local a = v < e and toks[v + 1]
    if base == "be" and a then
        local ak, ae = a.key, anyEnglish(pair, a)
        if adjOnly(L.sk, ak) or adjOnly(L.cs, ak) then
            if strfind(ak, "a$") then return "she" elseif strfind(ak, "[eo]$") then return "it" end
            return "he"
        end
        if not W.PREP[ak] and type(ae) == "string" and (strfind(ak, "[^aeiou]o$") or CT.getEN(pair).adj[ae] and not VK(pair, a)) then return "it" end
    end
    return pair.subjG or "he", pair.subjG == nil
end

-- the ending of the past form in the words b..e
local function genderIn(pair, toks, b, e)
    for m = b, e do
        if VK(pair, toks[m]) == "past" and pastGender(toks[m].key) then return pastGender(toks[m].key) end
    end
end
-- "... a prišiel", "... a pozval ma": about somebody else than me
local function aboutOther(toks, b, e, ev)
    for j = b, e do if strfind(" ma mi me mne nas nam ", " " .. toks[j].key .. " ", 1, true) then return true end end
    return W.HUMAN[baseOf(ev)]
end
-- "čakal som, ale neprišiel" (waited, but he didn't come), "neodpovedal"
-- (didn't answer): never said of me
function W.neverMe(ev, k)
    local x = baseOf(ev)
    if k and strfind(" nebral nebrala nezdvihol nezdvihla nezvedl nezvedla ", " " .. k .. " ", 1, true) then return true end
    return strfind(ev, "^didn't ") and (x == "come" or x == "arrive" or x == "answer" or x == "reply" or x == "respond")
end
-- words whose accents or language settle what they are
local function accents(pair, toks)
    for i = 1, tgetn(toks) do
        local t, a, b = toks[i], toks[i - 1], toks[i + 1]
        -- "hrá" with its accent is "plays", not "game"
        if t.key == "hra" and strfind(t.orig or "", "\195\161")
           and not (a and pair.phrases[a.key .. " hra"]) and not (b and pair.phrases["hra " .. b.key]) then setTok(pair, t, "plays", 3) end
        -- "o desať minút" = in ten minutes
        local c = toks[i + 2]
        if t.key == "o" and b and c and number(pair, b.key) and (strfind(c.key, "^minut") or strfind(c.key, "^hodin") or strfind(c.key, "^sekund") or strfind(" dni dnu tyzdne tyzdnov tydny tydnu mesiace mesiacov mesice mesicu ", " " .. c.key .. " ", 1, true))
           and not (toks[i + 3] and strfind(" neskor skor pozdeji driv viac menej vic min dlhsie ", " " .. toks[i + 3].key .. " ", 1, true)) then put(pair, t, "in") end
        if t.key == "kazdy" and b and (b.key == "vecer" or b.key == "rano") then
            put(pair, b, b.key == "vecer" and "evening" or "morning")
            put(pair, t, "every")
        end
        -- "tank ešte nie je online" = the tank is not online yet
        if t.key == "este" and b and c and b.key == "nie" and (c.key == "je" or c.key == "su" or c.key == "som" or c.key == "sme") then
            local z = i + 2
            while toks[z + 1] and not W.starts(pair, toks, z + 1) do z = z + 1 end
            if not pair.phrases[wordsKey(toks, i, z)] then
                local y = tremove(toks, i)
                put(pair, y, "yet")
                tinsert(toks, z, y)
            end
        end
        -- "tvůj pet": not five
        if a and strfind(t.orig or "", "^[Pp]et$") and t.key ~= "pet" and strfind(" moj tvoj muj tvuj jeho jej jeji ten nas vas ", " " .. a.key .. " ", 1, true) then put(pair, t, "pet") end
        -- Slovak "hrajú za alianciu" = they, not Czech "hraju" = I
        if t.key == "hraju" and b and b.key == "za" and strfind(t.orig or "", "\195\186$") then put(pair, t, "they play") end
        -- Czech "vypadá" = looks
        if t.key == "vypada" and pair.czLine then setTok(pair, t, "looks", 3) end
        -- "pýta sa" = asks, not "is asked"
        if strfind(CT.stripAccents(CT.lower(t.orig or "")), "^pyta$") and tokEnglish(pair, t) == "is asked" then setTok(pair, t, "asks", 3); t.key = t.acc end
    end
end
-- a word that shows the clause has its subject, or needs none
local function closed(pair, toks, j)
    local t = toks[j]
    local k, vk = t.key, VK(pair, t)
    -- "si" is "you" next to a past form, also with small words between them
    -- ("kde si ho kúpil" = where did you buy it)
    local m = j + 1
    while toks[m] and W.CLIT[toks[m].key] do m = m + 1 end
    return PAST_AUX[k] and (k ~= "si" or toks[j - 1] and VK(pair, toks[j - 1]) == "past" or toks[m] and VK(pair, toks[m]) == "past")
        or k == "by" or COND_SUBJ[k] or AT_W[k] or t.cond or vk == 1 or vk == 2 or vk == 4 or vk == 5 or vk == "imp"
        or strfind(t.orig or "", "^[Kk]d?e?by")
end
-- "priest to nechce", "raid leader to už vie": puts "to" behind the verb
function W.itLast(pair, toks, b, v, ev, kind)
    local j = v - 1
    while j > b and W.MID[toks[j].key] do j = j - 1 end
    if j <= b or j > b + 2 or toks[j].key ~= "to" or toks[j].ord or baseOf(ev) == "be" or W.INTR[baseOf(ev)] and not W.TAKES[baseOf(ev)]
       or kind == "past" and pastGender(toks[v].key) == "it" then return end
    local r = role(pair, toks[j - 1])
    if (r == "nom" or r == "pl" or r == "name") and not pair.phrases[toks[j - 1].key .. " to"] then
        local o = tremove(toks, j)
        tinsert(toks, v, o)
    end
end
-- "to" right after the verb v or its infinitive mj
function W.toNear(toks, v, mj)
    if toks[v + 1].key == "to" then return v + 1 end
    if toks[mj + 1] and toks[mj + 1].key == "to" then return mj + 1 end
end
-- "bude to trvať hodinu" = it will take an hour; returns where the verb is
function W.willTake(pair, toks, e, v, ev)
    local p, q
    for j = v + 1, (v + 4 < e and v + 4 or e) do
        if toks[j].key == "to" then p = p or j
        elseif strfind(toks[v].key, "bude$") and strfind(" trvat stat stacit fungovat ", " " .. toks[j].key .. " ", 1, true) then q = q or j end
    end
    if not p then return v end
    -- "môže to trvať hodinu" = it can take an hour
    local mb, _, mj = W.modal(pair, toks, e, v, ev)
    if mb and not q and W.toNear(toks, v, mj) then
        local o = tremove(toks, W.toNear(toks, v, mj))
        put(pair, o, "it")
        tinsert(toks, v, o)
        return v + 1
    end
    if not q then return v end
    local o, f = toks[p], toks[q]
    put(pair, o, "it")
    if f.key == "stat" then
        for j = v + 1, e do if number(pair, toks[j].key) then put(pair, f, "cost"); put(pair, toks[v], toks[v].key == "bude" and "will" or "won't"); break end end
    end
    tremove(toks, p > q and p or q)
    tremove(toks, p > q and q or p)
    tinsert(toks, v, o)
    tinsert(toks, v + 2, f)
    return v + 1
end
-- does word i start a new clause? ("tak dlho" = so long does not)
function W.starts(pair, toks, i)
    local k = toks[i].key
    if not W.BREAK[k] then return false end
    local x = k == "tak" and toks[i + 1] and toks[i + 1].key
    return not (x and (adjOnly(pair.lemmas.sk, x) or adjOnly(pair.lemmas.cs, x) or strfind(" dlho dlouho vela hodne dobre zle spatne rychlo rychle malo skoro neskoro daleko casto ", " " .. x .. " ", 1, true)))
end
function CT.markSubject(pair, toks)
    if not pair.lemmas then return end
    accents(pair, toks)
    gameWords(pair, toks)
    datives(pair, toks)
    local n = tgetn(toks)
    local s = 1
    local prevAux, prevHuman = nil, false
    local keepI = false
    local last = pair.subjLast      -- the clause before is about "sg" (he, she) or "pl" (they)
    while s <= n do
        -- the clause: conjunctions s..b-1, words b..e
        local conj, b = nil, s
        while toks[b] and W.starts(pair, toks, b) do conj = toks[b].key; b = b + 1 end
        local e = b
        while e < n and not W.starts(pair, toks, e + 1) do e = e + 1 end
        if e > n then e = n end
        -- "bola som doma a spala" = I was at home and slept (markMore's "she" goes)
        if conj and (W.AND[conj] or conj == "ale") and prevAux and b < e and prevAux == strsub(toks[b].key, 4) and strfind(toks[b].key, "^\3w:")
           and genderIn(pair, toks, b, e) == prevAux and not W.neverMe(tostring(tokEnglish(pair, toks[b + 1])))
           and not (prevHuman and aboutOther(toks, b, e, tostring(tokEnglish(pair, toks[b + 1])))) then
            tremove(toks, b)
            n = n - 1; e = e - 1
            keepI = true
        end
        -- "he it told me" = he told me it
        local h, o = toks[b], toks[b + 1]
        if o and o.key == "to" and (h.key == "\3w:he" or h.key == "\3w:she" or h.key == "\3w:they") then
            local m = b + 2
            while m < e and W.CLIT[toks[m].key] do m = m + 1 end
            if m <= e and tokEnglish(pair, toks[m]) == "hurts" then
                tremove(toks, b)        -- "to bolí" = it hurts
                n = n - 1; e = e - 1
            elseif m <= e and VK(pair, toks[m]) == "past" and baseOf(tostring(tokEnglish(pair, toks[m]))) ~= "be" then
                tremove(toks, b + 1)
                tinsert(toks, m, o)
            end
        end
        local v, ev, kind
        local auxG, human = nil, false      -- "išiel som": he / she / they form next to som, sme
        local skip = conj and (W.WHO[conj] or conj == "aby") and true or false
        for j = s, e do
            local t = toks[j]
            local k = t.key
            local w
            if strsub(k, 1, 3) == "\3w:" then _, _, w = strfind(tostring(pair.phrases[k]), "^([%a']+)") end
            if t.ord then skip = true end    -- CT.markClauses built this clause
            if w and W.HAS_SUBJ[w] then
                skip = true
                if w == "he" or w == "she" then last = "sg"; pair.subjG = w elseif w == "it" then last = "sg" elseif w == "they" then last = "pl" else last = nil end
            elseif closed(pair, toks, j) then
                skip = true
                if strfind(" som si sme ste jsem jsi jsme jste ", " " .. k .. " ", 1, true) then auxG = genderIn(pair, toks, b, e) end
            elseif not v and j >= b then
                local x, y = finite(pair, t)
                -- "ma zabil": me
                if x and not (k == "ma" and toks[j + 1] and VK(pair, toks[j + 1]) == "past") then v, ev, kind = j, x, y end
            end
        end
        -- a word on its own that is also a noun
        if v and n == 1 and (pair.lemmas.sk.n[toks[v].key] or pair.lemmas.cs.n[toks[v].key]) then v = nil end
        if v and skip then
            local _, _, w = strfind(tostring(pair.phrases[toks[s].key]), "^([%a']+)")
            if not CT.PRON3[w or ""] and not pair.subjG then last = nil end
        elseif v then
            local num = (kind == 6 or kind == "past" and pastGender(toks[v].key) == "they") and "pl" or "sg"
            local has = hasSubject(pair, toks, b, e, v, ev, kind, conj and strfind(" kde kam kedy kdy ako jak preco proc co ", " " .. conj .. " ", 1, true))
            -- "what happened": the question word is the subject
            if conj == "co" and not W.KNOWS[baseOf(ev)] then has = true end
            for j = b, e do if (toks[j].key == "sa" or toks[j].key == "se") and W.NOBODY[toks[v].key] then has = true end end
            local pv = toks[v - 1] and v > b and toks[v - 1].key or ""
            -- "moja chyba": a noun; "vonku je ale zima"
            if strfind(" moja moje moj muj tvoja tvoje tvoj tvuj nasa nase vasa vase jeho jej jejich ", " " .. pv .. " ", 1, true) then has = true end
            if ev == "is" and v == e and toks[e + 1] and toks[e + 1].key == "ale" then has = true end
            local ph, pa = phraseOver(pair, toks, s, n, v)
            if ph then
                local _, _, w = strfind(strlower(ph), "^([%a']+)")
                if pa < b or w and (W.HAS_SUBJ[w] or not (W.AUX[w] or isEnPast(w) or verbS(w) or W.MID[toks[pa].key])) then has = true end
            end
            -- "naši hráči, samozrejme, vyhrali": named before the comma
            if pair.subjOpen and not conj then has = true end
            pair.subjOpen = nil
            if has then
                -- "trvá to dlho" = it takes long
                local nx = toks[v + 1]
                if nx and nx.key == "to" and v < e and v == b and not ph and baseOf(ev) ~= "be" and
                   (isIt(toks[v].key) or W.INTR[baseOf(ev)] and (not W.TAKES[baseOf(ev)] or strfind(toks[v].key, "^n?e?[su]konc")) and kind == 3 or kind == "past" and pastGender(toks[v].key) == "it") and not strfind(pair.lineText or "", "?", 1, true) then
                    toks[v], toks[v + 1] = nx, toks[v]
                    put(pair, nx, "it")
                    -- "stálo to 5g" = it cost
                    if toks[v + 1].key == "stalo" then put(pair, toks[v + 1], "cost") end
                    v = v + 1
                end
                if v == b and not ph then v = W.willTake(pair, toks, e, v, ev) end
                -- "priest to nechce" = the priest doesn't want it
                if not ph and v > b + 1 and v <= b + 4 then W.itLast(pair, toks, b, v, ev, kind) end
                -- "Jana hovorí, že" ... she
                for j = b, v do
                    local r, x = role(pair, toks[j])
                    if r and not governed(pair, toks, j, b) then
                        pair.subjG = (W.SHE[x or ""] or r == "name" and strfind(CT.nameOf(pair, toks[j]), "^%u.*a$")) and "she" or nil
                    end
                end
            else
                local pr, guess = pronoun(pair, toks, e, v, ev, kind, s == 1, last)
                -- "he came and killed the boss": said once
                if conj and W.AND[conj] and s > 1 and last == num and pr ~= "it" and (pr == "they" or not pair.subjG or pr == pair.subjG) then pr = nil end
                -- "išiel som do mesta a kúpil meč" = I went and bought: the
                -- "I" goes on, unless a person was named and the verb is
                -- about me or about coming ("zavolal som kamoša a prišiel")
                if keepI then pr = nil end
                if pr and conj and (W.AND[conj] or conj == "ale") and prevAux and kind == "past" and prevAux == pastGender(toks[v].key) and pr ~= "it" then
                    if not (W.neverMe(ev, toks[v].key) or prevHuman and aboutOther(toks, b, e, ev)) then pr = nil end
                end
                if pr then
                    if toks[v].key == "ma" and ev == "has" and not ph then put(pair, toks[v], "has") end
                    -- "teraz ho má" = now he has him
                    if toks[v].key == "\3w:has" and not ph then
                        while v > b and W.CLIT[toks[v - 1].key] do
                            toks[v - 1], toks[v] = toks[v], toks[v - 1]
                            v = v - 1
                        end
                    end
                    -- "paladina nerfli" = they nerfed the paladin
                    if v == b + 1 and not ph and kind == "past" then
                        local r0, x0 = role(pair, toks[b])
                        if r0 == "obl" and x0 then
                            toks[b], toks[v] = toks[v], toks[b]
                            v = b
                        end
                    end
                    local at = v
                    while at > b and (W.MID[toks[at - 1].key] or OBJ_PRON[toks[at - 1].key] or W.CLIT[toks[at - 1].key] or strfind(" sa se si mne ", " " .. toks[at - 1].key .. " ", 1, true)) do at = at - 1 end
                    if ph and pa < at then at = pa end
                    -- "to vždy chcel" = he always wanted it
                    if (kind == "past" or baseOf(ev) ~= "be" or W.modal(pair, toks, e, v, ev)) and not ph then
                        for j = b, v - 1 do
                            if toks[j].key == "to" and not governed(pair, toks, j, b) then
                                local o = tremove(toks, j)
                                put(pair, o, "it")
                                local _, _, mj = W.modal(pair, toks, e - 1, v - 1, ev)
                                tinsert(toks, mj and mj + 1 or v, o)
                                v = v - 1
                                if at > j then at = at - 1 end
                                break
                            end
                        end
                    end
                    -- never inside a phrase of several words
                    for a = b, at - 1 do
                        local cut = false
                        for c = at, (at + 3 < e and at + 3 or e) do
                            if type(pair.phrases[wordsKey(toks, a, c)]) == "string" then cut = true end
                        end
                        if cut then at = a; break end
                    end
                    -- "už tam nie je" = he is not there anymore, "zase umrel" = he died again
                    if at == b or toks[b].key == "uz" then
                        local k0 = toks[b].key
                        if baseOf(ev) == "be" and k0 == "uz" and v > b + 1 and (strsub(toks[v].key, 1, 2) == "ne" or toks[v - 1].key == "nie") and not (ph and pa == b) then
                            local u = tremove(toks, b)
                            put(pair, u, "anymore")
                            tinsert(toks, e, u)
                            v = v - 1
                            if toks[b].key == "tam" or toks[b].key == "tu" then tinsert(toks, v, tremove(toks, b)); v = v - 1 end
                            at = b
                        end
                    elseif at == b + 1 and strfind(" zase zas znova znovu opat ", " " .. toks[b].key .. " ", 1, true) and not ph then
                        tinsert(toks, e, tremove(toks, b))
                        at = b
                    end
                    local nt = { key = "\3w:" .. pr, orig = pr, weak = true, guess = guess, cl = toks[v].cl }
                    pair.phrases[nt.key] = pr
                    tinsert(toks, at, nt)
                    n = n + 1; e = e + 1
                    if pr == "she" or pr == "he" and not guess then pair.subjG = pr end
                end
            end
            last = num
        end
        if not v and not skip and s == 1 and e == n then
            for j = b, e do
                local r = role(pair, toks[j])
                if (r == "nom" or r == "pl") and not governed(pair, toks, j, b) then pair.subjOpen = true end
            end
        end
        -- a thing this clause is about, for "it" in the next one
        pair.subjObj = nil
        for j = b, e do
            local r, x = role(pair, toks[j])
            if r == "name" and strfind(toks[j].orig or "", "^%u") or r == "obl" and not x then human = true end
            if type(x) == "string" then
                if r and isPerson(x) then human = true end
                if animate(pair, toks[j], x) or W.FAMILY[x] or W.FRIEND[x] or W.SHE[x] then pair.subjObj = nil; break end
                if (r == "nom" or r == "obl") and not strfind(x, "s$") and not governed(pair, toks, j, b) then pair.subjObj = x end
            end
        end
        prevAux, prevHuman, keepI = auxG or keepI and prevAux or nil, human, false
        s = e + 1
    end
    pair.subjLast = last
end
end
CT.initSubject()

local function markMore(pair, toks)
    local n = tgetn(toks)
    local L = pair.lemmas
    -- conditional
    -- 0.8.15: "aby som nazbieral" / "abych pomohl" = purpose: "to gather";
    -- "chcem, aby si mi pomohol" = "I want you to help me"; "povedz mu,
    -- aby prišiel" = "tell him to come"; "aby sme prešli" = "so we can get through"
    for i = 1, n do
        local t = toks[i]
        local k = t.key
        if k == "aby" or ABY_SUBJ[k] then
            local subj, aux, p = ABY_SUBJ[k], nil, nil
            for j = i + 1, (i + 5 <= n and i + 5 or n) do
                local u = toks[j]
                if CLAUSE_W[u.key] then break end
                if not subj and not aux and COND_AUX[u.key] then subj = COND_AUX[u.key]; aux = u
                -- "aby to bolo hotové": "to" is the subject (it)
                elseif not subj and not aux and u.key == "to" and toks[j + 1] and VK(pair, toks[j + 1]) == "past" then subj = "it"; aux = u
                elseif VK(pair, u) == "past" then p = u; break end
            end
            local pv = p and tokEnglish(pair, p)
            local neg = false
            if type(pv) == "string" then
                local _, _, r = strfind(pv, "^didn't (.+)$")
                if r then neg = true; pv = r else pv = enBase(pv) end
            end
            if type(pv) == "string" and pv ~= "could" then
                -- what comes before: "chcem" (want) or "povedz mu" (tell)
                local want, tell = false, false
                for j = i - 1, (i - 3 >= 1 and i - 3 or 1), -1 do
                    local e = tokEnglish(pair, toks[j])
                    -- "chcem ísť, aby ...": the wish is about "ísť"
                    if INF(pair, toks[j]) then break end
                    if type(e) == "string" then
                        if strfind(e, "want") or strfind(e, "wish") or (j == i - 1 and (strfind(e, "need") or strfind(e, "would like"))) then want = true end
                        if strfind(e, "^tell") or strfind(e, " tell") or strfind(e, "^ask") or strfind(e, " ask") then tell = true end
                    end
                end
                -- 0.8.28: "aby healer prišiel" = the healer to come
                local own = not subj and ChatTranslator.abySubject(pair, toks, i, p)
                if not subj then subj = pastGender(p.key) end
                local OBJ = { i = "me", you = "you", we = "us", he = "him", she = "her", they = "them", it = "it" }
                local out
                if own then
                    if want or tell then out = own .. (neg and " not to " or " to ") .. pv
                    else out = "so " .. own .. (neg and " won't " or " can ") .. pv end
                elseif tell then
                    out = (neg and "not to " or "to ") .. pv
                elseif want and subj and OBJ[subj] then
                    out = OBJ[subj] .. (neg and " not to " or " to ") .. pv
                elseif subj == "i" or not subj then
                    out = neg and ("so " .. (subj or "it") .. " won't " .. pv) or ("to " .. pv)
                else
                    out = "so " .. subj .. (neg and " won't " or " can ") .. pv
                end
                -- "na to, aby" / "na to aby": the "on it" goes
                if i > 2 and toks[i - 1].key == "to" and toks[i - 2].key == "na" then
                    setKey(pair, toks[i - 2], ""); setKey(pair, toks[i - 1], "")
                end
                -- "tak, aby" = so (that), said once
                if toks[i - 1] and toks[i - 1].key == "tak" then setKey(pair, toks[i - 1], "") end
                setKey(pair, t, out)
                setKey(pair, p, "")
                if aux then setKey(pair, aux, "") end
            end
        end
        -- "dostatočne dobrá" = "good enough"
        if (k == "dostatocne" or k == "dostatecne") and toks[i + 1] and pair.lemmas then
            local nx = toks[i + 1]
            local e = tokEnglish(pair, nx)
            if type(e) == "string" and not strfind(e, " ") and (adjOnly(pair.lemmas.sk, nx.key) or adjOnly(pair.lemmas.cs, nx.key)) then
                if e == "fine" or e == "well" then e = "good" end
                setKey(pair, nx, e .. " enough"); setKey(pair, t, "")
            end
        end
    end
    for i = 1, n do
        local t = toks[i]
        local k = t.key
        if k == "by" or COND_SUBJ[k] then
            local subj, aux = COND_SUBJ[k], nil
            local nx = toks[i + 1]
            if k == "by" and nx and COND_AUX[nx.key] then subj = COND_AUX[nx.key]; aux = nx end
            local p = nil
            local pv0 = toks[i - 1] and tokEnglish(pair, toks[i - 1])
            if toks[i - 1] and (VK(pair, toks[i - 1]) == "past" or pv0 == "could") then p = i - 1
            else
                for j = i + 1, (i + 4 <= n and i + 4 or n) do
                    if VK(pair, toks[j]) == "past" then p = j; break end
                    if CLAUSE_W[toks[j].key] then break end
                end
            end
            -- a hand phrase with more words than these (to by mu neprešlo) wins
            local ph = false
            if p then
                local lo, hi = (p < i) and p or i, (p > i) and p or (aux and i + 1 or i)
                for a = (lo > 1 and lo - 1 or 1), lo do
                    for b = hi, (hi + 2 <= n and hi + 2 or n) do
                        if b - a >= 2 and (a < lo or b > hi) and pair.phrases[wordsKey(toks, a, b)] then ph = true end
                    end
                end
            end
            if p and not ph then
                local pt = toks[p]
                local pv = tokEnglish(pair, pt)
                local neg = false
                if type(pv) == "string" then
                    local _, _, r = strfind(pv, "^didn't (.+)$")
                    -- 0.8.19: "boli by sme" = we would be
                    if pv == "were" or pv == "was" then pv = "be"
                    elseif r then neg = true; pv = r else pv = enBase(pv) end
                    if pv == "could" then pv = "could" end
                end
                if type(pv) == "string" then
                    local first = (p == 1 or i == 1)
                    if not subj then
                        -- a subject before "by" in the same sentence: none added
                        local cs = 1
                        for j = 1, i - 1 do if CLAUSE_W[toks[j].key] then cs = j + 1 end end
                        local has = false
                        for j = cs, i - 1 do if j ~= p then has = true end end
                        if not has then subj = pastGender(pt.key) else subj = "" end
                    end
                    local out
                    if pv == "have" or pv == "have to" then
                        -- "mal by si ísť" = "you should go"
                        out = neg and "shouldn't" or "should"
                        if subj and subj ~= "" then out = subj .. " " .. out end
                    elseif pv == "could" then
                        out = neg and "couldn't" or "could"
                        if subj == "you" and first then out = out .. " you"
                        elseif subj ~= "" then out = subj .. " " .. out end
                    else
                        out = (neg and "wouldn't " or "would ") .. pv
                        if subj == "you" and first then out = (neg and "wouldn't you " or "would you ") .. pv
                        elseif subj and subj ~= "" then out = subj .. " " .. out end
                    end
                    setKey(pair, t, out)
                    setKey(pair, pt, "")
                    if aux then setKey(pair, aux, "") end
                    t.cond = true
                    -- 0.8.19: "kúpil by som si meč" = I would buy (myself) a sword
                    local s2 = toks[aux and i + 2 or i + 1]
                    if s2 and s2.key == "si" and not s2.acc then setKey(pair, s2, "") end
                end
            end
        end
    end
    -- "ať nechytne aggro", "nech to urobí"
    for i = 1, n - 2 do
        -- "nech to urobí" -> "nech urobí to"
        if AT_W[toks[i].key] and (toks[i + 1].key == "to" or toks[i + 1].key == "ma" or toks[i + 1].key == "mi" or OBJ_PRON[toks[i + 1].key]) and type(VK(pair, toks[i + 2])) == "number" then
            tinsert(toks, i + 2, tremove(toks, i + 1))
        end
    end
    for i = 1, n - 1 do
        local t, nx = toks[i], toks[i + 1]
        if not nx then break end   -- an earlier step joined two words
        local kind = VK(pair, nx)
        if AT_W[t.key] and PRON[kind or 0] then
            local neg, base = presentBase(tokEnglish(pair, nx), kind)
            if base then
                local sn, so = PRON[kind][1], PRON[kind][2]
                local n2 = toks[i + 2]
                -- "ať nechytne wife aggro": an English word as the subject
                if kind == 3 and n2 and pair.enWords and pair.enWords[n2.key] == 1 and not pair.phrases[n2.key] then
                    sn = "the " .. n2.orig; so = sn
                    setKey(pair, n2, "")
                end
                local out
                if neg then
                    out = "so " .. sn .. ((kind == 3) and " doesn't " or " don't ") .. base
                elseif kind == 3 or kind == 6 then
                    out = "let " .. so .. " " .. base
                else
                    out = "so " .. sn .. " " .. base
                end
                setKey(pair, t, out)
                setKey(pair, nx, "")
            end
        end
    end
    -- 0.8.9: Slovak "hej" = yes, but "hej Dresik", "hej ty", "hej lidi" and
    -- Czech "hej" = hey
    for i = 1, n do
        if toks[i].key == "hej" then
            local nx = toks[i + 1]
            if not (nx and (nx.key == "hou" or nx.key == "ho")) and (pair.czLine or (nx and (isPlaceholder(nx.key) or HEY_NEXT[nx.key]))) then setKey(pair, toks[i], "hey") end
        end
    end
    -- 0.8.11: an adjective with no noun after it is "the X one": "skús
    -- zeleného uspať" = "try to put the green one to sleep" (also the
    -- colloquial zelenýho, zelenýmu)
    if L then
        for i = 1, n do
            local t, nx, pv = toks[i], toks[i + 1], toks[i - 1]
            local k = t.key
            local e = tokEnglish(pair, t)
            local plural = strfind(k, "[yi]ch$") or strfind(k, "ejch$") or strfind(k, "[yi]mi$")
            if type(e) == "string" and not strfind(e, " ") and not VK(pair, t)
               and (strfind(k, "[eyi]ho$") or strfind(k, "[eyi]mu$") or plural)
               and (adjOnly(L.sk, k) or adjOnly(L.cs, k))
               and not (L.sk.n[k] or L.cs.n[k] or nounOf(L.sk, k) or nounOf(L.cs, k))
               and not (nx and (L.sk.n[nx.key] or L.cs.n[nx.key] or nounOf(L.sk, nx.key) or nounOf(L.cs, nx.key)
                        or adjOnly(L.sk, nx.key) or adjOnly(L.cs, nx.key)))
               and not (pv and (L.sk.n[pv.key] or L.cs.n[pv.key] or isNumber(pv.key)
                        or (pair.numberWords and pair.numberWords[pv.key]) or QUANT[pv.key]))
               -- a word after it that is not a verb is likely its noun (cudziemu hráčovi)
               and not (nx and type(tokEnglish(pair, nx)) == "string" and not VK(pair, nx)
                        and not strfind(" prosim prosimta pls rychlo hned teraz ted uz tiez taky ", " " .. nx.key .. " ", 1, true)) then
                local det = pv and (pv.key == "toho" or pv.key == "tomu" or pv.key == "tych" or pv.key == "tech" or pv.key == "tymi" or pv.key == "temi")
                -- "daj to modrému" = "give it to the blue one"
                local to = strfind(k, "mu$") and not (pv and pv.key ~= "to" and (NOUN_CTX[pv.key] or pv.key == "tomu"))
                setKey(pair, t, (to and "to " or "") .. (det and "" or "the ") .. e .. (plural and " ones" or " one"))
            end
        end
    end
    -- 0.8.14: "budem teda skúšať písať": a filler word between "budem" and
    -- the infinitive goes after the verbs ("I will write then"); "tak ...
    -- teda" at the start = "okay then"
    for i = 1, n - 2 do
        local t = toks[i]
        if VK(pair, t) == "aux" and strfind(t.key, "^n?e?bud") then
            local j, fills = i + 1, {}
            while toks[j] and j <= i + 5 do
                local u = toks[j]
                if AUX_FILL[u.key] then tinsert(fills, j)
                elseif not (OBJ_PRON[u.key] or u.key == "to" or u.key == "sa" or u.key == "si" or u.key == "se"
                    or u.key == "mi" or u.key == "nam" or u.key == "mne" or u.key == "mna") then break end
                j = j + 1
            end
            -- "budu se to učit": "se" goes with the infinitive when they make
            -- a verb together (učit se = learn)
            if toks[j] and INF(pair, toks[j]) and pair.phrases[toks[j].key .. " sa"] then
                for m = j - 1, i + 1, -1 do
                    if toks[m].key == "sa" or toks[m].key == "se" then
                        local u = tremove(toks, m)
                        j = j - 1
                        for f = 1, tgetn(fills) do if fills[f] > m then fills[f] = fills[f] - 1 end end
                        local v = pair.phrases[toks[j].key .. " sa"]
                        if type(v) == "string" then
                            setKey(pair, toks[j], (string.gsub(v, "^to ", "")))
                            pair.infinitive[toks[j].key] = true
                        else
                            tinsert(toks, j + 1, u)
                        end
                        n = tgetn(toks)
                        break
                    end
                end
            end
            if tgetn(fills) > 0 and toks[j] and INF(pair, toks[j]) then
                local e = j
                while toks[e + 1] and INF(pair, toks[e + 1]) do e = e + 1 end
                for f = tgetn(fills), 1, -1 do
                    local u = tremove(toks, fills[f])
                    e = e - 1
                    if u.key == "teda" and toks[1].key == "tak" and fills[f] > 1 then
                        setKey(pair, toks[1], "okay then")
                    else
                        if u.key == "teda" then setKey(pair, u, "then") end
                        tinsert(toks, e + 1, u)
                    end
                end
                n = tgetn(toks)
            end
        end
    end
    -- 0.8.16: passive (CT.markPassive; a global call: markMore has no upvalues left)
    ChatTranslator.markPassive(pair, toks, n)
    ChatTranslator.markReflPassive(pair, toks, n)
    ChatTranslator.markConj(pair, toks, n)
    -- 0.8.18: "keď prídeš, tak mi napíš": "tak" after a "keď" / "ak" clause is not "so"
    for i = 2, n do
        if toks[i].key == "tak" then
            for j = i - 1, 1, -1 do
                if strfind(" ked kdyz ak jestli pokial pokud ", " " .. toks[j].key .. " ", 1, true) then setKey(pair, toks[i], "then"); break end
            end
        end
    end
    -- 0.8.17: "jednu babu" = "a girl"
    for i = 1, n - 1 do
        local t, nx = toks[i], toks[i + 1]
        if strfind(" jeden jedna jedno jednu jedneho jednej jednym jednou jednom jednomu ", " " .. t.key .. " ", 1, true)
           and not strfind(" z zo alebo a ani na za do od nebo i ", " " .. nx.key .. " ", 1, true)
           and not (toks[i - 1] and strfind(" ani len iba este ešte jen uz ", " " .. toks[i - 1].key .. " ", 1, true))
           and not VK(pair, nx) and not (pair.numberWords and pair.numberWords[nx.key]) then
            local e = tokEnglish(pair, nx)
            if type(e) == "string" and e ~= "" and not strfind(e, "^the ") and not strfind(e, "^a ") then
                setKey(pair, t, strfind(e, "^[aeiouAEIOU]") and "an" or "a")
            end
        end
    end
    -- 0.8.13: "si" next to a "you" verb is reflexive, not "you are"
    -- ("to si děláš srandu", "robíš si")
    for i = 1, n do
        if toks[i].key == "si" then
            local p0, n1 = toks[i - 1], toks[i + 1]
            local n2, pp = toks[i + 2], toks[i - 2]
            local P = pair.phrases
            local covered = p0 and pp and P[pp.key .. " " .. p0.key .. " si"]
            -- a phrase with this "si" in it ("robíš si zo mňa srandu")
            for st = i - 2, i do
                if st >= 1 and not covered then
                    local pk = toks[st].key
                    for m = st + 1, i + 3 do
                        if not toks[m] then break end
                        pk = pk .. " " .. toks[m].key
                        if (m > i or (st == i - 1 and VK(pair, toks[st]) == 2)) and P[pk] then covered = true; break end
                    end
                end
            end
            if not covered and ((n1 and VK(pair, n1) == 2) or (p0 and VK(pair, p0) == 2)) then setKey(pair, toks[i], "") end
        end
    end
    -- 0.8.13: "už bude konec" = it'll be over soon, "už tam budu" = I'll be
    -- there soon, "už budeme hotoví" = we'll be done soon
    for i = 1, n - 2 do
        local t = toks[i]
        if t.key == "uz" and (i == 1 or CLAUSE_W[toks[i - 1].key]) then
            local j = i + 1
            local tam = toks[j].key == "tam" and toks[j]
            if tam then j = j + 1 end
            local b, nb = toks[j], toks[j + 1]
            local subj = b and ({ bude = "it'll be", budu = "i'll be", budem = "i'll be", budeme = "we'll be",
                budes = "you'll be", budete = "you'll be", budou = "they'll be" })[b.key]
            if subj and b.key == "bude" and not tam
               and not (nb and strfind(" konec koniec hotovo hotove hotova ready dobre fajn ok cas ", " " .. nb.key .. " ", 1, true)) then
                subj = nil
            end
            if subj and (nb or tam) and not (nb and pair.infinitive[nb.key]) then
                -- the clause ends at the next clause word
                local e = j
                for k = j + 1, n do
                    if CLAUSE_W[toks[k].key] then break end
                    e = k
                end
                local last = toks[e]
                local le = (last == b) and "" or tokEnglish(pair, last)
                if (last.key == "konec" or last.key == "koniec") then le = "over" end
                -- "už budu doma" = I'll be home soon
                if le == "at home" then le = "home" end
                if type(le) == "string" then
                    if nb and (nb.key == "konec" or nb.key == "koniec") then
                        if e == j + 1 then le = "over" else setKey(pair, nb, "over") end
                    end
                    setKey(pair, t, "")
                    if tam then setKey(pair, tam, ""); subj = subj .. " there" end
                    if last == b then
                        setKey(pair, b, subj .. " soon")
                    else
                        setKey(pair, b, subj)
                        setKey(pair, last, le .. " soon")
                    end
                end
            end
        end
    end
    -- "s mojou" / "s mojí" alone = with my wife
    for i = 1, n - 1 do
        local nx2 = toks[i + 2]
        -- (a word that goes with "mojou" ends in -ou too: s mojou ženou)
        if (toks[i].key == "s" or toks[i].key == "so") and MOJ_W[toks[i + 1].key]
           and not (nx2 and strfind(nx2.key, "ou$")) then
            setKey(pair, toks[i], "with my wife")
            setKey(pair, toks[i + 1], "")
            -- "pozerám s mojou seriál": the thing watched goes first
            if nx2 and not toks[i + 3] and L and ((type(tokEnglish(pair, nx2)) == "string" and not VK(pair, nx2) and not INF(pair, nx2)) or L.sk.n[nx2.key] or L.cs.n[nx2.key] or nounOf(L.sk, nx2.key) or nounOf(L.cs, nx2.key)) then
                tinsert(toks, i, tremove(toks, i + 2))
            end
        end
    end
    -- "pozerám (s mojou) na seriál" = "I'm watching a series (with my wife)"
    for i = 1, tgetn(toks) do
        local v = tokEnglish(pair, toks[i])
        if type(v) == "string" and strfind(v, "watch") and not strfind(v, "watch out") then
            for j = i + 1, tgetn(toks) - 1 do
                local k2 = toks[j].key
                if CLAUSE_W[k2] then break end
                if k2 == "na" then
                    local obj = tremove(toks, j + 1)
                    tremove(toks, j)
                    tinsert(toks, i + 1, obj)
                    break
                end
            end
            break
        end
    end
    -- he / she / they for a verb with no subject
    if not L then return end
    n = tgetn(toks)
    -- 0.8.17: "som" counts for its own clause only ("dnes som ju urazil,
    -- lebo ma ohovárala" = ... because she was badmouthing me)
    local auxIn = {}
    local cl = 1
    for i = 1, n do
        local k = toks[i].key
        if i > 1 and CLAUSE_W[k] then cl = cl + 1 end
        toks[i].cl = cl
        -- "si" is also "oneself" (musí si myslieť): only next to a past form
        if PAST_AUX[k] and (k ~= "si" or (toks[i - 1] and VK(pair, toks[i - 1]) == "past")
           or (toks[i + 1] and VK(pair, toks[i + 1]) == "past")) then auxIn[cl] = true end
    end
    local g = nil
    for i = 1, n do
        local t = toks[i]
        if not auxIn[t.cl] and not t.cond and VK(pair, t) == "past" then g = g or pastGender(t.key) end
        if (t.key == "je" or t.key == "bude") and toks[i + 1] then
            local a = toks[i + 1].key
            if adjOnly(L.sk, a) or adjOnly(L.cs, a) then
                if strfind(a, "a$") then g = g or "she" elseif strfind(a, "[yi]$") then g = g or "he" end
            end
        end
    end
    if not g then return end
    local i = 1
    while i <= tgetn(toks) do
        local t = toks[i]
        local start = (i == 1) or CLAUSE_W[toks[i - 1].key]
        -- 0.8.17: object clitics before the verb ("lebo ma zabil")
        local function clit(u) return u and (OBJ_PRON[u.key] or u.key == "ma" or u.key == "mi" or u.key == "to") end
        local ins = i
        if not start and clit(toks[i - 1]) then
            local b = i - 1
            while b > 1 and clit(toks[b - 1]) do b = b - 1 end
            start = (b == 1) or CLAUSE_W[toks[b - 1].key]
            if start then ins = b end
        end
        local kind = VK(pair, t)
        -- "ma" (= má) right before a verb is "me", not a verb
        if clit(t) and toks[i + 1] and VK(pair, toks[i + 1]) == "past" then kind = nil end
        local hasAux = t.cl and auxIn[t.cl]
        if start and not CLAUSE_W[t.key] and (kind == 3 or t.key == "je" or t.key == "bude"
           or (kind == "past" and not hasAux and pastGender(t.key) and not t.cond)) then
            -- the rest of the sentence: a subject (to, on, Marek ...) or "tam"
            -- "padla mi zbraň": a noun after the verb is its subject;
            -- "padla mi" is a phrase of its own (= I got)
            local subj = toks[i + 1] and pair.phrases[t.key .. " " .. toks[i + 1].key] and true or false
            for j = i + 1, tgetn(toks) do
                local k2 = toks[j].pnoun or toks[j].key
                if CLAUSE_W[k2] then break end
                -- object clitics (ma, mi, ťa ...) are never the subject
                if OBJ_PRON[k2] or k2 == "ma" or k2 == "mi" or k2 == "me" or k2 == "mne" then k2 = "\3clitic" end
                if SUBJ_W[k2] or isPlaceholder(k2, true) or (THERE_W[k2] and (t.key == "je" or t.key == "bude")) then subj = true; break end
                if pair.enWords and pair.enWords[k2] == 1 and not pair.phrases[k2] and not (L.sk.n[k2] or L.cs.n[k2])
                   and not OBJ_PRON[k2] and k2 ~= "ma" and k2 ~= "mi" and k2 ~= "me" then subj = true; break end
                if L.sk.n[k2] or L.cs.n[k2] or nounOf(L.sk, k2) or nounOf(L.cs, k2) or (GAME_NOUNS[k2] or GAME_NOUNS[tostring(tokEnglish(pair, toks[j]))]) then subj = true; break end
            end
            local pr = g
            if kind == "past" then pr = pastGender(t.key) end
            if not subj and pr ~= "it" then
                local nt = { key = "\3w:" .. pr, orig = pr }
                pair.phrases[nt.key] = pr
                tinsert(toks, ins, nt)
                i = i + 1
            end
        end
        i = i + 1
    end
end
CT._markMore = markMore

CT.englishSets = englishSets

local function markWords(pair, toks)
    if pair.talk and not pcall(CT.ctxScan, pair, toks) then pair.talk = nil; CT.ctxErrors = (CT.ctxErrors or 0) + 1 end
    pair.phrases["\3w:"] = ""
    local n = tgetn(toks)
    -- comparatives / superlatives
    for i = 1, n do
        local t = toks[i]
        local cur = tokEnglish(pair, t)
        local a, sup, adv = compareOf(pair, t.key)
        -- a hand phrase of its own ("pomalšie" = slow down) is kept;
        -- a positive gloss for a comparative form (levnější = cheap) is not
        if a and (cur == nil or cur == a or cur == "the " .. a) then
            local c = enCompare(a, sup)
            local nx, nx2 = toks[i + 1], toks[i + 2]
            if sup and nx and nx2 and (nx.key == "ako" or nx.key == "jak") and CAN_WORDS[nx2.key] then
                -- "najrýchlejšie ako viem" = "as fast as I can"
                setTok(pair, t, "as " .. a .. " as i can")
                setTok(pair, nx, ""); setTok(pair, nx2, "")
            else
                if sup and not (adv and i == n) then c = "the " .. c end
                setTok(pair, t, c)
                t.cmp = true
                if CT.extraAdj then CT.extraAdj[c] = true end
            end
        end
    end
    -- "lepšie ako nič" = "better than nothing"
    for i = 2, n do
        if toks[i].key == "ako" or toks[i].key == "jak" then
            local pv = tokEnglish(pair, toks[i - 1])
            if toks[i - 1].cmp or (type(pv) == "string" and (strfind(pv, "%aer$") or pv == "better" or pv == "worse"
               or pv == "more" or pv == "less")) then
                if not (toks[i + 1] and CAN_WORDS[toks[i + 1].key]) then setTok(pair, toks[i], "than") end
            end
        end
    end
    -- "ísť ráno" = "go in the morning"
    for i = 2, n do
        if toks[i].key == "rano" and not toks[i + 1] then
            local k = VK(pair, toks[i - 1])
            if k or INF(pair, toks[i - 1]) then setTok(pair, toks[i], "in the morning") end
        end
    end
    -- languages: "slovensky je to" = "in Slovak it is", "nerozumiem česky"
    -- = "I don't understand Czech"
    local i = 1
    while i <= tgetn(toks) do
        local t = toks[i]
        local name = LANG_ADV[t.key]
        local nx = toks[i + 1]
        local L = pair.lemmas
        local nounNext = nx and L and not NOUN_CTX[nx.key] and not strfind(" bez na do s so z zo v vo pre pro za od k ku o po pri pred pod nad ", " " .. nx.key .. " ", 1, true) and (L.sk.n[nx.key] or L.cs.n[nx.key] or nounOf(L.sk, nx.key) or nounOf(L.cs, nx.key))
        if name and not nounNext then
            local hasPo = i > 1 and toks[i - 1].key == "po"
            -- a verb of speaking / knowing on the line ("píšeš po slovensky"
            -- stays "do you write in Slovak")
            local vj
            for j = 1, tgetn(toks) do
                local v = j ~= i and tokEnglish(pair, toks[j])
                if type(v) == "string" and (strfind(v, "speak") or strfind(v, "understand") or strfind(v, "know")
                   or strfind(v, "learn") or strfind(v, "talk")) then
                    vj = j; break
                end
            end
            -- "ako sa tomu hovorí po anglicky" = "what is it called in English"
            if vj and VK(pair, toks[vj]) == 3 then
                for j = 1, tgetn(toks) do if toks[j].key == "sa" or toks[j].key == "se" then vj = nil; break end end
            end
            if hasPo then tremove(toks, i - 1); i = i - 1; if vj and vj > i then vj = vj - 1 end end
            if vj then
                setTok(pair, toks[i], name)
                if vj > i then
                    -- "česky nerozumiem" -> "nerozumiem česky"
                    local lt = tremove(toks, i)
                    tinsert(toks, vj, lt)
                    i = i - 1
                end
            else
                setTok(pair, toks[i], "in " .. name)
            end
        end
        i = i + 1
    end
    CT.markTwins(pair, toks)
    -- 0.8.38, Reflexive.lua (a fault in it must never cost the translation)
    if CT.markSaSi and not pcall(CT.markSaSi, pair, toks) then CT.sasiErrors = (CT.sasiErrors or 0) + 1 end
    CT.markReflexive(pair, toks)
    CT.markAmount(pair, toks)
    CT.markClauses(pair, toks)
    CT.markObjFirst(pair, toks)
    CT.markWhen(pair, toks)
    CT.markWordTalk(pair, toks)
    CT.markOf(pair, toks)
    CT.markImpersonal(pair, toks)
    CT.markOrder(pair, toks)
    markMore(pair, toks)
    CT.markSubject(pair, toks)
    if pair.talk and not pcall(CT.ctxRun, pair, toks) then CT.ctxErrors = (CT.ctxErrors or 0) + 1 end
end

CT._tokEnglish = function(pair, t) return tokEnglish(pair, t) end
CT._VK = function(pair, t) return VK(pair, t) end
CT._setTok = setTok
CT._INF, CT._tokEnglish, CT._VK = INF, tokEnglish, VK
CT._adj = function(L, w) return adjOnly(L, w) end
CT.CLAUSE_W = CLAUSE_W
-- for Reflexive.lua
CT._nounOf = nounOf
CT._nounAdj = function(pair, k)
    local L = pair.lemmas
    return adjOnly(L.sk, k) or adjOnly(L.cs, k) or strfind(" ten ta to ti tie moj moja moje ", " " .. k .. " ", 1, true)
end
CT._gameNoun = function(pair, t) return GAME_NOUNS[t.key] or GAME_NOUNS[tostring(tokEnglish(pair, t))] end
local function markAspect(pair, toks)
    pair.durSub = nil
    local habit, dur, refl = false, false, false
    for i = 1, tgetn(toks) do
        local k = toks[i].key
        if HABIT[k] then habit = true end
        if k == "sa" or k == "se" then refl = true end
        if DUR_WORD[k] or (DUR_ALL[k] and toks[i + 1]) then dur = true end
    end
    -- "predám ti to": a trade word with a person after it is the verb
    if toks[1] and toks[2] and TRADE[toks[1].key] and OBJ_PRON[toks[2].key] then
        local g = pair.generatedVerb and pair.generatedVerb[toks[1].key]
        if g then
            local ak = "\3verb:" .. toks[1].key
            pair.phrases[ak] = g
            pair.verbKind[ak] = 1
            toks[1].acc = ak
            toks[1].noTrade = true
        end
    end
    for i = 1, tgetn(toks) do
        local t = toks[i]
        local kind = VK(pair, t)
        if not habit and type(kind) == "number" and not pair.aspectUnknown[t.key]
           and not (refl and (kind == 3 or kind == 6)) then
            local v
            if t.acc and pair.phrases[t.acc] then v = pair.phrases[t.acc]
            elseif t.exp and pair.basePhrases then v = pair.basePhrases[t.key]
            else v = pair.phrases[t.key] end
            local pv = type(v) == "string" and progressiveOf(v, kind)
            if pv then
                local ak = "\3prog:" .. t.key
                pair.phrases[ak] = pv
                pair.verbKind[ak] = kind
                t.acc = ak
            end
        elseif dur and kind == "past" and CT.pastImpf[t.key] and PROG[CT.pastImpf[t.key]] then
            pair.durSub = CT.pastImpf[t.key]
        end
    end
end


-- Slovak or Czech? Counts words that only one of the two languages has
-- (pair.langOf) and letters only one of them uses (Czech ř ě ů, Slovak
-- ä ô ľ ĺ ŕ). Returns "CZ", "SK", or nil when the line could be either
-- ("kde je bank?"). czLine: Core's own Czech reading of the line.
local CZ_T = { chut = true, nechut = true, labut = true, pecet = true, zet = true }   -- Czech words ending in ť
function CT.SourceLang(msg, czLine)
    local pair = CT.pairs["sk-en"]
    if not pair or not pair.langOf or not msg then return nil end
    local cz, sk = 0, 0
    if strfind(msg, "[\197][\153\152\175\174]") or strfind(msg, "[\196][\155\154]") then cz = cz + 2 end
    if strfind(msg, "[\195][\164\132\180\148]") or strfind(msg, "[\196][\189\190\185\186]") or strfind(msg, "[\197][\148\149]") then sk = sk + 2 end
    local dg = pair.slotTables and pair.slotTables.dungeon
    for w in gfind(msg, "[%w'\128-\255]+") do
        local rk = rawKey(pair, w)
        local v = pair.langOf[rk]
        if dg and dg[rk] then v = nil end
        if v == 1 then sk = sk + 1 elseif v == 2 then cz = cz + 1 end
        -- a Slovak infinitive (čistiť, upratovať): Czech ones end in -t
        if strsub(w, -2) == "\197\165" and strlen(rk) >= 4 and strfind(rk, "[aeiuy]t$") and not CZ_T[rk] then
            sk = sk + 2
        end
    end
    if czLine then cz = cz + 1 end
    if cz > sk then return "CZ" end
    if sk > cz then return "SK" end
    return nil
end
-- Chat abbreviations of English players that no word list has
local EN_CHAT = { lfg = 1, lfm = 1, lf = 1, wts = 1, wtb = 1, wtt = 1, pst = 1, brb = 1,
    thx = 1, plz = 1, pls = 1, idk = 1, np = 1, gz = 1, grats = 1, inv = 1,
    oom = 1, omw = 1, ofc = 1, imo = 1, btw = 1, nvm = 1,
    -- 0.8.8: "nn" (night night) was read as Czech "nn" = no
    nn = 1, gn = 1, nite = 1, sec = 1, gg = 1, wp = 1, gj = 1, gl = 1, hf = 1, mb = 1, sry = 1,
    cya = 1, wb = 1, lol = 1, lmao = 1, rofl = 1, ez = 1, kk = 1, m8 = 1, tyvm = 1, ttyl = 1, bbl = 1 }

-- An English line with a word or two that also look Slovak or Czech
-- ("lfm WC, heal/dps", "Kryso lol. good one"): more clearly English words
-- than Slovak or Czech ones. Words this translator knows as game words
-- (tank, heal, loot, ready) count for neither side, and so do words both
-- languages use (to, a, no). A line with Slovak or Czech letters is never
-- English.
function CT.EnglishLine(pair, msg)
    local ew = pair.enWords
    if not ew or not next(ew) then return false end
    if strfind(msg, "[\195-\197][\128-\191]") then return false end
    msg = CT.soundRuns(pair, msg, function() return "" end)
    local sounds = CT.soundWords(pair, msg)
    local en, sl = 0, 0
    -- 0.8.8: only chat shorthand, "ty" (thank you) included: "nn ty", "gg ty"
    local short, other = 0, 0
    for w in gfind(msg, "[%w'\128-\255]+") do
        local k = rawKey(pair, w)
        if EN_CHAT[k] then short = short + 1 elseif k ~= "ty" then other = other + 1 end
    end
    if short > 0 and other == 0 then return true end
    local dg = pair.slotTables and pair.slotTables.dungeon
    for w in gfind(msg, "[%w'\128-\255]+") do
        local k = rawKey(pair, w)
        if not isNumber(k) and not (dg and dg[k]) then
            local v = ew[k]
            local known = pair.phrases[k] or pair.expand[k] or (pair.fallback and pair.fallback[k]) or (pair.langOf and pair.langOf[k])
            if not known then
                for name, tbl in pairs(pair.slotTables) do
                    if tbl[k] then known = true; break end
                end
            end
            if v == 1 or (not v and EN_CHAT[k]) or strfind(k, "^lf%d+m$") then
                if not known or EN_CHAT[k] or strfind(k, "^lf%d+m$") then en = en + 1 end
            elseif not v and known then
                if not (sounds and sounds[k]) then sl = sl + 1 end
            end
        end
    end
    return en > sl
end

-- 0.8.29: the preposition English wants after a word. Slovak and Czech say
-- "myslím NA teba", "hrdý NA", "dôvod NA", "strach Z": word=wrong>right,
-- "-" for no preposition at all (remember on me -> remember me).
local PREP_FIX = {}
for w, a, b in gfind("think=on>about thinks=on>about thinking=on>about thought=on>about proud=on>of annoyed=on>at angry=on>at "
    .. "mad=on>at pissed=on>at jealous=on>of money=on>for look=on>at looks=on>at looked=on>at looking=on>at forward=for>to forward=on>to "
    .. "ready=on>for prepared=on>for question=on>for questions=on>for laugh=on>at laughs=on>at laughing=on>at laughed=on>at "
    .. "ask=on>about asks=on>about asked=on>about asking=on>about good=in>at better=in>at best=in>at bad=in>at "
    .. "reason=on>for reasons=on>for chance=on>for chances=on>for recipe=on>for recipes=on>for allergic=on>to used=on>to "
    .. "fear=from>of afraid=from>of remember=on>- remembers=on>- remembered=on>- marry=with>- married=with>- enter=to>- entered=to>- "
    .. "answer=on>to answers=on>to reply=on>to replied=on>to react=on>to reacted=on>to reaction=on>to right=on>to "
    .. "forget=on>about forgot=on>about forgotten=on>about complain=on>about complained=on>about complaining=on>about "
    .. "depends=from>on depend=from>on focus=to>on wait=on>for waiting=on>for waited=on>for time=on>for "
    .. "nerves=on>for patience=on>for idea=on>for tip=on>for tips=on>for plan=on>for appetite=on>for shoot=on>at shooting=on>at shot=on>at yell=on>at yelling=on>at",
    "(%a+)=(%a+)>([%a%-]+)") do
    PREP_FIX[w .. " " .. a] = b
end
function CT.wishA(v, mid, what)
    if (mid ~= "" and not strfind(mid, "^%a+ $") and not strfind(mid, "^%a+ %a+ $")) or strfind(" " .. mid, " a $") or strfind(what, "^for ") then
        return v .. " " .. mid .. what   -- as it was (nil would be "" in Lua 5.0)
    end
    return v .. " " .. mid .. "a " .. what
end
-- 0.8.41: two words the word lists cannot tell apart.
-- "len ja mám kľúč" = Only I have the key ("práve som prišiel" = I just came).
-- Czech "ve středu" = on Wednesday (read like the Slovak "v stredu"), but it
-- stays "in the middle" where somebody stands (stůj ve středu, boss je ve
-- středu) or a place follows (ve středu mapy).
-- (one table: this file is at Lua's limit of 200 local variables)
CT.OM = {}
CT.OM.LEN_PRON = keySet("ja ty on ona ono my vy oni ony")
CT.OM.LEN = keySet("len jen jenom enom")
CT.OM.STANDS = keySet("stoj stuj stojte stujte stojim stojis stoji stojime stojite stoja stat stal stala stali postav postavte postavit zostan zostante zustan zustante zostat zustat drz drzte")
CT.OM.IS_AT = keySet("je su sou jsou stoji")
CT.OM.PARTS = keySet("mapy mistnosti miestnosti haly ringu areny mesta lesa mostu kruhu jeskyne jaskyne tabora hradu jezera obrazovky salu sveta chodby skupiny")
CT.OM.MOBS = keySet("boss bossa mob mobi moby mobove add addi addy portal truhla chest totem")
function CT.onlyMiddle(pair, toks)
    local stand, mob
    for i = 1, tgetn(toks) do
        local t, nx = toks[i], toks[i + 1]
        local k, o = t.key, CT.stripAccents(CT.lower(t.orig or ""))
        if nx and CT.OM.LEN[o] and CT.OM.LEN_PRON[nx.key] then
            setKey(pair, t, "only")
        elseif nx and o == "ve" and nx.key == "stredu" and not stand and not (mob and toks[i - 1] and CT.OM.IS_AT[toks[i - 1].key])
           and not (toks[i + 2] and CT.OM.PARTS[CT.stripAccents(CT.lower(toks[i + 2].orig or ""))]) then
            t.key = "v"
        end
        if CT.OM.STANDS[o] or CT.OM.STANDS[k] then stand = true end
        if CT.OM.MOBS[o] or CT.OM.MOBS[k] then mob = true end
    end
end
function CT.fixPreps(s)
    local ws = {}
    for w in gfind(s, "%S+") do tinsert(ws, w) end
    for i = 1, tgetn(ws) - 2 do
        if ws[i] ~= "" then
        local a, nx = strlower(ws[i]), strlower(ws[i + 2])
        local r = PREP_FIX[a .. " " .. ws[i + 1]]
        -- "good in the morning", "better in summer" are about time or place;
        -- only a game activity or "it / that" is a skill
        if r == "at" and ws[i + 1] == "in" and not strfind(" pvp pve it that this healing tanking dueling raids everything something ",
            " " .. strgsub(nx, "%p", "") .. " ", 1, true) then r = nil end
        -- "right on time", "look on the bright side", "a look on ..."
        if a == "right" and not (ws[i - 1] and strfind(" a the no any have ", " " .. strlower(ws[i - 1]) .. " ", 1, true)) then r = nil end
        if a == "time" and ws[i - 1] and strlower(ws[i - 1]) == "much" then r = nil end
        if nx == "time" or nx == "monday" or nx == "purpose" then r = nil end
        -- 0.8.41: "I have time on Friday" (only Monday was known here);
        -- "think about Saturday", "plan for Saturday" keep their word
        if r and a == "time" and strfind(" tuesday wednesday thursday friday saturday sunday ", " " .. strgsub(nx, "%p", "") .. " ", 1, true) then r = nil end
        if r == "-" then ws[i + 1] = "" elseif r then ws[i + 1] = r end
        if (a == "time") and ws[i + 1] == "to" and nx == "the" then ws[i + 1] = "for" end
        end
    end
    s = strgsub(tconcat(ws, " "), "  +", " ")
    -- "enjoy to play" = enjoy playing
    s = strgsub(s, "( [Ee]njoy%a*) to (%a+)", function(e, v)
        if strfind(ING_DBL, " " .. v .. " ", 1, true) then v = v .. strsub(v, -1)
        elseif strfind(v, "[^e]e$") then v = strsub(v, 1, -2) end
        return e .. " " .. v .. "ing"
    end)
    s = strgsub(s, "([Ee])ntered the guild", function(e) return (e == "E" and "J" or "j") .. "oined the guild" end)
    -- 0.8.41: "Just I came" = I just came; "have to still to feed" = still
    -- have to feed; "better than my" = better than mine
    s = strgsub(s, "^([Jj])ust (%a+) ", function(j, p)
        if strfind(" i we you he she they ", " " .. strlower(p) .. " ", 1, true) then
            if j == "J" and p ~= "I" then p = strupper(strsub(p, 1, 1)) .. strsub(p, 2) end
            return p .. " just "
        end
        return j .. "ust " .. p .. " "   -- (nil would delete the match in Lua 5.0)
    end)
    s = strgsub(s, " have to still to ", " still have to ")
    s = strgsub(s, " has to still to ", " still has to ")
    s = strgsub(s, " must still to ", " still must ")
    s = strgsub(s, " than my([%.,!%?])", " than mine%1")
    s = strgsub(s, " than my$", " than mine")
    s = strgsub(s, " than your([%.,!%?])", " than yours%1")
    s = strgsub(s, " than your$", " than yours")
    -- weekdays take a capital ("on friday")
    if strfind(s, "day", 1, true) then
        s = " " .. s .. " "
        -- twice: "saturday sunday" share the space between them
        for _ = 1, 2 do
            s = strgsub(s, "([^%a])([mtwfs]%a+day)([^%a])", function(a, d, b)
                if strfind(" monday tuesday wednesday thursday friday saturday sunday ", " " .. d .. " ", 1, true) then
                    d = strupper(strsub(d, 1, 1)) .. strsub(d, 2)
                end
                return a .. d .. b
            end)
        end
        s = strsub(s, 2, -2)
    end
    s = strgsub(s, " it to do$", " to do it")
    s = strgsub(s, " it to do([%.!%?])", " to do it%1")
    s = strgsub(s, " be problem", " be a problem")
    s = strgsub(s, " do a mistake", " make a mistake")
    s = strgsub(s, " did a mistake", " made a mistake")
    s = strgsub(s, "^Depends it on", "It depends on")
    -- 0.8.40: "prajem všetkým veselé vianoce" = I wish everyone a merry Christmas
    s = strgsub(s, "([Ww]ish%a*) ([^%.,!%?]-)(%a+ Christmas)", CT.wishA)
    s = strgsub(s, "([Ww]ish%a*) ([^%.,!%?]-)(happy new year)", CT.wishA)
    s = strgsub(s, "(Christmas and) (happy new year)", "%1 a %2")
    s = strgsub(s, " a baby Jesus", " baby Jesus")
    s = strgsub(s, "([Ww]ish%a*) ([^%.,!%?]-)(nice evening)", CT.wishA)
    s = strgsub(s, "([Ww]ish%a*) ([^%.,!%?]-)(nice day)", CT.wishA)
    s = strgsub(s, "([Ww]ish%a*) ([^%.,!%?]-)(nice weekend)", CT.wishA)
    if strfind(s, "[Cc]hristmas") then
        -- "vianoce" is plural in Slovak and Czech
        s = strgsub(s, "([Cc])hristmas are ", "%1hristmas is ")
        s = strgsub(s, "([Ww])hen are they Christmas", "%1hen is Christmas")
        s = strgsub(s, "([Tt])hey are (%a* ?)Christmas", function(t, a) return (t == "T" and "It" or "it") .. " is " .. a .. "Christmas" end)
        s = strgsub(s, "([Hh])e is (%a* ?)Christmas", function(h, a) return (h == "H" and "It" or "it") .. " is " .. a .. "Christmas" end)
        -- "aj vám veselé vianoce", "veselé vianoce aj tebe"
        s = strgsub(s, "^(%s*)[Aa]lso you (%a+) Christmas", function(sp, a) return sp .. a .. " Christmas to you too" end)
        s = strgsub(s, "Christmas also you", "Christmas to you too")
    end
    return s
end

local NEW_SENT = keySet("Chce Chcem Chci Kde Kdy Kedy Jak Ako Musim Potrebujem Potrebuju Nevim Neviem Mam Nemam")
function CT.Translate(pairId, msg, opts)
    local pair = CT.pairs[pairId]
    if not pair or not msg or msg == "" then return nil end
    opts = opts or {}
    -- 0.8.23: an en / em dash is read like "-" ("Pes – priateľ človeka")
    msg = strgsub(msg, "\226\128[\147\148]", "-")
    -- 0.8.17: "už sa blížim k cieľu im already approaching the goal": the
    -- player typed the English too, after the Slovak. Only the Slovak part is
    -- translated; an English part as long as it (his own translation) is left
    -- out, a short one is kept as typed.
    if pair.enWords and not opts.noTail then
        local ws = {}
        for a, w, b in gfind(msg, "()([%w'\128-\255]+)()") do tinsert(ws, { a = a, w = w }) end
        local nw = tgetn(ws)
        local t0 = nw + 1
        local foreign = 0
        local EXTRA = " im ill dont cant ive youre thats whats wont didnt isnt doesnt "
        while t0 > 1 do
            local w = ws[t0 - 1].w
            if strfind(w, "[\128-\255]") then break end
            local k = string.lower(w)
            if not (pair.enWords[k] or pair.phrases[k] == k or strfind(EXTRA, " " .. k .. " ", 1, true)) then break end
            if pair.phrases[rawKey(pair, w)] == nil then foreign = foreign + 1 end
            t0 = t0 - 1
        end
        local tail = nw - t0 + 1
        if t0 > 2 and ((tail >= 3 and foreign >= 2) or (tail == 2 and foreign >= 1 and strfind(EXTRA, " " .. string.lower(ws[t0].w) .. " ", 1, true))) then
            local head = strsub(msg, 1, ws[t0].a - 1)
            opts.noTail = true
            local r1, r2, r3, r4 = CT.Translate(pairId, head, opts)
            opts.noTail = nil
            if r1 and tail * 10 < (t0 - 1) * 6 then r1 = r1 .. " " .. strsub(msg, ws[t0].a) end
            return r1, r2, r3, r4
        end
    end

    -- 0.8.28: Slovak and Czech always write a comma before "aby"; English has
    -- none, and the words on both sides belong together ("chcem, aby si mi
    -- pomohol" = I want you to help me)
    if pair.englishGrammar then msg = strgsub(msg, "%s*,(%s*[Aa][Bb][Yy])", " %1") end
    -- 0.8.29: a new sentence with no full stop before it ("... jednoduseji
    -- Chce to cvik")
    if pair.englishGrammar then
        msg = strgsub(msg, "(%l) (%u%l+) ", function(a, w)
            if NEW_SENT[w] then return a .. ". " .. w .. " " end
            return a .. " " .. w .. " "
        end)
    end

    if pair.enWords and CT.EnglishLine(pair, msg) then return nil end
    -- "oni čistia/they are cleaning": the player wrote the English too
    if pair.enWords and strfind(msg, "/", 1, true) then
        for side in gfind(msg, "[^/]+") do
            local en, other = 0, 0
            for w in gfind(side, "[%w'\128-\255]+") do
                local k = rawKey(pair, w)
                if pair.enWords[k] == 1 and not pair.phrases[k] then en = en + 1
                elseif not pair.enWords[k] then other = other + 1 end
            end
            if en >= 2 and other == 0 then return nil end
        end
    end

    -- a Czech line (Czech-only words or letters ř ě ů) reads words spelled
    -- like a different Slovak word the Czech way
    pair.czLine = false
    local base = nil
    if pair.czechSignal then
        local czl = strfind(msg, "[\197][\153\152]") or strfind(msg, "[\196][\155\154]") or strfind(msg, "[\197][\175\174]")
        if not czl then
            for w in gfind(msg, "[%w'\128-\255]+") do
                local rk = rawKey(pair, w)
                if pair.czechSignal[rk] then czl = true; break end
            end
        end
        if not czl then
            -- "kupuju runecloth": a line that starts with a verb ending in -uju
            -- (Czech "I buy", Slovak "they buy" without accents) is Czech
            local _, _, first = strfind(msg, "^%s*([%w'\128-\255]+)")
            if first then
                local rk = rawKey(pair, first)
                if strfind(rk, "[aiu]ju$") and strsub(first, -2) ~= "\195\186" and ((pair.czechExpand and pair.czechExpand[rk]) or (pair.czechOverlay and pair.czechOverlay[rk])) then
                    czl = true
                end
            end
        end
        if not czl and CT.czech1sg then
            -- "budu tam", "kde najdu trenera": Czech "I will / I find" is
            -- spelled like Slovak "they will / they find"; chat says "I" far
            -- more often, so read it the Czech way unless a Slovak-only word
            -- (som, zajtra, oni ...) is on the line
            local hit = false
            for w in gfind(msg, "[%w'\128-\255]+") do
                local rk = rawKey(pair, w)
                if CT.slovakOnly and CT.slovakOnly[rk] then hit = false; break end
                -- "budú", "nájdu" with ú at the end: Slovak spelling
                if strsub(w, -2) == "\195\186" then hit = false; break end
                if CT.czech1sg[rk] then hit = true end
            end
            if hit then czl = true end
        end
        if czl then
            pair.czLine = true
            base = { pair.phrases, pair.verbKind, pair.infinitive, pair.expand }
            if pair.czechOverlay and next(pair.czechOverlay) then
                pair.phrases = setmetatable(pair.czechOverlay, { __index = base[1] })
                pair.verbKind = setmetatable(pair.czechKinds, { __index = base[2] })
                pair.infinitive = setmetatable(pair.czechInf, { __index = base[3] })
                pair.basePhrases = base[1]
                pair.baseVerbKind, pair.baseInfinitive = base[2], base[3]
            end
            if pair.czechExpand and next(pair.czechExpand) then
                pair.expand = setmetatable(pair.czechExpand, { __index = base[4] })
            end
        end
    end
    -- Main.lua reads this to tell Czech lines from Slovak ones
    CT.lastLineCzech = pair.czLine and true or false
    pair.inLine = true
    -- the lines before this one (Context.lua); nil = the line on its own
    pair.talk = pair.englishGrammar and CT.ctxStart and CT.ctxStart(pair, opts, msg) or nil
    -- 0.8.23: the whole line, for pairs split by a comma ("buď ..., alebo ...")
    pair.lineText, pair.conjAni, pair.linePast, pair.subjG, pair.subjLast, pair.subjObj, pair.subjOpen = strlower(msg), nil, nil, nil, nil, nil, nil
    local ok, r1, r2, r3, r4 = pcall(translateImpl, pair, msg, opts)
    -- 0.8.42: a fault in a sentence rule must not cost the line: once more
    -- without the rules that rebuild sentences
    if not ok and pair.englishGrammar then
        CT.plainRetry = true
        CT.retries = (CT.retries or 0) + 1
        ok, r1, r2, r3, r4 = pcall(translateImpl, pair, msg, opts)
        CT.plainRetry = nil
    end
    pair.inLine, pair.lineText, pair.conjAni = nil, nil, nil
    if base then
        pair.phrases, pair.verbKind, pair.infinitive, pair.expand = base[1], base[2], base[3], base[4]
        pair.basePhrases = nil
        pair.baseVerbKind, pair.baseInfinitive = nil, nil
    end
    pair.czLine = false
    if pair.talk then
        if ok and r1 then r1 = CT.ctxFinish(pair, r1) end
        pair.talk = nil
    end
    if not ok then error(r1, 0) end
    -- 0.8.43: whole everyday lines (Phrases.lua)
    if pair.englishGrammar and CT.wholeLines and not CT.plainRetry then
        local ok2, w = pcall(CT.wholeLines, msg, r1, opts)
        if ok2 then r1 = w else CT.wholeErrors = (CT.wholeErrors or 0) + 1 end
    end
    return r1, r2, r3, r4
end

translateImpl = function(pair, msg, opts)
    local store = {}
    local text = protect(msg, store, pair, opts.names)
    pair.store = store
    local sounds = pair.englishGrammar and CT.soundWords(pair, text) or nil

    local outParts = {}
    local known, unknown = 0, 0
    local evidence = not pair.needEvidence
    local short, weakSeen = { n = 0 }, 0
    pair.fuzzyBudget = 8
    pair.natHit, pair.natNoun, pair.natWait, pair.natSeg = nil, nil, nil, nil
    local segVerb = false   -- a verb in the parts before this comma
    pair.firstVK = nil   -- kind of the line's first word (1 = "I" form), for FixEnglish
    local pos, len = 1, strlen(text)
    while pos <= len do
        -- next sentence separator
        local s, e = strfind(text, "[%.,!%?;:]+", pos)
        local segment, sep
        if s then
            segment = strsub(text, pos, s - 1)
            sep = strsub(text, s, e)
            pos = e + 1
        else
            segment = strsub(text, pos)
            sep = ""
            pos = len + 1
        end
        local toks = CT.tokenize(pair, segment)
        if sounds then
            for i = 1, tgetn(toks) do
                if sounds[strlower(toks[i].orig or "")] then toks[i].sound = true end
            end
        end
        pair.sepAsk = strfind(sep, "?", 1, true) and true or false   -- for CT.markClauses
        pair.prevVerb = segVerb
        for i = 1, tgetn(toks) do if VK(pair, toks[i]) then segVerb = true end end
        if strfind(sep, "[%.!%?;:]") then segVerb = false end
        pair.natBreak = strfind(sep, "[%.!%?;:]") and true or nil   -- for Natural.lua
        if pair.firstVK == nil then pair.firstVK = (toks[1] and VK(pair, toks[1])) or false end
        -- forms no list holds: find their dictionary word (upratoval -> upratovať)
        if pair.lemmas then
            for i = 1, tgetn(toks) do
                local k = toks[i].key
                if pair.phrases[k] == nil and not isNumber(k) and not isPlaceholder(k) then
                    local p0 = toks[i - 1]
                    CT.Analyze(pair, k, (pair.fallback and pair.fallback[k]) or (pair.fallbackCz and pair.fallbackCz[k]),
                        p0 and NOUN_CTX[p0.key])
                end
            end
        end
        if pair.accExact then
            for i = 1, tgetn(toks) do
                -- used only where the word stands alone, so phrases of
                -- several words still match
                local a = pair.accExact[CT.lower(toks[i].orig)]
                if a then toks[i].acc = a end
            end
        end
        -- 0.8.26: a typo with two possible fixes: the words around it decide
        if pair.typos then CT.typoContext(pair, toks) end
        if pair.lemmas then CT.onlyMiddle(pair, toks) end
        if pair.idioms then CT.matchIdioms(pair, toks) end
        -- 0.8.42: sentences English builds in another way (Natural.lua)
        if pair.englishGrammar and CT.natTokens and not CT.plainRetry and not pcall(CT.natTokens, pair, toks) then CT.natErrors = (CT.natErrors or 0) + 1 end
        -- 0.8.43: phrases learnt from real sentences (Phrases.lua)
        if CT.phraseList and pair.englishGrammar then CT.matchPhrases(pair, toks) end
        -- "otcov meč" = father's sword, but "bez otcov" = without fathers:
        -- a possessive spelled like a noun form is read as possessive only
        -- right before a noun, and not after a preposition or "veľa"
        if pair.lemmas then
            local L = pair.czLine and pair.lemmas.cs or pair.lemmas.sk
            local L2 = pair.czLine and pair.lemmas.sk or pair.lemmas.cs
            for i = 1, tgetn(toks) do
                local t, nx, p0 = toks[i], toks[i + 1], toks[i - 1]
                local k = t.key
                -- 0.8.5: "otcov veľký meč": look past an adjective for the
                -- noun ("vlkov celú noc" = wolves, all night)
                if nx and (adjOnly(L, nx.key) or adjOnly(L2, nx.key)) then
                    -- a bare "-ov" / "-in" goes with a masculine word only
                    -- (otcov veľký meč), not "celú noc"
                    if (strfind(k, "ov$") or strfind(k, "in$")) and not strfind(nx.key, "[yi]$") then nx = nil
                    else nx = toks[i + 2] end
                end
                -- Czech otcův is always "father's"
                local always = strfind(k, "uv$") and not t.pre
                if always or (nx and (strfind(k, "ov[ie]?$") or strfind(k, "in[ae]?$"))
                   and (L.n[nx.key] or nounOf(L, nx.key) or nounOf(L2, nx.key)) and not (p0 and ((NOUN_CTX[p0.key] and not strfind(k, "ove$")) or QUANT[p0.key] or strfind(p0.key, "^%d")))
                   and not t.pre and not nx.pre) then
                    local ps = possOf(L, k) or possOf(L2, k)
                    if ps then
                        local ak = "\3poss:" .. k
                        pair.phrases[ak] = ps
                        t.acc = ak
                    end
                end
            end
        end
        if pair.lemmas then markWords(pair, toks); markAspect(pair, toks) end
        -- "môžeš mi pomôcť" -> "môžeš pomôcť mi": English puts the object
        -- pronoun after the verb ("can you help me")
        reorder(pair, toks)
        -- 0.8.27: English -> Slovak/Czech grammar (EnGrammar.lua): cases,
        -- verb persons and tenses for single words
        -- a fault in it must never cost the translation: the words are then
        -- translated as before 0.8.27
        if pair.grammarLang and CT.EnGrammarRun and not pcall(CT.EnGrammarRun, pair, toks) then
            for gi = 1, tgetn(toks) do toks[gi].gv, toks[gi].gdrop = nil, nil end
            toks.gfin, toks.tplLock = nil, nil
            CT.grammarErrors = (CT.grammarErrors or 0) + 1
        end
        if CT.DEBUGTOKS then CT.DEBUGTOKS(pair, toks) end
        if tgetn(toks) > 0 then
            -- 0.8.27: a verb the grammar step put in its person and tense
            -- beats a template's fixed verb ("i will <verb>" = "Budem ...")
            local res, k, u
            if not toks.gfin or toks.tplLock then res, k, u = tryTemplates(pair, toks) end
            if not res then
                res, k, u = greedy(pair, toks, 1, tgetn(toks))
                if toks.question and toks.gfin and not strfind(res, "%?%s*$") then res = res .. "?" end
            end
            known = known + k
            unknown = unknown + u
            if not evidence then evidence = hasEvidence(pair, toks) or pair.natHit end
            if pair.englishGrammar then weakSeen = weakSeen + shortWords(pair, toks, short) end
            local prev = outParts[tgetn(outParts)]
            if prev and strfind(prev, ",$") then res = lowerFirst(res) end
            if prev and strfind(prev, "[%.!%?]$") then res = upperFirst(res) end
            tinsert(outParts, res)
        end
        if sep ~= "" then
            -- glue punctuation to the previous word
            local n = tgetn(outParts)
            if n > 0 then
                -- templates may already end in "?" or "!"
                if strfind(sep, "^[%?!%.]") then
                    outParts[n] = strgsub(outParts[n], "[%?!%.]+$", "")
                end
                outParts[n] = outParts[n] .. sep
            end
        end
    end

    if short.sure or (short.clear and (short.n >= 2 or (pair.talk and pair.talk.slavic))) then evidence = true end
    -- 0.8.48: "To je Jake" = That's Jake
    if CT.keptName and not evidence and (CT.keptName == 2 and weakSeen > 0 or short.je and strfind(" " .. strgsub(strlower(CT.stripAccents(msg)), "[%p]", " ") .. " ", " to ", 1, true)) then evidence = true end
    -- a line of weak words only: they are what was understood
    if known == 0 and evidence and weakSeen > 0 and (short.n > 0) then known = weakSeen end
    if known == 0 or not evidence then return nil end
    local ratio = known / (known + unknown)
    -- letters only this language uses (č š ž ...) prove the language
    local sure = false
    local sig = pair.signalLetters
    if sig then
        for i = 1, tgetn(sig) do
            if strfind(msg, sig[i], 1, true) then sure = true; break end
        end
    end
    local result = tconcat(outParts, " ")
    result = strgsub(result, "%s+", " ")
    result = strgsub(result, "^%s+", "")
    result = strgsub(result, "%s+$", "")
    if pair.englishQuestions then result = fixQuestions(result) end
    -- small grammar fixes on the output ("can to go" -> "can go", "i" -> "I")
    local post = pair.post
    if post then
        result = " " .. lowerFirst(result) .. " "
        for i = 1, tgetn(post) do
            local a, b = post[i][1], post[i][2]
            -- run twice: neighbouring matches share a space
            result = strgsub(result, a, b)
            result = strgsub(result, a, b)
        end
        -- "mal som teraz" = "I just had": "now" right after a past verb
        if pair.justNow and CT.englishBase then
            result = strgsub(result, " ([iI]) (%a+) now ", function(s, v)
                if isEnPast(v) then return " " .. s .. " just " .. v .. " " end
                return " " .. s .. " " .. v .. " now "
            end)
            result = strgsub(result, " right now ([iI]) (%a+) ", function(s, v)
                if isEnPast(v) then return " " .. s .. " immediately " .. v .. " " end
                return " right now " .. s .. " " .. v .. " "
            end)
            -- "prišiel hneď" = "came right away"
            result = strgsub(result, " (%a+) right now ", function(v)
                if isEnPast(v) then return " " .. v .. " right away " end
                return " " .. v .. " right now "
            end)
            -- "som ešte upratoval" = "I also cleaned up", not "cleaned up still"
            result = strgsub(result, " ([iI]) (%a+) still ", function(s, v)
                if isEnPast(v) then return " " .. s .. " also " .. v .. " " end
                return " " .. s .. " " .. v .. " still "
            end)
            result = strgsub(result, " ([iI]) (%a+) up still ", function(s, v)
                if isEnPast(v) then return " " .. s .. " also " .. v .. " up " end
                return " " .. s .. " " .. v .. " up still "
            end)
        end
        result = strgsub(result, "^ ", "")
        result = strgsub(result, " $", "")
        -- 0.8.5: "robil som to celý deň" = "I was doing it all day"
        if pair.durSub then
            local b = pair.durSub
            local pt, g = enPast(b), PROG[b]
            local done = false
            -- (Lua 5.0: a gsub function must return a string, nil deletes)
            result = strgsub(" " .. result .. " ", " (%a+) " .. pt .. " ", function(sj)
                local l = strlower(sj)
                if not done and (l == "i" or l == "he" or l == "she" or l == "it") then done = true; return " " .. sj .. " was " .. g .. " " end
                if not done and (l == "you" or l == "we" or l == "they") then done = true; return " " .. sj .. " were " .. g .. " " end
                return " " .. sj .. " " .. pt .. " "
            end)
            result = strsub(result, 2, -2)
            pair.durSub = nil
        end
        if pair.englishGrammar then
            result = CT.FixEnglish(pair, result)
            -- 0.8.13: clock times take no article ("at quarter past seven")
            result = strgsub(result, "(%a) the quarter (%a+) ", "%1 quarter %2 ")
            result = strgsub(result, "(%a) the half past ", "%1 half past ")
            result = strgsub(result, " a quarter (%a+) ", " quarter %1 ")
            result = strgsub(result, "^[Ii]s a quarter ", "it's quarter ")
            result = strgsub(result, "^[Ii]s quarter ", "it's quarter ")
            result = strgsub(result, "^[Ii]s half past ", "it's half past ")
            -- 0.8.16: fixed phrases take no article
            result = strgsub(result, "([Ii]n) the case of", "%1 case of")
            result = strgsub(result, "([Ii]n) the terms of", "%1 terms of")
            result = strgsub(result, "([Ff]or) the example", "%1 example")
            result = strgsub(result, "([Ff]or) an example", "%1 example")
            result = strgsub(result, "approaching to ", "approaching ")
            result = ChatTranslator.fixPreps(result)
            if CT.fixParticle then result = CT.fixParticle(result) end
            result = strgsub(result, " a (%a+) praise", " %1 praise")
            -- 0.8.28: the word "to write"
            result = strgsub(result, '([Aa]) word "', function(a) return (a == "A" and "The" or "the") .. ' word "' end)
            -- 0.8.20: "nikdy som nevidel" = I never saw (no double negative)
            result = ChatTranslator.fixNever(result)
            -- 0.8.18: "when someone will write" -> "when someone writes"
            if not strfind(result, "?", 1, true) then
            result = strgsub(result, "([Ww]hen) (%a+) will (%a+)", function(w, sj, v)
                local l = CT.lower(sj)
                if strfind(" he she it someone somebody anyone anybody nobody everyone everybody ", " " .. l .. " ", 1, true) then
                    if strfind(v, "[sxz]$") or strfind(v, "[cs]h$") or strfind(v, "o$") then v = v .. "es"
                    elseif strfind(v, "[^aeiou]y$") then v = strsub(v, 1, -2) .. "ies" else v = v .. "s" end
                    return w .. " " .. sj .. " " .. v
                elseif strfind(" i you we they ", " " .. l .. " ", 1, true) then
                    return w .. " " .. sj .. " " .. v
                end
                return w .. " " .. sj .. " will " .. v
            end)
            result = strgsub(result, "([Ww]hen) (%a+)'ll (%a+)", "%1 %2 %3")
            result = strgsub(result, "([Ww]hen) will (%a+) (%a+)", "%1 %2 %3")
            end
        end
    end
    result = restore(result, store)
    result = upperFirst(result)
    if pair.englishGrammar and CT.natEnglish then
        local okn, better = pcall(CT.natEnglish, result, msg)
        if okn then result = upperFirst(better) else CT.natErrors = (CT.natErrors or 0) + 1 end
    end
    if opts.noAccents then result = CT.stripAccents(result) end
    -- words that were not translated: colour them, or drop only the marks
    result = strgsub(result, "\1", opts.unknownStart or "")
    result = strgsub(result, "\2", opts.unknownEnd or "")
    return result, ratio, known, sure
end
