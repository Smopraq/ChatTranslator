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

local function isPlaceholder(k)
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
    for w in gfind(text, "[%w'\128-\255]+") do
        tinsert(out, w)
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
function CT.tokenize(pair, text)
    local toks = {}
    local words = rawWords(text)
    for i = 1, tgetn(words) do
        local keys = expandWordImpl(pair, words[i])
        local n = tgetn(keys)
        for j = 1, n do
            local orig = nil
            local weak = pair.weak and pair.weak[keys[j]] or false
            if n == 1 then
                orig = words[i]
                weak = weak or (pair.weak and pair.weak[rawKey(pair, words[i])]) or false
            end
            tinsert(toks, { key = keys[j], orig = orig or keys[j], weak = weak,
                            exp = (n > 1 or keys[j] ~= rawKey(pair, words[i])) or nil })
        end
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
        -- a generated form that is also a word of the other language
        -- ("more", "pet") is left out: it would make English lines look
        -- Slovak. One that is the same in both ("quest") is weak.
        local other = def.otherPair and CT.pairs[def.otherPair]
        pair.genWeak = {}
        for k, v in pairs(g) do
            if pair.phrases[k] == nil and not (other and other.phrases[k]) then
                pair.phrases[k] = v
                if k == v then pair.genWeak[k] = true end
            end
        end
        if gmax > pair.maxPhrase then pair.maxPhrase = gmax end
    end
    -- verb forms (from the generated list): used to put object pronouns
    -- after the verb, as English does
    pair.verbKind = {}
    local kinds = CT.generatedKinds and CT.generatedKinds[pair.id]
    if kinds then
        for k, kind in pairs(kinds) do pair.verbKind[keyOf(pair, k)] = kind end
    end
    local av = def.auxVerbs or {}
    for i = 1, tgetn(av) do pair.verbKind[keyOf(pair, av[i])] = "aux" end
    -- infinitives (one word ending in the pair's infinitive mark, e.g.
    -- Slovak -ť): translated as "to go", "to kill" ...
    pair.infinitive = {}
    if def.infinitiveEnding then
        local notInf = {}
        local ni = def.notInfinitive or {}
        for i = 1, tgetn(ni) do notInf[ni[i]] = true end
        local e = def.infinitiveEnding
        local function scan(tbl)
            for k in pairs(tbl) do
                if not notInf[k] and not strfind(k, " ") and strsub(k, -strlen(e)) == e then
                    -- only if this verb won the key ("brať" loses "brat" to brother)
                    local nk = keyOf(pair, k)
                    if pair.phrases[nk] == tbl[k] then pair.infinitive[nk] = true end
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
            elseif pair.phrases[k] ~= v and not strfind(k, " ") and not pluralOnly(pair.phrases[k], v) then
                pair.czechOverlay[k] = v
            end
        end
        for k, kind in pairs(czk) do
            local nk = keyOf(pair, k)
            if pair.phrases[nk] == nt[nk] then
                if pair.verbKind[nk] == nil then pair.verbKind[nk] = kind end
                if kind == "inf" then pair.infinitive[nk] = true end
            elseif pair.czechOverlay[nk] then
                pair.czechKinds[nk] = kind
                if kind == "inf" then pair.czechInf[nk] = true end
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
    CT.pairs[pair.id] = pair
    return pair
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

local function collect(pair, list)
    local found, count = nil, 0
    for i = 1, tgetn(list) do
        local v = lookupWord(pair, list[i])
        if v and v ~= found then
            if found then return nil, 2 end
            found, count = v, 1
        end
    end
    return found, count
end

local function fuzzyRaw(pair, word)
    local w = CT.lower(word)
    if strfind(w, "[^%a\128-\255]") then return nil end -- letters only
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
    local v, c = collect(pair, list)
    if c == 1 then return v end
    if c == 2 or L < 6 then return nil end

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
    v, c = collect(pair, list)
    if c == 1 then return v end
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
            cache = pair[ck]
        end
        hit = fuzzyRaw(pair, word) or false
        cache[word] = hit
        pair.fuzzyCount = (pair.fuzzyCount or 0) + 1
    end
    return hit
end

---------------------------------------------------------------------------
-- Word / phrase fallback (greedy longest match)
---------------------------------------------------------------------------

-- Translate toks[first..last]. Returns text, known, unknown.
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
            if (isNumber(nk) or pair.numberWords[nk]) and pair.timeWords[toks[i + 2].key] then
                tinsert(out, tp)
                known = known + 1
                i = i + 1
                n = 0
                done = true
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
            if v and n == 1 and INF(pair, toks[i]) and pair.infinitivePrefix
               and strsub(v, 1, strlen(pair.infinitivePrefix)) ~= pair.infinitivePrefix then
                v = pair.infinitivePrefix .. v
            end
            if v then
                if v ~= "" then tinsert(out, v) end
                if n > 1 then toks[i].phrase = true end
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
                local v = fuzzy(pair, t.orig)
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
                { stats[1] + 1, stats[2] })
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
            { stats[1] + k, stats[2] + u })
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
    if whole and whole ~= "" then
        if tgetn(toks) > 1 then toks[1].phrase = true end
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
        local skip = lead > lits and lits > 0 and nextp and nextp.slot == "rest"
        local caps, stats
        if not skip then caps, stats = matchParts(pair, parts, 1, toks, 1, {}, { 0, 0 }) end
        if caps then
            return fillTemplate(list[t].out, caps), stats[1], stats[2]
        end
    end
    return nil
end

---------------------------------------------------------------------------
-- Public: translate one chat line
---------------------------------------------------------------------------

