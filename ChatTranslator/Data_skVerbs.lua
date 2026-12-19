-- ChatTranslator: Data_skVerbs.lua
-- Slovak verbs, written once and turned into all everyday forms at load
-- time (robím, robíš, robí, nerobím, robil som ...). Loaded before
-- Data_skEN.lua. Hand-written phrases in Data_skEN.lua always win over
-- these generated forms.
--
-- Each verb: { infinitive, present forms, past (masculine), English }
--   present forms: either a stem plus a class, or all six forms
--     "a"   čak   -> čakám čakáš čaká čakáme čakáte čakajú
--     "i"   rob   -> robím robíš robí robíme robíte robia
--     "uje" prac  -> pracujem pracuješ pracuje pracujeme pracujete pracujú
--     "e"   píš   -> píšem píšeš píše píšeme píšete + p3 (given)
--   English: { base, 3rd person, past }
--   perf = true: perfective verb, its present means future ("urobím" = I'll do)
--   pastF / pastPl: feminine / plural past when not past.."a" / past.."i"
--   skip: forms not to generate (they mean something else, e.g. "je")
--   imp: imperative ("rob" -> "rob", "robte", "robme")

local V = {
    { "robiť", "rob", "i", "robil", { "do", "does", "did" }, imp = "rob" },
    { "urobiť", "urob", "i", "urobil", { "do", "does", "did" }, perf = true, imp = "urob" },
    { "spraviť", "sprav", "i", "spravil", { "do", "does", "did" }, perf = true, imp = "sprav" },
    { "hrať", "hr", "a", "hral", { "play", "plays", "played" }, imp = "hraj" },
    { "čakať", "čak", "a", "čakal", { "wait", "waits", "waited" }, imp = "čakaj" },
    { "počkať", "počk", "a", "počkal", { "wait", "waits", "waited" }, perf = true, imp = "počkaj" },
    { "hľadať", "hľad", "a", "hľadal", { "look for", "looks for", "looked for" } },
    { "dať", "d", "a", "dal", { "give", "gives", "gave" }, perf = true, imp = "daj" },
    { "dávať", "dáv", "a", "dával", { "give", "gives", "gave" } },
    { "čítať", "čít", "a", "čítal", { "read", "reads", "read" } },
    { "počúvať", "počúv", "a", "počúval", { "listen", "listens", "listened" } },
    { "volať", "vol", "a", "volal", { "call", "calls", "called" } },
    { "zavolať", "zavol", "a", "zavolal", { "call", "calls", "called" }, perf = true, imp = "zavolaj" },
    { "variť", "var", "i", "varil", { "cook", "cooks", "cooked" } },
    { "uvariť", "uvar", "i", "uvaril", { "cook", "cooks", "cooked" }, perf = true },
    { "pýtať", "pýt", "a", "pýtal", { "ask", "asks", "asked" } },
    { "pomáhať", "pomáh", "a", "pomáhal", { "help", "helps", "helped" } },
    { "farmiť", "farm", "i", "farmil", { "farm", "farms", "farmed" } },
    { "levelovať", "level", "uje", "leveloval", { "level", "levels", "levelled" } },
    { "tankovať", "tank", "uje", "tankoval", { "tank", "tanks", "tanked" } },
    { "healovať", "heal", "uje", "healoval", { "heal", "heals", "healed" } },
    { "pullovať", "pull", "uje", "pulloval", { "pull", "pulls", "pulled" } },
    { "lootovať", "loot", "uje", "lootoval", { "loot", "loots", "looted" } },
    { "questovať", "quest", "uje", "questoval", { "quest", "quests", "quested" } },
    { "craftovať", "craft", "uje", "craftoval", { "craft", "crafts", "crafted" } },
    { "rollovať", "roll", "uje", "rolloval", { "roll", "rolls", "rolled" } },
    { "summonovať", "summon", "uje", "summonoval", { "summon", "summons", "summoned" } },
    { "portovať", "port", "uje", "portoval", { "port", "ports", "ported" } },
    { "buffovať", "buff", "uje", "buffoval", { "buff", "buffs", "buffed" } },
    { "pracovať", "prac", "uje", "pracoval", { "work", "works", "worked" } },
    { "fungovať", "fung", "uje", "fungoval", { "work", "works", "worked" } },
    { "kupovať", "kup", "uje", "kupoval", { "buy", "buys", "bought" } },
    { "potrebovať", "potreb", "uje", "potreboval", { "need", "needs", "needed" } },
    { "cestovať", "cest", "uje", "cestoval", { "travel", "travels", "travelled" } },
    { "bojovať", "boj", "uje", "bojoval", { "fight", "fights", "fought" } },
    { "milovať", "mil", "uje", "miloval", { "love", "loves", "loved" } },
    { "pokračovať", "pokrač", "uje", "pokračoval", { "continue", "continues", "continued" } },
    { "používať", "použív", "a", "používal", { "use", "uses", "used" } },
    { "predávať", "predáv", "a", "predával", { "sell", "sells", "sold" } },
    { "skúšať", "skúš", "a", "skúšal", { "try", "tries", "tried" } },
    { "skúsiť", "skús", "i", "skúsil", { "try", "tries", "tried" }, perf = true, imp = "skús" },
    { "vyskúšať", "vyskúš", "a", "vyskúšal", { "try", "tries", "tried" }, perf = true },
    { "zabíjať", "zabíj", "a", "zabíjal", { "kill", "kills", "killed" } },
    { "začínať", "začín", "a", "začínal", { "start", "starts", "started" } },
    { "skončiť", "skonč", "i", "skončil", { "finish", "finishes", "finished" }, perf = true },
    { "končiť", "konč", "i", "končil", { "finish", "finishes", "finished" } },
    { "otvoriť", "otvor", "i", "otvoril", { "open", "opens", "opened" }, perf = true, imp = "otvor" },
    { "posielať", "posiel", "a", "posielal", { "send", "sends", "sent" } },
    { "kúpiť", "kúp", "i", "kúpil", { "buy", "buys", "bought" }, perf = true, imp = "kúp" },
    { "platiť", "plat", "i", "platil", { "pay", "pays", "paid" } },
    { "zaplatiť", "zaplat", "i", "zaplatil", { "pay", "pays", "paid" }, perf = true },
    { "pridať", "prid", "a", "pridal", { "add", "adds", "added" }, perf = true, imp = "pridaj" },
    { "vrátiť", "vrát", "i", "vrátil", { "return", "returns", "returned" }, perf = true },
    { "bývať", "býv", "a", "býval", { "live", "lives", "lived" } },
    { "lietať", "liet", "a", "lietal", { "fly", "flies", "flew" } },
    { "utekať", "utek", "a", "utekal", { "run", "runs", "ran" }, imp = "utekaj" },
    { "opraviť", "oprav", "i", "opravil", { "repair", "repairs", "repaired" }, perf = true },
    { "vyrobiť", "vyrob", "i", "vyrobil", { "make", "makes", "made" }, perf = true },
    { "vyrábať", "vyráb", "a", "vyrábal", { "make", "makes", "made" } },
    { "pamätať", "pamät", "a", "pamätal", { "remember", "remembers", "remembered" } },
    { "stratiť", "strat", "i", "stratil", { "lose", "loses", "lost" }, perf = true },
    { "pozerať", "pozer", "a", "pozeral", { "watch", "watches", "watched" } },
    { "poznať", "pozn", "a", "poznal", { "know", "knows", "knew" } },
    { "zdieľať", "zdieľ", "a", "zdieľal", { "share", "shares", "shared" } },
    { "učiť", "uč", "i", "učil", { "teach", "teaches", "taught" } },
    { "odpovedať", "odpoved", "a", "odpovedal", { "answer", "answers", "answered" } },
    { "rozprávať", "rozpráv", "a", "rozprával", { "talk", "talks", "talked" } },
    { "dúfať", "dúf", "a", "dúfal", { "hope", "hopes", "hoped" } },
    { "veriť", "ver", "i", "veril", { "believe", "believes", "believed" } },
    { "zarobiť", "zarob", "i", "zarobil", { "earn", "earns", "earned" }, perf = true },
    { "chodiť", "chod", "i", "chodil", { "go", "goes", "went" } },
    { "hovoriť", "hovor", "i", "hovoril", { "say", "says", "said" } },
    { "myslieť", "mysl", "i", "myslel", { "think", "thinks", "thought" } },
    { "farbiť", "farb", "i", "farbil", { "dye", "dyes", "dyed" } },
    { "trvať", "trv", "a", "trval", { "take", "takes", "took" } },
    { "nechať", "nech", "a", "nechal", { "leave", "leaves", "left" }, perf = true, imp = "nechaj" },
    { "ťahať", "ťah", "a", "ťahal", { "pull", "pulls", "pulled" } },
    -- irregular: all six present forms given
    { "chcieť", { "chcem", "chceš", "chce", "chceme", "chcete", "chcú" }, nil, "chcel", { "want", "wants", "wanted" } },
    { "vedieť", { "viem", "vieš", "vie", "vieme", "viete", "vedia" }, nil, "vedel", { "know", "knows", "knew" } },
    { "vidieť", { "vidím", "vidíš", "vidí", "vidíme", "vidíte", "vidia" }, nil, "videl", { "see", "sees", "saw" } },
    { "počuť", { "počujem", "počuješ", "počuje", "počujeme", "počujete", "počujú" }, nil, "počul", { "hear", "hears", "heard" } },
    { "rozumieť", { "rozumiem", "rozumieš", "rozumie", "rozumieme", "rozumiete", "rozumejú" }, nil, "rozumel", { "understand", "understands", "understood" } },
    { "povedať", { "poviem", "povieš", "povie", "povieme", "poviete", "povedia" }, nil, "povedal", { "tell", "tells", "told" }, perf = true, imp = "povedz" },
    { "písať", { "píšem", "píšeš", "píše", "píšeme", "píšete", "píšu" }, nil, "písal", { "write", "writes", "wrote" }, imp = "píš" },
    { "napísať", { "napíšem", "napíšeš", "napíše", "napíšeme", "napíšete", "napíšu" }, nil, "napísal", { "write", "writes", "wrote" }, perf = true, imp = "napíš" },
    { "brať", { "beriem", "berieš", "berie", "berieme", "beriete", "berú" }, nil, "bral", { "take", "takes", "took" } },
    { "zobrať", { "zoberiem", "zoberieš", "zoberie", "zoberieme", "zoberiete", "zoberú" }, nil, "zobral", { "take", "takes", "took" }, perf = true, imp = "zober" },
    { "nájsť", { "nájdem", "nájdeš", "nájde", "nájdeme", "nájdete", "nájdu" }, nil, "našiel", { "find", "finds", "found" }, perf = true, pastF = "našla", pastPl = "našli" },
    { "prísť", { "prídem", "prídeš", "príde", "prídeme", "prídete", "prídu" }, nil, "prišiel", { "come", "comes", "came" }, perf = true, pastF = "prišla", pastPl = "prišli", imp = "príď" },
    { "odísť", { "odídem", "odídeš", "odíde", "odídeme", "odídete", "odídu" }, nil, "odišiel", { "leave", "leaves", "left" }, perf = true, pastF = "odišla", pastPl = "odišli" },
    { "zabiť", { "zabijem", "zabiješ", "zabije", "zabijeme", "zabijete", "zabijú" }, nil, "zabil", { "kill", "kills", "killed" }, perf = true, imp = "zabi" },
    { "umrieť", { "umriem", "umrieš", "umrie", "umrieme", "umriete", "umrú" }, nil, "umrel", { "die", "dies", "died" }, perf = true },
    { "zomrieť", { "zomriem", "zomrieš", "zomrie", "zomrieme", "zomriete", "zomrú" }, nil, "zomrel", { "die", "dies", "died" }, perf = true },
    { "pomôcť", { "pomôžem", "pomôžeš", "pomôže", "pomôžeme", "pomôžete", "pomôžu" }, nil, "pomohol", { "help", "helps", "helped" }, perf = true, pastF = "pomohla", pastPl = "pomohli", imp = "pomôž" },
    { "spať", { "spím", "spíš", "spí", "spíme", "spíte", "spia" }, nil, "spal", { "sleep", "sleeps", "slept" } },
    { "jesť", { "jem", "ješ", "je", "jeme", "jete", "jedia" }, nil, "jedol", { "eat", "eats", "ate" }, pastF = "jedla", pastPl = "jedli", skip = { je = true } },
    { "piť", { "pijem", "piješ", "pije", "pijeme", "pijete", "pijú" }, nil, "pil", { "drink", "drinks", "drank" } },
    { "začať", { "začnem", "začneš", "začne", "začneme", "začnete", "začnú" }, nil, "začal", { "start", "starts", "started" }, perf = true, imp = "začni" },
    { "zavrieť", { "zavriem", "zavrieš", "zavrie", "zavrieme", "zavriete", "zavrú" }, nil, "zavrel", { "close", "closes", "closed" }, perf = true, imp = "zavri" },
    { "poslať", { "pošlem", "pošleš", "pošle", "pošleme", "pošlete", "pošlú" }, nil, "poslal", { "send", "sends", "sent" }, perf = true, imp = "pošli" },
    { "predať", { "predám", "predáš", "predá", "predáme", "predáte", "predajú" }, nil, "predal", { "sell", "sells", "sold" }, perf = true },
    { "dostať", { "dostanem", "dostaneš", "dostane", "dostaneme", "dostanete", "dostanú" }, nil, "dostal", { "get", "gets", "got" }, perf = true },
    { "pozvať", { "pozvem", "pozveš", "pozve", "pozveme", "pozvete", "pozvú" }, nil, "pozval", { "invite", "invites", "invited" }, perf = true, imp = "pozvi" },
    { "ostať", { "ostanem", "ostaneš", "ostane", "ostaneme", "ostanete", "ostanú" }, nil, "ostal", { "stay", "stays", "stayed" }, perf = true },
    { "zostať", { "zostanem", "zostaneš", "zostane", "zostaneme", "zostanete", "zostanú" }, nil, "zostal", { "stay", "stays", "stayed" }, perf = true },
    { "žiť", { "žijem", "žiješ", "žije", "žijeme", "žijete", "žijú" }, nil, "žil", { "live", "lives", "lived" } },
    { "letieť", { "letím", "letíš", "letí", "letíme", "letíte", "letia" }, nil, "letel", { "fly", "flies", "flew" } },
    { "bežať", { "bežím", "bežíš", "beží", "bežíme", "bežíte", "bežia" }, nil, "bežal", { "run", "runs", "ran" } },
    { "ukázať", { "ukážem", "ukážeš", "ukáže", "ukážeme", "ukážete", "ukážu" }, nil, "ukázal", { "show", "shows", "showed" }, perf = true, imp = "ukáž" },
    { "zabudnúť", { "zabudnem", "zabudneš", "zabudne", "zabudneme", "zabudnete", "zabudnú" }, nil, "zabudol", { "forget", "forgets", "forgot" }, perf = true, pastF = "zabudla", pastPl = "zabudli" },
    { "vyhrať", { "vyhrám", "vyhráš", "vyhrá", "vyhráme", "vyhráte", "vyhrajú" }, nil, "vyhral", { "win", "wins", "won" }, perf = true },
    { "prehrať", { "prehrám", "prehráš", "prehrá", "prehráme", "prehráte", "prehrajú" }, nil, "prehral", { "lose", "loses", "lost" }, perf = true },
    { "pozrieť", { "pozriem", "pozrieš", "pozrie", "pozrieme", "pozriete", "pozrú" }, nil, "pozrel", { "look", "looks", "looked" }, perf = true, imp = "pozri" },
    { "použiť", { "použijem", "použiješ", "použije", "použijeme", "použijete", "použijú" }, nil, "použil", { "use", "uses", "used" }, perf = true },
    { "sedieť", { "sedím", "sedíš", "sedí", "sedíme", "sedíte", "sedia" }, nil, "sedel", { "sit", "sits", "sat" } },
    { "držať", { "držím", "držíš", "drží", "držíme", "držíte", "držia" }, nil, "držal", { "hold", "holds", "held" } },
    { "padnúť", { "padnem", "padneš", "padne", "padneme", "padnete", "padnú" }, nil, "padol", { "drop", "drops", "dropped" }, perf = true, pastF = "padla", pastPl = "padli" },
    { "prestať", { "prestanem", "prestaneš", "prestane", "prestaneme", "prestanete", "prestanú" }, nil, "prestal", { "stop", "stops", "stopped" }, perf = true },
    { "needovať", "need", "uje", "needoval", { "need", "needs", "needed" } },
    { "šetriť", "šetr", "i", "šetril", { "save up", "saves up", "saved up" } },
    { "stretnúť", { "stretnem", "stretneš", "stretne", "stretneme", "stretnete", "stretnú" }, nil, "stretol", { "meet", "meets", "met" }, perf = true, pastF = "stretla", pastPl = "stretli" },
    { "vstávať", "vstáv", "a", "vstával", { "get up", "gets up", "got up" } },
    { "vstať", { "vstanem", "vstaneš", "vstane", "vstaneme", "vstanete", "vstanú" }, nil, "vstal", { "get up", "gets up", "got up" }, perf = true },
    { "požičať", { "požičiam", "požičiaš", "požičia", "požičiame", "požičiate", "požičajú" }, nil, "požičal", { "lend", "lends", "lent" }, perf = true, imp = "požičaj" },
    { "čakať", "čak", "a", "čakal", { "wait", "waits", "waited" } },
    { "ísť", { "idem", "ideš", "ide", "ideme", "idete", "idú" }, nil, "išiel", { "go", "goes", "went" }, pastF = "išla", pastPl = "išli", imp = "choď" },
    { "mať", { "mám", "máš", "má", "máme", "máte", "majú" }, nil, "mal", { "have", "has", "had" } },
    { "dropovať", "drop", "uje", "dropoval", { "drop", "drops", "dropped" } },
    { "pozývať", "pozýv", "a", "pozýval", { "invite", "invites", "invited" } },
    { "pullnúť", { "pullnem", "pullneš", "pullne", "pullneme", "pullnete", "pullnú" }, nil, "pullol", { "pull", "pulls", "pulled" }, perf = true, pastF = "pullla", pastPl = "pullli", imp = "pullni" },
    { "sadnúť", { "sadnem", "sadneš", "sadne", "sadneme", "sadnete", "sadnú" }, nil, "sadol", { "sit down", "sits down", "sat down" }, perf = true, pastF = "sadla", pastPl = "sadli", imp = "sadni" },
    { "musieť", { "musím", "musíš", "musí", "musíme", "musíte", "musia" }, nil, "musel", { "have to", "has to", "had to" } },
    { "dokončiť", "dokonč", "i", "dokončil", { "finish", "finishes", "finished" }, perf = true },
    { "vyjsť", { "vyjdem", "vyjdeš", "vyjde", "vyjdeme", "vyjdete", "vyjdú" }, nil, "vyšiel", { "work out", "works out", "worked out" }, perf = true, pastF = "vyšla", pastPl = "vyšli", skip = {} },
    { "vziať", { "vezmem", "vezmeš", "vezme", "vezmeme", "vezmete", "vezmú" }, nil, "vzal", { "take", "takes", "took" }, perf = true },
}

local ENDINGS = {
    a   = { "ám", "áš", "á", "áme", "áte", "ajú" },
    i   = { "ím", "íš", "í", "íme", "íte", "ia" },
    uje = { "ujem", "uješ", "uje", "ujeme", "ujete", "ujú" },
}

-- English for the six persons
local function presentEN(en, perf, neg)
    local b, s3 = en[1], en[2]
    if perf then
        if neg then
            return { "i won't " .. b, "you won't " .. b, "won't " .. b, "we won't " .. b, "you won't " .. b, "they won't " .. b }
        end
        return { "i'll " .. b, "you'll " .. b, "will " .. b, "we'll " .. b, "you'll " .. b, "they'll " .. b }
    end
    if neg then
        return { "i don't " .. b, "you don't " .. b, "doesn't " .. b, "we don't " .. b, "you don't " .. b, "they don't " .. b }
    end
    return { "i " .. b, "you " .. b, s3, "we " .. b, "you " .. b, "they " .. b }
end

-- Turns a list of verbs (format above) into forms. Also used by
-- Data_skWiki.lua for the verbs taken from Wiktionary.
local function expandVerbs(V, out, info)
-- info: what kind of verb form a single word is: 1..6 = person
-- (1 = I, 3 = he/she/it, 6 = they), "inf", "past", "imp"
local function put(k, v, kind)
    if out[k] == nil then
        out[k] = v
        if kind and not string.find(k, " ") then info[k] = kind end
    end
end

for n = 1, table.getn(V) do
    local v = V[n]
    local inf, pres, cls, past, en = v[1], v[2], v[3], v[4], v[5]
    local forms = pres
    if type(pres) == "string" then
        local e = ENDINGS[cls]
        forms = {}
        for i = 1, 6 do forms[i] = pres .. e[i] end
    end
    local skip = v.skip or {}
    local pos, neg = presentEN(en, v.perf, false), presentEN(en, v.perf, true)
    for i = 1, 6 do
        if not skip[forms[i]] then
            put(forms[i], pos[i], i)
            put("ne" .. forms[i], neg[i], i)
        end
    end
    put(inf, en[1], "inf")
    -- past
    local pf, pp = v.pastF or (past .. "a"), v.pastPl or (past .. "i")
    local ep = en[3]
    put(past, ep, "past"); put(pf, ep, "past"); put(pp, ep, "past")
    put("ne" .. past, "didn't " .. en[1], "past"); put("ne" .. pf, "didn't " .. en[1], "past")
    put("ne" .. pp, "didn't " .. en[1], "past")
    put(past .. " som", "i " .. ep); put(pf .. " som", "i " .. ep); put("som " .. past, "i " .. ep); put("som " .. pf, "i " .. ep)
    put(past .. " si", "you " .. ep); put(pf .. " si", "you " .. ep); put("si " .. past, "you " .. ep); put("si " .. pf, "you " .. ep)
    put(pp .. " sme", "we " .. ep); put("sme " .. pp, "we " .. ep)
    put(pp .. " ste", "you " .. ep); put("ste " .. pp, "you " .. ep)
    -- conditional: "potreboval by som" = "I would need"
    put(past .. " by som", "i would " .. en[1]); put(pf .. " by som", "i would " .. en[1])
    put(past .. " by si", "you would " .. en[1]); put(pf .. " by si", "you would " .. en[1])
    put(past .. " by", "would " .. en[1]); put(pf .. " by", "would " .. en[1])
    put(pp .. " by sme", "we would " .. en[1]); put(pp .. " by ste", "you would " .. en[1])
    put("ne" .. past .. " som", "i didn't " .. en[1]); put("ne" .. pf .. " som", "i didn't " .. en[1])
    put("ne" .. pp .. " sme", "we didn't " .. en[1])
    -- imperative
    local imp = v.imp
    if not imp and cls == "uje" then imp = pres .. "uj" end -- pullovať -> pulluj
    if imp then
        put(imp, en[1], "imp"); put(imp .. "te", en[1], "imp"); put(imp .. "me", "let's " .. en[1], "imp")
        put("ne" .. imp, "don't " .. en[1], "imp"); put("ne" .. imp .. "te", "don't " .. en[1], "imp")
    end
end
end
ChatTranslator.ExpandVerbs = expandVerbs

local out, info = {}, {}
expandVerbs(V, out, info)

ChatTranslator.generated = ChatTranslator.generated or {}
ChatTranslator.generated["sk-en"] = out
-- English past -> base form, for "where you bought" -> "where did you buy"
ChatTranslator.englishBase = ChatTranslator.englishBase or {}
for n = 1, table.getn(V) do
    local en = V[n][5]
    if not string.find(en[3], " ") then ChatTranslator.englishBase[en[3]] = en[1] end
end
ChatTranslator.generatedKinds = ChatTranslator.generatedKinds or {}
ChatTranslator.generatedKinds["sk-en"] = info
