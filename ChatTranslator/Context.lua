-- ChatTranslator: Context.lua
-- 0.8.39: the lines before this one. "Kúpil som nový meč" / "Chceš ho?" =
-- "Do you want it?", not "him"; "Where is Dresik?" / "Príde neskôr" = "He
-- will come later". Only Slovak / Czech to English.
--
-- A conversation is a table made by CT.ctxNew(), one for each whisper partner,
-- party, raid, guild and channel (Main.lua). It remembers who and what the last
-- few lines talked about: a person or a thing, and the grammatical gender.
-- CT.Translate(pair, msg, { talk = .., author = .., now = .. }) reads it,
-- CT.ctxNote(talk, msg, author, now, names) adds the line to it.
-- A line with nothing to go by is translated as before.

local CT = ChatTranslator
local gfind = CT.gfind
local strfind, strsub, strlen, strgsub, strlower = string.find, string.sub, string.len, string.gsub, string.lower
local tinsert, tremove, tgetn = table.insert, table.remove, CT.getn

local MAX_LINES = 6      -- lines remembered
local MAX_AGE = 180      -- seconds; a line older than this is another topic
local MAX_AGE_WHISPER = 600

local function set(s)
    local t = {}
    for w in gfind(s, "%S+") do t[w] = true end
    return t
end

-- English words for people (all other nouns are things, unless the word
-- lists mark them as living)
local PERSON = set("tank healer mage warrior paladin priest priestess druid shaman warlock rogue hunter boss player friend mate "
    .. "brother sister father mother mom mum dad son daughter wife husband woman man girl boy girlfriend boyfriend guy dude kid child "
    .. "leader master officer guildmaster gm noob newbie alt twink trainer vendor guard cheater gamer enemy colleague neighbour neighbor "
    .. "cousin uncle aunt grandma grandmother grandpa grandfather teacher doctor nurse king queen lady princess prince hero buddy "
    .. "guest member stranger idiot fool wizard witch thief dog cat pet character person human orc elf troll dwarf gnome undead tauren "
    .. "seller buyer enchanter blacksmith alchemist tailor engineer dps baby somebody someone tanks")
local SHE = set("sister mother mom mum daughter wife woman girl girlfriend grandma grandmother aunt queen lady princess priestess witch")
-- nouns that are never what "it" / "he" means in the next line
local NO_REF = set("time day days hour minute second week month year evening morning night noon today tomorrow yesterday moment while way thing "
    .. "problem gold silver copper money mana health hp xp k piece bit lot side place home hello hi luck fun course fact case reason sorry "
    .. "thanks thank please everything nothing something anything truth right left front back top end start beginning rest part number "
    .. "work sleep help need love hope truth fear pain head hand leg stomach weather rain snow love god hell life name kind sort "
    .. "level lvl english slovak czech german heal chat whisper afk hour half quarter weekend monday tuesday wednesday thursday friday "
    .. "saturday sunday peace shit ass fuck damn wow lol ok okay yes no nobody")

-- verbs whose subject is somebody / something, by their English base form
local PERSON_V = set("come arrive return go sleep know want play say write tell think speak talk ask wait help learn understand heal tank "
    .. "farm invite leave buy sell see hear eat drink log live love like remember forget try read call answer hope join quit promise "
    .. "study cook watch travel run study kill craft lead agree refuse whisper look search search need must should would believe have to "
    .. "wake get up rest lie cheat hate enjoy ride fly finish hunt grind win send kick ban respond reply connect disconnect")
local THING_V = set("cost drop drops expire stack")
-- a thing can do these too; "it" is never put before any other verb
local EITHER_V = set("have has had can could will would must should may might fall fell work look looked disappear break broke crash start end "
    .. "finish spawn respawn take took hit hurt stand stood lie move burn open close need seem last was were")
-- a noun after these is what the verb acts on, not who does it
local TRANS = set("have has had need want look search play do make buy bought sell sold farm know learn give gave take took use wear say write "
    .. "see saw read craft kill killed heal understand like love hate find found lose lost get got forget eat drink own bring help "
    .. "invite call watch study enjoy ask tank pull lead repair must should can speak")
