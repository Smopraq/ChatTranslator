-- ChatTranslator: single word forms the other lists do not reach (0.8.41).
-- Slovak / Czech -> English only. Two kinds of entries, both keyed without
-- accents ("form=english|code;"):
--   * hand-written: common words from the 8,000 most frequent words of
--     each language (FrequencyWords, OpenSubtitles) that came out
--     untranslated. Code "=x" plain word, "=1".."=6" a verb with its
--     person, "=imp" a command, "=past", "=inf".
--   * generated (tools/epic/mkforms.py + mkdata.py): a form that English
--     Wiktionary's inflection tables list (kaikki.org extract, CC BY-SA),
--     with the English this addon already has for its dictionary form.
--     Only forms among the 20,000 most common words, each row read by
--     hand. Codes: s / p noun, a adjective, 1..6 person (f = perfective:
--     "will ..."), i command, I "let's", m past, t infinitive.
-- CT.Analyze asks CT.formLookup only for a word nothing else knows, so no
-- older entry changes. A new file: the game has to be restarted once.

local CT = ChatTranslator
local strfind, strsub, strlen = string.find, string.sub, string.len

local F = { sk = {}, cs = {} }
local function load(lang, blob)
    local t = F[lang]
    for k, v in CT.gfind(blob, "([^=;]+)=([^;]+)") do t[k] = v end
end

