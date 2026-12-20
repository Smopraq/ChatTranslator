-- ChatTranslator: EnGrammar.lua (0.8.27)
-- English -> Slovak / Czech grammar step. Runs on the words of one part of
-- a line before the word-by-word lookup and gives single words their
-- Slovak or Czech form:
--   * nouns, adjectives, my/this/every... in the case the sentence needs
--     (after a preposition, as an object, after many/5/a lot of)
--   * verbs in the person of their subject, in present, past or future,
--     with the aspect that fits ("I bought" = kúpil som, "I buy" = kupujem)
--   * I / you / we are dropped when the verb shows the person
-- Phrases of several words from the phrase list always win: the step does
-- not touch their words. A word without known forms keeps its base form,
-- as before. Word forms come from Data_enLex.lua.

local CT = ChatTranslator
local strfind, strsub, strlen, strlower, strgsub = string.find, string.sub, string.len, string.lower, string.gsub
local tinsert, tconcat = table.insert, table.concat
local gfind = CT.gfind or string.gfind  -- see Compat.lua
local tgetn = CT.getn or table.getn

---------------------------------------------------------------------------
-- Lexicon access (Data_enLex.lua: one "english=value" line per entry)
---------------------------------------------------------------------------
local cache = {}
local cacheN = 0
local function look(lang, tab, key)
    local lx = CT.enLex
    if not lx then return nil end
    local ck = lang .. tab .. "\1" .. key
    local v = cache[ck]
    if v == nil then
        local blob = (tab == "en") and lx.en or (lx[lang] and lx[lang][tab])
        v = false
        if blob then
            local s, e = strfind(blob, "\n" .. key .. "=", 1, true)
            if s then
                local n2 = strfind(blob, "\n", e + 1, true)
                v = strsub(blob, e + 1, (n2 or 0) - 1)
            end
        end
        cacheN = cacheN + 1
        if cacheN > 4000 then cache = {}; cacheN = 0 end
        cache[ck] = v
    end
    return v or nil
end

local function split(s, sep)
    local t, pos = {}, 1
    while true do
        local a = strfind(s, sep, pos, true)
        if not a then tinsert(t, strsub(s, pos)); break end
        tinsert(t, strsub(s, pos, a - 1))
        pos = a + 1
    end
    return t
end

-- "3ím" = cut 3 bytes from the base, add "ím"; "?" = not known
local function dform(base, code)
    if not code or code == "?" or code == "" then return nil end
    local _, _, n, rest = strfind(code, "^(%d+)(.*)$")
    if not n then return nil end
    return strsub(base, 1, strlen(base) - tonumber(n)) .. rest
end

local parsed = {}
local function getNoun(lang, en)
    local ck = lang .. "n" .. en
    if parsed[ck] ~= nil then return parsed[ck] or nil end
    local v = look(lang, "n", en)
    if v and strsub(v, 1, 1) == "@" then v = look(lang, "n", strsub(v, 2)) end
    local N = false
    if v then
        local p = split(v, "|")
        local base, g, codes = p[1], p[2], split(p[3] or "", ",")
        N = { base = base, s = {}, p = {} }
        if strsub(g, -1) == "P" then
            N.g, N.plonly = strsub(g, 1, -2), true
            for i = 1, 6 do N.p[i] = dform(base, codes[i]) end
        else
            N.g = g
            for i = 1, 6 do N.s[i] = dform(base, codes[i]); N.p[i] = dform(base, codes[i + 6]) end
        end
    end
    parsed[ck] = N
    return N or nil
end

local function parseVerb(s)
    local p = split(s, "|")
    local inf = p[1]
    local V = { inf = inf, asp = p[2] or "", refl = p[3] or "", pres = {}, imp = {}, past = {} }
    local pr, im, pa = split(p[4] or "", ","), split(p[5] or "", ","), split(p[6] or "", ",")
    for i = 1, 6 do V.pres[i] = dform(inf, pr[i]) end
    for i = 1, 3 do V.imp[i] = dform(inf, im[i]) end
    for i = 1, tgetn(pa) do V.past[i] = dform(inf, pa[i]) end
    return V
end

local function getVerb(lang, en)
    local ck = lang .. "v" .. en
    if parsed[ck] ~= nil then return parsed[ck] or nil end
    local v = look(lang, "v", en)
    local V = false
    if v then
        local a = strfind(v, "#", 1, true)
        if a then
            V = parseVerb(strsub(v, 1, a - 1))
            V.partner = parseVerb(strsub(v, a + 1))
        else
            V = parseVerb(v)
        end
    end
    parsed[ck] = V
    return V or nil
end

local function getAdj(lang, en)
    local v = look(lang, "a", en)
    if not v then return nil end
    local p = split(v, "|")
    return { base = p[1], cmp = (p[2] ~= "" and p[2]) or nil, sup = (p[3] ~= "" and p[3]) or nil }
end

---------------------------------------------------------------------------
-- Adjective forms by rule (checked against every Wiktionary table: Slovak
-- 23,674 forms, Czech 8,182 adjectives, all equal)
---------------------------------------------------------------------------
local SOFTEN = { ["d"] = "ď", ["t"] = "ť", ["n"] = "ň", ["l"] = "ľ" }
local function adjSK(w)
    local e2 = strsub(w, -2)
    if e2 == "ý" or e2 == "í" then
        local s = strsub(w, 1, -3)
        if e2 == "ý" then
            return { ["nom.m"] = w, ["nom.f"] = s .. "á", ["nom.n"] = s .. "é", ["gen.m"] = s .. "ého", ["gen.f"] = s .. "ej",
                ["dat.m"] = s .. "ému", ["dat.f"] = s .. "ej", ["acc.f"] = s .. "ú", ["loc.m"] = s .. "om", ["loc.f"] = s .. "ej",
                ["ins.m"] = s .. "ým", ["ins.f"] = s .. "ou", ["nom.pv"] = s .. "í", ["nom.po"] = s .. "é", ["gen.p"] = s .. "ých",
                ["dat.p"] = s .. "ým", ["ins.p"] = s .. "ými" }
        end
        local h = s
        local last = strsub(s, -1)
        if SOFTEN[last] then h = strsub(s, 1, -2) .. SOFTEN[last] end
        return { ["nom.m"] = w, ["nom.f"] = s .. "ia", ["nom.n"] = s .. "ie", ["gen.m"] = s .. "ieho", ["gen.f"] = s .. "ej",
            ["dat.m"] = s .. "iemu", ["dat.f"] = s .. "ej", ["acc.f"] = s .. "iu", ["loc.m"] = h .. "om", ["loc.f"] = s .. "ej",
            ["ins.m"] = s .. "ím", ["ins.f"] = h .. "ou", ["nom.pv"] = s .. "í", ["nom.po"] = s .. "ie", ["gen.p"] = s .. "ích",
            ["dat.p"] = s .. "ím", ["ins.p"] = s .. "ími" }
    end
    local e1 = strsub(w, -1)
    if e1 == "y" or e1 == "i" then
        local s = strsub(w, 1, -2)
        if e1 == "y" then
            return { ["nom.m"] = w, ["nom.f"] = s .. "a", ["nom.n"] = s .. "e", ["gen.m"] = s .. "eho", ["gen.f"] = s .. "ej",
                ["dat.m"] = s .. "emu", ["dat.f"] = s .. "ej", ["acc.f"] = s .. "u", ["loc.m"] = s .. "om", ["loc.f"] = s .. "ej",
                ["ins.m"] = s .. "ym", ["ins.f"] = s .. "ou", ["nom.pv"] = s .. "i", ["nom.po"] = s .. "e", ["gen.p"] = s .. "ych",
                ["dat.p"] = s .. "ym", ["ins.p"] = s .. "ymi" }
        end
        return { ["nom.m"] = w, ["nom.f"] = s .. "a", ["nom.n"] = s .. "e", ["gen.m"] = s .. "eho", ["gen.f"] = s .. "ej",
            ["dat.m"] = s .. "emu", ["dat.f"] = s .. "ej", ["acc.f"] = s .. "u", ["loc.m"] = s .. "om", ["loc.f"] = s .. "ej",
            ["ins.m"] = s .. "im", ["ins.f"] = s .. "ou", ["nom.pv"] = s .. "i", ["nom.po"] = s .. "e", ["gen.p"] = s .. "ich",
            ["dat.p"] = s .. "im", ["ins.p"] = s .. "imi" }
    end
    return nil
end

local function animPlCS(s)
    local rules = { { "ck", "čt" }, { "sk", "št" }, { "ch", "š" }, { "k", "c" }, { "h", "z" }, { "r", "ř" } }
    for i = 1, tgetn(rules) do
        local a, b = rules[i][1], rules[i][2]
        if strsub(s, -strlen(a)) == a then return strsub(s, 1, -strlen(a) - 1) .. b .. "í" end
    end
    return s .. "í"
end

local function adjCS(w)
    local e2 = strsub(w, -2)
    local s = strsub(w, 1, -3)
    if e2 == "ý" then
        return { ["nom.m"] = w, ["gen.m"] = s .. "ého", ["dat.m"] = s .. "ému", ["acc.ma"] = s .. "ého", ["loc.m"] = s .. "ém",
            ["ins.m"] = s .. "ým", ["nom.f"] = s .. "á", ["gen.f"] = s .. "é", ["dat.f"] = s .. "é", ["acc.f"] = s .. "ou",
            ["loc.f"] = s .. "é", ["ins.f"] = s .. "ou", ["nom.n"] = s .. "é", ["nom.pa"] = animPlCS(s), ["nom.po"] = s .. "é",
            ["nom.pn"] = s .. "á", ["gen.p"] = s .. "ých", ["dat.p"] = s .. "ým", ["ins.p"] = s .. "ými", ["acc.pa"] = s .. "é" }
    end
    if e2 == "í" then
        return { ["nom.m"] = w, ["gen.m"] = s .. "ího", ["dat.m"] = s .. "ímu", ["acc.ma"] = s .. "ího", ["loc.m"] = s .. "ím",
            ["ins.m"] = s .. "ím", ["nom.f"] = w, ["gen.f"] = w, ["dat.f"] = w, ["acc.f"] = w, ["loc.f"] = w, ["ins.f"] = w,
            ["nom.n"] = w, ["nom.pa"] = w, ["nom.po"] = w, ["nom.pn"] = w, ["gen.p"] = s .. "ích", ["dat.p"] = s .. "ím",
            ["ins.p"] = s .. "ími", ["acc.pa"] = w }
    end
    return nil
end

-- which adjective form goes with a noun of gender g, number num (s/p), case c (1..6)
local CASEK = { "nom", "gen", "dat", "acc", "loc", "ins" }
local function adjKey(lang, g, num, c)
    if lang == "sk" then
        if num == "p" then
            if c == 1 then return (g == "p") and "nom.pv" or "nom.po" end
            if c == 4 then return (g == "p") and "gen.p" or "nom.po" end
            if c == 2 or c == 5 then return "gen.p" end
            if c == 3 then return "dat.p" end
            return "ins.p"
        end
        if g == "f" then return CASEK[c] .. ".f" end
        if g == "n" then
            if c == 1 or c == 4 then return "nom.n" end
            return CASEK[c] .. ".m"
        end
        if c == 4 then return (g == "p" or g == "a") and "gen.m" or "nom.m" end
        return CASEK[c] .. ".m"
    end
    if num == "p" then
        if c == 1 then return (g == "a") and "nom.pa" or ((g == "n") and "nom.pn" or "nom.po") end
        if c == 4 then return (g == "a") and "acc.pa" or ((g == "n") and "nom.pn" or "nom.po") end
        if c == 2 or c == 5 then return "gen.p" end
        if c == 3 then return "dat.p" end
        return "ins.p"
    end
    if g == "f" then return CASEK[c] .. ".f" end
    if g == "n" then
        if c == 1 or c == 4 then return "nom.n" end
        return CASEK[c] .. ".m"
    end
    if c == 4 then return (g == "a") and "acc.ma" or "nom.m" end
    return CASEK[c] .. ".m"
end

local function adjForm(lang, base, g, num, c)
    local f = (lang == "sk") and adjSK(base) or adjCS(base)
    if not f then return base end
    return f[adjKey(lang, g, num, c)] or base
end

