local source = assert(arg[1], "pass the Bag Steward directory")
local bs = {}
local noop = function() end
local player = "Player-42-1"
local peer = "Player-42-2"
local owner, artisan
time = function() return 1000000 end
UnitGUID = function() return player end
UnitName = function() return "Keeper" end
UnitLevel = function() return 25 end
UnitFactionGroup = function() return "Alliance" end
GetRealmName = function() return "Fixture" end
GetMoney = function() return 200000 end
InCombatLockdown = function() return false end
CursorHasItem = function() return false end
CreateFrame = function() return {RegisterEvent=noop, SetScript=function(self,k,f) self[k]=f end} end
StaticPopupDialogs, SlashCmdList = {}, {}
local tooltipHook
GameTooltip={SetBagItem=noop}
hooksecurefunc=function(t,k,f)
    if t==GameTooltip and k=="SetBagItem" then tooltipHook=f end
end
for _,name in ipairs({"Engine","QuestNeeds","Providers","Supplies","Bank","Core","Integrations",
    "BankRecipeRanks","BankPlan","BankPlanHost","BankPlanUI","PlanDetails","UI"}) do
    assert(loadfile(source.."/"..name..".lua"))("BagSteward", bs)
end

local function eq(actual, expected, label)
    assert(actual == expected, label..": expected "..tostring(expected)..", got "..tostring(actual))
end
local function actor(guid, name)
    return {guid=guid, name=name, realm="Fixture", faction="Alliance", skills={}, recipes={}, skillsAt=time(),
        quests={at=time(),items={}}, bank={at=time(),items={}}, bags={at=time(),items={}}}
end
owner, artisan = actor(player, "Keeper"), actor(peer, "Artisan")
AltSteward = {db={}, Characters=function() return {owner,artisan} end, Inventory=function(c,k) return c[k] end}

local orders, reservations, prices = {}, {}, {}
MailStewardOrderAPI = {MaterialStatus=function() return {bankGUID=player} end,
    OpenOrders=function() return orders end}
ProfessionStewardAPI = {GetMaterialReservations=function() return reservations end}
bs.GetQuote = function(i) return {vendorBuy=prices[i.id]} end
local facts, carried, bankSlots = {}, {}, 2
ItemTreeAPI = {version=1, GetItemFacts=function(id) return facts[id] or {known=true,keep={tags={"vendor"}}} end}
Auctionator = {} -- Make the test quotes available through the normal provider adapter.
local function item(id, count, slot)
    return {id=id, bag=0, slot=slot, count=count, name="Material "..id, link="item:"..id,
        guid="g"..id.."-"..slot, quality=1, loaded=true, bound=false, equipLoc="", classID=7,
        subClassID=0, maxStack=20, vendor=10, requiredLevel=1, revision=0}
end
local function size(bag)
    if bag == -1 then return bankSlots end
    return bag == 0 and 12 or 0
