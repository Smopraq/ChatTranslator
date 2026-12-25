-- ChatTranslator: Reflexive.lua
-- 0.8.35: verbs that mean something else with sa / se or si:
--   vrátiť = give back      vrátiť sa = come back
--   požičať = lend          požičať si = borrow
--   hádať = guess           hádať sa = argue
-- CT.markSaSi runs first in markWords (Core.lua). It finds the sa / se / si
-- that belongs to a verb of the lists below, takes it out and gives the verb
-- a key of its own ("\3r:...") with the reflexive English. After that the
-- word is an ordinary verb for every later step (som / si / sme, by, order,
-- he / she), so no other rule has to know about it.
ChatTranslator = ChatTranslator or {}
local CT = ChatTranslator
local gfind = CT.gfind or string.gfind
local strfind, strsub, strgsub = string.find, string.sub, string.gsub
local tinsert, tremove, tgetn = table.insert, table.remove, table.getn

local function set(s)
    local t = {}
    for w in gfind(s, "%S+") do t[w] = true end
    return t
end

-- "Slovak infinitives|Czech infinitives|base|past|-ing|flags", no accents.
-- An infinitive can carry its present stem and class: smiat:smej:e. Classes:
-- i (-im), a (-am), u (-ujem), n (-nem), e (-em); without one it is read off
-- the ending. "!x" adds an imperative. "-" = this language has no such verb.
-- "@" = myself / yourself ..., "#" = my / your ...
-- Flags: p = perfective (present means future), v = the subject often comes
-- last ("zabugoval sa mi quest"), i = "it" is the subject when none is named,
-- m = plural only, w = like v, but only for a person ("pridal sa Marek"),
-- r = nearly always with si, so "všimol si" is "he noticed".
local SA = {
    "vratit|vratit|return|returned||pw",
    "vracat vracat:vraci:a|vracet:vrac:i|return|returned|returning|",   -- 0.8.41: vraciam, vracia
    "naucit|naucit|learn|learned||p",
    "ucit|ucit|learn|learned|learning|",
    "stratit|ztratit|get lost|got lost||pv",
    "hadat|hadat|argue|argued|arguing|",
    "pohadat|pohadat|argue|argued||p",
    "spravat|-|behave|behaved|behaving|",
    "chovat:chov:a|chovat:chov:a|behave|behaved|behaving|",
    "pridat|pridat|join|joined||pw",
    "pridavat|pridavat|join|joined|joining|",
    "pripojit|pripojit|connect|connected||p",
    "ospravedlnit|omluvit|apologize|apologized||p",
    "ospravedlnovat:ospravedln:u|omlouvat|apologize|apologized||",
    "dostat:dostan:e|dostat:dostan:e|get|got||p",
    "zabit:zabij:e|zabit:zabij:e|kill @|killed @||p",
    "bit:bij:e|bit:bij:e|fight|fought|fighting|",
    "pobit:pobij:e|-|fight|fought||p",
    "zbalit|sbalit|pack up|packed up||p",
    "balit|balit|pack up|packed up|packing up|",
    "zabugovat zbugovat|zabugovat zbugovat|bug out|bugged out||pv",
    "bugovat|bugovat|bug out|bugged out|bugging out|v",
    "seknut|seknout|freeze|froze||pv",
    "zaseknut|zaseknout|get stuck|got stuck||pv",
    "pokazit|pokazit|break|broke||pv",
    "rozbit:rozbij:e|rozbit:rozbij:e|break|broke||pv",
    "odpojit|odpojit|disconnect|disconnected||pv",
    "zlomit|zlomit|break|broke||pv",
    "zmenit|zmenit|change|changed||pv",
    "otvorit|otevrit:otevr:e!otevri|open|opened||pv",
    "zatvorit zavriet:zavri:e!zavri|zavrit:zavr:e!zavri|close|closed||pv",
    "zastavit|zastavit|stop|stopped||pv",
    "spustit|spustit|start|started||pv",
    "nacitat|nacist:nact:e|load|loaded||pv",
    "vypnut|vypnout|turn off|turned off||pv",
    "zapnut|zapnout|turn on|turned on||pv",
    "bavit|bavit|have fun|had fun|having fun|",
    "pobavit zabavit|pobavit|have fun|had fun||p",
    "vzdat|vzdat|give up|gave up||p",
    "vzdavat|vzdavat|give up|gave up||",
    "otocit|otocit|turn around|turned around||pw",
    "otacat|otacet:otac:i|turn around|turned around|turning around|",
    "zamilovat|zamilovat|fall in love|fell in love||p",
    "milovat|milovat|make love|made love|making love|",
    "ozenit|ozenit vdat|get married|got married||p",
    "vziat:vezm:e|vzit:vezm:e|get married|got married||pm",
    "brat:ber:e|brat:ber:e|get married|got married|getting married|m",
    "opit:opij:e ozrat:ozer:e|opit:opij:e ozrat:ozer:e|get drunk|got drunk||p",
    "zobudit prebudit|probudit vzbudit|wake up|woke up||p",
    "budit|budit|wake up|woke up|waking up|",
    "citit|citit|feel|felt||",
    "starat|starat|take care|took care|taking care|",
    "postarat|postarat|take care|took care||p",
    "ozvat:ozv:e!ozvi|ozvat:ozv:e!ozvi|get in touch|got in touch||p",
    "vyznat|vyznat|know # way around|knew # way around||",
    "oplatit vyplatit|vyplatit|be worth it|was worth it||i",
    "chystat|chystat|get ready|got ready|getting ready|",
    "pripravit|pripravit|get ready|got ready||p",
    "pripravovat|pripravovat|get ready|got ready|getting ready|",
    "objavit|objevit|appear|appeared||pv",
    "objavovat|objevovat|appear|appeared|appearing|v",
    "ukazat:ukaz:e|ukazat:ukaz:e|show up|showed up||pv",
    "prihlasit|prihlasit|log in|logged in||pw",
    "odhlasit|odhlasit|log out|logged out||pw",
    "prihlasovat|prihlasovat|log in|logged in|logging in|",
    "odhlasovat|odhlasovat|log out|logged out|logging out|",
    "dohodnut|dohodnout domluvit shodnout|agree|agreed||p",
    "hodit|hodit|come in handy|came in handy||i",
    "tvarit|tvarit|act|acted|acting|",
    "mylit|mylit|be wrong|was wrong||",
    "zmylit pomylit|zmylit splest:splet:e|make a mistake|made a mistake||p",
    "rozlucit|rozloucit|say goodbye|said goodbye||p",
    "lucit|loucit|say goodbye|said goodbye|saying goodbye|",
    "dozvediet:dozvi:x|dozvedet:dozvi:x|find out|found out||p",
    "rozist:rozid:e:rozis|rozejit:rozejd:e:rozes|break up|broke up||p",
    "zist:zid:e:zis|sejit:sejd:e:ses|meet|met||p",
    "hnevat|zlobit hnevat|be mad|was mad||",
    "nastvat:nastv:e|nastvat:nastv:e|get mad|got mad||p",
    "nudit|nudit|be bored|was bored||",
    "tesit|tesit|look forward|looked forward|looking forward|",
    "stavit|stavit|stop by|stopped by||p",
    "predstavit|predstavit|introduce @|introduced @||p",
    "postavit|postavit|stand up|stood up||p",
    "pokusit|pokusit|try|tried||p",
    "pokusat|pokouset:pokous:i|try|tried|trying|",
    "zaujimat|zajimat|be interested|was interested||",
    "zbavit|zbavit|get rid of|got rid of||p",
    "narodit|narodit|be born|was born||pw",
    "zblaznit|zblaznit|go crazy|went crazy||p",
    "unavit|unavit|get tired|got tired||p",
    "spoliehat|spolehat|rely|relied|relying|",
    "napit:napij:e|napit:napij:e|have a drink|had a drink||p",
    "rozculit|rozcilit|get upset|got upset||p",
    "utopit|utopit|drown|drowned||pv",
    "stiahnut|stahnout|retreat|retreated||p",
    "minut|-|run out|ran out||pv",
}
local SI = {
    "pozicat zapozicat|pujcit|borrow|borrowed||p",
    "poziciavat|pujcovat|borrow|borrowed|borrowing|",
    "nechat|nechat:nech:a!nech|keep|kept||p",
    "nechavat|nechavat|keep|kept|keeping|",
    "vsimnut|vsimnout|notice|noticed||pr",
    "vsimat|vsimat|notice|noticed||r",
    "zbalit pobalit|sbalit pobalit zabalit|pack|packed||p",
    "balit|balit|pack|packed|packing|",
    "predstavit|predstavit|imagine|imagined||p",
    "predstavovat|predstavovat|imagine|imagined|imagining|",
    "vybrat:vyber:e|vybrat:vyber:e|choose|chose||p",
    "vyberat|vybirat|choose|chose|choosing|",
    "zvyknut|zvyknout|get used|got used||pr",
    "uvedomit|uvedomit|realize|realized||pr",
    "uvedomovat|uvedomovat|realize|realized||r",
    "spomenut|vzpomenout|remember|remembered||pr",
    "uzit:uzij:e|uzit:uzij:e|enjoy|enjoyed||p",
    "uzivat|uzivat|enjoy|enjoyed|enjoying|",
    "dovolit|dovolit|afford|afforded||p",
    "dat|dat|have|had||p",
}

---------------------------------------------------------------------------
-- The forms, made once at load: FORMS.sa["vratil"] = { row, kind, neg }.
-- kind as in pair.verbKind: 1..6 person, "past", "inf", "imp"
---------------------------------------------------------------------------
local END = {
    sk = { i = "im is i ime ite ia", a = "am as a ame ate aju", u = "ujem ujes uje ujeme ujete uju",
           n = "nem nes ne neme nete nu", e = "em es e eme ete u", x = "em es e eme ete edia" },
    cs = { i = "im is i ime ite i", a = "am as a ame ate aji", u = "uju ujes uje ujeme ujete uji",
           n = "nu nes ne neme nete nou", e = "u es e eme ete ou", x = "m s - me te -" },
}
local FORMS = { sa = { sk = {}, cs = {} }, si = { sk = {}, cs = {} } }
CT.sasiForms = FORMS

