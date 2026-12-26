-- ChatTranslator: English grammar of the finished line (0.8.50).
-- Slovak / Czech -> English only. The steps before this one choose the words;
-- this one looks at the English sentence alone and mends its grammar: word
-- order, doubled subjects, articles, double negatives. Every rule was tried
-- on 16,000 real sentences (tools/polish) and is kept only if it helps.
local CT = ChatTranslator
local strsub, strfind, strlen, strgsub, strlower, strupper = string.sub, string.find, string.len, string.gsub, string.lower, string.upper
local tgetn, tinsert, tremove, tconcat = table.getn, table.insert, table.remove, table.concat
local function set(s) local t = {} for w in CT.gfind(s, "%S+") do t[w] = true end return t end

local SUBJ = set("i you he she it we they")
local OBJ = set("me him her us them")
local OBJ2 = set("me him us them")
local DET = set("a an the my your his her its our their this that these those some any no every each another")
local THIS = set("this that these those the a an my your his its our their every each another some any no")
local BE = set("is are was were am be been isn't aren't wasn't weren't")
local MODAL = set("can could will would should must can't couldn't won't wouldn't shouldn't may might let's cannot "
    .. "i'll you'll he'll she'll it'll we'll they'll i'd you'd he'd she'd we'd they'd don't doesn't didn't do did")
local TOV = set("have has had want wants wanted need needs needed try tries tried going like likes liked love hate afraid "
    .. "ready able supposed start started begin began forgot forget came come went go refuse refused decided plan planned hope learn managed")
local PREP = set("of to in on at for with from by about into over under after before behind near between through against without around during "
    .. "until till since like as than across along toward towards inside outside onto off up down out except beside besides per")
local CONJ = set("and or but if when while because that who which what where why how until unless so than as before after since though although whether then")
local TIME = set("time day night morning evening afternoon week month year moment second minute hour today tomorrow yesterday tonight "
    .. "now then summer winter spring autumn weekend sunday monday tuesday wednesday thursday friday saturday age days weeks months years hours minutes times way")
local ADV = set("already also always never still just really very too so only again soon now then here there often sometimes maybe probably "
    .. "perhaps definitely certainly actually finally almost even once ever well immediately currently usually together today tomorrow yesterday tonight "
    .. "quickly slowly completely exactly simply suddenly surely alone anymore yet later")
local MASS = set("water food money time gold silver blood work help luck fun love hate peace war life death music news information advice "
    .. "progress experience knowledge evidence air fire ice snow rain weather milk beer wine coffee tea sugar salt bread meat fish cheese rice "
    .. "sleep school home church bed prison jail hospital town college university class court lunch dinner breakfast supper heaven hell god earth "
    .. "space nature history science magic power energy light darkness silence noise pain fear hope faith courage justice freedom truth trouble "
    .. "damage health sex traffic garbage trash stuff equipment furniture gear loot armor ammunition ammo paper wood metal iron steel glass plastic "
    .. "oil gas electricity smoke dust sand grass land ground people police everybody everyone somebody someone nobody nothing something anything "
    .. "everything one mine yours ours theirs hers it bullshit shit crap nonsense business stress guilt evil good bad dead alive fine ok okay "
    .. "sorry sure glad happy mad angry english german french russian chinese japanese slovak czech american art poetry literature math physics "
    .. "mathematics chemistry biology medicine baseball football hockey basketball golf tennis chess poker soccer research proof treatment "
    .. "torture murder suicide revenge treason dad mom mama papa santa christmas easter halloween midnight noon dawn dusk today tomorrow "
    .. "respect taste access poor rich drunk blind deaf sick ill weak brave stupid crazy ore pork beef bacon chicken chocolate praise value mana entrance upside damn secret fundamental pants television waste morphine mayor kid yesterday tonight lot lots much many more most less least enough half none all both same other others next last first second third "
    .. "right left wrong true false free full empty open cold hot warm cool safe late early ready able quiet calm clear normal special perfect "
    .. "human cancer hunger poverty chaos fashion politics religion society culture reality mankind humanity heroin cocaine alcohol "
    .. "part king queen president captain leader head kind sort type fault case and or clothing hair skin flesh property "
    .. "responsible necessary possible impossible important ridiculous")
local STATIVE_ADJ = set("tired married worried supposed done gone fired lost drunk hurt invited scared interested excited engaged born "
    .. "prepared used allowed bored disappointed surprised pleased confused left injured wounded arrested busted screwed fucked finished "
    .. "dressed stuck sold broken closed locked divorced obsessed involved convinced kidnapped wanted welcomed required needed killed")
local WHO = set("man woman person people guy guys men women boy girl girls boys someone somebody anyone anybody everyone everybody nobody friend "
    .. "friends player players healer tank priest mage warrior child children kid kids father mother brother sister wife husband doctor cop those one")