load("sk",
    "admiral=admiral|=x;agentka=agent|=x;agentov=agents|=x;akehokolvek=any|=x;akekolvek=any|=x;" ..
    "akokolvek=however|=x;akosi=somehow|=x;akoze=like|=x;akukolvek=any|=x;apartman=apartment|=x;bodov=points|=x;" ..
    "bohatstvo=wealth|=x;bokom=aside|=x;bozemoj=oh my god|=x;centov=cents|=x;chvilocku=a moment|=x;" ..
    "clanok=article|=x;clenovia=members|=x;ctihodnost=your honor|=x;data=data|=x;desiatnik=corporal|=x;" ..
    "dlhujem=i owe|=1;dlzim=i owe|=1;dlzis=you owe|=2;dnesok=today|=x;dobrodruzstvo=adventure|=x;docerta=damn|=x;" ..
    "dochadza=runs out|=3;dochodku=retirement|=x;dokial=until|=x;dokym=until|=x;dopekla=damn|=x;doriti=damn|=x;" ..
    "druhykrat=the second time|=x;dvojicky=twins|=x;excelencia=excellency|=x;falosne=fake|=x;falosny=fake|=x;" ..
    "fanusik=fan|=x;fascinujuce=fascinating|=x;fuka=blow|3;general=general|=x;genius=genius|=x;horuco=hot|=x;" ..
    "host=guest|=x;hybe=moves|=3;hybte=move|=imp;ihrisko=playground|=x;jedz=eat|i;jedzte=eat|i;jezisi=jesus|=x;" ..
    "kadial=which way|=x;kamkolvek=anywhere|=x;kohokolvek=anyone|=x;kolaciky=cookies|=x;komander=commander|=x;" ..
    "kompliment=compliment|=x;kriste=christ|=x;kristus=christ|=x;kusky=pieces|=x;kusok=a bit|=x;" ..
    "lahni=lie down|=imp;lahnut=lie down|=inf;lubi=love|3;majetku=property|=x;majetok=property|=x;" ..
    "manzelstvo=marriage|=x;milacik=darling|=x;monstrum=monster|=x;mozte=you can|=5;nabozenstvo=religion|=x;" ..
    "najat=hire|=inf;najdalej=farthest|=x;najom=rent|=x;nakladiak=truck|=x;nakopem=i'll kick|=1;naplno=fully|=x;" ..
    "napoly=half|=x;nateraz=for now|=x;natolko=so much|=x;naviac=besides|=x;navzajom=each other|=x;" ..
    "nazdravie=cheers|=x;nazive=alive|=x;nazivo=live|=x;nebezpecenstve=danger|=x;nebezpecenstvo=danger|=x;" ..
    "nedelu=sunday|=x;nehovoriac=not to mention|=x;nehyb=don't move|=imp;nehybte=don't move|=imp;nejako=somehow|=x;" ..
    "nemienim=i don't intend|=1;nemozme=we can't|=4;nemozno=impossible|=x;nemozte=you can't|=5;" ..
    "neopovaz=don't you dare|=imp;neplac=don't cry|=imp;nesiel=didn't go|=past;nesmierne=immensely|=x;" ..
    "nevrav=don't say|=imp;niekolkych=several|=x;niekolkymi=several|=x;nijako=in no way|=x;nohavicky=panties|=x;" ..
    "nudze=emergency|=x;nuti=forces|=3;obidvaja=both|=x;obidve=both|=x;obtazovat=bother|=inf;ocean=ocean|=x;" ..
    "ochranovat=protect|=inf;odchadza=leaves|=3;oddiel=unit|=x;odomna=from me|=x;odpocinut=rest|=inf;" ..
    "odpovedzte=answer|=imp;odsudeny=convicted|=x;odteraz=from now on|=x;odtialto=from here|=x;" ..
    "odtlacky=fingerprints|=x;odtlacok=fingerprint|=x;odvedte=take away|=imp;odveziem=i'll drive|=1;" ..
    "ohladne=regarding|=x;onedlho=soon|=x;ostava=remains|=3;palte=fire|=imp;past=fist|=x;patranie=search|=x;" ..
    "personal=staff|=x;pistol=gun|=x;podiel=share|=x;podpiste=sign|i;podviedol=cheated|=past;pokope=together|=x;" ..
    "poriadny=proper|=x;porucicka=lieutenant|=x;posadnuta=obsessed|=x;posadnuty=obsessed|=x;posadte=sit down|=imp;" ..
    "posobive=impressive|=x;postaraj=take care|=imp;postarajte=take care|=imp;postreleny=shot|=x;posunut=move|=inf;" ..
    "potvrdenie=confirmation|=x;pozemok=land|=x;pozhovarat=talk|=inf;preber=wake up|=imp;prebieha=takes place|=3;" ..
    "predovsetkym=above all|=x;prejav=speech|=x;prepinam=over|=x;prieskum=survey|=x;priezvisko=surname|=x;" ..
    "prinajmensom=at least|=x;pripitok=toast|=x;prokurator=prosecutor|=x;prostriedky=resources|=x;radio=radio|=x;" ..
    "ranko=morning|=x;reporter=reporter|=x;ritual=ritual|=x;rodicmi=parents|=x;rozsudok=verdict|=x;" ..
    "senator=senator|=x;serzant=sergeant|=x;sialenec=madman|=x;sialenstvo=madness|=x;skusenost=experience|=x;" ..
    "sledovanie=tracking|=x;sobotu=saturday|=x;spanie=sleeping|=x;spanok=sleep|=x;spolahnut=rely|=inf;" ..
    "spolocneho=common|=x;spolocnu=common|=x;spolocny=common|=x;spomen=remember|=imp;sport=sport|=x;" ..
    "sposobuje=causes|=3;srdiecko=sweetheart|=x;staraj=take care|=imp;start=start|=x;student=student|=x;" ..
    "stupna=degree|=x;subor=file|=x;suradnice=coordinates|=x;susienky=cookies|=x;sustrast=condolences|=x;" ..
    "suvisi=is related|=3;svedectvo=testimony|=x;svedkom=witness|=x;svedkovia=witnesses|=x;svedok=witness|=x;" ..
    "sviatok=holiday|=x;svinstvo=crap|=x;synak=son|=x;tabletky=pills|=x;tadeto=this way|=x;tadial=that way|=x;" ..
    "takejto=such|=x;takymto=such|=x;tecie=flow|3;time=team|=x;tisicky=thousands|=x;tolkych=so many|=x;")
