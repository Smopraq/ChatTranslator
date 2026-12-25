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
    -- 0.8.40: "prajem veselé vianoce"
    { "priať", { "prajem", "praješ", "praje", "prajeme", "prajete", "prajú" }, nil, "prial", { "wish", "wishes", "wished" }, imp = "praj" },
    -- 0.8.33: what a mailbox, an addon or an error does; "vypísal som mu" (wrote) stays
    { "vypísať", { "vypíšem", "vypíšeš", "vypíše", "vypíšeme", "vypíšete", "vypíšu" }, nil, "vypísal", { "show", "shows", "showed" }, perf = true },
    { "vypisovať", { "vypisujem", "vypisuješ", "vypisuje", "vypisujeme", "vypisujete", "vypisujú" }, nil, "vypisoval", { "show", "shows", "showed" } },
    -- 0.8.28
    { "vyhrávať", "vyhráv", "a", "vyhrával", { "win", "wins", "won" } },
    { "prehrávať", "prehráv", "a", "prehrával", { "lose", "loses", "lost" } },
    { "umývať", "umýv", "a", "umýval", { "wash", "washes", "washed" } },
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
    { "cítiť", "cít", "i", "cítil", { "feel", "feels", "felt" }, pastF = "cítila", pastPl = "cítili" },
    -- 0.8.3: common verbs that were missing (from the most frequent unknown
    -- past forms in Slovak subtitles, plus game words)
    { "môcť", { "môžem", "môžeš", "môže", "môžeme", "môžete", "môžu" }, nil, "mohol", { "be able to", "is able to", "could" }, pastF = "mohla", pastPl = "mohli" },
    { "zistiť", "zist", "i", "zistil", { "find out", "finds out", "found out" }, perf = true },
    { "vravieť", { "vravím", "vravíš", "vraví", "vravíme", "vravíte", "vravia" }, nil, "vravel", { "say", "says", "said" } },
    { "porozprávať", "porozpráv", "a", "porozprával", { "talk", "talks", "talked" }, perf = true },
    { "rozprávať", "rozpráv", "a", "rozprával", { "talk", "talks", "talked" } },
    { "stať", { "stanem", "staneš", "stane", "staneme", "stanete", "stanú" }, nil, "stal", { "happen", "happens", "happened" }, perf = true },
    { "vyzerať", "vyzer", "a", "vyzeral", { "look", "looks", "looked" } },
    { "páčiť", "páč", "i", "páčil", { "like", "likes", "liked" } },
    { "klamať", { "klamem", "klameš", "klame", "klameme", "klamete", "klamú" }, nil, "klamal", { "lie", "lies", "lied" }, imp = "klam" },
    { "požiadať", "požiad", "a", "požiadal", { "ask", "asks", "asked" }, perf = true },
    { "spýtať", "spýt", "a", "spýtal", { "ask", "asks", "asked" }, perf = true },
    { "opýtať", "opýt", "a", "opýtal", { "ask", "asks", "asked" }, perf = true },
    { "spoznať", "spozn", "a", "spoznal", { "recognize", "recognizes", "recognized" }, perf = true },
    { "chýbať", "chýb", "a", "chýbal", { "miss", "misses", "missed" } },
    { "objaviť", "objav", "i", "objavil", { "discover", "discovers", "discovered" }, perf = true },
    { "podariť", "podar", "i", "podaril", { "manage", "manages", "managed" }, perf = true },
    { "zaujímať", "zaujím", "a", "zaujímal", { "interest", "interests", "interested" } },
    { "premýšľať", "premýšľ", "a", "premýšľal", { "think", "thinks", "thought" } },
    { "rozmýšľať", "rozmýšľ", "a", "rozmýšľal", { "think", "thinks", "thought" } },
    { "zohnať", { "zoženiem", "zoženieš", "zoženie", "zoženieme", "zoženiete", "zoženú" }, nil, "zohnal", { "get", "gets", "got" }, perf = true },
    { "spôsobiť", "spôsob", "i", "spôsobil", { "cause", "causes", "caused" }, perf = true },
    { "udržať", "udrž", "i", "udržal", { "keep", "keeps", "kept" }, perf = true },
    { "súhlasiť", "súhlas", "i", "súhlasil", { "agree", "agrees", "agreed" } },
    { "vyriešiť", "vyrieš", "i", "vyriešil", { "solve", "solves", "solved" }, perf = true },
    { "riešiť", "rieš", "i", "riešil", { "deal with", "deals with", "dealt with" } },
    { "skontrolovať", "skontrol", "uje", "skontroloval", { "check", "checks", "checked" }, perf = true },
    { "kontrolovať", "kontrol", "uje", "kontroloval", { "check", "checks", "checked" } },
    { "stačiť", "stač", "i", "stačil", { "be enough", "is enough", "was enough" } },
    { "priznať", "prizn", "a", "priznal", { "admit", "admits", "admitted" }, perf = true },
    { "nazvať", { "nazvem", "nazveš", "nazve", "nazveme", "nazvete", "nazvú" }, nil, "nazval", { "call", "calls", "called" }, perf = true },
    { "zmiznúť", "zmiz", "nu", "zmizol", { "disappear", "disappears", "disappeared" }, perf = true, pastF = "zmizla", pastPl = "zmizli" },
    { "žiadať", "žiad", "a", "žiadal", { "ask for", "asks for", "asked for" } },
    { "tancovať", "tanc", "uje", "tancoval", { "dance", "dances", "danced" } },
    { "spievať", "spiev", "a", "spieval", { "sing", "sings", "sang" } },
    { "všimnúť", "všim", "nu", "všimol", { "notice", "notices", "noticed" }, perf = true, pastF = "všimla", pastPl = "všimli" },
    { "správať", "správ", "a", "správal", { "behave", "behaves", "behaved" } },
    { "dozvedieť", { "dozviem", "dozvieš", "dozvie", "dozvieme", "dozviete", "dozvedia" }, nil, "dozvedel", { "find out", "finds out", "found out" }, perf = true },
    { "strieľať", "strieľ", "a", "strieľal", { "shoot", "shoots", "shot" } },
    { "poďakovať", "poďak", "uje", "poďakoval", { "thank", "thanks", "thanked" }, perf = true },
    { "ochrániť", "ochrán", "i", "ochránil", { "protect", "protects", "protected" }, perf = true },
    { "chrániť", "chrán", "i", "chránil", { "protect", "protects", "protected" } },
    { "zlomiť", "zlom", "i", "zlomil", { "break", "breaks", "broke" }, perf = true },
    { "podpísať", { "podpíšem", "podpíšeš", "podpíše", "podpíšeme", "podpíšete", "podpíšu" }, nil, "podpísal", { "sign", "signs", "signed" }, perf = true },
    { "kričať", "krič", "i", "kričal", { "shout", "shouts", "shouted" } },
    { "zobudiť", "zobud", "i", "zobudil", { "wake up", "wakes up", "woke up" }, perf = true },
    { "prebudiť", "prebud", "i", "prebudil", { "wake up", "wakes up", "woke up" }, perf = true },
    { "pokaziť", "pokaz", "i", "pokazil", { "break", "breaks", "broke" }, perf = true },
    { "očakávať", "očakáv", "a", "očakával", { "expect", "expects", "expected" } },
    { "zažiť", { "zažijem", "zažiješ", "zažije", "zažijeme", "zažijete", "zažijú" }, nil, "zažil", { "experience", "experiences", "experienced" }, perf = true },
    { "potvrdiť", "potvrd", "i", "potvrdil", { "confirm", "confirms", "confirmed" }, perf = true },
    { "zrušiť", "zruš", "i", "zrušil", { "cancel", "cancels", "cancelled" }, perf = true },
    { "pokúšať", "pokúš", "a", "pokúšal", { "try", "tries", "tried" } },
    { "varovať", "var", "uje", "varoval", { "warn", "warns", "warned" } },
    { "vymyslieť", { "vymyslím", "vymyslíš", "vymyslí", "vymyslíme", "vymyslíte", "vymyslia" }, nil, "vymyslel", { "come up with", "comes up with", "came up with" }, perf = true },
    { "vstúpiť", "vstúp", "i", "vstúpil", { "enter", "enters", "entered" }, perf = true },
    { "vyspať", { "vyspím", "vyspíš", "vyspí", "vyspíme", "vyspíte", "vyspia" }, nil, "vyspal", { "sleep", "sleeps", "slept" }, perf = true },
    { "mýliť", "mýl", "i", "mýlil", { "be wrong", "is wrong", "was wrong" } },
    { "snívať", "snív", "a", "sníval", { "dream", "dreams", "dreamed" } },
    { "naraziť", "naraz", "i", "narazil", { "run into", "runs into", "ran into" }, perf = true },
    { "ukončiť", "ukonč", "i", "ukončil", { "end", "ends", "ended" }, perf = true },
    { "objednať", "objedn", "a", "objednal", { "order", "orders", "ordered" }, perf = true },
    { "vypočuť", { "vypočujem", "vypočuješ", "vypočuje", "vypočujeme", "vypočujete", "vypočujú" }, nil, "vypočul", { "hear", "hears", "heard" }, perf = true },
    { "vystrašiť", "vystraš", "i", "vystrašil", { "scare", "scares", "scared" }, perf = true },
    { "dohodnúť", "dohod", "nu", "dohodol", { "agree", "agrees", "agreed" }, perf = true, pastF = "dohodla", pastPl = "dohodli" },
    { "priviesť", { "privediem", "privedieš", "privedie", "privedieme", "privediete", "privedú" }, nil, "priviedol", { "bring", "brings", "brought" }, perf = true, pastF = "priviedla", pastPl = "priviedli" },
    { "priniesť", { "prinesiem", "prinesieš", "prinesie", "prinesieme", "prinesiete", "prinesú" }, nil, "priniesol", { "bring", "brings", "brought" }, perf = true, imp = "prines", pastF = "priniesla", pastPl = "priniesli" },
    { "doniesť", { "donesiem", "donesieš", "donesie", "donesieme", "donesiete", "donesú" }, nil, "doniesol", { "bring", "brings", "brought" }, perf = true, imp = "dones", pastF = "doniesla", pastPl = "doniesli" },
    { "odniesť", { "odnesiem", "odnesieš", "odnesie", "odnesieme", "odnesiete", "odnesú" }, nil, "odniesol", { "take", "takes", "took" }, perf = true, imp = "odnes", pastF = "odniesla", pastPl = "odniesli" },
    { "niesť", { "nesiem", "nesieš", "nesie", "nesieme", "nesiete", "nesú" }, nil, "niesol", { "carry", "carries", "carried" }, pastF = "niesla", pastPl = "niesli" },
    { "nosiť", "nos", "i", "nosil", { "carry", "carries", "carried" } },
    { "zahrať", { "zahrám", "zahráš", "zahrá", "zahráme", "zahráte", "zahrajú" }, nil, "zahral", { "play", "plays", "played" }, perf = true, imp = "zahraj" },
    { "slúžiť", "slúž", "i", "slúžil", { "serve", "serves", "served" } },
    { "vydržať", "vydrž", "i", "vydržal", { "last", "lasts", "lasted" }, perf = true },
    { "zabrániť", "zabrán", "i", "zabránil", { "prevent", "prevents", "prevented" }, perf = true },
    { "smiať", { "smejem", "smeješ", "smeje", "smejeme", "smejete", "smejú" }, nil, "smial", { "laugh", "laughs", "laughed" } },
    { "otočiť", "otoč", "i", "otočil", { "turn", "turns", "turned" }, perf = true, imp = "otoč" },
    { "spustiť", "spust", "i", "spustil", { "start", "starts", "started" }, perf = true },
    { "oznámiť", "oznám", "i", "oznámil", { "announce", "announces", "announced" }, perf = true },
    { "presťahovať", "presťah", "uje", "presťahoval", { "move", "moves", "moved" }, perf = true },
    { "prijať", { "prijmem", "prijmeš", "prijme", "prijmeme", "prijmete", "prijmú" }, nil, "prijal", { "accept", "accepts", "accepted" }, perf = true, imp = "prijmi" },
    { "študovať", "štud", "uje", "študoval", { "study", "studies", "studied" } },
    { "plánovať", "plán", "uje", "plánoval", { "plan", "plans", "planned" } },
    { "prechádzať", "prechádz", "a", "prechádzal", { "go through", "goes through", "went through" } },
    { "zaslúžiť", "zaslúž", "i", "zaslúžil", { "deserve", "deserves", "deserved" }, perf = true },
    { "spomínať", "spomín", "a", "spomínal", { "mention", "mentions", "mentioned" } },
    { "spomenúť", { "spomeniem", "spomenieš", "spomenie", "spomenieme", "spomeniete", "spomenú" }, nil, "spomenul", { "mention", "mentions", "mentioned" }, perf = true },
    { "trafiť", "traf", "i", "trafil", { "hit", "hits", "hit" }, perf = true },
    { "vybaviť", "vybav", "i", "vybavil", { "sort out", "sorts out", "sorted out" }, perf = true },
    { "nasledovať", "nasled", "uje", "nasledoval", { "follow", "follows", "followed" }, imp = "nasleduj" },
    { "zraniť", "zran", "i", "zranil", { "hurt", "hurts", "hurt" }, perf = true },
    { "zaútočiť", "zaútoč", "i", "zaútočil", { "attack", "attacks", "attacked" }, perf = true },
    { "útočiť", "útoč", "i", "útočil", { "attack", "attacks", "attacked" } },
    { "odstrániť", "odstrán", "i", "odstránil", { "remove", "removes", "removed" }, perf = true },
    { "vypiť", { "vypijem", "vypiješ", "vypije", "vypijeme", "vypijete", "vypijú" }, nil, "vypil", { "drink", "drinks", "drank" }, perf = true },
    { "zložiť", "zlož", "i", "zložil", { "put down", "puts down", "put down" }, perf = true },
    { "skrývať", "skrýv", "a", "skrýval", { "hide", "hides", "hid" } },
    { "skryť", { "skryjem", "skryješ", "skryje", "skryjeme", "skryjete", "skryjú" }, nil, "skryl", { "hide", "hides", "hid" }, perf = true },
    { "schovať", "schov", "a", "schoval", { "hide", "hides", "hid" }, perf = true },
    { "zlyhať", "zlyh", "a", "zlyhal", { "fail", "fails", "failed" }, perf = true },
    { "jazdiť", "jazd", "i", "jazdil", { "ride", "rides", "rode" } },
    { "doraziť", "doraz", "i", "dorazil", { "arrive", "arrives", "arrived" }, perf = true },
    { "zanechať", "zanech", "a", "zanechal", { "leave", "leaves", "left" }, perf = true },
    { "zmeškať", "zmešk", "a", "zmeškal", { "miss", "misses", "missed" }, perf = true },
    { "zoznámiť", "zoznám", "i", "zoznámil", { "meet", "meets", "met" }, perf = true },
    { "obetovať", "obet", "uje", "obetoval", { "sacrifice", "sacrifices", "sacrificed" } },
    { "oklamať", { "oklamem", "oklameš", "oklame", "oklameme", "oklamete", "oklamú" }, nil, "oklamal", { "trick", "tricks", "tricked" }, perf = true },
    { "vykonať", "vykon", "a", "vykonal", { "carry out", "carries out", "carried out" }, perf = true },
    { "obrátiť", "obrát", "i", "obrátil", { "turn", "turns", "turned" }, perf = true },
    { "sklamať", { "sklamem", "sklameš", "sklame", "sklameme", "sklamete", "sklamú" }, nil, "sklamal", { "let down", "lets down", "let down" }, perf = true },
    { "prekvapiť", "prekvap", "i", "prekvapil", { "surprise", "surprises", "surprised" }, perf = true },
    { "pripojiť", "pripoj", "i", "pripojil", { "connect", "connects", "connected" }, perf = true },
    { "odpojiť", "odpoj", "i", "odpojil", { "disconnect", "disconnects", "disconnected" }, perf = true },
    { "odpustiť", "odpust", "i", "odpustil", { "forgive", "forgives", "forgave" }, perf = true, imp = "odpusť" },
    { "zjesť", { "zjem", "zješ", "zje", "zjeme", "zjete", "zjedia" }, nil, "zjedol", { "eat", "eats", "ate" }, perf = true, pastF = "zjedla", pastPl = "zjedli" },
    { "založiť", "založ", "i", "založil", { "found", "founds", "founded" }, perf = true },
    { "záležať", "zálež", "i", "záležal", { "matter", "matters", "mattered" } },
    { "prekonať", "prekon", "a", "prekonal", { "beat", "beats", "beat" }, perf = true },
    { "vracať", "vrac", "a", "vracal", { "come back", "comes back", "came back" } },
    { "vyčistiť", "vyčist", "i", "vyčistil", { "clean", "cleans", "cleaned" }, perf = true },
    { "čistiť", "čist", "i", "čistil", { "clean", "cleans", "cleaned" } },
    { "odchádzať", "odcház", "a", "odchádzal", { "leave", "leaves", "left" } },
    { "plakať", { "plačem", "plačeš", "plače", "plačeme", "plačete", "plačú" }, nil, "plakal", { "cry", "cries", "cried" } },
    { "porušiť", "poruš", "i", "porušil", { "break", "breaks", "broke" }, perf = true },
    { "dosiahnuť", { "dosiahnem", "dosiahneš", "dosiahne", "dosiahneme", "dosiahnete", "dosiahnu" }, nil, "dosiahol", { "reach", "reaches", "reached" }, perf = true, pastF = "dosiahla", pastPl = "dosiahli" },
    { "ignorovať", "ignor", "uje", "ignoroval", { "ignore", "ignores", "ignored" } },
    { "plávať", "pláv", "a", "plával", { "swim", "swims", "swam" } },
    { "vystreliť", "vystrel", "i", "vystrelil", { "shoot", "shoots", "shot" }, perf = true },
    { "poprosiť", "popros", "i", "poprosil", { "ask", "asks", "asked" }, perf = true },
    { "prosiť", "pros", "i", "prosil", { "ask", "asks", "asked" } },
    { "trénovať", "trén", "uje", "trénoval", { "train", "trains", "trained" } },
    { "považovať", "považ", "uje", "považoval", { "consider", "considers", "considered" } },
    { "odložiť", "odlož", "i", "odložil", { "put off", "puts off", "put off" }, perf = true },
    { "užívať", "užív", "a", "užíval", { "enjoy", "enjoys", "enjoyed" } },
    { "užiť", { "užijem", "užiješ", "užije", "užijeme", "užijete", "užijú" }, nil, "užil", { "enjoy", "enjoys", "enjoyed" }, perf = true, imp = "uži" },
    { "tráviť", "tráv", "i", "trávil", { "spend", "spends", "spent" } },
    { "stráviť", "stráv", "i", "strávil", { "spend", "spends", "spent" }, perf = true },
    { "vložiť", "vlož", "i", "vložil", { "put in", "puts in", "put in" }, perf = true },
    { "opakovať", "opak", "uje", "opakoval", { "repeat", "repeats", "repeated" } },
    { "zvyknúť", { "zvyknem", "zvykneš", "zvykne", "zvykneme", "zvyknete", "zvyknú" }, nil, "zvykol", { "get used to", "gets used to", "got used to" }, perf = true, pastF = "zvykla", pastPl = "zvykli" },
    { "viesť", { "vediem", "vedieš", "vedie", "vedieme", "vediete", "vedú" }, nil, "viedol", { "lead", "leads", "led" }, pastF = "viedla", pastPl = "viedli" },
    { "ponúknuť", { "ponúknem", "ponúkneš", "ponúkne", "ponúkneme", "ponúknete", "ponúknu" }, nil, "ponúkol", { "offer", "offers", "offered" }, perf = true, pastF = "ponúkla", pastPl = "ponúkli" },
    { "odovzdať", "odovzd", "a", "odovzdal", { "hand in", "hands in", "handed in" }, perf = true },
    { "odmietnuť", { "odmietnem", "odmietneš", "odmietne", "odmietneme", "odmietnete", "odmietnu" }, nil, "odmietol", { "refuse", "refuses", "refused" }, perf = true, pastF = "odmietla", pastPl = "odmietli" },
    { "dotknúť", { "dotknem", "dotkneš", "dotkne", "dotkneme", "dotknete", "dotknú" }, nil, "dotkol", { "touch", "touches", "touched" }, perf = true, pastF = "dotkla", pastPl = "dotkli" },
    { "zbaliť", "zbal", "i", "zbalil", { "pack", "packs", "packed" }, perf = true },
    { "overiť", "over", "i", "overil", { "check", "checks", "checked" }, perf = true },
    { "rozlúčiť", "rozlúč", "i", "rozlúčil", { "say goodbye", "says goodbye", "said goodbye" }, perf = true },
    { "vynechať", "vynech", "a", "vynechal", { "skip", "skips", "skipped" }, perf = true },
    { "naháňať", "naháň", "a", "naháňal", { "chase", "chases", "chased" } },
    { "zbadať", "zbad", "a", "zbadal", { "spot", "spots", "spotted" }, perf = true },
    { "vymazať", { "vymažem", "vymažeš", "vymaže", "vymažeme", "vymažete", "vymažú" }, nil, "vymazal", { "delete", "deletes", "deleted" }, perf = true },
    { "zbierať", "zbier", "a", "zbieral", { "collect", "collects", "collected" } },
    { "nazbierať", "nazbier", "a", "nazbieral", { "gather", "gathers", "gathered" }, perf = true },
    { "pozbierať", "pozbier", "a", "pozbieral", { "collect", "collects", "collected" }, perf = true },
    { "rybáriť", "rybár", "i", "rybáril", { "fish", "fishes", "fished" } },
    { "chytiť", "chyt", "i", "chytil", { "catch", "catches", "caught" }, perf = true },
    { "prihlásiť", "prihlás", "i", "prihlásil", { "log in", "logs in", "logged in" }, perf = true },
    { "odhlásiť", "odhlás", "i", "odhlásil", { "log out", "logs out", "logged out" }, perf = true },
    { "zachrániť", "zachrán", "i", "zachránil", { "save", "saves", "saved" }, perf = true },
    { "poraziť", "poraz", "i", "porazil", { "defeat", "defeats", "defeated" }, perf = true },
    { "vyrobiť", "vyrob", "i", "vyrobil", { "make", "makes", "made" }, perf = true },
    { "craftiť", "craft", "i", "craftil", { "craft", "crafts", "crafted" } },
    { "lootnúť", { "lootnem", "lootneš", "lootne", "lootneme", "lootnete", "lootnú" }, nil, "lootol", { "loot", "loots", "looted" }, perf = true, pastF = "lootla", pastPl = "lootli" },
    { "lootovať", "loot", "uje", "lootoval", { "loot", "loots", "looted" } },
    { "prejsť", { "prejdem", "prejdeš", "prejde", "prejdeme", "prejdete", "prejdú" }, nil, "prešiel", { "go through", "goes through", "went through" }, perf = true, pastF = "prešla", pastPl = "prešli" },
    { "vrátiť", "vrát", "i", "vrátil", { "return", "returns", "returned" }, perf = true },
    { "učiť", "uč", "i", "učil", { "teach", "teaches", "taught" } },
    { "naučiť", "nauč", "i", "naučil", { "teach", "teaches", "taught" }, perf = true },
    { "stratiť", "strat", "i", "stratil", { "lose", "loses", "lost" }, perf = true },
    { "obliecť", { "oblečiem", "oblečieš", "oblečie", "oblečieme", "oblečiete", "oblečú" }, nil, "obliekol", { "put on", "puts on", "put on" }, perf = true, pastF = "obliekla", pastPl = "obliekli" },
    { "vyskúšať", "vyskúš", "a", "vyskúšal", { "try", "tries", "tried" }, perf = true },
    { "skúšať", "skúš", "a", "skúšal", { "try", "tries", "tried" } },
    { "vylepšiť", "vylepš", "i", "vylepšil", { "upgrade", "upgrades", "upgraded" }, perf = true },
    { "opraviť", "oprav", "i", "opravil", { "repair", "repairs", "repaired" }, perf = true },
    { "vymeniť", "vymen", "i", "vymenil", { "swap", "swaps", "swapped" }, perf = true },
    { "pustiť", "pust", "i", "pustil", { "let go", "lets go", "let go" }, perf = true },
    { "utiecť", { "utečiem", "utečieš", "utečie", "utečieme", "utečiete", "utečú" }, nil, "utiekol", { "run away", "runs away", "ran away" }, perf = true, pastF = "utiekla", pastPl = "utiekli" },
    { "zastaviť", "zastav", "i", "zastavil", { "stop", "stops", "stopped" }, perf = true },
    { "spadnúť", { "spadnem", "spadneš", "spadne", "spadneme", "spadnete", "spadnú" }, nil, "spadol", { "fall", "falls", "fell" }, perf = true, pastF = "spadla", pastPl = "spadli" },
    { "zaspať", { "zaspím", "zaspíš", "zaspí", "zaspíme", "zaspíte", "zaspia" }, nil, "zaspal", { "fall asleep", "falls asleep", "fell asleep" }, perf = true },
    { "kúpiť", "kúp", "i", "kúpil", { "buy", "buys", "bought" }, perf = true, imp = "kúp" },
    { "predávať", "predáv", "a", "predával", { "sell", "sells", "sold" } },
    { "kupovať", "kup", "uje", "kupoval", { "buy", "buys", "bought" } },
    { "pomyslieť", { "pomyslím", "pomyslíš", "pomyslí", "pomyslíme", "pomyslíte", "pomyslia" }, nil, "pomyslel", { "think", "thinks", "thought" }, perf = true },
    { "myslieť", { "myslím", "myslíš", "myslí", "myslíme", "myslíte", "myslia" }, nil, "myslel", { "think", "thinks", "thought" } },
    -- 0.9.0: game loanwords (tools/extra/mkloan.py; not in Wiktionary)
    { "chcípnuť", { "chcípnem", "chcípneš", "chcípne", "chcípneme", "chcípnete", "chcípnu" }, nil, "chcípol", {"croak","croaks","croaked"}, perf = true, pastF = "chcípla", pastPl = "chcípli", imp = "chcípni" },
    { "healnúť", { "healnem", "healneš", "healne", "healneme", "healnete", "healnú" }, nil, "healol", {"heal","heals","healed"}, perf = true, pastF = "healla", pastPl = "healli", imp = "healni" },
    { "buffnúť", { "buffnem", "buffneš", "buffne", "buffneme", "buffnete", "buffnú" }, nil, "buffol", {"buff","buffs","buffed"}, perf = true, pastF = "buffla", pastPl = "buffli", imp = "buffni" },
    { "rollnúť", { "rollnem", "rollneš", "rollne", "rollneme", "rollnete", "rollnú" }, nil, "rollol", {"roll","rolls","rolled"}, perf = true, pastF = "rollla", pastPl = "rollli", imp = "rollni" },
    { "dispelnúť", { "dispelnem", "dispelneš", "dispelne", "dispelneme", "dispelnete", "dispelnú" }, nil, "dispelol", {"dispel","dispels","dispelled"}, perf = true, pastF = "dispella", pastPl = "dispelli", imp = "dispelni" },
    { "dispellnúť", { "dispellnem", "dispellneš", "dispellne", "dispellneme", "dispellnete", "dispellnú" }, nil, "dispellol", {"dispel","dispels","dispelled"}, perf = true, pastF = "dispellla", pastPl = "dispellli", imp = "dispellni" },
    { "invnúť", { "invnem", "invneš", "invne", "invneme", "invnete", "invnú" }, nil, "invol", {"invite","invites","invited"}, perf = true, pastF = "invla", pastPl = "invli", imp = "invni" },
    { "invitnúť", { "invitnem", "invitneš", "invitne", "invitneme", "invitnete", "invitnú" }, nil, "invitol", {"invite","invites","invited"}, perf = true, pastF = "invitla", pastPl = "invitli", imp = "invitni" },
    { "resnúť", { "resnem", "resneš", "resne", "resneme", "resnete", "resnú" }, nil, "resol", {"res","reses","resed"}, perf = true, pastF = "resla", pastPl = "resli", imp = "resni" },
    { "ressnúť", { "ressnem", "ressneš", "ressne", "ressneme", "ressnete", "ressnú" }, nil, "ressol", {"res","reses","resed"}, perf = true, pastF = "ressla", pastPl = "ressli", imp = "ressni" },
    { "summnúť", { "summnem", "summneš", "summne", "summneme", "summnete", "summnú" }, nil, "summol", {"summon","summons","summoned"}, perf = true, pastF = "summla", pastPl = "summli", imp = "summni" },
    { "sumnúť", { "sumnem", "sumneš", "sumne", "sumneme", "sumnete", "sumnú" }, nil, "sumol", {"summon","summons","summoned"}, perf = true, pastF = "sumla", pastPl = "sumli", imp = "sumni" },
    { "portnúť", { "portnem", "portneš", "portne", "portneme", "portnete", "portnú" }, nil, "portol", {"port","ports","ported"}, perf = true, pastF = "portla", pastPl = "portli", imp = "portni" },
    { "tradnúť", { "tradnem", "tradneš", "tradne", "tradneme", "tradnete", "tradnú" }, nil, "tradol", {"trade","trades","traded"}, perf = true, pastF = "tradla", pastPl = "tradli", imp = "tradni" },
    { "tauntnúť", { "tauntnem", "tauntneš", "tauntne", "tauntneme", "tauntnete", "tauntnú" }, nil, "tauntol", {"taunt","taunts","taunted"}, perf = true, pastF = "tauntla", pastPl = "tauntli", imp = "tauntni" },
    { "relognúť", { "relognem", "relogneš", "relogne", "relogneme", "relognete", "relognú" }, nil, "relogol", {"relog","relogs","relogged"}, perf = true, pastF = "relogla", pastPl = "relogli", imp = "relogni" },
    { "critnúť", { "critnem", "critneš", "critne", "critneme", "critnete", "critnú" }, nil, "critol", {"crit","crits","critted"}, perf = true, pastF = "critla", pastPl = "critli", imp = "critni" },
    { "oneshotnúť", { "oneshotnem", "oneshotneš", "oneshotne", "oneshotneme", "oneshotnete", "oneshotnú" }, nil, "oneshotol", {"one-shot","one-shots","one-shotted"}, perf = true, pastF = "oneshotla", pastPl = "oneshotli", imp = "oneshotni" },
    { "wipnúť", { "wipnem", "wipneš", "wipne", "wipneme", "wipnete", "wipnú" }, nil, "wipol", {"wipe","wipes","wiped"}, perf = true, pastF = "wipla", pastPl = "wipli", imp = "wipni" },
    { "drinknúť", { "drinknem", "drinkneš", "drinkne", "drinkneme", "drinknete", "drinknú" }, nil, "drinkol", {"drink","drinks","drank"}, perf = true, pastF = "drinkla", pastPl = "drinkli", imp = "drinkni" },
    { "rebuffnúť", { "rebuffnem", "rebuffneš", "rebuffne", "rebuffneme", "rebuffnete", "rebuffnú" }, nil, "rebuffol", {"rebuff","rebuffs","rebuffed"}, perf = true, pastF = "rebuffla", pastPl = "rebuffli", imp = "rebuffni" },
    { "tanknúť", { "tanknem", "tankneš", "tankne", "tankneme", "tanknete", "tanknú" }, nil, "tankol", {"tank","tanks","tanked"}, perf = true, pastF = "tankla", pastPl = "tankli", imp = "tankni" },
    { "kicknúť", { "kicknem", "kickneš", "kickne", "kickneme", "kicknete", "kicknú" }, nil, "kickol", {"kick","kicks","kicked"}, perf = true, pastF = "kickla", pastPl = "kickli", imp = "kickni" },
    { "stunnúť", { "stunnem", "stunneš", "stunne", "stunneme", "stunnete", "stunnú" }, nil, "stunol", {"stun","stuns","stunned"}, perf = true, pastF = "stunla", pastPl = "stunli", imp = "stunni" },
    { "fearnúť", { "fearnem", "fearneš", "fearne", "fearneme", "fearnete", "fearnú" }, nil, "fearol", {"fear","fears","feared"}, perf = true, pastF = "fearla", pastPl = "fearli", imp = "fearni" },
    { "sheepnúť", { "sheepnem", "sheepneš", "sheepne", "sheepneme", "sheepnete", "sheepnú" }, nil, "sheepol", {"sheep","sheeps","sheeped"}, perf = true, pastF = "sheepla", pastPl = "sheepli", imp = "sheepni" },
    { "dcnúť", { "dcnem", "dcneš", "dcne", "dcneme", "dcnete", "dcnú" }, nil, "dcol", {"disconnect","disconnects","disconnected"}, perf = true, pastF = "dcla", pastPl = "dcli", imp = "dcni" },
    { "lagovať", { "lagujem", "laguješ", "laguje", "lagujeme", "lagujete", "lagujú" }, nil, "lagoval", {"lag","lags","lagged"}, pastF = "lagovala", pastPl = "lagovali", imp = "laguj" },
    { "grindovať", { "grindujem", "grinduješ", "grinduje", "grindujeme", "grindujete", "grindujú" }, nil, "grindoval", {"grind","grinds","grinded"}, pastF = "grindovala", pastPl = "grindovali", imp = "grinduj" },
    { "kitovať", { "kitujem", "kituješ", "kituje", "kitujeme", "kitujete", "kitujú" }, nil, "kitoval", {"kite","kites","kited"}, pastF = "kitovala", pastPl = "kitovali", imp = "kituj" },
    { "tradovať", { "tradujem", "traduješ", "traduje", "tradujeme", "tradujete", "tradujú" }, nil, "tradoval", {"trade","trades","traded"}, pastF = "tradovala", pastPl = "tradovali", imp = "traduj" },
    { "invitovať", { "invitujem", "invituješ", "invituje", "invitujeme", "invitujete", "invitujú" }, nil, "invitoval", {"invite","invites","invited"}, pastF = "invitovala", pastPl = "invitovali", imp = "invituj" },
    { "resovať", { "resujem", "resuješ", "resuje", "resujeme", "resujete", "resujú" }, nil, "resoval", {"res","reses","resed"}, pastF = "resovala", pastPl = "resovali", imp = "resuj" },
    { "dispelovať", { "dispelujem", "dispeluješ", "dispeluje", "dispelujeme", "dispelujete", "dispelujú" }, nil, "dispeloval", {"dispel","dispels","dispelled"}, pastF = "dispelovala", pastPl = "dispelovali", imp = "dispeluj" },
    { "tauntovať", { "tauntujem", "tauntuješ", "tauntuje", "tauntujeme", "tauntujete", "tauntujú" }, nil, "tauntoval", {"taunt","taunts","taunted"}, pastF = "tauntovala", pastPl = "tauntovali", imp = "tauntuj" },
    { "wipovať", { "wipujem", "wipuješ", "wipuje", "wipujeme", "wipujete", "wipujú" }, nil, "wipoval", {"wipe","wipes","wiped"}, pastF = "wipovala", pastPl = "wipovali", imp = "wipuj" },
    { "stunovať", { "stunujem", "stunuješ", "stunuje", "stunujeme", "stunujete", "stunujú" }, nil, "stunoval", {"stun","stuns","stunned"}, pastF = "stunovala", pastPl = "stunovali", imp = "stunuj" },
    { "relogovať", { "relogujem", "reloguješ", "reloguje", "relogujeme", "relogujete", "relogujú" }, nil, "relogoval", {"relog","relogs","relogged"}, pastF = "relogovala", pastPl = "relogovali", imp = "reloguj" },
    { "grindiť", { "grindím", "grindíš", "grindí", "grindíme", "grindíte", "grindia" }, nil, "grindil", {"grind","grinds","grinded"}, pastF = "grindila", pastPl = "grindili", imp = "grind" },
    { "questiť", { "questím", "questíš", "questí", "questíme", "questíte", "questia" }, nil, "questil", {"quest","quests","quested"}, pastF = "questila", pastPl = "questili", imp = "quest" },
    { "leveliť", { "levelím", "levelíš", "levelí", "levelíme", "levelíte", "levelia" }, nil, "levelil", {"level","levels","leveled"}, pastF = "levelila", pastPl = "levelili", imp = "level" },
    { "lvliť", { "lvlím", "lvlíš", "lvlí", "lvlíme", "lvlíte", "lvlia" }, nil, "lvlil", {"level","levels","leveled"}, pastF = "lvlila", pastPl = "lvlili", imp = "lvl" },
}