local E   -- word lists of Core.lua
-- what a word can be
local function tag(w)
    local t = { w = w, l = strlower(w) }
    local l = t.l
    if strfind(w, "[\1\2]") then t.x = true; return t end
    if strfind(w, "^%d") then t.num = true; return t end
    if SUBJ[l] then t.subj = true end
    if OBJ[l] then t.obj = true end
    if DET[l] then t.det = true end
    if PREP[l] then t.prep = true end
    if CONJ[l] then t.conj = true end
    if ADV[l] then t.adv = true end
    if BE[l] then t.be = true end
    if MODAL[l] then t.modal = true end
    if t.subj or t.det or t.prep or t.conj or t.adv or t.be or t.modal or OBJ2[l] then return t end
    if E.noun[l] then t.n = true end
    if E.plural[l] and not E.noun[l] or l == "people" or l == "children" or l == "men" or l == "women" or l == "police" then t.pl = true end
    if E.adj[l] then t.adj = true end
    if CT.englishBase[l] then t.past = true end
    if CT.VERBS[l] then t.v = true end
    if CT.progIngSet[l] or strfind(l, "..ing$") then t.ing = true end
    if strfind(l, "s$") and (CT.VERBS[strsub(l, 1, -2)] or strfind(l, "es$") and CT.VERBS[strsub(l, 1, -3)]) then t.vs = true end
    if strfind(w, "^%u") and not (t.n or t.pl or t.adj or t.v or t.past or t.vs or t.ing) then t.name = true end
    if strfind(l, "'s$") then t.poss = true end
    return t
end
-- end of the noun group that starts at i ("my old sword"), its last word; nil if none
local function group(T, i)
    local n = tgetn(T)
    local j, det = i, false
    if not T[j] then return nil end
    if T[j].det or T[j].num then det = true; j = j + 1 end
    if j > i and T[j] and T[j].num then j = j + 1 end
    while T[j] and (T[j].adj or T[j].poss) and T[j + 1] and (T[j + 1].adj or T[j + 1].n or T[j + 1].pl or T[j + 1].x or T[j + 1].name or T[j + 1].poss) do j = j + 1 end
    local t = T[j]
    if not t then return nil end
    if t.x or t.name then
        while T[j + 1] and (T[j + 1].x or T[j + 1].name) do j = j + 1 end
        return j, T[j], det
    end
    if t.n or t.pl then
        -- "phone number"
        if T[j + 1] and t.n and (T[j + 1].n or T[j + 1].pl) and not T[j + 1].v and not T[j + 1].vs and not T[j + 1].past then j = j + 1 end
        return j, T[j], det
    end
    return nil
end
local function cut(T, a, b)
    local r = {}
    for i = a, b do tinsert(r, T[a]); tremove(T, a) end
    return r
end
local function paste(T, at, r)
    for i = 1, tgetn(r) do tinsert(T, at + i - 1, r[i]) end
end
local function word(T, i, w) T[i] = tag(w) end
local FULL = { ["he's"] = "is", ["she's"] = "is", ["it's"] = "is", ["they're"] = "are", ["he'll"] = "will", ["she'll"] = "will", ["it'll"] = "will",
    ["they'll"] = "will", ["he'd"] = "would", ["she'd"] = "would", ["they'd"] = "would", ["they've"] = "have" }
local SUBJ3 = { he = 3, she = 3, it = 3, they = 6, ["he's"] = 3, ["she's"] = 3, ["it's"] = 3, ["they're"] = 6, ["he'll"] = 3, ["she'll"] = 3, ["it'll"] = 3,
    ["they'll"] = 6, ["he'd"] = 3, ["she'd"] = 3, ["they'd"] = 6, ["they've"] = 6 }
local NEEDOBJ = set("have has had take takes took see sees saw want wants wanted need needs needed get gets got buy buys bought sell sells sold kill kills killed "
    .. "find finds found bring brings brought give gives gave know knows knew love loves loved hate hates hated make makes made do does did put puts "
    .. "hear hears heard send sends sent steal steals stole lose loses lost use uses used finish finishes finished solve solved hold holds held "
    .. "remember remembers remembered call calls called catch caught choose chose wear wears wore build built read reads write writes wrote "
    .. "break breaks broke fix fixed destroy destroyed open opened close closed save saved protect protected ")