-- also nouns: "pokus sa nepodaril", "5 minút sa ...", "stav sa nezmenil"
local NOT_FORM = set("pokus minut stav bal bali nech")
local function addVerb(T, spec, row, cz)
    local function put(f, kind)
        if NOT_FORM[f] then return end
        if T[f] == nil then T[f] = { row, kind, false } end
        if T["ne" .. f] == nil then T["ne" .. f] = { row, kind, true } end
    end
    local imp
    local _, _, h, im = strfind(spec, "^(.-)!(.+)$")
    if h then spec, imp = h, im end
    local parts = {}
    for p in gfind(spec, "[^:]+") do tinsert(parts, p) end
    local inf, stem, cls, sh = parts[1], parts[2], parts[3], parts[4]
    if not stem then
        if strfind(inf, "ovat$") then stem, cls = strsub(inf, 1, -5), "u"
        elseif strfind(inf, "nout$") then stem, cls = strsub(inf, 1, -5), "n"
        elseif strfind(inf, "nut$") then stem, cls = strsub(inf, 1, -4), "n"
        elseif strfind(inf, "at$") then stem, cls = strsub(inf, 1, -3), "a"
        else stem, cls = strsub(inf, 1, -3), "i" end
    end
    put(inf, "inf")
    -- past (before the present, so "vypnul" etc. never lose)
    local pasts = {}
    if sh then      -- rozisiel, rozisla / rozesel, rozesla
        tinsert(pasts, { sh .. (cz and "el" or "iel"), sh .. "l" })
    elseif cls == "n" and strfind(inf, "n[o]?ut$") then
        tinsert(pasts, { stem .. "nul", stem .. "nul" })
        if not strfind(stem, "[aeiouy]$") then tinsert(pasts, { stem .. (cz and "l" or "ol"), stem .. "l" }) end
    elseif strfind(inf, "iet$") then tinsert(pasts, { strsub(inf, 1, -4) .. "el", strsub(inf, 1, -4) .. "el" })
    elseif strfind(inf, "vrit$") then tinsert(pasts, { strsub(inf, 1, -3) .. "el", strsub(inf, 1, -3) .. "el" })
    elseif inf == "splest" then tinsert(pasts, { "spletl", "spletl" })
    elseif inf == "vzit" then tinsert(pasts, { "vzal", "vzal" })
    else
        local s = strsub(inf, 1, -2) .. "l"
        tinsert(pasts, { s, s })
    end
    for i = 1, tgetn(pasts) do
        local a, b = pasts[i][1], pasts[i][2]
        put(a, "past"); put(b .. "a", "past"); put(b .. "o", "past"); put(b .. "i", "past")
        if cz then put(b .. "y", "past") end
    end
    local n = 0
    for e in gfind(END[cz and "cs" or "sk"][cls], "%S+") do
        n = n + 1
        if e ~= "-" then put(stem .. e, n) end
    end
    if cls == "x" and cz then put(stem, 3) end
    -- colloquial Czech: učej se, chovaj se; bookish -uji / -i
    if cz and cls == "u" then put(stem .. "ujou", 6); put(stem .. "uji", 1) end
    if cz and cls == "e" then
        if strfind(stem, "j$") then put(stem .. "i", 6) elseif strfind(stem, "z$") then put(stem .. "i", 1) end
    end
    if not imp then
        if cls == "a" then imp = stem .. (cz and "ej" or "aj")
        elseif cls == "u" then imp = stem .. "uj"
        elseif cls == "n" then imp = stem .. "ni"
        elseif cls == "x" then imp = nil
        else imp = stem end
    end
    if imp then
        put(imp, "imp"); put(imp .. "te", "imp"); put(imp .. "me", "let")
        if cls == "i" and strfind(stem, "[^aeiouy][^aeiouy]$") then put(imp .. "i", "imp"); put(imp .. "ite", "imp") end
    end
end

local function addList(list, kind)
    for i = 1, tgetn(list) do
        local _, _, sk, cs, base, past, ing, fl = strfind(list[i], "^(.-)|(.-)|(.-)|(.-)|(.-)|(.*)$")
        local row = { id = i, base = base, past = past, ing = ing ~= "" and ing or nil, lemma = strgsub(sk, "[ :!].*$", "") }
        for c in gfind(fl, ".") do row[c] = true end
        -- "ztratil" and "stratil" mix in chat: each language has its own list
        -- and the other one is the second choice
        if sk ~= "-" then for s in gfind(sk, "%S+") do addVerb(FORMS[kind].sk, s, row, false) end end
        if cs ~= "-" then for s in gfind(cs, "%S+") do addVerb(FORMS[kind].cs, s, row, true) end end
        -- "would come back", "to come back" from the past form
        CT.englishBase = CT.englishBase or {}
        if not CT.englishBase[past] and past ~= base and not strfind(past, "[@#]") then CT.englishBase[past] = base end
    end
end
addList(SA, "sa")
addList(SI, "si")

---------------------------------------------------------------------------
-- English of one form
---------------------------------------------------------------------------
local SUBJ = { "i", "you", nil, "we", "you", "they" }
local SELF = { "myself", "yourself", "himself", "ourselves", "yourself", "themselves", she = "herself", it = "itself" }
local POSS = { "my", "your", "his", "our", "your", "their", she = "her", it = "its" }
local BE = { "am", "are", "is", "are", "are", "are" }
local function fill(s, p)
    s = strgsub(s, "@", SELF[p] or "himself")
    return (strgsub(s, "#", POSS[p] or "his"))
end
local function third(b)
    local _, _, h, t = strfind(b, "^(%a+)(.*)$")
    if h == "have" then h = "has" elseif h == "go" then h = "goes"
    elseif strfind(h, "[^aeiou]y$") then h = strsub(h, 1, -2) .. "ies"
    elseif strfind(h, "[sxz]$") or strfind(h, "[cs]h$") then h = h .. "es"
    else h = h .. "s" end
    return h .. t
end
-- p: 1..6; simple = no -ing form
local function present(row, p, neg, simple)
    local s = SUBJ[p]
    local b = fill(row.base, p)
    local lead = s and s .. " " or ""
    if row.p then
        if neg then return lead .. "won't " .. b end
        return s and (s .. "'ll " .. b) or "will " .. b
    end
    local _, _, rest = strfind(b, "^be (.+)$")
    if not rest and row.ing and not simple then rest = fill(row.ing, p) end
    if rest then
        if p == 1 then return neg and "i'm not " .. rest or "i'm " .. rest end
        if not s then return (neg and "isn't " or "is ") .. rest end
        return neg and s .. " aren't " .. rest or s .. "'re " .. rest
    end
    if neg then return lead .. (s and "don't " or "doesn't ") .. b end
    return lead .. (s and b or third(b))
end
local function pastOf(row, p, neg)
    local b, v = fill(row.base, p), fill(row.past, p)
    local _, _, rest = strfind(b, "^be (.+)$")
    if rest then
        local were = p == 2 or p == 4 or p == 5 or p == 6
        return (were and "were" or "was") .. (neg and "n't " or " ") .. rest
    end
    return neg and "didn't " .. b or v
end

-- word lists of the step (one table: Lua 5.0 allows 32 outer locals in a function)
local W = {}
---------------------------------------------------------------------------
-- The step itself
---------------------------------------------------------------------------
local OPENS = set("tak lebo pretoze protoze ze aby abych abys ked kdyz ak ci jestli nebo alebo a ale")
local AUX = { som = 1, sem = 1, jsem = 1, si = 2, jsi = 2, sme = 4, jsme = 4, ste = 5, jste = 5 }
local DAT = { mi = 1, mne = 1, ti = 2, tebe = 2, mu = 3, jemu = 3, jej = "she", ji = "she", nam = 4, vam = 5, im = 6, jim = 6 }
local OBJW = { "me", "you", "him", "us", "you", "them", she = "her" }
local CLITIC = set("ma ta ho ju te me nas vas ich je mi ti mu jej nam vam im jim ji to")
local PLACE = { tam = "there", tu = "here", tady = "here", sem = "here", dnu = "inside", dnuka = "inside", dovnutra = "inside", dovnitr = "inside",
    von = "out", ven = "out", domov = "home", domu = "home", spat = "back", zpet = "back", zpatky = "back" }
W.HABITW = set("vzdy vzdycky casto kazdy kazdu kazde kazda obvykle zvycajne niekedy nekdy obcas nikdy vacsinou vetsinou nech at rad rada radi")
W.ALWAYS = set("vzdy vzdycky casto")
W.TIME = set("den dni dna noc noci rok roky tyzden tyden hodinu hodiny hodin minut mesiac mesic cas")
W.EATS = set("pivo piva pivko kavu kavicku caj obed veceru veceri ranajky snidani jedlo jidlo vodku vino rum cigaretu cigu cigo pizzu polievku polevku kolu shot stamprlik stamperli nieco neco")
W.BREAKS = set("pauzu pauzicku prestavku pauza prestavka break")
local OUR = { sa = set("sa se ses"), si = set("si sis") }

local function setKey(pair, t, v, kind)
    local k = "\3w:" .. v
    pair.phrases[k] = v
    t.acc, t.key = k, k
    if kind then pair.verbKind[k] = kind end
end
local function VK(pair, t) return CT._VK(pair, t) end
local function isInf(pair, t) return t and (pair.infinitive[t.key] or VK(pair, t) == "inf") and true or false end
local WHENW = set("vcera dnes dneska zajtra zitra teraz ted potom rano vecer noc vonku venku doma neskoro pozde skoro hned uz zase zas opat znova znovu "
    .. "naraz najednou nahle konecne vobec vubec cely celu cele celou trochu trosku velmi moc fakt tu tam tady niekde nekde nikde asi mozno mozna")
