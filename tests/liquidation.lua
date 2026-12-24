local source = assert(arg[1])
local BS = {}
for _, name in ipairs({"Engine", "BankRecipeRanks", "BankPlan", "Providers"}) do
    assert(loadfile(source.."/"..name..".lua"))("BagSteward", BS)
end

local cfg = BS.Copy(BS.defaults)
local item = {id=100, name="Test reagent", bag=0, slot=1, count=10, vendor=1000,
    loaded=true, bound=false, quality=1, maxStack=20}
local quote = {ah=3000, confidence=1, age=0, source="Auctionator"}
local ctx = {level=27, pressure=.8, money=100000}
local function liquidation(n)
    return BS.Liquidate(item,n,quote,ctx,cfg)
end
for duration,rate in ipairs({.05,.20,.60}) do
    cfg.duration=duration
    assert(liquidation(10).deposit==10000*rate)
    assert(liquidation(3).deposit==3000*rate)
end
item.vendor=103
assert(liquidation(10).deposit==612, "round the base deposit before the duration multiplier")
item.vendor=1000
quote.deposit=0
assert(liquidation(10).deposit==0 and not liquidation(10).depositEstimated)
assert(liquidation(3).deposit==1800 and liquidation(3).depositEstimated)
quote.deposit=nil
assert(BS.Liquidate(item,10,quote,ctx,{}).deposit==liquidation(10).deposit, "partial settings use the configured defaults")

local facts={known=true,keep={tags={"auction"}},price={copper=3000,source="Auctionator"}}
BS.db=cfg
ItemTreeAPI={version=1,GetItemFacts=function() return facts end}
Auctionator={}
BS.GetQuote=function() return BS.Copy(quote) end
local count=0
local function compare()
    local bag=BS.EvaluateUsingProvider(item,ctx,cfg,facts)
    local stock={item=item,quote=quote,bank=true,canDE=ctx.canDE}
    local plan=BS.BankPlanner.Build({stock},{},{},{},{},{},cfg,false,nil,nil,nil,ctx)
    local planned=assert(plan.rows[1])
    local sale=liquidation(item.count)
    assert(bag.letter==planned.letter and bag.letter==BS.marks[sale.verdict])
    assert(bag.loss==sale.loss and planned.saleNow==sale.loss)
    assert(bag.auctionNet==planned.ah and bag.vendor==planned.vendor)
    count=count+1
    return bag.letter
end
for _,level in ipairs({1,27,60}) do
    for _,pressure in ipairs({.1,.75,1}) do
        for _,money in ipairs({0,100000}) do
            for _,price in ipairs({1001,2500,100000}) do
                ctx.level,ctx.pressure,ctx.money=level,pressure,money
                quote.ah=price
                compare()
            end
        end
    end
end
-- Same full bags, same stack, same settings. Bank Plan and bags should
-- agree at each threshold, including after leaving the auctioneer.
quote.ah,ctx.auctionAccess=3400,"field"
assert(compare()=="V")
ctx.auctionAccess="town"
assert(compare()=="A")
quote.ah=3000
assert(compare()=="V")
ctx.auctionAccess="open"
assert(compare()=="A")
ctx.auctionAccess=nil
assert(compare()=="V")
quote.ah,quote.age=100000,cfg.maxAge+1
assert(compare()=="V")
ctx.money,quote.age=100000,0
assert(compare()=="A")

local originalQuest={id=101,name="Quest reagent",count=1,loaded=true,quest=true,vendor=20,bound=false}
BS.QuestIsRetired=function() return true end
BS.ObsoleteQuestClaim=function()
    return {kind="obsolete",route="Vendor",reason="Completed quest",fields={obsoleteQuest=true}}
end
local first=BS.EvaluateUsingProvider(originalQuest,ctx,cfg,facts)
local second=BS.EvaluateUsingProvider(originalQuest,ctx,cfg,facts)
assert(originalQuest.quest and not originalQuest.retiredQuest and not originalQuest.obsoleteQuest)
assert(first.item.retiredQuest and second.item.retiredQuest and second.item.obsoleteQuest)
BS.QuestIsRetired,BS.ObsoleteQuestClaim=nil,nil

item.quality,item.classID,item.equipLoc,item.gear,item.count=2,4,"INVTYPE_CHEST",true,1
ctx.canDE,quote.ah,quote.de=true,100,1000000
BS.CanDisenchant=function() return true end
assert(compare()=="D")
BS.CanDisenchant=function() return false end
local prohibited=BS.EvaluateUsingProvider(item,ctx,cfg,facts)
assert(prohibited.letter=="V")
local cached=BS.BankPlanner.Build({{item=item,quote=quote}},{},{},{},{},{},cfg,false,nil,nil,nil,ctx)
assert(cached.rows[1].letter=="V")

item.count=20
ctx.canDE,quote.ah,quote.de=nil,100000,nil
BS.ProfessionReserve=function() return {quantity=5,project="Test project"} end
local split=BS.EvaluateUsingProvider(item,ctx,cfg,facts)
assert(split.letter=="K" and split.split and split.localKeep==5 and split.extra==15 and split.surplusAction=="Auction")
ctx.releasedKeeps={[item.id]=true}
local released=BS.EvaluateUsingProvider(item,ctx,cfg,facts)
assert(not released.split and released.letter=="A")
print(count.." bag and bank valuation comparisons plus deposits, splits and eligibility checks passed.")

-- Keep and Stop keeping are local advice. Neither changes another addon's policy.
local nativeKeep=false
local function native() return nativeKeep end
local bridge={IsKeep=native}
DaylightUI={GetModule=function() return {ns={ItemTree=bridge}} end}
BS.ConnectEvaluator()
BS.char={ignored={[200]=true},banked={},releasedKeeps={}}
local f={itemId=200}
BS.rows={{item={id=200,bag=0,slot=1},verdict="Keep",professionReserve=5,split=true}}
assert(bridge.IsKeep==native and not bridge.IsKeep(f),"no Daylight guard installed")
BS.char.ignored[200]=nil
BS.char.releasedKeeps[200]=true
nativeKeep=true
assert(bridge.IsKeep(f),"release does not change Daylight's own verdict")
print("Daylight independence checks passed.")