local NOTSUBJ = set("nevertheless apparently supposedly really whatever anyone whoever anybody whole however furthermore otherwise meanwhile besides obviously fortunately unfortunately no yes well okay ok hey sir")
local R = {}
CT.polishRules = R
-- "we have to this thing to stop" = we have to stop this thing
R.obj = function(T, ask)
    local i = 1
    while i <= tgetn(T) - 2 do
        local t, a = T[i], nil
        if t.modal and t.l ~= "do" and t.l ~= "did" and not (ask and (i == 1 or T[i - 1].conj)) then a = i + 1
        elseif TOV[t.l] and T[i + 1].l == "to" then a = i + 2 end
        if a and T[a] and T[a].l ~= "like" and T[a].l ~= "come" and T[a].l ~= "than" then
            -- a small word between ("have to again this ...") stays in front
            local p = a
            local e
            if OBJ2[T[p].l] or T[p].l == "it" or T[p].l == "you" and a > i + 1 then e = p
            elseif T[p].l == "her" and T[p + 1] and (T[p + 1].l == "to" or T[p + 1].v and not T[p + 1].n) then e = p
            elseif T[p].prep and T[p].l ~= "to" and T[p].l ~= "up" and T[p].l ~= "off" and T[p].l ~= "out" and T[p].l ~= "down" and T[p + 1] then
                if OBJ[T[p + 1].l] or T[p + 1].l == "it" or T[p + 1].l == "you" then e = p + 1 else e = group(T, p + 1) end
            elseif not T[p].v or T[p].det then e = group(T, p) end
            if e and T[e + 1] then
                local v = e + 1
                local to = T[v].l == "to"
                if to then v = v + 1 end
                local tv = T[v]
                if tv and tv.v and not tv.prep and (to or not tv.n or T[p].obj or T[p].det) and tv.l ~= "be" and not (tv.l == "come" or tv.l == "go" or tv.l == "like" or tv.l == "face") and not (T[v + 1] and (T[v + 1].be or T[v + 1].modal))
                   and not (t.l == "let's") then
                    local obj = cut(T, p, e)
                    if to then tremove(T, p) end
                    -- "give it", "pick up the sword"
                    local at = p + 1
                    if T[at] and (T[at].l == "up" or T[at].l == "off" or T[at].l == "out" or T[at].l == "down" or T[at].l == "back") and tgetn(obj) > 1 then at = at + 1 end
                    paste(T, at, obj)
                end
            end
        end
        i = i + 1
    end
end
-- "them I'll bring" = I'll bring them; "this thing I don't know"
R.front = function(T)
    for i = 1, tgetn(T) - 2 do
        local t = T[i]
        if (i == 1 or T[i - 1].conj or T[i - 1].adv or OBJ2[t.l] and not (T[i - 1].v or T[i - 1].past or T[i - 1].vs or T[i - 1].prep or T[i - 1].ing or T[i - 1].be or T[i - 1].l == "let")) and (OBJ2[t.l] or t.l == "it" or t.l == "this") then
            local s = T[i + 1]
            local _, _, sp = strfind(s.l, "^(%a+)")
            if s and (SUBJ[sp or ""]) and s.l ~= "it" and not (t.l == "it" and s.be) and not strfind(s.l, "'s$") and not strfind(s.l, "'re$") and s.l ~= "i'm" then
                local v = i + 2
                while T[v] and (T[v].modal or T[v].adv or T[v].l == "to" or TOV[T[v].l] and T[v + 1] and T[v + 1].l == "to") do v = v + 1 end
                local tv = T[v]
                if tv and (tv.v or tv.past or tv.vs) and not tv.be and not (T[v + 1] and (OBJ[T[v + 1].l] or T[v + 1].det or T[v + 1].l == "it" or T[v + 1].be)) then
                    local o = cut(T, i, i)
                    paste(T, v, o)
                    return
                end
            end
        end
    end
end
-- "the boss he wants" = the boss wants; "a car he bought" = he bought a car
R.twice = function(T)
    for i = 1, tgetn(T) - 2 do
        if i == 1 or T[i - 1].conj and T[i - 1].l ~= "what" and T[i - 1].l ~= "how" and T[i - 1].l ~= "which" and T[i - 1].l ~= "than" and T[i - 1].l ~= "where" and T[i - 1].l ~= "as" then
            local s = i
            if i == 1 and T[1].adv then s = 2 end
            local e, h, det = group(T, s)
            if e and i == 1 and not det and (T[1].l == "not" or h.l == "only" or h.l == "rather" or h.l == "fast" or h.l == "well" or strfind(h.l, "ly$")) then e = nil end
            if e and not TIME[h.l] and not NOTSUBJ[h.l] and not (h.x and strlen(h.w) < 5) and not (h.l == "thing" or h.l == "things" or h.l == "all") then
                local p = e + 1
                if T[p] and T[p].adv and T[p].l ~= "then" and T[p].l ~= "so" and T[p].l ~= "here" and T[p].l ~= "there" and T[p].l ~= "ever" then p = p + 1 end
                local pr = T[p]
                local k = pr and SUBJ3[pr.l]
                if k and T[p + 1] and h.l ~= "that" and not h.adj and not (pr.l == "it" and (not det or h.v)) and not (e == s and h.v and not h.n) then
                    local v = T[p + 1]
                    local rest = FULL[pr.l]
                    local two = rest and T[p + 1] or T[p + 2]
                    local plural = h.pl and true or false
                    local after = T[p + 2]
                    local trans = NEEDOBJ[v.l] and not after and not rest
                    if trans then
                        -- the noun is what he bought
                        if e >= s then
                            local o = cut(T, s, e)
                            paste(T, tgetn(T) + 1, o)
                            return
                        end
                    elseif (k == 6) == plural then
                        if rest then word(T, p, rest) else tremove(T, p) end
                        return
                    end
                end
            end
        end
    end