local function noun(pair, u, last)
    if not u then return false end
    local k = u.key
    if strfind(k, "^ctph%d+$") then return true end
    if WHENW[k] or CLITIC[k] or PLACE[k] or AUX[k] or OPENS[k] or strfind(k, "\3", 1, true) then return false end
    local L = pair.lemmas
    if L.sk.n[k] or L.cs.n[k] or W.ROLES[k] or W.THE[k] then return true end
    if VK(pair, u) or isInf(pair, u) then return false end
    if pair.enWords and pair.enWords[k] and not pair.phrases[k] then return true end
    local e = CT._tokEnglish(pair, u)
    -- the last word, not known at all: a name or a game word
    if last and e == nil and not (pair.fallback and pair.fallback[k]) and not (pair.fallbackCz and pair.fallbackCz[k]) then return true end
    if last and type(e) == "string" and strfind(e, "^%a+[^su]s$") and not strfind(" always sometimes afterwards ", " " .. e .. " ", 1, true) then return true end
    if CT._gameNoun(pair, u) then return true end
    if CT._nounOf(L.sk, k) or CT._nounOf(L.cs, k) then return true end
    return false
end
local function find(kind, pair, t)
    local F = FORMS[kind]
    local A, B = F.sk, F.cs
    if pair.czLine then A, B = B, A end
    -- as typed first: the tokenizer may have read it another way
    -- (ospravedlňujem -> "we", stýská -> stiska)
    local k = t.orig and not strfind(t.key, "\3", 1, true) and CT.lower(CT.stripAccents(t.orig)) or t.key
    if A[k] or B[k] then return A[k] or B[k], k end
    return A[t.key] or B[t.key], t.key
end
-- a hand phrase says it better: the whole clause ("vrátil som sa" = I'm
-- back), or verb and sa with one more real word ("nechce sa mi hrať")
local function handPhrase(pair, toks, a, b, i, r, kind, isPast)
    local P = pair.phrases
    for st = a, (i < r and i or r) do
        local key, extra = toks[st].key, not (st == i or st == r or AUX[toks[st].key]) and 1 or 0
        for m = st + 1, (st + 6 < b and st + 6 or b) do
            local k = toks[m].key
            key = key .. " " .. k
            if not (m == i or m == r or AUX[k]) then extra = extra + 1 end
            if m >= i and m >= r and P[key] and (extra > 0 or (st == a and m == b and not (kind == "si" and isPast) and not strfind(tostring(P[key]), "^is %a+$"))) then return true end
        end
    end
    return false
end

local function register(pair, row, f, kind, neg, simple)
    local P, K = pair.phrases, pair.verbKind
    -- "ne" stays in front: later steps look for it (until he logs in)
    local key = (neg and "ne" or "") .. "\3r:" .. row.base .. (simple and "/" or ":") .. f
    if P[key] ~= nil then return key end
    local v
    if kind == "inf" then v = fill(row.base, 3); pair.infinitive[key] = true
    elseif kind == "imp" then v = (neg and "don't " or "") .. fill(row.base, 2)
    elseif kind == "let" then v = "let's " .. (neg and "not " or "") .. fill(row.base, 4); K[key] = "imp"
    elseif kind == "past" then
        local g = strfind(f, "a$") and "she" or strfind(f, "o$") and "it" or strfind(f, "[iy]$") and 6 or 3
        v = pastOf(row, g, neg)
        for w, p in pairs(AUX) do
            local e = SUBJ[p] .. " " .. pastOf(row, p, neg)
            P[key .. " " .. w] = e
            P[w .. " " .. key] = e
        end
        CT.englishBase[v] = CT.englishBase[v] or (not neg and fill(row.base, g)) or nil
    else v = present(row, kind, neg, simple) end
    P[key] = v
    if kind ~= "let" and kind ~= "inf" then K[key] = kind elseif kind == "inf" then K[key] = "inf" end
    return key
end

-- the first word in a..b with one of these keys
local function at(toks, a, b, words)
    for m = a, b do if words[toks[m].key] then return m end end
end
W.SWS = set("s so")
W.DATW, W.TOW, W.KU, W.OW, W.SW, W.NAW, W.DO, W.VW, W.AKO = {}, set("to"), set("k ku ke"), set("o"), set("s so se \3w:with"), set("na"), set("do"), set("v ve vo"), set("ako jak jako")
for k in pairs(DAT) do W.DATW[k] = true end

W.THE = set("server mailbox addon net internet pocitac")
W.ROLE_ALL = set("vsetci vsichni")
local NUMW = set("dvaja traja styria piati dva dve tri styri ctyri")
local SOME = { nic = "nothing", nieco = "something", neco = "something", vsetko = "everything", vsechno = "everything",
    nikto = "nobody", nikdo = "nobody", niekto = "someone", nekdo = "someone", vsetci = "everyone", vsichni = "everyone" }
-- words before the noun: ten nový meč, veľký zlý boss, rare mob
W.BIG = set("velky velka velke velki maly mala male mali zly zla zle zli")
local function beforeNoun(pair, toks, e, b)
    local u, nx = toks[e], toks[e + 1]
    local k = u.key
    if CT._nounAdj(pair, k) or W.BIG[k] then
        if noun(pair, nx, e + 1 == b) then return true end
        if e + 2 <= b and not CLITIC[nx.key] and not WHENW[nx.key] and noun(pair, toks[e + 2], e + 2 == b) then return true end
    end
    if not noun(pair, u) then return not CLITIC[k] and not VK(pair, u) and CT._nounAdj(pair, k) and true or false end
    return not pair.phrases[k] and pair.enWords and pair.enWords[k] and noun(pair, nx) and true or false
end
local function subjectLast(pair, toks, i, b, new, plural)
    -- "zabugoval sa mi quest" -> "môj quest" + verb
    local d = toks[i + 1] and i + 1 <= b and DAT[toks[i + 1].key] and i + 1 or nil
    local s = (d or i) + 1
    while s < b and WHENW[toks[s].key] do s = s + 1 end   -- "sekol sa mi včera server"
    local e = s
    -- words before the noun: ten nový meč
    local pro = SOME[toks[s] and s <= b and toks[s].key or ""]
    if pro and not d then
        -- "nezmenilo sa nič" = nothing changed
        local u = tremove(toks, s)
        setKey(pair, u, pro)
        tinsert(toks, i, u)
        return nil, 1, pro == "nothing" or pro == "nobody"
    end
    -- "sekol sa celý server", "pridali sa dvaja healeri"
    local whole = strfind(" cely cela cele ", " " .. toks[s - 1].key .. " ", 1, true) and s - 1 > (d or i) and s - 1
    if whole then s = whole; setKey(pair, toks[s], "the whole"); e = s + 1
    elseif s < b and (NUMW[toks[s].key] or pair.numberWords[toks[s].key] or strfind(toks[s].key, "^%d+$")) then e = s + 1 end
    while e < b and beforeNoun(pair, toks, e, b) do e = e + 1 end
    if e > b or not noun(pair, toks[e], e == b) then
        -- "seklo sa mi to" = it froze on me
        local to = at(toks, i + 1, b, W.TOW)
        if d then setKey(pair, toks[d], "on " .. OBJW[DAT[toks[d].key]]) end
        if to then
            setKey(pair, toks[to], "it")
            tinsert(toks, i, tremove(toks, to))
            return nil, 1
        end
        return
    end
    local n = e - s + 1
    local list = {}
    for m = 1, n do tinsert(list, tremove(toks, s)) end
    if d then
        local u = tremove(toks, d)
        setKey(pair, u, POSS[DAT[u.key]])
        tinsert(list, 1, u)
        n = n + 1
    end
    if not d then
        -- the server froze, a new quest appeared
        local e1, eN = CT._tokEnglish(pair, list[1]), CT._tokEnglish(pair, list[n])
        local h = list[1].key
        if not e1 and (pair.enWords and pair.enWords[h] or strfind(" healer tank leader mage priest rogue hunter druid paladin warrior warlock ", " " .. h .. " ", 1, true)) then e1 = h end
        if type(e1) == "string" and not plural and not W.ROLE_ALL[h] and not strfind(e1, "^the ") and not strfind(e1, "^an? ") and not strfind(list[1].orig or "", "^%u")
           and not strfind(" ten ta to tento tato toto moj moja moje tvoj tvoja tvoje jeho jej jeden jedna jedno nas nasa nase svoj ", " " .. h .. " ", 1, true)
           and not strfind(" mom dad mother father gold money mana food water everyone everything someone something ", " " .. tostring(eN or "") .. " ", 1, true)
           and (n > 1 or CT._gameNoun(pair, list[1]) or W.THE[h] or W.ROLES[h] or pair.lemmas.sk.n[h] or pair.lemmas.cs.n[h]) then
            local art = "the "
            if new then art = strfind(e1, "^[aeiou]") and "an " or "a " end
            setKey(pair, list[1], art .. e1)
        end
    end
    for m = 1, n do tinsert(toks, i + m - 1, list[m]) end
    return nil, n
end