load("sk",
    "tuna=here|=x;tyzdenne=weekly|=x;uisti=make sure|=imp;uistite=make sure|=imp;uistujem=i assure|=1;" ..
    "ukludni=calm down|=imp;ukludnite=calm down|=imp;uniknut=escape|=inf;ustupte=step back|=imp;utocisko=refuge|=x;" ..
    "uvedomujem=i realize|=1;uvedomujes=you realize|=2;uvedomujete=you realize|=5;uzavrety=closed|=x;" ..
    "vdakabohu=thank god|=x;vecierku=party|=x;vecierok=party|=x;vedz=know|i;vedzte=know|i;velenie=command|=x;" ..
    "velicenstvo=majesty|=x;vianocny=christmas|=x;vidno=visible|=x;vopred=in advance|=x;vracia=returns|=3;" ..
    "vraciam=i return|=1;vraciame=we return|=4;vracias=you return|=2;vraciate=you return|=5;vsakze=right|=x;" ..
    "vsetkemu=everything|=x;vsetkymi=all|=x;vtacik=birdie|s;vyhrazal=threatened|=past;vysluch=interrogation|=x;" ..
    "vysost=highness|=x;vystupenie=performance|=x;vytvara=creates|=3;vyuziva=uses|=3;zabijanie=killing|=x;" ..
    "zadok=butt|=x;zahrna=includes|=3;zaplatene=paid|=x;zart=joke|=x;zazitok=experience|=x;zaziva=alive|=x;" ..
    "zbytok=the rest|=x;zdvihni=lift|=imp;zdvihnite=lift|=imp;zhlboka=deeply|=x;zhora=from above|=x;" ..
    "zjavne=apparently|=x;zjedz=eat|=imp;zlatko=honey|=x;zlez=get down|=imp;zlyhanie=failure|=x;" ..
    "zmizni=get lost|=imp;zmiznite=get lost|=imp;znies=you sound|=2;znizit=reduce|=inf;zomiera=is dying|=3;" ..
    "zozadu=from behind|=x;zufalo=desperately|=x;")
