local source=assert(arg[1])
local BS={}
local class,pet,guid="HUNTER",true,"pet-cat"
local edible={[6888]=true}
local apiFails=false
local dead=false
function UnitClass()return class,class end
function UnitExists()return pet end
function UnitGUID()return guid end
function UnitLevel()return 30 end
function UnitIsDeadOrGhost()return dead end
function InCombatLockdown()return false end
C_PetInfo={CanPetEatItem=function(id)if apiFails then error("temporarily unavailable")end;return edible[id]==true end}
local facts={}
ItemTreeAPI={version=1,IsReady=function()return true end,GetItemFacts=function(id)return facts[id]end}
for _,file in ipairs({"Engine.lua","Providers.lua","Supplies.lua","Bank.lua"})do assert(loadfile(source.."/"..file))("BagSteward",BS)end
BS.db=BS.Copy(BS.defaults);BS.char={ignored={}}
local checks=0
local function check(ok,why)assert(ok,why);checks=checks+1 end
local function item(id,kind,restore,count,slot)
 facts[id]={known=true,keep={tags={"auction"},line="Auction",consumable={judged=true,kind=kind,restore=restore,why="weak"}},price={copper=10000,source="fixture"}}
 return {id=id,name="item "..id,link="item:"..id,loaded=true,requiredLevel=1,count=count or 5,vendor=10,bound=false,bag=0,slot=slot or id,guid="item"..(slot or id)}
end
local function context(items)
 local ctx={level=30,ignored=BS.char.ignored,banked=BS.char.banked,releasedKeeps=BS.char.releasedKeeps}
 BS.BuildSupplyContext(items,ctx);return ctx
end
local function judge(i,ctx)return BS.EvaluateUsingProvider(i,ctx,BS.db)end
-- Herb Baked Egg is usable by this pet, even with buff-food facts and a more
-- powerful player food in the same bags. No live diet is hard-coded by item ID.
local egg=item(6888,"buff",61,10)
local bread=item(4544,"food",1000,20)
local ctx=context({egg,bread})
check(judge(egg,ctx).verdict=="Keep","only feedable egg must stay K beside stronger player food")
check(judge(egg,ctx).reason:find("pet food",1,true),"reason explains pet reserve")
check(judge(bread,ctx).verdict=="Keep","player and pet food reserve separately")
check(not ctx.bankSurplus["0:6888"],"only pet food is not bank surplus")
BS.initialized=true;BS.context=ctx;BS.rows={judge(egg,ctx),judge(bread,ctx)}
BS.bySlot={["0:6888"]=BS.rows[1],["0:4544"]=BS.rows[2]}
check(BS.BadgeLetter(facts[6888],{itemID=6888,hyperlink=egg.link,stackCount=10},0,6888)=="K","exact bag badge uses same pet reserve")
BS.initialized=false
local extra=BS.Copy(egg);extra.slot=2;extra.guid="extra";extra.count=2
ctx=context({extra,egg,bread})
check(judge(egg,ctx).verdict=="Keep" and not judge(extra,ctx).supplyReserve,"one whole pet stack reserved with stable quantity preference")
ctx=context({extra,bread})
check(judge(extra,ctx).supplyReserve,"last remaining stack becomes reserve immediately")
local fish=item(4592,"food",2000,20);edible[4592]=false
ctx=context({egg,fish})
check(judge(egg,ctx).supplyReserve,"incompatible fish cannot displace egg")
edible[4592]=true;fish.requiredLevel=10
ctx=context({egg,fish})
check(not judge(egg,ctx).supplyReserve and judge(fish,ctx).supplyReserve,"a carried compatible replacement can take the pet reserve")
edible[4592]=nil
ctx=context({egg,bread});pet=false
check(judge(egg,context({egg,bread})).supplyReserve,"dismissal retains known working pet food")
pet=true;dead=true;edible[6888]=false
check(judge(egg,context({egg,bread})).supplyReserve,"dead pet retains known food until revived")
dead=false;edible[6888]=true
pet=true;apiFails=true
check(judge(egg,context({egg,bread})).supplyReserve,"temporary client error retains known pet answer")
apiFails=false;guid="pet-other";edible[6888]=false
check(not judge(egg,context({egg,bread})).supplyReserve,"different pet invalidates former diet")
guid="pet-cat";edible[6888]=true
BS.char.releasedKeeps={[6888]=true}
check(judge(egg,context({egg,bread})).userReleased,"manual Stop keeping overrides pet reserve")
BS.char.releasedKeeps={};BS.char.banked={[6888]=true}
check(judge(egg,context({egg,bread})).verdict=="Bank","explicit bank choice overrides pet reserve")
BS.char.banked={};facts[6888].keep.never=true
check(not judge(egg,context({egg,bread})).supplyReserve,"explicit Never Keep respected")
facts[6888].keep.never=nil
class="MAGE"
check(not judge(egg,context({egg,bread})).supplyReserve,"no hunter-pet protection for other classes")
class="HUNTER";pet=false
check(not judge(egg,context({egg,bread})).supplyReserve,"no remembered pet invented on a fresh hunter session")
pet=true;guid="pet-cat";edible[6888]=true
local incoming=BS.Copy(egg);incoming.bag=nil;incoming.slot=nil;incoming.incoming=true
check(judge(incoming,context({bread})).supplyReserve,"incoming compatible food fills empty pet reserve")
BS.db.evaluator="itemtree"
check(not judge(egg,context({egg,bread})).supplyReserve,"raw ItemTree provider remains selected explicitly")
print("Passed "..checks.." current-pet food reserve checks.")