-- dative subject: "podarilo sa mi zabiť ho" = I managed to kill him;
-- "stýska sa mi po tebe" = I miss you
local PERSON = { "i", "you", "he", "we", "you", "they", she = "she" }
local MANAGE = { podarilo = "past", podari = "will", dari = "now", darilo = "past" }
local MISS = { styska = "now", styskalo = "past", cnie = "now", cnelo = "past" }
local SEEM = { zda = "now", zdalo = "past" }
-- "to sa nedá" = that's not possible; "nedá sa tam dostať" = you can't get there
local CAN = { da = "you can", neda = "you can't", dalo = "you could", nedalo = "you couldn't" }
local POSSIBLE = { da = "it's possible", neda = "it's not possible", dalo = "it was possible", nedalo = "it wasn't possible" }
local function canDo(pair, toks, i, a, b, r, k)
    local inf, other
    for m = a, b do
        if isInf(pair, toks[m]) then inf = m
        elseif m ~= i and m ~= r and toks[m].key ~= "to" then other = true end
    end
    if inf then
        -- only where the infinitive is one of ours; the rest worked already
        if not find("sa", pair, toks[inf]) and k ~= "nedalo" and k ~= "dalo" then return false end
        setKey(pair, toks[i], CAN[k], 2)
    else
        local to = at(toks, a, b, W.TOW)
        if not to or other then return false end
        setKey(pair, toks[to], "")
        setKey(pair, toks[i], to < i and strgsub(POSSIBLE[k], "^it", "that") or POSSIBLE[k], 1)
    end
    setKey(pair, toks[r], "")
    toks[i].ord = true
    return true
end
local function impersonal(pair, toks, i, a, b, r)
    local k, neg = toks[i].key, false
    if toks[i].orig and not strfind(k, "\3", 1, true) then k = CT.lower(CT.stripAccents(toks[i].orig)) end
    if CAN[k] then return canDo(pair, toks, i, a, b, r, k) end
    if strsub(k, 1, 2) == "ne" and (MANAGE[strsub(k, 3)] or MISS[strsub(k, 3)] or SEEM[strsub(k, 3)]) then k, neg = strsub(k, 3), true end
    local tense = MANAGE[k] or MISS[k] or SEEM[k]
    if not tense then return false end
    local d = at(toks, a, b, W.DATW)
    local p = d and DAT[toks[d].key]
    local who = p and PERSON[p]
    local three = p == 3 or p == "she"
    local to = at(toks, a, b, W.TOW)
    local out
    if SEEM[k] then
        local nx = toks[b + 1]
        local that = nx and nx.key == "ze" and i >= b - 2
        out = (to and "that " or "it ") .. (tense == "now" and (neg and "doesn't seem" or "seems") or (neg and "didn't seem" or "seemed"))
        if to and noun(pair, toks[a]) then return false end
        for m = a, b do
            if m ~= i and m ~= r and m ~= d and m ~= to and m < i then return false end
        end
        if not that and d then setKey(pair, toks[d], "") end
        if that and d then out = out .. " to " .. OBJW[p]; setKey(pair, toks[d], "") end
        if to and (that or i == b or b - a <= 3 and not toks[b + 1]) then out = strgsub(out, "^that", "it") end
    elseif MISS[k] then
        if not who then return false end
        out = who .. " " .. (tense == "past" and (neg and "didn't miss" or "missed") or neg and (three and "doesn't miss" or "don't miss") or (three and "misses" or "miss"))
        setKey(pair, toks[d], "")
        for m = a, b do
            if toks[m].key == "po" or toks[m].key == "za" then
                setKey(pair, toks[m], "")
                local o = toks[m + 1]
                if o and m < b then
                    if o.key == "tebe" then setKey(pair, o, "you") elseif o.key == "nom" or o.key == "nem" then setKey(pair, o, "him")
                    elseif o.key == "nej" then setKey(pair, o, "her") elseif o.key == "vas" then setKey(pair, o, "you")
                    elseif o.key == "nich" then setKey(pair, o, "them") end
                end
            end
        end
    else
        local inf
        for m = a, b do if isInf(pair, toks[m]) then inf = m; break end end
        if not inf and strfind(k, "^dari") then
            if to or not who then return false end
            -- "darí sa mi" = I'm doing well
            local be = p == 1 and "am" or three and "is" or "are"
            if tense == "past" then be = (p == 1 or three) and "was" or "were" end
            out = who .. " " .. be .. (neg and " not" or "") .. " doing well"
            if p == 1 and tense == "now" then out = neg and "i'm not doing well" or "i'm doing well" end
            setKey(pair, toks[d], "")
            local w = at(toks, a, b, set("dobre fajn"))
            if w then setKey(pair, toks[w], "") end
        else
            if not who then
                if inf then return false end
                -- "podarilo sa!" = it worked
                out = tense == "past" and (neg and "it didn't work" or "it worked") or (neg and "it won't work" or "it will work")
                if to then setKey(pair, toks[to], "") end
            else
                local v = tense == "past" and (neg and "didn't manage" or "managed") or tense == "will" and (neg and "won't manage" or "will manage")
                    or (neg and (three and "isn't" or p == 1 and "am not" or "aren't") or (three and "is" or p == 1 and "am" or "are")) .. " managing"
                out = who .. " " .. v
                if inf then
                    setKey(pair, toks[d], "")
                    -- "ho zabiť" -> "to kill him"
                    local c = inf - 1
                    if c >= a and CLITIC[toks[c].key] and c ~= d then
                        local u = tremove(toks, c)
                        tinsert(toks, inf, u)
                    end
                else
                    setKey(pair, toks[d], "")
                    if to then setKey(pair, toks[to], "") end
                    out = out .. " it"
                    if not to then
                        for m = i + 1, b do if noun(pair, toks[m]) then out = strgsub(out, " it$", "") end end
                    end
                end
            end
        end
    end
    local vt = toks[i]
    setKey(pair, vt, out, 1)
    vt.ord = true       -- has its own subject: CT.markSubject leaves it alone
    if r then setKey(pair, toks[r], "") end
    -- "podarilo sa mi ho zabiť": the verb phrase opens the clause
    return true
end

-- "pridal sa Marek", "vrátili sa dvaja healeri": a person right after it
W.ROLES = set("healer healeri tank tanci tankovia leader mage priest rogue hunter druid shaman paladin warrior warlock vsetci vsichni kamarat kamos brat bracha sestra segra kamarati kamosi kamaradi kamoska frajer frajerka manzel manzelka mama otec sef syn dcera")
local function aPerson(pair, toks, i, b)
    for m = i + 1, (i + 3 < b and i + 3 or b) do
        local k = toks[m].key
        if not OUR.sa[k] and not (DAT[k] and m < b) then
            return (strfind(k, "^ctph%d+$") or W.ROLES[k] or (NUMW[k] or pair.numberWords[k] or strfind(k, "^%d+$")) and m < b
                or pair.phrases[k] == nil and strfind(toks[m].orig or "", "^%u")) and true or false
        end
    end
    return false
end

-- questions: "prečo sa hneváš na mňa?" = why are you mad at me?, "o čom ste
-- sa bavili?" = what did you talk about?
W.WHY = { preco = "why", proc = "why", kedy = "when", kdy = "when", kde = "where", kam = "where", ako = "how", jak = "how" }
W.WHOM = { kym = "who", kom = "who", koho = "who", nekoho = nil, com = "what", cem = "what", cim = "what", co = "what", coho = "what", ceho = "what" }
W.STRAND = { ["talk"] = { s = "to", o = "about" }, ["have fun"] = { s = "to", o = "about" }, argue = { s = "with", o = "about" }, fight = { s = "with", o = "over", za = "for" },
    ["be mad"] = { na = "at" }, ["get mad"] = { na = "at" }, ["look forward"] = { na = "to" }, rely = { na = "on" }, ["get ready"] = { na = "for" }, agree = { na = "on", s = "with", o = "about" },
    ["take care"] = { o = "of" }, ["be interested"] = { o = "in" }, learn = { o = "about" }, ["fall in love"] = { do_ = "with" }, ["get used"] = { na = "to" }, ["say goodbye"] = { s = "to" },
    meet = { s = "with" }, ["have a drink"] = { s = "with" }, laugh = { na = "at" } }
-- did he argue, are you mad, will they be back
function W.inverted(use, subj, p, vk, neg)
    local b = fill(use.base, p)
    local _, _, st = strfind(b, "^be (.+)$")
    local many = subj == "you" or subj == "we" or subj == "they" or p == 6
    local x, main
    if vk == "past" then
        if st then x, main = many and "were" or "was", st else x, main = "did", b end
    elseif use.p then x, main = neg and "won't" or "will", b
    elseif st then x, main = subj == "i" and "am" or many and "are" or "is", st
    elseif use.ing then x, main = subj == "i" and "am" or many and "are" or "is", fill(use.ing, p)
    else x, main = (many or subj == "i") and "do" or "does", b end
    if neg and x ~= "won't" then x = x == "am" and "aren't" or x .. "n't" end
    return x, main
end
function W.asked(pair, toks, a)
    return strfind(pair.lineText or "", "?", 1, true) and (a == 1 or a == 2 and strfind(" a ale tak ", " " .. toks[1].key .. " ", 1, true)) and true or false
end
function W.ask(pair, toks, i, a, b, r, use, vk, neg, f)
    if not W.asked(pair, toks, a) or vk ~= "past" and type(vk) ~= "number" or i == a then return end
    local first = toks[a].orig and CT.lower(CT.stripAccents(toks[a].orig)) or toks[a].key
    local wh, strand, from = W.WHY[first], nil, a + 1
    if not wh then
        local S = W.STRAND[use.base]
        if S then strand = S[first == "so" and "s" or first == "se" and "s" or first == "do" and "do_" or first] end
        wh = strand and toks[a + 1] and W.WHOM[toks[a + 1].key]
        if not wh then return end
        from = a + 2
    elseif not (use.base == "be mad" or use.base == "be bored" or use.base == "act" or use.base == "behave") then
        -- the rest is done by CT.markClauses, unless a word here is ours
        local marked = false
        for m = a, b do if strfind(toks[m].key, "^\3w:.") and toks[m].twin == nil then marked = true end end
        if not marked then return end
    end
    local p, aux = type(vk) == "number" and vk or nil, nil
    for m = a, b do if m ~= i and AUX[toks[m].key] and (vk == "past") then aux = m; p = AUX[toks[m].key] elseif toks[m].key == "ses" then p = 2 end end
    local subj = p and SUBJ[p]
    if subj == "they" then subj = nil end
    if not subj then
        for m = from, b do
            if m ~= i and noun(pair, toks[m], m == b) and not W.LIKEPREP[toks[m - 1].key] and not strfind(toks[m - 1].key, "^\3w:.") then return end
        end
        if vk == 6 or vk == "past" and strfind(f, "l[iy]$") then subj, p = "they", 6
        elseif vk == "past" and strfind(f, "la$") then subj, p = "she", "she"
        elseif vk == "past" and strfind(f, "lo$") then return
        else subj, p = "he", 3 end
    end
    local x, main = W.inverted(use, subj, p, vk, neg)
    local t = toks[i]
    setKey(pair, toks[a], wh)
    setKey(pair, t, x .. " " .. subj .. " " .. main .. (strand and " " .. strand or ""), 1)
    t.exp = nil; t.ord = true
    if from == a + 2 then setKey(pair, toks[a + 1], "") end
    if aux then setKey(pair, toks[aux], "") end
    -- the verb right after the question word; r (sa) keeps its place for the caller
    for m = i, from + 1, -1 do toks[m] = toks[m - 1] end
    toks[from] = t
    return from