load("cs",
    "alkoholem=alcohol|s;bejt=be|=inf;blbecek=twerp|s;blbecku=twerp|s;bozinku=oh my|=x;brisko=tummy|=x;" ..
    "centu=cents|=x;cervna=june|=x;cervnu=june|=x;chlapecek=little boy|s;chudacku=poor thing|s;" ..
    "chvilicku=a moment|=x;cituji=quote|1;ctihodnosti=your honor|=x;dohodnuto=agreed|=x;doporucuji=recommend|1;" ..
    "dotkni=touch|i;dotknul=touch|m;drive=earlier|=x;fetak=drug addict|s;general=general|=x;genius=genius|=x;" ..
    "holkama=girls|=x;honi=chases|=3;hybe=move|3;jakej=what kind of|=x;jakoze=like|=x;jaktoze=how come|=x;" ..
    "jezisi=jesus|=x;jindy=another time|=x;kazdyho=every|=x;kousicek=a little bit|=x;kriste=christ|=x;" ..
    "kristepane=jesus christ|=x;ksakru=damn|=x;kterej=which|=x;kteryho=which|=x;ledaze=unless|=x;lidma=people|=x;" ..
    "majetku=property|=x;mlcte=be quiet|=imp;monstrum=monster|=x;myho=my|=x;myslete=think|i;najist=eat|=inf;" ..
    "nalevo=on the left|=x;nalezen=found|=x;nalozte=load|i;naplno=fully|=x;naporad=forever|=x;napsano=written|=x;" ..
    "narizuji=i order|=1;naruci=arms|=x;nataceni=filming|=x;navrhuji=suggest|1;naznacuji=indicate|6;" ..
    "nejspis=most likely|=x;nemci=germans|=x;nemohl=couldn't|=past;nemohou=they can't|=6;nemuzete=you can't|=5;" ..
    "nemuzou=they can't|=6;nenut=don't force|=imp;nepujde=won't go|=3;nepujdeme=we won't go|=4;" ..
    "nepujdes=you won't go|=2;nepujdu=i won't go|=1;netrap=don't worry|=imp;neumi=can't|=3;" ..
    "nezlob=don't be mad|=imp;notak=come on|=x;obdivuji=admire|1;oblect=put on|t;obsahuji=contain|6;" ..
    "obtezuji=annoy|1;obvinen=accused|=x;ocenuji=appreciate|1;odmita=refuses|=3;odstupte=step back|=imp;" ..
    "odted=from now on|=x;odvedl=took away|=past;odvedli=took away|=past;odvedte=take away|=imp;ohnem=fire|s;" ..
    "opakuji=repeat|1;opatruj=take care|=imp;otevreno=open|=x;otevrte=open|i;otisk=fingerprint|=x;palte=fire|=imp;" ..
    "papirovani=paperwork|=x;partak=buddy|=x;patrani=search|=x;pejsek=doggy|s;personal=staff|=x;planuji=plan|6;" ..
    "pochybuji=doubt|1;podporuji=support|6;pohybuji=move|6;pojede=will go|=3;pojedes=you'll go|=2;" ..
    "pojedu=i'll go|=1;pokazdy=every time|=x;posadit=sit down|=inf;posadte=sit down|=imp;poslechni=listen|i;" ..
    "poslyste=listen|=imp;pospes=hurry up|=imp;pospeste=hurry up|=imp;povazuji=consider|1;povede=will work out|=3;" ..
    "povedlo=worked out|=past;pozadej=ask|=imp;pozadu=behind|=x;pozaduji=demand|1;pozdravte=greet|i;" ..
    "prepadeni=ambush|=x;prepinam=over|=x;presunte=move|i;presvedcen=convinced|=x;prevzal=took over|=past;" ..
    "prezidentko=president|s;pripomnel=remind|m;pripomnela=remind|m;pripomnelo=remind|m;pripraven=ready|=x;" ..
    "pripravuji=prepare|6;probereme=discuss|4f;probiha=takes place|=3;probud=wake up|i;probudte=wake up|i;" ..
    "prohlasuji=declare|1;projde=go through|3f;projdeme=go through|4f;projdete=go through|i;projdi=go through|i;" ..
    "projdou=go through|6f;projdu=go through|1f;pronasleduji=chase|6;propusten=released|=x;prosel=go through|m;" ..
    "prosla=go through|m;prosli=go through|m;proslo=go through|m;ptacka=birdie|s;pujdou=they'll go|=6;" ..
    "radio=radio|=x;reaguji=react|6;receno=said|=x;respektuji=respect|1;rise=empire|=x;samuraj=samurai|s;" ..
    "serzant=sergeant|=x;serzante=sergeant|=x;shoduji=agree|6;shromazdete=gather|=imp;site=networks|=x;" ..
    "sklenicku=a glass|=x;sledovani=tracking|=x;slezte=climb down|i;sobotu=saturday|=x;spadnul=fall down|m;" ..
    "spolehnout=rely|=inf;strazniku=officer|=x;strycku=uncle|=x;svinstvo=crap|=x;svitky=scrolls|=x;synku=son|=x;" ..
    "tahni=pull|i;tahnul=pulled|=past;takovyho=such|=x;teticko=auntie|s;tlacte=push|i;trapas=embarrassment|=x;" ..
    "trapeni=trouble|=x;trpi=suffers|=3;tvyho=your|=x;ujistuji=i assure|=1;uklidnete=calm down|=imp;" ..
    "ustupte=step back|=imp;uvedomujes=you realize|=2;uvedomujete=you realize|=5;uzij=enjoy|=imp;uzijte=enjoy|=imp;" ..
    "vanocni=christmas|=x;varuji=warn|1;veleni=command|=x;velicenstvo=majesty|=x;vidam=see|1;voni=smells good|=3;" ..
    "vsimnul=notice|m;vterinku=a second|=x;vtipky=joke|p;vyklidte=clear out|i;vypadaly=looked|=past;" ..
    "vysosti=highness|=x;vystoupeni=performance|=x;vystupte=get off|i;vysvetlete=explain|i;vytahni=pull out|=imp;" ..
    "zabijeni=killing|=x;zajistete=ensure|i;zamerte=focus|i;zamknul=lock|m;zamyslete=think|=imp;zamysli=think|=imp;" ..
    "zanechte=leave|=imp;zapiste=write down|i;zaplaceno=paid|=x;zapotrebi=necessary|=x;zaslechl=heard|=past;")
