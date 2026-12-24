local source=assert(arg[1])
local BS={}
function UnitLevel()return 30 end
function InCombatLockdown()return false end
local facts={}
ItemTreeAPI={version=1,IsReady=function()return true end,GetItemFacts=function(id)return facts[id]end}
for _,file in ipairs({"Engine.lua","Providers.lua","Supplies.lua","Bank.lua"})do assert(loadfile(source.."/"..file))("BagSteward",BS)end
BS.db=BS.Copy(BS.defaults);BS.char={ignored={},banked={},releasedKeeps={}}
local checks=0
local function check(ok,why)assert(ok,why);checks=checks+1 end
local function item(id,restore,buff,xp,why,count)
 facts[id]={known=true,keep={tags={"auction"},consumable={judged=true,kind="food",restore=restore,buffFood=buff,xpFood=xp,why=why}},price={copper=10000,source="AH"}}
 return {id=id,name="item "..id,link="item:"..id,loaded=true,requiredLevel=1,count=count or 5,vendor=1,bound=false,bag=0,slot=id,guid="g"..id}
end
local function context(items)
 local ctx={level=30,ignored=BS.char.ignored,banked=BS.char.banked,releasedKeeps=BS.char.releasedKeeps}
 BS.BuildSupplyContext(items,ctx);return ctx
end
local function judge(i,ctx)return BS.EvaluateUsingProvider(i,ctx,BS.db)end
local buff=item(5479,50,true,false,nil,4)
local plain=item(1100,1000,false,false,nil,20)
local ctx=context({buff,plain})
check(judge(buff,ctx).letter=="K","class-appropriate buff food remains carried beside stronger healing food")
check(judge(buff,ctx).reason:find("food buff",1,true),"reserve explains food-buff purpose")
check(judge(plain,ctx).supplyReserve,"player restoration reserve remains separate")
facts[5479].keep.action={kind="use",now=false}
check(judge(buff,context({buff,plain})).supplyReserve,"an already-active buff does not remove its refresh stack")
local duplicate=BS.Copy(buff);duplicate.slot=2;duplicate.guid="extra";duplicate.count=2
ctx=context({duplicate,buff,plain})
check(judge(buff,ctx).supplyReserve and not judge(duplicate,ctx).supplyReserve,"only the largest whole stack is reserved for the same buff food")
check(judge(duplicate,context({duplicate,plain})).supplyReserve,"last remaining buff stack becomes the reserve")
facts[5479].keep.consumable.why="better"
check(not judge(buff,context({buff,plain})).supplyReserve,"provider says a better usable class buff is carried; old buff need not stay")
facts[5479].keep.consumable.why=nil
local wrong=item(1101,50,false,false,"class")
check(not judge(wrong,context({buff,plain,wrong})).supplyReserve,"wrong-class food does not gain a buff reserve")
buff.requiredLevel=40
check(not judge(buff,context({buff,plain})).supplyReserve,"future-level food is not a current buff reserve")
buff.requiredLevel=1;facts[5479].keep.consumable.why="skill"
check(not judge(buff,context({buff,plain})).supplyReserve,"missing profession requirements are respected")
facts[5479].keep.consumable.why=nil
local xp=item(1102,0,false,true,"rested")
check(judge(xp,context({buff,plain,xp})).supplyReserve,"useful XP-food refresh stock is independent of current rested state and restore amount")
facts[1102].keep.consumable.why="cap"
check(not judge(xp,context({buff,plain,xp})).supplyReserve,"no XP-food reserve after provider level-cap rejection")
facts[5479].keep.never=true
check(not judge(buff,context({buff,plain})).supplyReserve,"Never Keep remains authoritative")
facts[5479].keep.never=nil;BS.char.releasedKeeps[5479]=true
check(judge(buff,context({buff,plain})).userReleased,"manual Stop keeping overrides food-buff reserve")
BS.char.releasedKeeps[5479]=nil;BS.char.banked[5479]=true
check(judge(buff,context({buff,plain})).letter=="B","manual bank choice remains authoritative")
BS.char.banked[5479]=nil
ctx=context({buff,plain});BS.initialized=true;BS.context=ctx;BS.rows={judge(buff,ctx),judge(plain,ctx)};BS.bySlot={["0:5479"]=BS.rows[1],["0:1100"]=BS.rows[2]}
check(BS.BadgeLetter(facts[5479],{itemID=5479,hyperlink=buff.link,stackCount=4},0,5479)=="K","badge displays the same food-buff reserve")
local fallback=BS.Rank(BS.rows,true)
check(#fallback==1 and fallback[1].lastResort and BS.IsKept(fallback[1]),"one Keep is offered only as a last resort")
check(not BS.rows[1].lastResort and not BS.rows[2].lastResort,"ranking never changes either reserve")
local seller={IsKeep=function()return false end}
DaylightUI={GetModule=function()return {ns={ItemTree=seller}}end}
function BS.QueueScan()end
BS.ConnectEvaluator()
check(not seller.IsKeep({itemId=5479}),"food advice leaves the Daylight seller alone")
BS.char.releasedKeeps[5479]=true
check(not seller.IsKeep({itemId=5479}),"manual release also leaves Daylight alone")
BS.char.releasedKeeps[5479]=nil
BS.initialized=false
BS.FutureQuestReason=function()return "Useful later"end
check(judge(buff,context({buff,plain})).letter=="K","current food-buff reserve outranks future banking")
BS.FutureQuestReason=nil
BS.db.evaluator="itemtree"
check(not judge(buff,context({buff,plain})).supplyReserve,"explicit raw ItemTree provider remains unchanged")
print("Passed "..checks.." class-food-buff reserve checks.")