-- Things protected from tokenizing and put back unchanged afterwards.
local SMILEYS = { ":%)", ":%-%)", ":D", ":%(", ":%-%(", ";%)", ":P", ":p",
                  "xD", "XD", "<3", ":O", ":o" }

local function protect(msg, store)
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
    return msg
end

local function restore(text, store)
    return (strgsub(text, "ctph(%d+)", function(d)
        return store[tonumber(d)] or ""
    end))
end

local UPPER2 = {
    ["á"]="Á", ["ä"]="Ä", ["č"]="Č", ["ď"]="Ď", ["é"]="É", ["í"]="Í", ["ĺ"]="Ĺ", ["ľ"]="Ľ",
    ["ň"]="Ň", ["ó"]="Ó", ["ô"]="Ô", ["ŕ"]="Ŕ", ["š"]="Š", ["ť"]="Ť", ["ú"]="Ú", ["ý"]="Ý", ["ž"]="Ž",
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
    -- "kde si kúpil" -> "kde kúpil si": the helper word goes after the
    -- past verb so "kúpil si" (you bought) is found, not "kde si" (where are you)
    if pair.pastAux then
        for i = 1, n - 1 do
            if pair.pastAux[toks[i].key] and VK(pair, toks[i + 1]) == "past" then
                local p0 = toks[i - 1]
                if p0 and not VK(pair, p0) then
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
        local fixed = fixQuestion(sp .. low)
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
        if t.typo or t.phrase then return true end
        -- two words in a row that form a known phrase of this language
        local nx = toks[i + 1]
        if nx and pair.phrases[t.key .. " " .. nx.key] and not (other and other.phrases[t.key .. " " .. nx.key]) then
            return true
        end
        -- a dungeon abbreviation is not evidence even where it is also a
        -- word ("wc" = toilet, but "lfg wc" = Wailing Caverns; "ony")
        local dg = pair.slotTables.dungeon
        if not t.weak and not isNumber(t.key) and not isPlaceholder(t.key)
           and not (other and other.phrases[t.key]) and not (dg and dg[t.key]) then
            if pair.phrases[t.key] or (pair.expand[t.key] and pair.expand[t.key] ~= t.key) then
                return true
            end
            for name, tbl in pairs(pair.slotTables) do
                if name ~= "dungeon" and tbl[t.key] then return true end
            end
        end
    end
    return false
end

-- Returns translation, ratio (known share 0..1), known count, sure (the
-- line has letters only the source language uses); or nil.
local translateImpl

-- Slovak or Czech? Counts words that only one of the two languages has
-- (pair.langOf) and letters only one of them uses (Czech ř ě ů, Slovak
-- ä ô ľ ĺ ŕ). Returns "CZ", "SK", or nil when the line could be either
-- ("kde je bank?"). czLine: Core's own Czech reading of the line.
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
    end
    if czLine then cz = cz + 1 end
    if cz > sk then return "CZ" end
    if sk > cz then return "SK" end
    return nil
end
-- Chat abbreviations of English players that no word list has
local EN_CHAT = { lfg = 1, lfm = 1, lf = 1, wts = 1, wtb = 1, wtt = 1, pst = 1, brb = 1,
    thx = 1, plz = 1, pls = 1, idk = 1, np = 1, gz = 1, grats = 1, inv = 1,
    oom = 1, omw = 1, ofc = 1, imo = 1, btw = 1, nvm = 1 }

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
    local en, sl = 0, 0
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
                sl = sl + 1
            end
        end
    end
    return en > sl
end

function CT.Translate(pairId, msg, opts)
    local pair = CT.pairs[pairId]
    if not pair or not msg or msg == "" then return nil end
    opts = opts or {}
    if pair.enWords and CT.EnglishLine(pair, msg) then return nil end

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
                if strfind(rk, "[aiu]ju$") and ((pair.czechExpand and pair.czechExpand[rk]) or (pair.czechOverlay and pair.czechOverlay[rk])) then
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
    local ok, r1, r2, r3, r4 = pcall(translateImpl, pair, msg, opts)
    if base then
        pair.phrases, pair.verbKind, pair.infinitive, pair.expand = base[1], base[2], base[3], base[4]
        pair.basePhrases = nil
        pair.baseVerbKind, pair.baseInfinitive = nil, nil
    end
    pair.czLine = false
    if not ok then error(r1, 0) end
    return r1, r2, r3, r4
end

translateImpl = function(pair, msg, opts)
    local store = {}
    local text = protect(msg, store)

    local outParts = {}
    local known, unknown = 0, 0
    local evidence = not pair.needEvidence
    pair.fuzzyBudget = 8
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
        -- "môžeš mi pomôcť" -> "môžeš pomôcť mi": English puts the object
        -- pronoun after the verb ("can you help me")
        reorder(pair, toks)
        if tgetn(toks) > 0 then
            local res, k, u = tryTemplates(pair, toks)
            if not res then
                res, k, u = greedy(pair, toks, 1, tgetn(toks))
            end
            known = known + k
            unknown = unknown + u
            if not evidence then evidence = hasEvidence(pair, toks) end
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
        result = strgsub(result, "^ ", "")
        result = strgsub(result, " $", "")
    end
    result = restore(result, store)
    result = upperFirst(result)
    if opts.noAccents then result = CT.stripAccents(result) end
    -- words that were not translated: colour them, or drop only the marks
    result = strgsub(result, "\1", opts.unknownStart or "")
    result = strgsub(result, "\2", opts.unknownEnd or "")
    return result, ratio, known, sure
end