local ENDINGS = {
    a   = { "ám", "áš", "á", "áme", "áte", "ajú" },
    i   = { "ím", "íš", "í", "íme", "íte", "ia" },
    uje = { "ujem", "uješ", "uje", "ujeme", "ujete", "ujú" },
    nu  = { "nem", "neš", "ne", "neme", "nete", "nú" },      -- zmiz -> zmiznem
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
ChatTranslator.pastImpf = ChatTranslator.pastImpf or {}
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
        if forms and not skip[forms[i]] then    -- forms = false: past only (niesť)
            put(forms[i], pos[i], i)
            put("ne" .. forms[i], neg[i], i)
        end
    end
    -- Czech spoken forms: "píšu" for "píši", "píšou" for "píší" (a Slovak
    -- "I" form always ends in -m, so only Czech lists reach this)
    if type(forms) == "table" and string.find(forms[1], "i$") and not string.find(forms[1], "m$") then
        local f1 = string.sub(forms[1], 1, -2) .. "u"
        put(f1, pos[1], 1); put("ne" .. f1, neg[1], 1)
        if string.sub(forms[6], -2) == "\195\173" then        -- í
            local f6 = string.sub(forms[6], 1, -3) .. "ou"
            put(f6, pos[6], 6); put("ne" .. f6, neg[6], 6)
        end
    end
    -- 0.8.5: past forms of an imperfective verb ("robil" was doing all day)
    if not v.perf and not v.aspectUnknown and past then
        local A = ChatTranslator.pastImpf
        local pf0, pp0 = v.pastF or (past .. "a"), v.pastPl or (past .. "i")
        for _, f in ipairs({ past, pf0, pp0 }) do A[ChatTranslator.lower(ChatTranslator.stripAccents(f))] = en[1] end
    end
    put(inf, en[1], "inf")
    -- past
    local pf, pp = v.pastF or (past .. "a"), v.pastPl or (past .. "i")
    local ep = en[3]
    put(past, ep, "past"); put(pf, ep, "past"); put(pp, ep, "past")
    put("ne" .. past, "didn't " .. en[1], "past"); put("ne" .. pf, "didn't " .. en[1], "past")
    -- 0.8.6: neuter past (stalo sa, išlo to, Czech bylo, šlo)
    if string.sub(pf, -1) == "a" then
        local pn = string.sub(pf, 1, -2) .. "o"
        put(pn, ep, "past"); put("ne" .. pn, "didn't " .. en[1], "past")
    end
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
    -- 0.8.29: and "you didn't", and with the helper word first
    put("ne" .. past .. " si", "you didn't " .. en[1]); put("ne" .. pf .. " si", "you didn't " .. en[1])
    put("ne" .. pp .. " ste", "you didn't " .. en[1])
    -- imperative
    local imp = v.imp
    if not imp and cls == "uje" then imp = pres .. "uj" end -- pullovať -> pulluj
    -- 0.8.41: -ať verbs: počúvať -> počúvaj, pozerať -> pozeraj
    if not imp and cls == "a" and type(pres) == "string" then imp = pres .. "aj" end
    -- -iť verbs: čistiť -> čisť / čisti, robiť -> rob (t d n l soften)
    local imp2
    if not imp and cls == "i" and type(pres) == "string" then
        local soft = { t = "ť", d = "ď", n = "ň", l = "ľ" }
        local last = string.sub(pres, -1)
        imp = soft[last] and (string.sub(pres, 1, -2) .. soft[last]) or pres
        -- two consonants at the end: also -i (čisti, čistime, čistite)
        if string.find(pres, "[bcdfghjklmnpqrstvwxz][bcdfghjklmnpqrstvwxz]$")
           and not string.find(pres, "[aeiouy]$") then
            imp2 = pres .. "i"
        end
    end
    if imp2 then
        put(imp2, en[1], "imp"); put(imp2 .. "te", en[1], "imp"); put(imp2 .. "me", "let's " .. en[1], "imp")
        -- (čistite / čistime: the same as čistíte / čistíme without accents)
        put("ne" .. imp2, "don't " .. en[1], "imp")
    end
    if imp then
        put(imp, en[1], "imp"); put(imp .. "te", en[1], "imp"); put(imp .. "me", "let's " .. en[1], "imp")
        put("ne" .. imp, "don't " .. en[1], "imp"); put("ne" .. imp .. "te", "don't " .. en[1], "imp")
    end
end
end
ChatTranslator.ExpandVerbs = expandVerbs

-- 0.8.34: gamer slang verbs, English word + Slovak / Czech ending (tools/slang).
-- "stem|types|English|past|-ing"; types: n = -núť / -nout, u = -ovať / -ovat,
-- i = -iť / -it, p = always perfective (vyexpím = I'll level up)
ChatTranslator.slangVerbs = {
    "exp|i|level|leveled|leveling",
    "naexp|ip|level up|leveled up|leveling up",
    "vyexp|ip|level up|leveled up|leveling up",
    "doexp|ip|finish leveling|finished leveling|finishing leveling",
    "lvl|u|level|leveled|leveling",
    "raid|iu|raid|raided|raiding",
    "zaraid|iup|raid|raided|raiding",
    "cast|inu|cast|cast|casting",
    "kást|i|cast|cast|casting",
    "decurs|nu|decurse|decursed|decursing",
    "silenc|nu|silence|silenced|silencing",
    "ovc|u|sheep|sheeped|sheeping",
    "sheep|u|sheep|sheeped|sheeping",
    "kick|u|kick|kicked|kicking",
    "stack|nu|stack|stacked|stacking",
    "nastack|up|stack|stacked|stacking",
    "spaw|n|spawn|spawned|spawning",
    "spawn|u|spawn|spawned|spawning",
    "respaw|n|respawn|respawned|respawning",
    "respawn|u|respawn|respawned|respawning",
    "dmg|u|damage|damaged|damaging",
    "dpsk|u|dps|dpsed|dpsing",
    "plošn|i|AoE|AoEd|AoEing",
    "enrag|n|enrage|enraged|enraging",
    "charg|nu|charge|charged|charging",
    "hit|nu|hit|hit|hitting",
    "resist|nu|resist|resisted|resisting",
    "reset|n|reset|reset|resetting",
    "vyreset|nup|reset|reset|resetting",
    "bugg|n|bug out|bugged out|bugging out",
    "bug|nu|bug out|bugged out|bugging out",
    "equip|n|equip|equipped|equipping",
    "gem|u|gem|gemmed|gemming",
    "socket|u|socket|socketed|socketing",
    "enchant|niu|enchant|enchanted|enchanting",
    "skill|u|skill up|skilled up|skilling up",
    "vyskill|up|skill up|skilled up|skilling up",
    "kill|nu|kill|killed|killing",
    "pokill|up|kill|killed|killing",
    "shackl|nu|shackle|shackled|shackling",
    "growl|nu|growl|growled|growling",
    "aggr|nu|aggro|aggroed|aggroing",
    "agr|nu|aggro|aggroed|aggroing",
    "naaggr|up|aggro|aggroed|aggroing",
    "naagr|up|aggro|aggroed|aggroing",
    "rush|nu|rush|rushed|rushing",
    "feed|u|feed|fed|feeding",
    "gank|nu|gank|ganked|ganking",
    "pick|n|pick|picked|picking",
    "afk|u|afk|afked|afking",
    "ban|nu|ban|banned|banning",
    "zaban|up|ban|banned|banning",
    "nerf|nu|nerf|nerfed|nerfing",
    "cheat|u|cheat|cheated|cheating",
    "log|nu|log in|logged in|logging in",
    "nalog|up|log in|logged in|logging in",
    "odlog|up|log out|logged out|logging out",
    "prelog|n|relog|relogged|relogging",
    "přelog|n|relog|relogged|relogging",
    "switch|nu|switch|switched|switching",
    "roleplay|u|roleplay|roleplayed|roleplaying",
    "progres|u|progress|progressed|progressing",
    "progress|u|progress|progressed|progressing",
    "fajt|i|fight|fought|fighting",
    "hotk|u|put HoTs on|put HoTs on|putting HoTs on",
    "troll|u|troll|trolled|trolling",
    "trol|u|troll|trolled|trolling",
    "tag|n|tag|tagged|tagging",
    "lasthit|u|last-hit|last-hit|last-hitting",
    "ping|nu|ping|pinged|pinging",
    "drop|n|drop|dropped|dropping",
    "bind|n|bind|bound|binding",
    "link|nu|link|linked|linking",
    "join|nu|join|joined|joining",
    "joinn|n|join|joined|joining",
    "whisp|n|whisper|whispered|whispering",
    "whisper|u|whisper|whispered|whispering",
    "wisp|n|whisper|whispered|whispering",
    "skip|nu|skip|skipped|skipping",
    "sell|n|sell|sold|selling",
    "inspect|nu|inspect|inspected|inspecting",
    "delet|n|delete|deleted|deleting",
    "craft|n|craft|crafted|crafting",
    "interrupt|nu|interrupt|interrupted|interrupting",
    "root|n|root|rooted|rooting",
    "slow|n|slow|slowed|slowing",
    "sap|n|sap|sapped|sapping",
    "assist|nu|assist|assisted|assisting",
    "summon|n|summon|summoned|summoning",
    "mount|n|mount up|mounted up|mounting up",
    "dismount|n|dismount|dismounted|dismounting",
    "grup|n|group up|grouped up|grouping up",
    "regrup|n|regroup|regrouped|regrouping",
    "zerg|nu|zerg|zerged|zerging",
    "sol|nu|solo|soloed|soloing",
    "duel|nu|duel|dueled|dueling",
}
-- turns them into rows of V. cz = Czech endings
function ChatTranslator.SlangRows(V, cz)
    local function add(row) table.insert(V, row) end
    for i = 1, table.getn(ChatTranslator.slangVerbs) do
        local _, _, r, ty, b, pt = string.find(ChatTranslator.slangVerbs[i], "^(.-)|(.-)|(.-)|(.-)|")
        -- log in -> logs in, rush -> rushes
        local _, _, h, t = string.find(b, "^(%S+)(.*)$")
        local s3 = h .. ((string.find(h, "[sx]$") or string.find(h, "[cs]h$")) and "es" or "s") .. t
        if h == "dps" then s3 = "dpses" end
        local en, perf = { b, s3, pt }, string.find(ty, "p") and true or nil
        local function forms(e) local f = {} for j = 1, 6 do f[j] = r .. e[j] end return f end
        if string.find(ty, "n") then
            local l = r .. (string.find(r, "l$") and "" or "l")
            if cz then
                add({ r .. "nout", forms({ "nu", "neš", "ne", "neme", "nete", "nou" }), nil, r .. "nul", en, perf = true, pastF = r .. "nula", pastPl = r .. "nuli", imp = r .. "ni" })
            else
                add({ r .. "núť", forms({ "nem", "neš", "ne", "neme", "nete", "nú" }), nil, r .. "ol", en, perf = true, pastF = l .. "a", pastPl = l .. "i", imp = r .. "ni" })
            end
        end
        if string.find(ty, "u") then
            local e = cz and { "uju", "uješ", "uje", "ujeme", "ujete", "ujou" } or { "ujem", "uješ", "uje", "ujeme", "ujete", "ujú" }
            add({ r .. (cz and "ovat" or "ovať"), forms(e), nil, r .. "oval", en, perf = perf, pastF = r .. "ovala", pastPl = r .. "ovali", imp = r .. "uj" })
            -- bookish Czech -ují next to -ujou (addy se spawnují)
            if cz then e[6] = "ují" add({ r .. "ovat", forms(e), nil, r .. "oval", en, perf = perf }) end
        end
        if string.find(ty, "i") then
            local e = { "ím", "íš", "í", "íme", "íte", cz and "í" or "ia" }
            add({ r .. (cz and "it" or "iť"), forms(e), nil, r .. "il", en, perf = perf, pastF = r .. "ila", pastPl = r .. "ili" })
        end
    end
end
ChatTranslator.SlangRows(V, false)
-- tikať = tick (dotka tiká); the "-á" forms only
table.insert(V, { "tikať", { "tikám", "tikáš", "tiká", "tikáme", "tikáte", "tikajú" }, nil, "tikal", { "tick", "ticks", "ticked" }, pastF = "tikala", pastPl = "tikali" })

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
