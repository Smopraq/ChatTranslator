# ChatTranslator

An offline chat translator addon for World of Warcraft **1.12.1** (vanilla, e.g. Kronos) and **1.14 Classic Era**.
It translates **Slovak and Czech chat into English**, and can also show **English chat in Slovak or Czech**.

Everything runs inside the game. There is no internet connection, no external program and no DLL: the addon carries its own phrase database and word lists.

**Author:** L ([@Smopraq](https://github.com/Smopraq))

Each translation appears as a new line under the original, starting with `^`, the language tag and the sender's name, and ending with a `[copy]` link.

## Features

- **Slovak/Czech → English** and **English → Slovak/Czech**, for say, yell, whisper, party, raid, guild, channel and battleground chat.
- Each translation is printed **right under the original line**, in the same chat tab(s) that showed it.
- A **language tag** on every translation: `[SK]`, `[CZ]`, `[SK/CZ]` (could be either), `[EN>SK]`, `[EN>CZ]`.
- Uses the **last few lines of the same conversation** (each whisper partner, party, raid, guild and channel separately) to choose between he, she and it when Slovak or Czech is shown in English.
- Understands lines **typed without accents** (`dakujem`, `dekuju`, `hladame`) and small typos.
- Hand-written phrases for game chat (LFG, trade, dungeon and raid names, common slang), all verb, noun and adjective forms of the everyday words, plus about 6,600 Slovak and 13,000 Czech common words from Wiktionary as a fallback.
- **English lines are skipped**, so `lfm WC, heal/dps` is left alone.
- Words the addon does not know are kept as typed, in grey.
- A small **panel**, a **minimap button**, and a **[copy]** link after every translation.
- **One folder for both clients**: 1.12.1 reads `ChatTranslator.toc`, 1.14 Classic reads `ChatTranslator_Classic.toc`.

## Install

1. Download `ChatTranslator-<version>.zip` from the [Releases](../../releases) page.
2. Unzip it into your game's AddOns folder, so that you get
   - 1.12.1: `World of Warcraft\Interface\AddOns\ChatTranslator\ChatTranslator.toc`
   - 1.14 Classic: `World of Warcraft\_classic_era_\Interface\AddOns\ChatTranslator\ChatTranslator_Classic.toc`
3. Restart the game (a `/reload` is not enough when the addon is new or gained files), and make sure ChatTranslator is ticked in the AddOns list at character select.

On 1.14 the Classic toc says `## Interface: 11402` (1.14.2). If your client shows the addon as "out of date", tick **Load out of date AddOns**, or type `/dump select(4, GetBuildInfo())` in game and put that number after `## Interface:` in `ChatTranslator_Classic.toc`.

## The panel

A small panel shows when the game starts. Drag it anywhere; it remembers where you put it.

| Control | What it does |
|---|---|
| **ON / OFF** (top right) | turns all translation on or off |
| **CZ** button | click to flip between `CZ > EN` (Czech chat shown in English) and `EN > CZ` (English chat shown in Czech) |
| **SK** button | click to flip between `SK > EN` (Slovak chat shown in English) and `EN > SK` (English chat shown in Slovak) |
| **x** | hides the panel (`/ct ui` brings it back) |

Cyan means "shown in English", gold means "shown in Czech/Slovak". The start setting is `CZ > EN` and `SK > EN`. Hover a button to see what it does.
With both `EN > CZ` and `EN > SK` on, an English line gets two translations, marked (CZ) and (SK).

## Minimap button

Click it to show or hide the panel. Drag it to move it around the minimap. `/ct minimap` hides or shows the button.

## Copying a translation

Every translation ends with a blue **[copy]**. Click it and a box opens with the text already selected: press **Ctrl+C**, then **Esc**. `/ct copy` does the same for the last translation.
On clients that let addons write to the clipboard directly, the text is copied straight away and the box says so; if the game blocks that, the addon stops trying and just uses the box.

## Commands

| Command | What it does |
|---|---|
| `/ct` | list of commands |
| `/ct on` / `/ct off` | turn translation on or off |
| `/ct ui` | show or hide the panel; `/ct ui reset` puts it back in the middle |
| `/ct minimap` | hide or show the minimap button |
| `/ct copy` | copy the last translation |
| `/ct way csen \| encs \| sken \| ensk` | switch one direction on or off (CZ→EN, EN→CZ, SK→EN, EN→SK) |
| `/ct lang en \| sk \| cs \| both \| bothcs` | quick presets (`en`: Czech/Slovak shown in English, `sk`: English shown in Slovak, `cs`: English shown in Czech) |
| `/ct test <text>` | translate a line now, e.g. `/ct test hladam tanka na deadmines` |
| `/ct accents on \| off` | show or strip č š ž ľ (use `off` if they show as boxes) |
| `/ct frame <1-7>` | chat window to print in |
| `/ct ratio <0-100>` | how much of a line must be understood before it is shown (default 30; lines with č š ž ľ … are always shown) |
| `/ct type <say, yell, whisper, party, raid, guild, channel, battleground> on \| off` | turn one chat type on or off |
| `/ct self on \| off` | translate your own messages too |
| `/ct status` | show the current settings and version |

`/chattranslator` works as well.

## Known limits

- This is a **phrase and word translator, not a full machine translator**. Common game chat comes out well; long or unusual sentences may get odd word order, missing "a/the", or words left untranslated (shown in grey).
- Slovak and Czech are often written the same way, so some lines are tagged `[SK/CZ]` instead of one language. On 732 test lines the tag was right on 550, `[SK/CZ]` on 182, and wrong on none.
- Only **Slovak and Czech ↔ English**. Other languages are not translated.
- The word lists make the addon use about **33 MB of memory** and add about **4 seconds** to loading.
- New words can be added by hand in `Data_skEN.lua` (Slovak/Czech → English), `Data_enSK.lua` (English → Slovak) and `Data_enCS.lua` (English → Czech). Then `/console reloadui` on 1.12 or `/reload` on 1.14.
- Not yet checked in game: whether the quoted text of a translation (the copy link) is clickable on every 1.12 chat setup, and battleground chat on 1.14.2.

## Credits and licenses

**ChatTranslator** was made by **L** ([@Smopraq](https://github.com/Smopraq)).

The addon is under two licenses:

- **Program code** (`Compat.lua`, `Context.lua`, `Core.lua`, `EnGrammar.lua`, `Main.lua`, `Natural.lua`, `Phrases.lua`, `Polish.lua`, `Reflexive.lua`, `Slang.lua`, `UI.lua`, the `.toc` files): [MIT](LICENSE).
- **Data files** (`ChatTranslator/Data_*.lua`): [Creative Commons Attribution-ShareAlike 4.0](LICENSE-DATA.txt) (CC BY-SA 4.0). If you share or change these files, keep this credit and share them under the same license.

The data files use material from these sources (the first two are licensed CC BY-SA 4.0):

- **English Wiktionary** ([en.wiktionary.org](https://en.wiktionary.org)), by the Wiktionary contributors, as extracted by [kaikki.org / wiktextract](https://kaikki.org) (Tatu Ylonen). Used in `Data_skWiki.lua`, `Data_csWiki.lua`, `Data_csVerbs.lua`, `Data_csWords.lua`, `Data_forms.lua` (partly, the rest of it is hand-written) and `Data_gender.lua` (Slovak and Czech words, verb forms, noun/adjective forms and noun genders). The words were selected and reformatted, and the English meanings shortened, for in-game lookup. License: [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).
- **FrequencyWords** by Hermit Dave ([github.com/hermitdave/FrequencyWords](https://github.com/hermitdave/FrequencyWords)), word frequency lists built from OpenSubtitles. Used to choose which Wiktionary words to include, and to build `Data_lang.lua` (which words tell Slovak, Czech and English apart; accents removed, words filtered by frequency). License of the lists: [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0/).
- **Tatoeba** ([tatoeba.org](https://tatoeba.org)), sentences and translations by the Tatoeba contributors, license [CC BY 2.0 FR](https://creativecommons.org/licenses/by/2.0/fr/). Short phrases in `Data_phrases.lua` were learnt from its Slovak-English and Czech-English sentence pairs.
- **OpenSubtitles v2018 and v2024** ([opensubtitles.org](http://www.opensubtitles.org/)), via [OPUS](https://opus.nlpl.eu) (P. Lison and J. Tiedemann, 2016, OpenSubtitles2016: Extracting Large Parallel Corpora from Movie and TV Subtitles, LREC 2016). The most common translations of short everyday lines, in `Data_lines.lua` and `Data_phrases.lua`, and of single words, in `Data_words.lua` and `Data_senses.lua` (Tatoeba was used for those files too).
- **CCAligned v1**, via [OPUS](https://opus.nlpl.eu) (A. El-Kishky et al., 2020, CCAligned: A Massive Collection of Cross-Lingual Web-Document Pairs, EMNLP 2020). Used to learn single words in `Data_words.lua` and `Data_senses.lua`.

The other data files (`Data_enSK.lua`, `Data_enCS.lua`, `Data_skEN.lua`, `Data_skVerbs.lua`, `Data_skWords.lua`, `Data_csSK.lua`, `Data_Shared.lua`) are written by hand for this addon and are released under CC BY-SA 4.0 together with the rest of the data.

World of Warcraft is a trademark of Blizzard Entertainment. This addon is not made by or affiliated with Blizzard.