---------------------------------------------------------------------------
-- Determiners and pronouns (hand tables, same keys as adjectives)
---------------------------------------------------------------------------
local function T17(s)   -- Slovak: nom.m nom.f nom.n gen.m gen.f dat.m dat.f acc.f loc.m loc.f ins.m ins.f nom.pv nom.po gen.p dat.p ins.p
    local k = { "nom.m", "nom.f", "nom.n", "gen.m", "gen.f", "dat.m", "dat.f", "acc.f", "loc.m", "loc.f", "ins.m", "ins.f", "nom.pv", "nom.po", "gen.p", "dat.p", "ins.p" }
    local v, t = split(s, " "), {}
    for i = 1, 17 do t[k[i]] = v[i] end
    return t
end
local function T20(s)   -- Czech: nom.m gen.m dat.m acc.ma loc.m ins.m nom.f gen.f dat.f acc.f loc.f ins.f nom.n nom.pa nom.po nom.pn gen.p dat.p ins.p acc.pa
    local k = { "nom.m", "gen.m", "dat.m", "acc.ma", "loc.m", "ins.m", "nom.f", "gen.f", "dat.f", "acc.f", "loc.f", "ins.f", "nom.n", "nom.pa", "nom.po", "nom.pn", "gen.p", "dat.p", "ins.p", "acc.pa" }
    local v, t = split(s, " "), {}
    for i = 1, 20 do t[k[i]] = v[i] end
    return t
end
local DET = {
    sk = {
        my = T17("môj moja moje môjho mojej môjmu mojej moju mojom mojej mojím mojou moji moje mojich mojim mojimi"),
        your = T17("tvoj tvoja tvoje tvojho tvojej tvojmu tvojej tvoju tvojom tvojej tvojím tvojou tvoji tvoje tvojich tvojim tvojimi"),
        our = T17("náš naša naše nášho našej nášmu našej našu našom našej naším našou naši naše našich našim našimi"),
        this = T17("tento táto toto tohto tejto tomuto tejto túto tomto tejto týmto touto títo tieto týchto týmto týmito"),
        that = T17("ten tá to toho tej tomu tej tú tom tej tým tou tí tie tých tým tými"),
        all = T17("všetok všetka všetko všetkého všetkej všetkému všetkej všetku všetkom všetkej všetkým všetkou všetci všetky všetkých všetkým všetkými"),
        one = T17("jeden jedna jedno jedného jednej jednému jednej jednu jednom jednej jedným jednou jedni jedny jedných jedným jednými"),
        his = "jeho", her = "jej", its = "jeho", their = "ich",
        every = "každý", each = "každý", some = "nejaký", any = "nejaký", other = "iný", another = "ďalší",
    },
    cs = {
        my = T20("můj mého mému mého mém mým moje mojí mojí moji mojí mojí moje moji moje moje mých mým mými moje"),
        your = T20("tvůj tvého tvému tvého tvém tvým tvoje tvojí tvojí tvoji tvojí tvojí tvoje tvoji tvoje tvoje tvých tvým tvými tvoje"),
        our = T20("náš našeho našemu našeho našem naším naše naší naší naši naší naší naše naši naše naše našich našim našimi naše"),
        this = T20("tento tohoto tomuto tohoto tomto tímto tato této této tuto této touto toto tito tyto tato těchto těmto těmito tyto"),
        that = T20("ten toho tomu toho tom tím ta té té tu té tou to ti ty ta těch těm těmi ty"),
        all = T20("všechen všeho všemu všechen všem vším všechna vší vší všechnu vší vší všechno všichni všechny všechna všech všem všemi všechny"),
        one = T20("jeden jednoho jednomu jednoho jednom jedním jedna jedné jedné jednu jedné jednou jedno jedni jedny jedna jedněch jedněm jedněmi jedny"),
        his = "jeho", her = "její", its = "jeho", their = "jejich",
        every = "každý", each = "každý", some = "nějaký", any = "nějaký", other = "jiný", another = "další",
    },
}
-- svoj / svůj: "I lost my sword" = stratil som svoj meč
DET.sk.self = T17("svoj svoja svoje svojho svojej svojmu svojej svoju svojom svojej svojím svojou svoji svoje svojich svojim svojimi")
DET.cs.self = T20("svůj svého svému svého svém svým svoje svojí svojí svou svojí svou svoje svoji svoje svoje svých svým svými svoje")
DET.sk.these, DET.sk.those = DET.sk.this, DET.sk.that
DET.cs.these, DET.cs.those = DET.cs.this, DET.cs.that

local function detForm(lang, d, g, num, c)
    local t = DET[lang][d]
    if not t then return nil end
    if type(t) == "string" then
        if lang == "cs" and d == "her" then return adjForm(lang, "její", g, num, c) end
        if strsub(t, -2) == "ý" or strsub(t, -2) == "í" then
            if d ~= "his" and d ~= "its" and d ~= "their" and d ~= "her" then return adjForm(lang, t, g, num, c) end
        end
        return t
    end
    if lang == "sk" then
        local k = adjKey(lang, g, num, c)
        return t[k]
    end
    local k = adjKey(lang, g, num, c)
    if k == "acc.ma" and d == "all" then k = "nom.m" end
    return t[k]
end

-- quantity words: these take the genitive (veľa hráčov, a lot of gold = veľa zlata)
local QUANT = {
    sk = { many = "veľa", much = "veľa", ["a lot of"] = "veľa", ["lots of"] = "veľa", ["a bunch of"] = "kopu", ["bunch of"] = "kopu",
           ["plenty of"] = "veľa", ["a few"] = "pár", ["a couple of"] = "pár", few = "málo", several = "niekoľko", more = "viac",
           enough = "dosť", ["how many"] = "koľko", ["how much"] = "koľko", ["too many"] = "príliš veľa", ["too much"] = "príliš veľa",
           ["so many"] = "toľko", ["so much"] = "toľko", ["a little"] = "trochu", ["less"] = "menej", ["fewer"] = "menej" },
    cs = { many = "hodně", much = "hodně", ["a lot of"] = "hodně", ["lots of"] = "hodně", ["a bunch of"] = "spoustu", ["bunch of"] = "spoustu",
           ["plenty of"] = "spoustu", ["a few"] = "pár", ["a couple of"] = "pár", few = "málo", several = "několik", more = "víc",
           enough = "dost", ["how many"] = "kolik", ["how much"] = "kolik", ["too many"] = "příliš mnoho", ["too much"] = "příliš mnoho",
           ["so many"] = "tolik", ["so much"] = "tolik", ["a little"] = "trochu", ["less"] = "méně", ["fewer"] = "méně" },
}
-- "kopu" / "spoustu" are the accusative: as a subject they are "kopa" / "spousta"
local QUANT_NOM = { ["kopu"] = "kopa", ["spoustu"] = "spousta" }

local NUMV = { one = 1, two = 2, three = 3, four = 4, five = 5, six = 6, seven = 7, eight = 8, nine = 9, ten = 10,
    eleven = 11, twelve = 12, twenty = 20, thirty = 30, forty = 40, fifty = 50, hundred = 100,
    thirteen = 13, fourteen = 14, fifteen = 15, sixteen = 16, seventeen = 17, eighteen = 18, nineteen = 19,
    sixty = 60, seventy = 70, eighty = 80, ninety = 90 }
local NUMW = {
    sk = { [2] = { "dvaja", "dva", "dve" }, [3] = { "traja", "tri", "tri" }, [4] = { "štyria", "štyri", "štyri" },
           [5] = "päť", [6] = "šesť", [7] = "sedem", [8] = "osem", [9] = "deväť", [10] = "desať", [11] = "jedenásť",
           [12] = "dvanásť", [20] = "dvadsať", [30] = "tridsať", [40] = "štyridsať", [50] = "päťdesiat", [100] = "sto",
           [13] = "trinásť", [14] = "štrnásť", [15] = "pätnásť", [16] = "šestnásť", [17] = "sedemnásť", [18] = "osemnásť",
           [19] = "devätnásť", [60] = "šesťdesiat", [70] = "sedemdesiat", [80] = "osemdesiat", [90] = "deväťdesiat" },
    cs = { [2] = { "dva", "dva", "dvě" }, [3] = { "tři", "tři", "tři" }, [4] = { "čtyři", "čtyři", "čtyři" },
           [5] = "pět", [6] = "šest", [7] = "sedm", [8] = "osm", [9] = "devět", [10] = "deset", [11] = "jedenáct",
           [12] = "dvanáct", [20] = "dvacet", [30] = "třicet", [40] = "čtyřicet", [50] = "padesát", [100] = "sto",
           [13] = "třináct", [14] = "čtrnáct", [15] = "patnáct", [16] = "šestnáct", [17] = "sedmnáct", [18] = "osmnáct",
           [19] = "devatenáct", [60] = "šedesát", [70] = "sedmdesát", [80] = "osmdesát", [90] = "devadesát" },
}
-- "vidím dvoch hráčov": two/three/four persons as an object (Slovak)
local NUMACC_SK = { [2] = "dvoch", [3] = "troch", [4] = "štyroch" }

-- personal pronouns after a preposition and as objects
-- cases: 2 gen, 3 dat, 4 acc, 5 loc, 6 ins ; obj = object of a verb (acc, dat)
local PRON = {
    sk = {
        me = { [2] = "mňa", [3] = "mne", [4] = "mňa", [5] = "mne", [6] = "mnou", acc = "ma", dat = "mi" },
        you = { [2] = "teba", [3] = "tebe", [4] = "teba", [5] = "tebe", [6] = "tebou", acc = "ťa", dat = "ti" },
        him = { [2] = "neho", [3] = "nemu", [4] = "neho", [5] = "ňom", [6] = "ním", acc = "ho", dat = "mu" },
        her = { [2] = "nej", [3] = "nej", [4] = "ňu", [5] = "nej", [6] = "ňou", acc = "ju", dat = "jej" },
        it = { [2] = "toho", [3] = "tomu", [4] = "to", [5] = "tom", [6] = "tým", acc = "to", dat = "tomu" },
        us = { [2] = "nás", [3] = "nám", [4] = "nás", [5] = "nás", [6] = "nami", acc = "nás", dat = "nám" },
        them = { [2] = "nich", [3] = "nim", [4] = "nich", [5] = "nich", [6] = "nimi", acc = "ich", dat = "im" },
    },
    cs = {
        me = { [2] = "mě", [3] = "mně", [4] = "mě", [5] = "mně", [6] = "mnou", acc = "mě", dat = "mi" },
        you = { [2] = "tebe", [3] = "tobě", [4] = "tebe", [5] = "tobě", [6] = "tebou", acc = "tě", dat = "ti" },
        him = { [2] = "něj", [3] = "němu", [4] = "něj", [5] = "něm", [6] = "ním", acc = "ho", dat = "mu" },
        her = { [2] = "ní", [3] = "ní", [4] = "ni", [5] = "ní", [6] = "ní", acc = "ji", dat = "jí" },
        it = { [2] = "toho", [3] = "tomu", [4] = "to", [5] = "tom", [6] = "tím", acc = "to", dat = "tomu" },
        us = { [2] = "nás", [3] = "nám", [4] = "nás", [5] = "nás", [6] = "námi", acc = "nás", dat = "nám" },
        them = { [2] = "nich", [3] = "nim", [4] = "ně", [5] = "nich", [6] = "nimi", acc = "je", dat = "jim" },
    },
}

