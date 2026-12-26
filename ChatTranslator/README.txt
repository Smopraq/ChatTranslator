ChatTranslator 0.8.50 - offline chat translator for WoW 1.12.1 (Kronos) and WoW 1.14 Classic
Slovak and Czech <-> English. Runs fully inside the game: no internet, no program, no DLL.

INSTALL (the same folder works on both clients)
Copy the ChatTranslator folder into  World of Warcraft\Interface\AddOns\
so you have  Interface\AddOns\ChatTranslator\ChatTranslator.toc
Restart the game (or log out to character select) and make sure it is ticked under AddOns.
  1.12.1 client: reads ChatTranslator.toc
  1.14 Classic client: reads ChatTranslator_Classic.toc (Interface 11402, i.e. 1.14.2,
    the same number as your other Kronos 1.14 addons).
    If the AddOns list says "out of date", tick "Load out of date AddOns", or type
    /dump select(4, GetBuildInfo())  and put that number after "## Interface:" in
    ChatTranslator_Classic.toc.
Compat.lua makes the same files run on both (Lua 5.0 and Lua 5.1).

COMMAND: /ct  (new in 0.7.1; /chattranslator and the old /trans still work too)

THE PANEL (new in 0.8.0)
A small panel shows when the game starts. Drag it anywhere; it remembers the place.
  ON / OFF (top right)   turns all translation on or off
  Czech button           each click goes to the next:  CZ > EN  (Czech chat shown in English)
                                                       EN > CZ  (English chat shown in Czech)
                                                       CZ off   (no Czech translations)
  Slovak button          each click goes to the next:  SK > EN  (Slovak chat shown in English)
                                                       EN > SK  (English chat shown in Slovak)
                                                       SK off   (no Slovak translations)
Cyan = shown in English, gold = shown in Czech/Slovak. Start: CZ > EN and SK > EN.
With EN > CZ and EN > SK both set, an English line gets two translations, marked (CZ) and (SK).
Close it with the x; /ct ui brings it back, /ct ui reset puts it back in the middle.
The same from chat: /ct on, /ct off, /ct way csen | encs | sken | ensk.

CHANGELOG
0.8.50 New grammar step for the finished English line (Polish.lua): word order ("teach me to play", "I will bring them"),
      no doubled subject ("the boss he wants"), a / an / the after is and have, "if you come" instead of "if you will come",
      no double negatives, "you're" / "it's". New file: restart the game once.
0.8.49 About 5,000 more fixed phrases learnt from real sentences ("ve skutecnosti", "moja zena", "v poslednej dobe"), each
       tried in real sentences first. "How many things", not "how much things".
0.8.48 Names stay as typed: about 7,700 first names, family names and places ("Jake je tu" = Jake is here), also with
       Slovak and Czech endings ("zabil Jakea" = He killed Jake). "Hi, how are you?" keeps its comma.
0.8.47 Longer Slovak and Czech sentences -> English: "of" where one noun belongs to another (commander of the
       guild), and better word order after can / should, which / who and what.
0.8.46 Better meanings for about 2,850 Slovak and Czech words -> English (Data_senses.lua, a NEW FILE, so restart the
       game once), and "ako / jako" that compares is now like / as instead of how.
0.8.45 About 64,000 more Slovak and Czech words -> English, learnt from new translated sentences (Data_words.lua,
       a NEW FILE, so restart the game once). More gamer slang stays as typed (inv, farm, wipe, trash, aggro, rez,
       pug, nerf, bis ...) and translations into Slovak / Czech no longer add explanations in brackets.
0.8.44 Gamer slang stays as it was typed, in every direction (gg, lol, pls, lvl, lfm, wts, mats, cd, brd, mc,
       strat ...). NEW FILE Slang.lua, so restart the game once. Slang that was read as another word is fixed
       (rez was "section", mic "ball", parry "party", destro "sister", nvm "I don't know").
       "ony", "strat" and "uc" are still Slovak / Czech words unless they stand where a place belongs.