load("cs",
    "zatahni=pull|i;zatcen=arrested|=x;zatcena=arrested|=x;zavira=closes|=3;zavrazden=murdered|=x;" ..
    "zavrazdena=murdered|=x;zavreno=closed|=x;zaziva=alive|=x;zboznuji=adore|1;zbyde=remain|3f;zdrhnul=run away|m;" ..
    "ziskani=obtaining|=x;zjistete=find out|i;zpomalte=slow down|i;zranen=injured|=x;zustava=stays|=3;")
-- Dictionary forms: wrong senses in the generated Wiktionary lists, read by
-- hand ("vracia sa" is "returns", the list said "vomit"), and a few common
-- regular verbs the lists do not have. A new verb never replaces an old one.
do
    local pair = CT.pairs["sk-en"]
    local L = pair and pair.lemmas
    local function set(lang, blob, onlyNew)
        local t = L and L[lang] and L[lang].v
        if not t then return end
        for k, v in CT.gfind(blob, "([^=;]+)=([^;]+)") do
            if not onlyNew or t[k] == nil then t[k] = v end
        end
    end
    set("sk", "vracat=return;odchadzat=leave;trapit=bother;")
    set("cs", "zustavat=stay;odmitat=refuse;probihat=take place;uzit=enjoy;zavirat=close;ustoupit=step back;" ..
        "zanechat=leave;uzavrit=close;pozadat=ask;mlcet=be quiet;shromazdit=gather;narizovat=order;" ..
        "uklidnit=calm down;vytahnout=pull out;zamyslet=think;odstoupit=step back;trapit=bother;")
    set("sk", "ostavat=remain;uvedomovat=realize;sposobovat=cause;zomierat=die;nutit=force;desit=scare;" ..
        "vytvarat=create;vyuzivat=use;dlzit=owe;dlhovat=owe;zahrnat=include;uistovat=assure;" ..
        "obtazovat=bother;vyhrazat=threaten;ochranovat=protect;", true)
    set("cs", "uvedomovat=realize;desit=scare;nutit=force;honit=chase;ujistovat=assure;", true)
end

-- Real words the lists have no English for yet (tools/epic/mkreal.py): among
-- the 50,000 most common words, the exact form is in Wiktionary's tables,
-- and the typo step turned it into an unrelated word ("severe" = in the
-- north, not "server"). The typo step now leaves these as typed.
CT.realForm = {}
local function real(blob)
    for w in CT.gfind(blob, "%a+") do CT.realForm[w] = true end