-- prepositions: English -> { Slovak/Czech word, case }; nil = left to the phrase list
local PREP = {
    sk = {
        ["in"] = { "v", 5 }, ["inside"] = { "vnútri", 2 }, ["on"] = { "na", 5 }, ["for"] = { "pre", 4 }, ["with"] = { "s", 6 },
        ["without"] = { "bez", 2 }, ["from"] = { "z", 2 }, ["about"] = { "o", 5 }, ["after"] = { "po", 5 },
        ["under"] = { "pod", 6 }, ["over"] = { "nad", 6 }, ["above"] = { "nad", 6 }, ["behind"] = { "za", 6 },
        ["in front of"] = { "pred", 6 }, ["between"] = { "medzi", 6 }, ["near"] = { "blízko", 2 }, ["next to"] = { "vedľa", 2 },
        ["into"] = { "do", 2 }, ["through"] = { "cez", 4 }, ["across"] = { "cez", 4 }, ["around"] = { "okolo", 2 },
        ["against"] = { "proti", 3 }, ["during"] = { "počas", 2 }, ["except"] = { "okrem", 2 }, ["instead of"] = { "namiesto", 2 },
        ["because of"] = { "kvôli", 3 }, ["towards"] = { "k", 3 }, ["toward"] = { "k", 3 }, ["until"] = { "do", 2 }, ["till"] = { "do", 2 },
        ["since"] = { "od", 2 }, ["to"] = { "do", 2 }, ["of"] = { "", 2 }, ["out of"] = { "z", 2 }, ["along"] = { "pozdĺž", 2 },
        ["among"] = { "medzi", 6 }, ["like"] = { "ako", 1 }, ["by"] = { "pri", 5 }, ["before"] = { "pred", 6 },
        ["outside"] = { "pred", 6 }, ["at"] = { "pri", 5 },
    },
    cs = {
        ["in"] = { "v", 5 }, ["inside"] = { "uvnitř", 2 }, ["on"] = { "na", 5 }, ["for"] = { "pro", 4 }, ["with"] = { "s", 6 },
        ["without"] = { "bez", 2 }, ["from"] = { "z", 2 }, ["about"] = { "o", 5 }, ["after"] = { "po", 5 },
        ["under"] = { "pod", 6 }, ["over"] = { "nad", 6 }, ["above"] = { "nad", 6 }, ["behind"] = { "za", 6 },
        ["in front of"] = { "před", 6 }, ["between"] = { "mezi", 6 }, ["near"] = { "blízko", 2 }, ["next to"] = { "vedle", 2 },
        ["into"] = { "do", 2 }, ["through"] = { "přes", 4 }, ["across"] = { "přes", 4 }, ["around"] = { "kolem", 2 },
        ["against"] = { "proti", 3 }, ["during"] = { "během", 2 }, ["except"] = { "kromě", 2 }, ["instead of"] = { "místo", 2 },
        ["because of"] = { "kvůli", 3 }, ["towards"] = { "k", 3 }, ["toward"] = { "k", 3 }, ["until"] = { "do", 2 }, ["till"] = { "do", 2 },
        ["since"] = { "od", 2 }, ["to"] = { "do", 2 }, ["of"] = { "", 2 }, ["out of"] = { "z", 2 }, ["along"] = { "podél", 2 },
        ["among"] = { "mezi", 6 }, ["like"] = { "jako", 1 }, ["by"] = { "u", 2 }, ["before"] = { "před", 6 },
        ["outside"] = { "před", 6 }, ["at"] = { "u", 2 },
    },
}
-- "to" before a person = dative without a preposition ("give it to my friend")
-- "from" a person = od ("a letter from my brother")
-- "in" + time = o / za ("in 5 minutes")
local TIMEN = { minute = true, minutes = true, min = true, mins = true, hour = true, hours = true, second = true, seconds = true,
    sec = true, secs = true, day = true, days = true, week = true, weeks = true, month = true, months = true, year = true, years = true,
    moment = true, ctmin = true, ctsec = true }

-- Slovak v, s, z, k -> vo, so, zo, ku ; Czech ve, se, ze, ke
local function vocal(lang, p, nextw)
    if not nextw or nextw == "" then return p end
    local w = strlower(nextw)
    local c1 = strsub(w, 1, 1)
    local c2 = strsub(w, 2, 2)
    local cons2 = c2 ~= "" and not strfind(c2, "[aeiouyáéíóúýôäěů]") and strfind(c2, "%a") or strfind(strsub(w, 2, 3), "^[\195\196\197]")
    if lang == "sk" then
        if p == "v" and (c1 == "v" or c1 == "f" or strsub(w, 1, 2) == "sv") then return "vo" end
        if p == "s" and (strfind(c1, "[sz]") or strsub(w, 1, 2) == "š" or strsub(w, 1, 2) == "ž" or strsub(w, 1, 2) == "mn") then return "so" end
        if p == "z" and (strfind(c1, "[sz]") or strsub(w, 1, 2) == "š" or strsub(w, 1, 2) == "ž") then return "zo" end
        if p == "k" and (c1 == "k" or c1 == "g") then return "ku" end
        if p == "k" and strsub(w, 1, 3) == "mne" then return "ku" end
        return p
    end
    if p == "v" and (c1 == "v" or c1 == "f") then return "ve" end
    -- ve svém, ve škole, ve stanu
    local s2 = strsub(w, 1, 2)
    if p == "v" and (c1 == "s" or c1 == "z" or s2 == "š" or s2 == "ž") then
        local nx = (s2 == "š" or s2 == "ž") and strsub(w, 3, 3) or c2
        if nx ~= "" and not strfind(nx, "[aeiouy\195\196\197]") then return "ve" end
    end
    if p == "s" and (strfind(c1, "[sz]") or strsub(w, 1, 2) == "š" or strsub(w, 1, 2) == "ž" or strsub(w, 1, 2) == "mn") then return "se" end
    if p == "z" and (strfind(c1, "[sz]") or strsub(w, 1, 2) == "š" or strsub(w, 1, 2) == "ž") then return "ze" end
    if p == "k" and (c1 == "k" or c1 == "g" or strsub(w, 1, 2) == "mn") then return "ke" end
    return p
end

---------------------------------------------------------------------------
-- English word forms: regular endings here, the rest in Data_enLex.lua (en)
---------------------------------------------------------------------------
local VOWEL = { a = true, e = true, i = true, o = true, u = true }
local function enCands(w)
    local out = {}
    local function add(l, t)
        if l and l ~= "" then tinsert(out, { l, t }) end
    end
    local n = strlen(w)
    if n > 4 and strsub(w, -3) == "ies" then add(strsub(w, 1, -4) .. "y", "s") end
    if strsub(w, -2) == "es" and (strfind(w, "[sxzo]es$") or strfind(w, "[cs]hes$")) then add(strsub(w, 1, -3), "s") end
    if n > 2 and strsub(w, -1) == "s" and strsub(w, -2) ~= "ss" then add(strsub(w, 1, -2), "s") end
    if n > 4 and strsub(w, -3) == "ied" then add(strsub(w, 1, -4) .. "y", "ed") end
    if n > 3 and strsub(w, -2) == "ed" then
        add(strsub(w, 1, -3), "ed"); add(strsub(w, 1, -2), "ed")
        local c = strsub(w, -3, -3)
        if n > 4 and c == strsub(w, -4, -4) and not VOWEL[c] then add(strsub(w, 1, -4), "ed") end
    end
    if n > 4 and strsub(w, -3) == "ing" then
        local b = strsub(w, 1, -4)
        if strsub(b, -1) == "y" and strlen(b) >= 2 then add(strsub(b, 1, -2) .. "ie", "ing") end
        add(b, "ing"); add(b .. "e", "ing")
        local c = strsub(b, -1)
        if strlen(b) > 2 and c == strsub(b, -2, -2) and not VOWEL[c] then add(strsub(b, 1, -2), "ing") end
    end
    local sufs = { { "est", "sup" }, { "er", "cmp" } }
    for k = 1, 2 do
        local suf, t = sufs[k][1], sufs[k][2]
        if strsub(w, -strlen(suf)) == suf and n > strlen(suf) + 2 then
            local b = strsub(w, 1, -strlen(suf) - 1)
            if strsub(b, -1) == "i" then add(strsub(b, 1, -2) .. "y", t) end
            add(b, t); add(b .. "e", t)
            local c = strsub(b, -1)
            if strlen(b) > 2 and c == strsub(b, -2, -2) and not VOWEL[c] then add(strsub(b, 1, -2), t) end
        end
    end
    return out
end

-- every reading of an English word: list of { pos, lemma, tag }
-- pos n v a d ; tags: n sg/pl, v base/s3/past/pp/ing, a base/cmp/sup
local function readings(lang, w)
    local R = {}
    local function has(pos, l)
        if pos == "n" then return look(lang, "n", l) or look(lang, "xn", l) end
        if pos == "v" then return look(lang, "v", l) or look(lang, "xv", l) end
        if pos == "a" then return look(lang, "a", l) or look(lang, "xa", l) end
        return look(lang, "d", l)
    end
    if has("n", w) then tinsert(R, { "n", w, "sg" }) end
    if has("v", w) then tinsert(R, { "v", w, "base" }) end
    if has("a", w) then tinsert(R, { "a", w, "base" }) end
    if has("d", w) then tinsert(R, { "d", w, "base" }) end
    local irr = look("", "en", w)
    if irr ~= nil then
        if irr == "" then return R end   -- a word the ending rules would misread
        local parts = split(irr, ";")
        for i = 1, tgetn(parts) do
            local _, _, l, ts = strfind(parts[i], "^([^:]+):(.*)$")
            if l then
                local tl = split(ts, ",")
                for j = 1, tgetn(tl) do
                    local t = tl[j]
                    local pos = (t == "pl") and "n" or ((t == "comp" or t == "sup") and "a" or "v")
                    if t == "comp" then t = "cmp" end
                    if has(pos, l) then tinsert(R, { pos, l, t }) end
                end
            end
        end
    end
    local C = enCands(w)
    for i = 1, tgetn(C) do
        local l, t = C[i][1], C[i][2]
        if t == "s" then
            if has("n", l) then tinsert(R, { "n", l, "pl" }) end
            if has("v", l) then tinsert(R, { "v", l, "s3" }) end
        elseif t == "ed" then
            if has("v", l) then tinsert(R, { "v", l, "past" }); tinsert(R, { "v", l, "pp" }) end
        elseif t == "ing" then
            if has("v", l) then tinsert(R, { "v", l, "ing" }) end
        else
            if has("a", l) then tinsert(R, { "a", l, t }) end
        end
    end
    return R
end

local function firstR(R, pos, tag)
    for i = 1, tgetn(R) do
        local r = R[i]
        if r[1] == pos and (not tag or r[3] == tag) then return r end
    end
end

---------------------------------------------------------------------------
-- Verb forms
---------------------------------------------------------------------------
local AUXPAST = { sk = { "som", "si", "", "sme", "ste", "" }, cs = { "jsem", "jsi", "", "jsme", "jste", "" } }
local COND = { sk = { "by som", "by si", "by", "by sme", "by ste", "by" }, cs = { "bych", "bys", "by", "bychom", "byste", "by" } }
local BE = {
    sk = { pres = { "som", "si", "je", "sme", "ste", "sú" }, neg = { "nie som", "nie si", "nie je", "nie sme", "nie ste", "nie sú" },
           fut = { "budem", "budeš", "bude", "budeme", "budete", "budú" }, past = { "bol", "bola", "bolo", "boli" } },
    cs = { pres = { "jsem", "jsi", "je", "jsme", "jste", "jsou" }, neg = { "nejsem", "nejsi", "není", "nejsme", "nejste", "nejsou" },
           fut = { "budu", "budeš", "bude", "budeme", "budete", "budou" }, past = { "byl", "byla", "bylo", "byli", "byly", "byla" } },
}
local MODAL = {
    sk = { can = { "môžem", "môžeš", "môže", "môžeme", "môžete", "môžu", l = "mohol", lf = "mohla", ln = "mohlo", lp = "mohli" },
           must = { "musím", "musíš", "musí", "musíme", "musíte", "musia", l = "musel", lf = "musela", ln = "muselo", lp = "museli" },
           want = { "chcem", "chceš", "chce", "chceme", "chcete", "chcú", l = "chcel", lf = "chcela", ln = "chcelo", lp = "chceli" },
           should = { l = "mal", lf = "mala", ln = "malo", lp = "mali" } },
    cs = { can = { "můžu", "můžeš", "může", "můžeme", "můžete", "můžou", l = "mohl", lf = "mohla", ln = "mohlo", lp = "mohli", lpo = "mohly" },
           must = { "musím", "musíš", "musí", "musíme", "musíte", "musí", l = "musel", lf = "musela", ln = "muselo", lp = "museli", lpo = "musely" },
           want = { "chci", "chceš", "chce", "chceme", "chcete", "chtějí", l = "chtěl", lf = "chtěla", ln = "chtělo", lp = "chtěli", lpo = "chtěly" },
           should = { l = "měl", lf = "měla", ln = "mělo", lp = "měli", lpo = "měly" } },
}

-- subject: { p = 1..3, n = "s"/"p", g = "m"/"f"/"n", ag = gender of a plural noun }
local function pidx(S) return (S.n == "p") and (S.p + 3) or S.p end

