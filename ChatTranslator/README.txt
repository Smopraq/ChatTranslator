ChatTranslator 0.8.2 - offline chat translator for WoW 1.12.1 (Kronos) and WoW 1.14 Classic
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
  Czech button           click to flip:  CZ > EN  (Czech chat shown in English)
                                         EN > CZ  (English chat shown in Czech)
  Slovak button          click to flip:  SK > EN  (Slovak chat shown in English)
                                         EN > SK  (English chat shown in Slovak)
Cyan = shown in English, gold = shown in Czech/Slovak. Start: CZ > EN and SK > EN.
With EN > CZ and EN > SK both set, an English line gets two translations, marked (CZ) and (SK).
Close it with the x; /ct ui brings it back, /ct ui reset puts it back in the middle.
The same from chat: /ct on, /ct off, /ct way csen | encs | sken | ensk.

CHANGELOG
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
Every translation ends with a blue [copy]. Click it: a box opens with the text already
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
/ct type channel off   stop translating a chat type (say yell whisper party raid guild channel battleground)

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
The addon now uses about 10 MB of memory and loads in about 1 second (0.5.0: 4 MB).

CREDITS AND LICENSE OF THE WORD LISTS
Data_skWiki.lua, Data_csWiki.lua, Data_csVerbs.lua and Data_csWords.lua contain data from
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