end
C_Container = {GetContainerNumSlots=size, GetContainerNumFreeSlots=function(bag)
    return bag==0 and 12-#carried or size(bag),0 end}
C_QuestLog = {GetNumQuestLogEntries=function() return 0 end}
C_Container.GetContainerItemInfo = function(bag,slot)
    local i=bag==0 and carried[slot]
    if i then return {itemID=i.id,stackCount=i.count,hyperlink=i.link,isBound=i.bound,quality=i.quality} end
end
C_Item = {GetItemInfo=function(link)
    for _,i in ipairs(carried) do
        if i.link==link then
            return i.name,i.link,i.quality,1,i.requiredLevel,"Trade Goods","Material",i.maxStack,
                i.equipLoc,1,i.vendor,i.classID,i.subClassID,0
        end
    end
end, GetItemGUID=function(loc) return carried[loc.slot].guid end}
ItemLocation = {CreateFromBagAndSlot=function(_,bag,slot) return {bag=bag,slot=slot} end}
local questObjective
C_QuestLog.GetNumQuestLogEntries=function() return questObjective and 1 or 0 end
C_QuestLog.GetInfo=function() return {questID=512,title="An active collection request"} end
C_QuestLog.GetQuestObjectives=function() return {questObjective} end
bs.db, bs.char = bs.Copy(bs.defaults), {banked={},ignored={},releasedKeeps={},releasedQuestKeeps={}}
bs.initialized, bs.atVendor = true, true
local p = bs.BankPlanner
p.atBank = true
p.Settings().slots = 0

local paint, painted
Baganator = {API={RegisterCornerWidget=function(_,_,callback) paint=callback end}}
bs.RegisterBaganator()
local function compareViews(i)
    local row, allocation = bs.Decision(i.bag,i.slot,i.id,i.link,i.count,i.guid)
    assert(row and row == allocation and row == bs.bySlot[i.bag..":"..i.slot],
        "the bag, planner and slot lookup must publish the identical allocation")
    local mark, split = bs.BadgeLetter(nil,{itemID=i.id,hyperlink=i.link,stackCount=i.count},i.bag,i.slot,true)
    eq(mark, row.letter, "Daylight badge")
    eq(not not split, not not row.split, "Daylight split marker")
    assert(paint({label={SetText=function(_,t) painted=t end}}, {itemID=i.id,itemLink=i.link,
        stackCount=i.count,itemLocation={bagID=i.bag,slotIndex=i.slot}}))
    eq(painted,bs.BadgeText(row),"Baganator badge")
    return row
end
-- Baganator gets its display link from Syndicator's cache and its GUID from
-- the live slot. A level-up can change the link without changing the stack.
do
    local reagent = item(2835,20,1)
    local sibling = item(2835,2,2)
    local staleLink = "|cnIQ1:|Hitem:2835::::::::16:1489:::::::::|h[Rough Stone]|h|r"
    reagent.link = staleLink:gsub(":16:",":17:")
    reagent.bag, sibling.link = 5, reagent.link
    local previousEnum, slots, read, guid = Enum, C_Container.GetContainerNumSlots,
        C_Container.GetContainerItemInfo, C_Item.GetItemGUID
    Enum = {BagIndex={ReagentBag=5}}
    carried = {reagent, sibling}
    C_Container.GetContainerNumSlots = function(bag) return bag==5 and 1 or slots(bag) end
    C_Container.GetContainerItemInfo = function(bag,slot)
        local i = bag==5 and slot==1 and reagent or bag==0 and slot==2 and sibling
        if i then return {itemID=i.id,stackCount=i.count,hyperlink=i.link,isBound=false} end
    end
    C_Item.GetItemGUID = function(loc)
        return (loc.bagID or loc.bag)==5 and reagent.guid or sibling.guid
    end
    bs.Scan()
    local row=assert(bs.Decision(5,1,reagent.id,reagent.link,20,reagent.guid))
    local frame={label={SetText=function(_,t) painted=t end}}
    local details={itemID=reagent.id,itemLink=staleLink,itemCount=22,guid=reagent.guid,
        itemLocation={bagID=5,slotIndex=1}}
    assert(paint(frame,details),"cached display link and grouped count must not hide the mining-pack badge")
    eq(painted,bs.BadgeText(row),"the visible physical stack supplies its badge")
    assert(bs.Decision(0,2,sibling.id,sibling.link,2,sibling.guid),"same item in a second bag")
    details.guid=sibling.guid
    assert(not paint(frame,details),"a different physical stack cannot inherit the badge")
    details.guid=reagent.guid
    reagent.count=19
    assert(not paint(frame,details),"a changed quantity must wait for a new appraisal")
    reagent.count=20
    details.guid=nil
    assert(not paint(frame,details),"unverified cached link and count must not match by ID alone")
    Enum,C_Container.GetContainerNumSlots,C_Container.GetContainerItemInfo,C_Item.GetItemGUID=previousEnum,slots,read,guid
    carried={}
end
-- The broker and both bag displays consume a real scan of the shaman spell tools.
do
    bs.broker = {}
    for slot, id in ipairs({5175, 5176, 5177, 5178}) do
        carried[slot] = item(id, 1, slot)
        bs.char.releasedKeeps[id] = true
    end
    bs.Scan()
    eq(bs.broker.text, "All kept", "totems alone never become broker advice")
    for _, i in ipairs(carried) do
        eq(bs.Decision(i.bag,i.slot,i.id).localKeep, 1, "protect the spell tool")
        eq(bs.BadgeLetter(nil,{itemID=i.id},i.bag,i.slot,true), nil, "no Daylight totem badge")
        eq(paint({}, {itemID=i.id,itemLocation={bagID=i.bag,slotIndex=i.slot}}), false, "no Baganator totem badge")
        bs.char.releasedKeeps[i.id] = nil
    end
    carried[5] = item(881051,1,5)
    bs.Scan()
    eq(#bs.ranked, 1, "only the ordinary stack can free space")
    eq(bs.ranked[1].item.id, 881051, "ordinary item still eligible")
    assert(bs.broker.text:find(carried[5].name,1,true), "broker must name the eligible stack")
    bs.broker, carried = nil, {}
end
local mail
if arg[2] then
    mail = {Config={}, Valuation={HardKeep=function() return false end,K={notWorth="notWorth"}},
        Characters={CleanSpaces=function(s) return s end}}
    mail.On = noop
    mail.Util = {Call=noop,Signal=function() return {Add=noop,Fire=noop} end}
    assert(loadfile(arg[2].."/Engine/Bags.lua"))("DaylightOutgoingMail",mail)
    assert(loadfile(arg[2].."/StewardBridge.lua"))("DaylightOutgoingMail",mail)
    mail.PrepareStewardMail()
end
local function mailPart(i, row)
    local slot={bag=i.bag,slot=i.slot,count=i.count,itemGUID=i.guid}
    local group={itemID=i.id,link=i.link,count=i.count,stacks=1,bound=false,slots={slot}}
    local part=mail.StewardMailGroups({group})[1]
    local current = bs.Decision(i.bag,i.slot,i.id,i.link,i.count,i.guid)
    eq(current.letter,row.letter,"rechecking an unchanged physical stack keeps its recommendation")
    eq(part.sharedRows[1],current,"mail groups must share the latest published physical decision")
    slot.itemGUID="replaced-physical-stack"
    local reused=mail.StewardMailGroups({group})[1]
    eq(reused.sharedRows[1].verdict,"Review","a reused slot must not inherit the former decision")
    slot.itemGUID=i.guid
    return part
end
local function routes(row)
    local counts, total = {}, 0
    for _,part in ipairs(assert(row.allocations,"expected a resolved physical stack")) do
        assert(part.units>0 and part.units==math.floor(part.units))
        counts[part.route] = (counts[part.route] or 0) + part.units
        total = total + part.units
    end
    eq(total,row.item.count,"route quantities exhaust exactly this stack")
    return counts
end

-- A profession match alone must not consume the whole sender stack before
-- a shared forecast can be considered. Exercise the real scan and planner.
do
    local id=2840
    local demand,status,quote=p.Demand,MailStewardOrderAPI.MaterialStatus,bs.GetQuote
    local bank=actor("Player-42-3","Banker")
    local roster=AltSteward.Characters
    local other=actor("Player-42-4","Smith")
    AltSteward.Characters=function() return {owner,artisan,other,bank} end
    MailStewardOrderAPI.MaterialStatus=function() return {bankGUID=bank.guid} end
    p.atBank=false
    local stack=item(id,10,1)
    stack.name="Copper Bar"
    carried={stack}
    bs.GetQuote=function()return {ah=172,source="TSM DBRecent",confidence=.8}end
    local hint={known=true,keep={byUse=true,marked=true,why={kind="trade",profession="Mining",skill=186}},
        uses={reagentSkills={186},current=1}}
    facts[id]=hint
    local own=0
    p.Demand=function()
        local requests={[peer]={name="Artisan",source="Estimated route",need=11,have=0,shortfall=11},
            [other.guid]={name="Smith",source="Estimated route",need=27,have=0,shortfall=27}}
        return {[id]=38},{},{"Unrelated cooking records"},{},{[player]={[id]=own}},{},{},
            {[id]={[1]=38}},{},{[id]=requests}
    end
    local function scan() bs.Scan();return compareViews(stack) end
    local r=scan()
    eq(r.letter,"B","a possible future Mining use yields to estimated family demand")
    eq(r.bankUnits,10,"all ten copper bars go to the banker")
    if mail then
        local delivery=mail.StewardMailDecision(mailPart(stack,r),{},{})
        eq(delivery.route,"bank","Mail Steward routes the whole unreserved stack to the banker")
    end
    local text=bs.DetailText(r)
    assert(r.reason:find("Banker",1,true) and r.reason:find("38",1,true),r.reason)
    assert(text:find(r.reason,1,true)<text:find("Artisan",1,true))
    assert(text:find("Artisan · short 11 · Estimated route",1,true))
    assert(text:find("Smith · short 27 · Estimated route",1,true))
    local full=p.DecisionText(r,true)
    assert(full:find("needs 11, has 0, short 11",1,true) and full:find("Unrelated cooking records",1,true))
    assert(not text:find("Unrelated cooking records",1,true) and not text:find("→",1,true))
    own=4
    r=scan()
    eq(r.localKeep,4,"the sender's recorded need is credited first")
    eq(r.bankUnits,6,"only surplus bars go to the bank")
    if mail then
        local mixed=mail.StewardMailDecision(mailPart(stack,r),{},{})
        eq(mixed.action,"keep","Mail Steward does not send the reserved portion")
    end
    own=0
    bs.char.ignored[id]=true
    eq(scan().localKeep,10,"manual Keep still wins")
    bs.char.ignored[id]=nil
    reservations[id]={quantity=3,project="Assembly"}
    r=scan()
    eq(r.localKeep,3,"active project reserve")
    eq(r.bankUnits,7,"the rest can supply the bank")
    reservations[id]=nil
    hint.route={needed=true,need=6}
    eq(scan().localKeep,6,"quantified training need survives")
    hint.route=nil
    hint.keep.always=true
    eq(scan().localKeep,10,"explicit ItemTree Keep survives")
    hint.keep.always=nil
    bank.bank.items={{id=id,count=34}}
    eq(scan().bankUnits,4,"existing stock limits the award")
    bank.bank.items={{id=id,count=38}}
    eq(scan().bankUnits,0,"covered demand cannot trigger a bank award")
    bank.bank.at=1
    bs.Scan()
    eq(bs.rows[1].letter,"K","no family override from stale inventory")
    assert(bs.DetailText(bs.rows[1]):find("Banker's bank was last seen",1,true))
    p.atBank=true
    facts[id],carried=nil,{}
    AltSteward.Characters,MailStewardOrderAPI.MaterialStatus,p.Demand,bs.GetQuote=roster,status,demand,quote
end

-- Both boots beat the worn pair, even though one is bound and the other's
-- auction data is stale. Use the live scale rather than the recipient pool.
do
    local oldQuote,oldLevel,oldBroker,oldPoise,oldTree=bs.GetQuote,UnitLevel,bs.broker,Poise,ItemTreeAPI
    local function boot(id,name,slot,bound,price)
        local t=item(id,1,slot)
        t.classID,t.subClassID,t.equipLoc,t.quality,t.maxStack=4,3,"INVTYPE_FEET",2,1
        t.name,t.bound,t.vendor=name,bound,price
        return t
    end
    local a=boot(3302,"Brackwater Boots",1,false,319)
    local b=boot(281285,"Finscale Soles",2,true,141)
    local junk=boot(2650,"Flimsy Chain Boots",3,false,501)
    UnitLevel=function() return 10 end
    carried={a,b,junk}
    bs.broker={}
    bs.GetQuote=function(i) return i.id==3302 and {ah=410,source="Auctionator",age=15,confidence=1} or {} end
    local worn=3469
    local scale={name="Retribution"}
    local function verdict(_,link,s)
        assert(s==scale)
        local gain=worn==3469 and ({[a.link]=62,[b.link]=101})[link]
        return {slot=8,usable=true,upgrade=not not gain,gain=gain}
    end
    Poise={ready=true,Scales={Main=function() return scale end},Upgrades={Check=verdict}}
    bs.Scan()
    for index,t in ipairs({a,b}) do
        local row=compareViews(t)
        eq(routes(row).Keep,1,"usable equipment upgrade")
        eq(row.letter,"K","wearable gear badge")
        assert(row.reason:find("Poise",1,true) and row.reason:find(index==1 and "+62%" or "+101%",1,true))
        local detail=bs.ProviderDetail(row)
        assert(not detail:find("Reliable cash",1,true))
        if index==1 then assert(detail:find("15 days",1,true) and row.appraisal.quoteStale,detail) end
        local lines={}
        tooltipHook({AddLine=function(_,v) lines[#lines+1]=v end,Show=noop},0,index)
        assert(lines[1]:find("Keep",1,true) and lines[2]==row.reason,table.concat(lines," / "))
        assert(bs.ValidateTarget(row.item,true),"manual vendor action remains available")
    end
    assert(bs.broker.text:find(junk.name,1,true),"ordinary stack ahead of both cheaper upgrades")
    bs.filter="Vendor"
    eq(#bs.VisibleRows(),1,"only ordinary boots in vendor review")
    eq(bs.VisibleRows()[1].item.id,junk.id,"vendor review identity")
    bs.filter="Keep"
    eq(#bs.VisibleRows(),2,"both upgrades in Keep review")
    bs.filter=nil
    local offer={kind="equipment",itemID=a.id,guid=peer,name=artisan.name,slot=8,
        at=time(),gain=.5,reason="Improves stats",signature="boots"}
    AltSteward.EquipmentUpgradeRecipients=function() return {artisan} end
    AltSteward.EquipmentUpgradeSlots=function(link) return link==a.link and {offer} or {} end
    bs.Scan()
    eq(compareViews(a).letter,"K","wearer's upgrade before automatic alt offer")
    if mail then mailPart(a,compareViews(a)) end
    worn=b.id
    bs.Scan()
    eq(compareViews(a).letter,"M","offer to alt once no longer an upgrade")
    AltSteward.EquipmentUpgradeRecipients,AltSteward.EquipmentUpgradeSlots=nil,nil
    worn=3469
    bs.char.releasedKeeps[a.id]=true
    bs.Scan()
    eq(compareViews(a).letter,"V","player override")
    bs.char.releasedKeeps[a.id]=nil
    ItemTreeAPI=nil
    bs.Scan()
    eq(compareViews(a).letter,"K","independent of ItemTree")
    bs.db.keepGear=false
    bs.Scan()
    eq(compareViews(a).letter,"V","upgrade rule off")
    bs.db.keepGear=true
    local oldTimer=C_Timer
    C_Timer={After=function(_,fn) fn() end}
    local refresh
    Poise.On=function(_,key,fn) if key=="REFRESH" then refresh=fn end end
    bs.ConnectEvaluator()
    refresh()
    eq(compareViews(a).letter,"K","Poise refresh after rule re-enabled")
    worn=b.id
    bs.events:OnEvent("PLAYER_EQUIPMENT_CHANGED",8,true)
    C_Timer=oldTimer
    eq(compareViews(a).letter,"V","equipment changed")
    worn=3469
    Poise.Upgrades.Check=function() return {usable=false,upgrade=true,later=20} end
    bs.Scan()
    eq(compareViews(b).letter,"V","future upgrade")
    Poise.Upgrades.Check=function() error("unavailable") end
    bs.Scan()
    eq(compareViews(b).letter,"V","unavailable provider")
    Poise=nil
    ItemTreeAPI=oldTree
    facts[b.id]={known=true,keep={gear={upgrade=true}}}
    bs.Scan()
    eq(compareViews(b).letter,"K","ItemTree fallback")
    facts[b.id]=nil
    bs.GetQuote,UnitLevel,bs.broker,Poise=oldQuote,oldLevel,oldBroker,oldPoise
    carried={}
    print("Current character gear, badges, tooltip, broker and manual sale checks passed.")
end

-- The catalogue's quest quantity is independent of another crafter's demand.
do
    local oldLevel,oldRXP=UnitLevel,bs.GetRXP
    UnitLevel=function() return 15 end
    local ingredient=3172
    carried={item(ingredient,10,1)}
    carried[1].vendor=18
    facts[ingredient]={known=true,price={copper=17,source="Auctionator"},keep={marked=true,tags={"keep"},need=3},
        quests={needs={418},keepUpTo=3}}
    ProfessionStewardAPI.GetMaterialDemand=function(guid)
        if guid==peer then return {version=1,at=time(),projects={{name="Cooking",stages={
            {recipe="Blood Sausage",materials={[ingredient]={need=1}}}
        }}}} end
    end
    bs.Scan()
    local result=compareViews(carried[1])
    eq(result.localKeep,0,"untracked catalogue quest")
    eq(result.bankUnits,1,"bank only the other project's shortfall")
    eq(result.extra,9,"remaining surplus")
    local lines={}
    local tip={AddLine=function(_,line) lines[#lines+1]=line end,Show=noop}
    tooltipHook(tip,0,1)
    assert(lines[1]:find("Bank 1",1,true) and lines[1]:find("Vendor 9",1,true),lines[1])
    eq(lines[2],"Artisan needs 1 for Blood Sausage","explain the split")
    carried[1].count=9
    tooltipHook(tip,0,1)
    eq(#lines,2,"stale split must disappear")
    carried[1].count=10
    local originalGuid=C_Item.GetItemGUID
    C_Item.GetItemGUID=function() return "different stack" end
    tooltipHook(tip,0,1)
    eq(#lines,2,"same item and count in a reused slot")
    C_Item.GetItemGUID=originalGuid
    local cached=bs.bySlot["0:1"]
    bs.bySlot["0:1"]={item=carried[1],verdict="Keep",reason="Best bandage",loss=140,ignored=true}
    tooltipHook(tip,0,1)
    assert(lines[3]:find("Always keep",1,true) and lines[3]:find("1s 40c",1,true) and lines[4]=="Best bandage","one stack tooltip shows action, value and reason")
    bs.db.showBagAdvice=false
    tooltipHook(tip,0,1)
    eq(#lines,4,"optional tooltip hidden")
    bs.db.showBagAdvice=true
    bs.bySlot["0:1"]=cached
    -- Synthetic low-level guide quest, independent of the recipe above.
    local step={elements={{tag="collect",questId=12345,id=ingredient,qty=3}}}
    local level=5
    LibQuestieDB={RequireContract=function() return true end,Quest={Get=function(_,key)
        if key=="questLevel" then return level end
    end}}
    bs.GetRXP=function() return {currentGuide={steps={step,{}}},GetGuideProgress=function()return 2 end} end
    bs.RebuildQuestNeeds()
    assert(not bs.GetQuestUse(carried[1]),"old unaccepted guide step at level 15")
    local savedInfo=C_QuestLog.GetInfo
    C_QuestLog.GetInfo=function()return {questID=12345,title="Old quest"} end
    questObjective={type="item",itemID=ingredient,numRequired=3}
    bs.RebuildQuestNeeds()
    eq(bs.GetQuestUse(carried[1]).required,3,"accepted low-level quest is protected once")
    questObjective,C_QuestLog.GetInfo=nil,savedInfo
    step.active=true
    bs.RebuildQuestNeeds()
    eq(bs.GetQuestUse(carried[1]).required,3,"active gather survives")
    step.active=false
    level=6
    bs.RebuildQuestNeeds()
    eq(bs.GetQuestUse(carried[1]).required,3,"below cutoff")
    level=5
    bs.GetRXP=oldRXP
    local goal={questid=12345,action="get",targetid=ingredient,count=3,IsVisible=function()return true end}
    ZygorGuidesViewer={CurrentStepNum=1,CurrentGuide={fully_parsed=true,steps={{},
        {AreRequirementsMet=function()return true end,goals={goal}}}}}
    bs.RebuildQuestNeeds()
    assert(not bs.GetQuestUse(carried[1]),"passive outlevelled Zygor step")
    ZygorGuidesViewer.CurrentStepNum=2
    bs.RebuildQuestNeeds()
    eq(bs.GetQuestUse(carried[1]).required,3,"current Zygor step")
    ZygorGuidesViewer,LibQuestieDB,ProfessionStewardAPI.GetMaterialDemand=nil,nil,nil
    facts[ingredient],carried,UnitLevel=nil,{},oldLevel
    bs.RebuildQuestNeeds()
end

-- One physical stack supplies two different characters. Neither the local
-- crafting reservation nor the banker's explicit order may erase the other.
do
    local reagent=881041
    carried={item(reagent,20,1),item(reagent,20,2),item(reagent,19,3),item(reagent,3,4)}
    facts[reagent]={known=true,route={needed=true,need=41},keep={byUse=true,tags={"keep"}}}
    reservations[reagent]={quantity=6,project="Assembly"}
    bs.Scan()
    local held,sale=0,0
    for _,i in ipairs(carried) do
        local counts=routes(compareViews(i))
        held=held+(counts.Keep or 0)
        sale=sale+(counts.Vendor or 0)
    end
    eq(held,41,"one material estimate for all four stacks, including active project units")
    eq(sale,21,"surplus follows ordinary appraisal")
    facts[reagent].keep.upToParts={route=41,crates=40}
    bs.Scan()
    local total=0
    for _,i in ipairs(carried) do total=total+compareViews(i).localKeep end
    eq(total,62,"an independent carried crate makes all 62 useful")
    reservations[reagent],facts[reagent]=nil,nil
end

local id = 881019
carried = {item(id,17,1)}
reservations[id] = {quantity=6,project="Jeweler's project"}
orders = {{fulfiller=true,requesterGUID=peer,requester="Artisan",itemID=id,remaining=7}}
bs.Scan()
local row = compareViews(carried[1])
local n = routes(row)
eq(n.Keep,6,"stock reserved for the local active project")
eq(n.Bank,7,"stock owed for another character's explicit order")
eq(n.Vendor,4,"independent sale quantity after both commitments")
eq(row.split,true,"mixed stack gets a split marker")
assert(bs.ValidateTarget(carried[1],true),"allocations do not veto selling a chosen whole stack")
if mail then
    local recommendation = mail.StewardMailDecision(mailPart(carried[1],row),{}, {})
    eq(recommendation.action,"keep","mailbox holds mixed stack until split")
end

-- A shortage must fund the explicit order first even when the local
-- profession API already reserved more units than can remain in the stack.
carried = {item(id,9,1)}
bs.Scan()
local scarce = routes(compareViews(carried[1]))
eq(scarce.Bank,7,"open order outranks the current project under scarcity")
eq(scarce.Keep,2,"current project uses only what remains after the order")
eq(scarce.Vendor,nil,"no sale while commitments exceed stock")

-- The same requirements across differently sized physical stacks must not be
-- duplicated. They still share a total of six personal and seven ordered units.
carried = {item(id,8,1),item(id,9,2)}
bs.Scan()
local all = {}
for _,i in ipairs(carried) do
    for action,allocated in pairs(routes(compareViews(i))) do
        all[action] = (all[action] or 0) + allocated
    end
end
eq(all.Keep,6,"local project across two stacks")
eq(all.Bank,7,"one order across two stacks")
eq(all.Vendor,4,"sale surplus across two stacks")

-- Neither of two ten-unit stacks is individually indispensable for an
-- eight-unit quest. The actual quest-log adapter must still reserve eight
-- units once, then find seven independent units for the active profession.
orders = {}
reservations[id] = {quantity=7,project="Another craft"}
carried = {item(id,10,1),item(id,10,2)}
questObjective = {type="item",itemID=id,numRequired=8,text="Material: 0/8"}
bs.Scan()
local protected, quest, project, surplus = 0, 0, 0, 0
for _,i in ipairs(carried) do
    local decision=compareViews(i)
    local counts=routes(decision)
    protected=protected+(counts.Keep or 0)
    surplus=surplus+(counts.Vendor or 0)
    for _,part in ipairs(decision.allocations) do
        if part.claim and part.claim.kind=="quest" then quest=quest+part.units end
        if part.claim and part.claim.kind=="project" then project=project+part.units end
    end
end
eq(quest,8,"quest log bill counts once across duplicate stacks")
eq(project,7,"project reserve does not reuse quest stock")
eq(protected,15,"separate commitments need separate units")
eq(surplus,5,"only the uncovered surplus remains for sale")
questObjective=nil

-- With one confirmed recipient and no order, use the same result for the
-- badge and the mailbox, and validate the recipient and physical quantity.
orders, reservations = {}, {}
carried = {item(id,7,1)}
artisan.quests.items = {{id=73,title="Workshop request", objectives={{type="item",itemID=id,required=7}}}}
bs.Scan()
row = compareViews(carried[1])
eq(row.letter,"M","new recipient replaces former reserve without a stale badge")
eq(row.altMaterial.name,"Artisan","confirmed recipient")
if mail then
    local part = mailPart(carried[1],row)
    part.result = mail.StewardMailDecision(part,{}, {})
    eq(part.result.action,"mail","mailbox allows a whole-stack transfer")
    eq(part.result.to,"Artisan","mailbox selects the planner's recipient")
    local stack={item=part,itemID=id,link=part.link,count=part.count,slot=1,bag=0}
    assert(mail.ValidateAltMaterial(stack,"Artisan",false),"confirmed transfer failed to revalidate")
    assert(not mail.ValidateAltMaterial(stack,"Keeper",false),"wrong recipient passed")
    carried[1].count=8
    assert(not mail.ValidateAltMaterial(stack,"Artisan",false),"changed physical stack passed")
end
artisan.quests.items={}

-- Casting stock is independent of item prices, classes and recipe data.
do
    local function book(id) return {at=time(),items={{id=id}}} end
    local known=20484
    local prior=C_SpellBook
    C_SpellBook={IsSpellKnown=function(id) return id==known end}
    carried={item(17034,1,1)}
    bs.Scan()
    local seed=compareViews(carried[1])
    eq(seed.letter,"K","known Rebirth reserves a single Maple Seed")
    assert(seed.reason:find("Rebirth"),seed.reason)
    if mail then eq(mail.StewardMailDecision(mailPart(carried[1],seed),{},{}).action,"keep","caster keeps supply") end
    carried={item(17034,4,1),item(17034,4,2)}
    bs.Scan()
    eq(compareViews(carried[1]).localKeep+compareViews(carried[2]).localKeep,5,"one reserve across stacks")
    known=nil
    bs.Scan()
    eq(compareViews(carried[1]).letter,"V","no matching spell")
    carried={item(17056,5,1)}
    artisan.spells=book(130)
    bs.Scan()
    local send=compareViews(carried[1])
    eq(send.letter,"M","Slow Fall needs five Light Feathers")
    eq(send.altMaterial.name,artisan.name,"matching recipient")
    if mail then
        local part=mailPart(carried[1],send)
        local advice=mail.StewardMailDecision(part,{}, {})
        eq(advice.action,"mail","mail sends casting supply")
        eq(advice.to,artisan.name,"mail agrees with badge")
    end
    artisan.bags.items={{id=17056,count=2}}
    bs.Scan()
    assert(compareViews(carried[1]).letter~="M","over-sized stack must not be sent")
    assert(not bs.CanMailAltMaterial(carried[1],send.altMaterial),"revalidate after stock change")
    carried[1].count=3
    bs.Scan()
    eq(compareViews(carried[1]).letter,"M","exact deficit")
    artisan.bank.items={{id=17056,count=3}}
    bs.Scan()
    eq(compareViews(carried[1]).letter,"V","stock already covered")
    artisan.bank.items,artisan.bags.items={},{}
    local second=actor("Player-42-3","Healer")
    second.spells=book(1706)
    local roster=AltSteward.Characters
    AltSteward.Characters=function()return {owner,artisan,second}end
    bs.Scan()
    assert(compareViews(carried[1]).letter~="M","competing demands")
    second.faction="Horde"
    bs.Scan()
    eq(compareViews(carried[1]).letter,"M","ineligible recipient does not compete")
    AltSteward.Characters=roster
    artisan.spells.at=1
    bs.Scan()
    eq(compareViews(carried[1]).letter,"V","stale spellbook")
    artisan.spells=book(20484)
    artisan.spells.reagentEconomy=true
    carried={item(17034,1,1)}
    bs.Scan()
    eq(compareViews(carried[1]).letter,"V","evidenced exemption")
    artisan.spells=nil
    C_SpellBook=prior
    local costs=bs.CastNeeds({items={{id=130},{id=1706},{id=20484},{id=20739},
        {id=131,inactive=true},{id=546,passive=true},{id=20608,passive=true},{id=437169}}})
    eq(costs[17056].quantity,5,"shared pool")
    assert(not costs[17034] and costs[17035],"highest learned rank")
    assert(not costs[17057] and not costs[17058] and costs[17030],"active or confirmed triggered casts only")
    assert(costs[6265].personal and costs[6265].perCast==5,"bound shard cost")
    assert(not bs.CastNeeds(book(5175))[5175],"reusable tool excluded")
end

-- Two local future-use signals go through the same bank space and prices as
-- the profession forecast. Both are positive uses and compete for one slot.
local a, b = 881023, 881029
for _,material in ipairs({a,b}) do
    facts[material] = {known=true,keep={marked=true,tags={"keep"},darkmoon={quest=77,level=45,count=1}}}
end
carried, bankSlots = {item(a,1,1),item(b,1,2)}, 1
prices[a], prices[b] = 75, 1700
bs.Scan()
eq(compareViews(carried[1]).letter,"V","cheap future-only use loses scarce slot")
eq(compareViews(carried[2]).letter,"B","costly future-only use wins scarce slot")
prices[a], prices[b] = prices[b], prices[a]
bs.Scan()
eq(compareViews(carried[1]).letter,"B","changing replacement cost changes the winner")
eq(compareViews(carried[2]).letter,"V","former winner is saleable")
bankSlots=2
bs.Scan()
eq(compareViews(carried[2]).letter,"B","a second free slot covers the other evidenced use")
-- A later profession step from a different character must compete directly
-- against a local turn-in, using its recorded depth and its replacement price.
bankSlots = 1
facts[b] = nil
local route = {version=1,at=time(),projects={{line=202,name="Engineering project",stages={
    {recipe="First craft",materials={}}, {recipe="Second craft",materials={[b]={need=1}}}
}}}}
ProfessionStewardAPI.GetMaterialDemand = function(guid) if guid==peer then return route end end
prices[a], prices[b] = 50, 2000
bs.Scan()
eq(compareViews(carried[1]).letter,"V","later expensive project material beats local future use")
eq(compareViews(carried[2]).letter,"B","one slot funds the recorded later profession stage")
prices[a], prices[b] = 2000, 50
bs.Scan()
eq(compareViews(carried[1]).letter,"B","replacement price reverses cross-source competition")
eq(compareViews(carried[2]).letter,"V","cheap later stage yields the physical slot")
route = {version=1,at=time(),projects={}}
facts, prices = {}, {}
bs.Scan()
eq(compareViews(carried[1]).letter,"V","empty space cannot invent demand")
eq(compareViews(carried[2]).letter,"V","unknown replacement value cannot invent demand")
print("Normal scan, competing orders and reserves, capacity, prices, bag views and action checks passed.")
if mail then print("Mail Steward recipient, quantity and split checks passed.") end

-- Read Mail Steward's real same-realm, same-faction order snapshot as a third
-- character. Independent owners add, while one owner's overlapping uses do not.
if mail then
    local testID=881041
    local third=actor("Player-42-3","Sender")
    local buyer=actor("Player-42-4","Buyer")
    AltSteward.Characters=function() return {owner,artisan,third,buyer} end
    AltSteward.MailRecipients=function() return {owner,artisan,buyer} end
    local active=third
    UnitGUID=function() return active.guid end
    UnitName=function() return active.name end
    mail.Util.Call=function(fn,...) if fn then return fn(...) end end
    mail.Util.NameKey=string.lower
    mail.Util.Store=function(t,k) return t[k] end
    mail.Characters.Current=function() return active.name,active.realm,active.faction end
    mail.Config.BankAlt=function() return owner.name end
    local function order(who,realm,faction,n)
        return {requesterGUID=who.guid,requester=who.name,realm=realm,faction=faction,
            bankGUID=owner.guid,bank=owner.name,itemID=testID,remaining=n}
    end
    local outstanding=order(buyer,"Fixture","Alliance",8)
    DaylightOutgoingMailDB={orders={outstanding,order(buyer,"Fixture","Horde",50),
        order(buyer,"Another","Alliance",50)}}
    assert(loadfile(arg[2].."/Orders.lua"))("DaylightOutgoingMail",mail)
    local status=MailStewardOrderAPI.MaterialStatus()
    eq(#status.ordersBySupplier[player],1,"only eligible orders reach the sender")
    eq(status.reserved[player][testID],8,"aggregate API remains compatible")
    status.ordersBySupplier[player][1].remaining=100
    eq(outstanding.remaining,8,"API returns copies of open orders")
    route={version=1,at=time(),projects={{line=202,name="Engineering",stages={
        {recipe="Immediate assembly",materials={[testID]={need=7}}}
    }}}}
    carried,bankSlots={item(testID,20,1)},0
    owner.bank={at=time(),items={{id=testID,count=3}}}
    bs.db.bankPlanTargets={[player]={floors={[testID]=4}}}
    p.atBank=false
    bs.Scan()
    eq(compareViews(carried[1]).bankUnits,12,"sender credits three banked toward independent seven and eight")
    eq(p.sender.requests[testID][buyer.guid].ordered,8,"order names its actual requester")
    outstanding.requesterGUID,outstanding.requester=peer,artisan.name
    bs.Scan()
    eq(compareViews(carried[1]).bankUnits,5,"same requester's project and order overlap")
    outstanding.requesterGUID,outstanding.requester=buyer.guid,buyer.name
    -- A legacy bank snapshot has known quantities but no physical slot records.
    -- Both perspectives must credit them against order, floor and total need.
    active=owner
    bs.db.bankPlanTargets[player]={bankAt=time(),deposited={[testID]=10},floors={[testID]=12}}
    MailStewardOrderAPI.OpenOrders=function() return MailStewardOrderAPI.MaterialStatus().ordersBySupplier[player] end
    bs.Scan()
    eq(compareViews(carried[1]).bankUnits,5,"banker credits old stock against every overlapping minimum")
    print("Sender/banker order ownership, old stock totals and Mail Steward scope checks passed.")
end
