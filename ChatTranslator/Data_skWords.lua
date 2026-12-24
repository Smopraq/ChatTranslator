-- ChatTranslator: Data_skWords.lua
-- Slovak nouns and adjectives, written once and turned into their case
-- forms at load time (taška, tašku, tašky, taške, taškou ...). Loaded before
-- Data_skEN.lua. Hand-written phrases in Data_skEN.lua always win.

-- Nouns: { stem, type, English singular, English plural }
--   "m"  thing, masculine      meč    -> meč, meča, meču, mečom, meče, mečov ...
--   "ma" person/animal, masc.  hráč   -> hráč, hráča, hráčovi, hráčom, hráči, hráčov
--   "f"  feminine in -a        task   -> taška... give the stem "tašk"
--   "n"  neuter in -o          mest   -> mesto, mesta, meste, mestom, mestá
--   extra = { forms } for irregular plurals etc.
local N = {
    { "meč", "m", "sword", "swords" }, { "dom", "m", "house", "houses" }, { "štít", "m", "shield", "shields" }, { "prsteň", "m", "ring", "rings" },
    { "plášť", "m", "cloak", "cloaks" }, { "opasok", "m", "belt", "belts", extra = { "opasku" }, extraPl = { "opasky", "opaskov" } },
    { "náhrdelník", "m", "necklace", "necklaces" }, { "luk", "m", "bow", "bows" }, { "kôň", "m", "horse", "horses", extra = { "koňa" }, extraPl = { "kone", "koní" } },
    { "item", "m", "item", "items" }, { "drop", "m", "drop", "drops" }, { "loot", "m", "loot", "loot" },
    { "quest", "m", "quest", "quests" }, { "boss", "m", "boss", "bosses" }, { "mob", "m", "mob", "mobs" },
    { "dungeon", "m", "dungeon", "dungeons" }, { "raid", "m", "raid", "raids" }, { "guild", "m", "guild", "guilds" },
    { "server", "m", "server", "servers" }, { "level", "m", "level", "levels" }, { "skill", "m", "skill", "skills" },
    { "talent", "m", "talent", "talents" }, { "spell", "m", "spell", "spells" }, { "buff", "m", "buff", "buffs" },
    { "pet", "m", "pet", "pets" }, { "mount", "m", "mount", "mounts" }, { "enchant", "m", "enchant", "enchants" },
    { "recept", "m", "recipe", "recipes" }, { "materiál", "m", "material", "materials" }, { "kľúč", "m", "key", "keys" },
    { "portál", "m", "portal", "portals" }, { "vchod", "m", "entrance", "entrances" }, { "východ", "m", "exit", "exits" },
    { "most", "m", "bridge", "bridges" }, { "strom", "m", "tree", "trees" }, { "hrad", "m", "castle", "castles" }, { "les", "m", "forest", "forests" },
    { "kopec", "m", "hill", "hills", extra = { "kopca", "kopci", "kopcom" }, extraPl = { "kopce", "kopcov" } },
    { "ostrov", "m", "island", "islands" }, { "tábor", "m", "camp", "camps" }, { "obchod", "m", "shop", "shops" },
    { "čas", "m", "time", "times" }, { "deň", "m", "day", "days", extra = { "dňa", "dňom" }, extraPl = { "dni", "dní" } },
    { "týždeň", "m", "week", "weeks", extra = { "týždňa" }, extraPl = { "týždne", "týždňov" } }, { "mesiac", "m", "month", "months" },
    { "rok", "m", "year", "years" }, { "víkend", "m", "weekend", "weekends" }, { "večer", "m", "evening", "evenings" },
    { "problém", "m", "problem", "problems" }, { "nápad", "m", "idea", "ideas" }, { "plán", "m", "plan", "plans" },
    { "chat", "m", "chat", "chats" }, { "kanál", "m", "channel", "channels" }, { "discord", "m", "discord", "discord" },
    { "účet", "m", "account", "accounts", extra = { "účtu" }, extraPl = { "účty", "účtov" } }, { "počítač", "m", "computer", "computers" },
    { "internet", "m", "internet", "internet" }, { "telefón", "m", "phone", "phones" }, { "jazyk", "m", "language", "languages" },
    { "preklad", "m", "translation", "translations" }, { "bug", "m", "bug", "bugs" }, { "lag", "m", "lag", "lag" },
    { "gold", "m", "gold", "gold" }, { "stack", "m", "stack", "stacks" }, { "kus", "m", "piece", "pieces" },
    { "elixír", "m", "elixir", "elixirs" }, { "potion", "m", "potion", "potions" }, { "obväz", "m", "bandage", "bandages" },
    { "chlieb", "m", "bread", "bread", extra = { "chleba" } }, { "syr", "m", "cheese", "cheese" },
    { "zápas", "m", "match", "matches" }, { "turnaj", "m", "tournament", "tournaments" }, { "rank", "m", "rank", "ranks" },
    { "hráč", "ma", "player", "players" }, { "kamarát", "ma", "friend", "friends" }, { "kamoš", "ma", "mate", "mates" },
    { "brat", "ma", "brother", "brothers" }, { "otec", "ma", "father", "fathers", extra = { "otca", "otcovi" } },
    { "šéf", "ma", "boss", "bosses" }, { "tank", "ma", "tank", "tanks" }, { "healer", "ma", "healer", "healers" },
    { "warrior", "ma", "warrior", "warriors" }, { "paladin", "ma", "paladin", "paladins" }, { "hunter", "ma", "hunter", "hunters" },
    { "rogue", "ma", "rogue", "rogues" }, { "priest", "ma", "priest", "priests" }, { "šaman", "ma", "shaman", "shamans" },
    { "mág", "ma", "mage", "mages" }, { "warlock", "ma", "warlock", "warlocks" }, { "druid", "ma", "druid", "druids" },
    { "trpaslík", "ma", "dwarf", "dwarves" }, { "gnóm", "ma", "gnome", "gnomes" }, { "ork", "ma", "orc", "orcs" },
    { "trol", "ma", "troll", "trolls" }, { "elf", "ma", "elf", "elves" }, { "drak", "ma", "dragon", "dragons" },
    { "vlk", "ma", "wolf", "wolves", extraPl = { "vlci" } }, { "tiger", "ma", "tiger", "tigers", extra = { "tigra" }, extraPl = { "tigre", "tigrov", "tigri" } },
    { "hordák", "ma", "horde player", "horde players", extraPl = { "hordáci", "hordákov" } },
    { "obor", "ma", "giant", "giants", extra = { "obra", "obrovi", "obrom" }, extraPl = { "obri", "obrov" } },
    { "riek", "f", "river", "rivers", extra = { "rieka", "rieku", "rieke", "riekou" } }, { "medveď", "ma", "bear", "bears" }, { "pavúk", "ma", "spider", "spiders" },
    { "murloc", "ma", "murloc", "murlocs" }, { "kobold", "ma", "kobold", "kobolds" }, { "ogre", "ma", "ogre", "ogres" },
    { "démon", "ma", "demon", "demons" }, { "duch", "ma", "ghost", "ghosts" }, { "kostlivec", "ma", "skeleton", "skeletons", extra = { "kostlivca" }, extraPl = { "kostlivci", "kostlivcov" } },
    { "zombík", "ma", "zombie", "zombies" }, { "pirát", "ma", "pirate", "pirates" }, { "bandita", "ma", "bandit", "bandits" },
    { "tréner", "ma", "trainer", "trainers" }, { "obchodník", "ma", "vendor", "vendors" }, { "strážca", "ma", "guard", "guards" },
    { "nováčik", "ma", "newbie", "newbies" }, { "noob", "ma", "noob", "noobs" }, { "gm", "ma", "gm", "gms" },
    { "tašk", "f", "bag", "bags", extraPl = { "tašiek" } }, { "zbraň", "f", "weapon", "weapons", extra = { "zbraňou" }, extraPl = { "zbrane", "zbraní" } },
    { "sekier", "f", "axe", "axes", extra = { "sekera", "sekeru", "sekerou" }, extraPl = { "sekery", "sekier" } },
    { "dýk", "f", "dagger", "daggers" }, { "palic", "f", "staff", "staves" }, { "prilb", "f", "helmet", "helmets" },
    { "ruk", "f", "hand", "hands" }, { "hlav", "f", "head", "heads" }, { "noh", "f", "leg", "legs" },
    { "skupin", "f", "group", "groups" }, { "part", "f", "group", "groups" }, { "guild", "f", "guild", "guilds" },
    { "gild", "f", "guild", "guilds" }, { "trieda", "f", "class", "classes", extra = { "triedu", "triede", "triedou" }, extraPl = { "triedy", "tried" } },
    { "ras", "f", "race", "races" }, { "postav", "f", "character", "characters" }, { "zón", "f", "zone", "zones" },
    { "jaskyn", "f", "cave", "caves" }, { "ces", "f", "road", "roads", extra = { "cesta", "cestu", "ceste", "cestou" }, extraPl = { "cesty", "ciest" } },
    { "hor", "f", "mountain", "mountains" }, { "vod", "f", "water", "water" }, { "mapa", "f", "map", "maps", extra = { "mapu", "mape", "mapou" }, extraPl = { "mapy" } },
    { "ruda", "f", "ore", "ore", extra = { "rudu", "rudy", "rude", "rudou" } }, { "kož", "f", "leather", "leather" },
    { "látk", "f", "cloth", "cloth" }, { "bylink", "f", "herb", "herbs", extraPl = { "byliniek" } }, { "ryb", "f", "fish", "fish" },
    { "minút", "f", "minute", "minutes", extra = { "minúta", "minútu" }, extraPl = { "minúty", "minút" } },
    { "hodin", "f", "hour", "hours" }, { "noc", "f", "night", "nights", extra = { "noci", "nocou" } },
    { "otázk", "f", "question", "questions", extraPl = { "otázok" } }, { "odpoveď", "f", "answer", "answers", extraPl = { "odpovede" } },
    { "správ", "f", "message", "messages" }, { "pošt", "f", "mail", "mail" }, { "aukci", "f", "auction house", "auctions" },
    { "bank", "f", "bank", "banks" }, { "krčm", "f", "inn", "inns" }, { "hra", "f", "game", "games", extra = { "hru", "hre", "hrou" }, extraPl = { "hry", "hier" } },
    { "chyb", "f", "mistake", "mistakes" }, { "práca", "f", "work", "work", extra = { "prácu", "práce", "práci", "prácou" } },
    { "škol", "f", "school", "schools" }, { "sestr", "f", "sister", "sisters" }, { "mam", "f", "mom", "moms" },
    { "kamarátk", "f", "friend", "friends" }, { "priateľk", "f", "girlfriend", "girlfriends" },
    { "mest", "n", "town", "towns" }, { "miest", "n", "spot", "spots" }, { "jedl", "n", "food", "food" },
    { "pivo", "n", "beer", "beers", extra = { "pivo", "piva", "pive", "pivom" } }, { "kolo", "n", "round", "rounds", extra = { "kolo", "kola", "kole", "kolom" } },
    { "brnen", "n", "armor", "armor", extra = { "brnenie", "brnenia", "brnení" } }, { "zlat", "n", "gold", "gold" },
    { "striebr", "n", "silver", "silver" }, { "železo", "n", "iron", "iron", extra = { "železo", "železa", "železe" } },
    { "jazer", "n", "lake", "lakes" }, { "mor", "n", "sea", "seas" }, { "kúzl", "n", "spell", "spells" },
    { "slov", "n", "word", "words" }, { "mien", "n", "name", "names", extra = { "meno", "mena", "mene", "menom" } },
    { "okn", "n", "window", "windows" }, { "aut", "n", "car", "cars" },
}