end
-- "it's attack" = it's an attack, "that was big mistake" = a big mistake
local function vowel(w) return strfind(w, "^[aeio]") and not strfind(w, "^one") and not strfind(w, "^eu") or strfind(w, "^un[^i]") or strfind(w, "^u[lpmgn]") and not strfind(w, "^uni") or strfind(w, "^hour") or strfind(w, "^hon") end
local ISW = set("is was isn't wasn't it's that's he's she's i'm you're there's this")
R.article = function(T, ask)
    local i = 1
    while i < tgetn(T) do
        local t = T[i]
        local a
        if (t.l == "is" or t.l == "was" or t.l == "isn't" or t.l == "wasn't" or t.l == "be") then a = i + 1
            -- "was it pleasant surprise?"
            if (i == 1 or T[i - 1].conj) and T[a] and (T[a].subj or (T[a].l == "this" or T[a].l == "that") and T[a + 1] and not T[a + 1].n) then a = a + 1 end
        elseif t.l == "it's" or t.l == "that's" or t.l == "this's" or t.l == "he's" or t.l == "she's" or t.l == "i'm" or t.l == "there's" then a = i + 1
        elseif (t.l == "are" or t.l == "were") and T[i - 1] and T[i - 1].l == "you" or t.l == "you're" then a = i + 1 end
        if a and T[a] then
            while T[a] and (T[a].l == "really" or T[a].l == "just" or T[a].l == "not" or T[a].l == "only" or T[a].l == "still" or T[a].l == "also" or T[a].l == "probably" or T[a].l == "definitely") do a = a + 1 end
            local first = a
            if T[a] and (T[a].l == "very" or T[a].l == "pretty" or T[a].l == "quite") then a = a + 1 end
            local j = a
            while T[j] and T[j].adj and not MASS[T[j].l] and T[j + 1] and (T[j + 1].adj or T[j + 1].n) do j = j + 1 end
            local h = T[j]
            if h and T[j + 1] and h.n and T[j + 1].n and not T[j + 1].v and not T[j + 1].past then j = j + 1; h = T[j] end
            local nx = T[j + 1]
            if h and h.n and not h.pl and not MASS[h.l] and not h.name and not h.ing and not (h.adj and j == a) and not strfind(h.l, "ness$") and not strfind(h.l, "ity$") and not strfind(h.l, "ism$")
               and (j > a or not h.past and not h.v and not h.adj) and strfind(h.w, "^%l") and not E.plural[h.l]
               and (not nx or nx.prep or nx.conj or nx.adv) and not (nx and nx.l == "of" and j == a) then
                -- the only one, the best, the difference between, the reason why
                local d = vowel(T[first].l) and "an" or "a"
                for m = a, j do
                    local l = T[m].l
                    if l == "only" or l == "best" or l == "worst" or l == "same" or l == "first" or l == "second" or l == "third" or l == "last" or l == "main" or l == "right" or l == "wrong" or strfind(l, "...est$") and T[m].adj then d = "the" end
                end
                if T[first - 1] and T[first - 1].l == "only" then first = first - 1; d = "the" end
                if nx and (nx.l == "of" or nx.l == "between" or nx.l == "why" or nx.l == "where") then d = "the" end
                tinsert(T, first, tag(d))
            end
        end
        i = i + 1
    end
end
-- "can you turn and to wait" = can you turn and wait
R.andto = function(T)
    local m
    for i = 1, tgetn(T) do
        local t = T[i]
        if t.modal then m = true elseif t.l == "to" and T[i + 1] and T[i + 1].v and not (T[i - 1] and (T[i - 1].l == "and" or T[i - 1].l == "or")) then m = false end
        if m and (t.l == "and" or t.l == "or") and T[i + 1] and T[i + 1].l == "to" and T[i + 2] and T[i + 2].v then tremove(T, i + 1); return end
    end