local function lform(lang, V, S)
    local P = V.past
    if lang == "sk" then
        if S.n == "p" then return P[4] end
        if S.g == "f" then return P[2] end
        if S.g == "n" then return P[3] end
        return P[1]
    end
    local ms, mp = P[1], P[2]
    if not ms then return nil end
    local st = mp and strsub(mp, 1, -2)
    if S.n == "p" then
        if not mp then return nil end
        if S.ag == "i" or S.ag == "f" then return st .. "y" end
        if S.ag == "n" then return st .. "a" end
        return mp
    end
    if S.g == "f" then return st and st .. "a" end
    if S.g == "n" then return st and st .. "o" end
    return ms
end

local function modalL(lang, M, S)
    if S.n == "p" then
        if lang == "cs" and (S.ag == "i" or S.ag == "f") then return M.lpo or M.lp end
        return M.lp
    end
    if S.g == "f" then return M.lf end
    if S.g == "n" then return M.ln end
    return M.l
end

local function withRefl(s, refl)
    if refl and refl ~= "" then return s .. " " .. refl end
    return s
end
local function neg(s) return "ne" .. s end

-- the imperfective of a verb (for the present tense)
local function impf(V)
    if V.asp == "pf" and V.partner and V.partner.asp ~= "pf" and V.partner.pres[1] then return V.partner end
    return V
end

-- finite verb: tense "pres" "past" "fut" "cond" "prog" (present progressive) "pastprog"
local function finite(lang, V, tense, S, isneg)
    local i = pidx(S)
    if tense == "pres" or tense == "prog" then
        local W = impf(V)
        local f = W.pres[i]
        if not f then return nil end
        if isneg then f = neg(f) end
        return withRefl(f, W.refl)
    end
    if tense == "past" or tense == "pastprog" or tense == "cond" then
        local W = (tense == "pastprog") and impf(V) or V
        local l = lform(lang, W, S)
        if not l then return nil end
        if isneg then l = neg(l) end
        local aux = (tense == "cond") and COND[lang][i] or AUXPAST[lang][i]
        if aux ~= "" then l = l .. " " .. aux end
        return withRefl(l, W.refl)
    end
    if tense == "fut" then
        if V.asp == "pf" then
            local f = V.pres[i]
            if not f then return nil end
            if isneg then f = neg(f) end
            return withRefl(f, V.refl)
        end
        local b = BE[lang].fut[i]
        if isneg then b = neg(b) end
        if V.refl ~= "" then b = b .. " " .. V.refl end
        return b .. " " .. V.inf
    end
end

local function beForm(lang, tense, S, isneg)
    local i = pidx(S)
    local B = BE[lang]
    if tense == "pres" then return isneg and B.neg[i] or B.pres[i] end
    if tense == "fut" then return isneg and neg(B.fut[i]) or B.fut[i] end
    local P = B.past
    local l
    if lang == "sk" then
        l = (S.n == "p") and P[4] or ((S.g == "f") and P[2] or ((S.g == "n") and P[3] or P[1]))
    else
        if S.n == "p" then l = (S.ag == "i" or S.ag == "f") and P[5] or ((S.ag == "n") and P[6] or P[4])
        else l = (S.g == "f") and P[2] or ((S.g == "n") and P[3] or P[1]) end
    end
    if isneg then l = neg(l) end
    local aux = AUXPAST[lang][i]
    if aux ~= "" then l = l .. " " .. aux end
    return l
end

---------------------------------------------------------------------------
-- Word classes of English
---------------------------------------------------------------------------
local SUBJ = {
    i = { p = 1, n = "s", g = "m" }, you = { p = 2, n = "s", g = "m" }, he = { p = 3, n = "s", g = "m", pron = true },
    she = { p = 3, n = "s", g = "f", pron = true }, it = { p = 3, n = "s", g = "n", it = true }, we = { p = 1, n = "p", g = "m", ag = "a", pron = true },
    they = { p = 3, n = "p", g = "m", ag = "a", pron = true }, who = { p = 3, n = "s", g = "m", pron = true },
}
local DROPSUBJ = { i = true, you = true, we = true }
local OBJ = { me = true, you = true, him = true, her = true, it = true, us = true, them = true }
local ART = { a = true, an = true, the = true }
local POSSD = { my = true, your = true, his = true, her = true, its = true, our = true, their = true }
local DEMD = { this = true, that = true, these = true, those = true }
local QDET = { every = true, each = true, some = true, any = true, other = true, another = true, all = true }
local ADVSKIP = { also = true, really = true, just = true, always = true, still = true, already = true, only = true,
    even = true, probably = true, usually = true, often = true, sometimes = true, actually = true, definitely = true,
    totally = true, finally = true, maybe = true, again = true, ["never"] = true, ["ever"] = true, too = true, all = false }
local MODALS = { can = "can", could = "could", must = "must", should = "should", would = "would" }
local BEW = { am = "pres", is = "pres", are = "pres", was = "past", were = "past", ["be"] = "inf", been = "pp" }
local CLAUSE = { ["and"] = true, ["but"] = true, ["or"] = true, ["because"] = true, ["so"] = true, ["if"] = true,
    ["when"] = true, ["then"] = true, ["while"] = true, ["that"] = false, ["cause"] = true, ["cuz"] = true, ["coz"] = true }
-- objects of these verbs are in the dative ("help me" = pomôž mi)
local DATV = { help = true, thank = true, believe = true, answer = true, reply = true, trust = true, tell = true, call = true,
    write = true, whisper = true, belong = true }
-- a person before a second object is in the dative ("give me the key")
local DITR = { give = true, send = true, show = true, bring = true, buy = true, sell = true, lend = true, pass = true,
    offer = true, teach = true, get = true, make = true, trade = true }
-- game words: as verbs the phrase list keeps them
local GAMEV = { pull = true, heal = true, release = true, roll = true, like = true, farm = true, spell = true, trade = true,
    tank = true, buff = true, res = true, summon = true, port = true, inv = true, loot = true, greed = true, wipe = true,
    pug = true, carry = true, craft = true, queue = true, mount = true, tag = true, kite = true, proc = true, crit = true,
    aggro = true, taunt = true, stun = true, root = true, sheep = true, sap = true, ding = true, grind = true, gank = true,
    camp = true, solo = true, duel = true, log = true, afk = true, mind = true, mean = true, ["do"] = true, ["let"] = true }
-- English words that start a question or a clause of their own: no imperative after them
local NOIMP = { ["please"] = false }

---------------------------------------------------------------------------
-- The step
---------------------------------------------------------------------------
local function setv(t, v) t.gv = v; t.gdrop = nil end
local function drop(t) t.gdrop = true; t.gv = nil end

-- a word that may stand for a noun with forms
local function nounReading(lang, w)
    local R = readings(lang, w)
    local r = firstR(R, "n")
    return r, R
end

-- Parses a noun phrase at i: [det|poss|dem|num|quant] [adj]* noun.
-- Returns a description or nil.
local function parseNP(pair, lang, toks, i, last, locked, pred)
    local np = { first = i, adjs = {} }
    local j = i
    local function k(x) return toks[x] and toks[x].key end
    if locked[j] then return nil end
    -- quantity phrases of up to 3 words
    for len = 3, 1, -1 do
        if j + len - 1 <= last then
            local ks = {}
            for x = j, j + len - 1 do tinsert(ks, k(x)) end
            local q = tconcat(ks, " ")
            if QUANT[lang][q] and not locked[j + len - 1] then
                np.quant = QUANT[lang][q]; np.qfirst, np.qlast = j, j + len - 1
                j = j + len
                break
            end
        end
    end
    if not np.quant and j <= last then
        local w = k(j)
        if ART[w] then np.art = j; j = j + 1
        elseif POSSD[w] then np.det, np.detk = j, w; j = j + 1
        elseif DEMD[w] then np.det, np.detk = j, w; np.pl = (w == "these" or w == "those"); j = j + 1
        elseif QDET[w] then np.det, np.detk = j, w; j = j + 1
        elseif NUMV[w] or strfind(w, "^%d+$") then
            np.num = j; np.numv = NUMV[w] or tonumber(w); j = j + 1
        end
        -- "the two", "my two"
        if j <= last and (np.art or np.det) and not np.num and (NUMV[k(j)] or strfind(k(j) or "", "^%d+$")) then
            np.num = j; np.numv = NUMV[k(j)] or tonumber(k(j)); j = j + 1
        end
        if np.num and k(j) == "more" and not locked[j] then np.more = j; j = j + 1 end
    end
    -- adjectives (and "very" before one)
    local start = j
    while j <= last and not locked[j] do
        local w = k(j)
        if w == "very" or w == "really" or w == "so" or w == "too" then
            if j + 1 <= last and not locked[j + 1] and firstR(readings(lang, k(j + 1)), "a") then
                tinsert(np.adjs, { j, nil, "adv" }); j = j + 1
            else break end
        else
            local R = readings(lang, w)
            local ra = firstR(R, "a")
            local rn = firstR(R, "n")
            -- an adjective, unless it is the last word and may be the noun ("the best");
            -- after "is" with no article it is the adjective ("the cave is dark")
            local bare = pred and not (np.art or np.det or np.quant or np.num)
            if ra and (bare or not (rn and (j == last or not firstR(readings(lang, k(j + 1) or ""), "n")))) then
                tinsert(np.adjs, { j, ra }); j = j + 1
            else break end
        end
    end
    -- the noun (a noun before a noun is kept in its base form: "guild bank")
    local heads = {}
    while j <= last and not locked[j] do
        local w = k(j)
        if SUBJ[w] or OBJ[w] or ART[w] or POSSD[w] or DEMD[w] or PREP[lang][w] or CLAUSE[w] or BEW[w] then break end
        local R = readings(lang, w)
        local rn = firstR(R, "n")
        if not rn then break end
        -- a verb form after the noun phrase start ends it ("my brother bought")
        tinsert(heads, { j, rn, R })
        j = j + 1
        local nx = k(j)
        if not nx or locked[j] then break end
        local Rn = readings(lang, nx)
        if not firstR(Rn, "n") then break end
        -- the next word is a verb for this subject: stop
        if firstR(Rn, "v", "s3") or firstR(Rn, "v", "past") then break end
        if firstR(Rn, "v", "base") then
            local nn = toks[j + 1]
            if not nn or OBJ[nn.key] or ART[nn.key] or POSSD[nn.key] or DEMD[nn.key] or PREP[lang][nn.key] then break end
            -- "the flowers smell nice": a verb before an adjective
            local Ra = readings(lang, nn.key)
            if firstR(Ra, "a") and not firstR(Ra, "n") then break end
        end
    end
    if tgetn(heads) == 0 then
        if tgetn(np.adjs) > 0 or np.det or np.quant or np.num or np.art then
            np.last = j - 1
            np.nohead = true
            return np
        end
        return nil
    end
    np.mods = {}
    for x = 1, tgetn(heads) - 1 do tinsert(np.mods, heads[x]) end
    np.head = heads[tgetn(heads)]
    np.last = j - 1
    return np
end