-- Adjectives (hard stems): { stem, English }  dobr -> dobrý dobrá dobré dobrú dobrého ...
local A = {
    { "dobr", "good" }, { "zl", "bad" }, { "nov", "new" }, { "star", "old" }, { "veľk", "big" }, { "mal", "small" },
    { "dlh", "long" }, { "krátk", "short" }, { "rýchl", "fast" }, { "pomal", "slow" }, { "siln", "strong" },
    { "slab", "weak" }, { "ťažk", "hard" }, { "ľahk", "easy" }, { "drah", "expensive" }, { "lacn", "cheap" },
    { "pekn", "nice" }, { "škared", "ugly" }, { "múdr", "smart" }, { "hlúp", "stupid" }, { "unaven", "tired" },
    { "hladn", "hungry" }, { "smädn", "thirsty" }, { "chor", "sick" }, { "zdrav", "healthy" }, { "šťastn", "happy" },
    { "smutn", "sad" }, { "nahnevan", "angry" }, { "pripraven", "ready" }, { "hotov", "done" }, { "voľn", "free" },
    { "pln", "full" }, { "prázdn", "empty" }, { "posledn", "last" }, { "prv", "first" }, { "druh", "second" },
    { "tret", "third" }, { "ďalš", "next" }, { "celý", "whole" }, { "zelen", "green" }, { "modr", "blue" }, { "železn", "iron" }, { "straten", "lost" }, { "zlat", "golden" }, { "strieborn", "silver" },
    { "červen", "red" }, { "čiern", "black" }, { "biel", "white" }, { "fialov", "purple" }, { "oranžov", "orange" },
    { "žlt", "yellow" }, { "šed", "grey" }, { "epick", "epic" }, { "elitn", "elite" }, { "vzácn", "rare" }, { "legendárn", "legendary" },
    { "nebezpečn", "dangerous" }, { "bezpečn", "safe" }, { "mŕtv", "dead" }, { "živ", "alive" }, { "slovensk", "slovak" },
    { "česk", "czech" }, { "anglick", "english" }, { "nemeck", "german" }, { "dôležit", "important" }, { "zaujímav", "interesting" },
    { "vtipn", "funny" }, { "divn", "weird" }, { "skvel", "great" }, { "výborn", "excellent" }, { "hrozn", "terrible" },
    { "správn", "right" }, { "nesprávn", "wrong" }, { "jednoduch", "simple" }, { "zložit", "complicated" },
    { "blízk", "near" }, { "ďalek", "far" }, { "vysok", "high" }, { "nízk", "low" }, { "tich", "quiet" },
    { "hlasn", "loud" }, { "tmav", "dark" }, { "svetl", "light" }, { "teplý", "warm" }, { "studen", "cold" },
}