-- verbs whose object is somebody / something
local PERSON_O = set("invite help heal ask tell know kick greet meet kiss marry love hate thank whisper resurrect res forgive trust "
    .. "put kill ban interrupt dispel tank stun sheep attack skip pull wake silence sap gank beat ress revive kite fear lull sleep")
-- 3rd person forms with no real subject
local NO_SUBJ = set("treba netreba prsi snezi staci nestaci vadi nevadi zalezi nezalezi hodi plati neplati znamena da neda "
    .. "boli neboli chyba nechyba chybi nechybi zda pripada patri mrzi nemrzi bavi nebavi zaujima nezaujima smrdi hori "
    .. "slo neslo dalo nedalo stalo trva netrva funguje nefunguje jest zostava zbyva")
-- after "je": only somebody can be this
local WELL = set("online offline afk oom zivy ziva unaveny unavena opity opita chory chora nemocny nemocna hladny hladna doma mad angry nahnevany nastvany nastvana")
-- after "je": where or how somebody is
local STATE = set("online offline afk oom tam tu tady doma prec pryc vonku venku hotovy hotova pripraveny pripravena mrtvy mrtva zivy ziva "
    .. "hore dole nahore nablizku blizko daleko spat zpatky zpet dnu vo v ve na u pri v s so z ze pod nad pred za od bez")
local PREP = set("v vo ve na do z zo ze od pri u k ku s so za pre pro po pod nad pred bez cez pres okrem o")
local WHERE = set("kde kedy kdy preco proc ako jak odkial odkud kam co kolko kolik dokedy dokdy")
local LEAD = set("uz este jeste asi mozno mozna potom teraz ted zajtra zitra dnes vcera vecer rano nie ne ano hej jo no tak urcite vraj "
    .. "pry fakt stale porad len jen iba pravdepodobne neskor pozdeji zase zasa opat znova btw lebo snad hned hnad ta tiez taky "
    .. "nikdy vzdy casto teda vlastne neviem nevim myslim jasne ok super dobre a ale skoro konecne nakoniec")
local HAS = { ["has"] = true, ["doesn't have"] = true }
local THAT = set("ze lebo protoze pretoze ci jestli ak ked kdyz")
local EARLY = set("uz este jeste asi stale porad vraj pry")
local AUX1 = { som = true, jsem = true }
local AUXP = set("som si sme ste jsem jsi jsme jste")

local persons = {}       -- name -> "m" / "f", from "bola som ..." this session
CT.ctxPersons = persons

---------------------------------------------------------------------------
-- Grammatical gender of a noun
---------------------------------------------------------------------------
-- (the word lists are in Data_gender.lua)
-- the lists as sets, made when first needed: genderSets.sk.f["zbran"]
local genderSets = nil
local handG = nil
local function prepare()
    genderSets = {}
    for lang, t in pairs(CT.genderEx) do
        genderSets[lang] = {}
        for g, s in pairs(t) do genderSets[lang][g] = set(s) end
    end
    CT.genderEx = nil
    handG = {}
    for w, g in pairs(CT.handGender or {}) do handG[strlower(CT.stripAccents(CT.lower(w)))] = g end
    CT.handGender = nil
end

local function genderOf(lang, k)
    local s = genderSets[lang]
    if s.f[k] then return "f" elseif s.m[k] then return "m" elseif s.n[k] then return "n" end
    s = genderSets[lang == "sk" and "cs" or "sk"]
    if s.f[k] then return "f" elseif s.m[k] then return "m" elseif s.n[k] then return "n" end
    if strfind(k, "ost$") or strfind(k, "a$") then return "f" end
    if strfind(k, "[oe]$") or strfind(k, "um$") then return "n" end
    return "m"
end

