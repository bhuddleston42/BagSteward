return function(BS,check)
    local calls=0
    local slots={{guid="Alt1",slot=1,at=100,name="Scout Kal",level=10,size=0},
        {guid="Alt2",slot=1,at=101,name="Weaver Kal",level=30,size=8}}
    AltSteward={BagUpgradeSlots=function() calls=calls+1; return slots end}
    BS.char={ignored={},banked={},releasedKeeps={},releasedQuestKeeps={}}
    BS.db=BS.Copy(BS.defaults)
    local function factsFor(size)
        return {known=true,keep={tags={"vendor"},bag={kind="normal",slots=size,keep=false}}}
    end
    local function bag(slot,size,required)
        return {id=12000+slot,name="Bag "..slot,bag=0,slot=slot,guid="bag-"..slot,
            loaded=true,bound=false,link="item:"..(12000+slot),count=1,classID=1,subClassID=0,
            requiredLevel=required,vendor=100,supplyFacts=factsFor(size)}
    end
    local one,two,three=bag(1,12,1),bag(2,16,20),bag(3,8,1)
    local carried={one,two,three}
    BS.ItemTreeFacts=function(it) return it.supplyFacts end
    BS.ReadCarriedItems=function() return carried end
    BS.ReadItem=function(b,s) return b==0 and carried[s] end
    BS.RebuildQuestNeeds=function() BS.questNeeds={active={},byID={},byName={},future={byID={},byName={}}} end
    BS.UpdateLoot=nil; BS.UpdateBroker=nil
    BS.Scan()
    local function row(i) return BS.bySlot["0:"..i] end
    check(calls==1,"fetch recipient slots only once per scan")
    check(row(1).verdict=="Send to alt" and BS.IsKept(row(1)) and row(1).reason:find("Scout Kal",1,true)
        and row(1).reason:find("empty bag slot",1,true) and row(1).reason:find("+12 slots",1,true),"normal review names the empty-slot recipient and gain")
    local assigned=row(1).altBagUpgrade
    check(assigned.guid=="Alt1" and assigned.name=="Scout Kal" and assigned.slot==1 and assigned.at==100
        and assigned.size==0 and assigned.capacity==12 and assigned.itemID==one.id,"mail receives structured identity and observed capacities")
    check(row(2).reason:find("Weaver Kal",1,true) and row(2).reason:find("8-slot bag",1,true)
        and row(2).reason:find("16-slot bag",1,true) and row(2).reason:find("+8 slots",1,true),"required level and replacement size shape upgrade advice")
    check(row(3).verdict=="Vendor" and #BS.ranked==1 and BS.ranked[1]==row(3),"one reserved copy per slot; other items remain ordinary candidates")
    check(BS.BadgeLetter(one.supplyFacts,{itemID=one.id,hyperlink=one.link},0,1,true)=="M"
        and BS.ProviderDetail(row(2)):find("Weaver Kal",1,true),"bag badge and details share the recommendation")
    check(BS.BadgeLetter(one.supplyFacts,{itemID=one.id,hyperlink=one.link},0,1)=="K","old letter-only companion safely receives Keep")
    check(BS.BadgeText(row(1)):find("Mail-Icon",1,true),"review badge renders native mail art")
    local paint
    Baganator={API={RegisterCornerWidget=function(_,_,fn)paint=fn end}}
    BS.bagRegistered=nil;BS.RegisterBaganator()
    local widget={label={SetText=function(self,text)self.text=text end}}
    check(paint(widget,{itemID=one.id,itemLocation={bagID=0,slotIndex=1},guid=one.guid})
        and widget.label.text:find("Mail-Icon",1,true),"Baganator paints the mail envelope on the reserved copy")
    check(not paint(widget,{itemID=one.id,itemLocation={bagID=0,slotIndex=1},guid="recycled"}),"Baganator refuses a stale slot identity")
    Baganator=nil
    check(BS.CanMailAltBag(one,assigned),"recheck validates specifically promised recipient")
    local invalid=BS.Copy(assigned);invalid.guid="Imposter"
    check(not BS.CanMailAltBag(one,invalid),"different character sharing the observed name rejected")
    invalid=BS.Copy(assigned);invalid.slot=4;check(not BS.CanMailAltBag(one,invalid),"different target slot rejected")
    local attached=BS.Copy(one);attached.bag,attached.slot=nil,nil
    check(BS.CanMailAltBag(attached,assigned),"attachment rechecks its original recipient without scanning the former bag slot")
    slots[1].size=12
    check(not BS.CanMailAltBag(attached,assigned),"attached bag loses route if recipient already upgraded")
    slots[1].size=0
    local questReader=BS.GetQuestUse
    BS.GetQuestUse=function()return {blocked=true}end
    check(not BS.CanMailAltBag(attached,assigned),"new native quest reservation vetoes an attached bag")
    BS.GetQuestUse=questReader
    local futureReader=BS.FutureQuestReason
    BS.FutureQuestReason=function()return "Needed by guide"end
    check(not BS.CanMailAltBag(attached,assigned),"new guide reservation vetoes an attached bag")
    BS.FutureQuestReason=futureReader
    BS.char.banked[one.id]=true
    check(not BS.CanMailAltBag(attached,assigned),"an explicit bank choice vetoes an attached bag")
    BS.char.banked[one.id]=nil
    local bridge={IsKeep=function()return false end}
    DaylightUI={GetModule=function()return {ns={ItemTree=bridge}} end}
    BS.originalItemTreeIsKeep=nil; BS.ConnectEvaluator()
    check(bridge.IsKeep({itemId=one.id}) and not bridge.IsKeep({itemId=three.id}),"Daylight vendor honors the recorded reserve")
    DaylightUI=nil;BS.originalItemTreeIsKeep=nil
    local target={id=three.id,link=three.link,bag=0,slot=3,count=1,guid=three.guid}
    slots[3]={guid="Alt3",slot=2,at=100,name="Third Kal",level=25,size=6}
    BS.atVendor=true
    local valid,why=BS.ValidateTarget(target,true)
    check(not valid and why:find("Third Kal",1,true),"pending vendor action sees a newly learned recipient slot")
    valid,why=BS.ValidateTarget(target,false)
    check(not valid and why:find("+2 slots",1,true),"pending drop also rebuilds the reservation")
    slots[3]=nil
    check(BS.ValidateTarget(target,true)~=nil,"upgraded recipients release unnecessary copies")
    local duplicate=BS.Copy(one)
    duplicate.slot,duplicate.guid=3,"duplicate"
    carried={one,two,duplicate};BS.Scan()
    check(row(1).altBagUpgrade and row(3).letter=="V","identical bag copies compete for actual recipient slots")
    check(BS.BadgeLetter(one.supplyFacts,{itemID=one.id,hyperlink=one.link},0,3)=="V",
        "unreserved duplicate has its own exact-slot badge")
    local stale=BS.Copy(one);stale.guid="replacement"
    check(not BS.EvaluateUsingProvider(stale,BS.context,BS.db,one.supplyFacts).altBagUpgrade,"reused slot does not inherit a reservation")
    SlashCmdList.BAGSTEWARD("mail")
    check(BS.filter=="Send to alt" and #BS.VisibleRows()==2,"slash command opens Send to alt filter")
    check(BS.review.headers.vendor.label.text=="Recipient" and BS.review.lines[1].vendor.text==BS.review.lines[1].row.altBagUpgrade.name,
        "compact review shows the named recipient")
    local menu=BS.GetItemActions(row(1))
    check(menu.altMail.visible and menu.altMail.enabled and menu.altMail.label=="Keep this bag here","filter offers a copy-specific exclusion")
    menu.altMail.run()
    check(row(1).letter=="K" and row(1).altMailExcluded and not row(1).altBagUpgrade and row(3).letter=="M","only excluded copy stays here; identical spare can take its place")
    check(#BS.VisibleRows()==3 and not BS.CanMailAltBag(attached,assigned),"excluded copy stays visible for undo and in-flight mail is vetoed")
    BS.char.banked[one.id]=true;BS.Scan();check(row(1).verdict=="Keep" and row(1).altMailExcluded,"local exclusion wins over generic bank routing");BS.char.banked[one.id]=nil
    BS.char.releasedKeeps[one.id]=true;BS.Scan();check(row(1).letter=="K","local exclusion survives generic release of other copies");BS.char.releasedKeeps[one.id]=nil
    local saved=BS.Copy(BS.char.altMailExclusions);BS.char.altMailExclusions=saved
    one.slot,duplicate.slot=3,1;carried={duplicate,two,one};BS.Scan()
    check(row(3).altMailExcluded and row(1).letter=="M","saved exclusion follows item GUID through bag moves")
    check(not BS.SetAltBagExcluded({item=stale,altBagUpgrade=assigned},true),"stale menu cannot exclude replacement")
    local restore=BS.GetItemActions(row(3)).altMail
    check(restore.visible and restore.label:find("Allow this bag",1,true),"excluded copy has an undo action")
    restore.run();check(not BS.IsAltBagExcluded(one),"undo clears only this exclusion")
    one.slot,duplicate.slot=1,3;one.guid,duplicate.guid=nil,nil;carried={one,two,duplicate};BS.Scan()
    menu=BS.GetItemActions(row(1));check(menu.altMail.label:find("all copies",1,true),"missing GUID explicitly describes item-wide fallback")
    menu.altMail.run();check(row(1).altMailExcluded and row(3).altMailExcluded,"item-wide fallback covers identical bags")
    BS.GetItemActions(row(3)).altMail.run();check(not row(1).altMailExcluded and not row(3).altMailExcluded,"fallback undo restores eligibility")
    one.guid="bag-1"
    carried={one}
    local function scan() BS.Scan(); return row(1) end
    local function guard(label,mutate,restore)
        mutate(); check(not scan().altBagUpgrade,label); restore()
    end
    local k=one.supplyFacts.keep
    for _,flag in ipairs({"off","never","always","camp","toy"}) do
        guard("respects "..flag,function()k[flag]=true end,function()k[flag]=nil end)
    end
    guard("immediate action preserved",function()k.action={now=true}end,function()k.action=nil end)
    guard("gear upgrade preserved",function()k.gear={upgrade=true}end,function()k.gear=nil end)
    guard("sender bag upgrade preserved",function()k.bag.keep=true end,function()k.bag.keep=false end)
    k.bag.keep,k.bag.spare,k.marked=true,true,true
    check(scan().altBagUpgrade,"specific alt can use transferable bag marked spare for bank or alts")
    k.bag.keep,k.bag.spare,k.marked=false,nil,nil
    guard("bound bags stay local",function()one.bound=true end,function()one.bound=false end)
    guard("unknown binding stays local",function()one.bound=nil end,function()one.bound=false end)
    guard("specialty bags excluded",function()k.bag.kind="herb" end,function()k.bag.kind="normal" end)
    guard("unknown capacity excluded",function()k.bag.slots=nil end,function()k.bag.slots=12 end)
    guard("unknown item facts excluded",function()one.supplyFacts.known=false end,function()one.supplyFacts.known=true end)
    guard("unknown required level excluded",function()one.requiredLevel=nil end,function()one.requiredLevel=1 end)
    guard("unique bags excluded",function()C_Item.GetItemUniquenessByID=function()return true end end,function()C_Item.GetItemUniquenessByID=nil end)
    guard("quest reserves preserved",function()one.quest=true end,function()one.quest=false end)
    guard("manual Keep preserved",function()BS.char.ignored[one.id]=true end,function()BS.char.ignored[one.id]=nil end)
    BS.char.banked[one.id]=true;check(scan().letter=="B","manual Bank remains B");BS.char.banked[one.id]=nil
    BS.char.releasedKeeps[one.id]=true;check(scan().letter=="V","manual Stop keeping wins");BS.char.releasedKeeps[one.id]=nil
    BS.db.evaluator="itemtree";check(scan().letter=="V","strict ItemTree does not apply Practical reservations");BS.db.evaluator="practical"
    slots={{guid="Alt1",slot=1,at=100,name="Same Kal",size=12,level=30},{guid="Alt2",slot=1,at=100,name="Larger Kal",size=16,level=30}}
    check(scan().letter=="V","equal and larger equipped bags do not reserve a spare")
    local last=calls;one.bound=true;scan();check(calls==last,"no roster reads without an eligible bag");one.bound=false
    AltSteward={BagUpgradeSlots=function()error("not ready")end};check(scan().letter=="V","unavailable roster preserves existing evaluation")
    AltSteward=nil;check(scan().letter=="V","Bag Steward works independently")
end