local out = {}
local function put(k, v)
    if out[k] == nil then out[k] = v end
end

local ENDS = {
    m  = { sg = { "", "a", "u", "e", "om" }, pl = { "y", "ov", "och", "ami" } },
    ma = { sg = { "", "a", "ovi", "om" }, pl = { "i", "ov", "och", "mi", "ovia" } },
    f  = { sg = { "a", "u", "y", "e", "ou" }, pl = { "y", "ách", "ami" } },
    n  = { sg = { "o", "a", "e", "u", "om" }, pl = { "á", "ách", "ami" } },
}

-- the grammatical gender of each form, for Context.lua ("ju" = it, a weapon)
ChatTranslator.handGender = {}
for i = 1, table.getn(N) do
    local n = N[i]
    local stem, typ, en, pl = n[1], n[2], n[3], n[4]
    local e = ENDS[typ]
    -- forms written out by hand first, they are always right
    if n.extraPl then
        for j = 1, table.getn(n.extraPl) do put(n.extraPl[j], pl) end
    end
    if n.extra then
        for j = 1, table.getn(n.extra) do put(n.extra[j], en) end
    end
    -- 0.8.5 animacy: people and creatures have "-i" plurals with a softened
    -- last consonant (ork -> orci, obchodník -> obchodníci, mních -> mnísi)
    -- and, for animals, also "-y" (vlky, draky)
    if typ == "ma" then
        local soft = { k = "c" }
        local last = string.sub(stem, -1)
        if string.sub(stem, -2) == "ch" then put(string.sub(stem, 1, -3) .. "si", pl)
        elseif soft[last] then put(string.sub(stem, 1, -2) .. soft[last] .. "i", pl) end
        put(stem .. "y", pl)
    end
    -- plural first: "tašky" is far more often "bags" than "of the bag"
    for j = 1, table.getn(e.pl) do put(stem .. e.pl[j], pl) end
    for j = 1, table.getn(e.sg) do
        put(stem .. e.sg[j], en)
        ChatTranslator.handGender[stem .. e.sg[j]] = string.sub(typ, 1, 1)
    end