0.8.43 Everyday lines and phrases, Slovak and Czech -> English only. NEW FILES Phrases.lua, Data_phrases.lua,
       Data_lines.lua: restart the game once (/reload is not enough).
       18,200 short everyday lines the rules got wrong now have their usual English: "na shledanou" = Goodbye, "je mŕtvy" =
       He's dead (was "Is dead"), "o čom to hovoríte?" = What are you talking about? (was "What are you talking it about?"),
       "kto to bol?" = Who was that? (was "Who that was?"), "vypadáš skvěle" = You look great. They also work as a part of
       a longer line ("ahoj, ako to ide?").
       5,500 phrases and words learnt from 89,000 real sentences with a human translation, each one kept only when it made
       real sentences better: "hlavné mesto" = the capital, "zdvihni to" = Pick it up, "naučím ťa to" = I'll teach you.
       Fixed: a line with "nech / ať" and an infinitive ("nech ho bejt") gave a Lua error (in older versions too).
       Memory 29 -> 32 MB.
       Sources: Tatoeba (tatoeba.org, CC BY 2.0 FR) and OpenSubtitles v2018 (http://www.opensubtitles.org/, via
       opus.nlpl.eu).
       Still weak: longer sentences. Not changed: English -> Slovak / Czech.
0.8.42 More natural sentences, Slovak and Czech -> English only. NEW FILE Natural.lua: restart the game once (/reload is not
       enough).
       Whole sentence types are now rebuilt in English order instead of word by word:
       "hrám už od roku 2006" = I've been playing since 2006 (was "I play already from year 2006"), "ešte som nebol v tejto
       dungeone" = I haven't been to this dungeon yet, "hovoril som ti, že tam nemáš chodiť" = I told you not to go there,
       "koľko nás je?" = How many of us are there?, "kto z vás vie otvárať zámky?" = Which of you can open locks?,
       "jenom si dělám srandu" = I'm just kidding, "kedy ste naposledy raidovali?" = When did you last raid?
       Order: "v meste je veľa hráčov" = There's a lot of players in town, "na aukcii je všetko drahé" = Everything is
       expensive at the auction house, "nevíš kde je vchod?" = Do you know where the entrance is?
       Commas: "I know that it's not easy" (was "I know, that that's not easy"), "Let me know when you are ready".
       Czech "až" = when: "až to dokončím, ozvu se" = When I finish it, I'll get in touch (was "until").
       Family: "mama ma volá" = My mom is calling me.
       Still weak: long sentences and phrases the addon has never seen; those are often word by word as before.
       Not changed: English -> Slovak / Czech.
