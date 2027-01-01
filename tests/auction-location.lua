-- Run against the shipping files, starting without any optional addon.
local BS,queue,ticker = {},{}
StaticPopupDialogs,SlashCmdList={},{}
local function noop() end
function CreateFrame()
    return {events={},RegisterEvent=function(self,event) self.events[event]=true end,
        SetScript=function(self,k,v) assert(k=="OnEvent"); self.fire=v end}
end
C_Timer={After=function(_,fn) queue[#queue+1]=fn end,NewTicker=function(_,fn)
    assert(not ticker)
    ticker={tick=fn,Cancel=function(self) assert(self==ticker); ticker=nil end}
    return ticker
end}
for _,file in ipairs({"Engine","Prices","Providers","Supplies","Core"}) do
    assert(loadfile(arg[1].."/"..file..".lua"))("BagSteward",BS)
end
local cfg=BS.Copy(BS.defaults)
cfg.copperPerHour,cfg.defaultSaleRate,cfg.autoAH=3600,1,false
BS.initialized,BS.db,BS.char=true,cfg,{ignored={},banked={}}
BS.RebuildQuestNeeds,BS.BuildSupplyContext,BS.CloseContext=noop,noop,noop
local item={id=100,link="item:100",name="Reagent",bag=0,slot=1,count=1,vendor=100,loaded=true,bound=false}
BS.ReadCarriedItems=function() return {item} end
NUM_BAG_SLOTS=0
C_Container={GetContainerNumSlots=function()return 16 end,GetContainerNumFreeSlots=function()return 0,0 end}
function GetTime() return 0 end
function UnitLevel() return 20 end
function GetMoney() return 10000 end
local function row() return assert(BS.bySlot["0:1"]) end
local function event(name)
    assert(BS.events.events[name],name)
    BS.events:fire(name)
    while #queue>0 do table.remove(queue,1)() end
end
BS.Scan()
assert(BS.context.auctionAccess=="field" and row().letter=="V" and not row().ah)
local map,area,x,y,side,taxi=1453,nil,nil,nil,"Alliance",false
function UnitFactionGroup()return side end
function UnitOnTaxi()return taxi end
function GetSubZoneText()return area end
C_Map={GetBestMapForUnit=function()return map end,GetAreaInfo=function(id)return "localized"..id end,
    GetPlayerMapPosition=function()if x then return {GetXY=function()return x,y end} end end}
for id=1453,1458 do
    map=id
    for _,f in ipairs({"Horde","Alliance"}) do
        side=f
        event("ZONE_CHANGED_NEW_AREA")
        assert((BS.context.auctionAccess=="town")==((id%2==1)==(f=="Alliance")))
        assert(row().letter=="V" and not row().ah)
    end
end
for id,sub in pairs({[1413]=380,[1434]=35,[1446]=976,[1452]=2255}) do
    map,area=id,"localized"..sub
    event("ZONE_CHANGED")
    assert(BS.context.auctionAccess=="town" and ticker)
    area=""
    event("ZONE_CHANGED_INDOORS")
    assert(BS.context.auctionAccess=="field")
end
map,x,y=2521,.5791,.7712
event("ZONE_CHANGED_NEW_AREA")
assert(BS.context.auctionAccess=="town")
ticker.tick()
assert(#queue==0)
x=.15
ticker.tick()
assert(#queue==1)
table.remove(queue,1)()
assert(BS.context.auctionAccess=="field")
map,x,y=1413,.4995,.2945
event("ZONE_CHANGED")
assert(BS.context.auctionAccess=="town")
taxi=true
event("PLAYER_CONTROL_LOST")
assert(not ticker and BS.context.auctionAccess=="field")
taxi=false
event("PLAYER_CONTROL_GAINED")
assert(BS.context.auctionAccess=="town")
map,x,y=nil,nil,nil
event("PLAYER_ENTERING_WORLD")
assert(not ticker and BS.context.auctionAccess=="field")

local function sale(access,pressure,quote)
    return BS.Liquidate(item,1,quote or {ah=400,confidence=1},{auctionAccess=access,
        pressure=pressure,canDE=true,money=10000},cfg,true)
end
for _,k in ipairs({"field","town","open"}) do
    local full=sale(k,1)
    local expected=({field=300,town=200,open=100})[k]
    assert(full.auctionThreshold==expected and full.holdingCost==(expected-100)*.6)
    assert(full.deThreshold==300 and full.ah==380-15-full.holdingCost)
    assert(sale(k,.75).auctionThreshold==100 and sale(k,.75).holdingCost==0)
    assert(sale(k,1,{ah=5000,age=15}).verdict=="Vendor")
    assert(sale(k,1,{ah=5000,deposit=10001}).verdict=="Vendor")
    assert(sale(k,1,{ah=5000,saleRate=0}).verdict=="Vendor")
    item.bound=true
    assert(not sale(k,1).ah)
    item.bound=false
    item.gear=true
    assert(sale(k,1,{de=400}).verdict=="Vendor")
    item.gear=nil
end
assert(sale("town",.875).auctionThreshold==150)
item.vendor=2000
assert(sale("open",1).auctionThreshold==500 and sale("town",1).auctionThreshold==1000)
item.vendor=100

-- Fresh market evidence, with and without other addons. No simulated sales.
local price=400
Auctionator={API={v1={GetAuctionPriceByItemLink=function()return price end,GetAuctionAgeByItemLink=function()return 0 end}}}
BS.ClearPrices()
BS.Scan()
assert(row().letter=="V" and row().auctionThreshold==300)
map=1453
event("ZONE_CHANGED_NEW_AREA")
assert(row().letter=="A" and row().auctionThreshold==200)
assert(BS.ProviderDetail(row()):find("AH nearby",1,true))
local tip={lines={},AddLine=function(self,text)table.insert(self.lines,text)end}
BS.AddStackAdvice(tip,row())
assert(table.concat(tip.lines):find("Half bag penalty",1,true))
price=300
BS.ClearPrices()
BS.Scan()
assert(row().letter=="V" and row().reason:find("2s 00c",1,true))
ItemLocation={CreateFromBagAndSlot=function() return {} end}
C_AuctionHouse={CalculateItemDeposit=function()return 0 end}
event("AUCTION_HOUSE_SHOW")
assert(row().letter=="A" and row().auctionThreshold==100 and row().deposit==0)
assert(BS.ProviderDetail(row()):find("AH open",1,true))
event("AUCTION_HOUSE_CLOSED")
assert(row().letter=="V" and row().depositEstimated and row().auctionThreshold==200)
Auctionator=nil
TSM_API={ToItemString=function() return "i:100" end,GetCustomPriceValue=function(key)
    if key=="DBRecent" then return 500 end end}
BS.ClearPrices()
BS.Scan()
assert(row().letter=="A" and row().quote.source=="TSM DBRecent")
ItemTreeAPI={version=1,GetItemFacts=function()return {known=true,keep={tags={"vendor"}}}end}
BS.Scan()
assert(row().letter=="A")
BS.char.ignored[100]=true
event("AUCTION_HOUSE_SHOW")
assert(row().letter=="K")
BS.char.ignored[100]=nil
event("AUCTION_HOUSE_CLOSED")
map=1413
event("ZONE_CHANGED_NEW_AREA")
assert(row().letter=="V")
print("Auction location, valuation, transitions, tooltips and optional pricing passed")