local ENDS = { "ovi", "iu", "ou", "om", "em", "ii", "a", "u", "e", "y", "i" }
-- the dictionary form of a noun: its gender, English, living or not
local function nounInfo(pair, k)
    local one, two = "sk", "cs"
    if pair.czLine then one, two = two, one end
    for pass = 1, 2 do
        local lang = pass == 1 and one or two
        local L = pair.lemmas[lang]
        local lemma = L.n[k] and k
        if not lemma and L.animAcc and L.animAcc[k] and L.n[L.animAcc[k]] then lemma = L.animAcc[k] end
        if not lemma then
            for i = 1, tgetn(ENDS) do
                local e = ENDS[i]
                local n = strlen(k) - strlen(e)
                if n >= 3 and strsub(k, -strlen(e)) == e then
                    local b = strsub(k, 1, n)
                    -- "sekeru": the -a word first; "mecom": the bare one
                    if (e == "u" or e == "ou" or e == "y" or e == "e") and L.n[b .. "a"] then lemma = b .. "a"
                    elseif L.n[b] then lemma = b
                    elseif L.n[b .. "a"] then lemma = b .. "a"
                    elseif L.n[b .. "o"] then lemma = b .. "o"
                    elseif L.n[b .. "e"] then lemma = b .. "e" end
                    if lemma then break end
                end
            end
        end
        if lemma then
            return handG[k] or genderOf(lang, lemma), L.n[lemma], L.anim and L.anim[lemma] and true or false,
                genderSets[lang].w[lemma] and true or false
        end
    end
    if handG[k] then return handG[k] end
end

---------------------------------------------------------------------------
-- What a line talks about
---------------------------------------------------------------------------

-- a mention: { g = "m" / "f" / "n" / nil (not known), p = true (a person) /
-- false (a thing), name = player name, weak = after a preposition }
local function isName(pair, s)
    local names = pair.ctxNames
    if not names then return false end
    for _, n in pairs(names) do if n == s then return true end end
    return false
end

local function linkMention(s)
    if strfind(s, "|Hplayer", 1, true) then return { p = true } end
    if strfind(s, "|H", 1, true) then return { p = false } end
end

-- Called before the grammar steps change the words: what each word is
function CT.ctxScan(pair, toks)
    local E = CT.englishSets(pair)
    for i = 1, tgetn(toks) do
        local t = toks[i]
        local k = t.key
        local m
        local _, _, num = strfind(k, "^ctph(%d+)$")
        if num then
            local s = pair.store and pair.store[tonumber(num)]
            if s then
                m = linkMention(s)
                if not m and isName(pair, s) then m = { p = true, name = s, g = persons[s] } end
            end
        elseif k == "on" then m = { g = "m", p = true }
        elseif k == "ona" then m = { g = "f", p = true }
        elseif strlen(k) >= 3 and not strfind(k, "%d") and (not CT._VK(pair, t) or (CT._VK(pair, t) == "imp" and (pair.phrases[k] == k
                   or (i > 1 and (pair.lemmas.sk.n[k] or pair.lemmas.cs.n[k]))))) and not pair.infinitive[k]
               and not LEAD[k] and not WHERE[k] and not PREP[k] and not STATE[k] then
            local e = CT._tokEnglish(pair, t)
            local g, le, anim, fem = nounInfo(pair, k)
            if type(e) == "string" then
                e = strgsub(strgsub(strgsub(e, "^the ", ""), "^an? ", ""), "^my ", "")
                -- plural (they / them): not for he, she, it
                if E.plural[e] and not E.noun[e] then g = nil; le = nil; e = nil
                elseif not (E.noun[e] or PERSON[e] or (le and e == le)) then e = nil end
                if e and E.adj[e] and not PERSON[e] then e = nil end
            elseif e == nil and (E.noun[k] or PERSON[k]) and pair.enWords and pair.enWords[k] then
                e = k      -- an English word on the line ("zober ten chest")
            elseif e == nil and le and not CT._adj(pair.lemmas.sk, k) and not CT._adj(pair.lemmas.cs, k) then e = le
            elseif e == nil and not le and strfind(t.orig or "", "^%u%l+$") and (i > 1 or toks[2] and (CT._VK(pair, toks[2]) == 3 or CT._VK(pair, toks[2]) == "past" or toks[2].key == "je")) and not (pair.enWords and pair.enWords[k]) then
                -- a name nobody has written yet ("kde je Mirka?")
                m = { p = true, g = strfind(k, "a$") and "f" or nil }
            end
            if e and not m then t.ctxNoun = true end
            if e and not m and not NO_REF[e] then
                local p = (PERSON[e] or anim or fem) and true or false
                m = { g = g, p = p, en = e }
                if p and (SHE[e] or fem) then m.g = "f" end
            end
        end
        if m then
            m.weak = toks[i - 1] and PREP[toks[i - 1].key] or (toks[i - 2] and PREP[toks[i - 2].key] and CT._adj(pair.lemmas.sk, toks[i - 1].key)) or false
            -- "Kaja, kde si?" talks to Kaja
            t.ctx = m
        end
    end
