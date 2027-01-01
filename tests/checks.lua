local source = assert(arg[1], "pass staged BagSteward folder")
local noop = function() end
local Frame = {}; Frame.__index=Frame
local frames,timers={},{}
local function make(name,parent)
    local f=setmetatable({name=name,parent=parent,shown=false,scripts={},events={},width=430,height=368,scale=1},Frame)
    frames[#frames+1]=f; if name then _G[name]=f end; return f
end
function CreateFrame(_,name,parent,template) local f=make(name,parent);f.template=template;return f end
function Frame:SetAttribute(k,v) self.attributes=self.attributes or {};self.attributes[k]=v end
function Frame:SetToplevel(on) self.toplevel=on end
function Frame:SetFixedFrameLevel(on) self.fixedLevel=on end
function Frame:UnregisterEvent(key) self.events[key]=nil end
function Frame:GetAttribute(k) return self.attributes and self.attributes[k] end
function Frame:SetFrameRef(k,v) self.refs=self.refs or {};self.refs[k]=v end
function Frame:GetFrameRef(k) return self.refs and self.refs[k] end
function RegisterStateDriver(f,key,condition) f.stateDriver=condition end
function Frame:SetScript(key,fn)
    self.base=self.base or {};self.base[key]=fn
    local hooks=self.hooks and self.hooks[key]
    self.scripts[key]=hooks and function(...)
        if fn then fn(...) end
        for _,hook in ipairs(hooks) do hook(...) end
    end or fn
end
function Frame:GetScript(key) return self.scripts[key] end
function Frame:HookScript(key,fn)
    self.hooks=self.hooks or {};self.hooks[key]=self.hooks[key] or {}
    table.insert(self.hooks[key],fn);self:SetScript(key,self.base and self.base[key])
end
function Frame:RegisterEvent(name) self.events[name]=true end
function Frame:Show() if self.shown then return end;self.shown=true;if self.scripts.OnShow then self.scripts.OnShow(self) end end
function Frame:Hide() if not self.shown then return end;self.shown=false;if self.scripts.OnHide then self.scripts.OnHide(self) end end
function Frame:IsShown() return self.shown end
function Frame:IsVisible() return self.shown end
function Frame:SetShown(on) if on then self:Show()else self:Hide()end end
function Frame:SetTexture(texture) self.texture=texture end
function Frame:SetDesaturated(on)self.desaturated=on end
function Frame:SetSize(w,h) self.width,self.height=w,h end
function Frame:SetWidth(w) self.width=w end
function Frame:SetHeight(h) self.height=h end
function Frame:GetWidth() return self.width end
function Frame:GetHeight() return self.height end
function Frame:SetPoint(...) self.point={...} end
function Frame:GetPoint() return unpack(self.point or {"CENTER",nil,"CENTER",0,0}) end
function Frame:ClearAllPoints() self.point=nil end
function Frame:SetText(s) self.text=s end
function Frame:GetText() return self.text end
function Frame:GetStringHeight() local _,n=(self.text or ""):gsub("\n","");return (n+1)*12 end
function Frame:GetStringWidth() return #(self.text or "")*6 end
function Frame:SetEnabled(on) self.enabled=on end
function Frame:Enable() self.enabled=true end
function Frame:Disable() self.enabled=false end
function Frame:CreateTexture() return make(nil,self) end
function Frame:CreateFontString() return make(nil,self) end
function Frame:SetScale(s) self.scale=s end
function Frame:GetScale() return self.scale end
function Frame:GetEffectiveScale() return self.scale*(self.parent and self.parent:GetEffectiveScale() or 1) end
function Frame:GetFrameLevel() return self.level or 1 end
function Frame:GetLeft() return self.left end
function Frame:GetRight() return self.left and self.left+self.width end
function Frame:GetTop() return self.top end
function Frame:SetupMenu(fn) self.menu=fn end
function Frame:GenerateMenu() end
function Frame:SetDefaultText(s) self.text=s end
function Frame:SetChecked(on) self.checked=on end
function Frame:GetChecked() return self.checked end
function Frame:HasFocus() return false end
function Frame:ClearFocus() end
for _,name in ipairs({"SetFrameStrata","SetClampedToScreen","SetBackdrop","SetBackdropColor","SetBackdropBorderColor",
    "SetMovable","EnableMouse","RegisterForDrag","RegisterForClicks","SetJustifyH","SetJustifyV","SetFont",
    "SetTextColor","SetWordWrap","SetAllPoints","SetColorTexture","SetFrameLevel","EnableMouseWheel",
    "SetAutoFocus","Raise","SetSpacing","SetScrollChild","SetVerticalScroll","StartMoving","StopMovingOrSizing"}) do
    Frame[name]=noop
end
function Frame:SetFrameLevel(level) self.level=level end
function Frame:SetBackdropColor(...) self.fill={...} end
function Frame:SetTextColor(...) self.textColor={...} end
function Frame:RegisterForClicks(...) self.clicks={...} end
UIParent=make("UIParent");UIParent.width,UIParent.height=1920,1080
UISpecialFrames,StaticPopupDialogs,SlashCmdList={},{},{}
CANCEL="Cancel";STANDARD_TEXT_FONT="font"
C_Timer={After=function(delay,fn) timers[#timers+1]={delay=delay,fn=fn} end,NewTicker=function() return {} end}
local now=1
function GetTime() return now end
function time() return now end
function UnitLevel() return 30 end
function UnitGUID() return "Player-test" end
function GetMoney() return 10000 end
local combat=false
function InCombatLockdown() return combat end
local cursor
function CursorHasItem() return cursor~=nil end
function GetCursorInfo() if cursor then return "item",cursor.id,cursor.link end end
local deletions,sales=0,0
function DeleteCursorItem() deletions=deletions+1;cursor=nil end
function IsControlKeyDown() return false end
function IsShiftKeyDown() return false end
function StaticPopup_Show(key,detail,_,data) PopupKey,PopupDetail,PopupData=key,detail,data end
function hooksecurefunc(target,key,after) local old=target[key];target[key]=function(...) local result=old(...);after(...);return result end end
local messages={}
DEFAULT_CHAT_FRAME={AddMessage=function(_,s) messages[#messages+1]=s end}
GameTooltip={SetOwner=noop,SetBagItem=noop,SetHyperlink=noop,SetItemByID=noop,Show=noop,Hide=noop}
Enum={BagIndex={Keyring=-2},ItemClass={Container=1,Quiver=11},LootSlotType={Item=1}}
NUM_BAG_SLOTS=0
bit={band=function(a,b) return a==b and a or 0 end}
local itemData={
    [1]={name="Junk",price=5,class=7,quality=0,usable=false},
    [2]={name="Untrained gun",price=15,class=2,quality=1,usable=false},
    [3]={name="Useful upgrade",price=20,class=2,quality=2,usable=true},
    [4]={name="Incoming",price=30,class=7,quality=1,usable=true},
}
local items={
    {itemID=1,hyperlink="item:1",stackCount=2,isBound=false,guid="a"},
    {itemID=2,hyperlink="item:2",stackCount=1,isBound=false,guid="b"},
    {itemID=3,hyperlink="item:3",stackCount=1,isBound=false,guid="c"},
}
local function data(link) return itemData[tonumber(tostring(link):match("%d+"))] end
ItemLocation={CreateFromBagAndSlot=function(_,bag,slot) return {bag=bag,slot=slot} end}
C_Item={
    GetItemInfo=function(link)
        local i=data(link);if not i then return end
        return i.name,link,i.quality,1,i.required or 1,"","",20,i.class==2 and "INVTYPE_RANGED" or "",133784,i.price,i.class,3,0,nil,nil,false
    end,
    GetItemGUID=function(loc) return items[loc.slot] and items[loc.slot].guid end,
    IsBound=function() return false end,
    IsUsableItem=function(link) return data(link).usable end,
    GetItemFamily=function() return 0 end,
}
C_Container={
    GetContainerNumSlots=function() return 3 end,
    GetContainerNumFreeSlots=function() local n=0;for slot=1,3 do if not items[slot] then n=n+1 end end;return n,0 end,
    GetContainerItemInfo=function(_,slot) return items[slot] end,
    GetContainerItemLink=function(_,slot) return items[slot] and items[slot].hyperlink end,
    PickupContainerItem=function(_,slot) local i=items[slot];cursor={id=i.itemID,link=i.hyperlink};items[slot]=nil end,
    UseContainerItem=function(_,slot) sales=sales+1;items[slot]=nil end,
}
C_QuestLog={GetNumQuestLogEntries=function() return 0 end}
local ready=true
local facts={
    [1]={known=true,keep={tags={"vendor"},line="No current use"}},
    [2]={known=true,keep={marked=true,gear={upgrade=true},tags={"keep"},line="You might train guns"}},
    [3]={known=true,keep={marked=true,gear={upgrade=true},tags={"keep"},line="A usable upgrade"}},
    [4]={known=true,keep={tags={"vendor"},line="No current use"}},
}
ItemTreeAPI={version=1,IsReady=function() return ready end,GetItemFacts=function(id) return facts[id] end,
    RequestData=noop,RegisterReadyCallback=noop,RegisterChangeCallback=noop}
local binding
function SetOverrideBindingClick(owner,priority,key,button) binding={owner=owner,key=key,button=button} end
function GetNumLootItems() return 1 end
function GetLootSlotType() return 1 end
function GetLootSlotInfo() return 133784,"Incoming",1,nil,nil,false end
function GetLootSlotLink() return "item:4" end
function CloseLoot() end
local BS={}
for _,file in ipairs({"Engine.lua","Prices.lua","QuestNeeds.lua","Providers.lua","Supplies.lua","Bank.lua","Core.lua","UI.lua","Guidance.lua"}) do
    assert(loadfile(source.."/"..file))("BagSteward",BS)
end
local checks=0
local function check(ok,message) assert(ok,message);checks=checks+1 end
if arg[3]=="action-items" then
    assert(loadfile(arg[2].."/action-items.lua"))()(BS,check,timers,items)
    check(deletions==0 and sales==0 and not cursor,"advice never initiates item actions")
    print(("Passed %d action bar checks."):format(checks))
    return
end
if arg[3]=="loot-events" then
    assert(loadfile(arg[2].."/loot-events.lua"))()(BS,check,timers,items,itemData)
    check(deletions==0 and sales==0 and not cursor,"loot updates never initiate item actions")
    print(("Passed %d loot event checks."):format(checks))
    return
end
BagStewardDB={duration=1,evaluator="legacy",confirmDrop=false,sharedGuidanceMigration=true}
BS.Initialize()
check(BS.db.duration==1 and BS.db.evaluator=="legacy" and BS.db.confirmDrop==false,"existing appraisal and confirmation preferences survive public update")
check(BS.db.makeRoomHotkey and BS.db.pauseRXPDiscard,"existing shared-guidance users retain controls")
BagStewardDB={makeRoomHotkey=false,pauseRXPDiscard=false,sharedGuidanceMigration=true}
BS.Initialize()
check(not BS.db.makeRoomHotkey and not BS.db.pauseRXPDiscard,"explicit opt-outs survive initialization")
BagStewardDB={}
BS.Initialize()
check(BS.db.confirmDrop==false,"new installations default routine drop confirmations off")
BS.db.confirmDrop=true -- exercise the optional confirmation path below
BS.UpdateBroker=noop
BS.CreateUI()
BS.Scan()
local function row(slot) return BS.bySlot["0:"..slot] end
check(BS.ActiveEvaluator()=="practical","practical evaluator is the shared default")
do
    local api,addons,auctions=ItemTreeAPI,C_AddOns,Auctionator
    ItemTreeAPI=nil
    C_AddOns={IsAddOnLoaded=function(name) assert(name=="ItemTree");return false end}
    Auctionator={API={v1={GetAuctionPriceByItemLink=function(_,link) if link=="item:2" then return 50000 end end,
        GetAuctionAgeByItemLink=function()return 0 end}}}
    BS.ClearPrices(); BS.Scan()
    check(BS.ConfiguredEvaluator()=="practical" and BS.ActiveEvaluator()=="practical","Practical works without ItemTree")
    check(row(1).letter=="V" and row(1).loss==10 and row(2).letter=="A","standalone stack value and Auctionator badges")
    check(BS.BadgeLetter(nil,items[2],0,2)=="A","exact badge matches shared fallback row")
    BS.char.banked[2]=true;BS.char.ignored[1]=true;BS.Scan()
    check(row(2).letter=="B" and row(1).letter=="K","bank and carry choices survive fallback")
    BS.char.banked[2]=nil;BS.char.ignored[1]=nil
    local hearth=BS.EvaluateUsingProvider({id=6948,count=1,loaded=true,bound=true,vendor=0}, {}, BS.db)
    check(hearth.letter=="K" and BS.IsProtected(hearth),"hearthstone stays out of fallback drop candidates")
    BS.SelectEvaluator("itemtree");check(row(1).unknown and row(1).provider=="itemtree","explicit ItemTree remains strict")
    BS.SelectEvaluator("practical")
    C_AddOns.IsAddOnLoaded=function()return true end;BS.Scan()
    check(row(1).letter=="V" and row(2).letter=="A" and row(1).provider=="practical","delayed API does not block native prices")
    ItemTreeAPI,C_AddOns,Auctionator=api,addons,auctions
    BS.ClearPrices(); BS.Scan()
    check(BS.db.evaluator=="practical" and row(3).letter=="K" and row(3).provider=="practical","ItemTree resumes without changing settings")
end
check(row(2).verdict=="Vendor","hypothetical gun training does not keep the gun")
check(row(3).verdict=="Keep","an actually usable upgrade is still kept")
do
    local explanation=BS.DetailText(row(3))
    check(explanation:find("Usable gear upgrades",1,true) and explanation:find("Make room",1,true)
        and explanation:find("Whole-stack value",1,true),"Details names the applied rule, appraisal and drop priority")
    local advice=BS.options.checks.showBagAdvice
    check(BS.db.showBagAdvice and BS.defaults.showBagAdvice,"bag tooltip on by default")
    for _,on in ipairs({false,true}) do
        advice:SetChecked(on)
        advice.scripts.OnClick(advice)
        check(BS.db.showBagAdvice==on,"bag tooltip switch changes the saved setting")
    end
    BS.options.keepRules.scripts.OnClick()
    local panel=BS.rulePanel
    for _,rule in ipairs(BS.keepRules) do
        check(panel.checks[rule[1]] and BS.ruleTitles[rule[1]]==rule[2],"every rule is listed in settings")
        local control=panel.checks[rule[1]]
        check(control.checked==BS.KeepEnabled(rule[1]),"current state shown for "..rule[2])
        local previous=BS.KeepEnabled(rule[1])
        control.scripts.OnClick()
        check(control.checked~=previous and BS.db[rule[1]]==control.checked,"changes "..rule[2])
        control.scripts.OnClick()
        check(control.checked==previous and BS.db[rule[1]]==previous,"restores "..rule[2])
    end
    panel.checks.keepGear.scripts.OnClick()
    check(not BS.db.keepGear and row(3).verdict~="Keep","turning off the upgrade rule immediately removes its Keep")
    BS.char.ignored[3]=true
    BS.Scan()
    check(row(3).ignored and BS.DetailText(row(3)):find("Always keep",1,true),"manual Keep remains independent")
    panel.reset.scripts.OnClick()
    check(BS.db.keepGear and row(3).ignored and BS.DetailText(row(3)):find("Also matches Usable gear upgrades",1,true),"reset restores automatic rules without removing manual choices")
    BS.char.ignored[3]=nil
    BS.Scan()
    panel:Hide()
    local prior=BS.BankPlanner
    BS.BankPlanner={Lookup=noop,Refresh=noop,UpdateWindow=noop}
    assert(loadfile(source.."/PlanDetails.lua"))("BagSteward",BS)
    SlashCmdList.BAGSTEWARD("why 0:3")
    check(BagStewardPlanReport.body.text:find(BS.DetailText(row(3)),1,true),"why by slot shows the complete Details explanation")
    SlashCmdList.BAGSTEWARD("why")
    check(BagStewardPlanReport.body.text:find("First choice",1,true),"why without an argument explains the recommendation")
    local pick={keep=1,letter="K",item=row(3).item}
    BS.BankPlanner.Lookup=function(_,slot) if slot==3 then return pick end end
    BS.BankPlanner.Explain=function() return "Reserved" end
    check(BS.ValidateTarget(row(3).item,false),"Bank Plan advice does not veto a chosen drop")
    pick.split=true
    check(BS.ValidateTarget(row(3).item,false),"a partial reserve is also only advice")
    BagStewardPlanReport:Hide()
    BS.BankPlanner=prior
end
assert(loadfile((arg[2] or source.."/tests").."/keep-triage-cases.lua"))()(BS,check)
assert(loadfile((arg[2] or source.."/tests").."/quick-sell-cases.lua"))()(BS,check)
check(BS.BadgeLetter(facts[2],items[2])=="V","badge agrees about the untrained gun")
do
    local oldFacts, oldPrice = facts[2], itemData[2].price
    itemData[2].price = 0
    facts[2] = {known=true, keep={marked=true, gear={upgrade=false}, tags={"keep"}},
        quests={keepUpTo=1, needs={12345}}}
    BS.Scan()
    check(row(2).letter=="K" and BS.IsProtected(row(2)) and BS.BadgeLetter(facts[2],items[2],0,2)=="K",
        "a quest-required weapon stays Keep even without a sale price or the proficiency to equip it")
    facts[2], itemData[2].price = oldFacts, oldPrice
    BS.Scan()
end
check(BS.BadgeLetter(facts[3],items[3])=="K","badge agrees about the current upgrade")
do
    local old=facts[3]
    local before=deletions+sales
    BS.SetIgnored(row(3),true)
    facts[3]={known=true,keep={gear={upgrade=false},tags={"vendor"},line="Replaced equipment"}}
    BS.events.scripts.OnEvent(BS.events,"PLAYER_EQUIPMENT_CHANGED",16,true)
    BS.Scan()
    check(row(3).ignored and BS.BadgeText(row(3))==BS.Color("K*","Keep"),"a manual keep is visibly distinct after an equipment swap")
    check(BS.BadgeLetter(facts[3],items[3],0,3)=="K","legacy consumers still receive K")
    local reset=BS.GetItemActions(row(3)).automatic
    check(reset.visible and reset.enabled,"manual keep offers a return to automatic advice")
    reset.run()
    check(row(3).verdict=="Vendor" and not BS.char.ignored[3] and not BS.char.releasedKeeps[3],"replaced gear follows fresh advice without a release override")
    facts[3]=old
    BS.Scan()
    check(BS.BadgeText(row(3))==BS.Color("K","Keep") and not BS.GetItemActions(row(3)).automatic.visible,"an upgrade is automatically kept again")
    BS.GetItemActions(row(3)).keep.run()
    check(BS.char.releasedKeeps[3],"explicit Stop keeping stays available")
    BS.GetItemActions(row(3)).automatic.run()
    check(row(3).verdict=="Keep" and not BS.char.releasedKeeps[3] and deletions+sales==before,"automatic advice restores protection without item actions")
end
facts[2].keep.always=true;BS.Scan()
check(row(2).verdict=="Keep","explicit ItemTree Always Keep overrides the practical gear rule")
facts[2].keep.always=nil;BS.Scan()
ready=false;BS.Scan()
check(row(1).verdict=="Vendor" and row(1).loss==10,"vendor value survives missing ItemTree data")
check(row(1).provider=="practical","missing data does not silently invoke legacy appraisal")
ready=true;BS.Scan()
BS.SetIgnored(row(2),true)
check(row(2).verdict=="Keep" and BS.BadgeLetter(facts[2],items[2])=="K","manual Keep changes panel and badge together")
BS.SetIgnored(row(2),false)
BS.char.releasedKeeps[2]=nil -- End the manual-override scenario before testing raw provider behavior.
BS.SelectEvaluator("itemtree")
check(row(2).verdict=="Keep","the unmodified ItemTree evaluator remains explicitly selectable")
BS.SelectEvaluator("practical")
check(row(2).verdict=="Vendor","switching back replaces the evaluator rather than combining scores")
do
    local native,original=BS.GetQuote,facts[1]
    BS.GetQuote=function(i) if i.id==1 then return {ah=50000,age=0} end return {} end
    BS.Scan()
    check(row(1).letter=="A","native auction price takes precedence over ItemTree Vendor")
    facts[1]={known=true,keep={marked=true,tags={"keep"}}}
    BS.Scan()
    check(row(1).letter=="A","a generic ItemTree Keep cannot displace the appraisal")
    facts[1].keep.always=true
    BS.Scan()
    check(row(1).letter=="K","an explicit keep still protects the item")
    facts[1],BS.GetQuote=original,native
    BS.Scan()
end
BS.RegisterEvaluator("custom",{label="Test provider",Evaluate=function(item) return {item=item,count=item.count,
    verdict="Vendor",letter="V",loss=123,unknown=false,reason="Test",quote={}} end})
BS.SelectEvaluator("custom");check(row(1).loss==123,"third-party evaluators are pluggable")
BS.SelectEvaluator("practical")
BS.db.evaluator="missing";BS.Scan();check(row(1).unknown,"unavailable chosen provider has no implicit fallback")
BS.db.evaluator="practical";BS.Scan()
BS.SetupGuidance()
check(not BS.db.makeRoomHotkey and not BS.db.pauseRXPDiscard,"new public installs leave existing controls alone")
BS.db.makeRoomHotkey=true; BS.db.pauseRXPDiscard=true
BS.TakeReviewBinding()
check(binding.key=="CTRL-D" and binding.button=="BagStewardMakeRoomButton","Ctrl+D points at the review-only button")
binding.owner.scripts.OnClick()
check(BS.loot:IsShown() and deletions==0,"pressing Ctrl+D opens guidance without deleting")
check(BS.loot.carriedCard.row==BS.loot.row and not BS.loot.incomingCard:IsShown(),"manual guidance shows the carried item card without stale loot")
binding.owner.scripts.OnClick()
check(not BS.loot:IsShown() and deletions==0,"repeated Ctrl+D closes guidance without deleting")
BS.Scan();check(not BS.loot:IsShown(),"a rescan does not reopen guidance dismissed with Ctrl+D")
binding.owner.scripts.OnClick()
check(BS.loot:IsShown() and deletions==0,"Ctrl+D reopens dismissed guidance without deleting")
BS.loot.carriedCard.next.scripts.OnClick();check(deletions==0,"Next only changes the shown candidate")
BS.loot:Hide()
LootFrame=make("LootFrame");LootFrame:Show()
for _,frame in ipairs(frames) do
    if frame.events.LOOT_OPENED then frame.scripts.OnEvent(frame,"LOOT_OPENED") end
end
BS.Scan()
do
    local f=BS.loot
    check(f:IsShown() and f.point[2]==UIParent,"unresolved loot window has a screen anchor")
    LootFrame:SetSize(260,300);LootFrame.left,LootFrame.top=830,690
    BS.RefreshGuidance()
    check(f.point[4]==1100 and f.point[5]>=0,"place to the right of centered loot")
    LootFrame.left=1550;BS.RefreshGuidance()
    check(f.point[4]+f:GetWidth()==1540,"switch to the left at the right edge")
    LootFrame:SetScale(.75);LootFrame.left=40;BS.RefreshGuidance()
    check(f.point[4]==235,"scaled loot bounds use the parent coordinate space")
    LootFrame:SetScale(1)
    local old=f.point
    f.scripts.OnDragStart(f);BS.RefreshGuidance()
    check(f.point==old,"refresh cannot interrupt dragging")
    local review=BS.char.position
    f.left,f.top=360,820;f.scripts.OnDragStop(f)
    check(BS.char.lootPosition and BS.char.position==review,"drag saves only the helper position")
    LootFrame.left=760;BS.RefreshGuidance(true)
    check(math.abs(f.point[4]-360)<.01 and math.abs(f.point[5]+f:GetHeight()-820)<.01,"paging respects a manual position")
    f:Hide();BS.OpenGuidance()
    check(math.abs(f.point[4]-360)<.01,"reopening restores a drag")
    local sw,sh=UIParent.width,UIParent.height
    UIParent:SetSize(580,460);BS.RefreshGuidance()
    check(f.point[4]>=0 and f.point[5]>=0 and (f.point[4]+f.width)*f.scale<=580.01 and (f.point[5]+f.height)*f.scale<=460.01,"clamp on smaller screens")
    UIParent:SetSize(sw,sh);BS.char.lootPosition=nil
    LootFrame.left,LootFrame.top=nil,nil;f.left,f.top=nil,nil;f.target=nil
    BS.guidanceManual=false;BS.guidanceDismissed=false
    BS.RefreshGuidance()
end
binding.owner.scripts.OnClick();BS.Scan()
check(not BS.loot:IsShown() and deletions==0,"Ctrl+D dismisses attached loot guidance through subsequent scans")
binding.owner.scripts.OnClick()
check(BS.loot.need.id==4 and BS.loot.row.item.id==1,"panel compares blocked loot with the cheapest eligible whole stack")
check(BS.loot.incomingCard:IsShown() and BS.loot.incomingCard.row.item.id==4 and BS.loot.incomingCard.icon.texture==133784,"loot comparison shows the real incoming item's icon and shared decision")
check(BS.loot.carriedCard.count.text=="2" and BS.loot.incomingCard.count.text=="","cards distinguish whole-stack quantities")
check(BS.loot.advice.text:find("incoming stack is worth",1,true) and BS.loot.recommended=="drop","better incoming loot receives an exchange explanation")
local incoming=BS.LootAppraisal(BS.loot.need);incoming.loss=2
check(select(4,BS.GuidanceAdvice(row(1),incoming))=="leave","lower-value incoming loot is left instead of replacing a better carried stack")
incoming.unknown=true
check(BS.GuidanceAdvice(row(1),incoming):find("unknown",1,true),"unknown prices do not produce a confident exchange recommendation")
local old=BS.Copy(row(1).item)
items[1].stackCount=3;BS.bagRevision=BS.bagRevision+1
check(not BS.ValidateTarget(old,false),"changed stack count blocks a pending disposal")
items[1].stackCount=2;BS.Scan()
local selected=BS.Copy(row(1).item)
BS.RequestAction(row(1),false)
check(PopupData.target.id==1 and deletions==0,"confirmation captures the named target without deleting it")
BS.SetIgnored(row(1),true)
check(BS.ValidateTarget(PopupData.target,false),"adding a Keep leaves the selected stack actionable")
BS.SetIgnored(row(1),false);BS.Scan()
combat=true;check(not BS.ValidateTarget(row(1).item,false),"combat blocks deletion")
combat=false
BS.RequestAction(row(1),false)
StaticPopupDialogs[PopupKey].OnAccept(nil,PopupData)
check(deletions==1 and BS.char.history[1].status=="Requested","a deletion is only requested until the bag change is confirmed")
BS.bagRevision=BS.bagRevision+1;BS.CheckDisposal()
check(BS.char.history[1].status=="Deleted","exact count loss and vanished GUID confirm deletion")
local before=deletions
BS.OpenGuidance();check(deletions==before,"opening guidance after a deletion cannot drop the next stack")
items[1]={itemID=1,hyperlink="item:1",stackCount=2,isBound=false,guid="new"};BS.Scan()
BS.BeginDisposal(row(1).item,false)
items[1],items[2]=items[2],items[1]
BS.bagRevision=BS.bagRevision+1;BS.CheckDisposal()
check(BS.char.history[1].status=="Requested","moving a stack does not count as deletion")
BS.CancelDisposal("timeout")
check(BS.char.history[1].status=="Not confirmed","a missing disposal confirmation is reported honestly")
check(sales==0,"review tests never invoke a sale")
itemData[1].required=1
BS.char.releasedKeeps[1]=nil
facts[1].keep.consumable={judged=true,kind="food",restore=61,why="weak"}
items[1]={itemID=1,hyperlink="item:1",stackCount=2,isBound=false,guid="food"}
BS.Scan()
check(row(1).verdict=="Keep" and BS.BadgeLetter(facts[1],items[1],0,1)=="K","real scan protects fallback food and its badge")
itemData[4].required=1
facts[4].keep.consumable={judged=true,kind="food",restore=500,why="weak"}
items[2]={itemID=4,hyperlink="item:4",stackCount=1,isBound=false,guid="betterFood"}
BS.Scan()
local formerlySpare=BS.Copy(row(1).item)
check(row(1).verdict=="Vendor","better food carried makes the old fallback spare")
items[2]=nil
check(BS.ValidateTarget(formerlySpare,false),"changing supply priorities does not veto a click")
BS.OpenGuidance()
BS.loot.left,BS.loot.top=400,900
BS.ShowDetails(row(1),BS.loot)
check(BS.details.point[1]=="TOPLEFT" and BS.details.point[4]>BS.loot:GetRight(),"Details docks beyond the source's right edge")
check(BS.details:GetFrameLevel()>BS.loot:GetFrameLevel(),"Details content draws above source controls")
BS.details:Hide();BS.loot.left=1450
BS.ShowDetails(row(1),BS.loot)
check(BS.details.point[1]=="TOPRIGHT" and BS.details.point[4]<BS.loot:GetLeft(),"Details uses the left side near the screen edge")
BS.details:Hide();UIParent.width,UIParent.height=600,800;BS.loot.left,BS.loot.top=80,700
BS.ShowDetails(row(1),BS.loot)
check(not BS.loot:IsShown() and BS.details.returnSource.frame==BS.loot,"narrow layouts show a single readable Details panel")
BS.Scan();BS.details:Hide()
check(BS.loot:IsShown() and BS.guidanceManual,"closing narrow-screen Details restores the same manual review")
UIParent.width,UIParent.height=1920,1080
BS.OpenReview("manual",false)
check(BS.review:IsShown() and not BS.loot:IsShown(),"full review replaces Make room instead of overlapping it")
local function sample(id,name,count,value,reason)
    return {item={id=id,name=name,link="item:"..id,count=count,bag=0,slot=id,guid="sort"..id},
        count=count,vendor=value,loss=value or 0,provider="practical",unknown=value==nil,
        verdict="Keep",reason=reason,protectedByProvider=true,quote={}}
end
local z,a,b=sample(91,"Zulu",3,800,"Z reason"),sample(92,"alpha",10,50,"A reason"),sample(93,"Beta",1,300,"B reason")
BS.rows={z,a,b};BS.bySlot={};BS.char.ignored={[91]="Zulu",[92]="alpha",[94]="Absent"}
BS.SetReviewFilter("Manual")
check(#BS.VisibleRows()==3,"Your keeps includes absent manual keeps and excludes automatic advice")
BS.page=7;BS.review.headers.name.scripts.OnClick()
local sorted=BS.VisibleRows()
check(sorted[1].item.name=="Absent" and sorted[3]==z and BS.page==1,"Item header sorts names and resets pagination")
BS.review.headers.name.scripts.OnClick();sorted=BS.VisibleRows()
check(sorted[1]==z and sorted[3].item.name=="Absent","second header click reverses names")
BS.review.headers.count.scripts.OnClick();sorted=BS.VisibleRows()
check(sorted[1]==a and sorted[3].absent,"quantity sorts descending including zero-count absent keeps")
BS.review.headers.vendor.scripts.OnClick();sorted=BS.VisibleRows()
check(sorted[1]==z and sorted[3].absent,"stack value sorts high to low with missing values last")
BS.review.headers.vendor.scripts.OnClick();sorted=BS.VisibleRows()
check(sorted[1]==a and sorted[3].absent,"stack value reverses without treating missing values as zero")
BS.SetReviewFilter("Keep")
check(BS.char.reviewSort.key=="vendor" and #BS.VisibleRows()==4,"sort survives filter changes and all keeps includes automatic advice")
BS.char.expandedReview=true;BS.ApplyReviewLayout()
check(BS.review.headers.count:IsShown() and BS.review.lines[1].count:IsShown(),"expanded review exposes a separate sortable quantity column")
local remove=BS.GetItemActions(a).keep
BS.SetReviewSort("reason");remove.run()
check(not BS.char.ignored[92] and BS.char.ignored[91],"unkeep callback retains its chosen item through sorting")
BS.char.ignored={};BS.char.releasedKeeps={};BS.Scan()
local kept=row(3)
check(kept and kept.verdict=="Keep","automatic Keep fixture is available")
local suggested=false
for _,candidate in ipairs(BS.ranked) do if candidate.item.id==3 then suggested=true end end
check(not suggested,"kept items remain excluded from automatic suggestions")
local menu=BS.GetItemActions(kept)
check(menu.keep.enabled and menu.keep.label=="Stop keeping" and menu.drop.enabled,"automatic Keep offers both explicit right-click overrides")
local oldConfirm=BS.db.confirmDrop
BS.db.confirmDrop=true;PopupData=nil;menu.drop.run()
check(PopupData and PopupData.target.id==3 and not PopupDetail:find("Override",1,true),"ordinary confirmation when enabled is the only prompt")
BS.db.confirmDrop=false;PopupData=nil
menu.keep.run()
check(row(3).verdict~="Keep" and BS.char.releasedKeeps[3],"Stop keeping releases the provider recommendation persistently")
BS.SetIgnored(row(3),true)
check(row(3).verdict=="Keep" and not BS.char.releasedKeeps[3],"Keep item restores advice after an explicit release")
local previousDeletes=deletions
BS.GetItemActions(row(3)).drop.run()
check(not PopupData and deletions==previousDeletes+1 and BS.char.ignored[3],"one menu click drops the kept stack without releasing future copies")
itemData[2901]={name="Mining Pick",price=10,class=2,quality=1,usable=true,required=1}
facts[2901]={known=true,keep={tags={"vendor"},line="Tool"}}
items[3]={itemID=2901,hyperlink="item:2901",stackCount=1,isBound=false,guid="tool"}
BS.Scan()
check(row(3).protectedTool and BS.GetItemActions(row(3)).drop.enabled,"right-click delete remains available on a protected profession tool")
BS.GetItemActions(row(3)).keep.run()
check(row(3).verdict~="Keep" and not BS.IsProtected(row(3)),"explicit unkeep wins over profession-tool protection")
itemData[901]={name="Quest object",price=0,class=12,quality=1,usable=true,required=1}
facts[901]={known=true,keep={tags={"keep"},marked=true,line="Quest use"}}
items[3]={itemID=901,hyperlink="item:901",stackCount=1,isBound=true,guid="quest"}
BS.Scan()
check(row(3).questKeep and BS.GetItemActions(row(3)).drop.enabled,"right-click delete remains available on a quest reserve")
BS.db.confirmDrop=true;BS.GetItemActions(row(3)).drop.run()
check(PopupData and PopupDetail:find("Quest item",1,true),"optional confirmation names a quest item")
local questDeletes=deletions
StaticPopupDialogs[PopupKey].OnAccept(nil,PopupData)
check(deletions==questDeletes+1,"confirmed right-click deletion can dispose of the chosen quest item")
local bridge={IsKeep=function()return true end}
DaylightUI={GetModule=function()return {ns={ItemTree=bridge}}end}
BS.ConnectEvaluator()
BS.char.releasedKeeps[901]=true
check(bridge.IsKeep({itemId=901})==true,"releasing an item does not change Daylight settings")
BS.char.releasedKeeps[901]=nil;BS.char.ignored[901]="Quest object"
check(bridge.IsKeep({itemId=901})==true,"Daylight keeps its own verdict when a manual Keep is restored")
BS.db.confirmDrop=oldConfirm
DaylightUI=nil -- completed-quest fixtures use the normal public-facts translation
local function leftover(overrides, advice, context)
    local item={id=9001,name="Okra",link="item:9001",quest=true,questID=38,
        vendor=5,count=2,bound=false,loaded=true}
    for k,v in pairs(overrides or {}) do item[k]=v end
    return BS.EvaluateUsingProvider(item,context or {ignored={},releasedKeeps={}},BS.db,advice)
end
local completedFacts={known=true,keep={tags={"vendor"},finished={complete={38}}},quests={needs={},starts={}}}
C_QuestLog.IsQuestFlaggedCompleted=function(id)return id==38 end
BS.questNeeds={active={},byID={},byName={}}
local retired=leftover({questID=false},completedFacts)
check(retired.verdict=="Vendor" and not retired.questKeep and retired.item.retiredQuest,"completed quest leftovers lose the permanent quest-type Keep")
check(completedFacts.keep.finished.complete[1]==38,"completed-quest handling never rewrites ItemTree facts")
check(leftover(nil,{known=true,keep={tags={"vendor"}}}).verdict=="Vendor","native completion of an item's named quest also releases its type protection")
check(leftover({questID=false},{known=true,keep={tags={"vendor"}},quests={stale=true,staleAfter={38}}}).verdict=="Vendor","a verified completed stale-after quest releases its leftover item")
local auctionFacts=BS.Copy(completedFacts);auctionFacts.keep.tags={"auction"};auctionFacts.price={copper=500,source="AH"}
check(leftover(nil,auctionFacts).verdict=="AH","retired quest items retain their auction evaluation")
local manual=leftover(nil,completedFacts,{ignored={[9001]="Okra"},releasedKeeps={}})
check(manual.verdict=="Keep" and manual.ignored,"a completed quest does not clear the user's manual Keep")
local other=BS.Copy(completedFacts);other.keep.marked=true;other.keep.tags={"keep"};other.uses={current=1,kinds={reagent=1}}
check(leftover(nil,other).verdict=="Keep","other current uses can still Keep a retired quest item")
check(leftover({questUse={blocked=true,text="active turn-in"}},completedFacts).questKeep,"active reservations win over completed-quest hints")
BS.questNeeds.active[38]=true
check(leftover(nil,completedFacts).questKeep,"an active repeatable quest stays protected after an earlier completion")
BS.questNeeds.active[38]=nil
local another=BS.Copy(completedFacts);another.quests.needs={39}
check(leftover(nil,another).questKeep,"an unfinished second quest still protects the item")
C_QuestLog.IsQuestFlaggedCompleted=function()return false end
local unfinished={known=true,keep={tags={"vendor"}},quests={needs={},starts={}}}
check(leftover(nil,unfinished).questKeep,"gathered or ready-to-turn-in is not treated as handed in")
local storage=leftover(nil,unfinished,{ignored={},banked={[9001]="Okra"},releasedKeeps={}})
check(storage.verdict=="Bank" and #BS.Rank({storage},true)==0,"explicit Bank stays out of automatic disposal even for quest items")
local manualBank={item={id=9900,name="Stored relic",count=0,bag=-1,slot=9900},absent=true,verdict="Review"}
BS.SetIgnored(manualBank,true)
BS.SetReviewFilter("Keep")
local keptEntry
for _,candidate in ipairs(BS.VisibleRows())do if candidate.item.id==9900 then keptEntry=candidate end end
BS.GetItemActions(assert(keptEntry,"manual Keep appears in Kept items")).bank.run()
check(BS.char.banked[9900] and not BS.char.ignored[9900],"Mark as Bank from the Kept-items context menu replaces the explicit Keep")
BS.SetReviewFilter("Bank")
local absentBank
for _,candidate in ipairs(BS.VisibleRows()) do if candidate.item.id==9900 then absentBank=candidate end end
check(absentBank and absentBank.absent and absentBank.verdict=="Bank","Bank filter includes absent manual bank choices")
BS.GetItemActions(absentBank).bank.run()
check(BS.char.ignored[9900] and not BS.char.banked[9900],"Keep in bags restores K instead of B")
BS.SetBanked(manualBank)
BS.GetItemActions({item=manualBank.item,absent=true,verdict="Bank"}).keep.run()
check(not BS.char.banked[9900] and BS.char.releasedKeeps[9900],"Stop keeping overrides a Bank choice too")
-- Exercise the real Make room click and disposal event path, never real items.
local shift, lootSource, lootQuantity, lootLocked, lootLink, lootCount = false, "corpse-a", 1, false, "item:4", 2
local lootCalls = {}
function IsShiftKeyDown() return shift end
function GetLootSourceInfo() return lootSource,lootQuantity end
function GetNumLootItems() return lootCount end
function GetLootSlotInfo() return 133784,"Incoming",lootQuantity,nil,nil,lootLocked end
function GetLootSlotLink() return lootLink end
function LootSlot(slot) lootCalls[#lootCalls+1]=slot end
local function resetQuick(withLoot)
    combat,cursor,shift=false,nil,false
    lootSource,lootQuantity,lootLocked,lootLink,lootCount="corpse-a",1,false,"item:4",2
    lootCalls={}; PopupData=nil
    BS.pendingDisposal=nil; BS.char.history={}
    BS.char.ignored,BS.char.banked,BS.char.releasedKeeps,BS.char.releasedQuestKeeps={},{},{},{}
    facts[1]={known=true,keep={tags={"vendor"},line="No current use"}}
    facts[4]={known=true,keep={tags={"vendor"},line="No current use"}}
    items[1]={itemID=1,hyperlink="item:1",stackCount=2,isBound=false,guid="quick-a"}
    items[2]={itemID=2,hyperlink="item:2",stackCount=1,isBound=false,guid="quick-b"}
    items[3]={itemID=3,hyperlink="item:3",stackCount=1,isBound=false,guid="quick-c"}
    BS.db.evaluator,BS.db.confirmDrop="practical",true
    BS.lootOpen=withLoot; BS.lootSession=(BS.lootSession or 0)+1
    BS.guidanceManual,BS.guidanceDismissed=true,false
    BS.Scan()
    return deletions,BS.Copy(BS.loot.target),BS.loot.need
end
local function finishQuick()
    BS.events.scripts.OnEvent(BS.events,"BAG_UPDATE_DELAYED")
end
do
    local prior=resetQuick(false)
    BS.db.confirmDrop=false
    BS.char.ignored={[1]=true,[2]=true,[3]=true}
    BS.Scan()
    local probe=setmetatable({},{__index=BS})
    assert(loadfile(source.."/Integrations.lua"))("BagSteward",probe)
    probe.WatchBankMail,probe.UpdateMinimap,probe.RegisterBaganator=noop,noop,noop
    local oldLib,oldAlt=LibStub,IsAltKeyDown
    LibStub=function() return {NewDataObject=function(_,_,value) return value end} end
    IsAltKeyDown=function() return false end
    probe.RegisterIntegrations()
    local candidate=probe.ranked[1]
    check(candidate.lastResort and probe.broker.text:find(candidate.item.name,1,true),"broker displays its exact last-resort candidate")
    shift=true
    probe.broker.OnClick(nil,"LeftButton")
    shift=false
    check(not PopupData and deletions==prior+1 and not items[candidate.item.slot],"Shift-click on broker discards the displayed Keep without prompting")
    finishQuick()
    LibStub,IsAltKeyDown=oldLib,oldAlt
end
for _,choice in ipairs({"ignored","banked"}) do
    local prior,shown,incoming=resetQuick(true)
    BS.char[choice][shown.id]=true
    check(BS.QuickDropShown(shown,incoming) and deletions==prior+1 and not PopupData,"a changed "..choice.." recommendation never vetoes a direct drop")
    finishQuick()
    check(#lootCalls==1 and BS.char[choice][shown.id],"the selected loot follows and the saved preference remains")
end
local countBefore,target,need=resetQuick(true)
BS.loot.drop.scripts.OnClick()
check(PopupData and deletions==countBefore and #lootCalls==0,"normal Make room click still confirms and never loots")
StaticPopupDialogs[PopupKey].OnAccept(nil,PopupData)
check(deletions==countBefore+1 and #lootCalls==0,"optional confirmed Make room flow waits for actual deletion before looting")
finishQuick()
check(#lootCalls==1 and lootCalls[1]==1,"optional confirmation keeps the same single-item follow-up loot")
countBefore=resetQuick(true);BS.db.confirmDrop=false;BS.RefreshGuidance()
BS.loot.drop.scripts.OnClick()
check(deletions==countBefore+1 and not PopupData and #lootCalls==0,"ordinary Make room click drops without a popup when routine confirmation is off")
finishQuick()
check(#lootCalls==1 and lootCalls[1]==1,"ordinary Drop loots only the shown incoming item after confirmed disposal")
countBefore=resetQuick(false);BS.db.confirmDrop=false;BS.RefreshGuidance()
BS.loot.drop.scripts.OnClick();finishQuick()
check(deletions==countBefore+1 and not PopupData and #lootCalls==0,"ordinary manual Drop without confirmation discards only the displayed stack")
countBefore,target,need=resetQuick(true);shift=true
BS.loot.drop.scripts.OnClick()
check(deletions==countBefore+1 and not PopupData and #lootCalls==0,"Shift-click deletes only the displayed stack without a popup and waits for bag confirmation")
check(BS.pendingDisposal and not BS.loot.drop.enabled,"pending disposal disables Make room's Drop button")
check(not BS.QuickDropShown(target,need) and deletions==countBefore+1,"repeated quick clicks cannot discard a second stack while confirmation is pending")
finishQuick()
check(BS.char.history[1].status=="Deleted" and #lootCalls==1 and lootCalls[1]==1,"confirmed deletion loots exactly the displayed slot, leaving other loot alone")
finishQuick();BS.TryLootAfterDrop(BS.char.history[1])
check(#lootCalls==1,"repeat bag events and callbacks never retry or chain loot")
countBefore=resetQuick(false);shift=true;BS.loot.drop.scripts.OnClick();finishQuick()
check(deletions==countBefore+1 and not PopupData and #lootCalls==0,"manual Shift-click also works without an open loot window")
for _,change in ipairs({
    function()items[1].stackCount=3 end,
    function()items[1].guid="replacement" end,
    function()items[1].hyperlink="item:1:changed" end,
    function()items[1].isLocked=true end,
    function()combat=true end,
    function()cursor={id=2,link="item:2"}end,

    function()lootQuantity=2 end,
    function()lootSource="corpse-b"end,
    function()BS.lootSession=BS.lootSession+1 end,
})do
    countBefore,target,need=resetQuick(true);change()
    check(not BS.QuickDropShown(target,need) and deletions==countBefore and #lootCalls==0,"quick shortcut revalidates stack, cursor, combat and loot identity before deletion")
end
for _,change in ipairs({
    function()BS.lootOpen=false end,
    function()BS.events.scripts.OnEvent(BS.events,"LOOT_CLOSED");BS.events.scripts.OnEvent(BS.events,"LOOT_OPENED")end,
    function()lootLink="item:2"end,
    function()lootQuantity=2 end,
    function()lootSource="corpse-b"end,
    function()lootLocked=true end,
    function()combat=true end,
    function()lootCount=0 end,
    function()items[1]={itemID=2,hyperlink="item:2",stackCount=1,guid="new-occupant"}end,
})do
    countBefore,target,need=resetQuick(true)
    assert(BS.QuickDropShown(target,need));change();finishQuick()
    check(deletions==countBefore+1 and BS.char.history[1].status=="Deleted" and #lootCalls==0,"changed/closed loot, combat, lock or lost space cancels the follow-up without another deletion")
end
countBefore,target,need=resetQuick(true);assert(BS.QuickDropShown(target,need))
cursor={id=2,link="item:2"};finishQuick();cursor=nil;finishQuick()
check(#lootCalls==0,"using the cursor while deletion is pending cancels follow-up loot permanently")
countBefore,target,need=resetQuick(true)
local normalPickup=C_Container.PickupContainerItem
C_Container.PickupContainerItem=function()cursor={id=2,link="item:2"}end
check(not BS.QuickDropShown(target,need) and deletions==countBefore and not BS.pendingDisposal,"cursor pickup mismatch cannot delete or schedule loot")
C_Container.PickupContainerItem=normalPickup
countBefore,target,need=resetQuick(true);assert(BS.QuickDropShown(target,need))
items[1]={itemID=1,hyperlink="item:1",stackCount=2,guid="quick-a"};finishQuick()
check(#lootCalls==0 and BS.char.history[1].status=="Requested","unconfirmed disposal never triggers loot")
BS.CancelDisposal("client did not delete");finishQuick()
check(#lootCalls==0 and not BS.char.history[1].lootAfterDrop,"cancelled disposal clears its one-shot loot request")
countBefore,target,need=resetQuick(true);assert(BS.QuickDropShown(target,need))
local normalLoot=LootSlot
function LootSlot(slot)lootCalls[#lootCalls+1]=slot;error("client rejected loot")end
finishQuick();finishQuick();LootSlot=normalLoot
check(#lootCalls==1 and BS.char.history[1].status=="Deleted","native loot rejection is contained and is not retried or reported as successful loot")
check(not BS.QuickDropShown(nil),"empty selection is harmless")
local navLoot={}
itemData[5]={name="Second loot",price=40,class=7,quality=1,usable=true}
itemData[6]={name="Third loot",price=50,class=7,quality=1,usable=true}
facts[5]={known=true,keep={tags={"vendor"},line="No current use"}}
facts[6]={known=true,keep={tags={"vendor"},line="No current use"}}
function GetNumLootItems()return #navLoot end
function GetLootSlotLink(slot)return navLoot[slot] and navLoot[slot].link end
function GetLootSlotInfo(slot)
    local loot=navLoot[slot]
    if loot then return 133784,data(loot.link).name,loot.quantity,nil,nil,false end
end
function GetLootSourceInfo(slot)return "navigation-corpse-"..slot,1 end
local function resetNavigation()
    navLoot={{link="item:4",quantity=1},{link="item:5",quantity=1},{link="item:6",quantity=1}}
    return resetQuick(true)
end
do
    -- BAG_UPDATE_DELAYED fires after deletion, before the loot fills that slot.
    local oldAuto=BS.db.lootHelper
    countBefore=resetNavigation()
    BS.db.lootHelper,BS.guidanceManual,BS.db.confirmDrop=true,false,false
    BS.Scan()
    BS.loot.drop.scripts.OnClick()
    finishQuick()
    BS.Scan()
    check(#lootCalls==1 and not BS.loot:IsShown(),"wait for the selected loot to occupy the free slot")
    table.remove(navLoot,1)
    for i=1,3 do
        if not items[i] then items[i]={itemID=4,hyperlink="item:4",stackCount=1,isBound=false,guid="collected"} end
    end
    BS.events.scripts.OnEvent(BS.events,"LOOT_SLOT_CLEARED",1)
    finishQuick()
    BS.Scan()
    check(BS.loot:IsShown() and BS.loot.need.id==5,"automatic helper resumes after the first pickup")
    BS.loot.leave.scripts.OnClick()
    check(BS.loot.need.id==6 and deletions==countBefore+1 and #lootCalls==1,"third loot available without chaining actions")
    BS.loot:Hide()
    BS.Scan()
    check(not BS.loot:IsShown(),"explicit dismissal still lasts for this visit")
    resetNavigation()
    BS.guidanceManual=false
    local slotInfo=GetLootSlotInfo
    GetLootSlotInfo=function(i)
        local icon,name,quantity=slotInfo(i)
        return icon,name,quantity,nil,nil,i~=1
    end
    BS.Scan()
    local firstRetry=#timers+1
    BS.loot.leave.scripts.OnClick()
    GetLootSlotInfo=slotInfo
    check(not BS.loot:IsShown() and timers[firstRetry],"locked drops wait without closing the visit")
    timers[firstRetry].fn()
    check(BS.loot:IsShown() and BS.loot.need.id==5,"leaving one item resumes when the others unlock")
    BS.loot:Hide()
    timers[firstRetry+1].fn()
    check(not BS.loot:IsShown(),"a delayed check respects explicit dismissal")
    BS.db.lootHelper=oldAuto
end
countBefore=resetNavigation()
check(BS.loot.need.id==4 and BS.loot.incomingCard.position.text=="1/3" and BS.loot.incomingCard.next.enabled,"incoming loot has a separate Next control and count")
do
    local loot,bag=BS.loot.incomingCard,BS.loot.carriedCard
    for _,arrow in ipairs({loot.prev,loot.next}) do
        check(arrow:IsShown() and arrow.fill[4]==1 and arrow.fill[3]>arrow.fill[2] and arrow.caption.textColor[3]==1,"both loot arrows are visibly highlighted before hover")
    end
    check(loot.position:IsShown() and loot.position.textColor[3]>loot.position.textColor[2],"multi-loot count uses the loot accent")
    check(bag.prev.fill[4]==0 and bag.next.fill[4]==0,"bag paging stays quiet")
end
check(BS.loot.incomingCard.next.parent==BS.loot.incomingCard and BS.loot.incomingCard.next.point[1]=="TOPRIGHT" and BS.loot.carriedCard.next.parent==BS.loot.carriedCard and BS.loot.carriedCard.next.point[1]=="TOPRIGHT","both navigation controls stay on their own item cards")
local firstDrop=BS.loot.target.id
BS.loot.incomingCard.prev.scripts.OnClick()
check(BS.loot.need.id==6 and BS.loot.incomingCard.position.text=="3/3" and BS.loot.target.id==firstDrop,"previous loot wraps without changing the bag item")
BS.loot.incomingCard.next.scripts.OnClick()
BS.loot.carriedCard.prev.scripts.OnClick();BS.loot.carriedCard.next.scripts.OnClick()
check(BS.loot.target.id==firstDrop and BS.loot.need.id==4 and #lootCalls==0 and deletions==countBefore,"both header pagers only navigate")
check(BS.loot.drop.parent==BS.loot.carriedCard and BS.loot.leave.parent==BS.loot.incomingCard and BS.loot.actions.parent==BS.loot.carriedCard and not BS.loot.keep,"no one-click Keep on loot cards")
do
    local menu,ctrl,called=BS.ShowItemMenu,IsControlKeyDown
    local item=BS.loot.row.item
    local ignored,released=BS.char.ignored[item.id],BS.char.releasedKeeps[item.id]
    BS.ShowItemMenu=function(r)called=r end
    IsControlKeyDown=function()return true end
    check(not BS.QuickItemClick(BS.loot.row,"RightButton"),"modified right click passes through without changing advice")
    BS.loot.actions.scripts.OnClick(BS.loot.actions)
    check(called==BS.loot.row and ignored==BS.char.ignored[item.id] and released==BS.char.releasedKeeps[item.id],"Actions opens the named stack without changing protection")
    BS.ShowItemMenu,IsControlKeyDown=menu,ctrl
end
BS.loot.incomingCard.next.scripts.OnClick()
check(BS.loot.need.id==5 and BS.loot.incomingCard.position.text=="2/3" and BS.loot.target.id==firstDrop,"Next loot changes incoming item independently of the compatible carried candidate")
BS.Scan()
check(BS.loot.need.id==5 and BS.loot.incomingCard.row.item.id==5,"rescans preserve the selected incoming item and update its actual comparison")
BS.loot.carriedCard.next.scripts.OnClick()
check(BS.loot.need.id==5 and BS.loot.target.id~=firstDrop and BS.loot.carriedCard.position:IsShown(),"Next drop changes carried candidate without changing selected loot")
BS.loot.incomingCard.next.scripts.OnClick();BS.loot.incomingCard.next.scripts.OnClick()
check(BS.loot.need.id==4 and BS.loot.incomingCard.position.text=="1/3","Next loot wraps across the full blocked-loot list")
check(deletions==countBefore and #lootCalls==0,"both Next controls and rescans are review-only")
local normalHelps=BS.LootDropHelps
BS.LootDropHelps=function(item,loot)return normalHelps(item,loot) and (loot.id~=5 or item.id==2)end
BS.loot.incomingCard.next.scripts.OnClick()
check(BS.loot.need.id==5 and BS.loot.target.id==2,"incoming selection rebuilds compatible drop candidates")
BS.LootDropHelps=normalHelps
navLoot[2].quantity=2;BS.Scan()
check(BS.loot.need.id==5 and BS.loot.need.quantity==2,"changed incoming counts are refreshed before a disposal is requested")
table.remove(navLoot,2);BS.Scan()
check(BS.loot.need.id==6 and BS.loot.incomingCard.position.text=="2/2","removed selected loot advances to the next available incoming item")
BS.events.scripts.OnEvent(BS.events,"LOOT_CLOSED")
BS.events.scripts.OnEvent(BS.events,"LOOT_OPENED");BS.Scan()
check(BS.loot.need.id==4 and BS.loot.incomingCard.position.text=="1/2","a new loot visit resets selection instead of inheriting an old index")
navLoot={navLoot[1]};BS.Scan()
check(not BS.loot.incomingCard.prev:IsShown() and not BS.loot.incomingCard.next:IsShown() and not BS.loot.incomingCard.position:IsShown(),"one blocked item hides the entire highlighted loot pager")
BS.lootOpen=false;BS.guidanceManual=true;BS.Scan()
check(not BS.loot.incomingCard.next.shown and not BS.loot.need,"manual review without incoming loot hides the Next loot control")
countBefore=resetNavigation();BS.db.confirmDrop=false
local actualAppraisal=BS.LootAppraisal
BS.LootAppraisal=function(need)
    local result=actualAppraisal(need);result.loss=0;result.unknown=false;return result
end
BS.RefreshGuidance()
check(BS.loot.recommended=="leave" and BS.loot.adviceTitle.text:find("Leave loot",1,true) and not BS.loot.subtitle,"lower-value loot promotes Leave loot without a conflicting drop prompt")
check(BS.loot.leave.fill[2]>BS.loot.drop.fill[2] and BS.loot.detailsButton.fill[4]==0,"leave recommendation has a colored control and details is quiet")
local function checkRecommendationColor(button)
    local title=BS.loot.adviceTitle.textColor
    check(title[2]>title[1] and button.fill[2]>button.fill[1] and button.fill[4]==1,"recommended title and button both use green")
end
local leaveTitle, leaveFill = BS.loot.adviceTitle.textColor, BS.loot.leave.fill
check(leaveTitle[1]>leaveTitle[2] and leaveTitle[2]>leaveTitle[3] and
    leaveFill[1]>leaveFill[2] and leaveFill[2]>leaveFill[3], "Leave loot heading and button use amber")
local bagRow=BS.loot.row
local savedReason,savedLetter=bagRow.reason,bagRow.letter
local savedGain,savedThreshold=bagRow.auctionGain,bagRow.auctionThreshold
bagRow.reason,bagRow.letter="Long auction explanation for item details","V"
bagRow.auctionGain,bagRow.auctionThreshold=-59,100
BS.RefreshGuidance()
check(BS.loot.carriedCard.reason.text=="Auction gain after costs: -59c\nMinimum gain: 1s 00c","Malachite comparison fits two concise lines")
check(bagRow.reason=="Long auction explanation for item details","card summary preserves the complete appraisal")
bagRow.reason,bagRow.letter=savedReason,savedLetter
bagRow.auctionGain,bagRow.auctionThreshold=savedGain,savedThreshold
local explanation,_,_,choice=BS.GuidanceAdvice({loss=15},{loss=1})
check(choice=="leave" and explanation:find("14c",1,true),"15c Malachite is worth keeping over 1c jerky")
local closed=0;local normalClose=CloseLoot;CloseLoot=function()closed=closed+1 end
BS.loot.leave.scripts.OnClick()
check(closed==0 and BS.loot.need.id==5 and BS.loot.incomingCard.position.text=="1/2","leaving one item preserves other loot")
BS.Scan();check(BS.loot.need.id==5 and #lootCalls==0 and deletions==countBefore,"left item stays skipped on rescan with no disposal")
BS.loot.incomingCard.next.scripts.OnClick();check(BS.loot.need.id==6,"other loot remains navigable")
BS.loot.incomingCard.next.scripts.OnClick();check(BS.loot.need.id==5,"left item stays out of the current visit")
BS.OpenGuidance();check(BS.loot.incomingCard.position.text=="2/3","manual reopening restores skipped loot")
local priorAuto=BS.db.lootHelper;BS.db.lootHelper=false
BS.loot.leave.scripts.OnClick();BS.loot.leave.scripts.OnClick()
check(BS.loot:IsShown() and closed==0 and BS.loot.need.id==4,"manual helper keeps the other loot available even with auto-open off")
BS.loot.leave.scripts.OnClick()
check(closed==1 and not BS.loot:IsShown() and deletions==countBefore,"last deliberate leave closes the reviewed visit")
BS.db.lootHelper=priorAuto;resetNavigation()
CloseLoot=normalClose
BS.LootAppraisal=function(need)local result=actualAppraisal(need);result.unknown=true;return result end
BS.RefreshGuidance();check(BS.loot.recommended=="details","unknown values recommend inspection")
checkRecommendationColor(BS.loot.detailsButton)
check(BS.loot.advice.textColor[1]>BS.loot.advice.textColor[2],"uncertain value warning uses amber")
BS.LootAppraisal=actualAppraisal
countBefore=resetNavigation();BS.db.confirmDrop=false
BS.RefreshGuidance()
check(BS.loot.recommended=="drop" and BS.loot.drop.caption.text=="Drop stack and loot","higher-value loot promotes the guarded exchange")
checkRecommendationColor(BS.loot.drop)
BS.loot.incomingCard.next.scripts.OnClick();BS.loot.drop.scripts.OnClick();finishQuick()
check(deletions==countBefore+1 and #lootCalls==1 and lootCalls[1]==2,"drop-and-loot follows the selected second incoming item rather than the first slot")
local remaining=0;for slot=1,3 do if items[slot] then remaining=remaining+1 end end
check(remaining==2,"selected-loot disposal does not chain into other carried stacks")
assert(loadfile((arg[2] or source.."/tests").."/guidance-ranking-cases.lua"))()(BS,{
    check=check,itemData=itemData,items=items,facts=facts,counts=function()return deletions+sales end,
})
assert(loadfile((arg[2] or source.."/tests").."/disenchant-cases.lua"))()(BS,{
    check=check,itemData=itemData,items=items,facts=facts,
    setCombat=function(v)combat=v end,setCursor=function(v)cursor=v end,
    counts=function()return deletions+sales end,
})
assert(loadfile((arg[2] or source.."/tests").."/quest-clutter-cases.lua"))()(BS,check)
assert(loadfile((arg[2] or source.."/tests").."/obsolete-quest-cases.lua"))()(BS,check,source)
assert(loadfile((arg[2] or source.."/tests").."/alt-bag-cases.lua"))()(BS,check)
assert(loadfile((arg[2] or source.."/tests").."/alt-equipment-cases.lua"))()(BS,check)
print("Passed "..checks.." provider, badges, loot-navigation, stable-target, secure-disenchant and disposal-history checks.")
