-- Runs against the real addon in the existing synthetic bag/UI fixture.
-- No game actions: the secure engine is inspected, never invoked.
return function(BS,t)
    local check=t.check
    local known,targeting=true,false
    IsPlayerSpell=function(id)return known and id==13262 end
    SpellIsTargeting=function()return targeting end
    local quote={de=1000,deSource="Test materials"}
    BS.GetQuote=function()return BS.Copy(quote)end
    BS.pendingDisposal=nil;BS.lootOpen=false;BS.guidanceManual=false
    BS.char.ignored={};BS.char.banked={};BS.char.releasedKeeps={};BS.char.releasedQuestKeeps={}
    BS.db.evaluator="practical";BS.db.minGain=100;BS.db.relativeGain=.25
    BS.db.deRealization=.85;BS.db.ahCut=.05;BS.db.copperPerHour=0
    t.itemData[7]={name="Spare green weapon",price=10,class=2,quality=2,usable=true}
    t.facts[7]={known=true,itemId=7,keep={tags={"vendor"},line="Vendor"}}
    local function reset()
        BS.pendingDisposal=nil;t.setCombat(false);t.setCursor(nil);targeting=false;known=true
        t.items[1]={itemID=7,hyperlink="item:7",stackCount=1,isBound=false,guid="de-exact"}
        t.items[2],t.items[3]=nil,nil
        BS.Scan();return BS.bySlot["0:1"]
    end
    local function row()return BS.bySlot["0:1"]end
    local function event(name,...)BS.events.scripts.OnEvent(BS.events,name,...)end
    local r=reset()
    local expected = 1000 * BS.db.deRealization * (1 - BS.db.ahCut)
        - (600 + 8 * (UnitLevel("player") - 1)^2) * BS.db.deSeconds / 3600
    check(r.letter=="D" and r.verdict=="DE" and math.abs(r.loss-expected)<.001,
        "default evaluator prices disenchant time at this character's level")
    check(BS.BadgeLetter(t.facts[7],t.items[1],0,1)=="D","exact-slot badge shares the D decision")
    local incoming=BS.LootAppraisal({id=7,link="item:7",name="Spare green weapon",quantity=1})
    check(incoming.letter=="D" and incoming.loss==r.loss,"incoming loot and carried gear use the same DE eligibility and valuation")
    check(not BS.CanDisenchant({loaded=true,count=1,classID=4,quality=1,equipLoc="INVTYPE_CHEST"}),"white gear is not eligible")
    check(not BS.CanDisenchant({loaded=true,count=1,classID=4,quality=2,equipLoc="INVTYPE_BAG"}),"bags are not eligible")
    check(not BS.CanDisenchant({loaded=true,count=1,classID=4,quality=2}),"unresolved equip location is not eligible")
    known=false;BS.Scan()
    check(row().letter=="V" and not BS.GetItemActions(row()).disenchant.visible,"non-enchanters get neither D advice nor an action")
    known=true;quote.de=nil;BS.Scan();check(row().letter=="V","missing material quote never invents a recommendation")
    quote.de=100;BS.Scan();check(row().letter=="V","small material gain stays below configurable hurdle")
    quote.de=1000;BS.db.minGain=1000;BS.Scan();check(row().letter=="V","configured copper threshold controls D")
    BS.db.minGain=100;BS.db.relativeGain=100;BS.Scan();check(row().letter=="V","configured relative threshold controls D")
    BS.db.relativeGain=.25
    t.facts[7].noDisenchant=true;BS.Scan()
    check(row().letter=="V" and not BS.GetItemActions(row()).disenchant.enabled,"provider exclusion blocks advice and action")
    t.facts[7].noDisenchant=nil
    ItemTreeAPI.NoDisenchant=function()return true end;BS.Scan()
    check(row().letter=="V","public no-disenchant API is respected")
    ItemTreeAPI.NoDisenchant=nil
    BS.char.ignored[7]="Spare green weapon";BS.Scan()
    check(row().letter=="K" and BS.GetItemActions(row()).disenchant.enabled,"manual Keep suppresses D advice but not explicit action")
    BS.char.ignored[7]=nil;BS.char.banked[7]="Spare green weapon";BS.Scan()
    check(row().letter=="B","manual Bank suppresses D advice")
    BS.char.banked[7]=nil;t.facts[7].keep={tags={"keep"},marked=true,gear={upgrade=true}}
    BS.Scan();check(row().letter=="K","current-use upgrade Keep is preserved")
    t.facts[7].keep={tags={"auction"},line="Auction"};t.facts[7].price={copper=2000,source="Test AH"}
    BS.Scan();check(row().letter=="A","better auction return beats disenchant")
    quote.de=10000;BS.Scan();check(row().letter=="D","D must beat the modeled auction alternative as well as vendor")
    quote.de=1000;t.facts[7].keep={tags={"vendor"},line="Vendor"};t.facts[7].price=nil
    BS.db.evaluator="itemtree";BS.Scan();check(row().letter=="V","raw ItemTree evaluator remains unchanged")
    BS.db.evaluator="practical";r=reset()
    local bridge={IsKeep=function()return false end}
    BS.originalItemTreeIsKeep=nil
    DaylightUI={GetModule=function()return {ns={ItemTree=bridge}}end};BS.ConnectEvaluator()
    check(bridge.IsKeep({itemId=7})==true,"Daylight automatic seller reserves D items")
    DaylightUI=nil

    local before=t.counts()
    BS.GetItemActions(r).disenchant.run()
    local f=BS.disenchant;local b=f.action
    check(f:IsShown() and f.target.guid=="de-exact" and b:GetAttribute("type1")==nil,
        "menu prepares a named window without arming a cast")
    check(t.counts()==before and not BS.pendingDisposal,"opening action never deletes, sells or starts disposal")
    check(b.template:find("SecureActionButtonTemplate",1,true) and b:GetAttribute("unit")=="none" and
        b:GetAttribute("useOnKeyDown")==false and b.clicks[1]=="LeftButtonUp","native secure click fires only on deliberate release")
    b.scripts.PreClick(b,"LeftButton")
    check(b:GetAttribute("type1")=="spell" and b:GetAttribute("spell1")==13262 and
        b:GetAttribute("target-bag")==0 and b:GetAttribute("target-slot")==1,"secure spell targets reviewed bag and slot")
    b.scripts.PostClick(b)
    check(not f:IsShown() and b:GetAttribute("type1")==nil and b:GetAttribute("target-slot")==nil,
        "post-click disarms the button and cannot repeat the action")
    local entry=BS.pendingDisposal
    t.items[1]=nil;event("BAG_UPDATE_DELAYED")
    check(entry.status=="Requested","bag loss alone cannot claim a successful disenchant")
    event("UNIT_SPELLCAST_START","player","de-cast",13262)
    event("UNIT_SPELLCAST_SUCCEEDED","player","unrelated",13262)
    check(entry.status=="Requested","unrelated cast GUID cannot confirm the action")
    event("UNIT_SPELLCAST_SUCCEEDED","player","de-cast",13262)
    check(entry.status=="Disenchanted" and not BS.pendingDisposal and not entry.lootAfterDrop,
        "cast success plus exact item loss confirms one disenchant without auto-loot")

    local function prepare()
        local fresh=reset();assert(BS.ShowDisenchant(fresh));return fresh
    end
    local mutations={
        {"same-slot GUID replacement",function()t.items[1].guid="replacement"end},
        {"stack count changed",function()t.items[1].stackCount=2 end},
        {"item link changed",function()t.items[1].hyperlink="item:7:changed"end},
        {"item removed",function()t.items[1]=nil end},
        {"locked item",function()t.items[1].isLocked=true end},
        {"occupied cursor",function()t.setCursor({id=1,link="item:1"})end},
        {"another spell targeting",function()targeting=true end},
        {"new Keep after opening",function()BS.char.ignored[7]="New keep"end},
        {"spell no longer known",function()known=false end},
        {"another pending item action",function()BS.pendingDisposal={action="Other"}end},
    }
    for _,case in ipairs(mutations)do
        BS.char.ignored[7]=nil;prepare();case[2]()
        b.scripts.PreClick(b,"LeftButton")
        check(b:GetAttribute("type1")==nil and b:GetAttribute("target-slot")==nil,case[1].." cannot arm disenchant")
        b.scripts.PostClick(b)
    end
    BS.char.ignored[7]="Manual Keep";prepare()
    check(f.warning.text:find("Override Keep",1,true) and f.override.allowKeep,"named kept-item action explains its explicit override")
    b.scripts.PreClick(b,"LeftButton")
    check(b:GetAttribute("spell1")==13262 and BS.char.ignored[7],"explicit Keep override targets only this item without removing Keep flag")
    b.scripts.PostClick(b);BS.pendingDisposal=nil;BS.char.ignored[7]=nil
    prepare();b.scripts.PreClick(b,"LeftButton");b.scripts.PostClick(b)
    entry=BS.pendingDisposal;event("UNIT_SPELLCAST_START","player","failed",13262)
    event("UNIT_SPELLCAST_INTERRUPTED","player","failed",13262)
    check(entry.status=="Not confirmed" and not BS.pendingDisposal,"interrupted casts never claim destruction")
    prepare();b.scripts.PreClick(b,"LeftButton");b.scripts.PostClick(b)
    entry=BS.pendingDisposal;event("UNIT_SPELLCAST_START","player","success-first",13262)
    event("UNIT_SPELLCAST_SUCCEEDED","player","success-first",13262)
    check(entry.status=="Requested","cast success alone is insufficient before bag loss")
    t.items[1]=nil;event("BAG_UPDATE_DELAYED")
    check(entry.status=="Disenchanted","success-before-bag-update event order also confirms")
    prepare();local combatSnippet=assert(loadstring(f:GetAttribute("_onstate-combat")))
    local env=setmetatable({self=f,newstate="combat"},{__index=_G});setfenv(combatSnippet,env)
    t.setCombat(true);combatSnippet()
    check(not f:IsShown() and b:GetAttribute("type1")==nil and not f.target,"secure combat transition disarms and closes stale window")
    env.newstate="peace";combatSnippet();t.setCombat(false)
    check(not f:IsShown(),"leaving combat cannot resurrect an old action window")
    check(f.stateDriver=="[combat] combat; peace","combat handler has an explicit secure driver")
    check(t.counts()==before,"all action fixtures leave native cast/delete/sell functions unused")
end
