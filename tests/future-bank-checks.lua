local source=assert(arg[1])
local BS,checks={},0
local function check(ok,label)checks=checks+1;assert(ok,label)end
local level,rank=20,50 -- synthetic fixtures, not live character recommendations
function UnitLevel()return level end
function UnitGUID()return "fixture"end
function UnitRace()return "Human","Human",1 end
function UnitClass()return "Mage","MAGE",8 end
function GetProfessions()return nil,nil,nil,nil,1 end
function GetProfessionInfo()return "Cooking",nil,rank,75,nil,nil,185 end
function InCombatLockdown()return false end
function GetSpellInfo(id)return "Recipe "..id end
bit={band=function(mask,flag)return math.floor(mask/flag)%2==1 and flag or 0 end}
local facts,related,quests,items,done,learned={},{},{},{},{},{}
ItemTreeAPI={version=1,IsReady=function()return true end,GetItemFacts=function(id)return facts[id]end}
LibQuestieDB={RequireContract=function()return true end,
    Quest={Get=function(id,key)return quests[id] and quests[id][key]end},
    Item={Get=function(id,key)if key=="relatedQuests"then return related[id]end end}}
C_QuestLog={GetNumQuestLogEntries=function()return 0 end,IsQuestFlaggedCompleted=function(id)return done[id] or false end}
C_Container={GetContainerNumSlots=function(bag)return bag==0 and #items or 0 end,
    GetContainerItemInfo=function(_,slot)local it=items[slot];return it and {itemID=it.id,stackCount=it.count}end}
C_SpellBook={IsSpellKnown=function(id)return learned[id] or false end}
local recipeData={[100]={185,{1,25,50,75},{500,1},{501,1}}}
local side
DaylightRecipes={API={major=1,Recipes=function()return recipeData end,Known=function()return {}end,
    Profession=function()return nil end,Faction=function()return "A"end,VariantFaction=function()return side end,
    LearnAt=function()return 35 end}}
DaylightRecipesDB={chars={fixture={known={[185]={[999]=true}}}}}
local activeFaire,calendarReady=false,true
C_DateAndTime={GetCurrentCalendarTime=function()return {year=2026,month=11,monthDay=27}end}
C_Calendar={GetMonthInfo=function(offset)return {year=2026,month=12+offset,numDays=offset==-1 and 30 or 31}end,
    GetNumDayEvents=function(offset,day)
        if not calendarReady then return 0 end
        if activeFaire and offset==-1 and day==27 or offset==0 and day==7 then return 1 end
        return 0
    end,
    GetDayEvent=function(offset,day)
        return {calendarType="HOLIDAY",eventID=offset==-1 and 263 or 264}
    end}
for _,file in ipairs({"Engine.lua","QuestNeeds.lua","Providers.lua","Supplies.lua","Bank.lua"})do
    assert(loadfile(source.."/"..file))("BagSteward",BS)
end
BS.db=BS.Copy(BS.defaults)
local rxp
BS.GetRXP=function()return rxp end
local function item(id,slot)
    return {id=id,name="Item "..id,link="item:"..id,count=3,bag=0,slot=slot or 1,guid="g"..id,
        loaded=true,bound=false,vendor=5,classID=7,requiredLevel=1}
end
local ctx
local function judge(it,extra)
    items={it};ctx={level=level,ignored={},banked={},releasedKeeps={}}
    for key,value in pairs(extra or {})do ctx[key]=value end
    BS.BuildSupplyContext(items,ctx)
    return BS.EvaluateUsingProvider(it,ctx,BS.db,it.supplyFacts)