end
-- "the man which", "first time what" = who, that
R.that = function(T)
    for i = 2, tgetn(T) - 1 do
        local p, t = T[i - 1], T[i]
        if not T[i + 1] then return end
        if (t.l == "which" or t.l == "what" and (p.l == "time" or p.l == "thing")) and (p.n or p.pl) and not (p.v and not p.n) then
            word(T, i, WHO[p.l] and "who" or "that")
        elseif t.l == "what" and T[i + 1].past and p.n and (i == 2 or T[i - 2].det or T[i - 2].adj) then word(T, i, WHO[p.l] and "who" or "that")
        end
    end
end
-- "faithful one's own conviction"
local OWN = { i = "my", you = "your", he = "his", she = "her", we = "our", they = "their", ["i'm"] = "my", ["i'll"] = "my", ["you're"] = "your", ["you'll"] = "your",
    ["he's"] = "his", ["he'll"] = "his", ["she's"] = "her", ["she'll"] = "her", ["we're"] = "our", ["we'll"] = "our", ["they're"] = "their", ["they'll"] = "their" }
R.own = function(T, ask, S)
    for i = 1, tgetn(T) do
        if not T[i] then return end
        if OWN[T[i].l] then S.who = OWN[T[i].l] end
        if (T[i].l == "one's" or T[i].l == "ones's") and T[i + 1] and not T[i + 1].prep then
            word(T, i, S.who or "your")
            if T[i + 1].l == "own" and T[i + 2] and not (T[i + 2].n or T[i + 2].pl or T[i + 2].adj or T[i + 2].x) then tremove(T, i + 1) end
        end
    end
end
-- "I don't have nothing" = anything
local NEG = set("don't doesn't didn't can't couldn't won't wouldn't isn't aren't wasn't weren't haven't hasn't hadn't shouldn't never nobody cannot")
local ANY = { nothing = "anything", nobody = "anybody", nowhere = "anywhere", none = "any", never = "ever", no = "any" }
R.neg = function(T)
    local neg
    for i = 1, tgetn(T) do
        local l = T[i].l
        if neg and ANY[l] and not (T[i - 1].l == "for" or T[i - 1].l == "do" and l == "nothing" or T[i - 1].l == "there's") and not (l == "no" and (T[i + 1] == nil or T[i + 1].l == "longer")) then word(T, i, ANY[l])
        elseif NEG[l] then neg = true
        elseif T[i].conj and l ~= "and" and l ~= "or" then neg = false end
    end
end
-- "thought you are" (myslel jste) = you thought; "you are you are"
R.youare = function(T, ask, S)
    if not S.past then return end
    local i = 1
    while i < tgetn(T) do
        local two = T[i].l == "you" and T[i + 1].l == "are"
        if two or T[i].l == "you're" and i > 1 then
            -- another verb in the same clause?
            local n = two and 2 or 1
            local a, b = i, i
            while a > 1 and not T[a - 1].conj do a = a - 1 end
            while T[b + 1] and not T[b + 1].conj do b = b + 1 end
            local own, past, drop
            local nx1, nx2 = T[i + n], T[i + n + 1]
            -- "you are a genius", "you are late": a real "are"
            local real = not nx1 or nx1.det or nx1.num or nx1.adj or nx1.ing or nx1.x or nx1.poss or STATIVE_ADJ[nx1.l] or nx1.l == "not" or nx1.l == "here" or nx1.l == "there" or nx1.name
                or nx1.n and not nx1.past or nx1.prep and nx1.l ~= "with" and nx1.l ~= "to" or nx1.adv and (not nx2 or nx2.det or nx2.adj or nx2.n or nx2.ing or nx2.prep or nx2.adv or nx2.x or nx2.conj or STATIVE_ADJ[nx2.l])
            for m = a, b do
                if (m < i or m >= i + n) and not real then
                    local t, nx = T[m], T[m + 1]
                    local _, _, c = strfind(t.l, "^(%a+)'")
                    if m > i and (t.l == "he" or t.l == "she") and nx and nx.past and not past then past = m; drop = true
                    elseif m > i and c and SUBJ[c] and c ~= "it" or m > i and t.subj and t.l ~= "it" and nx and (nx.past or nx.modal or nx.v or nx.be) then own = m
                    elseif t.past and not t.adj and not t.n and not STATIVE_ADJ[t.l] and not past and not (T[m - 1] and (T[m - 1].be and m - 1 ~= i + 1 or T[m - 1].l == "have" or T[m - 1].l == "has" or T[m - 1].l == "had" or T[m - 1].l == "i've" or T[m - 1].l == "who" or T[m - 1].l == "that" and T[m - 2] and T[m - 2].n or T[m - 1].l == "which" or T[m - 1].subj)) then past = m
                    elseif (t.l == "didn't" or t.l == "wouldn't") and not (T[m - 1] and T[m - 1].subj) then past = m end
                end
            end
            if past and past > i then
                if drop then tremove(T, past) end
                if T[past] and T[past].l == "didn't" and ask then
                    for _ = 1, n do tremove(T, i) end
                    tinsert(T, past - n + 1, tag("you"))
                else
                    if two then tremove(T, i + 1) else word(T, i, "you") end
                end
                return
            elseif own then
                for _ = 1, n do tremove(T, i) end
                i = i - 1
            elseif past then
                for _ = 1, n do tremove(T, i) end
                tinsert(T, T[past].l == "didn't" and ask and past + 1 or past, tag("you"))
                return
            end
        end
        i = i + 1
    end
