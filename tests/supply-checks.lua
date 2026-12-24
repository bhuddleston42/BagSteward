local source=assert(arg[1])
local BS={}
function UnitLevel() return 30 end
function InCombatLockdown() return false end
HEALTH,MANA="Health","Mana"
local facts,tips={},{}
ItemTreeAPI={version=1,IsReady=function()return true end,GetItemFacts=function(id)return facts[id]end}
C_TooltipInfo={GetItemByID=function(id)return {lines={{leftText=tips[id]}}}end}
for _,file in ipairs({"Engine.lua","Providers.lua","Supplies.lua","Bank.lua"})do assert(loadfile(source.."/"..file))("BagSteward",BS)end
BS.db=BS.Copy(BS.defaults)
BS.char={ignored={}}
local checks=0
local function check(ok,why)assert(ok,why);checks=checks+1 end
local function item(id,kind,strength,why,count,required,text)
    facts[id]={known=true,keep={tags={"vendor"},line="Too weak",consumable={judged=true,kind=kind,
        restore=strength,why=why,keep=false}}}
    tips[id]=text
    return {id=id,link="item:"..id,name="Item "..id,loaded=true,count=count or 5,
        vendor=10,requiredLevel=required or 1,bag=0,slot=id,guid="guid"..id}
end
local function context(items)
    local ctx={level=30,ignored={}}
    BS.BuildSupplyContext(items,ctx)
    return ctx