end

-- an English line: he / she, names, links, people and things
local function scanEnglish(pair, msg, names)
    local E = CT.englishSets(pair)
    local forms = CT.NameForms(pair, names)
    local list = {}
    msg = strgsub(msg, "(|H.-|h.-|h)", function(l)
        local m = linkMention(l)
        if m then tinsert(list, m) end
        return " "
    end)
    local prev = ""
    for w in gfind(msg, "[%a']+") do
        local k = strlower(w)
        local m
        if k == "he" or k == "him" or k == "his" then m = { g = "m", p = true }
        elseif k == "she" or k == "her" then m = { g = "f", p = true }
        elseif forms[k] then m = { p = true, who = true, name = forms[k], g = persons[forms[k]] }
        elseif PERSON[k] then
            -- "Mirka is a priest": Mirka
            if not (list[1] and list[1].who and strfind(" is a the je was ", " " .. prev .. " ", 1, true)) then m = { p = true, g = SHE[k] and "f" or nil } end
        elseif strfind(w, "^%u%l+$") and strlen(w) > 2 and not (pair.enWords and pair.enWords[k]) and not pair.phrases[k] then
            m = { p = true, who = true, g = strfind(k, "a$") and "f" or nil }
        elseif E.noun[k] and not NO_REF[k] and not E.adj[k] and (not E.verb[k]
               or strfind(" a an the my your his her this that new ", " " .. prev .. " ", 1, true)) then
            m = { p = false, en = k }
        end
        if m then
            m.weak = strfind(" in at on from to for with of by ", " " .. prev .. " ", 1, true) and true or false
            tinsert(list, m)
        end
        prev = k
    end
    return list
end

---------------------------------------------------------------------------
-- The conversation
---------------------------------------------------------------------------

function CT.ctxNew(whisper)
    return { lines = {}, slavic = {}, age = whisper and MAX_AGE_WHISPER or MAX_AGE }
end

local function jeState(msg)
    local _, _, w = strfind(" " .. strgsub(strlower(msg), "%p", " ") .. " ", " je +(%S*)")
    return w and (w == "" or WELL[w] or STATE[w] or PERSON[w]) and true or false
end

-- Core: the state for one line; nil when there is no conversation
function CT.ctxStart(pair, opts, msg)
    if not opts.talk or not pair.lemmas then return nil end
    if not genderSets then prepare() end
    pair.ctxNames = opts.names
    pair.ctxHere = {}     -- mentions on this line so far
    pair.ctxAsked, pair.ctxFirst = false, nil
    pair.ctxQ = strfind(msg, "?", 1, true) and true or false
    return { talk = opts.talk, author = opts.author, now = opts.now,
             -- "je offline": two words that prove nothing; from somebody who has
             -- just written Slovak or Czech it is not English
             slavic = opts.author and opts.talk.slavic[opts.author] and jeState(msg) }
end

-- Remember a line. Every line of the conversation comes here once, also the
-- player's own and the English ones.
-- res: what CT.Translate("sk-en") just gave for this line with this talk (false
-- = nothing); left out = the line was not translated yet.
function CT.ctxNote(talk, msg, author, now, names, res)
    local pair = CT.pairs["sk-en"]
    if not pair or not pair.lemmas then return end
    if res == nil then res = CT.Translate("sk-en", msg, { talk = talk, author = author, now = now, names = names }) end
    local list
    if res then
        list = pair.ctxHere
        if author then talk.slavic[author] = true end
    else
        list = scanEnglish(pair, msg, names)
    end
    tinsert(talk.lines, { list = list, now = now, author = author })
    if tgetn(talk.lines) > MAX_LINES then tremove(talk.lines, 1) end
end

-- who or what is meant: the nearest mention that fits. g: the gender the
-- word shows (nil = any), want: true = a person, false = a thing, nil = either
local function find(pair, g, want, clause)
    local T = pair.talk
    local function fits(m, weak)
        if (m.weak and true or false) ~= weak then return false end
        if m.clause and m.clause == clause then return false end
        if want ~= nil and m.p ~= want then return false end
        if g and m.g and m.g ~= g then return false end
        if m.name and m.name == T.author then return false end
        return true
    end
    local function among(list)
        for w = 0, 1 do
            for i = tgetn(list), 1, -1 do
                if fits(list[i], w == 1) then return list[i] end
            end
        end
    end
    local m = among(pair.ctxHere)
    if m then return m end
    local lines = T.talk.lines
    for i = tgetn(lines), 1, -1 do
        local l = lines[i]
        if T.now and l.now and T.now - l.now > T.talk.age then return nil end
        m = among(l.list)
        if m then return m end
    end