end
local function named(pair, toks, i, b)
    for m = i + 1, b do if noun(pair, toks[m], m == b) and not W.TIME[toks[m].key] then return true end end
    return false
end
local function rewrite(pair, toks, i, a, b, kind, F, f, r)
    local row, vk, neg = F[1], F[2], F[3]
    local t = toks[i]
    local simple = at(toks, a, b, W.HABITW) and true or false
    local base = row.base
    local use = row
    local function variant(id, bs, ps, ing, over)
        local v = { base = bs, past = ps, ing = ing, p = row.p, v = row.v, w = row.w, i = row.i, lemma = row.lemma }
        if over then for x, y in pairs(over) do v[x] = y or nil end end
        use = v
    end
    if neg and at(toks, a, i, set("nic nikto nikdo")) then neg = false end   -- "nič sa nezmenilo" = nothing changed
    if row.p and at(toks, a, b, W.ALWAYS) then variant("always", base, row.past, nil, { p = false }) end
    local function after(words, val)
        for m = i + 1, b do
            if words[toks[m].key] then setKey(pair, toks[m], val); return m end
            if m > i + 3 then break end
        end
        for m = i - 1, a, -1 do
            if words[toks[m].key] then setKey(pair, toks[m], val); return m end
        end
    end
    -- "s kým sa bavíš / hádaš?" = who are you talking to / arguing with?
    local withWhom = kind == "sa" and W.SWS[toks[a].key] and toks[a + 1].key == "kym" and i > a + 1
    if withWhom and not W.asked(pair, toks, a) then
        setKey(pair, toks[a], "who"); setKey(pair, toks[a + 1], "")
        local w = { orig = "to", cl = t.cl }
        setKey(pair, w, base == "have fun" and "to" or "with")
        tinsert(toks, b + 1, w)
    end
    if kind == "sa" then
        if base == "return" and row.p and type(vk) == "number" and (strfind(pair.lineText or "", "?", 1, true) or not at(toks, a, b, set("kedy kdy")) and not (toks[a - 1] and strfind(toks[a - 1].key, "^kd?[ey]d?")))
           and not (at(toks, a, b, set("kedy kdy")) and (vk == 3 or vk == 6) and named(pair, toks, i, b))
           and not (toks[a - 1] and (toks[a - 1].key == "az" or toks[a - 1].key == "kym")) and toks[a].key ~= "az" and toks[a].key ~= "kym"
           and not at(toks, a, b, set("do na k ku domov domu spat zpet zpatky tam sem v od")) then
            variant("back", "be back", "was back", nil)
        elseif base == "learn" and row.lemma == "ucit" and vk == "past" then
            -- "celý deň sa učil" = studied; "učil sa hrať" = was learning to play
            local w
            for m = i + 1, b do if isInf(pair, toks[m]) or noun(pair, toks[m]) and not W.TIME[toks[m].key] then w = true end end
            if not w then variant("study", "study", "studied", nil) end
        elseif base == "have fun" then
            if at(toks, a, b, W.OW) or withWhom or at(toks, i + 1, b, W.SW) then variant("talk", "talk", "talked", "talking")
                after(W.OW, "about")
            elseif withWhom then variant("talk", "talk", "talked", "talking")
            else
                local g = at(toks, a, b, set("dobre skvele super vyborne paradne"))
                if g then setKey(pair, toks[g], ""); variant("good", "have a good time", "had a good time", "having a good time") end
            end
        elseif base == "behave" or base == "act" then
            local m = after(W.AKO, "like")
            local nx = toks[b + 1]
            if base == "act" and nx and nx.key == "ze" then variant("pretend", "pretend", "pretended", "pretending") end
        elseif base == "join" then
            local m = after(W.KU, "") or after(W.DO, "")
            local g = m and toks[m + 1]
            if g and m < b then
                local w = strfind(g.key, "^guild") and "the guild" or strfind(g.key, "^part[yi]") and "the party" or strfind(g.key, "^raid") and "the raid"
                    or strfind(g.key, "^skupin") and "the group"
                if w then setKey(pair, g, w) end
            end
        elseif strfind(base, "^introduce") then
            local d = at(toks, a, b, W.DATW)
            if d then setKey(pair, toks[d], "to " .. OBJW[DAT[toks[d].key]]) end
        elseif base == "connect" then
            local m = at(toks, a, b, W.KU)
            if m then setKey(pair, toks[m], ""); variant("join", "join", "joined", nil) end
        elseif base == "fall in love" then after(W.DO, "with")
        elseif base == "get married" then
            if at(toks, a, b, W.SW) and not row.m then after(W.SW, ""); variant("marry", "marry", "married", nil) end
        elseif base == "get stuck" then
            -- "zasekla sa mi hra" = my game froze; "zasekol som sa" = I got stuck
            if at(toks, a, b, W.DATW) then variant("freeze", "freeze", "froze", nil) end
        elseif base == "take care" then after(W.OW, "of")
        elseif base == "be interested" then after(W.OW, "in")
        elseif base == "look forward" or base == "rely" then after(W.NAW, base == "rely" and "on" or "to")
        elseif base == "get ready" then
            local m = after(W.NAW, "for") or after(W.DO, "for")
            if row.lemma == "chystat" and (isInf(pair, toks[i + 1]) or i + 2 <= b and OUR.sa[toks[i + 1].key] and isInf(pair, toks[i + 2])) and i < b then variant("going", "be going", "was going", nil) end
        elseif base == "get in touch" then
            local d = at(toks, a, b, W.DATW)
            if d then
                local w = "to " .. OBJW[DAT[toks[d].key]]
                variant("back", "get back " .. w, "got back " .. w, nil)
                setKey(pair, toks[d], "")
            end
        elseif base == "know # way around" then after(W.VW, "")
        elseif base == "stop by" then
            local nx = toks[b + 1]
            if nx and nx.key == "ze" or at(toks, a, b, W.OW) then variant("bet", "bet", "bet", nil, { p = vk == "past" or false }) end
        elseif base == "show up" then
            local nx = toks[b + 1]
            if nx and nx.key == "ze" and strfind(f, "l?[oe]$") then variant("turn", "turn out", "turned out", nil, { i = true, v = false }) end
        elseif base == "feel" then
            local m = after(set("dobre"), "good")
        elseif base == "fight" then after(W.SW, "with")
        elseif base == "come in handy" then
            local d = at(toks, a, b, W.DATW)
            if d then
                local w = OBJW[DAT[toks[d].key]]
                variant("works", "work for " .. w, "worked for " .. w, nil)
                setKey(pair, toks[d], "")
            end
        elseif base == "be mad" or base == "get mad" then after(W.NAW, "at")
        elseif base == "say goodbye" then after(W.SW, "to")
        elseif strfind(base, "^kill") then
            local m = at(toks, a, b, set("navzajom vzajomne vzajemne"))
            if m then setKey(pair, toks[m], ""); variant("other", "kill each other", "killed each other", nil) end
        elseif base == "learn" then after(W.OW, "about")
        end
    else
        if base == "have" then
            local e, br = at(toks, a, b, W.EATS), at(toks, a, b, W.BREAKS)
            if br then variant("take", "take", "took", nil) elseif not e then return false end
            if e and (toks[e].key == "pivo" or toks[e].key == "pivko") and toks[e - 1] ~= nil and (e - 1 < a or not strfind(toks[e - 1].key, "^%d")) then setKey(pair, toks[e], "a beer") end
            if br then setKey(pair, toks[br], "a break") end
        elseif base == "keep" then
            for m = a, b do if m ~= i and isInf(pair, toks[m]) then return false end end
        elseif base == "pack" then after(set("veci vecicky"), "my stuff")
            for m = a, b do
                if toks[m].key == "\3w:my stuff" and not at(toks, a, b, set("som sem jsem")) and vk ~= 1 then
                    local p = vk == "past" and (strfind(f, "i$") and 6 or strfind(f, "a$") and "she" or 3) or type(vk) == "number" and vk or 2
                    for x = a, b do if AUX[toks[x].key] then p = AUX[toks[x].key] end end
                    setKey(pair, toks[m], POSS[p] .. " stuff")
                end
            end
        elseif base == "get used" then after(W.NAW, "to")
        elseif base == "remember" then after(W.NAW, "")
        end
    end
    local asked = kind == "sa" and W.ask(pair, toks, i, a, b, r, use, vk, neg, f)
    if asked then return true, nil, asked end
    if use.i and vk == "inf" then
        for m = a, i - 1 do
            if toks[m].key == "bude" then setKey(pair, toks[m], "it will", 1) elseif toks[m].key == "nebude" then setKey(pair, toks[m], "it won't", 1) end
        end
    end
    -- "it" as the subject: "vyplatí se to" = it's worth it
    if use.i and (vk == 3 or vk == "past" and strfind(f, "o$")) then
        local to = at(toks, a, b, W.TOW)
        local named = i > a and not (to == i - 1) and noun(pair, toks[i - 1])
        if not named then
            local v = vk == 3 and present(use, 3, neg, true) or pastOf(use, 3, neg)
            local lead = to and to < i and "that" or "it"
            local _, _, be, rest = strfind(v, "^([iw][sa]s?n?'?t?) (.+)$")
            if strfind(pair.lineText or "", "?", 1, true) and a == 1 and not use.p and (i == a or i == a + 1 or to == a) then
                if be then v = be .. " " .. lead .. " " .. rest
                else v = (vk == 3 and "does" or "did") .. (neg and "n't " or " ") .. lead .. " " .. use.base end
            else v = strgsub(lead .. " " .. v, "^(%a+) is ", "%1's ") end
            if to then setKey(pair, toks[to], "") end
            setKey(pair, t, v, 1)
            t.ord = true
            return true
        end
    end
    -- Czech "o něj" = of him (Slovak "nej" = her)
    for m = i + 1, b do
        if toks[m].key == "nej" and strfind(toks[m].orig or "", "\196\155") then setKey(pair, toks[m], "him") end
    end
    -- "nudíš se?" = are you bored?
    local _, _, st = strfind(use.base, "^be (.+)$")
    if st and i == a and a == 1 and type(vk) == "number" and SUBJ[vk] and strfind(pair.lineText or "", "?", 1, true) and not use.p then
        setKey(pair, t, BE[vk] .. (neg and vk ~= 1 and "n't " or " ") .. SUBJ[vk] .. " " .. st, vk)
        return true, use
    end
    t.acc = register(pair, use, f, vk, neg, simple)
    t.key = t.acc
    t.exp = nil
    return true, use