end

-- y/ý endings fold to the same key with accents removed, so one list
-- covers both spellings
local AE = { "ý", "á", "é", "ú", "ého", "ej", "ému", "ých", "ým", "ými", "í", "ou", "o" }
for i = 1, table.getn(A) do
    local stem, en = A[i][1], A[i][2]
    if string.find(stem, "ý$") then stem = string.sub(stem, 1, -3) end -- "celý" -> "cel"
    for j = 1, table.getn(AE) do put(stem .. AE[j], en) end
end

-- 0.8.34: gamer slang nouns with the forms written out (tools/slang)
-- "English|plural|singular forms|plural forms"
ChatTranslator.slangAcc = {}
local SN = {
    "potion|potions|potka potke potce|potkách potkama",
    "DoT|DoTs|dotka dotku dotkou dotke dotce|dotky dotkách dotkami dotkama doty dotov dotů",
    "HoT|HoTs|hotka hotku hotkou hotke hotce|hotky hotiek hotkách hotkami hotkama hoty hotů",
    "dps|dps|dpsko dpska dpsku|dpsiek dpsek dpskám dpskami dpskama",
    "HP|HP|hpčko hpčka hpčku|hpčiek hpček",
    "NPC|NPCs|npcčko npcčku npcčkom npcčkem|npcčka npcčiek npcček",
    "add|adds|adda addu addem addovi|addy addi addů addov addům addama addami",
    "melee|melee|melee|meleečka meleečko meleeci meleeciek",
    "ranged|ranged|ranged|rangedka rangedko rangeři rangery",
    "paladin|paladins|palík palíka palíkovi palíkem palíkom pala palu|palíci palíky palíků palíkov",
    "rogue|rogues|rogun roguna rogunovi rogunu rogunem rogunom rogunka rogunku rogunkou|roguni roguny rogunů rogunov rogunky",
    "warlock|warlocks|locka lockovi lockem lockom|lockové lockovia locky locků lockov",
    "mage|mages||mágama mágama",
    "frost mage|frost mages|frosťák frosťáka frosťáku frosťákem frosťákom|frosťáci frosťáky",
    "healer|healers|healera healerovi healerem healerom|healové healy healům",
    "dungeon|dungeons|dung dungu dungem dungom|dungy dungov dungů dungoch dungách",
    "gear|gear|equip equipu equipom equipem eq gear gearu gearom gearem|",
    "gem|gems|gem gemu|gemy gemů gemov",
    "trinket|trinkets|trinket trinketu|trinkety trinketů trinketov",
    "scroll|scrolls|scroll scrollu|scrolly scrollů scrollov",
    "healthstone|healthstones|healthstone healthstonu lentilka lentilku lentilkou|healthstony healthstonov healthstonů lentilky",
    "pattern|patterns|pattern patternu|patterny patternů patternov",
    "aggro|aggro|aggra agra agru agrem aggrem agrom aggrom|",
    "cooldown|cooldowns|cooldown cooldownu cooldownom cooldownem|cooldowny cooldownů cooldownov",
    "CD|CDs|cdčko cdčku|cdčka",
    "curse|curses|cursu cursa|cursy cursů cursov",
    "debuff|debuffs|debuff debuffu debuffom debuffem|debuffy debuffů debuffov",
    "cheat|cheats|cheat cheatu|cheaty cheatů cheatov",
    "hack|hacks|hack hacku|hacky hacků hackov",
    "cheater|cheaters|cheater cheatera cheaterovi|cheateři cheateri cheatery cheaterů cheaterov",
    "ticket|tickets|ticket ticketu|tickety ticketů ticketov",
    "patch|patches|patch patchu patchi patchom patchem|patche patchy patchů patchov",
    "event|events|event eventu evente|eventy eventů eventov",
    "achievement|achievements|achiev achi achievement achievementu|achievementy achievementů achievementov achievy",
    "build|builds|build buildu|buildy buildů buildov",
    "official server|official servers|offik offiku ofiku ofi offi|",
    "private server|private servers|freecko freecku freecka|",
    "WoW|WoW|wowko wowka wowku wowkem wowkom wowečko wowečka|",
    "flying mount|flying mounts|líták lítáka lítákem lítákom|lítáky",
    "AoE|AoE|plošák plošáku plošňák plošňáku|plošáky plošňáky",
    "bubble|bubbles|bubla bublu bublinka bublinku|bublinky",
    "innervate|innervates|inervačka inervačku|inervačky",
    "wipefest|wipefests|wipovačka wipovačku|wipovačky",
    "class|classes|classa classu classe classou|classy",
    "racial|racials|racialka racialku|racialky",
    "random player|random players|randomák randomáka randomákovi randomákem randomákom|randomáci randomáky randomáků randomákov",
    "boss|bosses|bossák bossáka bossákovi|bossáky bossáci bossákov bossáků bossákách bossovia",
    "elite|elites|elitka elitku elitkou|elitky elitek elitiek",
    "enemy|enemies|enemák enemáka|enemáci enemáky enemáků enemákov",
    "chest|chests|chesta chestu chestou|chesty",
    "ability|abilities|abilita abilitu abilitka abilitku|abilitky abilit",
    "GM|GMs|gmko gmku gmkom gmkem|gmka gmkov",
    "noob|noobs|lama lamu lamer lamera noobík noobíka|lamy lameři lameri noobíci noobíky",
    "main|main|main maina mainu mainovi mainom mainem|",
    "alt|alts|alt alta altu altovi altom altem altku|alty altov altů",
    "offspec|offspecs|offspec offspecu ofspec|",
    "twink|twinks|twink twinka twinkovi|twinky twinkov twinků",
    "gamer|gamers|pařan pařana|pařani pařani pařany",
    "expansion|expansions|datadisk datadisku datadiskom datadiskem|datadisky datadisků datadiskov",
    "online game|online games|onlajnovka onlajnovku|onlajnovky",
    "feature|features|fičura fičuru|fičury",
    "level|levels|lvlu lvla lvlom lvlem|lvlů lvlov lvlech lvloch",
    "XP|XP|expy expov expů expa xpčka|",
    "lane|lanes|lajna lajnu lajne lajně|lajny",
    "wipe|wipes|wipu wipe wipem|wipy wipů wipov",
    "pull|pulls|pull pullu|pully pullů pullov pullech pulloch",
    "stun|stuns|stun stunu stunom|stuny stunů stunov",
    "trainer|trainers|trainera trainerovi|trainery trainerů trainerov",
    "ban|bans|ban banu|bany banů banov",
    "raid|raids||raidech",
    "bug|bugs||bugi",
}
for i = 1, table.getn(SN) do
    local _, _, en, pl, sf, pf = string.find(SN[i], "^(.-)|(.-)|(.-)|(.*)$")
    local sg = "m"
    if string.find(sf .. " ", "ou ") or (string.find(sf .. " ", "a ") and not string.find(sf .. " ", "ovi ")
       and not string.find(sf .. " ", "[eo]m ")) then sg = "f" end
    if string.find(sf .. " ", "ko ") then sg = "n" end
    for w in ChatTranslator.gfind(sf, "%S+") do
        put(w, en)
        ChatTranslator.handGender[w] = sg
    end
    if string.find(en, "^%l+$") then put(en, en) put(pl, pl) end
    for w in ChatTranslator.gfind(pf, "%S+") do
        put(w, pl)
        -- Czech -ů is plural, unaccented -u singular (gemů / gemu)
        if string.find(w, "ů$") then ChatTranslator.slangAcc[w] = pl end
    end