end
local function judge(i,ctx)return BS.EvaluateUsingProvider(i,ctx,BS.db)end
local food=item(101,"food",61,"weak")
local ctx=context({food})
check(judge(food,ctx).verdict=="Keep","only weak food remains useful")
check(judge(food,ctx).reason:find("Carried reserve",1,true),"contextual Keep explains the reserve")
check(BS.IsProtected(judge(food,ctx)),"reserve is protected from disposal")
local better=item(102,"food",250,"better",3,20)
ctx=context({food,better})
check(judge(better,ctx).verdict=="Keep" and judge(food,ctx).verdict=="Vendor","stronger carried food replaces weaker reserve")
ctx=context({food})
check(judge(food,ctx).verdict=="Keep","using the better food restores fallback protection")
local future=item(103,"food",900,"weak",20,35)
ctx=context({food,future})
check(judge(food,ctx).verdict=="Keep" and judge(future,ctx).verdict=="Vendor","unusable future tier cannot replace usable food")
local drink=item(104,"drink",120,"weak")
ctx=context({food,drink})
check(judge(food,ctx).verdict=="Keep" and judge(drink,ctx).verdict=="Keep","food and water reserve independently")
local health=item(105,"potion",70,"weak",2,1,"Use: Restores 70 Health.")
local mana=item(106,"potion",900,"weak",4,1,"Use: Restores 900 Mana.")
ctx=context({health,mana})
check(judge(health,ctx).verdict=="Keep" and judge(mana,ctx).verdict=="Keep","large mana restore does not displace healing potion")
local health2=item(107,"potion",300,"weak",1,1,"Use: Restores 300 Health.")
ctx=context({health,mana,health2})
check(judge(health,ctx).verdict=="Vendor" and judge(health2,ctx).verdict=="Keep","stronger health potion replaces weak healing reserve")
local restricted=item(108,"drink",1000,"class")
local skill=item(109,"potion",1000,"skill",5,1,"Restores Health")
local ahead=item(110,"potion",1000,"ahead",5,1,"Restores Health")
ctx=context({drink,health,restricted,skill,ahead})
check(judge(restricted,ctx).verdict=="Vendor","no-mana/class restriction remains respected")
check(judge(skill,ctx).verdict=="Vendor" and judge(ahead,ctx).verdict=="Vendor","profession restrictions are not bypassed")
check(judge(health,ctx).verdict=="Keep","unusable potions do not replace the usable one")
local duplicate=BS.Copy(food);duplicate.slot=111;duplicate.guid="duplicate";duplicate.count=2
ctx=context({duplicate,food})
check(judge(food,ctx).verdict=="Keep" and judge(duplicate,ctx).verdict=="Bank","one largest stack is carried and equal-tier spares are banked")
duplicate.count=food.count
ctx=context({duplicate,food})
check(judge(food,ctx).verdict=="Keep" and judge(duplicate,ctx).verdict=="Bank","equal stacks use a stable carry/bank tie break")
BS.initialized=true;BS.context=ctx
BS.rows={judge(food,ctx),judge(duplicate,ctx)}
BS.bySlot={ ["0:101"]=BS.rows[1],["0:111"]=BS.rows[2] }
local raw={itemID=food.id,hyperlink=food.link,stackCount=5}
check(BS.BadgeLetter(facts[food.id],raw,0,101)=="K","badge marks the exact reserved slot")
check(BS.BadgeLetter(facts[food.id],raw,0,111)=="B","identical surplus stack has its own Bank badge decision")
BS.initialized=false
local bad=item(112,"food",900,"weak");facts[bad.id].keep.consumable.notFood=true
ctx=context({food,bad})
check(judge(bad,ctx).verdict=="Vendor" and judge(food,ctx).verdict=="Keep","alcohol or non-food cannot displace food")
local buff=item(113,"buff",900,"weak")
check(judge(buff,context({buff})).verdict=="Vendor","buff tiers remain outside restorative reserve policy")
facts[food.id].keep.never=true
check(judge(food,context({food})).verdict=="Vendor","explicit ItemTree Never Keep is respected")
facts[food.id].keep.never=nil
facts[food.id].known=false
check(judge(food,context({food})).verdict=="Vendor","unknown external facts do not mask the known vendor price")
facts[food.id].known=true
local incoming=BS.Copy(better);incoming.bag,incoming.slot,incoming.guid=nil,nil,nil;incoming.incoming=true
check(judge(incoming,context({food})).verdict=="Keep","stronger incoming food has current supply value")
incoming=BS.Copy(food);incoming.bag,incoming.slot,incoming.guid=nil,nil,nil;incoming.incoming=true
check(judge(incoming,context({})).verdict=="Keep","incoming food fills an empty reserve")
check(judge(incoming,context({better})).verdict=="Vendor","inferior incoming food does not displace carried food")
local unknown=item(114,"potion",10000,"weak")
ctx=context({health,unknown})
check(judge(health,ctx).verdict=="Keep" and judge(unknown,ctx).verdict=="Keep","unknown potion pool cannot displace known healing")
local zero=item(115,"food",0,"weak")
check(judge(zero,context({zero})).verdict=="Vendor","zero restore is not a restorative reserve")
local heavy=item(2581,"bandage",144,nil,7,0)
local linen=item(1251,"bandage",84,"weak",20,0)
local wool=item(3530,"bandage",203,"skill",2,0)
local spare=BS.Copy(heavy)
spare.slot,spare.guid,spare.count=10,"another",2
facts[2581].keep={tags={"use"},marked=true,consumable={kind="bandage",judged=true,keep=true,restore=144}}
ctx=context({heavy,linen,wool,spare,health})
check(judge(heavy,ctx).letter=="K" and judge(heavy,ctx).reason:find("bandage"),"best bandage gets one working stack")
check(judge(spare,ctx).letter=="B" and judge(linen,ctx).letter~="K","surplus and lower tiers need no extra working slots")
check(judge(wool,ctx).letter~="K" and judge(health,ctx).letter=="K","untrained bandage cannot displace usable supplies")
local prior=ItemTreeAPI
ItemTreeAPI=nil
local rank=20
C_SkillInfo={GetSkillLineInfoByID=function(id) assert(id==2942) return {rank=rank} end}
ctx=context({heavy,wool,linen})
check(judge(heavy,ctx).letter=="K" and judge(wool,ctx).letter~="K","native First Aid data works without ItemTree")
local explanation=BS.ProviderDetail(judge(heavy,ctx))
check(explanation:find("Best bandages",1,true) and explanation:find("144 health",1,true) and explanation:find("stack of 7",1,true),"explains healing and quantity without ItemTree")
BS.db.keepBandages=false
check(judge(heavy,context({heavy,linen})).letter~="K","disabled bandages free the stack")
BS.db.keepBandages=true
rank=50
ctx=context({heavy,wool,linen})
check(judge(heavy,ctx).letter~="K" and judge(wool,ctx).letter=="K","First Aid skill changes replace the working stack")
check(BS.ProviderDetail(judge(heavy,ctx)):find("203 health",1,true),"explains which better bandage replaced the old reserve")
local ordinary,kept=judge(heavy,ctx),judge(wool,ctx)
ordinary.item.bagFamily,kept.item.bagFamily=256,0
local needed={id=8888,quantity=1,capacity=0,stackSize=20,family=0}
local oldBit=bit
bit={band=function(a,b) assert(a==256 and b==0);return 0 end}
local compatible=BS.Rank({ordinary,kept},true,needed)
check(#compatible==1 and compatible[1].lastResort and compatible[1].item.id==3530,"an incompatible specialty slot cannot suppress the only compatible Keep")
bit=oldBit
ordinary.item.bagFamily,kept.item.bagFamily=nil,nil
check(judge(heavy,{ignored={[2581]=true}}).ignored,"manual keep wins over current tier")
ItemTreeAPI,C_SkillInfo=prior,nil
BS.db.evaluator="itemtree"
check(judge(food,context({food})).verdict=="Vendor","raw ItemTree evaluator remains unchanged")
print("Passed "..checks.." carried-supply reserve checks.")