-- puts a noun phrase in case c. Returns the first output word (for v -> vo).
local function inflectNP(pair, lang, toks, np, c, keepPh)
    local h = np.head
    local hk = toks[h[1]].key
    local rn = h[2]
    local N = getNoun(lang, rn[2])
    -- a game word of the phrase list stays (warrior), unless an adjective
    -- shows the everyday word is meant ("a beautiful voice")
    local kpn = keepPh and keepPh["n:" .. rn[2]]
    if N and kpn and (tgetn(np.adjs) == 0 or kpn == "3") then N = nil end
    local num = (rn[3] == "pl" or np.pl or (np.numv and np.numv ~= 1)) and "p" or "s"
    if N and N.plonly then num = "p" end
    local g = N and N.g or "i"
    local nc, ncNum = c, num
    local quantGen = false
    if np.quant and (c == 1 or c == 4) then
        quantGen = true
        nc = 2
        if rn[3] == "sg" and not (N and N.plonly) and np.quant ~= "pár" and np.quant ~= "niekoľko" and np.quant ~= "několik" then
            ncNum = "s"
        else ncNum = "p" end
    elseif np.numv and np.numv ~= 1 and (np.numv >= 5 or np.numv == 0) and (c == 1 or c == 4) then
        nc, ncNum = 2, "p"
    end
    local form
    if N then
        local t = (ncNum == "p") and N.p or N.s
        form = t[nc]
    end
    local ok = form ~= nil
    if not ok then
        -- forms unknown: everything stays in the base form (as before 0.8.27)
        nc, ncNum = 1, num
        if N then form = (num == "p") and N.p[1] or N.s[1] end
        if not form then
            if keepPh and pair.phrases[hk] then
                form = nil   -- the phrase list decides
            elseif rn[3] == "pl" then form = nil
            else form = look(lang, "xn", rn[2]) or (N and N.base) end
        end
    end
    -- "phone battery" = baterka telefónu: a noun before the noun goes
    -- after it in the genitive, when its forms are known
    local mods = np.mods or {}
    local nm = tgetn(mods)
    local gens = {}
    if form and nm > 0 then
        for x = 1, nm do
            local m = mods[x]
            local M = getNoun(lang, m[2][2])
            local f = M and not (keepPh and keepPh["n:" .. m[2][2]]) and ((m[2][3] == "pl") and M.p[2] or M.s[2])
            if not f then gens = nil; break end
            tinsert(gens, f)
        end
    else gens = nil end
    if form and gens then
        for x = 1, nm do drop(toks[mods[x][1]]) end
        setv(toks[h[1]], form .. " " .. tconcat(gens, " "))
    else
        if form then setv(toks[h[1]], form) end
        -- modifier nouns: base form
        for x = 1, nm do
            local m = mods[x]
            local M = getNoun(lang, m[2][2])
            local f = M and ((m[2][3] == "pl") and M.p[1] or M.s[1]) or look(lang, "xn", m[2][2])
            if f and not (keepPh and keepPh["n:" .. m[2][2]]) then setv(toks[m[1]], f) end
        end
    end
    -- adjectives
    local gg = g
    for x = 1, tgetn(np.adjs) do
        local a = np.adjs[x]
        local t = toks[a[1]]
        if a[3] == "adv" then
            setv(t, C.ADVW[lang][t.key] or ((lang == "sk") and "veľmi" or "velmi"))
        else
            local ra = a[2]
            local A = getAdj(lang, ra[2])
            if A and not (keepPh and keepPh["a:" .. ra[2]] == "1" and ra[3] == "base") then
                local base = A.base
                if ra[3] == "cmp" then base = A.cmp elseif ra[3] == "sup" then base = A.sup end
                if base then setv(t, adjForm(lang, base, gg, ncNum, nc)) end
            end
        end
    end
    -- determiner, number, quantity word
    if np.art then drop(toks[np.art]) end
    if np.det then
        local d = np.detk
        if np.own then d = "self" end
        local f = detForm(lang, d, gg, ncNum, nc)
        if f then setv(toks[np.det], f) end
    end
    if np.num then
        local v = np.numv
        local t = toks[np.num]
        if strfind(t.key, "^%d+$") then
            -- digits stay
        elseif v == 1 then
            setv(t, detForm(lang, "one", gg, "s", nc))
        elseif NUMW[lang][v] then
            local w = NUMW[lang][v]
            if type(w) == "table" then
                if lang == "sk" and gg == "p" and nc == 4 then w = NUMACC_SK[v]
                elseif lang == "sk" then w = (gg == "p") and w[1] or ((gg == "f" or gg == "n") and w[3] or w[2])
                else w = (gg == "f" or gg == "n") and w[3] or w[1] end
            end
            if nc == 1 or nc == 2 and (v >= 5) or nc == 4 then setv(t, w) end
        end
    end
    if np.more then
        local t = toks[np.num]
        setv(t, ((lang == "sk") and "ešte " or "ještě ") .. (t.gv or t.orig))
        drop(toks[np.more])
    end
    if np.quant then
        local q = np.quant
        if c == 1 and QUANT_NOM[q] then q = QUANT_NOM[q] end
        setv(toks[np.qfirst], q)
        for x = np.qfirst + 1, np.qlast do drop(toks[x]) end
    end
    -- first output word
    for x = np.first, np.last do
        local t = toks[x]
        if t.gv and t.gv ~= "" then return t.gv end
        if not t.gdrop then return t.orig end
    end
end

-- VC.fin: the word that holds the finite verb (or the modal) of the last chain
-- INFPF: infinitives said in the perfective ("I want to learn" = naučiť sa)
-- BOUND: words after "will" + verb that make it one finished act
--        ("I will write you a letter" = napíšem ti list)
local VC = { INFPF = { learn = true, make = true },
    INTR = { drop = "fall", burn = "burnintr", meet = "meetintr" },
    -- English object, Slovak / Czech preposition: "attacked the village" = zaútočili na dedinu
    VPREP = { attack = "na" },
    BADSMELL = { bad = true, awful = true, terrible = true, horrible = true, disgusting = true },
    GAMEN = { game = true, games = true, battle = true, fight = true, match = true, duel = true, war = true, bet = true, round = true,
        roll = true, bg = true, battleground = true, arena = true },
    BOUND = { a = true, an = true, the = true, my = true, your = true, his = true, her = true, our = true, their = true,
        this = true, that = true, me = true, you = true, him = true, us = true, them = true, it = true, one = true } }
local function infW(V, lem)
    if V and VC.INFPF[lem] and V.partner and V.partner.asp == "pf" then return V.partner end
    return V
end

-- the clause's verb chain at j for subject S (S may be nil = imperative / question)
-- returns the index after the chain and the object case expected next
local function verbChain(pair, lang, toks, j, last, S, locked, subjTok)
    local function k(x) return toks[x] and not locked[x] and toks[x].key end
    local isneg = false
    local first = j
    -- adverbs between subject and verb stay where they are
    while k(j) and ADVSKIP[k(j)] do
        if k(j) == "never" then isneg = true end
        j = j + 1
    end
    local w = k(j)
    if not w then return nil end
    local tense, mainAt, modal, mtense
    local function x2(y) return (k(y + 1) == "been") and y + 2 or y + 3 end
    local drops = {}
    -- "not" may start a phrase of its own ("not ready"): the chain takes it
    local function nt(x)
        if toks[x] and toks[x].key == "not" and locked[x] == x then
            local y = x
            while locked[y] == x do locked[y] = nil; y = y + 1 end
        end
        return k(x) == "not"
    end
    if w == "do" or w == "does" or w == "did" then
        tense = (w == "did") and "past" or "pres"
        tinsert(drops, j); j = j + 1
        if nt(j) then isneg = true; tinsert(drops, j); j = j + 1 end
        while k(j) and ADVSKIP[k(j)] do j = j + 1 end
        mainAt = j
    elseif w == "will" or w == "shall" then
        tense = "fut"; tinsert(drops, j); j = j + 1
        if nt(j) then isneg = true; tinsert(drops, j); j = j + 1 end
        while k(j) and ADVSKIP[k(j)] do j = j + 1 end
        mainAt = j
        if k(j) == "be" and S and not (k(j + 1) and firstR(readings(lang, k(j + 1)), "v", "ing")) then
            -- "I will be ready" = budem pripravený
            for x = 1, tgetn(drops) do drop(toks[drops[x]]) end
            setv(toks[j], beForm(lang, "fut", S, isneg))
            toks.gfin = true
            VC.fin, VC.bt, VC.bneg = j, "fut", isneg
            return j + 1, "pred", first
        end
    elseif w == "cannot" then
        modal, mtense, isneg = "can", "pres", true; tinsert(drops, j); j = j + 1; mainAt = j
    elseif MODALS[w] and w ~= "would" then
        modal = MODALS[w]; mtense = (w == "could" or w == "should") and "cond" or "pres"
        if w == "could" then modal = "can" end
        tinsert(drops, j); j = j + 1
        if nt(j) then isneg = true; tinsert(drops, j); j = j + 1 end
        while k(j) and ADVSKIP[k(j)] do j = j + 1 end
        mainAt = j
    elseif w == "would" then
        tinsert(drops, j); j = j + 1
        if nt(j) then isneg = true; tinsert(drops, j); j = j + 1 end
        if k(j) == "like" and k(j + 1) == "to" then
            modal, mtense = "want", "cond"; tinsert(drops, j); tinsert(drops, j + 1); j = j + 2; mainAt = j
        else
            tense = "cond"; mainAt = j
        end
    elseif (w == "have" or w == "has" or w == "had") and (k(j + 1) == "been" or (nt(j + 1) and k(j + 2) == "been")) and S
           and k(x2(j)) and firstR(readings(lang, k(x2(j))), "v", "ing") then
        -- "we have been waiting" = čakáme
        tense = (w == "had") and "pastprog" or "prog"
        isneg = nt(j + 1)
        tinsert(drops, j); if isneg then tinsert(drops, j + 1) end
        tinsert(drops, x2(j) - 1)
        mainAt = x2(j)
    elseif (w == "have" or w == "has" or w == "had") and (k(j + 1) == "been" or (nt(j + 1) and k(j + 2) == "been")) and S then
        -- "I have been there" = bol som tam
        local bneg = nt(j + 1)
        local b = j + (bneg and 2 or 1)
        drop(toks[j]); if bneg then drop(toks[j + 1]) end
        setv(toks[b], beForm(lang, "past", S, bneg))
        VC.fin, VC.bt, VC.bneg = b, "past", bneg
        toks.gfin = true
        return b + 1, "pred", first
    elseif (w == "have" or w == "has" or w == "had") and k(j + 1) == "to" then
        modal, mtense = "must", (w == "had") and "past" or "pres"
        tinsert(drops, j); tinsert(drops, j + 1); j = j + 2; mainAt = j
    elseif (w == "have" or w == "has" or w == "had") and (nt(j + 1) or firstR(readings(lang, k(j + 1) or ""), "v", "pp")) and k(j + 1) ~= "to" then
        tense = "past"; tinsert(drops, j); j = j + 1
        if nt(j) then isneg = true; tinsert(drops, j); j = j + 1 end
        while k(j) and ADVSKIP[k(j)] do j = j + 1 end
        if not firstR(readings(lang, k(j) or ""), "v", "pp") then return nil end
        mainAt = j
    elseif BEW[w] and (BEW[w] == "pres" or BEW[w] == "past") then
        local bt = BEW[w]
        local x = j + 1
        local bneg = false
        if nt(x) then bneg = true; x = x + 1 end
        while k(x) and ADVSKIP[k(x)] do x = x + 1 end
        if k(x) == "going" and k(x + 1) == "to" and k(x + 2) then
            tense = "fut"; isneg = bneg
            tinsert(drops, j); if bneg then tinsert(drops, j + 1) end
            tinsert(drops, x); tinsert(drops, x + 1)
            mainAt = x + 2
        elseif k(x) and firstR(readings(lang, k(x)), "v", "ing") and (not firstR(readings(lang, k(x)), "n")
               or (S and (S.pron or S.person or S.ag == "a" or (S.p ~= 3)) and not S.it)) then
            tense = (bt == "pres") and "prog" or "pastprog"; isneg = bneg
            tinsert(drops, j); if bneg then tinsert(drops, j + 1) end
            mainAt = x
        else
            -- "to be": the verb itself, then a predicate
            if not S then return nil end
            -- "the war is over" = vojna skončila
            if k(x) == "over" and S.p == 3 and not toks[x + 1] and not bneg then
                local Ve = getVerb(lang, "end")
                local f = Ve and finite(lang, Ve, "past", S, false)
                if f then
                    setv(toks[j], f); drop(toks[x])
                    toks.gfin = true
            VC.fin, VC.bt = j, nil
                    return x + 1, nil, first
                end
            end
            setv(toks[j], beForm(lang, bt, S, bneg))
            if bneg then drop(toks[j + 1]) end
            toks.gfin = true
            VC.fin, VC.bt, VC.bneg = j, bt, bneg
            return j + (bneg and 2 or 1), "pred", first
        end
    end
    if modal then
        local M = MODAL[lang][modal]
        if not S then return nil end
        local f
        local i = pidx(S)
        if mtense == "pres" then f = M[i]; if f and isneg then f = neg(f) end
        else
            f = modalL(lang, M, S)
            if f then
                if isneg then f = neg(f) end
                local aux = (mtense == "cond") and COND[lang][i] or AUXPAST[lang][i]
                if aux ~= "" then f = f .. " " .. aux end
            end
        end
        if not f then return nil end
        -- the main verb: infinitive
        local mk = k(mainAt)
        if not mk then return nil end
        local R = readings(lang, mk)
        local rv = firstR(R, "v", "base")
        if not rv or GAMEV[rv[2]] then return nil end
        local V = infW(getVerb(lang, rv[2]), rv[2])
        local inf = V and V.inf or look(lang, "xv", rv[2])
        if not inf then return nil end
        for x = 1, tgetn(drops) do drop(toks[drops[x]]) end
        -- the modal goes on its own token, the infinitive on the verb
        setv(toks[drops[1]], f)
        local refl = V and V.refl or ""
        setv(toks[mainAt], (refl ~= "" and refl .. " " or "") .. inf)
        toks.gfin = true
        VC.fin = drops[1]
        return mainAt + 1, (DATV[rv[2]] and "dat" or "obj"), first, rv[2]
    end
    if not mainAt then mainAt = j end
    local mk = k(mainAt)
    if not mk then return nil end
    local R = readings(lang, mk)
    local rv
    if tense == "pres" or tense == "fut" or tense == "cond" then rv = firstR(R, "v", "base")
    elseif tense == "past" and drops[1] and (k(drops[1]) == "did") then rv = firstR(R, "v", "base")
    elseif tense == "past" then rv = firstR(R, "v", "pp")
    elseif tense == "prog" or tense == "pastprog" then rv = firstR(R, "v", "ing")
    else
        -- plain verb: past form, or present (base / -s by the subject)
        if not S then return nil end
        rv = firstR(R, "v", "past")
        if rv then tense = "past"
        else
            local want = (S.p == 3 and S.n == "s") and "s3" or "base"
            rv = firstR(R, "v", want)
            tense = "pres"
        end
    end
    if not rv or GAMEV[rv[2]] then return nil end
    if not S then return nil end
    local lem = rv[2]
    local V = getVerb(lang, lem)
    -- "look for" = hľadať, "looks ugly" = vyzerá škaredo
    local lookFor, lookAdj, dropAdj
    if lem == "lose" then
        -- "we lost" (no object), "lost the game" = prehrali sme
        local nk = k(mainAt + 1)
        local nk2 = nk and (ART[nk] or POSSD[nk] or DEMD[nk]) and k(mainAt + 2) or nk
        if not toks[mainAt + 1] or CLAUSE[toks[mainAt + 1].key] or VC.GAMEN[nk2 or ""] then V = getVerb(lang, "losegame") or V end
    end
    -- "our village burned" = zhorela, "nothing dropped" = nič nepadlo: no object
    if VC.INTR[lem] then
        local nt0 = toks[mainAt + 1]
        local nk = nt0 and nt0.key
        if not nt0 or CLAUSE[nk] or PREP[lang][nk] or ADVSKIP[nk] or nk == "today" or nk == "yesterday" or nk == "again" then
            local Vi = getVerb(lang, VC.INTR[lem])
            if Vi then V = Vi end
        end
    end
    -- "the flowers smell nice" = kvety pekne voňajú, "smells bad" = smrdí
    if lem == "smell" then
        local nk = k(mainAt + 1)
        local Rn = nk and readings(lang, nk)
        local ra = Rn and firstR(Rn, "a")
        if ra and VC.BADSMELL[ra[2]] then
            V = getVerb(lang, "stink") or V
            dropAdj = true
        elseif ra then
            V = getVerb(lang, "smellgood") or V
            lookAdj = true
        end
    end
    if lem == "look" then
        local nk = k(mainAt + 1)
        local Rn = nk and readings(lang, nk)
        if nk == "for" then lookFor = true; lem = "search"; V = getVerb(lang, lem)
        elseif Rn and firstR(Rn, "a") and not (firstR(Rn, "n") and k(mainAt + 2) and firstR(readings(lang, k(mainAt + 2)), "n")) then
            lookAdj = true; V = getVerb(lang, "lookadj")
        end
    end
    if not V then return nil end
    if tense == "fut" and V.asp ~= "pf" and V.partner and V.partner.asp == "pf" and VC.BOUND[k(mainAt + 1) or ""] then V = V.partner end
    local f = finite(lang, V, tense, S, isneg)
    if not f then return nil end
    for x = 1, tgetn(drops) do drop(toks[drops[x]]) end
    setv(toks[mainAt], f)
    toks.gfin = true
    VC.fin, VC.bt = mainAt, nil
    if dropAdj then drop(toks[mainAt + 1]); return mainAt + 2, nil, first, lem end
    if lookFor then drop(toks[mainAt + 1]); return mainAt + 2, "obj", first, lem end
    if lookAdj then VC.bt = "look"; return mainAt + 1, "pred", first, "look" end
    -- "to V" after the verb: infinitive ("I want to play", "try to come")
    local nx = mainAt + 1
    if k(nx) == "to" and k(nx + 1) then
        local R2 = readings(lang, k(nx + 1))
        local r2 = firstR(R2, "v", "base")
        if r2 and not GAMEV[r2[2]] and not firstR(R2, "n") then
            local V2 = infW(getVerb(lang, r2[2]), r2[2])
            local inf = V2 and V2.inf or look(lang, "xv", r2[2])
            if inf then
                drop(toks[nx])
                setv(toks[nx + 1], ((V2 and V2.refl ~= "") and V2.refl .. " " or "") .. inf)
                return nx + 2, (DATV[r2[2]] and "dat" or "obj"), first, r2[2]
            end
        end
    end
    return mainAt + 1, (DATV[rv[2]] and "dat" or "obj"), first, rv[2]