end
-- and what the slang verbs make: farmenie / farmení = farming, nerfnutý =
-- nerfed; Czech "-li" past next to "-nuli" (nerfli) and Slovak "-nul" (killnul)
for i = 1, table.getn(ChatTranslator.slangVerbs) do
    local _, _, r, ty, b, pt, ing = string.find(ChatTranslator.slangVerbs[i], "^(.-)|(.-)|(.-)|(.-)|(.*)$")
    local function noun(x) for _, e in ipairs({ "ie", "ia", "iu", "ím", "í" }) do put(x .. e, ing) end end
    local function adj(x) for _, e in ipairs({ "ý", "á", "é", "ú", "ou", "í", "ého", "ému", "ým", "ej", "ých" }) do put(x .. e, pt) end end
    -- the English words themselves, so "decurse" is not read as a typo
    for _, w in ipairs({ b, b .. "s", b .. "es", pt, ing }) do if not string.find(w, " ") then put(string.lower(w), w) end end
    if string.find(ty, "u") then noun(r .. "ovan") noun(r .. "ován") adj(r .. "ovan") end
    if string.find(ty, "i") then noun(r .. "en") adj(r .. "en") end
    if string.find(ty, "n") then adj(r .. "nut") end
end
-- English words that would be taken for a typo of the words above
for w in ChatTranslator.gfind("stats solo solos banners killin stella marina maxine castillo naina sloane", "%S+") do put(w, w) end
for _, r in ipairs({ "farm", "grind", "quest", "level", "tank", "heal", "loot", "buff", "kit", "summon", "craft" }) do
    local ing = ({ quest = "questing", kit = "kiting" })[r] or (r .. "ing")
    for _, e in ipairs({ "ie", "ia", "iu", "ím", "í" }) do put(r .. "en" .. e, ing) put(r .. "ovan" .. e, ing) put(r .. "ován" .. e, ing) end
end

-- the same nouns and adjectives as dictionary forms, for the word-form
-- engine in Core.lua (possessives: bratov meč = brother's sword)
local NOM = { m = "", ma = "", f = "a", n = "o" }
ChatTranslator.handLemmas = { n = {}, a = {} }
for i = 1, table.getn(N) do
    ChatTranslator.handLemmas.n[N[i][1] .. NOM[N[i][2]]] = N[i][3]
end
for i = 1, table.getn(A) do
    local stem = A[i][1]
    if not string.find(stem, "ý$") then stem = stem .. "ý" end
    ChatTranslator.handLemmas.a[stem] = A[i][2]
end

ChatTranslator.generated = ChatTranslator.generated or {}
local g = ChatTranslator.generated["sk-en"] or {}
for k, v in pairs(out) do
    if g[k] == nil then g[k] = v end
end
ChatTranslator.generated["sk-en"] = g
