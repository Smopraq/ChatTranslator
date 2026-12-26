-- ChatTranslator: Natural.lua
-- 0.8.42: Slovak / Czech sentences that English builds in another way.
--   CT.natTokens  before the grammar steps: a table of constructions
--                 ("prišiel som o X" = I lost X, "je mi zima" = I'm cold)
--   CT.natEnglish at the very end: English that is right word by word but
--                 that nobody would write ("I think, that ...")
-- A fault in either must never cost the translation: Core.lua calls both
-- through pcall and counts faults in CT.natErrors.
ChatTranslator = ChatTranslator or {}
local CT = ChatTranslator
local gfind = CT.gfind or string.gfind
local strfind, strsub, strgsub, strlower, strupper = string.find, string.sub, string.gsub, string.lower, string.upper
local strlen = string.len
local tinsert, tremove, tgetn, tconcat = table.insert, table.remove, table.getn, table.concat

local function set(s)
    local t = {}
    for w in gfind(s, "%S+") do t[w] = true end
    return t
end
local function map(s)
    local t = {}
    for ws, v in gfind(s, "(%S+)=(%S+)") do
        for w in gfind(ws, "[^|]+") do t[w] = v end
    end
    return t
end

-- word classes with a value: the person, a number, an English word
local C = {
    HAVE = map("mam=i mas=you ma=he mame=we mate=you maju|maji=they"),
    NHAVE = map("nemam=i nemas=you nema=he nemame=we nemate=you nemaju|nemaji=they"),
    AUX = map("som|jsem=i si|jsi=you sme|jsme=we ste|jste=you"),
    DAT = map("mi|mne=i ti|tebe=you mu|jemu=he jej=she nam=we vam=you im|jim=they"),
    ACC = map("ma|me|mna|mne=i ta|te|teba|tebe=you ho=he ju|ji=she nas=we vas=you ich|je=they"),
    TELL = map("povedz|rekni=tell povedzte|reknete=tell napis=write odkaz|vyrid=tell"),
    HIM = map("mu=him jej|ji=her im|jim=them"),
    TOLD = map("povedal|hovoril|rekl|rikal|vravel|povedala|hovorila|rekla|rikala=x"),
    SHOULD = map("mam=i mas=you ma=he mame=we mate=you maju|maji=they"),
    NSHOULD = map("nemam=i nemas=you nema=he nemame=we nemate=you nemaju|nemaji=they"),
    NUM = map("jednym|jednou|rokom|rokem=a dvoma|dvomi|dvema=two troma|tromi|tremi=three styrmi|ctyrmi=four piatimi|peti=five siestimi|sesti=six siedmimi|sedmi=seven osmimi|osmi=eight deviatimi|deviti=nine desiatimi|deseti=ten par|parou=a_few niekolkymi|nekolika=a_few"),
    UNIT = map("rokmi|rokom|rokem|roky|lety=year mesiacmi|mesiacom|mesicem|mesici=month tyzdnami|tyzdnom|tydnem|tydny=week dnami|dnom|dnem|dny=day hodinami|hodinou=hour minutami|minutou=minute"),
    BE = map("je=pres bolo|bylo=past bude=fut"),
    FEEL = map("zima=cold chladno=cold teplo=warm horko|horuco|vedro=hot smutno=sad trapne=embarrassed lahsie|lehceji=relieved"),
    FEEL2 = map("zle|spatne|blbe=sick lepsie|lepsi|lip|lepe=better dobre|fajn=good mizerne=terrible"),
    VERY = map("velmi|moc|velice|hrozne|strasne|dost=really trochu=a_bit fakt|naozaj|opravdu=really"),
    OURS = map("nas|nasa|nase|nasi|nasej|nasu=our vas|vasa|vase|vasi|vasej|vasu=your"),
    UNITS = map("hodiny|hodin|hodinu=hours minuty|minut|minutu=minutes dni|dny|dnu=days tyzdne|tyzdnov|tydny|tydnu=weeks mesiace|mesiacov|mesice|mesicu=months roky|rokov|let=years"),
    SINCE = map("zaciatku|zacatku=the_beginning rana=this_morning vcera=yesterday obeda=lunch pondelka|pondelku|pondeli=Monday utorka|utorku|utery=Tuesday stredy=Wednesday stvrtka|stvrtku|ctvrtka|ctvrtku=Thursday piatka|piatku|patku=Friday soboty=Saturday nedele=Sunday"),
    SIDE = map("vlavo|nalavo|vlevo|nalevo=on_the_left vpravo|napravo=on_the_right vzadu=in_the_back vpredu=in_the_front hore|nahore=up_there dole=down_there"),
    INSTR = map("nim=him nou|ni=her nimi=them tebou=you vami=you mnou=me nami=us"),
    MORE = map("viac|vic|vyssi=higher menej|min|nizsi=lower"),
    PAIN = map("hlava=headache zub|zuby=toothache brucho|bricho|zaludok=stomachache"),
    GOFOR = map("idem|jdu|zajdem|zajdu|dojdu|skocim=i"),
    KIN = map("otec|tata|tatka=dad mama|mamka|matka=mom brat|bracha|bracho|bratr=brother sestra|segra=sister manzelka=wife zena=wife manzel|muz=husband priatelka|pritelkyne|frajerka|holka=girlfriend priatel|pritel|frajer=boyfriend syn=son dcera|dcerka=daughter deda|dedko=grandpa babka|babicka=grandma sef|sefka=boss pes=dog macka|kocka=cat"),
}

local SUBJ = { i = "I", you = "you", he = "he", she = "she", we = "we", they = "they" }
local OBJ = { i = "me", you = "you", he = "him", she = "her", we = "us", they = "them" }
local POSS = { i = "my", you = "your", he = "his", she = "her", we = "our", they = "their" }
local BE = { i = "I'm", you = "you're", he = "he's", she = "she's", we = "we're", they = "they're" }
local WAS = { i = "I was", you = "you were", he = "he was", she = "she was", we = "we were", they = "they were" }
local AMQ = { i = "am I", you = "are you", he = "is he", she = "is she", we = "are we", they = "are they" }
local THIRD = { he = true, she = true }

-- past participles that are not the past form
local PP = map("do=done go=gone be=been see=seen eat=eaten take=taken give=given write=written forget=forgotten "
    .. "get=gotten come=come run=run know=known drink=drunk speak=spoken steal=stolen break=broken choose=chosen "
    .. "drive=driven ride=ridden fly=flown grow=grown throw=thrown show=shown begin=begun swim=swum sing=sung "
    .. "wake=woken wear=worn fall=fallen beat=beaten hide=hidden become=become try=tried play=played")
local function splitVerb(b)
    local _, _, w, r = strfind(b, "^(%S+)(.*)$")
    return w or b, r or ""
end
local function pp(b)
    local w, r = splitVerb(b)
    if PP[w] then return PP[w] .. r end
    return CT._enPast(b)
end

local function raw(t) return CT.stripAccents(CT.lower(t.orig or "")) end
local function newTok(pair, v)
    local t = CT.orderTables.newTok(pair, v)
    t.phrase = true
    t.nat = true
    return t
end
-- the plain English infinitive of a token, or nil
local function infOf(pair, t)
    if not CT._INF(pair, t) then return nil end
    local e = CT._tokEnglish(pair, t)
    if type(e) ~= "string" or e == "" then return nil end
    return (strgsub(e, "^to ", ""))
end

-- Patterns: words with "|" between spellings (accents left out, as typed or
-- as the Slovak word the Czech one stands for). "?x" may be missing. <NAME>
-- = a class above, @inf = an infinitive, @v = a verb with a person or a past
-- form, * = any words, + = at least one. "^" and "$" = begin and end of the
-- part between two commas.
-- Output: $1, $2 ... = what <..>, @.., * and + caught; $1:subj, :obj, :poss,
-- :be, :was, :amq, :dont, :do, :have (persons), :ing, :base, :pp (verbs).
local RAW = {
    -- a third set
    { "^ kde vobec|vubec si|jsi $", "where are you even" },
    { "^ nemas|nemate niekto|nekdo chut na +", "does anyone feel like $1" },
    { "mi prosim ta|te @inf", "please $1:base me" },
    { "poradit|poradis <DAT>", "advise $1:obj" },
    { "^ nejde|neda ?sa|se dokoncit|dodelat|spravit|splnit $", "it can't be finished" },
    { "^ uz sa|se ?uz neviem|nemuzu|nemozem dockat *", "I can't wait $1" }, { "nemozem|nemuzu sa|se ?uz dockat *", "I can't wait $1" },
    { "^ nemal|nemel|nemala|nemela <AUX> * @inf *", "$1:subj shouldn't have $3:pp $2 $4" },
    { "^ idem|jdu sa|se pozriet|podivat|kouknout do aukcie|aukcii|aukce|ah", "I'm going to check the auction house" }, { "^ idem|jdu sa|se pozriet|podivat|kouknout na +", "I'm going to have a look at $1" }, { "^ idem|jdu sa|se pozriet|podivat|kouknout do +", "I'm going to have a look in $1" },
    { "^ chce sa|se <DAT> <VERY> spat *", "$1:be $2 sleepy $3" }, { "^ chce sa|se <DAT> spat *", "$1:be sleepy $2" },
    { "^ kto|kdo z|ze vas ma volno *", "which of you is free $1" }, { "^ jeden z|ze nas musi", "one of us has to" }, { "^ niekto|nekdo z|ze nas musi", "one of us has to" }, { "jeden|jedna z|ze nas", "one of us" }, { "jeden|jedna z|ze vas", "one of you" },
    { "neodchadzaj|neodchazej|nechod este|jeste", "don't leave yet" },
    { "^ nerad to rikam|hovorim|vravim", "I hate to say it" },
    { "^ kedy|kdy <AUX> naposledy|naposled @past *", "when did $1:subj last $2:base $3" },
    { "^ akeho|jakeho|jakyho|co|ktereho|ktoreho poznam|znam $", "I know" },
    { "hrat na gitaru|kytaru", "play the guitar", inf = true }, { "hrat na klavir|piano", "play the piano", inf = true },
    { "^ vypada|vyzera to $", "it looks like" }, { "^ ze bude prsat $", "it's going to rain" }, { "^ bude prsat *", "it's going to rain $1" },
    { "^ bud rad|rada $", "be glad" }, { "<HAVE> to ?uz za sebou", "$1:subj $1:do have it behind $1:obj" },
    { "stracas|ztracis cas", "you're wasting time" }, { "stracam|ztracim cas", "I'm wasting time" }, { "stracame|ztracime cas", "we're wasting time" },
    { "^ ako|jak casto tu|tady pada|padaji|padaju +", "how often do $1 drop here" },
    { "jednoho|jedneho cecha", "a Czech guy" }, { "jednoho|jedneho slovaka", "a Slovak guy" },
    { "^ ?tak sa|se ?nabuduce|priste lepsie|lip priprav $", "prepare better next time" },
    { "vypadok|vypadek internetu|netu", "an internet outage" },
    { "^ zostalo|ostalo|zustalo|zbylo <DAT> len|jen|uz|jenom +", "$1:subj only have $2 left" }, { "^ zostalo|ostalo|zustalo|zbylo <DAT> +", "$1:subj have $2 left" },
    { "^ to som|jsem necakal|necekal|necakala|necekala *", "I didn't expect that $1" },
    { "^ rad|rada by|bych ?som|jsem sa|se k|ku vam pridal|pridala *", "I'd like to join you $1" },
    { "^ ?len|jen|jenom si robim|delam ?z ?teba|tebe srandu|prdel", "I'm just kidding" }, { "robis|delas si srandu|prdel", "are you kidding" },
    { "^ nemas|nemate zac|zaco|za co $", "you're welcome" }, { "^ neni|nie je zac|zaco|za co $", "you're welcome" },
    { "o nieco|neco|trochu neskor|pozdeji|neskorsie", "a bit later" }, { "o nieco|neco|trochu skor|driv|skorsie", "a bit earlier" },
    { "muzu|mozem ti|vam to vyrobit|craftnut|spravit|udelat", "I can make it for you" },
    { "^ vypada|vyzera to *", "it looks $1" }, { "^ vypadalo|vyzeralo to *", "it looked $1" }, { "^ to vypada|vyzera *", "that looks $1" }, { "^ to vypadalo|vyzeralo *", "that looked $1" },
    { "^ kto|kdo z|ze vas vie|vi|umi @inf *", "which of you can $1:base $2" }, { "^ kto|kdo z|ze vas @fin *", "which of you $1:word $2" },
    { "^ ci|jestli|zda to pojde|pujde *", "if it'll work $1" },
    { "^ nikdy predtym|predtim <AUX> to @negpast *", "$1:ive never $2:pp it before $3" }, { "^ nikdy predtym|predtim <AUX> * @negpast *", "$1:ive never $3:pp $2 $4 before" }, { "^ nikdy <AUX> to @negpast *", "$1:ive never $2:pp it $3" },
    { "^ @np <DAT> ukradol|ukradl|ukradla +", "$1 stole $2:poss $3" }, { "^ ukradol|ukradl|ukradla <DAT> +", "he stole $1:poss $2" },
    { "^ ako|jak sa|se vola|jmenuje $", "what his name is", later = true }, { "^ ako|jak sa|se to vola|jmenuje $", "what it's called", later = true },
    { "si dam vetsi|vacsi pozor", "I'll be more careful" },
    -- more of the same, from a second set of lines
    { "vezmi|vem|zober|ber si to|ho|ju ty", "you take it" }, { "^ nech si to $", "keep it" },
    { "<HAVE> vzdy|vzdycky pravdu", "$1:be always right" }, { "<HAVE> asi pravdu", "$1:be probably right" }, { "<HAVE> pravdu", "$1:be right" }, { "<NHAVE> pravdu", "$1:be wrong" },
    { "dam si vetsi|vacsi pozor", "I'll be more careful" }, { "daj|dej|davaj|davej si vetsi|vacsi pozor", "be more careful" },
    { "^ hraje|hra sa|se <DAT> s|so|se <INSTR> dobre|super|fajn *", "$1:subj enjoy playing with $2 $3" }, { "^ s|so|se <INSTR> sa|se <DAT> dobre|super|fajn hra|hraje *", "$2:subj enjoy playing with $1 $3" },
    { "^ z toho si nic nerob|nedelej|nerobte|nedelejte $", "don't worry about it" }, { "^ nic si z toho nerob|nedelej $", "don't worry about it" },
    { "^ odkedy|odkdy @v2 *", "how long have you been $1:ing $2" }, { "^ ako|jak dlho|dlouho uz @v2 *", "how long have you been $1:ing $2" },
    { "neviem|nevim|nemozem|nemuzu prist|prijit na to", "I can't figure out" }, { "^ ?uz na to|tom prisiel|prisel som|jsem $", "I figured it out" }, { "prisiel|prisel <AUX> na to", "$1:subj figured out" },
    { "pohnout|pohnut si", "hurry", inf = true }, { "si pohnout|pohnut", "hurry", inf = true }, { "pohni|pohnite si|sa", "hurry up" },
    { "^ stalo ma|me to vsetky|vsechny +", "it cost me all my $1" }, { "^ stalo ma|me to +", "it cost me $1" },
    { "^ kto|kdo z|ze vas", "which of you" }, { "^ kto|kdo z|ze nas", "which of us" }, { "nikto|nikdo z|ze nas", "none of us" }, { "niekto|nekdo z|ze vas", "one of you" },
    { "^ preco|proc tu|tady nikto|nikdo nie|neni ?je $", "why is nobody here" }, { "^ nikto|nikdo tu|tady nie|neni ?je $", "nobody is here" }, { "^ nikto|nikdo tam nie|neni ?je $", "nobody is there" },
    { "^ je tu|tady niekto|nekdo $", "is anyone here" }, { "^ je tam niekto|nekdo $", "is anyone there" },
    { "^ dnes|dneska <ACC> boli|bolia|boly *", "$1:poss $2 hurts today" },
    { "^ kde si|jsi bol|byl|bola|byla ?tak dlho|dlouho $", "where have you been so long" },
    { "^ co kdybychom|kdybysme * @past *", "what if we $2:word $1 $3" }, { "^ co keby|kdyby sme|jsme * @past *", "what if we $2:word $1 $3" },
    { "^ keby|kdyby <DAT> niekto|nekdo @past *", "if someone $2:word $1:obj $3" }, { "^ keby|kdyby <ACC> niekto|nekdo @past *", "if someone $2:word $1:obj $3" },
    { "^ dnes|dneska <HAVE> zlu|spatnou|blbu|blbou naladu $", "$1:be in a bad mood today" }, { "^ dnes|dneska <HAVE> dobru|dobrou|skvelu|skvelou naladu $", "$1:be in a good mood today" },
    { "byt|bejt ticho|potichu", "be quiet", inf = true },
    { "^ ze je to *", "that it's $1" }, { "^ ze to je *", "that it's $1" }, { "^ ze to nie je *", "that it's not $1" }, { "^ ze to neni *", "that it's not $1" },
    { "prepni|prepnite|prepnout ?si|sa na", "switch to" }, { "defensive|defenziv|def stance|stance", "defensive stance" }, { "battle stance", "battle stance" }, { "berserker stance", "berserker stance" },
    { "staci|stacia <DAT> @np", "$2 is enough for $1:obj" }, { "^ <DAT> staci|stacia @np", "$2 is enough for $1:obj" }, { "^ to <DAT> staci $", "that's enough for $1:obj" }, { "^ to staci $", "that's enough" },
    { "ten|toho isty|isteho|stejny|stejnej|stejneho hrac|hraca|hrace", "the same player" }, { "to iste|same|stejne", "the same thing" }, { "tu|ta ista|istu|stejna|stejnou vec", "the same thing" },
    -- small talk, plans
    { "^ o com|cem to je $", "what is it about" }, { "^ o co ide|jde $", "what's going on" }, { "^ co sa|se stalo $", "what happened" }, { "^ co sa|se tu|tady deje $", "what's going on here" },
    { "^ co to znamena $", "what does that mean" }, { "^ co tym|tim myslis $", "what do you mean by that" }, { "^ ako|jak to myslis $", "what do you mean" },
    { "^ ako|jak to ide|jde|vyzera|vypada $", "how is it going" }, { "^ ako|jak bolo|bylo $", "how was it" }, { "^ ako|jak si|ses sa|se ?vyspal|mal|mel $", "how have you been" },
    { "^ co robis|delas dnes|dneska vecer $", "what are you doing tonight" }, { "^ co je dnes|dneska za den $", "what day is it today" },
    { "dnes|dneska vecer", "tonight" }, { "vcera vecer", "last night" }, { "zajtra|zitra vecer", "tomorrow evening" }, { "zajtra|zitra rano", "tomorrow morning" }, { "dnes|dneska rano", "this morning" }, { "vcera rano", "yesterday morning" },
    { "v|ve poslednom|posledni case|dobe", "lately" }, { "v|ve tom pripade", "in that case" }, { "v|ve kazdom|kazdem pripade", "in any case" }, { "v|ve podstate", "basically" },
    { "na druhej|druhou|druhu strane|stranu", "on the other hand" }, { "po ceste|cestou", "on the way" }, { "od teraz|ted", "from now on" }, { "raz|jednou za cas", "once in a while" }, 
    { "co najviac|nejvic", "as much as possible" }, { "aspon|alespon raz|jednou", "at least once" }, { "ani raz|jednou", "not even once" }, { "este|jeste nikdy", "never" },
    { "<HAVE> na mysli", "$1:subj mean" }, { "<HAVE> v plane|planu", "$1:subj plan" }, { "<HAVE> nieco|neco v plane|planu", "$1:subj have plans" }, { "<HAVE> strach", "$1:be afraid" }, { "nemaj|nemej|nemajte|nemejte strach", "don't be afraid" }, { "<HAVE> obavy|obavu", "$1:be worried" },
    { "<HAVE> radost", "$1:be happy" }, { "<HAVE> na to|vsetko|vsechno cas", "$1:subj $1:do have time for it" }, { "<HAVE> dost casu", "$1:subj $1:do have enough time" }, { "<HAVE> co robit|delat", "$1:be busy" }, { "<HAVE> vela|hodne|plno prace", "$1:subj $1:do have a lot of work" },
    { "<NHAVE> ani tusenie|tuseni|paru|sajnu|poneti", "$1:subj have no idea" }, { "<NHAVE> tusenie|tuseni|poneti", "$1:subj have no idea" }, { "<NHAVE> naladu", "$1:be not in the mood" }, { "<NHAVE> na to naladu", "$1:be not in the mood for it" }, { "<NHAVE> na vyber|vybranou", "$1:subj have no choice" },
    { "<HAVE> plne|plny ruky|ruce prace", "$1:be very busy" }, { "<HAVE> pocit", "$1:subj $1:do have a feeling" }, { "<HAVE> to istote|iste|jiste", "$1:be sure" },
    { "<HAVE> ta|te ?velmi|moc rad|rada", "$1:subj like you" }, { "<HAVE> to ?velmi|moc rad|rada", "$1:subj like it" },
    { "^ to <ACC> tesi $", "I'm glad to hear that" }, { "^ tesim|tesime sa|se na +", "I'm looking forward to $1" }, { "^ uz sa|se tesim ?na *", "I'm looking forward to it $1" }, { "^ tesi ma|me $", "nice to meet you" },
    { "^ to dava zmysel|smysl $", "that makes sense" }, { "^ nedava to zmysel|smysl $", "it doesn't make sense" }, { "^ to nedava zmysel|smysl $", "that doesn't make sense" },
    { "^ to zalezi|zavisi *", "it depends $1" }, { "^ na tom nezalezi $", "it doesn't matter" }, { "^ je|bolo|bylo to na teba|tebe|tebou $", "it's up to you" },
    { "^ kym|kdo si|jsi $", "who are you" }, { "^ to som|jsem ja $", "it's me" }, { "^ to nie|neni som|jsem ja $", "it's not me" }, { "^ to som|jsem nebol|nebyl ja $", "it wasn't me" }, { "^ to nic $", "it's nothing" },
    { "^ neboj|nebojte ?sa|se $", "don't worry" }, { "^ nenechaj|nenech sa|se *", "don't let them $1" }, { "^ uklud|uklidni|ukludni sa|se $", "calm down" }, { "^ nerieš|neries|neres to $", "don't worry about it" }, { "^ neries|neres $", "don't worry about it" },
    { "^ nechaj|nech to na mna|mne $", "leave it to me" }, { "^ nechaj|nech to tak|byt|bejt $", "leave it" }, { "^ zabudni|zapomen na to $", "forget it" }, { "^ skus|zkus to $", "try it" }, { "^ skus|zkus to ?este raz|znova|znovu $", "try it again" },
    { "^ daj|dej na seba|sebe pozor $", "take care of yourself" }, { "^ davaj|davej si pozor $", "be careful" }, { "^ daj|dej ?si pozor $", "be careful" }, { "^ davaj|davej pozor $", "pay attention" },
    { "^ vies|vis co $", "you know what" }, { "^ vies|vis ako|jak to myslim $", "you know what I mean" }, { "^ chapes|rozumies|rozumis ?ma|me $", "do you understand" }, { "^ uz tomu|to rozumiem|rozumim|chapem|chapu $", "I get it now" },
    { "^ to je <DAT> jasne $", "I get it" }, { "^ jasna vec $", "sure thing" }, { "^ bez problemov|problemu|problemy $", "no problem" }, { "^ ziadny|zadny|zadnej problem $", "no problem" }, { "^ to je v|ve poriadku|poradku $", "that's okay" }, { "^ je to v|ve poriadku|poradku $", "it's okay" }, { "^ si|jsi v|ve poriadku|poradku $", "are you okay" }, { "^ som|jsem v|ve poriadku|poradku $", "I'm okay" },
    { "^ <HAVE> sa|se dobre|fajn|super $", "$1:be doing well" }, { "^ ako|jak sa|se <HAVE> $", "how $1:amq" }, { "^ <HAVE> toho vela|moc|hodne $", "$1:be busy" }, { "^ co <HAVE> v plane|planu ?dnes|dneska|zajtra|zitra|vecer $", "what are your plans" },
    { "bavi ma|me to", "I enjoy it" }, { "bavi ta|te to", "do you enjoy it" }, { "^ hrame|hrajeme spolu $", "we play together" },
    { "^ zopakuj|zopakujes to $", "say it again" }, { "^ co si|jsi hovoril|povedal|rikal|rekl $", "what did you say" }, { "^ nic som|jsem nehovoril|nepovedal|nerekl|nerikal $", "I didn't say anything" }, { "^ nechcem|nechci|nechcel som|jsem rusit $", "I don't want to bother you" },
    { "^ pridem|prijdu neskor|pozdeji|neskorsie|pozdejc $", "I'll come later" }, { "^ ?asi meskam|zpozdim|omeskam ?sa|se *", "I'm running late $1" }, { "^ idem|jdu si zapalit|zakurit $", "I'm going for a smoke" }, { "^ idem|jdu na wecko|zachod|wc $", "I'm going to the toilet" }, { "^ idem|jdu sa|se najest|navecerat|naobedovat|nabaštit $", "I'm going to eat" }, { "^ idem|jdu sa|se osprchovat|vykupat|sprchovat $", "I'm going to take a shower" },
    { "^ zvoni|zvonil <DAT> telefon|mobil $", "$1:poss phone is ringing" }, { "niekto|nekdo zvoni", "someone's at the door" }, { "niekto|nekdo klope|klepe", "someone's knocking" },
    -- group play
    { "^ kto|kdo ide|jde s|so|se nami|nama *", "who's coming with us $1" }, { "^ ides|jdes s|so|se nami|nama *", "are you coming with us $1" }, { "^ ides|jdes so|se mnou *", "are you coming with me $1" }, { "^ idete|jdete s|so|se nami|nama *", "are you coming with us $1" },
    { "^ mozem|muzu|mozu ist|jit s|so|se vami|vama *", "can I come with you $1" }, { "^ mozem|muzu sa|se pridat *", "can I join $1" }, { "^ mozeme|muzeme zacat|zacit $", "we can start" }, { "^ mozeme|muzeme ist|jit|vyrazit $", "we can go" }, { "^ ste|jste vsetci|vsichni pripraveni|ready $", "is everyone ready" }, { "^ vsetci|vsichni pripraveni|ready $", "everyone ready" },
    { "^ dame|dajme|dejme ?si pauzu|prestavku *", "let's take a break $1" }, { "^ pockajme|pockejme|pockame|pockame na +", "let's wait for $1" }, { "^ skusme|zkusme|skusime|zkusime to ?este|jeste raz|jednou $", "let's try it one more time" }, { "^ podme|pojdme|pojdte do toho $", "let's do it" }, { "^ dajme|dejme|dame sa|se do toho $", "let's do it" },
    { "pojd|pod|podte|pojdte ku|ke mne", "come to me" }, { "drz|drzte sa|se pri|u mne|mna", "stay close to me" }, { "drz|drzte sa|se spolu|pohromade", "stay together" }, { "zostan|zustan|zostante|zustante pri|u mne|mna", "stay with me" },
    { "ber|berte|zober|vezmi si|to co chces|chcete", "take what you want" }, { "^ kto|kdo to chce|potrebuje $", "who needs it" }, { "^ nikto|nikdo to nechce|nepotrebuje $", "nobody needs it" }, { "^ nepotrebujem|nepotrebuju|nepotrebuji to $", "I don't need it" }, { "^ uz ho|ju|to|ji mam $", "I already have it" }, { "^ uz ho|ju|to|ji nemam $", "I don't have it anymore" }, { "^ to uz mam $", "I already have that" },
    { "dosla|dosli|doslo|dosel|dosiel <DAT> mana|many", "$1:be out of mana" }, { "dosli|dosly <DAT> <SUPPLY>", "$1:be out of $2" },
    { "^ <KIN> <DAT> @finx <PREP> +", "$2:poss $1 $3:word $4 $2:poss $5" },
    { "stoj|stojte|stuj|stujte|postav|postavte ?sa|se za +", "stand behind $1" },
    { "^ pod|podte|pojd|pojdte|chod|chodte|bez|bezte ?vsetci|vsichni za mnou *", "follow me $1" },
    { "nechaj|nechajte|nechte|nech si to|ho|ju|ji", "keep it" }, { "^ @imp si to|ho|ju|ji *", "$1:base it $2" },
    { "^ <DAT> ?to netreba $", "$1:subj $1:dont need it" }, { "^ <DAT> to netreba $", "$1:subj $1:dont need it" }, { "^ netreba <DAT> to $", "$1:subj $1:dont need it" },
    { "spodna|spodnej|spodni|spodnu|dolna|dolnej|dolni cast|casti", "the lower part" }, { "horna|hornej|horni|hornu cast|casti", "the upper part" },
    { "na pivo", "for a beer", go = true }, { "na kavu|kafe", "for a coffee", go = true }, { "na hory", "to the mountains", go = true },
    { "^ ze to vies|vis $", "that you know" }, { "^ ze to viete|vite $", "that you know" },
    { "^ mohol|mohl|mohla <AUX> mi|nam dat vediet|vedet *", "$1:subj could have let me know $2" },
    -- a named subject, a pronoun and "again" / "keeps"
    { "^ @np <ACC> zase|zas @fin *", "$1 $3:word $2:obj $4 again" },
    { "^ @np <ACC> porad|stale|furt|dookola @fin *", "$1 keeps $3:ing $2:obj $4" },
    { "^ <ACC> porad|stale|furt @fin @np", "$3 keeps $2:ing $1:obj" },
    { "^ porad|stale|furt <ACC> @fin @np", "$3 keeps $2:ing $1:obj" },
    { "^ @np zase|zas * @fin *", "$1 $3:word $2 $4 again" },
    { "^ ?uz porad|stale|furt <DAT> @fin @np", "$1:poss $3 keeps $2:ing" }, { "^ <DAT> porad|stale|furt @fin @np", "$1:poss $3 keeps $2:ing" },
    { "^ vola <ACC> <KIN> $", "$1:poss $2 is calling $1:obj" }, { "^ <KIN> <ACC> vola $", "$2:poss $1 is calling $2:obj" },
    -- the more ..., the more ...
    { "^ cim viac|vic *", "the more $1" }, { "^ tym|tim viac|vic ma|me to bavi $", "the more I enjoy it" }, { "^ tym|tim viac|vic *", "the more $1" },
    { "^ cim skor|skorej|driv|drive $", "the sooner" }, { "^ tym|tim lepsie|lepsi|lip|lepe $", "the better" },
    -- instead of, without
    { "misto|miesto|namiesto ?toho aby @past *", "instead of $1:ing $2" },
    { "bez toho|tohoto aby nieco|neco @past *", "without $1:ing anything $2" }, { "bez toho aby @past *", "without $1:ing $2" },
    { "^ aniz by neco @past *", "without $1:ing anything $2" }, { "^ aniz by|bys|bych @past *", "without $1:ing $2" },
    { "^ bez toho $", "without that" },
    -- being told, being supposed to
    { "^ bolo|bylo <DAT> povedane|receno $", "$1:was told" },
    { "^ ze <NSHOULD> stat v|ve ?tom ohni|ohnu *", "that $1:subj shouldn't stand in the fire $2" },
    { "^ ze <NSHOULD> * @inf *", "that $1:subj shouldn't $3:base $2 $4" },
    { "^ nech|nechaj|nechte|nechajte ma|me @inf *", "let me $1:base $2" },
    -- otherwise, that's why, not until
    { "^ inak|jinak +", "otherwise $1" }, { "^ preto|proto <AUX> +", "that's why $1:subj $2" },
    { "^ ale az +", "but not until $1" }, { "je az +", "isn't until $1" },
    { "^ za <N> <UNITS> som|jsem|budem|budu ?tu|tady|zase|zas spat|zpet|zpatky|naspat|spatky|tu|tady $", "I'll be back in $1 $2" },
    { "^ hned|hnedka pridem|prijdu|dojdem|dojdu $", "I'll be right there" },
    { "dvakrat|2x dyl|dlhsie|dele|dlouho", "twice as long" }, { "<DAT> to trva", "it takes $1:obj" }, { "trva <DAT> to", "it takes $1:obj" },
    { "vstavam brzo|brzy|skoro", "I'm getting up early" }, { "brzo|brzy|skoro vstavam", "I'm getting up early" },
    { "^ kolko|kolik beries|beres|berete za +", "how much do you charge for $1" },
    { "^ kolko|kolik za + chces $", "how much do you want for $1" }, { "^ kolko|kolik chces za + $", "how much do you want for $1" },
    { "^ neni|nie <ACC> slyset|pocut *", "I can't hear $1:obj $2" }, { "^ nie je <ACC> pocut *", "I can't hear $1:obj $2" },
    { "^ nie je pocut|slyset <ACC> $", "I can't hear $1:obj" }, { "^ nepocut|nepocuju <ACC> $", "I can't hear $1:obj" },
    { "mluv|hovor hlasiteji|hlasnejsie|nahlas|hlasnejsi", "speak up" },
    { "^ <HAVE> plne|plny|plnej tasky|batohy|bagy|batoh|inventar|tasku $", "$1:poss bags are full" }, { "^ <HAVE> plne|plny|plnej tasky|batohy|bagy|batoh|inventar|tasku +", "$1:poss bags are full of $2" },
    { "bud tam", "be there" }, { "budte tam", "be there" }, { "budte|bud ticho|potichu|tise", "be quiet" },
    { "^ ?dobry ?den mozem|muzu|mohu|muzem|mozu sa|se ?ta|te|vas ?na nieco|neco opytat|spytat|zeptat $", "can I ask you something" },
    { "pri hrani", "while playing" }, { "pri farmeni|farmingu", "while farming" },
    { "^ to hovoris|rikas|vravis stale|porad|furt|vzdy|vzdycky $", "you always say that" },
    { "<N> a <N> rokov|let", "$1 and $2 years old" },
    { "stiahol|stahl|stahol|strhl|strhol|stiahla|stahla <AUX> aggro", "$1:subj pulled aggro" },
    -- ours, those two, the one on the left
    { "nasej|nasi|nasa gildy|guildy|gilde|guilde", "our guild" }, { "vasej|vasi|vasa gildy|guildy|gilde|guilde", "your guild" },
    { "ti|ty|tych|tech|tie dva|dvaja|dvoch|dvou|dve <SIDE>", "those two $1" },
    { "tych|tech dvoch|dvou", "those two" },
    { "toho|ten|ta <SIDE>", "the one $1" },
    { "hned u|pri +", "right at $1" }, { "hned vedla|vedle +", "right next to $1" }, { "hned za +", "right behind $1" },
    -- relative clauses: "ten chlap, co jsme ho vcera potkali"
    { "^ co <AUX> ho|ju|ji|ich|je * @past *", "that $1:subj $3:word $4 $2", rel = true },
    { "^ co|ktory|ktery|ktora|ktera|ktore|ktere|ktori|kteri <RELP> * @past *", "who $3:word $1 $2 $4", rel = true },
    { "^ co|ktory|ktery|ktori|kteri <WITH> <INSTR> * @past *", "who $4:word with $2 $3 $5", rel = true },
    { "^ ktoreho|ktereho|ktoru|kterou|ktore|ktere|ktery|ktorych|ktere <AUX> * @past *", "that $1:subj $3:word $4 $2" },
    { "^ o ktorej|ktorom|ktere|kterem|kterym|ktery <AUX> <DAT> @past *", "that $1:subj $3:word $2:obj about $4" },
    -- if
    { "^ kdybych|kdybysem * @past *", "if I $2:word $1 $3" },
    { "^ kdybys|kdybysi <ACC> @past *", "if you $2:word $1:obj $3" },
    { "^ kdybys|kdybysi * @past *", "if you $2:word $1 $3" },
    -- my family, my pets, my boss
    { "^ <KIN> sa|se so|s mnou rozisla|rozesla|rozisiel|rozesel *", "my $1 broke up with me $2" },
    { "^ <KIN> <DAT> @finx +", "$2:poss $1 $3:word $2:poss $4" },
    { "^ <KIN> <ACC> * @fin *", "my $1 $4:word $2:obj $5 $3" },
    -- can / can't be done
    { "^ neda|nejde sa|se s|so|se <INSTR> @inf *", "you can't talk to $1 $3" , talk = true },
    { "^ neda|nejde sa|se s|so|se <INSTR> @inf *", "you can't $2:base with $1 $3" },
    { "^ s|so|se <INSTR> sa|se neda @inf *", "you can't talk to $1 $3", talk = true },
    { "^ s|so|se <INSTR> sa|se neda @inf *", "you can't $2:base with $1 $3" },
    { "^ to sa|se neda @inf *", "that can't be $1:pp $2" },
    { "^ neda|nejde sa|se to @inf *", "it can't be $1:pp $2" },
    { "^ tento|tato|toto|tenhle|tahle|tuto <ANY> sa|se neda @inf *", "this $1 can't be $2:pp $3" },
    { "^ ten|ta|to <ANY> sa|se neda @inf *", "that $1 can't be $2:pp $3" },
    -- never
    { "^ nikdy <AUX> nikomu nic @negpast *", "$1:ive never $2:pp anyone anything $3" },
    { "^ nikdy <AUX> nic @negpast *", "$1:ive never $2:pp anything $3" },
    -- time that goes on
    { "^ @v1 tu|tady uz <N> <UNITS> *", "I've been $1:ing here for $2 $3 $4" },
    { "^ @v1 ?to ?uz od roku <N> *", "I've been $1:ing since $2 $3" },
    { "^ @v1 to ?uz od <SINCE> *", "I've been $1:ing it since $2 $3" },
    { "^ @v1 ?uz od <SINCE> *", "I've been $1:ing since $2 $3" },
    -- numbers and comparing
    { "<HAVE> o <N> level|levely|levelu|levelov|urovne|urovni <MORE> ?ako|nez|jako|jak", "$1:be $2 levels $3 than" },
    { "ako|jako|nez|jak to co|cio", "than what" , cmp = true },
    { "len|jen|jenom|iba uz", "only" }, { "uz len|jen|jenom|iba", "only" },
    -- standing, costing
    { "^ kolko|kolik <ACC> stal|stala|stalo|staly|stali +", "how much did $2 cost $1:obj" },
    { "bude stat +", "will cost $1" }, { "nebude stat +", "won't cost $1" },
    { "stat v|ve ohni|ohnu", "stand in the fire" }, { "nestoj v|ve", "don't stand in" }, { "nestojte v|ve", "don't stand in" },
    { "stat v|ve tom ohni|ohnu", "stand in the fire" },
    { "nestal|nestala v|ve tom ohni|ohnu", "didn't stand in the fire" },
    -- people
    { "^ vsetci|vsichni sme|jsme @past *", "we all $1:word $2" }, { "^ vsetci|vsichni ste|jste @past *", "you all $1:word $2" },
    { "^ sme|jsme vsetci|vsichni @past *", "we all $1:word $2" },
    { "^ kto|kdo este|jeste potrebuje +", "who still needs $1" }, { "^ kto|kdo este|jeste nema +", "who still doesn't have $1" },
    { "^ co mas|mate dobreho|dobryho|dobre|dobry $", "what are you having" },
    { "^ co mas|mate na <MEAL> $", "what are you having for $1" },
    { "aj|i|taky|tiez nieco|neco|nejake|nejaku ine|jine|inu|jineho|jinyho", "anything else" },
    { "nieco|neco ine|jineho|jinyho", "something else" }, { "nic ine|jineho|jinyho", "nothing else" },
    { "u doktora|lekare|lekara|zubare|zubara", "at the doctor's" },
    { "u rodicov|rodicu", "at my parents' place" }, { "k rodicom|rodicum", "to my parents' place" },
    { "k|ku babke|babce|babicce|starkej|babicke", "to my grandma's" }, { "u babky|babicky", "at my grandma's" },
    { "s|so kamosmi|kamosema|kamaradmi|kamarady|kamaradama|klukama|kluky|chalanmi", "with my friends" },
    { "so|se|s psom|psem", "with the dog" }, { "vyvencit|vencit psa", "walk the dog" },
    -- weather
    { "^ cely|cele den|dny prsi|prsi $", "it's been raining all day" },
    { "strasne|hrozne|silno|silne|dost|poriadne|poradne prsi", "it's raining heavily" }, { "leje ako|jako|jak z|ze krhly|konve", "it's pouring" },
    { "?zase prsi", "it's raining" },
    -- school and work
    { "^ delam|robim|studujem|studuju|studuji ?na vysoku|vysokou|vejsku", "I'm at university" },
    { "na vysokej|vysoke|vejsce ?skole", "at university" }, { "na strednej|stredni ?skole", "at high school" },
    { "posledny|posledni rocnik", "final year" }, { "prvy|prvni rocnik", "first year" },
    { "^ spravil|urobil|udelal|zvladol|zvladl|dal|spravila|urobila|udelala|dala <AUX> skusku|zkousku *", "$1:subj passed the exam $2" },
    { "^ skusku|zkousku <AUX> spravil|urobil|udelal|zvladol|zvladl|dal|spravila|urobila|udelala|dala *", "$1:subj passed the exam $2" },
    -- one-line sayings
    { "to|toto|tohle|tohleto nema cenu|zmysel|smysl $", "this is pointless" }, { "^ nema to cenu|zmysel|smysl $", "it's pointless" },
    { "^ to sa|se <DAT> zide $", "that'll come in handy" }, { "^ zide sa|se <DAT> to $", "that'll come in handy" },
    { "^ nechaj|nech ho|ju|ji tak|byt|bejt|na pokoji $", "leave him alone" }, { "^ nech|nechaj|nechte ma|me na|byt|bejt ?pokoji $", "leave me alone" },
    { "^ myslim|myslel to vazne|naozaj|vazne $", "I mean it" }, { "^ myslis to vazne $", "are you serious" },
    { "^ platí|plati $", "deal" }, { "^ stane|stava sa|se $", "it happens" }, { "^ to sa|se stane|stava $", "it happens" },
    { "^ ?tu|tady|tuto to mas|mate $", "here it is" },
    { "^ ake|jake <HAVE> profesie|profky|profese $", "what professions $1:doq have" },
    { "^ rob|robte|delej|delejte ako|jak chces|chcete $", "do as you like" },
    { "super|skvela|skvele|dobra|dobre sprava|zprava|spravy|zpravy", "great news" },
    { "^ odkial|odkud si|jsi $", "where are you from" },
    { "z|ze vychodu", "from the east" }, { "vyhodilo|vykoplo ?ma|me ?to ?ma|me ze|zo|z servera|serveru|servru", "it kicked me off the server" },
    { "ve|vo sleve|zlave|vyprodeji|vypredaji", "on sale" },
    { "vyhodilo|vykoplo ma|me|to ?ma|to", "it kicked me" },
    { "skoro|brzo rano", "early in the morning" },
    { "zajtra|zitra po obede|obed", "tomorrow afternoon" }, { "dnes|dneska po obede|obed", "this afternoon" },
    { "ve|v|vo stejny|stejnej|stejnou|rovnaky|rovnakom cas|case|dobu", "at the same time" },
    { "^ prejem|preji|prajem hezky|pekny|krasny zbytek|zvysok <DAYP>", "have a nice rest of the $1" },
    { "^ nerozumim|nerozumiem anglicky moc|velmi|prilis dobre $", "I don't understand English very well" },
    -- wanting, feeling
    { "^ ?uz nechce sa|se <DAT> ?tam @inf *", "$1:subj $1:dont feel like $2:ing $3" },
    { "^ nechce sa|se <DAT> to @inf *", "$1:subj $1:dont feel like $2:ing it $3" },
    { "^ <DAT> sa|se nechce @inf *", "$1:subj $1:dont feel like $2:ing $3" },
    { "^ nechcelo sa|se <DAT> @inf *", "$1:subj didn't feel like $2:ing $3" },
    { "^ <HAVE> chut|chute na +", "$1:subj $1:do feel like $2" },
    { "^ <NHAVE> chut|chute|naladu na +", "$1:subj $1:dont feel like $2" },
    { "^ mate|ma niekto|nekdo chut na +", "does anyone feel like $1" },
    { "^ ma niekto|nekdo zaujem|zajem o +", "is anyone interested in $1" },
    { "^ <HAVE> zaujem|zajem o +", "$1:be interested in $2" },
    { "^ <NHAVE> zaujem|zajem o +", "$1:be not interested in $2" },
    { "^ <HAVE> ?dnes|dneska zlu|spatnou|blbu|blbou naladu ?dnes|dneska $", "$1:be in a bad mood today" },
    { "^ <HAVE> dobru|dobrou naladu $", "$1:be in a good mood" },
    { "^ <HAVE> ?dnes|dneska|zajtra|zitra narodeniny|narozeniny *", "it's $1:poss birthday $2" },
    { "^ dnes|dneska <HAVE> narodeniny|narozeniny $", "it's $1:poss birthday today" },
    { "^ zajtra|zitra <HAVE> narodeniny|narozeniny $", "it's $1:poss birthday tomorrow" },
    { "^ zajtra|zitra <HAVE> volno $", "$1:subj $1:do have tomorrow off" },
    { "^ dnes|dneska <HAVE> volno $", "$1:subj $1:do have today off" },
    { "^ <HAVE> dnes|dneska volno $", "$1:subj $1:do have today off" },
    { "^ <HAVE> zajtra|zitra volno $", "$1:subj $1:do have tomorrow off" },
    { "<HAVE> smolu|smulu ?dnes|dneska na +", "$1:be unlucky with $2" },
    { "<HAVE> smolu|smulu", "$1:be unlucky" },
    { "<HAVE> stastie|stesti", "$1:be lucky" },
    { "<HAVE> dovolenku|dovolenou", "$1:be on vacation" },
    { "<HAVE> hlad", "$1:be hungry" }, { "<HAVE> zizen|smad", "$1:be thirsty" },
    { "^ je <DAT> <VERY> <FEEL> *", "$1:be $2 $3 $4" },
    { "^ je <DAT> <FEEL> *", "$1:be $2 $3" },
    { "^ ?uz je <DAT> <VERY> <FEEL2> *", "$1:subj $1:do feel $2 $3 $4" },
    { "^ ?uz je <DAT> ?uz <FEEL2> *", "$1:subj $1:do feel $2 $3" },
    { "^ ?uz <DAT> je ?uz <FEEL2> $", "$1:subj $1:do feel $2" },
    { "^ <DAT> je <FEEL> *", "$1:be $2 $3" },
    { "^ je <DAT> ?to ?velmi|moc|strasne luto|lito *", "$1:be sorry $2" },
    { "^ to je <DAT> ?velmi|moc|strasne luto|lito *", "$1:be sorry $2" },
    { "^ to je <DAT> ?uplne|uplne jedno|fuk|jedne *", "$1:subj $1:dont care $2" },
    { "^ je <DAT> to ?uplne jedno|fuk *", "$1:subj $1:dont care $2" },
    { "^ mne je to ?uplne jedno|fuk $", "I don't care" },
    { "^ to ma|me mrzi $", "I'm sorry about that" }, { "^ mrzi ma|me to $", "I'm sorry about that" },
    { "boli|boly ma|me ?velmi|strasne|hrozne|dost|moc <PAIN>", "I have a $1" },
    { "^ je <DAT> <N> ?rokov|let|roku $", "$1:be $2" },
    { "^ <HAVE> <N> rokov|let *", "$1:be $2 years old $3" },
    { "^ mam <N> $", "I'm $1" },
    { "^ kolko|kolik ti je ?rokov|let $", "how old are you" },
    { "^ kolko|kolik <HAVE> rokov|let|roku $", "how old $1:amq" },
    { "^ treba|trzeba ist|jit spat", "we need to go to bed" }, { "ist|jit|chodit spat", "go to bed", inf = true }, { "lahnut|lehnout si", "lie down", inf = true }, { "si lahnut|lehnout", "lie down", inf = true },
    { "^ stal|stala|stalo ?ma|me <GOLD>", "it cost $1" },
    { "^ kolko|kolik je ?u ?vas|nas hodin $", "what time is it" },
    -- a quantity of people
    { "^ je nas ?tu|tam|tady <N> $", "there are $1 of us" }, { "^ je vas ?tu|tam|tady <N> $", "there are $1 of you" },
    { "^ je nas <NEWNP> *", "is our $1 $2" }, { "^ je vas <NEWNP> *", "is your $1 $2" },
    { "^ kolko|kolik nas|je je|nas $", "how many of us are there" },
    { "^ kolko|kolik vas|je je|vas ?tam $", "how many of you are there" },
    { "^ kolko|kolik vas tam|tu|tady je $", "how many of you are there" },
    { "^ kolko|kolik nas ?este|jeste chyba|chybi $", "how many more do we need" },
    { "^ kolko|kolik ti ?este|jeste chyba|chybi do +", "how much do you still need for $1" },
    { "^ kolko|kolik <HAVE> ?este|jeste many $", "how much mana $1:doq have left" },
    { "^ kolko|kolik este|jeste potrebujete ludi|lidi $", "how many more people do you need" },
    { "^ kolko|kolik ludi|lidi este|jeste potrebujete $", "how many more people do you need" },
    { "^ kolko|kolik ludi|lidi este|jeste chyba|chybi $", "how many more people do we need" },
    -- no longer / not yet
    { "^ este|jeste <AUX> tu|tam|tady|nikdy nebol|nebyl|nebola|nebyla $", "$1:subj $1:have never been here" },
    { "este|jeste <AUX> nebol|nebyl|nebola|nebyla v|ve|na +", "$1:subj $1:haven't been to $2 yet" },
    { "^ <AUX> este|jeste nebol|nebyl|nebola|nebyla v|ve|na +", "$1:subj $1:haven't been to $2 yet" },
    { "^ este|jeste <AUX> @negpast *", "$1:subj $1:haven't $2:pp $3 yet" },
    { "^ este|jeste <AUX> to @negpast $", "$1:subj $1:haven't $2:pp it yet" },
    { "^ este|jeste <AUX> ho|ji|ju @negpast $", "$1:subj $1:haven't $2:pp it yet" },
    { "^ uz <AUX> dlho|dlouho @negpast *", "$1:subj $1:haven't $2:pp $3 in a long time" },
    { "^ uz dlho|dlouho <AUX> @negpast *", "$1:subj $1:haven't $2:pp $3 in a long time" },
    { "^ dlho|dlouho <AUX> @negpast *", "$1:subj $1:haven't $2:pp $3 in a long time" },
    { "^ @negpast <AUX> uz dlho|dlouho $", "$2:subj $2:haven't $1:pp in a long time" },
    { "^ uz|ja ?uz ma|me to nebavi *", "I don't enjoy it anymore $1" },
    { "^ nebavi ma|me to *", "I don't enjoy it $1" }, { "^ ?uz to ma|me ?uz nebavi *", "I don't enjoy it anymore $1" },
    { "^ uz nemozem|nemuzu $", "I can't anymore" },
    -- losing, managing, having something done
    { "prisiel|prisel|prisla <AUX> o vsetko|vsechno", "$1:subj lost everything" },
    { "prisiel|prisel|prisla <AUX> o vsetky|vsechny +", "$1:subj lost all $1:poss $2" },
    { "prisiel|prisel|prisla <AUX> o ?svoj|svoju|svuj|svou|svoje +", "$1:subj lost $1:poss $2" },
    { "^ podarilo|povedlo sa|se <DAT> to *", "$1:subj managed it $2" },
    { "^ podarilo|povedlo sa|se <DAT> <ACC> @inf *", "$1:subj managed to $3:base $2:obj $4" },
    { "^ podarilo|povedlo sa|se <DAT> @inf *", "$1:subj managed to $2:base $3" },
    { "^ nepodarilo|nepovedlo sa|se <DAT> to @inf *", "$1:subj didn't manage to $2:base it $3" },
    { "^ nepodarilo|nepovedlo sa|se <DAT> to *", "$1:subj didn't manage it $2" },
    { "^ nepodarilo|nepovedlo sa|se <DAT> ho @inf *", "$1:subj didn't manage to $2:base him $3" },
    { "^ nepodarilo|nepovedlo sa|se <DAT> @inf *", "$1:subj didn't manage to $2:base $3" },
    { "^ dal|dala|nechal|nechala <AUX> si|sa|se opravit|opravit +", "$1:subj had $1:poss $2 repaired" },
    { "^ nechal|nechala|dal|dala <AUX> si to|ho|ju @inf *", "$1:subj had it $2:pp $3" },
    { "^ mohol|mohl|mohla <AUX> ?mi|nam @inf *", "$1:subj could have $2:pp $3" },
    { "^ mohol|mohl|mohla <AUX> mi|nam dat vediet|vedet *", "$1:subj could have let me know $2" },
    { "dat|daj|dej|dajte|dejte|dam|das|date|da mi|nam vediet|vedet", "let me know" },
    { "dam ti|vam vediet|vedet", "I'll let you know" },
    -- telling people to do things
    { "^ <TELL> <HIM> nech|at|aby @v3 *", "$1 $2 to $3:base $4" },
    { "^ <TELL> <HIM> nech|at|aby ne3 *", "$1 $2 not to $3" },
    -- saying
    { "^ hovori|rika|vravi|povida sa|se $", "they say" },
    { "^ <DAT> sa|se zda $", "it seems to $1:obj" },
    { "^ zda sa|se <DAT> $", "it seems to $1:obj" },
    { "^ ma|me|nas to mrzi $", "I'm sorry about that" },
    -- never mind, small talk
    { "^ to nevadi $", "it doesn't matter" }, { "^ nic sa|se nedeje $", "no problem" },
    { "^ nerob|nedelej|nerobte|nedelejte si starosti *", "don't worry $1" },
    { "^ ?prosim ?ta|te nechaj|nech toho $", "please stop it" },
    { "^ to si|sa nemyslim $", "I don't think so" },
    { "^ ?to som|jsem si ?to nemyslel|nemyslela $", "I didn't think so" },
    { "^ to som|jsem nevedel|nevedela $", "I didn't know that" }, { "^ to nevim|neviem $", "I don't know" },
    { "^ jak|ako sa|se vede|darite|dari ?vam|ti $", "how's it going" },
    { "^ co je|jest ?u ?teba|vas nove|noveho|novyho|noveho $", "what's new" },
    { "^ jde|ide to $", "it's going okay" },
    { "^ stale|porad|furt to iste|samy|same $", "still the same" },
    { "daj|dej sa|se skoro|brzo|brzy do|dohromady ?poriadku|poradku", "get well soon" },
    { "^ to prejde|prejde $", "it will pass" }, { "^ prejde to $", "it will pass" },
    { "^ nejde|nefunguje <DAT> to *", "it doesn't work for $1:obj $2" },
    { "^ nejde|nefunguje <DAT> +", "$1:poss $2 isn't working" },
    { "^ spadol|spadl|vypadol|vypadl <DAT> net|internet", "$1:poss internet went down" },
    { "^ ujel|usiel|ujal <DAT> +", "$1:subj missed $2" },
    -- time
    { "pred <NUM> <UNIT>", "$1:ago $2" }, { "pred <UNIT>", "a:ago $1" }, { "pred <N> <UNIT>", "$1:ago $2" },
    { "^ hned|hnedka som|jsem|budem|budu ?zase|zas spat|zpet|zpatky|naspat|spatky|tu|tady $", "I'll be right back" },
    { "^ za chvilu|chvili|chvilku|minutu|minutku som|jsem|budem|budu ?zase|zas spat|zpet|zpatky|naspat|spatky|tu|tady $", "I'll be back in a moment" },
    { "^ som|jsem|budem|budu za chvilu|chvili|chvilku spat|zpet|zpatky|naspat|spatky|tu|tady $", "I'll be back in a moment" },
    { "^ hned|hnedka tam|som|budem|budu|jsem som|jsem|budu|budem|tam $", "I'll be right there" },
    { "^ ?uz tam skoro som|jsem $", "I'm almost there" }, { "^ ?uz som|jsem ?tam ?uz skoro tam $", "I'm almost there" },
    { "^ <GOFOR> ?si po|pre|pro kavu|kafe|kavicku $", "I'm going to get a coffee" },
    { "^ dame|dajme si|to este|jeste raz|jednou $", "let's do it again" },
    { "^ este|jeste raz|jednou $", "one more time" },
    { "od zaciatku|zacatku", "from the beginning" },
    { "co|ako|jak najskor|nejdriv|najrychlejsie|nejrychleji", "as soon as possible" },
    -- game
    { "v|ve inej|jinej|jine zone|zone", "in a different zone" },
    { "na <NTH> pokus", "on the $1 try" },
    { "neda sa|se to @inf|nic $", "it can't be $1:pp" },
    -- "can one buy that somewhere" -> I
    { "^ kde sa|se ?tu|tady|tam da ?tu|tady|tam @inf *", "where can I $1:base $2" },
    { "^ ako|jak sa|se tam dostanem|dostanu $", "how do I get there" },
    { "^ kde sa|se uci +", "where do you learn $1" },
    { "^ ktorym|kterym smerom|smerem ideme|jdeme $", "which way are we going" },
    { "^ ktorym|kterym smerom|smerem ist|jit|mam|mame ?ist|jit $", "which way should we go" },
    { "nech|at sa|se <DAT> dari", "good luck to $1:obj" },
    { "vie|vi niekto|nekdo", "does anyone know" },
    { "je tu|tady niekto|nekdo", "is anyone here" },
    { "nemas|nemate nahodou ?navic ?nejaky|nejake|nejaku|nejakou +", "do you happen to have any $1" },
    { "nema niekto|nekdo ?nahodou +", "does anyone have $1" },
}
C.RELP = map("ma|me|mna=me nam=us nas=us ta|te|ti=you mi=me")
C.MEAL = map("veceru|veceri|vecer=dinner obed=lunch ranajky|snidani|snidane=breakfast")
C.DAYP = map("vecera=evening dna|dne=day vikendu|vikendu=weekend")
C.PREP = map("na=on v|ve|vo=in pod=under pri|u=at vedla|vedle=next_to")
C.NEWNP = map("novy|novej|nova=new hlavny|hlavni=main najlepsi|nejlepsi=best tank=tank healer=healer leader=leader")
C.SUPPLY = map("sipy=arrows naboje=ammo poty|potiony|lektvary|elixiry=potions bandaze=bandages reagenty|reagencie=reagents peniaze|penize=money")
C.WITH = map("s|so|se=with")
C.N = false     -- a number as typed (handled in match)
C.NTH = map("prvy|prvni=first druhy=second treti|tretii=third")

local GOW = set("ist jit idem ides ide ideme idete idu jdu jdes jde jdeme jdete jdou pojdeme pojdem pojdes pojde pujdu pujdeme pujdes pujde isiel isla isli siel sla sli sel pod podme podte pojd pojdme pojdte zajst zajdem zajdeme skocit skocim pojedeme pojedu jedeme jedu cestujeme pozvat pozvem pozyvam chod chodim chodime")
local AND = set("a ale lebo pretoze protoze ze takze tak alebo nebo")
local LEAD = set("ahoj cau nazdar hej hele no tak ale a ved vsak jo ano nie ne prosim prosimta sorry jaj sakra")

local function compile()
    local out = {}
    for i = 1, tgetn(RAW) do
        local src, res = RAW[i][1], RAW[i][2]
        do
            local p = { el = {}, out = {}, need = nil, rel = RAW[i].rel, cmp = RAW[i].cmp, talk = RAW[i].talk, inf = RAW[i].inf, later = RAW[i].later, go = RAW[i].go }
            for w in gfind(src, "%S+") do
                local opt = strsub(w, 1, 1) == "?"
                if opt then w = strsub(w, 2) end
                local e = { opt = opt }
                local _, _, cl = strfind(w, "^<(%u%w*)>$")
                if w == "^" and tgetn(p.el) == 0 then p.start = true; e = nil
                elseif w == "$" then p.stop = true; e = nil
                elseif cl then e.class = cl
                elseif w == "*" or w == "+" then e.run = w
                elseif strsub(w, 1, 1) == "@" then e.verb = strsub(w, 2); if strfind(e.verb, "|", 1, true) then e.verb = "inf" end
                else
                    e.words = {}
                    for x in gfind(w, "[^|]+") do e.words[x] = true end
                    if not opt and not p.need then p.need = e.words end
                end
                if e then tinsert(p.el, e) end
            end
            for w in gfind(res, "%S+") do tinsert(p.out, w) end
            tinsert(out, p)
        end
    end
    return out
end
local PATTERNS

-- a noun with its small words, without a preposition: the last token or nil
local function npOf(pair, toks, a)
    if toks[a] and (toks[a].key == "horda" or toks[a].key == "aliancia" or toks[a].key == "aliance" or toks[a].key == "ally") then return a end
    local g = toks[a] and not toks[a].nat and CT.orderTables.nounGroup(pair, toks, a, tgetn(toks))
    if not g or g.prep or g.pron or not g.b then return nil end
    local e = CT.orderTables.headEnglish(pair, toks[g.head or g.b])
    if e == nil and a == 1 and not strfind(toks[g.b].orig or "", "^%u") and not g.det then return nil end
    return g.b
end
local function classOf(name, t)
    if name == "GOLD" then local _, _, d = strfind(t.orig or "", "^(%d+[gGsSkK]?)$"); return d end
    if name == "N" then
        local _, _, d = strfind(t.key, "^(%d+)$")
        if d then return d end
        local e = CT._natPair and CT._tokEnglish(CT._natPair, t)
        if type(e) == "string" and strfind(" two three four five six seven eight nine ten eleven twelve thirteen fourteen fifteen sixteen seventeen eighteen nineteen twenty thirty forty fifty ", " " .. e .. " ", 1, true) then return e end
        return nil
    end
    if name == "ANY" then return type(CT._natPair and CT._tokEnglish(CT._natPair, t) or nil) == "string" and CT._tokEnglish(CT._natPair, t) or nil end
    local c = C[name]
    return c and (c[t.key] or c[raw(t)])
end

local function verbOf(pair, t, what)
    if what == "inf" then
        local e = infOf(pair, t)
        return e and { verb = e }
    end
    if what == "imp" then
        local e = CT._VK(pair, t) == "imp" and CT._tokEnglish(pair, t)
        return type(e) == "string" and { verb = e } or nil
    end
    local v = CT.orderTables.verbInfo(pair, t)
    if not v or not v.base then return nil end
    local past = v.tense == "past"
    local ok
    if what == "negpast" then ok = past and v.neg
    elseif what == "v2" then ok = v.tense == "pres" and not v.neg and v.kind == 2 and not CT.orderTables.STATIVE[v.base]
    elseif what == "past" then ok = past and not v.neg
    elseif what == "v1" then ok = v.tense == "pres" and not v.neg and v.kind == 1 and not CT.orderTables.STATIVE[v.base]
    elseif what == "v3" then ok = not past and v.tense ~= "mod" and not v.neg and (v.kind == 3 or v.kind == 6)
    elseif what == "finx" then ok = (past or v.tense == "pres") and (v.kind == "past" or v.kind == 3) and not CT.orderTables.DITR[v.base] and not strfind(" say help call like want allow order cook wish tell write have ", " " .. v.base .. " ", 1, true)
    elseif what == "fin" then ok = (past or v.tense == "pres") and (v.kind == "past" or v.kind == 3) end
    if not ok then return nil end
    -- the word with "he" before it
    local w
    if past then w = v.neg and "didn't " .. v.base or v.word or CT._enPast(v.base)
    elseif v.prog then w = (v.neg and "isn't " or "is ") .. CT.orderTables.ingOf(v.base)
    else w = v.neg and "doesn't " .. v.base or CT._en3(v.base) end
    return { verb = v.base, word = w }
end

-- match element ei at token ti; nc = captures so far (they are written into
-- caps by number, so a failed try is simply overwritten); returns the end
local function match(pair, toks, p, ei, ti, caps, nc)
    local e = p.el[ei]
    local n = tgetn(toks)
    if not e then
        if p.stop and ti <= n then return nil end
        return ti - 1
    end
    if e.run then
        local from = e.run == "+" and 1 or 0
        if not p.el[ei + 1] then
            if n - ti + 1 < from then return nil end
            for j = ti, n do if toks[j].nat then return nil end end
            caps[nc + 1] = { a = ti, b = n }
            return n
        end
        for len = from, n - ti + 1 do
            if len > 0 and toks[ti + len - 1].nat then return nil end
            local r = match(pair, toks, p, ei + 1, ti + len, caps, nc + 1)
            if r then caps[nc + 1] = { a = ti, b = ti + len - 1 }; return r end
        end
        return nil
    end
    if e.verb == "np" then
        local l = npOf(pair, toks, ti)
        if not l then return nil end
        local r = match(pair, toks, p, ei + 1, l + 1, caps, nc + 1)
        if r then caps[nc + 1] = { a = ti, b = l } end
        return r
    end
    local t = toks[ti]
    local ok, cap = false, nil
    if t and not t.nat and not t.idiom then
        if e.words then ok = e.words[t.key] or e.words[raw(t)]
        elseif e.class then cap = classOf(e.class, t); ok = cap
        elseif e.verb then cap = verbOf(pair, t, e.verb); ok = cap end
    end
    if ok then
        local r = match(pair, toks, p, ei + 1, ti + 1, caps, cap and nc + 1 or nc)
        if r then if cap then caps[nc + 1] = cap end return r end
    end
    if e.opt then return match(pair, toks, p, ei + 1, ti, caps, nc) end
    return nil
end

local function person(p, f, pair)
    if f == "subj" then return SUBJ[p] elseif f == "obj" then return OBJ[p] elseif f == "poss" then return POSS[p]
    elseif f == "be" then return BE[p] elseif f == "was" then return WAS[p] elseif f == "amq" then return AMQ[p]
    elseif f == "dont" then return THIRD[p] and "doesn't" or "don't"
    elseif f == "ive" then return SUBJ[p] .. (THIRD[p] and "'s" or "'ve")
    elseif f == "do" then return ""
    elseif f == "doq" then return (THIRD[p] and "does " or "do ") .. SUBJ[p]
    elseif f == "have" then return THIRD[p] and "has" or "have"
    elseif f == "haven't" then return THIRD[p] and "hasn't" or "haven't" end
end

local function build(pair, toks, a, b, p, caps)
    local list, buf = {}, {}
    local third = false
    local function flush()
        if tgetn(buf) > 0 then tinsert(list, newTok(pair, tconcat(buf, " "))); buf = {} end
    end
    local i, n = 1, tgetn(p.out)
    while i <= n do
        local w = p.out[i]
        local _, _, k, f = strfind(w, "^%$(%d):?(.*)$")
        if w == "a:ago" then
            local _, _, k2 = strfind(p.out[i + 1], "%$(%d)")
            local u = caps[tonumber(k2)]
            tinsert(buf, (u == "hour" and "an " or "a ") .. u .. " ago"); i = i + 1
        elseif not k then
            if third and (w == "feel" or w == "have") then w = w == "have" and "has" or "feels" end
            if w ~= "never" then third = false end
            tinsert(buf, w)
        else
            local c = caps[tonumber(k)]
            if f == "ago" then
                local _, _, k2 = strfind(p.out[i + 1], "%$(%d)")
                local u = caps[tonumber(k2)]
                local num = strgsub(c, "_", " ")
                if num == "a" then num = u == "hour" and "an" or "a" elseif num ~= "1" then u = u .. "s" end
                tinsert(buf, num .. " " .. u .. " ago"); i = i + 1
            elseif type(c) == "string" then
                local x = f ~= "" and person(c, f, pair) or strgsub(c, "_", " ")
                if f == "do" then third = THIRD[c] end
                if x ~= "" then tinsert(buf, x) end
            elseif c and c.verb then
                if f == "ing" then tinsert(buf, CT.orderTables.ingOf(c.verb))
                elseif f == "pp" then tinsert(buf, pp(c.verb))
                elseif f == "word" then tinsert(buf, c.word)
                else tinsert(buf, c.verb) end
            elseif c then
                flush()
                for j = c.a, c.b do tinsert(list, toks[j]) end
            end
        end
        i = i + 1
    end
    flush()
    if p.inf then
        local t = list[1]
        t.phrase, t.nat, t.natinf = nil, nil, true
        pair.infinitive[t.key] = true
    end
    local nn = tgetn(toks)
    local all = {}
    for j = 1, a - 1 do tinsert(all, toks[j]) end
    for j = 1, tgetn(list) do tinsert(all, list[j]) end
    for j = b + 1, nn do tinsert(all, toks[j]) end
    for j = nn, 1, -1 do tremove(toks, j) end
    for j = 1, tgetn(all) do tinsert(toks, all[j]) end
end

local PERSON = set("guy man dude boy girl woman player friend tank healer rogue mage priest warrior hunter druid paladin shaman warlock dps leader brother sister people person someone somebody everyone one buddy mate kid")
-- "az" at the start of a part is "when" ("az prides, napis"), not "until",
-- unless somebody waits
local function fixWords(pair, toks)
    local t, u = toks[1], toks[2]
    if t and u and (t.key == "az" or t.key == "ked" and raw(t) == "az") and not pair.natWait then
        local v
        for i = 2, tgetn(toks) do
            if type(CT._VK(pair, toks[i])) == "number" or toks[i].key == "budes" or toks[i].key == "bude" or toks[i].key == "budem" or toks[i].key == "budete" or toks[i].key == "budeme" then v = true end
        end
        if v and CT.pairs["sk-en"].phrases["ked"] then t.key = "ked"; t.acc = nil; t.exp = nil end
    end
    -- "daj vedieť až budeš hotový" = when
    for i = 3, tgetn(toks) do
        if raw(toks[i]) == "az" and strfind(" vediet vedet napis ozvi zavolaj napiste ", " " .. raw(toks[i - 1]) .. " ", 1, true) and pair.phrases["ked"] then toks[i].key = "ked"; toks[i].acc = nil; toks[i].exp = nil end
    end
    -- "moj brat hra": brother, not the Czech "to take"
    for i = 1, tgetn(toks) do
        local a, b = toks[i - 1], toks[i + 1]
        if toks[i].key == "brat" and toks[i].orig ~= "br\195\161t" and pair.phrases["bratr"] and (a and strfind(" moj muj tvoj tvuj jeho jej nas vas jeji muoj ", " " .. a.key .. " ", 1, true) or i == 1 and b and (C.DAT[b.key] or C.ACC[b.key] or CT._VK(pair, b) == 3)) then
            toks[i].key = "bratr"; toks[i].acc = nil
        end
    end
    pair.natWait = nil
    for i = 1, tgetn(toks) do
        if strfind(toks[i].key, "^[pvd]?o?ck[ae][jlmstv]") or strfind(toks[i].key, "^zostan") or strfind(toks[i].key, "^vydrz") then pair.natWait = true end
    end
end

-- "u nas je skoro polnoc" = it's almost midnight here, "v lete je tu hrozny
-- vedro" = it's terribly hot here in the summer, "je tu nejaky hordak" =
-- there's some horde player here: a part with "is" and no subject before it
local PRED = map("zima=cold chladno=cold teplo=warm horko|horuco|vedro=hot tma=dark mrtvo=dead nuda=boring klid|ticho|kludno|klidno|pokoj=quiet plno=crowded "
    .. "prazdno=empty polnoc|pulnoc=midnight krasne=beautiful pekne|hezky=nice hnusne|skarede|osklivo=nasty draho=expensive fajn|dobre=nice zle|spatne=bad super=great vlhko=humid neskoro|pozde=late")
local INTENS = map("strasna|strasny|strasne|strasnej|hrozna|hrozny|hrozne|hroznej|desne|desna=terribly velmi|moc|velice|fest=very celkom|celkem|docela|dost=pretty skoro=almost uz=already pekna|poriadna|poradna=really trochu=a_bit uplne|uplna=completely prilis=too")
local BEW = map("je=it's bolo|bylo=it_was bude=it'll_be")
local THERE = map("je=there's bol|byl|bola|byla|bolo|bylo=there_was bude=there'll_be su|sou|jsou=there_are boli|byli|byly=there_were")
local HERE = map("tu|tady|zde=here tam=there vonku|venku=outside doma=at_home vsude|vsade=everywhere dnes|dneska=today vcera=yesterday zajtra|zitra=tomorrow vecer=in_the_evening teraz|ted=now rano=in_the_morning")
local function natBe(pair, toks)
    if pair.sepAsk then return end
    local n = tgetn(toks)
    local Q = CT.orderTables
    local first = 1
    while toks[first] and LEAD[toks[first].key] and first < 3 do first = first + 1 end
    local i, be = first, nil
    local groups, loc, time, here = {}, {}, {}, false
    local function place()
        local t = toks[i]
        if not t or t.nat or t.idiom then return false end
        local h = HERE[t.key] or HERE[raw(t)]
        if h then
            if h == "here" then here = true
            elseif h == "today" or h == "yesterday" or h == "tomorrow" or h == "now" or strfind(h, "^in_") then tinsert(time, (strgsub(h, "_", " ")))
            else tinsert(loc, (strgsub(h, "_", " "))) end
            i = i + 1
            return true
        end
        local nx = toks[i + 1]
        if (t.key == "u" or t.key == "pri") and nx and (nx.key == "nas" or nx.key == "vas") and not (toks[i + 2] and not THERE[toks[i + 2].key]) then
            if nx.key == "nas" then here = true else tinsert(loc, "where you are") end
            i = i + 2
            return true
        end
        local g = Q.nounGroup(pair, toks, i, n)
        if g and g.prep and not g.pron and strfind(" v vo ve na pri u pod nad za pred okolo ", " " .. g.prep .. " ", 1, true) then
            tinsert(groups, { a = g.a, b = g.b }); i = g.b + 1
            return true
        end
        return false
    end
    while i <= n and place() do end
    local t = toks[i]
    if not t or not THERE[t.key] and not THERE[raw(t)] then return end
    if i == first and not (toks[i + 1] and (HERE[toks[i + 1].key])) then return end
    be = THERE[t.key] and t.key or raw(t)
    i = i + 1
    while i <= n and place() do end
    local subjIt = false
    if toks[i] and toks[i].key == "to" and toks[i + 1] then subjIt = true; i = i + 1 end
    local int
    while toks[i] and toks[i + 1] and (INTENS[toks[i].key] or INTENS[raw(toks[i])]) do
        int = (int and int .. " " or "") .. strgsub(INTENS[toks[i].key] or INTENS[raw(toks[i])], "_", " "); i = i + 1
    end
    if not toks[i] then return end
    local list = {}
    local word = PRED[raw(toks[i])] or PRED[toks[i].key]
    local neuter = false
    if not word and strfind(toks[i].key, "[oe]$") and Q.adjish(pair, toks[i]) then
        local g = Q.nounGroup(pair, toks, i, n)
        if not g then word = CT._tokEnglish(pair, toks[i]) end
    end
    if word == "crowded" and toks[i + 1] and not HERE[toks[i + 1].key] then return end
    if word and BEW[be] then
        i = i + 1
        while i <= n and place() do end
        if i <= n then return end
        local w = strgsub(BEW[be], "_", " ")
        if int == "almost" and w == "it's" and word == "midnight" then w = "it's" end
        tinsert(list, newTok(pair, w .. " " .. (int and int .. " " or "") .. word))
    else
        if subjIt or int and int ~= "already" then return end
        local g = Q.nounGroup(pair, toks, i, n)
        if not g or g.prep or g.pron then return end
        -- "na vojne bol kucharom" = he was a cook
        if strfind(toks[g.head].key, "[oey]m$") or strfind(toks[g.head].key, "ou$") then return end
        local h = toks[g.head]
        local e = CT._tokEnglish(pair, h)
        if strfind(h.orig or "", "^%u") or type(e) ~= "string" or strfind(" ten ta to tento tato toto tenhle tahle moj moja moje muj ma tvoj tvoja tvuj nas nasa vas vasa ", " " .. (g.det or "-") .. " ", 1, true) or g.det and pair.lemmas == nil then return end
        i = g.b + 1
        -- "v tomto patchi je hunter dost slaby" = the hunter is pretty weak in this patch
        if toks[i] and (tgetn(groups) + tgetn(loc) + tgetn(time) > 0 or here) and be ~= "bolo" and be ~= "bylo" then
            local j, it2 = i, nil
            if toks[j + 1] and (INTENS[toks[j].key] or INTENS[raw(toks[j])]) then it2 = strgsub(INTENS[toks[j].key] or INTENS[raw(toks[j])], "_", " "); j = j + 1 end
            if j == n and Q.adjish(pair, toks[j]) and type(CT._tokEnglish(pair, toks[j])) == "string" then
                local pl = Q.isPlural(pair, g, toks)
                local w = ({ je = "is", bol = "was", byl = "was", bola = "was", byla = "was", bude = "will be" })[be] or (strfind(be, "^b") and "were" or "are")
                if not g.det and not pl and not Q.NOBODY[toks[g.head].key] and not strfind(tostring(e), "^every") then tinsert(list, newTok(pair, "the")) end
                for x = g.a, g.b do tinsert(list, toks[x]) end
                tinsert(list, newTok(pair, w .. (it2 and " " .. it2 or "")))
                tinsert(list, toks[j])
                i = n + 1
                e = false
            end
        end
        if e then
        while i <= n and place() do end
        if i <= n then return end
        if not (here or tgetn(loc) + tgetn(groups) > 0) then return end
        local w = strgsub(THERE[be], "_", " ")
        tinsert(list, newTok(pair, w))
        for j = g.a, g.b do tinsert(list, toks[j]) end
        end
    end
    if here and tgetn(groups) == 0 or here and word then tinsert(loc, 1, "here") end
    for j = 1, tgetn(loc) do tinsert(list, newTok(pair, loc[j])) end
    for j = 1, tgetn(groups) do for k = groups[j].a, groups[j].b do tinsert(list, toks[k]) end end
    for j = 1, tgetn(time) do tinsert(list, newTok(pair, time[j])) end
    local all = {}
    for j = 1, first - 1 do tinsert(all, toks[j]) end
    for j = 1, tgetn(list) do tinsert(all, list[j]) end
    for j = n, 1, -1 do tremove(toks, j) end
    for j = 1, tgetn(all) do tinsert(toks, all[j]) end
    pair.natHit = true
end

local FEM = set("mom sister wife girlfriend grandma daughter mother")
function CT.natTokens(pair, toks)
    PATTERNS = PATTERNS or compile()
    CT._natPair = pair
    local n = tgetn(toks)
    if n == 0 then return end
    local have = {}
    pair.natKeys = {}
    for i = 1, n do have[toks[i].key] = true; have[raw(toks[i])] = true; tinsert(pair.natKeys, toks[i].key) end
    fixWords(pair, toks)
    local kin
    for i = 1, n do if toks[i] and C.KIN[toks[i].key] then kin = toks[i].key; break end end
    for x = 1, tgetn(PATTERNS) do
        local p = PATTERNS[x]
        local need = not p.need
        if p.talk and not (have.rozpravat or have.mluvit or have.hovorit or have.povidat or have.bavit or have.kecat) then need = "no" end
        if p.cmp and not strfind(tconcat(pair.natKeys, " ") .. " ", "[sš]ie? ") then need = "no" end
        if p.go then
            need = "no"
            for w in pairs(have) do if GOW[w] then need = true end end
        end
        if p.later and not pair.natSeg then need = "no" end
        if p.rel and not pair.natNoun then need = "no" end
        if p.need and need ~= "no" then for w in pairs(p.need) do if have[w] then need = true; break end end end
        if need and need ~= "no" then
            local s, hit = 1, nil
            -- "ahoj, ..." is cut at the comma; "no nechce sa mi" is not
            local last = tgetn(toks)
            if p.start then last = 1; while toks[last] and LEAD[toks[last].key] and last < 3 do last = last + 1 end end
            local nt = tgetn(toks)
            while s <= nt do
                -- a "^" pattern also starts after "and", "but", "because"
                if s <= last or not p.start or AND[toks[s - 1].key] then
                local caps = {}
                local e = match(pair, toks, p, 1, s, caps, 0)
                if e and e >= s then build(pair, toks, s, e, p, caps); hit = true; break end
                end
                s = s + 1
            end
            if hit then pair.natHit = true end
        end
    end
    -- "mama ma volá" became one piece: the next line still goes on about her
    if pair.talk and pair.natHit and kin and toks[1] then
        local left = false
        for i = 1, tgetn(toks) do if toks[i].key == kin then left = true end end
        if not left then toks[1].ctx = { g = FEM[C.KIN[kin]] and "f" or "m", p = true, en = C.KIN[kin] } end
    end
    natBe(pair, toks)
    pair.natSeg = not pair.natBreak
    if pair.natBreak then pair.natNoun, pair.natWait = nil, nil end
    -- does this part end in a person ("ten chlap, co ...")
    local t = toks[tgetn(toks)]
    local e = t and CT.orderTables.headEnglish(pair, t)
    if type(e) == "string" then local _, _, w = strfind(e, "(%a+)$"); e = w end
    pair.natNoun = not pair.natBreak and t and (PERSON[t.key] or type(e) == "string" and PERSON[e]) and true or nil
end

---------------------------------------------------------------------------
-- the finished English
---------------------------------------------------------------------------
local KINW = set("girlfriend boyfriend brother sister father mother dad mom mum dog cat wife husband grandma grandpa son daughter")
local OBJW = set("me you him her us them it")
local NOOB = set("ninja wipe noob bot newbie nab casual tryhard scam bug troll")
local NUMW = set("two three four five six seven eight nine ten eleven twelve several twenty")
local AUXV = set("is are am was were do does did can could will would should have has had is isn't aren't don't doesn't didn't can't won't")
local HELLO = set("good hi hey hello yes no ok okay well sorry thanks so guys man people dude")
local CONJ = set("that if whether where how what who why when which because until while unless as before after than")
-- "I think, that" -> "I think that" / "I think"; "where are you, when ..."
local function commas(s, msg)
    return (strgsub(s, "([^%.,!%?;:]+), (%a+) (%S+)", function(a, c, nx)
        -- "that" is only "že" here, not "that dog"
        if c == "that" and msg and not strfind(" " .. strgsub(strlower(CT.stripAccents(msg)), "%p", " ") .. " ", " ze ", 1, true) and not strfind(" I you he she we they ", " " .. nx .. " ", 1, true) then return a .. ", " .. c .. " " .. nx end
        if not CONJ[c] then return a .. ", " .. c .. " " .. nx end
        local cnt = 0
        for _ in gfind(a, "%S+") do cnt = cnt + 1 end
        local _, _, f = strfind(strlower(a), "^%s*(%S+)")
        -- "remember, that money ..." = remember that money
        if c == "that" and cnt == 1 and msg and strfind(" remember notice imagine know think look pretend hope believe suppose means said says ", " " .. (f or "") .. " ", 1, true) then return a .. " " .. c .. " " .. nx end
        if cnt < 2 or HELLO[f or ""] or AUXV[strlower(nx)] and c ~= "that" and c ~= "which" then return a .. ", " .. c .. " " .. nx end
        return a .. " " .. c .. " " .. nx
    end))
end
local PLAIN = {
    { "hich of do ", "([Ww])hich of do (%a+) ", "%1hich of %2 " },
    { " do a ", " do a ([%a]+[^s%A]s) ", " do %1 " }, { "it would go it ", "it would go it ", "it would go " },
    -- "I'm sorry that I ..." keeps its "that"; after these it is dropped
    { "think that ", "([Tt]hink) that ([%a']+) ", function(a, b) if strfind(" is was isn't wasn't ", " " .. b .. " ", 1, true) then return a .. " that " .. b .. " " end return a .. " " .. b .. " " end },
    { "thought that ", "([Tt]hought) that ([%a']+) ", function(a, b) if strfind(" is was isn't wasn't ", " " .. b .. " ", 1, true) then return a .. " that " .. b .. " " end return a .. " " .. b .. " " end },
    { "anymore", "n't have any ([%a ]-) anymore", function(x) return "n't have any " .. x .. " left" end },
    { " know", " doesn't know to (%a+)", " can't %1" }, { " know", " don't know to (%a+)", " can't %1" },
    { "know", "([Dd])o you know to (%a+)", function(d, v) return (d == "D" and "C" or "c") .. "an you " .. v end },
    { "knows to ", " knows to (%a+)", " can %1" }, { "you know to ", " you know to (%a+)", " you can %1" },
    { "how to the ", " how to the (%a+)", " how to %1" },
    { " key", " key from ([the ]*)(%a+)", function(t, w) if strfind(" door doors gate house room car cage apartment dungeon entrance ", " " .. w .. " ", 1, true) then return " key to " .. t .. w end return " key from " .. t .. w end },
    { "listen", "([Ll]isten%a*) music", "%1 to music" },
    { "What are you listening", "^What are you listening%?", "What are you listening to?" },
    { " too a lot", " too a lot of", " too much" }, { "terribly a lot", "terribly a lot", "a hell of a lot" },
    { "ast week", "^Past week", "Last week" }, { " past week", " than past week", " than last week" },
    { "Good day", "^Good day", "Hello" },
    { " 0", "(%d): (%d)", "%1:%2" }, { ": ", "(%d): (%d)", "%1:%2" },
    { " g", "(%d) g([ %.,!%?])", "%1g%2" }, { " g", "(%d) g$", "%1g" },
    { "Still ", "^Still (%d+) (%a+)", "%1 more %2" }, { " 1 more", "^1 more (%a+)s ", "1 more %1 " },
    { "lmost ", "^Almost (%a+) (%a+)", function(p, v) if strfind(" we he she they you I ", " " .. p .. " ", 1, true) then return strupper(strsub(p, 1, 1)) .. strsub(p, 2) .. " almost " .. v end return "Almost " .. p .. " " .. v end },
    { "again", "^(.-) again (is %a+ing.-)([%.!%?]*)$", "%1 %2 again%3" }, { "again", "^(.-) again (are %a+ing.-)([%.!%?]*)$", "%1 %2 again%3" },
    { " again ", "^([%a ]+) again (ran away)([%.!%?]*)$", "%1 %2 again%3" },
    { "It ", "^It (I %a+n't %a+)([%.!%?]*)$", "%1 that%2" }, { "It ", "^It (I %a+n't %a+ing)([%.!%?]*)$", "%1 that%2" },
    { "wice more", "([Tt])wice more (%a+) than", function(t, a) local b = ({ expensive = "expensive", bigger = "big" })[a] or a return t .. "wice as " .. b .. " as" end },
    { "worth it to ", "worth it to (%a+)", function(v) return "worth " .. CT.orderTables.ingOf(v) end },
    { "What more ", "^What more (.-), that more it to me enjoys", "The more %1, the more I enjoy it" },
    { "percents", "percents", "percent" },
    { "leave from the ", "([Ll]eave) from the ", "%1 the " }, { "looks that ", "([Ii])t looks that ", "%1t looks like " }, { "it looks like, ", "([Ii]t looks like), ", "%1 " }, { "t looks like, ", "([Ii]t looks like), ", "%1 " },
    { "die", "^Yesterday my (%a+) died at night", "My %1 died last night" }, { "that the best", "([Tt])hat's that the ", "%1hat's the " }, { "omputer hung me", "[Tt]he computer hung me", "My computer froze" },
    { "What everything ", "^What everything ", "What all " },
    { " it it", " it it([ %.,!%?])", " it%1" }, { " it it", " it it$", " it" }, { "ooks well", "([Ll])ooks well", "%1ooks good" }, { "ooked well", "([Ll])ooked well", "%1ooked good" },
    { "ive ", "([Gg]ive) (%a+) (%a+)", function(g, a, b) if OBJW[a] and a ~= "it" and (b == "him" or b == "it") then return g .. " it to " .. a end return g .. " " .. a .. " " .. b end },
    { "sure that ", "sure that ([%a']+) ", function(b) if strfind(" it's he she we you they I I'm he's she's we're you're they're it'll I'll ", " " .. b .. " ", 1, true) then return "sure " .. b .. " " end return "sure that " .. b .. " " end },
    { "?", "^(%a+) (%a+) ([^%.!%?]+)%?", function(p, m, x) if strfind(" We I You He She They It ", " " .. p .. " ", 1, true) and strfind(" could can should would ", " " .. m .. " ", 1, true) then return strupper(strsub(m, 1, 1)) .. strsub(m, 2) .. " " .. (p == "I" and p or strlower(p)) .. " " .. x .. "?" end return p .. " " .. m .. " " .. x .. "?" end },
    { "hen ", "^(When) (%a+) (%a+) (%a+)", function(w, o, p, v) if OBJW[o] and strfind(" I we he she they ", " " .. p .. " ", 1, true) then return w .. " " .. p .. " " .. v .. " " .. o end return w .. " " .. o .. " " .. p .. " " .. v end },
    { "Please, please", "Please, please", "Please" }, { "meet near ", "meet near ", "meet at " }, { "met near ", "met near ", "met at " },
    { " on ", "([Ss]hout%a*) on ", "%1 at " }, { " on ", "([Yy]ell%a*) on ", "%1 at " }, { " on ", "([Ll]augh%a*) on ", "%1 at " }, { " on ", "([Ss]mil%a+) on ", "%1 at " }, { " on ", "([Aa]im%a*) on ", "%1 at " },
    { " mad on ", " mad on ", " mad at " }, { "angry on ", "angry on ", "angry at " }, { "proud on ", "proud on ", "proud of " }, { "eact", "([Rr]eact%a*) on ", "%1 to " }, { "ember on ", "([Rr]emember) on ", "%1 " },
    { "log in on ", "log in on ", "log in to " }, { "logged in on ", "logged in on ", "logged in to " }, { "log in into ", "log in into ", "log into " },
    { "repare", "([Pp]repare%a*) on ", "%1 for " }, { "epl", "([Rr]epl%a+) (%a+)", function(v, o) if OBJW[o] then return v .. " to " .. o end return v .. " " .. o end },
    { "ait", "([Ww]ait%a*) (%a+)", function(v, o) if OBJW[o] then return v .. " for " .. o end return v .. " " .. o end },
    { "isten", "([Ll]isten%a*) (%a+)", function(v, o) if OBJW[o] then return v .. " to " .. o end return v .. " " .. o end },
    { "aid ", "([ %.])said (%a+)", function(a, o) if OBJW[o] and o ~= "it" and o ~= "her" then return a .. "told " .. o end return a .. "said " .. o end },
    { "peak", " speaks that", " says that" }, { "peak", " speaks, that", " says that" },
    { " in the ", "([Tt])omorrow in the (%a+)", function(t, d) if d == "evening" or d == "morning" or d == "afternoon" then return t .. "omorrow " .. d end return t .. "omorrow in the " .. d end },
    { "oday in the ", "([Tt])oday in the evening", function(t) return (t == "T" and "T" or "t") .. "onight" end }, { "oday in the ", "([Tt])oday in the morning", "%1his morning" }, { "oday in the ", "([Tt])oday in the afternoon", "%1his afternoon" },
    { "esterday in the evening", "([Yy])esterday in the evening", function(y) return (y == "Y" and "L" or "l") .. "ast night" end }, { "esterday in the ", "([Yy])esterday in the (%a+)", "%1esterday %2" },
    { "Take it you", "Take it you", "You take it" }, { " guilt", "my guilt", "my fault" }, { " guilt", "your guilt", "your fault" }, { " guilt", "his guilt", "his fault" },
    { "very fine", "very fine", "very well" }, { "already am ", "I already am ", "I'm already " }, { "have still ", "([%a]+) have still ", "%1 still have " }, { "has still ", "([%a]+) has still ", "%1 still has " },
    { " to help with", "need to help with", "need help with" }, { "hope so", "([Hh])ope so that", "%1ope" }, { "ope that ", "([Hh]ope) that ([%a']+) ", function(a, b) if strfind(" is was isn't wasn't ", " " .. b .. " ", 1, true) then return a .. " that " .. b .. " " end return a .. " " .. b .. " " end },
    { "I try, but", "^I try, but", "I'm trying, but" }, { "lad that ", "([Gg]lad) that ([IywtshYWTSH][%a']+) ", function(a, b) if strfind(" that the you we they she ", " " .. b .. " ", 1, true) and b ~= "that" then return a .. " " .. b .. " " end return a .. " that " .. b .. " " end },
    { " full ", "( [ia][sr]e?) full (%a+)", function(a, w) if strfind(" of tonight he she it now already and but again today or here there mana health ", " " .. w .. " ", 1, true) then return a .. " full " .. w end return a .. " full of " .. w end },
    { "enough ", "enough (%a+) to the (%a+)", "enough %1 for the %2" },
    { "that I", "^Sorry, that I", "Sorry I" }, { " more ", "^(%d+) more ([^s ]+)([ %.,!])", function(n, w, e) if n ~= "1" and strfind(" second minute hour day level bar percent quest ", " " .. w .. " ", 1, true) and w ~= "percent" then w = w .. "s" end return n .. " more " .. w .. e end },
    { "please to ", "^(%a+ you please) to ", "%1 " }, { "how come could", "how come could", "how he could" },
    { " on b", "(go%a*) on bg", "%1 to a bg" },
    { " it ", "^(%u%a+) it ([%a ]-)(%a+s)([%.!]*)$", function(w, a, v, e) if strfind(" Someone Somebody Everyone Everybody Nobody ", " " .. w .. " ", 1, true) and (a == "" or a == "definitely " or a == "always ") then return w .. " " .. a .. v .. " it" .. e end return w .. " it " .. a .. v .. e end },
    { "ithout a ", "([Ww]ithout) an? (%a+ing)", "%1 %2" },
    { " no ", "(n't %a+) no ", "%1 any " }, { "have any ", "n't have any ([%a ]-) anymore", "n't have any %1 left" },
    { " nothing", "(n't %a+) nothing", "%1 anything" },
    { "lready ", "^(%a+) already they're ", "%1 are already " },
    { "Hi people", "^Hi people", "Hi guys" }, { "Hello people", "^Hello people", "Hello guys" },
    { " please ", "([Gg]ive me) please (%a[^,]*)$", "%1 %2 please" },
    { "me ", "([Gg]ive me) ([bhprsi]%a+)", function(g, w) if strfind(" buff heal portal ress res rez summon invite hint ", " " .. w .. " ", 1, true) then return g .. " a " .. w end return g .. " " .. w end },
    { "threw me heal", "threw me heal", "threw me a heal" },
    { "Morning ", "^Morning (%a+) ", function(p) if strfind(" I we you he she they ", " " .. p .. " ", 1, true) then return "In the morning " .. p .. " " end return "Morning " .. p .. " " end },
    { " to the ", "(ha[dsv]e?) to the (%a+)", function(h, w) if strfind(" log shovel hurry sleep work rest repair drive restart ", " " .. w .. " ", 1, true) then return h .. " to " .. w end return h .. " to the " .. w end },
    { "When is the more ", "When is the more ", "When is the next " }, { "hen is more ", "hen is more ", "hen is the next " },
    { " is ", "( is) (%a+)$", function(a, w) if NOOB[w] then return a .. " a " .. w end return a .. " " .. w end },
    { " is ", "( is) (%a+)([,%.!])", function(a, w, c) if NOOB[w] then return a .. " a " .. w .. c end return a .. " " .. w .. c end },
    { "I am ", "I am ", "I'm " }, { " will ", "^(%a+) will ", function(p) if strfind(" I We You They He She ", " " .. p .. " ", 1, true) then return p .. "'ll " end return p .. " will " end },
    { "must ", "([IWwYyT][ehou]*y?) must ", function(p) if strfind(" I we you they We You They ", " " .. p .. " ", 1, true) then return p .. " have to " end return p .. " must " end },
    { ", let ", "([Tt]ell %a+), let %a+ ", "%1 to " }, { "stop to ", "stop to (%a+)", function(v) return "stop " .. CT.orderTables.ingOf(v) end },
    { "old ", "([Tt]old %a+) that you shouldn't ", "%1 not to " }, { "old ", "([Tt]old %a+) that you don't have to ", "%1 not to " },
    { "ust ", "([ %.,])just (I'm) ", "%1I'm just " }, { "ust ", "^Just (%a+'%a+) (%a+ing)", function(a, b) if a == "I'm" then return "I'm just " .. b end return strupper(strsub(a, 1, 1)) .. strsub(a, 2) .. " just " .. b end },
    { " to ", "([Tt]ell) to (%a+)", function(a, b) if strfind(" me you him her us them ", " " .. b .. " ", 1, true) then return a .. " " .. b end return a .. " to " .. b end },
    { "It ", "^It (%a+) (.+)$", function(p, x)
        if not strfind(" I we you they ", " " .. p .. " ", 1, true) or strfind(x, "[,%?]") then return "It " .. p .. " " .. x end
        p = strupper(strsub(p, 1, 1)) .. strsub(p, 2)
        local _, _, e = strfind(x, "([%.!]*)$")
        x = strsub(x, 1, strlen(x) - strlen(e))
        return p .. " " .. x .. " that" .. e
    end },
    { "should ", "should (%a+) to (%a+)", function(a, b) if strfind(" first also always rather just never still probably soonest ", " " .. a .. " ", 1, true) then return "should " .. a .. " " .. b end return "should " .. a .. " to " .. b end },
    { ", so ", "^(If [^,]+), so (%a+)", "%1, %2" },
    { ", so ", "^(When [^,]+), so (%a+)", "%1, %2" },
    { "that ", "( that [^,]+), (%a+) ", function(a, b) if AUXV[b] then return a .. " " .. b .. " " end return a .. ", " .. b .. " " end },
    { "who ", "( who [^,]+), (%a+) ", function(a, b) if AUXV[b] then return a .. " " .. b .. " " end return a .. ", " .. b .. " " end },
    { "that a ", "(%a+) that a (%a+)", function(v, w) if strfind(" got get have buy bought sell sold want need took take ", " " .. v .. " ", 1, true) then return v .. " that " .. w end return v .. " that a " .. w end },
    { "Probably ", "^Probably (%a+) will ", function(p) if strfind(" we he she they you I it ", " " .. p .. " ", 1, true) then return p .. " will probably " end return "Probably " .. p .. " will " end },
    { "I already I'm", "I already I'm", "I'm already" }, { "lready ", "([Aa])lready I'm ", "I'm already " }, { "lready ", "([Aa])lready we're ", "we're already " },
    { "Outside it", "^Outside (it%'?s?) ([^%.,!%?]+)", function(a, b) if a == "it" then return a .. " " .. b .. " outside" end return a .. " " .. b .. " outside" end },
    { " yet", "Did you (%a+) (.-) yet", function(v, x) return "Have you " .. pp(v) .. " " .. x .. " yet" end },
    { " how ", " more (%a+) how ", " more %1 than " }, { " how come ", "(%a+er) how come ", "%1 than " },
    { "right now", "('ll [^%.,!%?]-) right now", "%1 right away" },
    { "omputer", "(%a+) computer", function(p) if strfind(" restart repair off on turn at from with fix buy ", " " .. p .. " ", 1, true) and p ~= "buy" then return p .. " the computer" end return p .. " computer" end },
    { " no ", ", no for ", ", not for " },
    { "Take it you", "^Take it you$", "You take it" },
}
local ASKV = set("know knows knew remember forgot forget understand tell told ask asked wonder see find idea sure explain show say check guess")
local function indirect(a, w, x, rest, e)
    -- "Jake, what are you doing?" keeps its comma; "I don't know, where" does not
    local typed = a
    a = strgsub(a, ",$", "")
    local lx = strlower(x)
    local whole = a .. " " .. w .. " " .. x .. " " .. rest .. e
    local _, _, v = strfind(a, "(%a+)$")
    local _, _, v2 = strfind(a, "(%a+) %a+$")
    if not (ASKV[v or ""] or ASKV[v2 or ""]) then
        return typed .. " " .. w .. " " .. x .. " " .. rest .. e
    end
    if lx == "is" or lx == "are" or lx == "was" or lx == "were" then
        if strfind(rest, "ing$") or strfind(rest, "^going ") then return whole end
        local _, _, f = strfind(rest, "^(%S+)")
        if w == "where" and not strfind(" the a an my your his her our their its this that these those it he she we you they i everyone everybody someone everything all ", " " .. strlower(f or "a") .. " ", 1, true)
           and strfind(f, "^%l") and lx ~= "are" and lx ~= "were" and not strfind(f, "s$") and not NUMW[f] then rest = "the " .. rest end
        return a .. " " .. w .. " " .. rest .. " " .. x .. e
    end
    local _, _, p, r = strfind(rest, "^(%a+) (.+)$")
    if p and (lx == "do" or lx == "can" or lx == "should" or lx == "will") and strfind(" i you we they I ", " " .. p .. " ", 1, true) then
        if w == "how" and (p == "I" or p == "i") and (lx == "do" or lx == "can") then return a .. " how to " .. r .. e end
        if lx == "do" then return a .. " " .. w .. " " .. p .. " " .. r .. e end
        return a .. " " .. w .. " " .. p .. " " .. x .. " " .. r .. e
    end
    return whole
end
function CT.natEnglish(s, msg)
    if strfind(s, ", ", 1, true) then s = commas(s, msg) end
    -- "I don't know, where is the entrance" = where the entrance is
    if strfind(s, "[ ,]wh%a+ ") or strfind(s, " how ", 1, true) then
        s = strgsub(s, "^([^,%.!%?]*%a+,?) (wh%a+) (%a+) ([^,%.!%?]+)([%.!%?]*)$", indirect)
        s = strgsub(s, "^([^,%.!%?]*%a+,?) (how) (%a+) ([^,%.!%?]+)([%.!%?]*)$", indirect)
    end
    -- the question mark was a guess when the player typed none
    if msg and strfind(s, "%?$") and not strfind(msg, "?", 1, true) and strfind(s, "^I ") then s = strsub(s, 1, -2) end
    if msg then s = strgsub(s, " so a long time", " so long") end
    s = strgsub(s, "Is someone ", "Is anyone "); s = strgsub(s, "(go%a*) on (%u)", "%1 to %2")
    -- "I thought that do you know it": no question order inside a statement
    if strfind(s, " do you ", 1, true) and not strfind(s, "?", 1, true) then
        s = strgsub(s, " (%a+) do you ", function(w) if CONJ[w] then return " " .. w .. " you " end return " " .. w .. " do you " end)
    end
    for i = 1, tgetn(PLAIN) do
        local r = PLAIN[i]
        if strfind(s, r[1], 1, true) then s = strgsub(s, r[2], r[3]) end
    end
    -- "on first try" = on the first try, but "next week", "last time"
    for o in gfind("first last next second third same whole", "%a+") do
        if strfind(s, " " .. o .. " ", 1, true) then
            s = strgsub(s, " (%a+) " .. o .. " (%a+)", function(a, n)
                if strfind(" from on to at for in of near after before with killed kill beat finish finished did need got get reached ", " " .. a .. " ", 1, true)
                   and strfind(n, "^%l") and not strfind(" week month year time weekend monday tuesday wednesday thursday friday saturday sunday summer winter night ", " " .. strlower(n) .. " ", 1, true) then
                    return " " .. a .. " the " .. o .. " " .. n
                end
                return " " .. a .. " " .. o .. " " .. n
            end)
        end
    end
    -- "Girlfriend is ..." = my girlfriend
    s = strgsub(s, "^(%u%a+) (%a+)", function(a, b)
        if KINW[strlower(a)] and not (a == "Sister" and msg and strfind(strlower(msg), "sestri")) and (AUXV[b] or strfind(b, "[^s]s$") or CT.englishBase and CT.englishBase[b]) then return "My " .. strlower(a) .. " " .. b end
        return a .. " " .. b
    end)
    -- "We were there four hours" = for four hours
    if strfind(s, " was ", 1, true) or strfind(s, " were ", 1, true) or strfind(s, " been ", 1, true) then
        s = strgsub(s, " (%a+) (%w+) (hours?)", function(a, n, u)
            if (strfind(n, "^%d+$") or NUMW[n]) and not strfind(" for in after about every than by almost of only another the these those last at around ", " " .. a .. " ", 1, true) then return " " .. a .. " for " .. n .. " " .. u end
            return " " .. a .. " " .. n .. " " .. u
        end)
    end
    if msg and CT.longEnglish then s = CT.longEnglish(s, msg) end
    -- 0.8.50: grammar of the finished line (Polish.lua); a fault in it keeps the line
    if msg and CT.polish and not CT.plainRetry then
        local ok, r = pcall(CT.polish, s, msg)
        if ok then s = r else CT.polishErrors = (CT.polishErrors or 0) + 1; CT.polishError = r end
    end
    return s
end

---------------------------------------------------------------------------
-- single words: "typed form=english|kind" (kind: 1-6 person, past, inf, imp)
---------------------------------------------------------------------------
local PLACES = "blackrock stormwind ironforge orgrimmar gadgetzan stratholme scholomance zeppelin silithus naxxramas winterspring felwood darnassus ashenvale westfall booty"
local WORDS = "pokuta=penalty;pokutu=penalty;"
    .. "zamrzl=froze|past;zamrzol=froze|past;kovaca=a blacksmith;kovare=a blacksmith;"
    .. "vypada=looks|3;"
    .. "odpisal=replied|past;odpisala=replied|past;neodpisal=didn't reply|past;neodpisala=didn't reply|past;odpisem=i'll reply|1;odpisu=i'll reply|1;odpis=reply|imp;odpiste=reply|imp;odpisat=reply|inf;odepsat=reply|inf;odepsal=replied|past;neodepsal=didn't reply|past;"
    .. "hrava=plays|3;hravam=i play|1;hravas=you play|2;hravame=we play|4;nete=the internet;rychlejs=faster;rychleji=faster;pomaleji=slower;pomalsie=slower;vylezet=lie|inf;"
    .. "vyrizeny=exhausted;vyrizenej=exhausted;vyrizena=exhausted;sezral=ate|past;sezrala=ate|past;"
    .. "prezit=survive|inf;vyvencit=walk|inf;odhazovat=shovel|inf;ozivim=i'll revive|1;ozivit=revive|inf;"
    .. "nestoj=don't stand|imp;nestojte=don't stand|imp;nesnasim=i can't stand|1;neznasam=i can't stand|1;"
    .. "kempi=is camping|3;kempia=are camping|6;masterom=master;masterem=master;leadera=leader;leaderovi=leader;"
    .. "bandaz=bandage;bandaze=bandages;bandazi=bandages;bandazou=bandage;jazdenie=riding;jezdeni=riding;pasivku=passive;"
    .. "rocnik=year;mrtvo=dead;nedokazem=i can't|1;dokazem=i can|1;dokazu=i can|1;nedokazu=i can't|1;soferujem=i'm driving|1;"
    .. "nejdriv=first;nejdrive=first;knedlik=dumpling;knedlikem=dumplings;knedliky=dumplings;knedliku=dumplings;dyl=longer;dyle=longer;"
    .. "postu=mail;nahlasim=i'll report|1;hordak=horde player;kocka=cat;kocky=cats;kocku=cat;wipe=wipe;"
    .. "leci=heals|3;lieci=heals|3;nelieci=doesn't heal|3;neleci=doesn't heal|3"
do
    local pair = CT.pairs and CT.pairs["sk-en"]
    if pair then
        for w in gfind(PLACES, "%a+") do
            local en = strupper(strsub(w, 1, 1)) .. strsub(w, 2)
            if w == "zeppelin" then en = w end
            local ends = strfind(w, "e$") and { "", "u", "om", "em", "i" } or { "u", "e", "om", "em", "ovi", "a" }
            local st = strfind(w, "e$") and strsub(w, 1, -2) or w
            for i = 1, tgetn(ends) do
                local k = st .. ends[i]
                if k ~= w and pair.phrases[k] == nil and ends[i] ~= "" then pair.phrases[k] = en end
            end
        end
        for w, v in gfind(WORDS, "([^=;]+)=([^;]+)") do
            local _, _, en, k = strfind(v, "^(.-)|(.+)$")
            en = en or v
            local kind = k and k ~= "inf" and tonumber(k) or k   -- (Lua 5.0 reads "inf" as a number)
            local function put(P, K, I)
                P[w] = en
                if K then K[w] = kind end
                if I and kind == "inf" then I[w] = true end
            end
            put(pair.phrases, pair.verbKind, pair.infinitive)
            if pair.czechOverlay and rawget(pair.czechOverlay, w) then put(pair.czechOverlay, pair.czechKinds, pair.czechInf) end
            if pair.expand and w ~= "kocka" then pair.expand[w] = nil end
            if pair.czechExpand then pair.czechExpand[w] = nil end
        end
    end
end