end
-- "I him saw" = I saw him, "who me stole", "I it don't know"
R.mid = function(T)
    for i = 1, tgetn(T) - 2 do
        local t, o = T[i], T[i + 1]
        if (t.subj or t.l == "who" or t.l == "to" and o.l ~= "me" and o.l ~= "him" and o.l ~= "us" and o.l ~= "them") and (OBJ2[o.l] or o.l == "it" and t.l ~= "to") and not (T[i - 1] and (T[i - 1].be or T[i - 1].l == "let" or T[i - 1].l == "with" or T[i - 1].modal and T[i - 1].l ~= "that")) then
            local v = i + 2
            while T[v] and (T[v].modal or T[v].adv or T[v].l == "have" and T[v + 1] and T[v + 1].past) do v = v + 1 end
            local tv = T[v]
            if tv and not tv.be and (tv.v or tv.past or tv.vs) and not (T[v + 1] and (OBJ[T[v + 1].l] or T[v + 1].l == "it" or T[v + 1].be)) then
                local c = cut(T, i + 1, i + 1)
                paste(T, v, c)
                return
            end
        end
    end
end
-- "the only way them to kill" = the only way to kill them
R.way = function(T)
    for i = 2, tgetn(T) - 2 do
        local p, o = T[i - 1], T[i]
        if (OBJ2[o.l] or o.l == "it") and T[i + 1].l == "to" and T[i + 2].v and (p.n and not p.v or p.adj or p.l == "glad") and not p.ing and not (T[i + 3] and (T[i + 3].det or OBJ[T[i + 3].l] or T[i + 3].l == "it")) then
            local c = cut(T, i, i)
            paste(T, i + 2, c)
            return
        end
    end
end
-- "the best I've ever he saw"
R.ever = function(T)
    for i = 1, tgetn(T) - 2 do
        if T[i].l == "ever" and T[i + 1].subj and T[i + 2].past then tremove(T, i + 1); return end
    end
end
local SMALL = {
    { " an or two ", " one or two " }, { " a or two ", " one or two " }, { " every of ", " each of " }, { " the others (%l+)", function(w) if E.noun[w] or E.plural[w] then return " the other " .. w end return " the others " .. w end },
    { " it are ", " they are " }, { " there he has to be ", " there has to be " }, { " me or ([sh]h?e) ", function(p) return " me or " .. (p == "he" and "him" or "her") .. " " end },
    { " in the life ", " in my life " }, { " have right to ", " have the right to " }, { " has right to ", " has the right to " },
    { " have a lot of to ", " have a lot to " }, { " on right place ", " in the right place " }, { " of that what ", " of what " }, { " that them ", " that they " },
    { " not even i don't ", " i don't even " },
}
R.small = function(T)
    local s = " "
    for i = 1, tgetn(T) do s = s .. T[i].w .. " " end
    local o = s
    for i = 1, tgetn(SMALL) do s = strgsub(s, SMALL[i][1], SMALL[i][2]) end
    if s ~= o then
        for i = tgetn(T), 1, -1 do tremove(T, i) end
        for w in CT.gfind(s, "%S+") do tinsert(T, tag(w)) end
    end
end
-- "if you'll come" = if you come, "when he'll arrive" = when he arrives
local IFW = set("if when until till unless before while whenever")
local KNOWW = set("know knows knew ask asks asked wonder tell me us him say sure idea remember see")
local WILL = { ["i'll"] = "i", ["you'll"] = "you", ["he'll"] = "he", ["she'll"] = "she", ["it'll"] = "it", ["we'll"] = "we", ["they'll"] = "they" }
local function third(v)
    if v == "have" then return "has" elseif v == "do" then return "does" elseif v == "go" then return "goes" end
    if strfind(v, "[sx]$") or strfind(v, "[cs]h$") then return v .. "es" end
    if strfind(v, "[^aeiou]y$") then return strsub(v, 1, -2) .. "ies" end
    return v .. "s"