end
facts[500]={known=true,keep={marked=true,tags={"keep"},stock={every=true}},uses={reagentSkills={185}}}
local ingredient=item(500)
check(judge(ingredient).letter=="B","unlearned useful Cooking recipe changes an automatic Keep into Bank")
check(judge(ingredient).reason:find("Unlearned Cooking recipe",1,true),"Bank explains the missing recipe")
learned[100]=true
check(judge(ingredient).letter=="K","a learned useful recipe keeps a working ingredient stack in bags")
learned[100]=nil
DaylightRecipesDB.chars.fixture.known[185]=nil
check(judge(ingredient).letter=="K","missing recipe-book data is unknown, not unlearned")
C_TradeSkillUI={GetRecipeInfo=function()return {learned=false}end}
check(judge(ingredient).letter=="B","native learned=false can establish an unlearned recipe without a saved book")
C_TradeSkillUI=nil
DaylightRecipesDB.chars.fixture.known[185]={[999]=true}
rank=80
check(judge(ingredient).letter~="B","a recipe already grey does not justify future leveling storage")
rank=50;side="H"
check(judge(ingredient).letter~="B","another faction's recipe is not this character's future use")
side=nil
check(judge(ingredient,{ignored={[500]="Carry this"}}).letter=="K","explicit Keep in bags wins over unlearned recipes")
check(judge(ingredient,{releasedKeeps={[500]=true}}).letter=="V","Stop keeping wins over future recipe storage")
facts[500].keep.always=true
check(judge(ingredient).letter=="K","upstream explicit Always Keep is preserved")
facts[500].keep.always=nil
-- Future quest eligibility is taken from actual minimum levels and masks.
facts[600]={known=true,keep={marked=true,tags={"keep"}}}
quests[700]={name="Later turn-in",requiredLevel=30,questLevel=30,requiredClasses=128,requiredRaces=1}
related[600]={700}
local questItem=item(600)
BS.RebuildQuestNeeds()
check(judge(questItem).letter=="B","applicable future-level quest materials become B")
check(judge(questItem).reason:find("Later turn-in",1,true),"Bank names its concrete future quest")
quests[700].requiredRaces=2
check(judge(questItem).letter~="B","a race-ineligible quest does not create Bank")
quests[700].requiredRaces=1;quests[700].requiredClasses=1
check(judge(questItem).letter~="B","a class-ineligible quest does not create Bank")
quests[700].requiredClasses=128;done[700]=true
check(judge(questItem).letter~="B","completed quests do not become future Bank reasons")
done[700]=nil
related[500]={700};learned[100]=true
check(judge(ingredient).letter=="K","a learned current recipe outranks the same ingredient's future quest")
learned[100]=nil
local recipesAPI=DaylightRecipes.API;DaylightRecipes.API=nil
check(judge(ingredient).letter=="K","unknown current crafting uses are preserved even beside a future quest")
DaylightRecipes.API=recipesAPI;related[500]=nil
questItem.questUse={blocked=true,text="active reserve"}
check(judge(questItem).letter=="K","current quest reserves outrank future use")
questItem.questUse=nil
facts[600].keep={tags={"vendor"}}
check(judge(questItem).letter=="V","future rules do not turn an otherwise unkept item into speculative bank clutter")
facts[600].keep={marked=true,tags={"keep"}}
rxp={currentGuide={name="Fixture guide",steps={{active=true,elements={{tag="collect",questId=700,id=600,qty=3}}}}}}
BS.RebuildQuestNeeds()
check(BS.questNeeds.future.byID[600] and BS.GetQuestUse(questItem)==nil,"future-level guide collects are separated from current bag reservations")
check(judge(questItem).letter=="B","guide precollection for a future level is B")
quests[700].requiredLevel=15
rxp.currentGuide.steps={{elements={}},{elements={{tag="collect",questId=700,id=600,qty=3}}}}
BS.RebuildQuestNeeds()
local laterGuide=judge(questItem)
check(laterGuide.letter=="B" and laterGuide.reason:find("guide quest level 30",1,true),"future guide level is not mislabeled as an unmet minimum level")
quests[700].requiredLevel=30
rxp.currentGuide.steps={{active=true,elements={{tag="collect",questId=700,id=600,qty=3}}}}
level=30;BS.RebuildQuestNeeds();questItem.questUse=BS.GetQuestUse(questItem)
check(judge(questItem).letter=="K","reaching the quest level returns a current guide reserve to K")
level=20;rxp=nil;questItem.questUse=nil;BS.RebuildQuestNeeds()
-- Calendar shown in December while today is November: offset must be corrected.
facts[800]={known=true,keep={marked=true,tags={"keep"},darkmoon={quest=900,count=5,level=10,handIn=false}}}
local faireItem=item(800)
BS.ResetFutureBankData()
check(judge(faireItem).letter=="B","Faire not up with a verified upcoming calendar event makes its turn-in B")
check(judge(faireItem).reason:find("Darkmoon Faire is not up",1,true),"closed-Faire storage has an explicit reason")
activeFaire=true;BS.ResetFutureBankData()
check(judge(faireItem).letter=="K","opening Faire returns its otherwise useful turn-in to K")
activeFaire=false;calendarReady=false;BS.ResetFutureBankData()
check(judge(faireItem).letter=="K","an empty/unavailable calendar is not proof the Faire is closed")
calendarReady=true;BS.ResetFutureBankData();facts[800].keep.darkmoon.handIn=true
check(judge(faireItem).letter=="K","a different hand-in use is not treated as Faire-only")
facts[800].keep.darkmoon.handIn=false
check(judge(faireItem,{ignored={[800]="Carry"}}).letter=="K","manual Keep beats closed-Faire automatic banking")
local bank=judge(faireItem)
check(#BS.Rank({bank},true)==0,"new future-use B items remain protected from automatic disposal")
local intestines=item(3172)
facts[3172]={known=true,keep={marked=true,byUse=true,line="Keep (3)",tags={"keep"}},
    quests={keepUpTo=3,needs={418}},route={needed=false,need=0}}
quests[418]={name="Thelsamar Blood Sausages",requiredLevel=5,questLevel=11}
level=12;rxp=nil;BS.RebuildQuestNeeds()
check(judge(intestines).letter=="V","an untracked quest-only use does not reserve the reagent")
BS.questNeeds.active[418]=true
check(judge(intestines).letter=="K","a logged quest retains its ingredient despite the minimum level")
BS.questNeeds.active[418]=nil;BS.questNeeds.logKnown=false
check(judge(intestines).letter=="K","an incomplete log cannot release a quest keep")
BS.questNeeds.logKnown=true
facts[3172].keep.always=true
check(judge(intestines).letter=="K","explicit ItemTree Keep wins")
facts[3172].keep.always=nil;facts[3172].quests.keepUpTo=nil
check(judge(intestines).letter=="V","a general keep without a concrete use does not reserve the reagent")
facts[3172].keep.need=3
check(judge(intestines).letter=="K","a separate material need still protects a reagent")
facts[3172].keep.need=nil
facts[3172].quests.keepUpTo=3
local function visible() return true end
local function step(goals) return {AreRequirementsMet=visible,goals=goals or {}} end
local collect={action="get",targetid=3172,questid=418,count=3,IsVisible=visible}
local handIn={action="turnin",questid=418,IsVisible=visible}
local guide={title_short="Guide fixture",fully_parsed=true,steps={step(),step({collect}),step({handIn}),step()}}
local viewer={CurrentGuide=guide,CurrentStepNum=1}
ZygorGuidesViewer=viewer
quests[418].objectives={{},{},{{3172,nil,3}}}
local function badge()
    BS.RebuildQuestNeeds()
    intestines.questUse=BS.GetQuestUse(intestines)
    intestines.quest=intestines.questUse and intestines.questUse.blocked
    return judge(intestines).letter
end
check(badge()=="K" and intestines.questUse.required==3,"an upcoming Zygor collection and hand-in reserve the same materials once")
viewer.CurrentStepNum=2
check(badge()=="K","the current Zygor step protects the reagent")
viewer.CurrentStepNum=3
check(badge()=="K","the upcoming hand-in retains gathered materials after the collect step")
viewer.CurrentStepNum=4
check(badge()=="V","a passed Zygor quest releases its guide-only reserve")
C_QuestLog.GetNumQuestLogEntries=function() return 1 end
C_QuestLog.GetInfo=function() return {questID=418,title=quests[418].name} end
check(badge()=="K","a logged quest still protects the reagent past the guide step")
C_QuestLog.GetNumQuestLogEntries=function() return 0 end
viewer.CurrentStepNum=1
done[418]=true
check(badge()=="V","completed quests in later Zygor steps are ignored")
done[418]=nil
guide.steps[2].AreRequirementsMet=function() return false end
handIn.IsVisible=function() return false end
check(badge()=="V","inapplicable Zygor steps and goals create no reserve")
guide.steps[2].AreRequirementsMet=visible
collect.questid=nil
check(badge()=="V","an unlinked Zygor shopping list creates no quest reserve")
handIn.IsVisible=visible
quests[418].objectives=nil
check(badge()=="K","ItemTree can identify a reagent for an upcoming Zygor hand-in when Questie lacks the objective")
viewer.CurrentGuide=nil
check(badge()=="V","unloading the Zygor guide clears its reservations")
ZygorGuidesViewer=nil
print("Passed "..checks.." future quest, unlearned recipe and Faire bank checks.")