end
real(
    "akcich bahnem banjo bocich brady brandy brasnu bubnu bunce burak castami celnici cervenci cetky chapadla " ..
    "chatky chladku chodci chodidlo chrape chrapes chvat cinum darcem darkem darmi davek delta docetla dodavek " ..
    "dojmom donovi dovedla dovedli dovedlo drama drnem druhum drzak fajcenim faktury figuru francouzka francouzky " ..
    "golfe hadek hadicku hadovi heslem hitlerovi hladina hladine hladinou hladinu hladiny hlasmi hlusi holou houpe " ..
    "hrablo jamku jmeli kadidlo kladli kladol klicek klude kludom kludu kmenem komnat kopem kopes kopiju kopka " ..
    "kopte kosicky koutku krivdy krizovku krizovky krypty letmo leveho libili libite lidsti listka listkami litat " ..
    "liter loktem lonske lonsky lopatky masinka matkam medem mensine mensiny mesicky mesite mesitu metro mivala " ..
    "nahravani nahravek nalad naval navaly nazyvan nejlehci nemoty nesouci nevire nezvykle normane nozky oblekem " ..
    "obnovu obocim obratle ocistci odbyt odkazem odmitani odnasi ohrady opakem opicko opicky pacidlo palace panter " ..
    "panum pastami patku patky patriot piekla pilku pismem placku platem plaves plodiny plynem poceni pocitadlo " ..
    "pohlednout polcas popisem posadi posadila posadili posadim posadime posadis poslom potapec potkanmi poukaz " ..
    "povolen praktiky prdelko predan prednasek prejede pretekar previte pridava pripadum pripomneli pristehovalci " ..
    "privazte prodan prohledavani prohledni provazek ptacku ptacky pusek radiom rajom rastla rastli robem robot " ..
    "roury rozdeluji rubin rudych rusen rusti rusum rvani sakal salsu satane satanovi schvalen sekem serum severe " ..
    "silencu sipov skladce skrupiny slapek slave slibem sodou spine sponky srazce stanom starenka starte stastena " ..
    "stasteny state statky statum stavok stekani stinem stopky strasidlo strunu struny stuhu stuhy style svestky " ..
    "tancu tesla tilko trist trpite trvani ubrus udani udolim ujistete uklizec umluvu umyvadlo uprav uvedl valcit " ..
    "vanku vecerce vezis vidala vidali video vinne vinnou vlece vodkou volbam vyborem vydal vydam vydavala vydavam " ..
    "vydavani vydavat vydej vydejte vyhrn vyslys vystrelem vystupuji vytocte vyvolani vzpominkam zahajte zahrnuji " ..
    "zakazek zakouti zametl zapojen zaradte zasadam zavazi zaznamenaly zelenky zesilovac zivly zkrat zpusobum ")
local SUBJ = { "i ", "you ", "", "we ", "you ", "they " }
local FUT = { "i'll ", "you'll ", "will ", "we'll ", "you'll ", "they'll " }
local KINDS = { imp = "imp", past = "past", inf = "inf" }

-- "english|code" -> English, kind of verb form (nil for other words)
local function build(v, neg)
    local _, _, en, code = strfind(v, "^(.-)|(.+)$")
    if not en then return nil end
    if strsub(code, 1, 1) == "=" then
        if neg then return nil end
        local k = strsub(code, 2)
        return en, tonumber(k) or KINDS[k]
    end
    local c = strsub(code, 1, 1)
    local n = tonumber(c)
    if n then
        if strsub(code, 2, 2) == "f" then
            if neg then return SUBJ[n] .. "won't " .. en, n end
            return FUT[n] .. en, n
        end
        if neg then return SUBJ[n] .. (n == 3 and "doesn't " or "don't ") .. en, n end
        if n == 3 then return CT._en3(en), n end
        return SUBJ[n] .. en, n
    end
    if c == "i" then return (neg and "don't " or "") .. en, "imp" end
    if neg then return nil end
    if c == "I" then return "let's " .. en, "imp" end
    if c == "m" then return CT._enPast(en), "past" end
    if c == "t" then return en, "inf" end
    if c == "p" then return CT.enPlural(en) end
    return en
end

-- w: the typed word without accents, lower case. Czech lines read the
-- Czech list first, other lines the Slovak one.
function CT.formLookup(pair, w, cz)
    local a, b = F.sk, F.cs
    if cz then a, b = b, a end
    local v = a[w] or b[w]
    if v then return build(v) end
    if strlen(w) > 5 and strsub(w, 1, 2) == "ne" then
        local r = strsub(w, 3)
        v = a[r] or b[r]
        if v then return build(v, true) end
    end
    return nil
end