end

-- "to sa mi páči" = I like it: who likes it is the dative, what is liked is
-- the subject. The whole clause is built here, in English order.
W.LIKEV = set("paci pacia pacis pacim pacime pacite pacil pacila pacilo pacili pacit libi libis libim libime libite libil libila libilo libili libily libit")
W.LIKEQ = { co = "what", kto = "who", kdo = "who", ako = "how", jak = "how", preco = "why", proc = "why" }
W.LIKEW = set("ktory ktora ktore ktoru kteri ktery ktera kterej aky aka ake jaky jaka jake")
W.LIKEPRE = { naozaj = "really", opravdu = "really", fakt = "really", vazne = "really", celkom = "quite", docela = "quite", vzdy = "always", vzdycky = "always", stale = "still", porad = "still", stejne = "still" }
W.LIKEEND = { velmi = "a lot", moc = "a lot", hodne = "a lot", strasne = "a lot", vobec = "at all", vubec = "at all", tiez = "too", taky = "too", take = "too", najviac = "the most", nejvic = "the most", viac = "more", vic = "more" }
W.LIKEOBJ = { on = "him", ona = "her", oni = "them", ony = "them", ja = "me", ty = "you", my = "us", vy = "you", to = "it", toto = "this", tohle = "this", tamto = "that", nic = "anything" }
W.LIKEONE = { ten = "that one", ta = "that one", tamten = "that one", tento = "this one", tato = "this one", tenhle = "this one", tahle = "this one", tieto = "these", tyto = "these", tie = "those", tamtie = "those" }
W.LIKEDET = set("ten ta to tie ty tento tato toto tieto tyto tenhle tahle tohle tamten tamta tamto tamtie moj moja moje muj tvoj tvoja tvoje tvuj tve tva me nas nasa nase vas vasa vase jeho jej jeji jejich ich svoj jeden jedna jedno nejaky nejaka nejake kazdy kazda kazde vsetky vsetci vsechny vsichni vela hodne malo")
W.LIKEPREP = set("na v vo ve o od z zo ze do u pri pre pro s so nad pod za po")
function W.likes(pair, toks, i, a, b, r)
    local k = toks[i].orig and not strfind(toks[i].key, "\3", 1, true) and CT.lower(CT.stripAccents(toks[i].orig)) or toks[i].key
    local neg = false
    if strsub(k, 1, 2) == "ne" and W.LIKEV[strsub(k, 3)] then k, neg = strsub(k, 3), true end
    if not W.LIKEV[k] or r < a then return end
    local before = toks[a - 1] and toks[a - 1].key or ""
    if before == "aby" or before == "abys" or before == "keby" or before == "kdyby" then return end
    for m = a, b do      -- Czech "jí" = to her
        if toks[m].key == "ju" and strfind(toks[m].orig or "", "\195\173$") then toks[m].key = "ji"; toks[m].acc = nil end
    end
    -- who likes it: the dative next to sa, or "Marekovi", "healerovi"
    local d, who
    for _, near in ipairs({ r + 1, r - 1 }) do
        if not d and near >= a and near <= b and DAT[toks[near].key] then d = near end
    end
    d = d or at(toks, a, b, W.DATW)
    local p = d and DAT[toks[d].key]
    if d then who = PERSON[p]
    else
        for m = a, b do
            local all = toks[m].key == "nikomu" and "nobody" or (toks[m].key == "vsetkym" or toks[m].key == "vsem") and "everyone"
            if all then d, who = m, all; if all == "nobody" then neg = false end
            elseif strfind(toks[m].key, "ovi$") then
                local e = CT._tokEnglish(pair, toks[m])
                if type(e) == "string" then d, who = m, (strfind(e, "^the ") and "" or "the ") .. e end
            end
        end
        if not d then return end
        p = 3
    end
    -- a question word opens the clause
    local q
    for m = i, a, -1 do
        if W.LIKEQ[toks[m].key] or W.LIKEW[toks[m].key] then q = m end
    end
    local s, e = q or a, b
    local asks = strfind(pair.lineText or "", "?", 1, true) and s == a and (a == 1 or toks[a - 1].key == "a" or toks[a - 1].key == "ale" or toks[a - 1].key == "tak" and a == 2)
    -- "páči sa mi, ako hráš": the liked thing is a clause of its own
    for m = i + 1, b do
        if m > r and m > d and (W.LIKEQ[toks[m].key] or strfind(" kde kam ", " " .. toks[m].key .. " ", 1, true)) then e = m - 1; break end
    end
    if i > e or d < s or r < s then return end
    local tail = toks[e + 1] and (e < b or toks[e + 1].key == "ze" or toks[e + 1].key == "ked" or toks[e + 1].key == "kdyz")
    local will, by, might
    local wh, pre, post, mid, last = nil, {}, {}, "", ""
    local inf = false
    for m = s, e do
        local t = toks[m]
        local x = t.key
        local nx = toks[m + 1] and m < e and toks[m + 1]
        if m == i or m == r or m == d then
        elseif m == q and W.LIKEQ[x] then wh = W.LIKEQ[x]
        elseif strfind(x, "^n?e?bude$") or strfind(x, "^n?e?budu$") or strfind(x, "^n?e?budou$") then will = true; if strsub(x, 1, 2) == "ne" then neg = true end
        elseif x == "by" then by = true
        elseif strfind(x, "^moh[ol]") or strfind(x, "^mohl[aoi]?$") then might = true
        elseif x == "som" or x == "si" or x == "sme" or x == "ste" then -- páčil si sa mi: you
            W.likeWho = AUX[x]
        elseif x == "uz" then if neg then last = last .. " anymore" else last = last .. " now" end
        elseif x == "este" or x == "jeste" then mid = mid .. " still"
        elseif W.LIKEPRE[x] then mid = mid .. " " .. W.LIKEPRE[x]
        elseif W.LIKEEND[x] and not (nx and nx ~= toks[i] and noun(pair, nx)) then
            last = last .. " " .. (neg and W.LIKEEND[x] == "a lot" and "much" or neg and x ~= "vobec" and x ~= "vubec" and W.LIKEEND[x] == "too" and "either" or W.LIKEEND[x])
        else
            if isInf(pair, t) then inf = true
            elseif VK(pair, t) and not noun(pair, t) and not W.LIKEOBJ[x] and not W.LIKEDET[x] and not CT._nounAdj(pair, x) then W.likeWho = nil; return end
            -- "čo sa ti na tom páči" = what do you like about it
            if wh == "what" and x == "na" and nx then
                setKey(pair, t, "about")
                if nx.key == "tom" or nx.key == "nom" or nx.key == "nem" then setKey(pair, nx, "it") end
            end
            tinsert(m < i and pre or post, t)
        end
    end
    local sub = W.likeWho
    W.likeWho = nil
    -- "v tej hre sa mi páči grafika": what is liked comes first
    local list = {}
    if pre[1] and W.LIKEPREP[pre[1].key] and post[1] then pre, post = post, pre end
    for m = 1, tgetn(pre) do tinsert(list, pre[m]) end
    for m = 1, tgetn(post) do tinsert(list, post[m]) end
    -- what is liked, when it is not named
    local head, hasN = list[1], false
    for m = 1, tgetn(list) do
        local x = list[m].key
        if W.LIKEPREP[x] then break end
        if noun(pair, list[m], true) or strfind(x, "^ctph") then hasN = true end
    end
    local obj
    if q and not W.LIKEQ[toks[q].key] then
        -- "ktorý raid sa ti páči" = which raid do you like
        if not hasN then return end
        wh = strfind(toks[q].key, "^kt") and "which" or "what kind of"
        local names = {}
        for m = 2, tgetn(list) do tinsert(names, list[m]) end
        q = names; list = {}
    elseif wh == "what" or wh == "who" then q = nil
    elseif inf then q = nil
    else
        q = nil
        local h = head and head.key
        if h and W.LIKEOBJ[h] and not (hasN and list[2] and h ~= "ona" and h ~= "on" and not W.LIKEPREP[list[2].key]) then
            obj = W.LIKEOBJ[h]
            if h == "nic" and not neg then return end
            local rest = {}
            for m = 2, tgetn(list) do tinsert(rest, list[m]) end
            list = rest
        elseif h and W.LIKEONE[h] and not hasN then
            obj = W.LIKEONE[h]
            local rest = {}
            for m = 2, tgetn(list) do tinsert(rest, list[m]) end
            list = rest
        elseif hasN then
            if h == "to" then setKey(pair, head, "that") end
            if not W.LIKEDET[h] and not strfind(h, "\3", 1, true) and not strfind(head.orig or "", "^%u") then
                -- "páčil sa ti raid" = the raid; more than one: raids
                local e1 = CT._tokEnglish(pair, head) or pair.enWords and pair.enWords[h] and h
                local eN = CT._tokEnglish(pair, list[tgetn(list)])
                local many = k == "pacia" or strfind(k, "l[iy]$") or type(eN) == "string" and strfind(eN, "[^s]s$")
                if type(e1) == "string" and not many and not strfind(e1, "^the ") and not strfind(e1, "^an? ") then setKey(pair, head, "the " .. e1) end
            end
        elseif not (tail and tgetn(list) == 0) then
            obj = (sub == 1 or strfind(k, "im$")) and "me" or (sub == 4 or strfind(k, "ime$")) and "us" or (sub or strfind(k, "i[st]e?$") and k ~= "pacit" and k ~= "libit") and "you"
                or (k == "pacia" or k == "pacili" or k == "libili" or k == "libily") and "them" or "it"
        end
    end
    local three = p == 3 or p == "she"
    local past = strfind(k, "l[aoiy]?$") and not by
    local aux
    if by then aux = might and (neg and "might not" or "might") or neg and "wouldn't" or "would"
    elseif will then aux = neg and "won't" or "will"
    elseif past then aux = (neg or asks) and (neg and "didn't" or "did")
    elseif neg or asks then aux = (three and "does" or "do") .. (neg and "n't" or "") end
    local verb = (past and not aux) and "liked" or (three and not aux) and "likes" or "like"
    local text
    if asks then text = aux .. " " .. who .. mid .. " " .. verb
    elseif neg and strfind(mid, "really") then text = who .. " " .. aux .. mid .. " " .. verb
    else text = who .. (aux and " " .. aux or "") .. mid .. " " .. verb end
    if wh and not q then text = wh .. " " .. text end
    if obj then text = text .. " " .. obj end
    -- put the clause together
    local vt = toks[i]
    local out = {}
    for m = a, s - 1 do tinsert(out, toks[m]) end
    if q then
        local w = { orig = wh, cl = vt.cl }
        setKey(pair, w, wh); w.ord = true
        tinsert(out, w)
        for m = 1, tgetn(q) do q[m].ord = true; tinsert(out, q[m]) end
    end
    setKey(pair, vt, text, 1)
    vt.exp = nil; vt.ord = true
    tinsert(out, vt)
    for m = 1, tgetn(list) do list[m].ord = true; tinsert(out, list[m]) end
    if last ~= "" then
        local w = { orig = "x", cl = vt.cl }
        setKey(pair, w, strsub(last, 2)); w.ord = true
        tinsert(out, w)
    end
    local n = tgetn(out)
    for m = e + 1, b do tinsert(out, toks[m]) end
    local was = b - a + 1
    CT.relay(toks, a, b, out)
    return a + tgetn(out) - 1