end

-- covers of the phrase list (several words): the step leaves them alone
local function phraseCover(pair, toks, n)
    local locked, lastOf = {}, {}
    local maxn = pair.maxPhrase or 1
    local i = 1
    while i <= n do
        local m = n - i + 1
        if m > maxn then m = maxn end
        local hit = 0
        while m >= 2 do
            local ks = {}
            for j = i, i + m - 1 do tinsert(ks, toks[j].key) end
            local key = tconcat(ks, " ")
            -- "from the", "in my": the grammar does them (zo severu)
            if m == 2 and PREP[pair.grammarLang][ks[1]] and (ART[ks[2]] or POSSD[ks[2]] or DEMD[ks[2]]) then break end
            -- "the mage" + is casting: the subject of a verb is the grammar's
            if m == 2 and (ART[ks[1]] or DEMD[ks[1]] or POSSD[ks[1]]) and getNoun(pair.grammarLang, ks[2]) and toks[i + 2] then
                local Rv = readings(pair.grammarLang, toks[i + 2].key)
                if BEW[toks[i + 2].key] or firstR(Rv, "v", "s3") or firstR(Rv, "v", "past") then break end
            end
            -- "one more tank" = ešte jedného tanka
            if m == 2 and ks[2] == "more" and (NUMV[ks[1]] or strfind(ks[1], "^%d+$")) and toks[i + 2]
               and firstR(readings(pair.grammarLang, toks[i + 2].key), "n") then break end
            if pair.phrases[key] or (pair.slotTables and pair.slotTables.dungeon and pair.slotTables.dungeon[key]) then hit = m; break end
            m = m - 1
        end
        if hit > 0 then
            for j = i, i + hit - 1 do locked[j] = i end
            lastOf[i] = i + hit - 1
            i = i + hit
        else
            i = i + 1
        end
    end
    return locked, lastOf
end

local ADVW = { sk = { very = "veľmi", really = "naozaj", so = "tak", too = "príliš" },
               cs = { very = "velmi", really = "opravdu", so = "tak", too = "příliš" } }
local C = { ADVW = ADVW, PREP = PREP, DATV = DATV, CLAUSE = CLAUSE, SUBJ = SUBJ, DROPSUBJ = DROPSUBJ, OBJ = OBJ, PRON = PRON, ART = ART, POSSD = POSSD, DEMD = DEMD, QDET = QDET, DITR = DITR, TIMEN = TIMEN, GAMEV = GAMEV, impf = impf, withRefl = withRefl, neg = neg, getAdj = getAdj, adjForm = adjForm, vocal = vocal, getVerb = getVerb, BEW = BEW, NUMV = NUMV, NUMW = NUMW,
    finite = finite, VC = VC,
    -- the target-language preposition that ends a phrase sets the case after it
    TPREP = { ["do"] = 2, z = 2, zo = 2, ze = 2, od = 2, bez = 2, u = 2, okolo = 2, kolem = 2, ["blízko"] = 2, pre = 4, pro = 4,
        cez = 4, ["přes"] = 4, s = 6, so = 6, se = 6, pod = 6, nad = 6, pred = 6, ["před"] = 6, medzi = 6, mezi = 6, o = 5, po = 5,
        pri = 5, ["při"] = 5, k = 3, ku = 3, ke = 3 },
    -- object pronouns that stand before the verb when a subject is named ("kráľovná mi dala")
    CLIT = { mi = true, ti = true, mu = true, ho = true, ju = true, ma = true, ["ťa"] = true, ["nám"] = true, ["vám"] = true, im = true,
        ich = true, jej = true, ji = true, to = true, ["jí"] = true, ["mě"] = true, ["tě"] = true, je = false, jim = true, ["nás"] = true },
    -- "looks ugly" = vyzerá škaredo / vypadá ošklivě (the adverb; other adjectives agree)
    LOOKADV = {
        sk = { good = "dobre", fine = "dobre", bad = "zle", nice = "pekne", pretty = "pekne", beautiful = "krásne", ugly = "škaredo",
            great = "skvele", awesome = "úžasne", amazing = "úžasne", weird = "čudne", strange = "zvláštne", funny = "smiešne",
            tired = "unavene", old = "staro", new = "novo", easy = "ľahko", hard = "ťažko", dangerous = "nebezpečne",
            terrible = "hrozne", stupid = "hlúpo", sad = "smutne", happy = "šťastne", delicious = "chutne", expensive = "draho",
            cheap = "lacno", strong = "silno", weak = "slabo" },
        cs = { good = "dobře", fine = "dobře", bad = "špatně", nice = "hezky", pretty = "hezky", beautiful = "krásně", ugly = "ošklivě",
            great = "skvěle", awesome = "úžasně", amazing = "úžasně", weird = "divně", strange = "zvláštně", funny = "vtipně",
            tired = "unaveně", old = "staře", new = "nově", easy = "snadno", hard = "těžce", dangerous = "nebezpečně",
            terrible = "hrozně", stupid = "hloupě", sad = "smutně", happy = "šťastně", delicious = "chutně", expensive = "draze",
            cheap = "levně", strong = "silně", weak = "slabě" } },
    PREDW = { sk = { afk = "preč (AFK)", back = "späť", here = "tu", there = "tam", home = "doma", away = "preč", online = "online", offline = "offline" },
              cs = { afk = "pryč (AFK)", back = "zpátky", here = "tady", there = "tam", home = "doma", away = "pryč", online = "online", offline = "offline" } },
    ATSKIP = { look = true, looking = true, looked = true, looks = true, stare = true, staring = true, laugh = true, laughing = true,
        shoot = true, shooting = true, aim = true, point = true, yell = true, yelling = true, smile = true, smiling = true,
        throw = true, mad = true, angry = true, good = true, bad = true, ["arrive"] = true, ["arrived"] = true },
    INNA = { sky = true, street = true, island = true, field = true, market = true, square = true, farm = true, ship = true,
        boat = true, beach = true, server = true, map = true, picture = true, screen = true, page = true, list = true, roof = true,
        coast = true, shore = true, mountain = true },
    WH = { where = true, what = true, who = true, how = true, why = true },
    OWN = { [1] = "my", [2] = "your", [4] = "our" } }

-- reflexive sa/se/si before the verb when the subject is named ("loď sa potápa")
local function reflFirst(t)
    local v = t.gv
    if not v then return end
    local a, b, w, r = strfind(v, "^(%S+) (s[aei])$")
    if a then t.gv = r .. " " .. w end
end

-- what a verb chain leaves for the next noun phrase
local function afterChain(st, case, vlem, subjX)
    st.pending = (case == "dat") and 3 or ((case == "obj") and 4 or ((case == "pred") and "pred" or nil))
    st.coord = nil
    st.lastVerbLem = vlem
    st.lastCase = st.pending
    st.fin, st.subjX, st.clDone = C.VC.fin, subjX, nil
    st.vprep = C.VC.VPREP[vlem or ""]
    st.bt, st.bneg = C.VC.bt, C.VC.bneg
    C.VC.bt = nil
    local S = st.S
    st.owner = S and C.OWN[(S.n == "p") and (S.p + 3) or S.p]
    -- "the dragon ... in his cave" = vo svojej jaskyni (his/her/its/their of the subject)
    if S and S.p == 3 then
        if S.n == "p" then st.owner = "their"
        elseif S.g == "f" then st.owner = "her"
        elseif S.g == "n" then st.owner = "its"
        else st.owner = "his" end
    end
    if subjX and st.fin and st.toks[st.fin] then reflFirst(st.toks[st.fin]) end
