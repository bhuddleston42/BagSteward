BS = {}
time = function() return 1000000 end
CreateFrame = function()
    return { RegisterEvent = function() end, SetScript = function() end }
end
for _, file in ipairs({"Engine", "BankRecipeRanks", "BankPlan", "BankPlanHost", "BankPlanUI", "PlanDetails"}) do
    assert(loadfile(file .. ".lua"))("BagSteward", BS)
end
local P=BS.BankPlanner
local tests=0
local function eq(actual,expected,label)
    assert(actual==expected, ("%s: expected %s, got %s"):format(label,tostring(expected),tostring(actual)))
    tests=tests+1
end
local function character(name,rank,carried)
    return {guid=name,name=name,skillsAt=time(),quests={items={},at=time()},
        skills=rank and {{line=129,name="First Aid",rank=rank,maximum=75}} or {},
        bags={at=time(),items={{id=2589,count=carried or 0}}},recipes={[129]={at=time(),items={}}}}
end
local roster={character("A",50,20),character("B",53,10),character("C",59,0),character("D",nil,0)}
do
    local function cook(name,rank,known)
        local c=character(name)
        c.skills={{line=185,name="Cooking",rank=rank,maximum=150}}
        c.recipes={[185]={at=time(),items=known and {{id=2543}} or {}}}
        return c
    end
    local ready,later,learned,owned,mailed,unknown=cook("Ready",75),cook("Later",50),
        cook("Learned",75,true),cook("Owned",80),cook("Mailed",80),cook("Unknown",75)
    owned.bank={at=time(),items={{id=728,count=1}}}
    mailed.mail={at=time(),items={{id=728,count=1}}}
    unknown.recipes={}
    local qty,notes,_,_,_,_,firm,horizons=P.Demand({ready,later,learned,owned,mailed,unknown},
        {},{stew=728},time(),{[728]=3})
    eq(qty[728],2,"one scroll per learner after owned and mailed copies")
    eq(firm[728],1,"current learner reserves one immediately")
    eq(horizons[728][2],1,"later learner competes for space")
    eq(table.concat(notes[728]," "):find("Ready: can learn",1,true)~=nil,true,"plan names the learner")
    local order={{fulfiller=true,requesterGUID="Ready",itemID=728,remaining=1}}
    local ordered=P.Demand({ready},order,{stew=728},time())
    eq(ordered[728],1,"order and learning demand for the same recipient overlap")