end

-- a verb with an object of its own when sa is not there
function CT.saForm(k)
    local F = FORMS.sa.sk[k] or FORMS.sa.cs[k] or FORMS.si.sk[k] or FORMS.si.cs[k]
    return F and F[2] or nil
end
-- without sa: "rozbil mi meč" = broke my sword, "vrátil mi goldy" = returned
-- the gold to me
W.MINE = set("break kill steal take repair fix ruin close open change stop turn lose spoil destroy delete")
W.OWNER = { mi = "my", ti = "your", mu = "his", nam = "our", vam = "your", im = "their", jim = "their" }
function W.owner(pair, toks, i)
    local t, x = toks[i], toks[i + 1] and AUX[toks[i + 1].key] and i + 1 or i     -- rozbil si mi meč
    local d, o, nx = toks[x + 1], toks[x + 2], toks[x + 3]
    local my = d and W.OWNER[d.key]
    if not (my and o) or strfind(t.key, "\3", 1, true) then return end
    local vk = VK(pair, t)
    if vk ~= "past" and vk ~= 3 and vk ~= 6 and vk ~= "imp" then return end
    local e = CT._tokEnglish(pair, t)
    if type(e) ~= "string" or W.LIKEDET[o.key] or not (noun(pair, o, not nx) or CT.getEN(pair).noun[tostring(CT._tokEnglish(pair, o))]) or nx and (noun(pair, nx) and not WHENW[nx.key]) then return end
    if pair.phrases[t.key .. " " .. d.key] or pair.phrases[d.key .. " " .. o.key] or pair.phrases[t.key .. " " .. d.key .. " " .. o.key] then return end
    e = strgsub(strgsub(strgsub(e, "^didn't ", ""), "^will ", ""), "^is ", "")
    local base = CT.englishBase[e] or e
    local _, _, w = strfind(base, "^(%a+)")
    local back = W.BACK[w or ""] and "to " or vk == "imp" and (w == "open" or w == "close") and "for "
    if not back and W.MINE[CT.englishBase[w or ""] or w or ""] then
        setKey(pair, d, my); d.own = true
    elseif back then
        local en = CT._tokEnglish(pair, o) or pair.enWords and pair.enWords[o.key] and o.key
        if type(en) == "string" and not strfind(en, "^the ") and not strfind(en, "^an? ") then setKey(pair, o, "the " .. en) end
        setKey(pair, d, back .. OBJW[DAT[d.key]])
        toks[x + 1], toks[x + 2] = o, d
    end