end
R.cond = function(T, ask)
    for i = 1, tgetn(T) - 2 do
        if not T[i + 2] then return end
        local l = T[i].l
        if (IFW[l] or l == "as" and i > 2 and T[i - 1].l == "soon") and not (T[i - 1] and KNOWW[T[i - 1].l]) and not (ask and i == 1 and l == "when") then
            local p = i + 1
            if T[p].adv and T[p].l ~= "then" or T[p].l == "that" then p = p + 1 end
            local t, v = T[p], T[p + 1]
            local su, at
            if t and WILL[t.l] then su = WILL[t.l]; at = p + 1
            elseif t and t.subj and v and v.l == "will" then su = t.l; at = p + 2 end
            local vb = at and T[at]
            if vb and vb.adv and T[at + 1] then at = at + 1; vb = T[at] end
            if vb and (vb.v or vb.l == "be") and vb.l ~= "excuse" and not (T[at + 1] and T[at + 1].l == "play") then
                local w = vb.l
                if w == "be" then w = su == "i" and "am" or (su == "he" or su == "she" or su == "it") and "is" or "are"
                elseif su == "he" or su == "she" or su == "it" then w = third(w) end
                word(T, at, w); word(T, p, su)
                if v.l == "will" and t.subj then tremove(T, p + 1) end
            end
        end
    end
end
-- "let they'll decide" = let them decide; "I like to would see" = I would like to see
local OBJF = { i = "me", you = "you", he = "him", she = "her", it = "it", we = "us", they = "them" }
R.let = function(T)
    for i = 1, tgetn(T) - 2 do
        local t, n = T[i], T[i + 1]
        if not T[i + 2] then return end
        if t.l == "let" and WILL[n.l] and T[i + 2].v then word(T, i + 1, OBJF[WILL[n.l]])
        elseif t.l == "like" and n.l == "to" and T[i + 2].l == "would" and i > 1 and T[i - 1].subj then
            tremove(T, i + 2); tinsert(T, i, tag("would"))
        elseif (t.l == "want" or t.l == "wanted" or t.l == "wants") and n.v and not n.n and not n.adj and not n.past and not (T[i + 2].n and not T[i + 2].v) then tinsert(T, i + 1, tag("to")) end
    end
end
-- "I told you so you can hold" = I told you to hold
local TELL = set("tell told ask asked want wanted allow let allowed force forced order ordered teach taught help helped need needed convince convinced persuade beg begged advise advised wait waiting")
R.soyou = function(T)
    for i = 2, tgetn(T) - 3 do
        local a, b, c = T[i], T[i + 1], T[i + 2]
        if a.l == "so" and b.subj and (c.l == "can" or c.l == "could") and T[i + 3].v and T[i - 1] then
            local o = T[i - 1].l
            if (o == OBJF[b.l]) and (TELL[(T[i - 2] or a).l]) then
                tremove(T, i); tremove(T, i); word(T, i, "to")
                return
            end
        end
    end
end
-- "other things we'll solve tomorrow" = we'll solve other things tomorrow
R.frontnp = function(T)
    local e, h = group(T, 1)
    if not e or TIME[h.l] or h.x or h.name or not (T[1].det or T[1].adj) or h.l == "thing" then return end
    local st = T[e + 1]
    if not st then return end
    local _, _, sp = strfind(st.l, "^(%a+)")
    if not SUBJ[sp or ""] or sp == "it" or st.l == "i'm" or strfind(st.l, "'re$") or strfind(st.l, "'s$") then return end
    local v = e + 2
    while T[v] and (T[v].modal or T[v].adv or T[v].l == "to" or TOV[T[v].l] and T[v + 1] and T[v + 1].l == "to") do v = v + 1 end
    local tv, nx = T[v], T[v + 1]
    if tv and NEEDOBJ[tv.l] and not (nx and not (nx.adv or nx.prep or TIME[nx.l])) and not (T[v - 1] and T[v - 1].l == "ever") then
        local o = cut(T, 1, e)
        paste(T, v - e + 1, o)
    end
end
-- "it number" = that number; "the last ones years" = the last years; "very the special one"
R.ones = function(T)
    local i = 1
    while i < tgetn(T) do
        local t, n = T[i], T[i + 1]
        if (n.l == "ones" or n.l == "one" and T[i - 1] and T[i - 1].l == "the") and T[i + 2] and (t.adj or t.l == "last" or t.l == "next" or t.l == "first" or t.l == "other") and (T[i + 2].n or T[i + 2].pl or T[i + 2].adj) and not T[i + 2].v and not T[i + 2].past then
            tremove(T, i + 1)
        elseif t.l == "it" and (i == 1 or T[i - 1].conj) and n.n and n.l ~= "cost" and not (n.v or n.vs or n.past or n.adj or n.ing or strfind(n.l, "s$")) then
            word(T, i, "that")
        elseif t.l == "very" and n.l == "the" and T[i + 3] and (T[i + 3].l == "one" or T[i + 3].l == "ones") then tremove(T, i + 3); tremove(T, i + 1)
        end
        i = i + 1
    end