end

-- "the leader of the guild": of + noun phrase = genitive
local function ofChain(st, i)
    local toks, locked = st.toks, st.locked
    while toks[i] and toks[i].key == "of" and not locked[i] and toks[i + 1] and not locked[i + 1] do
        local np2 = parseNP(st.pair, st.lang, toks, i + 1, st.n, locked)
        if not (np2 and np2.head) then break end
        drop(toks[i])
        inflectNP(st.pair, st.lang, toks, np2, 2, st.keepPh)
        i = np2.last + 1
    end
    return i
end

local function subjFromNP(lang, np)
    local hn = getNoun(lang, np.head[2][2])
    local num = (np.head[2][3] == "pl" or np.pl or (np.numv and np.numv ~= 1) or (hn and hn.plonly)) and "p" or "s"
    local g = hn and hn.g or "i"
    return { p = 3, n = num, g = (g == "f" and "f") or (g == "n" and "n") or "m", ag = (g == "p") and "a" or g, person = (g == "p") }
end

-- "I am ready", "she is very tired": the adjective agrees with the subject
local function predAdj(st, np)
    local lang, toks, S = st.lang, st.toks, st.S
    for x = 1, tgetn(np.adjs) do
        local a = np.adjs[x]
        if a[3] == "adv" then setv(toks[a[1]], C.ADVW[lang][toks[a[1]].key] or ((lang == "sk") and "veľmi" or "velmi"))
        elseif st.bt == "look" and a[2][3] == "base" and C.LOOKADV[lang][a[2][2]] then
            setv(toks[a[1]], C.LOOKADV[lang][a[2][2]])
        elseif a[2][2] == "far" and a[2][3] == "base" then
            setv(toks[a[1]], (lang == "sk") and "ďaleko" or "daleko")
        elseif a[2][2] == "afraid" and toks[np.last + 1] and toks[np.last + 1].key == "of" and st.fin and st.bt then
            -- "he is afraid of the dark" = bojí sa tmy
            local Vf = C.getVerb(lang, "fear")
            local f = Vf and C.finite(lang, Vf, st.bt, S, st.bneg)
            if f then
                local ft = toks[st.fin]
                setv(ft, f)
                if st.subjX then reflFirst(ft) end
                if st.bneg and toks[st.fin + 1] and toks[st.fin + 1].key == "not" then drop(toks[st.fin + 1]) end
                drop(toks[a[1]])
            end
        else
            local A = C.getAdj(lang, a[2][2])
            local kv = st.keepPh["a:" .. a[2][2]]
            if A and not ((kv == "1" or (kv == "2" and S.it)) and a[2][3] == "base") then
                local base = A.base
                if a[2][3] == "cmp" then base = A.cmp elseif a[2][3] == "sup" then base = A.sup end
                local g = (S.g == "f") and "f" or ((S.g == "n") and "n" or ((S.n == "p" and S.ag) or "p"))
                if lang == "cs" and g == "p" then g = "a" end
                if lang == "sk" and g == "a" and (S.pron or S.person) then g = "p" end
                if base then setv(toks[a[1]], C.adjForm(lang, base, g, S.n, 1)) end
            end
        end
    end
    if np.art then drop(toks[np.art]) end
end

-- a noun phrase at i: object, subject, predicate or alone. nil = none here
local function stepNP(st, i)
    local p = st.pending
    local w0 = st.toks[i].key
    -- "I will be back", "I was afk": words of place after "to be"
    if p == "pred" and C.PREDW[st.lang][w0] and not st.locked[i] then
        setv(st.toks[i], C.PREDW[st.lang][w0])
        st.pending, st.coord, st.lastCase = nil, nil, "pred"
        return i + 1
    end
    if w0 == "back" then return nil end
    local np = parseNP(st.pair, st.lang, st.toks, i, st.n, st.locked, p == "pred")
    if not np then return nil end
    if np.head then
        local c = (type(p) == "number") and p or 1
        local after = np.last + 1
        if (c == 1 and p ~= "pred") or st.coord then
            -- the subject of a verb that follows
            local Sx = subjFromNP(st.lang, np)
            local nx, case, _, vl = verbChain(st.pair, st.lang, st.toks, after, st.n, Sx, st.locked)
            if nx then
                st.S = Sx
                inflectNP(st.pair, st.lang, st.toks, np, 1, st.keepPh)
                afterChain(st, case, vl, true)
                -- "where the blacksmith is" = kde je kováč
                local pk = st.toks[np.first - 1] and st.toks[np.first - 1].key
                if C.WH[pk or ""] and case == "pred" and nx == st.n + 1 and st.fin == after then
                    local bt = st.toks[after]
                    for x = np.first, np.last do
                        local t = st.toks[x]
                        if not t.gdrop then
                            setv(t, bt.gv .. " " .. (t.gv or t.orig)); drop(bt)
                            break
                        end
                    end
                end
                return nx
            end
            -- "the music in this zone is ...": the verb may come later
            if c == 1 and p ~= "pred" and not st.S then st.pendingSubj = Sx end
            -- a lone word with no verb ("gratz man", "ty dude"): the phrase list's word
            if c == 1 and not st.coord and np.first == np.last and st.pair.phrases[st.toks[np.first].key] then
                st.pending = nil
                return after
            end
        end
        if type(p) == "number" and p ~= 1 and st.owner and np.detk == st.owner then np.own = true end
        local fw = inflectNP(st.pair, st.lang, st.toks, np, c, st.keepPh)
        if st.vprep and c == 4 then
            for x = np.first, np.last do
                local t = st.toks[x]
                if not t.gdrop then setv(t, st.vprep .. " " .. (t.gv or t.orig)); break end
            end
        end
        st.vprep = nil
        st.lastCase = (p == "pred") and "pred" or c
        st.pending, st.coord = nil, nil
        return ofChain(st, after)
    end
    if np.nohead and p == "pred" and st.S then
        predAdj(st, np)
        st.lastCase = "pred"
        st.pending, st.coord = nil, nil
        return np.last + 1
    end
    return nil
end

-- a preposition at i (one or two words)
local function stepPrep(st, i)
    local lang, toks, n, locked = st.lang, st.toks, st.n, st.locked
    local t = toks[i]
    local w = t.key
    local nk1 = toks[i + 1] and toks[i + 1].key
    local two = nk1 and not locked[i + 1] and C.PREP[lang][w .. " " .. nk1]
    local P = two or C.PREP[lang][w]
    local span = two and 2 or 1
    local nxi = i + span
    local nxk = toks[nxi] and not locked[nxi] and toks[nxi].key
    if w == "to" and not two and nxk and firstR(readings(lang, nxk), "v", "base") and not firstR(readings(lang, nxk), "n") then
        -- "to" + verb: the infinitive marker (the verb is done by the verb chain)
        st.pending = nil
        return i + 1
    end
    if w == "like" and not two then return nil end
    -- "look at", "laugh at": the phrase list's words
    if w == "at" and not two and toks[i - 1] and C.ATSKIP[toks[i - 1].key] then return nil end
    st.pending, st.coord = nil, nil
    if nxk and C.OBJ[nxk] then
        if w == "to" then
            setv(toks[nxi], C.PRON[lang][nxk][3]); drop(t)
        elseif w ~= "of" and P[2] ~= 1 then
            local f = C.PRON[lang][nxk][P[2]]
            if f then
                setv(toks[nxi], f)
                setv(t, C.vocal(lang, P[1], f))
                if two then drop(toks[i + 1]) end
            end
        end
        st.lastCase = nil
        return nxi + 1
    end
    local np = nxk and parseNP(st.pair, lang, toks, nxi, n, locked)
    if not (np and np.head) then return nil end
    local c, pw = P[2], P[1]
    local hn = getNoun(lang, np.head[2][2])
    local person = hn and (hn.g == "p" or (lang == "cs" and hn.g == "a"))
    if w == "to" and person then pw, c = "", 3 end
    if w == "from" and person then pw = "od" end
    if st.owner and np.detk == st.owner then np.own = true end
    -- "in the sky" = na oblohe, "in the market" = na trhu
    if w == "in" and C.INNA[np.head[2][2]] then pw = "na" end
    if w == "in" and C.TIMEN[np.head[2][2]] then
        if lang == "sk" then pw, c = "o", 4 else pw, c = "za", 4 end
    end
    local fw = inflectNP(st.pair, lang, toks, np, c, st.keepPh)
    if pw == "" then drop(t) else setv(t, C.vocal(lang, pw, fw)) end
    if two then drop(toks[i + 1]) end
    st.lastCase = c
    return ofChain(st, np.last + 1)
end

-- the phrase list's subject + verb ("i will", "we need", "it is" + -ing):
-- the grammar takes them when the verb after them is one it knows
local AUXTRY = { will = true, can = true, could = true, should = true, must = true, would = true, have = true, has = true,
    lost = true, lose = true,
    had = true, need = true, needs = true, want = true, wants = true, cannot = true }
local AUXING = { am = true, is = true, are = true, was = true, were = true }

local function stepLocked(st, i)
    local toks, locked = st.toks, st.locked
    local s0 = locked[i]
    local e = st.lastOf[s0] or i
    local a, b = toks[i].key, toks[e].key
    local nx1 = toks[e + 1] and toks[e + 1].key
    local a2 = toks[i + 1] and toks[i + 1].key
    if C.SUBJ[a] and nx1 and ((e == i + 1 and (AUXTRY[b] or (AUXING[b] and (a ~= "it" or firstR(readings(st.lang, nx1), "v", "ing")))))
       or (e == i + 2 and b == "to" and AUXTRY[a2])) then
        for x = i, e do locked[x] = nil end
        local Sx = C.SUBJ[a]
        local nx, case, _, vl = verbChain(st.pair, st.lang, toks, i + 1, st.n, Sx, locked)
        if nx then
            st.S = Sx
            local dr = C.DROPSUBJ[a] or (a == "it" and case ~= "pred") or (case == "pred" and a ~= "it")
            if dr then drop(toks[i]) end
            afterChain(st, case, vl, not dr)
            -- the grammar made the verb: the template's own verb is not used
            if st.tplSpan and st.tplSpan[s0] then toks.tplLock = nil end
            return nx
        end
        for x = i, e do locked[x] = s0 end
    end
    -- a verb or preposition at the end of the phrase sets the case of what follows
    st.pending, st.coord = nil, nil
    -- "i lost" + my sword = svoj meč
    if C.SUBJ[a] and e > i then
        local S = C.SUBJ[a]
        st.owner = C.OWN[(S.n == "p") and (S.p + 3) or S.p]
    end
    -- "how do i get to" = ako sa dostanem do: the case after "do"
    local ks = {}
    for x = s0, e do tinsert(ks, toks[x].key) end
    local pv = st.pair.phrases[tconcat(ks, " ")]
    local lw
    if type(pv) == "string" then _, _, lw = strfind(pv, "(%S+)%s*$") end
    if lw and C.TPREP[lw] then
        st.pending = C.TPREP[lw]; st.lastCase = st.pending
        return e + 1
    end
    local P = C.PREP[st.lang][b]
    if P and b ~= "to" and b ~= "of" and b ~= "like" then st.pending = P[2] end
    local R = readings(st.lang, b)
    if not st.pending and (firstR(R, "v", "base") or firstR(R, "v", "past") or firstR(R, "v", "s3") or firstR(R, "v", "ing")) and not firstR(R, "n") then
        st.pending = C.DATV[b] and 3 or 4
        st.lastVerbLem = b
    end
    if b == "need" or b == "want" or b == "have" or b == "got" or b == "get" then st.pending = 4 end
    -- "give me" + some water = nejakú vodu
    if C.OBJ[b] and e > i and C.DITR[a] then st.pending = 4 end
    st.lastCase = st.pending
    return e + 1
end