end

-- is any word of the English of a verb in the set ("doesn't want to come")
local function verbIn(e, S)
    if type(e) ~= "string" then return false end
    -- things look good, but only somebody looks for something
    e = strgsub(e, "look(%a*) for", "search%1 for")
    for w in gfind(e, "[%a']+") do
        if S[w] then return true end
        local b = CT.englishBase and CT.englishBase[w]
        if b and S[b] then return true end
        local _, _, x = strfind(w, "^(.-)s$")
        if x and (S[x] or S[strgsub(x, "e$", "")]) then return true end
        _, _, x = strfind(w, "^(.-)ies$")
        if x and S[x .. "y"] then return true end
        _, _, x = strfind(w, "^(.-)ing$")
        if x and (S[x] or S[x .. "e"] or S[strsub(x, 1, -2)]) then return true end
    end
    return false
end

local WORD = { m = "he", f = "she" }
local function pronoun(m, g)
    if not m.p then return "it" end
    return WORD[g or m.g or "m"] or "he"
end

-- the word as typed; the grammar steps mark a word they have settled
local function bare(k) return (strgsub(k, "^\3w:", "")) end

local function newTok(pair, w)
    local t = { key = "\3w:" .. w, orig = w, ctxPron = true, weak = true }
    pair.phrases[t.key] = w
    return t
end