end
local orders={{fulfiller=true,requester="A",requesterGUID="A",itemID=2589,remaining=30}}
local need,why,gaps=P.Demand(roster,orders,{},time())
local short=0
for _,alt in ipairs(roster) do short=short+(P.Demand({alt},nil,{},time())[2589] or 0) end
eq(need[2589],short,"aggregate training demand nets each learner's own cloth")
assert(need[4306] and need[4306]>0,"trained First Aid has a future cloth tier")
eq(#gaps,0,"untrained character adds no speculative demand")
orders[1].remaining=150
local ordered=P.Demand(roster,orders,{},time())
eq(ordered[2589],150+P.Demand({roster[2],roster[3]},nil,{},time())[2589],"only order excess adds demand")
local function item(id,n,bag,slot)
    return {id=id,count=n,name="Item "..id,bag=bag,slot=slot,link="item:"..id,loaded=true,
        bound=false,quality=1,vendor=25,equipLoc="",classID=7}
end
-- Synthetic recipe and reagent IDs exercise general planning, independent
-- of the production starter catalogue and Brian's characters.
local customLine=755
local artisan=character("Crafter",nil,0)
artisan.skills={{line=customLine,name="Jewelcrafting",rank=20,maximum=24}}
artisan.recipes={[customLine]={at=time(),items={}}}
for id=99001,99002 do
    BS.BankRecipeRanks[id]={customLine,30,50}
    table.insert(artisan.recipes[customLine].items,{id=id,name="Test recipe "..id,
        reagents={{ids={id+10},quantity=1}}})
end
local costs={[99011]=70,[99012]=5}
local ambiguous=P.Demand({artisan},nil,{},time())
eq(ambiguous[99011] or 0,0,"unpriced alternatives cannot create a purchase for the lower recipe ID")
eq(ambiguous[99012] or 0,0,"unpriced alternatives cannot create a purchase for the other recipe")
local projected=P.Demand({artisan},nil,{},time(),{},costs)
eq(projected[99012],4,"unrelated profession follows inexpensive craft through cap")
eq(projected[99011],nil,"unchosen recipe creates no demand")
costs[99011]=2
eq(P.Demand({artisan},nil,{},time(),{},costs)[99011],4,"market reversal changes route")
local function stock(n,slot,bank,price)
    return {item=item(2770,n,bank and -1 or 0,slot),bank=bank,
        quote={ah=price,confidence=1,age=0,source="Auctionator"}}
end
local cfg=BS.Copy(BS.defaults)
local plan=P.Build({stock(17,1,true,26),stock(15,2,true,26),stock(10,3,true,26),
    stock(10,1,false,26)}, {[2770]=20},{},{},{},{},cfg)
eq(plan.bySlot["-1:1"].keep,17,"reserve fullest bank stack")
eq(plan.bySlot["-1:2"].keep,3,"partial reserve")
eq(plan.bySlot["-1:2"].surplusAction,"Vendor","value of only the surplus")
eq(#plan.freeable,1,"free slots view shows chosen disposals")
eq(plan.freeable[1].keep,0,"sell genuine surplus first")
eq(plan.bySlot["-1:2"].replacement,26,"per-unit replacement cost")
eq(#P.Build({stock(10,1,true,26)},{},{},{},{},{[2770]=10},cfg).freeable,0,"explicit floor protected")
eq(#P.Build({stock(10,1,true,26)},{[2770]=10},{},{},{},{},cfg,false,{[2770]=4}).freeable,0,"open order protected")
local staleBuyback=stock(10,1,true,26)
staleBuyback.quote.age=90
eq(#P.Build({staleBuyback},{[2770]=10},{},{},{},{},cfg).freeable,0,"stale prices cannot justify buying back")
eq(plan.bySlot["0:1"].letter,"V","carried surplus vendor")
local a=P.Build({stock(10,1,true,9000)},{},{},{},{},{},cfg)
eq(a.rows[1].letter,"A","auction premium")
eq(a.rows[1].ah>a.rows[1].vendor,true,"net beats vendor")
local stale=stock(10,1,true,9000);stale.quote.age=30
eq(P.Build({stale},{},{},{},{},{},cfg).rows[1].letter,"V","stale price cannot beat certain vendor proceeds")
eq(P.Build({stock(10,1,true,26)},{},{},{"Missing"},{},{},cfg).rows[1].letter,"V","unrelated missing records cannot manufacture demand")
local unrelated={lines={[197]=true},"Tailoring recipes"}
eq(P.Build({stock(10,1,true,26)},{},{},unrelated,{},{},cfg).rows[1].letter,"V","unrelated missing recipe book")
eq(P.Build({stock(10,1,true,26)},{},{},{},{},{[2770]=5},cfg).rows[1].keep,5,"custom reserve")
-- One Copper stack competes for space with a later Engineering ingredient.
-- The IDs are labels only. Prices and quantities below are controlled.
local function contest(capacity,depth,tubeBuy,order,needCopper,copperPrice,copperVendor,copperID,tubeID)
    copperID,tubeID=copperID or 2770,tubeID or 4371
    local copper=stock(10,1,true,copperPrice or 10)
    copper.item.id,copper.item.vendor=copperID,copperVendor or 2
    local tube=stock(1,2,true,900)
    tube.item.id,tube.item.vendor=tubeID,5
    tube.quote.vendorBuy=tubeBuy
    local wanted={[copperID]=needCopper or 10,[tubeID]=1}
    local stages={[copperID]={[1]=10},[tubeID]={[depth]=1}}
    local result=P.Build({copper,tube},wanted,{},{},{},{},cfg,false,{[copperID]=order},stages,{capacity=capacity,goal=1})
    return result.bySlot["-1:1"],result.bySlot["-1:2"],result
end
local function scenario(label,copper,tube)
    print(("  %s: Copper %s (%d), tube %s (%d)"):format(label,copper.verdict,copper.keep,tube.verdict,tube.keep))
end
local copper,tube,result=contest(3,3)
eq(copper.letter,"B","both forecast needs fit")
scenario("Two usable slots",copper,tube)
copper,tube,result=contest(2,3)
eq(copper.letter,"V","costly third-step ingredient wins the last slot")
eq(tube.letter,"B","expensive replacement can outweigh a nearer need")
eq(result.freeAfter,1,"bank-wide goal counts both items")
scenario("One usable slot",copper,tube)
copper,tube=contest(2,3,6)
eq(copper.letter,"B","cheap unlimited replacement frees a slot for copper")
eq(tube.replacement,6,"lowest credible buying price")
scenario("Tube available for 6c from vendor",copper,tube)
copper,tube=contest(2,3,nil,10)
eq(copper.letter,"B","explicit copper order takes precedence")
scenario("Explicit order for 10 Copper",copper,tube)
copper,tube=contest(2,12)
eq(copper.letter,"B","increasing distance discounts the same ingredient")
copper,tube=contest(3,3,nil,nil,0)
eq(copper.letter,"V","no uncovered Copper demand")
scenario("Alt already has its Copper",copper,tube)
copper,tube=contest(2,3,nil,nil,nil,100)
eq(copper.letter,"B","higher copper replacement cost changes the winner")
scenario("Copper rises from 10c to 100c",copper,tube)
copper,tube=contest(3,3,nil,nil,nil,10,15)
eq(copper.letter,"V","vendor proceeds exceed copper replacement even with room")
copper,tube=contest(2,3,nil,nil,nil,nil,nil,99031,99032)
eq(copper.letter..tube.letter,"VB","same plans with unrelated IDs")
local tiers=select(8,P.Demand({character("Bandager",40,0)},nil,{},time()))
eq(tiers[2589][1]>0 and tiers[2589][2]>0,true,"real recipe change creates two horizons")
local stacked,addition=stock(12,1,true,26),stock(5,2,false,26)
stacked.item.maxStack,addition.item.maxStack=20,20
result=P.Build({stacked,addition},{[2770]=17},{},{},{},{},cfg,false,nil,nil,{capacity=2,goal=1})
eq(result.bySlot["0:2"].keep,5,"incoming material fits in a partial bank stack")
eq(result.freeAfter,1,"topping up an existing stack uses no additional slot")
local supplied=character("Supplied crafter",74,0)
local expected=P.Demand({supplied},nil,{},time())[2589]
supplied.bank={at=time()-3600,items={{id=2589,count=expected}}}
eq(P.Demand({supplied},nil,{},time())[2589],0,"the crafter's recent bank covers demand even after leaving the bank")
supplied.bank.items[1].count=math.floor(expected/2)
supplied.bags.items[1].count=expected-supplied.bank.items[1].count
eq(P.Demand({supplied},nil,{},time())[2589],math.min(supplied.bank.items[1].count,supplied.bags.items[1].count),"separate observations do not double count moved stacks")
supplied.bank.at=time()
eq(P.Demand({supplied},nil,{},time())[2589],0,"paired bank and bag holdings both count")
local emptyBank={capacity=62,goal=0}
local excess=stock(20,1,false,9000)
local function excessPlan()
    return P.Build({excess},{},{},{lines={},"Incomplete unrelated alt"},{},{},cfg,false,{},{},emptyBank)
end
eq(excessPlan().rows[1].letter,"A","unneeded stack goes to auction even with 62 empty slots")
excess.quote={}
eq(excessPlan().rows[1].letter,"V","unneeded stack with no auction quote and a vendor price")
eq(excessPlan().freeAfter,62,"no desire to fill an empty bank")
local oldQuote=stock(20,1,true,90)
oldQuote.quote.age=30
local portion=P.Build({oldQuote},{[2770]=4},{},{},{},{},cfg).rows[1]
eq(portion.keep,4,"unknown replacement cost can still reserve the needed portion")
eq(portion.surplusAction,"Vendor","unneeded remainder with known vendor price has a sale action")
local player,banker="Player-42-1","Player-42-2"
local c=character(player,nil,0);c.faction="Alliance";c.realm="Realm"
local bank=character(banker,nil,0);bank.name="Banker";bank.faction="Alliance";bank.realm="Realm"
bank.bank={at=time(),items={{id=2770,count=20}}};bank.bags.items={}
local other=character("Player-42-3",50,0);other.faction="Horde";other.realm="Realm"
UnitGUID=function() return player end
UnitFactionGroup=function() return "Alliance" end
GetRealmName=function() return "Realm" end
AltSteward={db={},Characters=function() return {c,bank,other} end,Inventory=function(r,k) return r[k] end}
local orderByID={}
MailStewardOrderAPI={MaterialStatus=function() return {bankGUID=banker,reserved={[banker]=orderByID}} end,
    OpenOrders=function() return {} end}
BS.initialized=true;BS.char={ignored={},banked={}};BS.db=cfg
cfg.bankPlanTargets={[banker]={floors={[2770]=20}}}
local cost=26
BS.GetQuote=function() return {ah=cost,confidence=1,age=0,source="Auctionator"} end
local function sender()
    local row={item=item(2770,10,0,1),letter="B",verdict="Bank",bankKeep=true}
    BS.rows={row};BS.bySlot={["0:1"]=row};P.Refresh()
    return BS.bySlot["0:1"]
end
eq(sender().letter,"V","full designated bank changes sender B to vendor")
cost=9000
eq(sender().letter,"A","full bank changes sender B to auction")
eq(P.Lookup(0,1,2770,"wrong",10),nil,"badge refuses a reused slot")
cost=26
orderByID[2770]=35
eq(sender().letter,"B","orders consume capacity in bank")
orderByID[2770]=24
local partial=sender()
eq(partial.letter,"B","split stack retains its actionable reserve badge")
eq(partial.split and partial.bankUnits,4,"mixed stack carries exact bank allocation")
eq(partial.extra,6,"sale recommendation applies only to excess units")
eq(partial.reason:find("Bank 4",1,true)~=nil,true,"exact bank shortfall")
eq(P.provenance.path,"sender","sender path recorded")
orderByID[2770]=nil
bank.bank.at=1
eq(sender().letter,"B","stale bank cannot suppress a deposit")
eq(P.provenance.path,"none","sender's stale bank is visibly distinguished from plan advice")
eq(type(P.provenance.reason),"string","stale bank explains local decision")
bank.bank.at=time()
BS.char.banked[2770]=true
eq(sender().letter,"B","manual bank choice wins")
BS.char.banked={}
-- With a fresh physical snapshot, both characters use the same portfolio.
local originalDemand,originalQuote=P.Demand,BS.GetQuote
local tubeStack=stock(1,2,true,900)
tubeStack.item.id,tubeStack.item.vendor=4371,5
cfg.bankPlanTargets[banker]={bankAt=time(),capacity=2,goal=1,stock={[4371]=1},portfolio={tubeStack},floors={}}
P.Demand=function()
    return {[2770]=10,[4371]=1},{},{},{},{},{},{},{[2770]={[1]=10},[4371]={[3]=1}}
end
local vendorOffer
BS.GetQuote=function(i)
    return {ah=i.id==4371 and 900 or 30,age=0,confidence=1,vendorBuy=i.id==4371 and vendorOffer or nil}
end
eq(sender().letter,"V","sending alt accounts for the banker's more valuable third-step ingredient")
vendorOffer=6
eq(sender().letter,"B","sender follows economic reversal without revisiting the bank")
eq(P.Lookup(0,1,2770,"item:2770",10).letter,"B","sender badge agrees with the replanned deposit")
vendorOffer=nil
orderByID[2770]=10
eq(sender().letter,"B","new order outranks the cached competing material")
orderByID[2770]=nil
P.Demand,BS.GetQuote=originalDemand,originalQuote
do
    local peer=character("Player-42-external")
    peer.name,peer.realm,peer.faction="Artisan","Realm","Alliance"
    local otherPeer=character("Player-42-external-2")
    otherPeer.name,otherPeer.realm,otherPeer.faction="Crafter","Realm","Alliance"
    AltSteward.Characters=function() return {c,bank,peer,otherPeer} end
    local id=777707
    local originalBag,originalBank,originalConfig=bank.bags,bank.bank,cfg.bankPlanTargets[banker]
    bank.bags,bank.bank={at=time(),items={}},{at=time(),items={}}
    cfg.bankPlanTargets[banker]={}
    BS.QueueScan=function() end
    BS.IsAltBagExcluded=function() return false end
    local function objective(who,n)
        who.quests={at=time(),items={{id=77,title="A current request",objectives={
            {type="item",itemID=id,required=n}}}}}
    end
    objective(peer,7)
    local function stack(thing,n)
        local row={item=item(thing,n,0,1),letter="V",verdict="Vendor"}
        BS.rows={row};BS.bySlot={["0:1"]=row};P.Refresh()
        return BS.bySlot["0:1"]
    end
    local transfer=stack(id,5)
    eq(transfer.letter,"M","one confirmed material recipient on a non-banker")
    eq(transfer.altMaterial.name,"Artisan","recipient comes from the active demand")
    eq(BS.CanMailAltMaterial(transfer.item,transfer.altMaterial),true,"exact recipient and quantity revalidate")
    objective(otherPeer,4)
    eq(stack(id,5).letter,"B","shared demand stays centrally banked")
    eq(not BS.CanMailAltMaterial(transfer.item,transfer.altMaterial),true,"stale transfer is rejected before dispatch")
    otherPeer.quests={at=time(),items={}}
    local mixed=stack(id,10)
    eq(mixed.split and mixed.bankUnits,7,"oversized stack must be split before delivery")
    eq(mixed.altMaterial,nil,"mixed stack is never offered to the mailbox")
    BS.RecordMaterialDelivery(transfer.altMaterial)
    eq(stack(id,5).altMaterial,nil,"confirmed mail prevents repeat delivery from another stack")
    local pending=P.sender.requests[id][peer.guid]
    eq(pending.shortfall,2,"mail in transit reduces demand and stored units by the same quantity")
    eq(stack(id,2).letter,"M","can still send remaining recipient shortfall")
    peer.bags={at=time()+1,items={{id=id,count=5}}}
    eq(stack(id,2).letter,"M","received units are credited exactly once")
    peer.bags={at=time()+2,items={}}
    eq(stack(id,5).letter,"M","spent materials do not resurrect collected mail")
    peer.skills={{line=185,name="Cooking",rank=75,maximum=150}}
    peer.recipes={[185]={at=time(),items={}}}
    local scroll=stack(728,1)
    eq(scroll.altRecipe and scroll.altRecipe.name,"Artisan","direct recipe mail on non-banker")
    eq(BS.CanMailAltRecipe(scroll.item,scroll.altRecipe),true,"recipe handoff rechecks recipient on non-banker")
    peer.recipes[185].items={{id=2543}}
    eq(BS.CanMailAltRecipe(scroll.item,scroll.altRecipe),false,"already learned recipe never mailed")
    bank.bags,bank.bank,cfg.bankPlanTargets[banker]=originalBag,originalBank,originalConfig
    AltSteward.Characters=function() return {c,bank,other} end
end
cfg.bankPlanTargets[banker]={floors={[2770]=20}}
local id=player
UnitGUID=function() return banker end
BS.ReadItem=function(b,s) return item(2770,20,b,s) end
BANK_CONTAINER=-1
C_Container={GetContainerNumSlots=function(b) return b==-1 and 1 or 0 end}
P.atBank=true;BS.rows={};BS.bySlot={}
P.Refresh()
eq(P.plan.alts,2,"all matching faction characters including banker")
eq(#P.plan.rows,1,"live physical bank container")
eq(cfg.bankPlanTargets[banker].stock[2770],20,"bank snapshot shared across alts")
eq(P.Lookup(-1,1,2770,"item:2770",20).letter,"V","bank badge agrees with plan")
local unrecorded=character("Player-42-old",nil,0)
unrecorded.skillsAt,unrecorded.quests=nil,nil
unrecorded.faction,unrecorded.realm="Alliance","Realm"
c.quests=nil
AltSteward.Characters=function() return {bank,c,unrecorded} end
local function gearRow()
    local gear=item(12345,1,0,2)
    gear.gear,gear.equipLoc=true,"INVTYPE_CHEST"
    BS.rows={{item=gear,verdict="Vendor",letter="V"}}
    BS.bySlot={["0:2"]=BS.rows[1]}
    return BS.rows[1]
end
local gear=gearRow()
P.Refresh()
gear=BS.bySlot["0:2"]
eq(gear.letter,"V","incomplete roster and no upgrade evidence retain normal equipment appraisal")
eq(P.Lookup(0,2,12345,"item:12345",1).letter,gear.letter,"equipment badge agrees with review")
local recipient={name="Recipient",kind="equipment"}
local base={item=gear.item,count=1,verdict="Vendor",letter="V"}
local claim={kind="transfer",route="Send to alt",recipient=recipient,
    fields={altEquipmentUpgrade=recipient},reason="Confirmed equipment upgrade"}
gear=BS.ResolveStack(base,{claim})
BS.rows,BS.bySlot={gear},{["0:2"]=gear}
P.Refresh()
eq(P.Lookup(0,2,12345,"item:12345",1).letter,"M","confirmed alt equipment upgrade still wins")
eq(P.Lookup(0,2,12345,"item:12345",1).altEquipmentUpgrade.name,"Recipient","upgrade keeps its recipient")
BS.rows,BS.bySlot={},{}
AltSteward.Characters=function() return {c,bank,other} end
c.quests={items={},at=time()}
P.Refresh()
local buttons,fonts,windows={},{},{}
local function widget()
    local w={shown=true,text=""}
    function w:SetText(t) self.text=t end
    function w:GetText() return self.text end
    function w:SetScript(event,fn) self[event]=fn end
    function w:SetShown(show) self.shown=show end
    function w:Show() self.shown=true end
    function w:Hide() self.shown=false end
    function w:IsShown() return self.shown end
    function w:SetEnabled(v) self.enabled=v end
    function w:GetStringHeight() return 15 end
    return setmetatable(w,{__index=function() return function() end end})
end
CreateFrame=function() return widget() end
BS.BankWidgets={
    Window=function(name) local w=widget(); w.title=widget(); windows[name]=w; return w end,
    Text=function() local w=widget(); fonts[#fonts+1]=w; return w end,
    Button=function(parent,label,_,x,y,fn)
        local w=widget(); w.text=label; w.click=fn; buttons[label]=w; return w
    end,
}
BS.Scan=function() P.Refresh(); P.UpdateWindow() end
P.BankButton(true)
buttons["Bank Plan"].click()
local win=windows.BagStewardBankPlan
eq(win:IsShown(),true,"bank launcher opens plan")
local launch=buttons["Bank Plan"]
function launch:SetPoint(point,relative) self.anchor=relative end
local function bankView(visible)
    local v={visible=visible}
    function v:IsVisible() return self.visible end
    function v:HookScript(event,fn) self[event]=fn end
    return v
end
BankFrame=bankView(true)
local category,single=bankView(false),bankView(false)
local onRegistered
Baganator={API={Skins={
    GetAllFrames=function() return {{regionType="ButtonFrame",region=category,tags={"bank"}}} end,
    RegisterListener=function(fn) onRegistered=fn end,
}}}
P.atBank=true
P.BankButton(true)
eq(launch.anchor,BankFrame,"native bank fallback before Baganator shows")
category.visible=true
category:OnShow()
eq(launch.anchor,category,"late-opening category bank takes launcher")
P.BankButton(true)
eq(launch.anchor,category,"visible category bank preferred over Blizzard")
onRegistered({regionType="ButtonFrame",region=single,tags={"bank"}})
category.visible=false
single.visible=true
single:OnShow()
eq(launch.anchor,single,"single bank view takes launcher after switch")
P.atBank=false
P.BankButton(false)
single:OnShow()
eq(launch:IsShown(),false,"cached bank view cannot reopen launcher after close")
P.atBank=true
single.visible=false
for _,key in ipairs({"DaylightUIBank","EUI_BankFrame"}) do
    _G[key]=bankView(true)
    P.BankButton(true)
    eq(launch.anchor,_G[key],key.." hosts the plan")
    _G[key].visible=false
end
P.BankButton(true)
eq(launch.anchor,BankFrame,"ForeverForge using Blizzard bank gets native launcher")
eq(win.list[1].row.item.id,2770,"first visible bank item")
win.list[1]:OnClick()
win.floor:SetText("12"); win.save.click()
eq(P.Settings().floors[2770],12,"visible reserve updates model")
eq(win.list[1].row.keep,12,"reserve applied to bank")
buttons.Reset.click()
eq(P.Settings().floors[2770],nil,"visible reserve reset")
win.goal:SetText("5");buttons["Find slots"].click()
eq(win.status:GetText():find("1 after plan",1,true)~=nil,true,"slot goal reports achievable number")
win.mode.click()
eq(P.Settings().mode,"On","banker setting via UI")
win.mode.click()
eq(P.plan,nil,"disable removes plan")
win.mode.click()
eq(P.Active(),true,"auto restores designated banker")
win.scope.click()
eq(win.title:GetText(),"Family bank plan","banker can inspect family demand")
win.scope.click()
eq(win.title:GetText(),"Bank Plan","banker can return to physical stacks")
-- A sender opens their own bank with the designated banker's snapshot expired.
UnitGUID=function() return player end
UnitName=function() return "Traveler" end
local shared=cfg.bankPlanTargets[banker]
shared.bankAt=time()-10*86400
bank.bank.at=shared.bankAt
BS.ReadItem=function(b,s) if s==1 then return item(2770,8,b,s) end end
C_Container.GetContainerNumSlots=function(b) return b==-1 and 3 or 0 end
c.quests.items={{id=101,title="Ores",objectives={{type="item",itemID=2770,required=35}}}}
sender();BS.OpenBankPlan()
eq(P.Active(),false,"open bank leaves sender in Auto")
eq(P.sender,nil,"expired stock cannot fund transfers")
eq(win.title:GetText(),"Family bank plan","default to family on a sender")
eq(win.familyStatus:GetText():find("Banker",1,true)~=nil,true,"bank owner visible")
eq(win.familyStatus:GetText():find("10 days",1,true)~=nil,true,"stale age visible")
eq(win.list[1].row.id,2770,"outstanding need appears first")
eq(win.list[1].row.stock,20,"historical count excludes sender bank")
eq(win.list[1].row.need,25,"credit carried items once")
eq(win.list[1].row.short,nil,"do not infer current shortage from expired stock")
eq(win.save:IsShown(),false,"cannot change remote minimums")
win.list[1]:OnClick()
eq(win.detail:GetText():find("Quest",1,true)~=nil,true,"show who needs it and why")
eq(win.detail:GetText():find(c.name,1,true)~=nil,true,"name the requester")
win.scope.click()
c.quests.items={}
eq(win.status:GetText():find("Personal bank",1,true)~=nil,true,"identify personal bank")
eq(win.status:GetText():find("2 free now",1,true)~=nil,true,"measure open personal bank")
eq(P.StatusText():find("Banker",1,true)~=nil,true,"name stale banker")
eq(P.StatusText():find("10 days",1,true)~=nil,true,"explain bank age")
eq(win.detail:GetText():find("Open the bank on Banker",1,true)~=nil,true,"explain shared refresh in the panel")
BS.rows,BS.bySlot={},{}
BS.Scan()
eq(win.detail:GetText():find("10 days",1,true)~=nil,true,"bank status still available with empty bags")
eq(P.Lookup(-1,1,2770,"item:2770",8).item.count,8,"badge uses current bank slot")
eq(P.Lookup(-1,1,2770,"item:2770",20),nil,"ignore remote quantity")
eq(cfg.bankPlanTargets[player],nil,"no sender portfolio recorded")
eq(shared.stock[2770],20,"sender bank never overwrites banker inventory")
eq(shared.bankAt,time()-10*86400,"sender visit does not refresh remote bank")
eq(P.Settings().mode,"Auto","do not opt into banker duty")
eq(#P.personal.freeable,1,"open bank has one sale candidate")
P.Settings().floors[2770]=8
BS.Scan()
eq(#P.personal.freeable,0,"personal minimum applies")
eq(shared.floors[2770],nil,"personal minimum stays local")
P.Settings().floors[2770]=nil
shared.bankAt=time()
shared.floors[2770]=30
orderByID[2770]=30
sender();P.UpdateWindow()
eq(P.Lookup(0,1,2770,"item:2770",10).letter,"B","fresh banker still receives sender stock")
eq(P.Lookup(-1,1,2770,"item:2770",8).letter,"V","remote floor stays out of personal bank")
eq(win.detail:GetText():find("refresh shared stock",1,true),nil,"fresh stock needs no refresh")
win.scope.click()
eq(win.list[1].row.need,30,"older mail API and floor overlap")
eq(win.list[1].row.short,10,"share shortage excludes personal bank and proposed transfers")
eq(win.list[1].row.stock,20,"sender plan never inflates actual shared stock")
eq(win.list[1].row.carried,10,"show what this character is carrying")
P.atBank=false
BS.Scan()
eq(win.title:GetText(),"Family bank plan","family view works away from bank")
eq(win.scope:IsShown(),false,"no personal button away from bank")
local originalStatus=MailStewardOrderAPI.MaterialStatus
MailStewardOrderAPI.MaterialStatus=function()
    return {bankGUID=banker,ordersBySupplier={[banker]={{fulfiller=true,requesterGUID=player,
        requester="Traveler",remaining=36,itemID=2770}}},reserved={[banker]={[2770]=36}}}
end
bank.bank.items[1].link="|Hitem:2770|h[Copper Ore]|h"
BS.rows,BS.bySlot={},{}
BS.Scan()
eq(win.list[1].row.need,36,"do not double count named orders and bank minimum")
eq(win.list[1].row.short,16,"family info without carried items")
eq(win.list[1].row.name,"Copper Ore","use saved item links with a cold cache")
win.list[1]:OnClick()
eq(win.detail:GetText():find("Mail order",1,true)~=nil,true,"order appears in the breakdown")
for n=1,9 do shared.stock[90000+n]=n end
BS.Scan()
eq(win.pages:GetText(),"1 / 2","family report includes stocked items without a target")
win.next.click()
eq(win.pages:GetText(),"2 / 2","family pagination")
win.list[1]:OnClick()
eq(win.detail:GetText():find("No recorded demand",1,true)~=nil,true,"stock only is informational")
win.prev.click()
MailStewardOrderAPI.MaterialStatus=originalStatus
local last=bank.bank
bank.bank=nil;shared.bankAt=nil;shared.stock=nil
BS.Scan()
eq(win.list[1].row.stock,nil,"never visited does not mean empty")
eq(win.list[1].row.short,nil,"no shortage without stock")
bank.bank=last
eq(P.Lookup(-1,1,2770,"item:2770",8),nil,"clear personal slots on close")
eq(win.switch.enabled,false,"no free-slot planning against a closed personal bank")
P.atBank=true
MailStewardOrderAPI=nil
AltSteward=nil
BS.Scan()
eq(P.personal.freeNow,2,"standalone open bank needs no roster or mail addon")
eq(win.detail:GetText():find("Bank alt",1,true),nil,"do not claim a shared banker without a roster")
P.SetMode("Off");BS.Scan()
eq(P.personal,nil,"respect opt out")
print("Passed "..tests.." bank planning checks.")
