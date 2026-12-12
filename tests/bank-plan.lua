BS = {}
time = function() return 1000000 end
CreateFrame = function()
    return { RegisterEvent = function() end, SetScript = function() end }
end
for _, file in ipairs({"Engine", "BankRecipeRanks", "BankPlan", "BankPlanHost", "BankPlanUI"}) do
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
local orders={{fulfiller=true,requester="A",requesterGUID="A",itemID=2589,remaining=30}}
local need,why,gaps=P.Demand(roster,orders,{},time())
eq(need[2589],126,"three trained First Aid alts, less cloth in their bags")
eq(#gaps,0,"untrained character adds no speculative demand")
orders[1].remaining=50
eq(P.Demand(roster,orders,{},time())[2589],136,"only order excess adds demand")
local function item(id,n,bag,slot)
    return {id=id,count=n,name="Item "..id,bag=bag,slot=slot,link="item:"..id,loaded=true,
        bound=false,quality=1,vendor=25,equipLoc="",classID=7}
end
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
eq(#plan.freeable,1,"only an entire bank slot counts")
eq(plan.bySlot["0:1"].letter,"V","carried surplus vendor")
local a=P.Build({stock(10,1,true,9000)},{},{},{},{},{},cfg)
eq(a.rows[1].letter,"A","auction premium")
eq(a.rows[1].ah>a.rows[1].vendor,true,"net beats vendor")
local stale=stock(10,1,true,9000);stale.quote.age=30
eq(P.Build({stale},{},{},{},{},{},cfg).rows[1].letter,"?","stale price review")
eq(P.Build({stock(10,1,true,26)},{},{},{"Missing"},{},{},cfg).rows[1].letter,"?","missing roster")
local unrelated={lines={[197]=true},"Tailoring recipes"}
eq(P.Build({stock(10,1,true,26)},{},{},unrelated,{},{},cfg).rows[1].letter,"V","unrelated missing recipe book")
eq(P.Build({stock(10,1,true,26)},{},{},{},{},{[2770]=5},cfg).rows[1].keep,5,"custom reserve")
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
    return row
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
eq(partial.verdict,"Review","mixed stack stays out of automatic mail")
eq(partial.reason:find("bank 4",1,true)~=nil,true,"exact bank shortfall")
orderByID[2770]=nil
bank.bank.at=1
eq(sender().letter,"B","stale bank cannot suppress a deposit")
bank.bank.at=time()
BS.char.banked[2770]=true
eq(sender().letter,"B","manual bank choice wins")
BS.char.banked={}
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
    Window=function(name) local w=widget(); windows[name]=w; return w end,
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
eq(win.list[1].row.item.id,2770,"first visible bank item")
win.list[1]:OnClick()
win.floor:SetText("12"); win.save.click()
eq(P.Settings().floors[2770],12,"visible reserve updates model")
eq(win.list[1].row.keep,12,"reserve applied to bank")
buttons.Reset.click()
eq(P.Settings().floors[2770],nil,"visible reserve reset")
win.goal:SetText("5");buttons["Find slots"].click()
eq(win.status:GetText():find("1 of 5",1,true)~=nil,true,"slot goal reports achievable number")
win.mode.click()
eq(P.Settings().mode,"On","banker setting via UI")
win.mode.click()
eq(P.plan,nil,"disable removes plan")
win.mode.click()
eq(P.Active(),true,"auto restores designated banker")
print("Passed "..tests.." bank planning checks.")