-- a phrase of several words over the verb that already says who ("spadla mi
-- hra" = my game crashed, "nie je za čo" = you're welcome, "sa mi nechce")
local WHO = set("i you he she it we they my your his her our their there that no don't")
local function fixedPhrase(pair, toks, v)
    for a = v - 3, v do
        if toks[a] then
            local key = toks[a].key
            for b = a + 1, a + 4 do
                if not toks[b] then break end
                key = key .. " " .. toks[b].key
                local en = b >= v and pair.phrases[key]
                if en then
                    local _, _, w = strfind(en, "^(%a+)")
                    if b == v + 1 and strfind(key, "je t[au]") then w = nil end
                    if WHO[w or ""] or strfind(en, "^don't") then return true end
                end
            end
        end
    end
    return false
end

-- Called after the grammar steps: choose the pronouns
function CT.ctxRun(pair, toks)
    local VK, EN, setTok, CLAUSE = CT._VK, CT._tokEnglish, CT._setTok, CT.CLAUSE_W
    pair.ctxClause = (pair.ctxClause or 0) + 1
    local a = 1
    while a <= tgetn(toks) do
        -- one clause: toks[a .. b]
        local b = a
        while toks[b + 1] and not CLAUSE[toks[b + 1].key] and toks[b + 1].key ~= "tak" do b = b + 1 end
        pair.ctxClause = pair.ctxClause + 1
        local clause = pair.ctxClause
        local aux, refl, first = false, false, false
        for i = a, b do
            local k = toks[i].key
            if AUXP[k] then aux = true end
            if AUX1[k] then first = true end
            if k == "sa" or k == "se" then refl = true end
        end
        local v, cond
        for i = a, b do
            local kind = VK(pair, toks[i])
            if toks[i].cond then cond = true end
            local k = toks[i].key
            if not v and (kind == 3 or k == "je" or k == "nie je" or k == "neni" or k == "bude" or k == "nebude" or k == "stoji" or kind == "past"
                or (not kind and HAS[EN(pair, toks[i])])) then v = i end
            -- "bola som": the writer is a woman
            if first and kind == "past" and not cond and pair.talk.author then
                if strfind(k, "la$") then persons[pair.talk.author] = "f"
                elseif strfind(k, "l$") then persons[pair.talk.author] = "m" end
            end
        end
        -- him / her -> it
        for i = a, b do
            -- (the word order step may have written "him" / "her" already)
            local k = toks[i].key
            if (k == "\3w:him" or k == "\3w:her") and toks[i].orig then k = strlower(CT.stripAccents(toks[i].orig)) end
            -- (Czech "jí" = to her)
            if (k == "ho" or k == "ju" or k == "ji") and not strfind(toks[i].orig or "", "\195\173") then
                local ve, vt = nil, nil
                for j = a, b do
                    local u = toks[j]
                    if strfind(u.key, "^usp[ia]") then ve = (ve or "") .. " sleep" end   -- put to sleep
                    if VK(pair, u) or pair.infinitive[u.key] or pair.verbKind[u.key] then
                        local e = EN(pair, u)
                        if type(e) == "string" then ve = (ve or "") .. " " .. e; vt = u end
                    end
                end
                if not verbIn(ve, PERSON_O) or verbIn(ve, set("know")) then
                    local m = find(pair, k ~= "ho" and "f" or nil, nil, clause)
                    -- "ho" is masculine or neuter
                    if k == "ho" and m and m.g == "f" then m = find(pair, "m", nil, clause) or find(pair, "n", nil, clause) end
                    if m and not m.p then
                        setTok(pair, toks[i], "it")
                    end
                    -- the next line can go on about the same one
                    if m then tinsert(pair.ctxHere, { g = m.g, p = m.p, name = m.name, clause = clause }) end
                end
            end
        end
        -- he / she / it for a verb with no subject
        if v then
            local t = toks[v]
            local k = t.key
            local kind = VK(pair, t)
            local e = EN(pair, t)
            local isBe = k == "je" or k == "nie je" or k == "neni" or k == "bude" or k == "nebude"
            local had = nil       -- a pronoun markMore put in
            local ok = not NO_SUBJ[k] and e ~= "me" and not (kind == "past" and (aux or cond or strfind(k, "l[iyo]$")))
            local g = nil
            if kind == "past" then g = strfind(k, "la$") and "f" or "m" end
            for i = a, b do
                local x = toks[i].key
                -- "it" only where it was a guess ("je offline")
                if x == "\3w:he" or x == "\3w:she" or (x == "\3w:it" and isBe and i < v and toks[v + 1] and WELL[bare(toks[v + 1].key)]) then had = i end
            end
            if refl and kind ~= "past" and not verbIn(e, PERSON_V) then ok = false end
            for i = a, b do
                local x = toks[i].key
                -- "nechce sa mi" = I don't feel like, "bolí ma"
                -- "kolik jí je", "je mu zima": how old, how somebody feels
                if isBe and (x == "mi" or x == "ti" or x == "mu" or x == "jej" or x == "ji" or strlower(toks[i].orig or "") == "j\195\173") then ok = false end
                if refl and (k == "vola" or x == "mi" or x == "ti" or x == "mu") then ok = false end
            end
            -- "zomrel som a stratil všetko": still "I"; a later part of the line
            -- gets a new subject only after "že" and the like
            if not had and a > 1 and not THAT[toks[a].key] and not (toks[a - 1] and THAT[toks[a - 1].key]) then ok = false end
            if ok and not had and fixedPhrase(pair, toks, v) then ok = false end
            local question = pair.ctxQ
            local wh, start = false, v
            for i = a, v - 1 do
                local u = toks[i]
                if WHERE[u.key] then wh = true end
                if (u.ctx and not u.ctx.weak or u.ctxNoun and not LEAD[u.key] and not PREP[toks[i - 1] and toks[i - 1].key or ""]) and i ~= had then ok = false end
                -- only small words may stand before the verb
                if not had and not (LEAD[u.key] or WHERE[u.key] or CLAUSE[u.key] or i == had or u.key == "sa" or u.key == "se" or u.key == "si"
                   or pair.clitics[u.key] or PREP[u.key] or (u.ctx and u.ctx.weak) or u.key == "") then ok = false end
            end
            while start > a and (pair.clitics[toks[start - 1].key] or toks[start - 1].key == "sa" or toks[start - 1].key == "se") do start = start - 1 end
            local nx = toks[v + 1]
            -- "kde je tank?" asks for the tank
            if isBe and nx and (nx.ctx or nx.ctxNoun) and (wh or pair.ctxQ) then ok = false end
            if isBe and ok then
                local f = nx and bare(nx.key)
                local adj = f and (CT._adj(pair.lemmas.sk, f) or CT._adj(pair.lemmas.cs, f))
                if v == b then
                    ok = true
                elseif pair.infinitive[f] and strfind(k, "bude") then ok = true
                elseif adj then
                    if strfind(f, "a$") then g = "f" elseif strfind(f, "[yi]$") then g = "m" elseif strfind(f, "[eo]$") then g = "n" elseif not had then ok = false end
                elseif not had and not (STATE[f] or (nx.ctx and nx.ctx.p and not nx.ctx.name) or LEAD[f]) then ok = false end
            end
            for i = v + 1, b do
                local u = toks[i]
                local uk = u.key
                if uk == "on" or uk == "ona" or uk == "kto" or uk == "kdo" or uk == "ten" or uk == "ta" or uk == "nikto" or uk == "nikdo" then ok = false end
                if uk == "to" and (isBe or not verbIn(e, TRANS)) then ok = false end
                if u.ctx and not u.ctx.weak and not isBe then
                    local acc = strfind(uk, "u$")
                    if not acc and (not verbIn(e, TRANS) or ((wh or question) and u.ctx.p)) then ok = false end
                elseif isBe and i > v + 1 and (u.ctxNoun or u.ctx) and not (toks[i - 1] and PREP[toks[i - 1].key])
                   and not (toks[i - 2] and PREP[toks[i - 2].key]) and not LEAD[uk] then ok = false end
                -- "je tu veľa ľudí" = there are many people here
                if isBe and i == v + 2 and (toks[v + 1].key == "tu" or toks[v + 1].key == "tam" or toks[v + 1].key == "tady")
                   and not PREP[uk] and not LEAD[uk] then ok = false end
            end
            if ok then
                local want = nil
                if verbIn(e, THING_V) then want = false
                elseif isBe then
                    if nx and (nx.ctx and nx.ctx.p and not nx.ctx.weak or WELL[bare(nx.key)]) then want = true end
                elseif not verbIn(e, EITHER_V) then want = true end
                for i = a, b do
                    local u = toks[i]
                    -- "má rada", "nemal náladu", "bola v guilde"
                    if not isBe and want == nil and strfind(" rad rada naladu nalada guilde guilda guildu ", " " .. strlower(CT.stripAccents(u.orig or "")) .. " ", 1, true) then want = true end
                    if i ~= v and pair.infinitive[u.key] then
                        local ie = EN(pair, u)
                        if type(ie) == "string" and not verbIn(ie, EITHER_V) and ie ~= "be" and ie ~= "to be" and not verbIn(ie, THING_V) then want = true end
                    end
                end
                local m = find(pair, g, want, clause)
                -- the line itself told who ("Jana hovorí, že príde")
                if had and not toks[had].guess and not g and toks[had].key ~= "\3w:it" and CT.markSubject then m = nil end
                if m then
                    if m.name and g and not persons[m.name] and kind == "past" then persons[m.name] = g; m.g = g end
                    local w = pronoun(m, g ~= "n" and g or nil)
                    if had then
                        toks[had].key = "\3w:" .. w
                        toks[had].orig = w
                        toks[had].acc = nil
                        pair.phrases["\3w:" .. w] = w
                    else
                        -- "je tam" = he is there, not there is
                        if isBe and nx and (nx.key == "tam" or nx.key == "tu" or nx.key == "tady") then
                            setTok(pair, nx, nx.key == "tam" and "there" or "here")
                            nx.key = nx.acc
                        end
                        -- "uz je tam" = he already is there (ctxFinish: is already)
                        local p0 = start > a and toks[start - 1]
                        if p0 and EARLY[p0.key] then start = start - 1 end
                        -- "hrá": somebody plays, not the game
                        if k == "hra" then setTok(pair, t, "plays", 3) end
                        tinsert(toks, start, newTok(pair, w))
                        b = b + 1
                    end
                    pair.ctxAsked = true
                    -- "je offline" about somebody just named: not English
                    if isBe and nx and (WELL[bare(nx.key)] or STATE[bare(nx.key)] or nx.ctx) then pair.talk.slavic = true end
                    pair.ctxFirst = pair.ctxFirst or w
                    -- the next line can go on about the same one
                    tinsert(pair.ctxHere, { g = m.g or (m.p and (g or "m")) or nil, p = m.p, name = m.name, clause = clause })
                end
            end
        end
        for i = a, b do
            local m = toks[i].ctx
            -- a "he" / "she" the grammar steps put in ("musí si myslieť, že ...")
            if not m and not toks[i].ctxPron and not toks[i].guess and (toks[i].key == "\3w:he" or toks[i].key == "\3w:she") and not pair.ctxFirst then
                m = { g = toks[i].key == "\3w:he" and "m" or "f", p = true }
            end
            if m then m.clause = clause; tinsert(pair.ctxHere, m) end
        end
        a = b + 1
    end
end

---------------------------------------------------------------------------
-- The finished English: questions with he / she / it
---------------------------------------------------------------------------
local BE = set("is was will can could would should has must won't can't isn't wasn't couldn't wouldn't shouldn't")
local WH = { "how much", "how many", "how long", "what", "where", "when", "why", "how", "who", "" }
local ask
ask = function(q)
    local _, _, sp, body = strfind(q, "^(%s*)(.*)$")
    -- "and what he is doing" / "but when he will come"
    local _, _, lead, rest = strfind(body, "^(%a+ )(.*)$")
    if lead and strfind(" and but so then btw yes no hey ", " " .. strlower(lead), 1, true) then
        return sp .. lead .. ask(rest)
    end
    local low = strlower(strsub(body, 1, 1)) .. strsub(body, 2)
    for i = 1, tgetn(WH) do
        local w = WH[i]
        local pre = w == "" and "" or w .. " "
        if strsub(low, 1, strlen(pre)) == pre then
            local _, _, sj, v, tail = strfind(strsub(low, strlen(pre) + 1), "^(%a+) ([%a']+)(.*)$")
            if sj ~= "he" and sj ~= "she" and sj ~= "it" then return q end
            local out
            if BE[v] and not (v == "has" and not strfind(tail, "^ %a+ed")) then out = v .. " " .. sj .. tail
            elseif v == "doesn't" or v == "didn't" then out = v .. " " .. sj .. tail
            else
                local b = CT.englishBase and CT.englishBase[v]
                if b and b ~= v and not strfind(v, "s$") then out = "did " .. sj .. " " .. b .. tail
                else
                    if v == "has" then b = "have" elseif v == "does" then b = "do" elseif v == "goes" then b = "go"
                    elseif strfind(v, "ies$") then b = strsub(v, 1, -4) .. "y"
                    elseif strfind(v, "[sxz]es$") or strfind(v, "[cs]hes$") then b = strsub(v, 1, -3)
                    elseif strfind(v, "s$") then b = strsub(v, 1, -2) else return q end
                    out = "does " .. sj .. " " .. b .. tail
                end
            end
            out = pre .. out
            if strfind(body, "^%u") then out = string.upper(strsub(out, 1, 1)) .. strsub(out, 2) end
            return sp .. out
        end
    end
    return q
end

function CT.ctxFinish(pair, s)
    -- "it is" at the start is turned into "that's" (Data_skEN.lua); here the
    -- "it" is a thing somebody named
    if pair.ctxFirst == "it" then s = strgsub(s, "^([Tt])hat's ", function(c)
        return (c == "T" and "I" or "i") .. (pair.ctxQ and "t is " or "t's ")
    end) end
    -- "chcem ho späť" = I want it back
    s = strgsub(s, " back it([%.!%?]*)$", " it back%1")
    -- "ako sa volá?" = what's his name
    if strfind(s, "^What's the name of%?") then
        local m = find(pair, nil, true) or find(pair, nil, nil)
        if m then s = strgsub(s, "the name of%?", (m.p and (m.g == "f" and "her" or "his") or "its") .. " name?", 1) end
    end
    if pair.ctxAsked then
        s = strgsub(s, "(%a+) (%a+) (%a+) ", function(a, b, c)
            local l = strlower(a)
            if (l == "he" or l == "she" or l == "it") and (b == "already" or b == "still" or b == "probably")
               and (c == "is" or c == "was" or c == "will") then return a .. " " .. c .. " " .. b .. " " end
            return a .. " " .. b .. " " .. c .. " "
        end)
    end
    if pair.ctxAsked and strfind(s, "?", 1, true) then
        s = strgsub(s, "([^%.!%?,]+)%?", function(q) return ask(q) .. "?" end)
    end
    return s
end
