-- ChatTranslator: gamer slang stays as it was typed (0.8.44, more words in 0.8.45), in every
-- direction. "gg" is not "dobrá hra", "brd" is not "Blackrock Depths".
-- Slovak / Czech -> English: the sentence is translated as before (so "do
-- brd" is still a place to go to) and the slang goes back in afterwards.
-- English -> Slovak / Czech: slang is held back like a name or a link.
local CT = ChatTranslator
local strlower, strfind, strgsub, strsub, strlen = string.lower, string.find, string.gsub, string.sub, string.len
local gfind = CT.gfind

local function set(s)
    local t = {}
    for w in gfind(s, "%S+") do t[w] = true end
    return t
end

local KEEP = set("gg ggwp wp gj glhf gl hf lol lmao rofl xd omg omfg wtf brb bbl btw idk imo imho tbh nvm np thx tyvm yw pls plz sry gz gratz grats ding "
    .. "pst wts wtb wtt lf lfg lfm oom dc afk ms cc aoe crit crits mats pots lvl xp exp cd cds hp mp fp hs pala shammy sham ts rekt pwned "
    .. "wsg ab av mc bwl zg aq aq20 aq40 ony naxx strat scholo ubrs lbrs brd dm rfc sfk vc sm rfk rfd ulda uld zf mara st uc og kara "
    .. "irl ench respec bis bg bgs pug pugs fc nerf nerfed noob nub aggro gank ninja dkp gm gkick")
-- only when English is read. "ty" is not here: in Slovak it is "you", so
-- "ty for the group" still becomes a thank you.
local ENGLISH = set("os ez bio dd pot proc wc dps inv invs farm lock rez res ress port summ adds wipe trash sheep kite dispel alt alts ah cod sr hr op los inc lag pat resto")
-- talent trees keep their name next to a class
local SPEC = set("arms fury prot holy shadow frost fire arcane feral resto balance disc combat sub destro affli demo ret elemental enh")
local CLASS = set("mage rogue warrior priest pala paladin druid hunter warlock lock shaman shammy war sham spec tank healer dps")
-- "sm arms", "strat live": the wing belongs to the name
local WINGED = set("sm strat dm")
local WING = set("arms armory lib library gy graveyard cath cathedral live ud undead north east west tribute")
-- a line of nothing but slang and these stays too ("inv pls")
local WITH = set("inv port summ sum summon res rez ress me tank heal healer dps need greed roll pass invite add pull wipe buff and or for")

-- Slovak / Czech read: slang that came out as another word (rez = section,
-- parry = party, stam = I happen, destro = sister, nvm = I don't know)
local HOLD = set("rez parry stam destro nvm")
-- the full name is translated, then the short one goes back in
local ALIAS = { mic = "mikrofon", ony = "onyxia", strat = "stratholme", uc = "undercity" }
-- Slovak or Czech words too (ony = they, uc = teach, strat = lose, st):
-- a place only after a word like "do" / "na", or next to other slang
local PLACE = set("ony")
-- these two only before "sa", "to", "ho" (strat to = lose it, uc sa = learn)
local VERB = set("strat uc")
local OBJ = set("sa se to ho ju ji ich je ma me ta te nas vas ta tu ten toho ti mu")
local BEFORE = set("na do v ve z zo ze lf lfm lfg pre pro cez pres alebo nebo")
local JOIN = set("alebo nebo a")
-- what the translation says for a slang word
local FULL = {
    lol = { "haha" }, xd = { "haha" }, pls = { "please" }, plz = { "please" }, sry = { "sorry" },
    gz = { "congratulations", "congrats" }, gratz = { "congratulations", "congrats" },
    lvl = { "level" }, pala = { "paladin" }, lock = { "warlock" }, cd = { "cooldown", "cd" }, mic = { "microphone" },
    ony = { "onyxia" }, strat = { "stratholme" }, uc = { "undercity", "uc" }, wsg = { "warsong gulch" }, ab = { "arathi basin" },
    av = { "alterac valley" }, mc = { "molten core" }, bwl = { "blackwing lair" }, zg = { "zul'gurub" },
    aq20 = { "aq20 (ruins of ahn'qiraj)" }, aq40 = { "aq40 (temple of ahn'qiraj)" }, aq = { "ahn'qiraj" }, naxx = { "naxxramas" },
    scholo = { "scholomance" }, ubrs = { "upper blackrock spire" }, lbrs = { "lower blackrock spire" }, brd = { "blackrock depths" },
    dm = { "deadmines/dire maul" }, rfc = { "ragefire chasm" }, sfk = { "shadowfang keep" }, vc = { "deadmines" },
    sm = { "scarlet monastery" }, rfk = { "razorfen kraul" }, rfd = { "razorfen downs" }, ulda = { "uldaman" }, uld = { "uldaman" },
    zf = { "zul'farrak" }, mara = { "maraudon" }, st = { "sunken temple" }, wc = { "wailing caverns" },
}

local function words(msg)
    local ws, n = {}, 0
    for a, w, b in gfind(msg, "()([%w'\128-\255]+)()") do
        n = n + 1
        ws[n] = { a = a, b = b, w = w, k = strlower(w) }
    end
    return ws, n
end
local function lfm(k) return strfind(k, "^lf%d+m?$") end

-- called from protect() in Core.lua
function CT.keepSlang(pair, msg, ph)
    local toEnglish = pair.englishGrammar
    local ws, n = words(msg)
    if n == 0 then return msg end
    local any, all = false, true
    for i = 1, n do
        local k = ws[i].k
        local p, x = ws[i - 1] and ws[i - 1].k or "", ws[i + 1] and ws[i + 1].k or ""
        local keep
        if toEnglish then keep = HOLD[k]
        else
            keep = KEEP[k] or ENGLISH[k] or lfm(k) or SPEC[k] and (CLASS[x] or CLASS[p]) or WINGED[p] and WING[k]
        end
        ws[i].keep = keep
        if keep then any = true
        elseif not (WITH[k] or strfind(k, "^ctph%d") or strfind(k, "^%d+[gsk]?$")) then all = false end
    end
    if not any then return msg end
    local out, pos = {}, 1
    for i = 1, n do
        if ws[i].keep or all and not toEnglish and not strfind(ws[i].k, "^ctph") and not strfind(ws[i].k, "^%d") then
            table.insert(out, strsub(msg, pos, ws[i].a - 1))
            table.insert(out, ph(ws[i].w))
            pos = ws[i].b
        end
    end
    table.insert(out, strsub(msg, pos))
    return table.concat(out)
end

-- "ideme na ony": the short name is read as the full one
local function alias(msg)
    local ws, n = words(msg)
    local out, pos = {}, 1
    for i = 1, n do
        local k = ws[i].k
        local full = ALIAS[k]
        if full and PLACE[k] then
            local p, x, y = ws[i - 1] and ws[i - 1].k or "", ws[i + 1] and ws[i + 1].k or "", ws[i + 2] and ws[i + 2].k or ""
            if not (BEFORE[p] or KEEP[p] or lfm(p) or KEEP[x] or JOIN[x] and KEEP[y]) then full = nil end
        end
        if full and VERB[k] and (WINGED[k] and WING[ws[i + 1] and ws[i + 1].k or ""] or OBJ[ws[i + 1] and ws[i + 1].k or ""]) then full = nil end
        if full then
            table.insert(out, strsub(msg, pos, ws[i].a - 1))
            table.insert(out, full)
            pos = ws[i].b
        end
    end
    table.insert(out, strsub(msg, pos))
    return table.concat(out)
end

-- plain, whole-word search in any case
local function findWord(low, what, from)
    while true do
        local a, b = strfind(low, what, from, true)
        if not a then return nil end
        if not strfind(strsub(low, a - 1, a - 1), "[%w\128-\255]") or a == 1 then
            if not strfind(strsub(low, b + 1, b + 1), "[%w\128-\255]") then return a, b end
        end
        from = b + 1
    end
end

-- the slang of the line goes back into the translation
local function putBack(out, msg, opts)
    local ws, n = words(msg)
    local seen = {}
    for i = 1, n do
        local k = ws[i].k
        if WINGED[k] and ws[i + 1] and WING[ws[i + 1].k] then
            local a, b = strfind(out, k == "strat" and "Stratholme %(%a+%)" or k == "sm" and "SM %u%a+" or "Dire Maul %u%a+")
            if a then out = strsub(out, 1, a - 1) .. ws[i].w .. " " .. ws[i + 1].w .. strsub(out, b + 1) end
        end
        for _, full in ipairs(FULL[k] or {}) do
            -- the player typed the full word as well: leave the line alone
            local a, b = findWord(strlower(out), full, seen[full] or 1)
            if a and not findWord(strlower(msg), full, 1) or a and full == k then
                out = strsub(out, 1, a - 1) .. ws[i].w .. strsub(out, b + 1)
                seen[full] = a + strlen(ws[i].w)
                break
            end
        end
        -- slang is not an unknown word: no grey colour
        local us, ue = opts and opts.unknownStart, opts and opts.unknownEnd
        local _, _, num = strfind(k, "^lf(%d+)m$")
        if num then
            us, ue = us or "", ue or ""
            local a, b = strfind(strlower(out), strlower(us .. "lf" .. ue .. " " .. num .. " " .. us .. "m" .. ue), 1, true)
            if not a then a, b = strfind(strlower(out), strlower(us .. "lf" .. ue .. " " .. num .. " have"), 1, true) end
            if a then out = strsub(out, 1, a - 1) .. ws[i].w .. strsub(out, b + 1) end
        elseif us and ue and (KEEP[k] or HOLD[k] or lfm(k)) then
            local a, b = strfind(strlower(out), strlower(us .. ws[i].w .. ue), 1, true)
            if a then out = strsub(out, 1, a - 1) .. ws[i].w .. strsub(out, b + 1) end
        end
    end
    return out
end

local translate = CT.Translate
function CT.Translate(pairId, msg, opts)
    local pair = CT.pairs[pairId]
    if not pair or not msg then return translate(pairId, msg, opts) end
    local src = msg
    if pair.englishGrammar then src = alias(msg) end
    local r1, r2, r3, r4 = translate(pairId, src, opts)
    if type(r1) == "string" then
        if pair.englishGrammar then r1 = putBack(r1, msg, opts) end
        -- "wipe (všetci mŕtvi)": no explanations behind the word
        if not pair.englishGrammar and not strfind(msg, "(", 1, true) then r1 = strgsub(r1, " %([^%(%)]+%)", "") end
        -- "gg everyone", not "Gg everyone"
        local _, _, w = strfind(msg, "^%s*(%l[%w]*)")
        if w and (KEEP[w] or HOLD[w] or lfm(w) or not pair.englishGrammar and ENGLISH[w]) and strlower(strsub(r1, 1, strlen(w))) == w
            and not strfind(strsub(r1, strlen(w) + 1, strlen(w) + 1), "[%w\128-\255]") then
            r1 = w .. strsub(r1, strlen(w) + 1)
        end
    end
    return r1, r2, r3, r4
end