end
W.GIVE = { vrat = "return", vratte = "return", nestrat = "don't lose", nestratte = "don't lose" }
W.BACK = set("return returned returns")
local PUPIL = { ma = "me", me = "me", ta = "you", te = "you", ho = "him", ju = "her", ji = "her", nas = "us", vas = "you", ich = "them", je = "them" }
function CT.markSaSi(pair, toks)
    if not pair.lemmas then return end
    local a = 1
    while a <= tgetn(toks) do
        while toks[a] and OPENS[toks[a].key] do a = a + 1 end
        local b = a
        while toks[b + 1] and not OPENS[toks[b + 1].key] do b = b + 1 end
        if not toks[a] then break end
        for _, kind in ipairs({ "sa", "si" }) do
            -- the sa / si of this clause; "si" next to a past form is "you"
            -- unless there is another helper word, or the line is Czech and
            -- does not write jsi
            local r, aux, count = nil, nil, 0
            for m = a, b do
                local k = toks[m].key
                if (k == "se" or k == "sa") and m < b and strfind(" mnou svym svou svoji svymi vsemi ", " " .. toks[m + 1].key .. " ", 1, true) then
                    setKey(pair, toks[m], "with")   -- Czech "se mnou" = with me
                elseif k == "si" and kind == "si" and toks[m - 1] and (toks[m - 1].key == "by" or not pair.czLine and (toks[m - 1].key == "aby" or toks[m - 1].key == "keby")) then
                    aux = m   -- "požičal by si mi" = would you lend me
                elseif OUR[kind][k] then
                    r = r or m; count = count + 1
                end
                if AUX[k] and k ~= "si" then aux = m end
            end
            if r and kind == "sa" then
                -- typed "si sa": Slovak, so si = you (the line may look Czech)
                local n = r > a and toks[r - 1].key == "si" and r - 1 or r < b and toks[r + 1].key == "si" and r + 1
                if n and CT.lower(toks[r].orig or "") == "sa" then toks[n].orig = "jsi" end
                for m = a, b do
                    local e = W.likes(pair, toks, m, a, b, r)
                    if e then b, r = e, nil; break end
                end
            end
            if r then
                local first, keep = nil, false
                local i = a
                while i <= b do
                    local F, typed = find(kind, pair, toks[i])
                    if F and type(F[2]) == "number" and F[2] ~= 6 and strfind(toks[i].orig or "", "[ij]\195\173$") and pair.czLine then F = { F[1], 6, F[3] } end
                    local ok = F and i ~= r
                    local vk = F and F[2]
                    if ok and F[1].m and not (vk == 4 or vk == 5 or vk == 6 or vk == "past" and strfind(toks[i].key, "[iy]$")) then ok = false end
                    -- "ako sa dostanem do ...": the templates know it
                    if ok and F[1].base == "get" and type(vk) == "number" and toks[a] and (toks[a].key == "ako" or toks[a].key == "jak") and r == a + 1 and i == r + 1 then ok = false end
                    if ok and kind == "si" and vk == "past" and not aux and count < 2 and toks[r].key ~= "sis" then
                        -- "zobral si" = you took; "všimol si (to)" he noticed
                        if not pair.czLine and not F[1].r and (r == i + 1 or r == i - 1) and F[1].base ~= "have" then ok = false
                        elseif not pair.czLine and strfind(pair.lineText or "", "?", 1, true) then ok = false end
                    end
                    -- a verb before it that needs "sa" itself (bojím sa, snažím
                    -- sa): the infinitive shares it only when it has no object
                    if ok and vk == "inf" then
                        local other = false
                        -- "nechal som sa zabiť" = let myself be killed: not ours
                        for m = a, i - 1 do if strfind(toks[m].key, "^n?e?necha") then ok = false end end
                        for m = a, i - 1 do
                            if strfind(toks[m].key, "^n?e?boj") or strfind(toks[m].key, "^n?e?bal") or strfind(toks[m].key, "^n?e?snaz") or strfind(toks[m].key, "^n?e?rozhod") or m == first then other = true; if m ~= first then keep = true end end
                        end
                        if other and F[1].base ~= "learn" then
                            for m = a, i - 1 do if m ~= r and CLITIC[toks[m].key] then ok = false end end
                            if i < b and (noun(pair, toks[i + 1]) or CLITIC[toks[i + 1].key]) then ok = false end
                        elseif first and not other then ok = false end
                    elseif ok and first then ok = false end
                    if ok and handPhrase(pair, toks, a, b, i, r, kind, vk == "past") then ok = false end
                    if ok then
                        local n0 = tgetn(toks)
                        local done, use, asked = rewrite(pair, toks, i, a, b, kind, F, typed, r)
                        if asked then
                            i = asked; vk = "asked"
                            for m = a, b do if OUR[kind][toks[m].key] then r = m end end
                        end
                        if done then
                            first = first or i
                            if use and (use.v or use.w and aPerson(pair, toks, i, b)) and (vk == 3 or vk == 6 or vk == "past" and not aux) then
                                -- look past sa: it is taken out below
                                if toks[r] and OUR[kind][toks[r].key] and r == i + 1 then
                                    tremove(toks, r); b = b - 1; r = 0
                                end
                                if i > a then
                                    -- "pes sa mi stratil" = my dog got lost
                                    local d = toks[i - 1] and i - 1 > a and DAT[toks[i - 1].key] and i - 1 or toks[i + 1] and i < b and DAT[toks[i + 1].key] and i + 1
                                    if not d and r > 0 and r == i - 2 and DAT[toks[i - 1].key] then d = i - 1 end
                                    if d and noun(pair, toks[a]) and (i - a) <= 3 then
                                        local w = tremove(toks, d)
                                        setKey(pair, w, POSS[DAT[w.key]])
                                        tinsert(toks, a, w)
                                        if d < i then if r > 0 then r = r + 1 end else i = i + 1; if r > 0 then r = r + 1 end end
                                    end
                                end
                                if i == a or r == a and i == a + 1 then
                                    local d, n, no = subjectLast(pair, toks, i, b, use.base == "appear", vk == 6 or vk == "past" and strfind(typed, "l[iy]$"))
                                    if n then
                                        i = i + n; first = i; toks[i].ord = true
                                        -- "zmenil sa plán?" = did the plan change?
                                        if not no and W.asked(pair, toks, a) and i == a + n and not strfind(toks[i].key, "/", 1, true) then
                                            local pl = vk == 6 or vk == "past" and strfind(typed, "l[iy]$")
                                            local x, main = W.inverted(use, nil, pl and 6 or 3, vk, F[3])
                                            local w = { orig = x, cl = toks[i].cl, ord = true }
                                            setKey(pair, w, x)
                                            setKey(pair, toks[i], main, 1)
                                            tinsert(toks, a, w)
                                            i = i + 1; b = b + 1; first = i
                                            for m = a, i do toks[m].ord = true end
                                        elseif no then
                                            toks[i].acc = register(pair, use, typed, vk, false, true)
                                            toks[i].key = toks[i].acc
                                        end
                                    end
                                end
                            end
                        end
                    end
                    if kind == "sa" and i <= b and r and r > 0 and impersonal(pair, toks, i, a, b, r) then
                        first = first or i; r = -1
                    end
                    i = i + 1
                end
                if first then
                    if r > 0 and not keep then
                        local rk = toks[r].key
                        if rk == "ses" or rk == "sis" then toks[r].key = "si"; toks[r].acc = nil; toks[r].exp = nil; toks[r].orig = "jsi"
                        else tremove(toks, r); b = b - 1 end
                    end
                    -- "ako si sa to naučil" -> "ako naučil si to"
                    for m = a, b do
                        if toks[m] and strfind(toks[m].key, "\3r:.*l[aoiy]?$") then
                            for x = a, m - 2 do
                                if toks[x].key == "si" or toks[x].key == "ste" then
                                    local clit = true
                                    for y = x + 1, m - 1 do if not CLITIC[toks[y].key] and toks[y].key ~= "to" then clit = false end end
                                    if clit then tinsert(toks, x, tremove(toks, m)) end
                                    break
                                end
                            end
                            break
                        end
                    end
                    -- "tam dostať" -> "get there", "dostal som sa dnu"
                    for m = a, b do
                        local u = toks[m]
                        if u and PLACE[u.key] and strfind(u.key, "^d") then setKey(pair, u, PLACE[u.key]) end
                        if m < b and PLACE[u.key] and isInf(pair, toks[m + 1]) and strfind(toks[m + 1].key, "\3r:", 1, true) then
                            toks[m], toks[m + 1] = toks[m + 1], u
                        end
                    end
                    for m = a, b - 1 do
                        if (toks[m].key == "neviem" or toks[m].key == "nevim") and isInf(pair, toks[m + 1]) then setKey(pair, toks[m], "i don't know how", 1) end
                    end
                end
            end
        end
        a = b + 1
    end
    -- Czech "nech si to" = keep it (not "let him ...": no other verb)
    for i = 1, tgetn(toks) - 1 do
        if toks[i].key == "nech" and toks[i + 1].key == "si" then
            local verb = false
            for m = i + 2, tgetn(toks) do if VK(pair, toks[m]) or isInf(pair, toks[m]) then verb = true end end
            if not verb and toks[i + 2] then setKey(pair, toks[i], "keep", "imp"); setKey(pair, toks[i + 1], "") end
        end
    end
    for i = 1, tgetn(toks) - 2 do W.owner(pair, toks, i) end
    for i = 1, tgetn(toks) do
        local k = toks[i] and toks[i].key
        if W.GIVE[k or ""] and tgetn(toks) > 1 and not isInf(pair, toks[i + 1]) then
            setKey(pair, toks[i], W.GIVE[k], "imp")     -- "vráť mi to" = return it to me
        elseif k == "sis" or k == "ses" then            -- Czech "rozbil sis meč" = you broke
            toks[i].key, toks[i].orig, toks[i].acc, toks[i].exp = "si", "jsi", nil, nil
            if k == "ses" then tinsert(toks, i + 1, { key = "sa", orig = "se", cl = toks[i].cl }) end
        end
        -- "smial si sa mi" = you laughed at me
        if k and (strfind(k, "^smia[lt]") or strfind(k, "^smal[aio]?$") or strfind(k, "^vysm[ia][al]")) then
            for m = i + 1, (i + 3 < tgetn(toks) and i + 3 or tgetn(toks)) do
                local x = toks[m].key
                if DAT[x] and not AUX[x] then setKey(pair, toks[m], "at " .. OBJW[DAT[x]]); break end
                if not (AUX[x] or OUR.sa[x]) then break end
            end
        end
        if (k == "si" or k == "ses") and toks[i + 1] and OUR.sa[toks[i + 1].key] and W.asked(pair, toks, 1) then
            -- "kde si sa schoval?" = where did you hide: the word order step
            -- does the rest when sa is not in the way
            for m = i + 2, (i + 4 < tgetn(toks) and i + 4 or tgetn(toks)) do
                local x = toks[m].key
                if VK(pair, toks[m]) == "past" then
                    local P = pair.phrases
                    if x == "mel" or x == "mela" then x = "mal" .. strsub(x, 4); toks[m].key = x; toks[m].acc = nil end
                    if toks[1].key == "jak" and P["ako si sa " .. x] then toks[1].key = "ako" end
                    if not (P["sa " .. x] or P[x .. " sa"] or P["si sa " .. x] or P["se " .. x] or P[x .. " se"] or strfind(x, "\3", 1, true))
                       and not strfind(x, "^n?e?ba[l]") and not (P[toks[1].key .. " si sa " .. x]) then
                        local _, _, st = strfind(tostring(CT._tokEnglish(pair, toks[m])), "^was (%a+)$")
                        if st then
                            -- "prečo si sa divil?" = why were you surprised
                            setKey(pair, toks[m], "were you " .. st, 2); toks[m].ord = true
                            tremove(toks, i)
                            tremove(toks, i)
                        else tremove(toks, i + 1) end
                    end
                    break
                end
            end
        elseif k == "nech" then
            -- "nech si to kúpi" = let him buy it
            for m = i + 1, (i + 2 < tgetn(toks) and i + 2 or tgetn(toks)) do
                if toks[m].key == "si" and toks[m + 1] then
                    local ok
                    for v = m + 1, tgetn(toks) do local vk = VK(pair, toks[v]); if vk == 3 or vk == 6 then ok = true end end
                    if ok then tremove(toks, m) end
                    break
                end
            end
        end
    end
    -- "naučil ma hrať" = he taught me to play: the pupil stays before "to play"
    for i = 1, tgetn(toks) - 2 do
        local F = FORMS.sa.sk[toks[i].key] or FORMS.sa.cs[toks[i].key]
        if F and F[1].base == "learn" then
            local p = AUX[toks[i + 1].key] and i + 2 or i + 1     -- naučili sme ho hrať
            local w = PUPIL[toks[p].key]
            if w and isInf(pair, toks[p + 1]) then setKey(pair, toks[p], w) end
        end
    end
end

-- "woke up me" -> "woke me up", "gave up it" -> "gave it up"
local PART = {}
for w in gfind("find found", "%S+") do PART[w] = "out" end
for w in gfind("wake woke wakes waking give gave gives giving pick picked", "%S+") do PART[w] = "up" end
for w in gfind("turn turned turns turning", "%S+") do PART[w] = "on off" end
function CT.fixParticle(s)
    for v in gfind(s, "%a+") do
        local ps = PART[string.lower(v)]
        if ps then
            s = strgsub(s, "(" .. v .. ") (%a+) (%a+)", function(w, p, o)
                if strfind(" " .. ps .. " ", " " .. p .. " ", 1, true) and (o == "me" or o == "him" or o == "her" or o == "it" or o == "us" or o == "them") then
                    return w .. " " .. o .. " " .. p
                end
                return w .. " " .. p .. " " .. o
            end)
        end
    end
    s = strgsub(s, "(like[sd]?) it, that (%a)", "%1 that %2")
    s = strgsub(s, " in the touch", " in touch")
    s = strgsub(s, "([Gg][eo]t) a drunk", "%1 drunk")
    s = strgsub(s, "([Ss]a[iy]d?) a goodbye", "%1 goodbye")
    return s
end