-- "is the bank open", "are you ready": to be first, then the subject
local function stepBeQ(st, i)
    local toks, locked, lang = st.toks, st.locked, st.lang
    local w = toks[i].key
    local bt = C.BEW[w]
    if not (bt == "pres" or bt == "past") or i ~= st.clauseStart or locked[i] then return nil end
    local j = i + 1
    local bneg = false
    if toks[j] and toks[j].key == "not" and not locked[j] then bneg = true; j = j + 1 end
    local t2 = toks[j]
    if not t2 or locked[j] then return nil end
    local S, after
    if C.SUBJ[t2.key] and t2.key ~= "who" then
        S = C.SUBJ[t2.key]
        if t2.key ~= "it" then drop(t2) end
        after = j + 1
    else
        local np = parseNP(st.pair, lang, toks, j, st.n, locked)
        if not (np and np.head) then return nil end
        S = subjFromNP(lang, np)
        inflectNP(st.pair, lang, toks, np, 1, st.keepPh)
        after = np.last + 1
    end
    if not toks[after] then return nil end
    setv(toks[i], beForm(lang, bt, S, bneg))
    if bneg then drop(toks[i + 1]) end
    st.S = S
    C.VC.fin, C.VC.bt, C.VC.bneg = i, bt, bneg
    afterChain(st, "pred", nil, false)
    toks.gfin = true
    toks.question = true
    return after
end

-- an object pronoun after a verb: "help me" = mi, "see you" = ťa
local function stepObj(st, i)
    local lang, toks = st.lang, st.toks
    local t = toks[i]
    local P = C.PRON[lang][t.key]
    if st.vprep and st.pending == 4 then
        setv(t, st.vprep .. " " .. P[4])
        st.vprep, st.pending, st.coord, st.lastCase = nil, 4, nil, nil
        return i + 1
    end
    if st.pending == 3 then setv(t, P.dat)
    else
        -- "give me the key": me = dative
        local nx = toks[i + 1] and toks[i + 1].key
        if nx and (C.ART[nx] or C.POSSD[nx] or C.DEMD[nx] or C.QDET[nx] or firstR(readings(lang, nx), "n")) and C.DITR[st.lastVerbLem or ""] then
            setv(t, P.dat)
        else setv(t, P.acc) end
    end
    -- the pronoun goes before the verb after a named subject ("kráľovná mi dala"),
    -- and after the modal ("môžeš mi pomôcť")
    local ft = st.fin and toks[st.fin]
    if ft and ft.gv and st.fin < i and not st.clDone and C.CLIT[t.gv] then
        if st.subjX then
            setv(ft, t.gv .. " " .. ft.gv); drop(t)
        elseif st.fin < i - 1 then
            setv(ft, ft.gv .. " " .. t.gv); drop(t)
        end
        st.clDone = true
    end
    st.pending, st.coord, st.lastCase = 4, nil, nil
    return i + 1
end

-- a verb with no subject at the start of a clause: imperative
local function stepImp(st, i)
    local lang, toks, locked = st.lang, st.toks, st.locked
    local t = toks[i]
    local w = t.key
    local function k(x) return toks[x] and not locked[x] and toks[x].key end
    local isStart = (i == st.clauseStart) or (toks[i - 1] and (toks[i - 1].key == "please" or toks[i - 1].key == "pls" or toks[i - 1].key == "plz"))
    if not isStart or locked[i] then return nil end
    if w == "do" and k(i + 1) == "not" and k(i + 2) then
        local r2 = firstR(readings(lang, k(i + 2)), "v", "base")
        if not r2 or C.GAMEV[r2[2]] then return nil end
        local V = C.getVerb(lang, r2[2])
        local W = V and C.impf(V)
        local f = W and W.imp[1]
        if not f then return nil end
        drop(toks[i]); drop(toks[i + 1])
        setv(toks[i + 2], C.withRefl(C.neg(f), W.refl))
        st.pending, st.lastVerbLem = C.DATV[r2[2]] and 3 or 4, r2[2]
        st.lastCase = st.pending
        return i + 3
    end
    local R = readings(lang, w)
    local rv = firstR(R, "v", "base")
    if not rv or C.GAMEV[rv[2]] then return nil end
    local V = C.getVerb(lang, rv[2])
    if not V or not V.imp[1] then return nil end
    local nk = k(i + 1)
    local objNext = nk and (C.OBJ[nk] or C.ART[nk] or C.POSSD[nk] or C.DEMD[nk] or nk == "here" or nk == "there" or nk == "up"
        or nk == "down" or nk == "out" or nk == "away" or nk == "back")
    if (firstR(R, "n") or firstR(R, "a")) and not objNext then return nil end
    setv(t, C.withRefl(V.imp[1], V.refl))
    st.pending, st.lastVerbLem = C.DATV[rv[2]] and 3 or 4, rv[2]
    st.lastCase = st.pending
    st.owner, st.fin, st.subjX, st.clDone = "your", i, nil, nil
    return i + 1
end

-- a lone known word: its base form; a verb after a phrase: infinitive
local function stepLone(st, i)
    local lang, toks = st.lang, st.toks
    local t = toks[i]
    local w = t.key
    local R = readings(lang, w)
    if st.locked[i] or st.pair.phrases[w] or tgetn(R) == 0 then
        if st.pending ~= "pred" then st.pending = nil end
        -- "the priest healed" + the whole group: a verb of the phrase list takes an object
        local rv = not st.locked[i] and st.pair.phrases[w] and not firstR(R, "n")
            and (firstR(R, "v", "past") or firstR(R, "v", "s3") or firstR(R, "v", "base"))
        if rv then st.pending, st.lastVerbLem, st.lastCase = 4, rv[2], 4 end
        -- a number word alone ("level forty")
        local nv = C.NUMV[w]
        if tgetn(R) == 0 and not st.pair.phrases[w] and nv and type(C.NUMW[lang][nv]) == "string" then setv(t, C.NUMW[lang][nv]) end
        return i + 1
    end
    local r = R[1]
    local f
    if r[1] == "n" then
        local N = getNoun(lang, r[2])
        f = N and ((r[3] == "pl") and N.p[1] or N.s[1]) or look(lang, "xn", r[2])
    elseif r[1] == "v" then
        local V = C.getVerb(lang, r[2])
        if r[3] == "past" or r[3] == "s3" then st.lastVerbLem = r[2] end
        if V and r[3] == "past" then f = V.past[1]
        elseif V then
            f = V.inf
            if V.refl ~= "" then f = V.refl .. " " .. f end
            st.pending, st.lastVerbLem = C.DATV[r[2]] and 3 or 4, r[2]
            st.lastCase = st.pending
            if f then setv(t, f) end
            return i + 1
        else f = look(lang, "xv", r[2]) end
    elseif r[1] == "a" then
        local A = C.getAdj(lang, r[2])
        f = A and ((r[3] == "cmp" and A.cmp) or (r[3] == "sup" and A.sup) or (r[3] == "base" and A.base)) or look(lang, "xa", r[2])
    else f = look(lang, "d", r[2]) end
    if f then setv(t, f) end
    if st.pending ~= "pred" then st.pending = nil end
    if r[1] == "v" and (r[3] == "past" or r[3] == "s3") and not firstR(R, "n") then st.pending, st.lastCase = 4, 4 end
    return i + 1
end

-- the fixed words of a template that matches the part ("where can i buy <rest>")
-- are left to the template; the rest of the part gets the grammar.
-- Returns false when the template covers the whole part.
local NOUNBACK = { warrior = "war", warlock = "lock", hunter = "hunt" }
local function tplLock(pair, toks, n, locked, lastOf)
    -- "the war", "a lock": the class-name shorthand is the everyday word
    for x = 2, n do
        local t, pk = toks[x], toks[x - 1].key
        local nb = NOUNBACK[t.key]
        if nb and strlower(t.orig or "") == nb and (ART[pk] or DEMD[pk] or POSSD[pk]) then t.key = nb end
    end
    -- item names in [brackets] ("WTB [Black Lotus]") are left as they are
    local lt = pair.lineText
    if lt and strfind(lt, "[", 1, true) then
        local bw = {}
        for inside in gfind(lt, "%[([^%]]*)%]") do
            for w in gfind(inside, "[%w'\128-\255]+") do bw[w] = true end
        end
        for x = 1, n do
            if bw[strlower(toks[x].orig or "")] and not locked[x] then locked[x] = x; lastOf[x] = x end
        end
    end
    local tl = CT.TemplateLits and CT.TemplateLits(pair, toks)
    if not tl then return true end
    if tl == true then return false end
    -- each run of the template's fixed words is locked like a phrase
    local spans = {}
    local x = 1
    while x <= n do
        if tl[x] then
            local e = x
            while tl[e + 1] do e = e + 1 end
            for y = x, e do
                local s0 = locked[y]
                if s0 then
                    for z = s0, lastOf[s0] or s0 do locked[z] = nil end
                    lastOf[s0] = nil
                end
            end
            for y = x, e do locked[y] = x end
            lastOf[x] = e
            spans[x] = true
            toks.tplLock = true
            x = e + 1
        else
            x = x + 1
        end
    end
    return spans
end

function CT.EnGrammarRun(pair, toks)
    local lang = pair.grammarLang
    if not lang or not CT.enLex then return end
    local n = tgetn(toks)
    if n == 0 then return end
    local locked, lastOf = phraseCover(pair, toks, n)
    local spans = tplLock(pair, toks, n, locked, lastOf)
    if not spans then return end
    -- "who has the key", "do you have": a question (the templates added the "?")
    local k1, k2 = toks[1].key, toks[2] and toks[2].key
    if C.WH[k1] or k1 == "who" or ((k1 == "do" or k1 == "does" or k1 == "did" or k1 == "can" or k1 == "could" or k1 == "will"
        or k1 == "would" or k1 == "is" or k1 == "are" or k1 == "was" or k1 == "were" or k1 == "should") and k2
        and (C.SUBJ[k2] or k2 == "anyone" or k2 == "anybody" or k2 == "someone" or k2 == "somebody" or C.ART[k2] or C.POSSD[k2] or C.DEMD[k2])) then
        toks.question = true
    end
    local st = { pair = pair, lang = lang, toks = toks, n = n, locked = locked, lastOf = lastOf, clauseStart = 1,
        keepPh = setmetatable({}, { __index = function(_, name) return look(lang, "keep", name) end }),
        tplSpan = (type(spans) == "table") and spans or nil }
    local i = 1
    while i <= n do
        local w = toks[i].key
        local nx
        if locked[i] then
            nx = stepLocked(st, i)
        elseif C.CLAUSE[w] then
            if (w == "and" or w == "or" or w == "but") then
                if st.lastCase then st.pending, st.coord = st.lastCase, true end
            else
                st.S, st.pending, st.lastCase, st.coord = nil, nil, nil, nil
                st.owner, st.fin, st.subjX = nil, nil, nil
            end
            st.pendingSubj = nil
            st.clauseStart = i + 1
            nx = i + 1
        elseif C.SUBJ[w] and not ((w == "it" or w == "you" or w == "her") and st.pending and st.pending ~= "pred" and not st.coord) then
            local Sx = C.SUBJ[w]
            local x, case, _, vl = verbChain(pair, lang, toks, i + 1, n, Sx, locked)
            if x then
                st.S = Sx
                local dr = C.DROPSUBJ[w] or (w == "it" and case ~= "pred") or (case == "pred" and w ~= "it")
                if dr then drop(toks[i]) end
                afterChain(st, case, vl, not dr)
                nx = x
            else
                nx = i + 1
            end
        elseif C.OBJ[w] and type(st.pending) == "number" and not (w == "her" and toks[i + 1] and not locked[i + 1]
                and (firstR(readings(lang, toks[i + 1].key), "n") or firstR(readings(lang, toks[i + 1].key), "a"))) then
            nx = stepObj(st, i)
        elseif C.PREP[lang][w] or (toks[i + 1] and C.PREP[lang][w .. " " .. toks[i + 1].key]) then
            nx = stepPrep(st, i)
        end
        if not nx and st.pendingSubj and not st.S then
            local x, case, _, vl = verbChain(pair, lang, toks, i, n, st.pendingSubj, locked)
            if x then
                st.S = st.pendingSubj
                st.pendingSubj = nil
                afterChain(st, case, vl, true)
                nx = x
            end
        end
        if not nx then nx = stepBeQ(st, i) end
        if not nx then nx = stepImp(st, i) end
        if not nx then nx = stepNP(st, i) end
        if not nx then nx = stepLone(st, i) end
        i = nx
    end
end

-- a word the lexicon knows (for the coverage of the word-by-word lookup)
function CT.EnGrammarKnows(pair, key)
    local lang = pair.grammarLang
    if not lang or not CT.enLex then return false end
    return tgetn(readings(lang, key)) > 0
end
