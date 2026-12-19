-- ChatTranslator: Data_Shared.lua
-- Language-neutral data shared by every language pair.
-- Dungeon and raid names (with common chat abbreviations) map to the name
-- that is shown in the translation. Players on Kronos use the English
-- names, so the shown name stays English.

local CT = ChatTranslator

CT.shared.dungeons = {
    -- 5-man dungeons
    ["rfc"] = "Ragefire Chasm", ["ragefire"] = "Ragefire Chasm", ["ragefire chasm"] = "Ragefire Chasm",
    ["wc"] = "Wailing Caverns", ["wailing caverns"] = "Wailing Caverns",
    ["dm"] = "Deadmines/Dire Maul", ["deadmines"] = "Deadmines", ["vc"] = "Deadmines",
    ["sfk"] = "Shadowfang Keep", ["shadowfang"] = "Shadowfang Keep", ["shadowfang keep"] = "Shadowfang Keep",
    ["bfd"] = "Blackfathom Deeps", ["blackfathom"] = "Blackfathom Deeps", ["blackfathom deeps"] = "Blackfathom Deeps",
    ["stocks"] = "Stockade", ["stockade"] = "Stockade", ["the stockade"] = "Stockade", ["stockades"] = "Stockade",
    ["gnomer"] = "Gnomeregan", ["gnomeregan"] = "Gnomeregan",
    ["rfk"] = "Razorfen Kraul", ["kraul"] = "Razorfen Kraul", ["razorfen kraul"] = "Razorfen Kraul",
    ["rfd"] = "Razorfen Downs", ["downs"] = "Razorfen Downs", ["razorfen downs"] = "Razorfen Downs",
    ["sm"] = "Scarlet Monastery", ["scarlet"] = "Scarlet Monastery", ["scarlet monastery"] = "Scarlet Monastery",
    ["gy"] = "SM Graveyard", ["graveyard"] = "SM Graveyard", ["sm gy"] = "SM Graveyard",
    ["lib"] = "SM Library", ["library"] = "SM Library", ["sm lib"] = "SM Library",
    ["arms"] = "SM Armory", ["armory"] = "SM Armory", ["sm arms"] = "SM Armory", ["sm armory"] = "SM Armory",
    ["cath"] = "SM Cathedral", ["cathedral"] = "SM Cathedral", ["sm cath"] = "SM Cathedral",
    ["uld"] = "Uldaman", ["ulda"] = "Uldaman", ["uldaman"] = "Uldaman",
    ["zf"] = "Zul'Farrak", ["zul farrak"] = "Zul'Farrak", ["zulfarrak"] = "Zul'Farrak",
    ["mara"] = "Maraudon", ["maraudon"] = "Maraudon",
    ["st"] = "Sunken Temple", ["sunken temple"] = "Sunken Temple", ["temple"] = "Sunken Temple",
    ["brd"] = "Blackrock Depths", ["blackrock depths"] = "Blackrock Depths",
    ["lbrs"] = "Lower Blackrock Spire", ["lower spire"] = "Lower Blackrock Spire",
    ["ubrs"] = "Upper Blackrock Spire", ["upper spire"] = "Upper Blackrock Spire",
    ["dme"] = "Dire Maul East", ["dm east"] = "Dire Maul East",
    ["dmw"] = "Dire Maul West", ["dm west"] = "Dire Maul West",
    ["dmn"] = "Dire Maul North", ["dm north"] = "Dire Maul North",
    ["dm tribute"] = "Dire Maul tribute run", ["tribute"] = "Dire Maul tribute run",
    ["dire maul"] = "Dire Maul",
    ["strat"] = "Stratholme", ["strath"] = "Stratholme", ["stratholme"] = "Stratholme",
    ["ud strat"] = "Stratholme (undead)", ["strat ud"] = "Stratholme (undead)", ["dead side"] = "Stratholme (undead)",
    ["live strat"] = "Stratholme (live)", ["strat live"] = "Stratholme (live)", ["living strat"] = "Stratholme (live)",
    ["scholo"] = "Scholomance", ["scholomance"] = "Scholomance", ["scholo"] = "Scholomance", ["sholo"] = "Scholomance",
    ["baron"] = "Baron run (Stratholme)", ["baron run"] = "Baron run (Stratholme)",
    -- raids
    ["mc"] = "Molten Core", ["molten core"] = "Molten Core",
    ["ony"] = "Onyxia", ["onyxia"] = "Onyxia", ["onyxia's lair"] = "Onyxia",
    ["bwl"] = "Blackwing Lair", ["blackwing lair"] = "Blackwing Lair",
    ["zg"] = "Zul'Gurub", ["zul gurub"] = "Zul'Gurub", ["zulgurub"] = "Zul'Gurub",
    ["aq20"] = "AQ20 (Ruins of Ahn'Qiraj)", ["aq 20"] = "AQ20 (Ruins of Ahn'Qiraj)", ["ruins"] = "AQ20 (Ruins of Ahn'Qiraj)",
    ["aq40"] = "AQ40 (Temple of Ahn'Qiraj)", ["aq 40"] = "AQ40 (Temple of Ahn'Qiraj)",
    ["aq"] = "Ahn'Qiraj",
    ["naxx"] = "Naxxramas", ["naxxramas"] = "Naxxramas",
    ["kazzak"] = "Kazzak", ["azuregos"] = "Azuregos", ["azu"] = "Azuregos",
    ["dragons"] = "Emerald dragons", ["green dragons"] = "Emerald dragons",
    -- battlegrounds
    ["wsg"] = "Warsong Gulch", ["warsong"] = "Warsong Gulch", ["warsong gulch"] = "Warsong Gulch",
    ["ab"] = "Arathi Basin", ["arathi basin"] = "Arathi Basin",
    ["av"] = "Alterac Valley", ["alterac valley"] = "Alterac Valley",
}

-- Words that are the same in every language: shown unchanged and not
-- counted against the "how much of this line did we understand" score.
CT.shared.neutral = {
    ["dps"] = true, ["hp"] = true, ["mp"] = true, ["xp"] = true, ["exp"] = true,
    ["ok"] = true, ["okay"] = true, ["k"] = true, ["kk"] = true,
    ["ubrs"] = true, ["lbrs"] = true, ["mc"] = true, ["bwl"] = true, ["zg"] = true,
    ["boe"] = true, ["bop"] = true, ["ah"] = true, ["gm"] = true,
    ["pvp"] = true, ["pve"] = true, ["npc"] = true, ["dkp"] = true,
    ["haha"] = true, ["hah"] = true, ["hehe"] = true, ["xd"] = true,
    ["lvl"] = true, ["ilvl"] = true, ["aoe"] = true, ["dot"] = true, ["dots"] = true,
    ["x"] = true,
}