0.8.41 More common words, Slovak and Czech -> English only. NEW FILE Data_forms.lua: restart the game once (/reload is not enough).
       "He / she / it does" forms the addon could not find: "prichádza boss" = The boss comes, "tank zomiera" = The tank is
       dying, "zůstává tady" = He stays here, "môj pes šteká" = My dog barks (was "bark").
       Commands: "počúvaj ma" = Listen to me, "nestrácaj čas" = Don't lose time (was "I don't lose time"), "nakresli to" =
       Draw it, "nehýb sa" = Don't move, "pospěš si" = Hurry up, "opatruj se" = Take care.
       About 500 common words and forms that came out untranslated, each one read by hand: odtiaľto, nažive, navzájom,
       odteraz, dlžím, nemôžte, nejspíš, nemůžete, nepůjdu, jakej ... 20 wrong or clumsy senses in the word lists corrected
       ("vracia sa" = He is returning, the list said "vomit"; zůstávat = stay, odmítat = refuse).
       Real words are no longer "corrected" into other words: "som na severe" = I am in the north (was "on the
       server"), "pátek" was "cloth", "je to dráma" was "It's dragon". 292 such words now stay as typed when there is
       no English for them yet. Compass: "na juhu" = in the south, "choď na východ" = Go east.
       Czech weekdays: "v úterý" = On Tuesday (was "In the wombs"), "ve čtvrtek", "v pátek"; "v sobotu mám čas" = I have
       time on Saturday (was "for Nil").
       Common lines that came out broken: "máš pravdu" = You're right (was "Do you are right?"), "nie som si istý" /
       "nejsem si jistý" = I'm not sure (was "I am not you are certain"), "hneď som tam" = I'll be right there, "jdeš s
       náma?" = Are you going with us? (was "with we"), "práve som prišiel" = I just came (was "Just I came"), "len ja
       mám kľúč" = Only I have the key (was "Just I"), "lepšia ako tvoja" = better than yours, "musím ještě něco
       udělat" = I still have to do something.
       Not changed: English -> Slovak / Czech, and word order in longer sentences (the next big job).
0.8.40 "ho ho ho!" stays as it is (was "Him him him!"), also "ho ho hooo", "Ho-ho-ho" and "hohoho". Other sounds that are
       also small Slovak or Czech words ("da da da", "ta ta ta") do not make a line Slovak any more.
       "chceš ho?" = Do you want him? still works.
       Christmas greetings: "veselé vianoce" = Merry Christmas (was "Funny christmas"), "prajem všetkým veselé vianoce" =
       I wish everyone a merry Christmas, "štedrý večer" = Christmas Eve, "príjemné sviatky" = Happy holidays, and
       "merry christmas" = Veselé Vianoce / Veselé Vánoce the other way. /reload is enough.
0.8.39 The lines before are used as context, Slovak and Czech to English. New files Context.lua and Data_gender.lua,
       so restart the game once (a /reload is not enough this time):
       "kúpil som nový meč" / "chceš ho?" = Do you want it? (was him), "moja sestra je chorá" / "nemôže hrať" = She
       can't play (was He), "where is Dresik?" / "je offline" = He is offline (was not translated).
       Each whisper partner, party, raid, guild and channel is a conversation of its own. The last 6 lines count, for
       3 minutes (whispers 10). Your own lines are read as context, but not translated. With nothing to go by, a line
       is translated as before.
       Also: "príde neskoro" = He will come late (was "The late will come"), "opravuje gear" = He restores gear (was
       "Gear restores").
0.8.38 Verbs that mean something else with "sa / se / si", Slovak and Czech to English. New file Reflexive.lua, so
       restart the game once (a /reload is not enough this time):
       "stratil sa" = He got lost, "stratil meč" = He lost a sword (was "The sword lost"), "naučil sa to" = He learned it,
       "naučil ma to" = He taught it to me, "požičal som si meč" = I borrowed a sword, "požičal mi meč" = He lent me a sword.
       "to sa mi páči" = I like it (was "It likes me"), "líbil se ti raid?" = Did you like the raid?,
       "sekol sa mi počítač" = My computer froze, "podarilo sa mi ho zabiť" = I managed to kill him,
       "kde si sa schoval?" = Where did you hide? (was "Where he you are hid?"), "o čom ste sa bavili?" = What did you
       talk about?, "na koho sa hneváš?" = Who are you mad at?, "rozbil mi meč" = He broke my sword.
       Not checked in a dictionary: join, pack, disconnect, turn on / off, get mad, run out, choose, bug out.
0.8.37 Missing "he", "she", "it", "they" and "the", Slovak and Czech to English:
       "bude sa musieť vrátiť" = He will have to return (was "Will have to return"), "umrela na bossovi" = She died on
       the boss, "trvá to dlho" = It takes a long time, "už odišli" = They already left, "healer nemá manu" = The healer
       is out of mana, "brat hrá na inom serveri" = My brother plays on another server, "povedz tankovi nech počká" =
       Tell the tank to wait, "priest to nechce" = The priest doesn't want it (was "Priest it doesn't want"),
       "tank ešte nie je online" = The tank is not online yet, "mal pravdu" = He was right.
       With "I" before it nothing is added: "išiel som do mesta a kúpil meč" = I went to town and bought a sword.
       When nothing in the line tells the gender ("príde zajtra"), it says "he". /reload is enough.
0.8.36 Word order and questions, Slovak and Czech to English. The sentence is split into question word, subject,
       verb and object and put together in English order:
       "ake mas staty?" = What stats do you have? (was "What do you have stats?"),
       "kedy ti kamarat pride?" = When will your friend come?, "co dropol boss?" = What did the boss drop?,
       "s kym hras?" = Who are you playing with?, "zlato ti poslem zajtra" = I'll send you the gold tomorrow,
       "tanka zabil boss" = The boss killed the tank, "v guilde sa nieco deje" = Something is going on in the guild.
       A sentence with a word that is not understood keeps its old order. /reload is enough.
0.8.35 Small words with two meanings, mostly because chat is typed without accents; the words around them decide:
       ma = me / has / should ("potkas ma v meste" = You'll meet me in town, was "You'll meet has in town";
       "ma kazda guilda banku?" = Does every guild have ...), ty / ti / ta / tu = you, here / those, that
       ("neaggruj ty moby" = Don't aggro those mobs), nas / vas = us, you / our, your, ich = them / their,
       je = is / them (Czech), pod = come / under, mala = had / small, malo = few, low, "malo by" = should,
       hra = game / plays, sem = here / I am, ze = that / from, se = oneself / with, co = what / who.
       "som nevedel" = I didn't know (was "I am didn't know"). /reload is enough.
0.8.34 Slovak and Czech gamer slang, every form with and without accents: 96 verb stems (expiť, raidovať, castiť,
       ganknúť, respawnúť, stackovať, killnúť, nerfnúť, naaggrovať, lognúť, skipnúť ...) and 71 nouns (dotka = DoT,
       dpsko, addy, gear / equip, goldy, dungy, cooldown, main, alt, lama = noob, líták = flying mount ...).
       "ganknul ma rogun" = I got ganked by a rogue (was "Tanked me rogun"), "kde expis?" = Where are you leveling?
       Words that were read wrong: ganknúť (was tank), chesta (was road), castujem (was regale). /reload is enough.
0.8.33 "az mi mailbox vypise 404 z 900 potiek cca" = "Until the mailbox shows me around 404 of 900 potions"
       (was "Until me mailbox bank statement 404 from 900 potiek cca"). In general: mi / ti / ma ... before
       a named subject goes after the verb, "až / kým / keď" + future = until / when he comes,
       "404 z 900" = 404 of 900, cca = around, potka / potky = potion(s). /reload is enough.
0.8.32 "báť sa" (to be afraid) and "diať sa" (to be going on) in every form and word order, Slovak and Czech:
       "uz som sa bal ze cosi sa deje" = "I was already afraid that something was going on" (was "I already am bal that something plots").
       Without sa / se, "bal som darčeky" = "I packed gifts".
0.8.31 Lines made only of very short words and names were skipped: "ze co je s rizzu a ntouki?"
       = What's up with rizzu and ntouki?, "co to je" = What's that, "kdo heal" = Who's healing.
       Two such words, or "kto" / "kdo", are now enough. /reload is enough.
0.8.30 English raid shorthand is left alone: "int buff plz g1", "stam buff plz", "port to uc plz"
       were read as Slovak because "plz" also stands for "prosím". A line now needs a word
       that is really Slovak or Czech. "do uc" = to UC (Undercity). /reload is enough.
0.8.29 Slovak and Czech > English, from lines Dressik whispered in game. More natural English:
       - the preposition English wants: hrdý na = proud of, pozri na = look at, čas na = time
         for, odpověď na = answer to, zapomněl na = forgot about, pamatuješ na = remember.
       - "of": konec světa = the end of the world, väčšina hráčov = most of the players.
       - bude se to muset opravit = It will have to be repaired; to bude dobré = It will be fine.
       - má dobrý meč = has a good sword (was "me good sword"); má postava = my character.
       - chce to cvik = it takes practice; dobře ty = good job; jednodušeji = more simply.
       - a new sentence is seen without a full stop: "... jednodušeji Chce to cvik".
       - potato salad, Christmas bread (vánočka), "mám rozdělaný" = I'm in the middle of.
       No new files: /reload is enough.
0.8.28 Slovak and Czech > English, from lines Vathae whispered in game:
       "chceš, aby som ti písal" = Do you want me to write to you. The comma before "aby"
       no longer splits the sentence, and a named person works too ("chcem, aby healer
       prišiel" = I want the healer to come).
       Habitual verbs are known: písaval / psával = used to write, chodieval, hrával,
       farmieval; after "aby" they are simply "write", "go" ...
       "od slova písať" = From the word "to write"; "z toho slova" = that word, not words.
       "stále / ešte / pořád" stands in the right place: Do you still want, I still have.
       "čo znamená X?" = What does X mean? "btw" and "wow" are no longer grey.
       No new files: /reload is enough.
0.8.27 A much bigger English > Slovak / Czech word list, with the words in the right form.
       New Data_enLex.lua: about 1,900 Slovak and 3,000 Czech nouns, 460 / 680 verbs and
       550 / 880 adjectives from English Wiktionary, each with all its forms. New
       EnGrammar.lua puts them in the case, person and tense the sentence needs:
       "the queen gave me a golden ring" = Kráľovná mi dala zlatý prsteň / Královna mi dala
       zlatý prsten, "i lost my sword in the river" = Stratil som svoj meč v rieke,
       "we should attack from the north" = Mali by sme zaútočiť zo severu.
       On 100 English test lines 73% of the words were known before, now all of them; on
       70 more lines written afterwards 63-78% before, 97-99% on the first run.
       Phrases of the phrase list and the LFG / WTS templates still win. Item names in
       [brackets] are left alone. Slovak/Czech > English is unchanged.
       Restart the game once (two new files); /reload is not enough.
0.8.26 Idioms and chat slang are translated by meaning, not word by word. English > SK/CZ:
       about 430 ("a bunch of new blood" = veľa nováčikov / hodně nováčků, "piece of cake" =
       hračka, "hit the sack" = idem spať, "no rush", "my two cents", "tbh", "mb", "ikr").
       A greeting on its own: "Morning" = Dobré ráno, "night all" = Dobrú noc všetkým.
       SK/CZ > English: about 290 ("padám na hubu" = I'm dead tired, "drž palce" = keep your
       fingers crossed, "je mi to ukradnuté" = I don't care, "nemám páru" = I have no idea).
       Typos with two possible fixes now use the words around them: a fix that makes a known
       phrase with its neighbours wins, then a verb form that fits the subject, then the far
       more common word. When nothing decides, the word stays grey as before.
0.8.25 Shorter translation line: ^[EN>SK] Brainfever: "text". No "translation of", no [copy]:
       click the translated text itself to copy it.
0.8.24 The Czech and Slovak buttons have a third state, off: CZ > EN, EN > CZ, CZ off, then back.
       Each language can be turned off on its own. Translation itself is unchanged.
0.8.23 pravopisne.sk sentence, clause and comma pages: "dám si pivo" = I'll have beer,
       "má rád pvp" = likes pvp, "nehnevaj sa" / "nezlob se" = don't be mad, "bála sa" =
       she was afraid, "bojí sa pavúkov" = is afraid of spiders, "šiel spať" = went to bed,
       "neruším?" = am I disturbing?, "počúvaj ma" = listen to me, "je mi chladno",
       "o nič nejde" = it's no big deal; pairs split by a comma: "buď teraz, alebo nikdy" =
       either now, or never, "nemám ani zlato, ani čas"; "ideš alebo nie?" = or not.
0.8.22 pravopisne.sk common mistakes and spelling pages (vybrané slová, y after l):
       misspelled forms read right (nieje = is not, akorad, radsej, mejl, čet, onlajn);
       "radšej pôjdem" = I'd rather go, "radšej nie" = better not, "rád ti pomôžem" =
       I'll gladly help you, "akorát som prišiel" = I just came, "nie je to pravda" =
       it's not true, "bolí ma hlava" = my head hurts (bolí = hurts, boli = were),
       "je to jedno" = it doesn't matter, z času na čas, koniec koncov, záleží na tebe;
       ~250 words from the spelling pages (obývačka, nevymýšľaj, voňavka, lýtko, plyš...).
0.8.21 pravopisne.sk rule pages, part 2 (prepositions, interjections, subject / object /
       predicate, attributes, passive, noun types, numerals, s/z): "z postele" = from bed,
       "s otcom" = with father (singular after a preposition, not the plural it is spelled
       like); "doručený kuriérom" = delivered by courier; "ona si kúpila" = she bought;
       "je zelené" = green; months (v januári = in January); koľko je hodín, je zima,
       zľakol som sa, dlho sme sa nevideli, stal sa, u nás, cez sviatky; "najviac ma baví
       pvp" = I enjoy pvp the most; stál = stood, náš = our, múka = flour by their accents.
0.8.20 pravopisne.sk rule pages, part 1 (Czech-isms, formal "vy", selected words, clauses,
       adverbials, pronouns, word order, infinitive): "pán doktor" = doctor, "pán Novák" =
       Mr. Novák; "kto to urobil" = who did it; "nikto nič nevie" = nobody knows anything
       (no double negative); "ten meč je môj" = the sword is mine; svoj = my / your / his ...
       by the verb; "kým čakám" = while I wait, "kým neprídem" = until I come; spať / späť,
       stáť, tú, taký told apart by their accents; ~250 words (slúchadlá, tlačidlo, chrípka,
       nesmiem, zídeme sa, budúci týždeň, 11-19, hundreds, thousands ...).
0.8.19 Numerals and conjunctions (leitus.sk) and verbs (pravopisne.sk): compound numbers
       (dvadsaťtri, pětadvacet = twenty-three, twenty-five), päťkrát = five times, pätoro,
       dvojnásobný, mnohoraký; "aj ty aj ja" = both you and I, "ani ... ani" = neither ... nor,
       "buď ... alebo / nebo" = either ... or, len čo, aj tak, tak či tak, ba, nielenže;
       converbs (čakajúc = waiting), a passive participle alone (nesený = carried);
       "kúpil by som si meč" = I would buy a sword, "boli by sme" = we would be,
       "zabudli si" = they forgot; prší = it's raining, stmieva sa; "pokiaľ chceš" = if you want.
0.8.18 The "sa" passive: "to sa píše s ý" = it is written with ý, "dvere sa otvárajú" = the
       doors are opened (not when a person is the subject: "deti sa hrajú" = kids play).
       "keď ..., tak ..." = when ..., then ...; "when someone writes" (not "will write").
       množné číslo = plural, chyba = mistake (je to chyba, pravopisná chyba), mäkké í.
0.8.17 ý / í typed the wrong way is understood (blýžim = blížim, mislim = myslím). A line
       with Slovak and then the player's own English ("už sa blížim k cieľu im already
       approaching the goal") translates only the Slovak part. "jednu babu" = a girl, he / she
       in a "lebo" clause of its own ("lebo ma ohovárala" = because she ...), blížiť sa =
       approach, mať rád in the past (nemal ma rád = didn't like me).
0.8.16 Checked against Slovak grammar pages (leitus.sk). Passive voice: "telo bolo nájdené" =
       the body was found, "koláč je pečený" = the cake is baked, Czech "byl nalezen" = he was
       found (passive participles of ~490 Slovak and ~2900 Czech verbs, from Wiktionary).
       Particles and interjections (nuž, kiežby, respektíve, menovite, skutočne, au, psst,
       heš, chvalabohu ...), prepositions (popri, povyše, odo, predo mňa, v rámci, na rozdiel
       od, z hľadiska), hocijaký, kdekoľvek, krajší / najkrajší, veselší.
0.8.15 "aby som / abych" + past form = purpose: "prišiel som, aby som ti pomohol" = I came to
       help you, "chcem, aby si mi pomohol" = I want you to help me, "povedz mu, aby prišiel" =
       tell him to come. dostatočne dobrá = good enough, toho dosť = enough of it, preveriť =
       check, words in quotes keep their quotes, gluttony words from a Slovak player
       (pažravosť, nenásitnosť, obžerstvo, prežeranie sa, napchávanie sa).
0.8.14 Future with words between: "tak ja ti budem teda skúšať písať slovensky" = okay then I
       will try to write to you in Slovak, "budete nám pomáhať?" = will you help us?, "nebudem
       čistiť" = I won't clean, "budu se to učit" = I will learn it, write to you.
0.8.13 "děláš si srandu" / "robíš si srandu" = you're kidding (no more "you are are"), clock
       times (čtvrt na dvanáct = quarter past eleven, pol deviatej = half past eight, tri
       štvrte na sedem = quarter to seven), "už bude konec" = it'll be over soon, "už tam budu"
       = I'll be there soon.
0.8.12 Language names in all their forms (češtinu, slovenčinou, angličtině = Czech, Slovak,
       English ...), colloquial Czech "we" forms (pojedem, půjdem, pomůžem = we'll go, we'll
       go, we'll help), "to by bylo" = that would be, "moc těžké i na nás" = too hard even for
       us, "ať se to učí" = so they learn it, brněnská hantýrka = Brno slang, "we can't".
0.8.11 Adjectives used as nouns: "zabi toho zeleneho" = kill that green one, "daj to modrymu"
       = give it to the blue one, colloquial -yho/-ymu endings (zelenyho), uspat/uspať = put to
       sleep with the object in the right place ("skus zelenyho uspat" = try to put the green
       one to sleep).
0.8.10 Words: 203 Czech verbs with all their forms and Czech / Slovak slang that the addon
       did not know, from English Wiktionary (umírá, pochází, štve mě to, zastřelil,
       vypni to = turn it off ...). Game loanwords in every form, Slovak and Czech:
       healni, resni, buffneš, invitni, summni, tradnem, tanknem, dispelni, lagujem,
       grindím, kitujem, chcípol ... Chat slang: vole / ty vole = dude, borci = guys,
       kurva = fuck, do prdele = damn it, v klidu = take it easy, no stres = no stress,
       no tak = come on, no jasne = of course, sorko, hiler, dmg, mobky, grupa, inško.
       gg, oom, dc, addon are kept as they are (not shown grey).
0.8.9  "hej" = "hey" before a name, ty / vy / lidi / kluci ... and on Czech lines
       (Slovak "hej" alone is still "yes"); hej hou = heigh-ho. Snehulienka / Sněhurka =
       Snow White, tupajzlíci (all forms) = dumb dwarves. "+" is kept in the
       translation. No "a" before a name (I see Snow White).
0.8.8  English chat shorthand is no longer translated: nn (night night, was read as Czech
       "nn" = no), gn, nite, sec, gg, wp, gl, hf, mb, sry, cya, wb, lol, ez, kk ...
0.8.7  Names of people in your party / raid and of people who wrote in chat stay names,
       also in Czech and Slovak forms (kam letíš Dresiku = where are you flying Dresik,
       Marku = Marek, Thaliso = Thalisa). Conditional: by / bych / bys + past form (urobil
       by som to = I would do it, mohol by si mi pomôcť = could you help me, mal by si
       ísť = you should go). ať / nech + verb (ať nechytne aggro = so he doesn't pull
       aggro, nech to urobí = let him do it). He / she added where the verb has no
       subject (musí si myslieť, že je dôležitá = she has to think that she is
       important). Chat words: no nic, no blbě, ani ne, trošku, seriál, aggro, uklikl
       jsem se / preklikol som sa (misclicked), dělat že / robiť že (pretend), zajímá mě
       to / zaujíma ma to, to by jí neprošlo, s mojí / s mojou (= with my wife), buff.
0.8.6  Comparatives and superlatives of any adjective in the word lists (lacnejší = cheaper,
       najťažší = the hardest, Czech pomaleji = slower, najrýchlejšie ako viem = as fast as
       I can), "ako"/"jak" after them = than. Languages: slovensky je to ... = in Slovak it
       is ..., nerozumiem česky = I don't understand Czech; language names with a capital.
       "je to" outside a question = "it is". Past forms ending in -lo (stalo sa, išlo,
       Czech bylo, šlo). About 200 common words that were missing (zrazu, priamo, nakoniec,
       je mi to ľúto, Czech dům, poprvé, najednou ...) and bôčik / bůček = pork belly.
0.8.5  Verb aspect: a perfective verb's present is read as the future (urobím / udělám =
       I'll do, nájdem = I'll find), an imperfective one as an action going on
       (pomáham = I'm helping, čistím = I'm cleaning), except with words like vždy, často,
       každý deň (vždy kupujem = I always buy). With celý deň / celou noc / dlho an
       imperfective past is "was doing" (robil som to celý deň = I was doing it all day).
       Aspect comes from Wiktionary (about 700 Slovak and 4700 Czech verbs).
       Masculine animacy: plurals of people and creatures (orci, vojaci, obchodníci,
       Czech vojáci, orkové) and the Czech accusative (koupil jsem koně = a horse).
       "predám ti to" is "I'll sell it to you"; "predám meč" stays WTS.
0.8.4  Channel list: the panel's Channels bar opens a switch for each chat type (Whisper,
       Party, Raid, Guild, Say, Yell, Battleground) and each channel you have joined
       (General, Trade, WorldLFG ...). At first only whispers, party, raid and guild are
       translated (also for existing settings, once). From chat: /ct channel <name> on | off.
       Better English in translations: articles (a/the), plurals, word order (for lunch,
       at home), there is/are, I'm going, random player.
0.8.3  Word forms: past, present, future and imperative of every verb, and the case
       forms of nouns and adjectives (v horách, na obed, francúzske), Slovak and Czech.
       Verbs, nouns and adjectives not in the hand lists are looked up in two new
       Wiktionary lemma lists (Data_skLemmas.lua, Data_csLemmas.lua) and their forms
       are made when first seen. Split past tense ("som ... upratoval", "som si ho
       zmenil"), "teraz" with a past verb = "just", English plurals (potatoes).
       A line that already gives its own English after a slash ("oni čistia/they are
       cleaning") is not translated again. Latin and hyphenated names stay as typed.
       Adjectives of every Slovak pattern (pekný, cudzí, páví, matkin, otcov) and Czech
       (pěkný, cizí, matčin, otcův) in all cases: "s otcovým mečom" = "with father's sword".
       "otcov" before a noun is "father's", after "bez" or "veľa" it is "fathers".
0.8.2  Smaller panel: the CZ and SK buttons sit side by side and fit their labels,
       tighter header and padding (180 x 55 instead of 200 x 100).
0.8.1  Everything below marked "new in 0.8.1": language tag, minimap button, translations
       only in the tabs that showed the line, English lines skipped, panel descriptions as
       tooltips, and the version shown on login ("ChatTranslator: version 0.8.1 loaded"),
       in /ct status, in the panel header and in the minimap button tooltip.
0.8.0  The panel with Czech and Slovak buttons, [copy] after each translation.

NEW IN 0.8.1
- A translation is printed only in the chat tabs that showed the original line
  (a WorldLFG line shown only in its own tab is no longer translated in General).
  A channel line that no open tab shows is not translated; whispers, party, guild
  and the rest still go to the main tab if no tab showed them.
- English lines are skipped: a line with more clearly English words (lfm, lfg, wts,
  good, anyone ...) than Slovak/Czech ones is never translated, so "lfm WC, heal/dps"
  no longer becomes "toilet". Game words both use (tank, heal, loot) count for neither.
  Lines with Slovak/Czech letters are always read as Slovak/Czech.
- Panel: the descriptions are tooltips now (hover a button).

LANGUAGE TAG (new in 0.8.1)
Every translation starts with the language it came from:
  [SK] Slovak line   [CZ] Czech line   [SK/CZ] could be either (e.g. "kde je bank?")
  [EN>CZ] / [EN>SK] English line shown in Czech / Slovak
Slovak and Czech are told apart by words only one of them uses (Data_lang.lua) and by
letters (ř ě ů Czech, ä ô ľ ĺ ŕ Slovak). On 732 test lines: 550 right, 182 [SK/CZ], 0 wrong.

MINIMAP BUTTON (new in 0.8.1)
Click: show or hide the panel. Drag: move it around the minimap. /ct minimap hides or shows it.

COPY A TRANSLATION (new in 0.8.0)
Click the translated text (in quotes) of any translation: a box opens with the text already
selected. Press Ctrl+C, then Esc. /ct copy does the same for the last translation.
On clients that let addons write to the clipboard, the text is also copied directly
(the box then says "Sent to the clipboard"); if the game blocks that, the addon stops trying.
Quick sets: /ct lang en | sk | cs | both | bothcs (your 0.6.0 setting is kept).
Lines typed without accents (dakujem, dekuju, hladame) are understood too.
Czech and Slovak lines are never "translated" into Czech or Slovak.

USE
Each translation is printed right under the line it belongs to, like this:
   ^ translation of Seev: Definitely, do you want with accents too? Here you go :)
Words the addon does not know are kept exactly as typed, in grey.
Slovak/Czech lines with letters such as č š ž ľ ř are always translated. Lines without
them are translated when most of the words are known (see /ct ratio).
Small typos (chceč instead of chceš) are understood when only one known word fits.
/ct                 list of commands
/ct test <text>     translate a line right now, e.g. /ct test lf2m strat need heal
/ct on | off
/ct accents off     if Slovak letters (č š ž ľ ...) show as boxes or are missing
/ct frame 2         print translations in chat window 2
/ct ratio 30        only show a translation when at least 30% of the line is understood (default)
/ct type say on        translate a chat type (whisper party raid guild say yell battleground)
/ct channel Trade on   translate a numbered channel (or use the panel's Channels list)

HOW IT WORKS (0.6.0)
Data_skVerbs.lua and Data_skWords.lua hold about 120 verbs, 200 nouns and 85 adjectives;
all their everyday forms (robím, robíš, nerobil som, tašku, tašky ...) are built when the
game loads. Data_skEN.lua holds hand-written phrases, which always win.
Czech: Data_csSK.lua turns Czech words into their Slovak twins (jsem -> som, kdo -> kto)
and holds Czech-only phrases; Data_csVerbs.lua and Data_csWords.lua hold the Czech forms
of the same verbs, nouns and adjectives. A line with ř ě ů or clear Czech words is read
the Czech way (spát = sleep, not späť = back).
Data_skWiki.lua and Data_csWiki.lua: about 6,600 Slovak and 13,000 Czech common words from
Wiktionary. They are only used for words nothing else knows, so they never change a
hand-written translation.
Data_enCS.lua: English -> Czech (same phrases as English -> Slovak).
The addon now uses about 25 MB of memory in 0.8.27 (0.8.26: 24 MB; 0.8.2: 13 MB) and loads in about 2 seconds
(measured in plain Lua 5.0 on a PC, not in the game).

CREDITS AND LICENSE OF THE WORD LISTS
Data_skWiki.lua, Data_csWiki.lua, Data_skLemmas.lua, Data_csLemmas.lua, Data_csVerbs.lua,
Data_csWords.lua, Data_gender.lua and Data_enLex.lua contain data from
English Wiktionary (https://en.wiktionary.org), extracted by
kaikki.org / wiktextract, licensed CC BY-SA 4.0 and GFDL. Word choice uses the
FrequencyWords lists by Hermit Dave (github.com/hermitdave/FrequencyWords, CC BY-SA 4.0).
Data_lang.lua is made from the same FrequencyWords lists (Slovak, Czech and English).
If you share these files, keep this notice and share them under the same license.

ADDING WORDS
Open Data_enSK.lua (English -> Slovak), Data_enCS.lua (English -> Czech) or Data_skEN.lua
(Slovak and Czech -> English) in a text editor. Add a line in the phrases section, e.g.
    ["blue sword"] = "modrý meč",
Save and type /console reloadui on 1.12 (or /reload on 1.14).