end
-- "you are late" = you're late (not "what you are", not at the end)
local SHORT = { ["i am"] = "i'm", ["you are"] = "you're", ["he is"] = "he's", ["she is"] = "she's", ["it is"] = "it's", ["we are"] = "we're", ["they are"] = "they're", ["that is"] = "that's",
    ["there is"] = "there's" }
R.short = function(T)
    local i = 1
    while i < tgetn(T) - 1 do
        local s = SHORT[T[i].l .. " " .. T[i + 1].l]
        if s and not (T[i + 2].l == "that" or T[i + 2].l == "but" or T[i + 2].l == "and") and not (T[i - 1] and (T[i - 1].be or T[i - 1].l == "as" or T[i - 1].l == "than" or T[i - 1].l == "how" or T[i - 1].l == "what" or T[i - 1].l == "where" or T[i - 1].l == "who"))
           and not (T[i].l == "that" and i > 1) then
            word(T, i, s); tremove(T, i + 1)
        end
        i = i + 1
    end
end
local HAVEA = set("have has had having i've you've we've they've need needs needed found find saw got bought gave want wanted")
R.havea = function(T)
    local i = 1
    while i < tgetn(T) do
        local t = T[i]
        if HAVEA[t.l] and T[i + 1] then
            local a = i + 1
            if T[a].l == "you" or OBJ2[T[a].l] then a = a + 1 end
            local first = a
            if T[a] and (T[a].l == "very" or T[a].l == "really" or T[a].l == "such") then a = a + 1 end
            if T[first] and T[first].l == "such" then first = first + 1 end
            local j = a
            while T[j] and T[j].adj and not MASS[T[j].l] and T[j + 1] and (T[j + 1].adj or T[j + 1].n) do j = j + 1 end
            local h, nx = T[j], T[j + 1]
            if j == a and T[first] and T[first].l == "really" then h = nil end
            if h and T[first] and strfind(T[first].w, "^%l") and h.n and not h.pl and not MASS[h.l] and not h.ing and not h.past and not strfind(h.l, "ness$") and not strfind(h.l, "ity$") and not strfind(h.l, "s$")
               and (j > a or not h.v and not h.adj) and strfind(h.w, "^%l") and (not nx or nx.prep or nx.conj or nx.adv) then
                tinsert(T, first, tag(vowel(T[first].l) and "an" or "a"))
            end
        end
        i = i + 1
    end
end
local ORDER = { "ones", "youare", "own", "ever", "small", "let", "obj", "way", "mid", "front", "frontnp", "twice", "soyou", "cond", "andto", "that", "neg", "article", "havea", "short" }
CT.polishOff = {}
local function clause(c, ask, S)
    local T = {}
    for w in CT.gfind(c, "%S+") do tinsert(T, tag(w)) end
    if tgetn(T) < 2 then return c end
    local up = strfind(T[1].w, "^%u") and not T[1].x and T[1].w ~= "I" and not strfind(T[1].w, "^I'") and not T[1].name
    if up then T[1] = tag(strlower(strsub(T[1].w, 1, 1)) .. strsub(T[1].w, 2)) end
    for r = 1, tgetn(ORDER) do
        if not CT.polishOff[ORDER[r]] then R[ORDER[r]](T, ask, S) end
    end
    local o = {}
    for i = 1, tgetn(T) do
        local w = T[i].w
        if w == "i" then w = "I" else w = strgsub(w, "^i'", "I'") end
        o[i] = w
    end
    if up then o[1] = strupper(strsub(o[1], 1, 1)) .. strsub(o[1], 2) end
    return tconcat(o, " ")
end
function CT.polish(s, msg)
    if not CT.VERBS then
        E = CT.getEN(CT.pairs["sk-en"])
        local V = {}
        for p, b in pairs(CT.englishBase) do V[b] = true end
        for b in pairs(CT.progIng) do V[b] = true end
        CT.VERBS = V
    end
    local S = { past = msg and strfind(" " .. strgsub(strlower(CT.stripAccents(msg)), "%p", " ") .. " ", " j?ste? ") or msg and strfind(" " .. strgsub(strlower(CT.stripAccents(msg)), "%p", " ") .. " ", " j?si ") }
    s = strgsub(s, ", that%?$", ", right?")
    local out, pos, len = "", 1, strlen(s)
    while pos <= len do
        local a, b = strfind(s, "%s*[,%.!%?;:\"%(%)]+%s*", pos)
        if not a then a, b = len + 1, len end
        local c, sep = strsub(s, pos, a - 1), strsub(s, a, b)
        out = out .. clause(c, strfind(sep, "?", 1, true), S) .. sep
        pos = b + 1
    end
    return out
end
