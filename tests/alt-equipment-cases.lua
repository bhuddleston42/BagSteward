return function(BS,check)
    local function gear(slot,id,loc,cls)
        return {id=id,link="item:"..id,name="Gear "..id,bag=0,slot=slot,count=1,guid="Item-"..slot,
            loaded=true,bound=false,equipLoc=loc,classID=cls,subClassID=0,requiredLevel=1,vendor=20,
            supplyFacts={known=true,keep={gear={upgrade=false},tags={"vendor"}}}}
    end
    local sword=gear(1,7001,"INVTYPE_2HWEAPON",2)
    local offhand=gear(2,7002,"INVTYPE_HOLDABLE",4)
    local ring,otherRing=gear(3,7003,"INVTYPE_FINGER",4),gear(4,7003,"INVTYPE_FINGER",4)
    local items={sword,offhand,ring,otherRing}
    local function offer(item,slot,slotName,gain)
        return {kind="equipment",guid="Alt1",name="Alt Kal",at=55,slot=slot,slotName=slotName,
            itemID=item.id,itemLink=item.link,gain=gain,reason="Upgrade for "..slotName..".",
            signature=item.link.."-"..slot.."-"..gain}
    end
    local mh=offer(sword,16,"Main hand",21)
    mh.blocksOffHand=true
    local oh=offer(offhand,17,"Off hand",10)
    local offers={[sword.link]={mh},[offhand.link]={oh},[ring.link]={offer(ring,11,"Finger",9)}}
    local scans,reads=0,0
    local recipients={{}}
    AltSteward={EquipmentUpgradeRecipients=function()scans=scans+1;return recipients end,
        EquipmentUpgradeSlots=function(link,roster)
            reads=reads+1
            assert(roster==nil or roster==recipients)
            return offers[link]
        end}
    BS.ReadItem=function(b,s)return b==0 and items[s] end
    BS.ReadCarriedItems=function()return items end
    BS.ItemTreeFacts=function(i)return i.supplyFacts end
    BS.Scan()
    local function row(i) return BS.bySlot["0:"..i] end
    check(scans==1 and reads==3,"score each distinct equipped-item link once per bag scan")
    check(row(1).altEquipmentUpgrade==mh and row(1).letter=="M" and row(1).reason:find("Alt Kal",1,true),
        "weapon gets named direct-mail advice")
    check(not row(2).altEquipmentUpgrade and row(2).letter=="V","a two-hander claims both hands")
    check(row(3).altEquipmentUpgrade and not row(4).altEquipmentUpgrade,"duplicate rings cannot claim the same finger slot")
    local before=reads
    check(BS.BadgeLetter(nil,{itemID=sword.id,hyperlink=sword.link},0,1,true)=="M" and reads==before,
        "equipment badge uses the scanned assignment without a new gear comparison")
    check(BS.BadgeLetter(nil,{itemID=sword.id},0,1)=="K","legacy badge keeps the reserved weapon safe")
    check(BS.IsKept(row(1)) and BS.IsProtected(row(1)),"ordinary vendor and make-room share the reservation")
    SlashCmdList.BAGSTEWARD("mail")
    check(#BS.VisibleRows()==2 and BS.review.lines[1].vendor.text=="Alt Kal","filter includes equipment and shows the recipient")
    local menu=BS.GetItemActions(row(1)).altMail
    check(menu.visible and menu.label=="Keep this item here","equipped-item opt out uses item wording")
    menu.run()
    check(row(1).altMailExcluded and row(1).letter=="K" and row(2).altEquipmentUpgrade==oh,
        "excluding the two-hander releases the off-hand slot")
    check(not BS.CanMailAltEquipment(sword,mh),"a sender exclusion vetoes staged gear")
    BS.GetItemActions(row(1)).altMail.run()
    check(row(1).letter=="M" and BS.CanMailAltEquipment(sword,mh),"undo restores recommendation and recipient validation")
    local proposed=BS.Copy(mh)
    mh.signature="new-equipped-item"
    check(not BS.CanMailAltEquipment(sword,proposed),"target gear change voids a prepared recommendation")
    local wrong=BS.Copy(mh);wrong.name="Somebody Else"
    check(not BS.CanMailAltEquipment(sword,wrong),"recipient-name mismatch invalidates an offer")
    local firstFinger=offers[ring.link][1]
    firstFinger.uniqueKey="category:12"
    local secondFinger=offer(ring,12,"Finger",8)
    secondFinger.uniqueKey=firstFinger.uniqueKey
    table.insert(offers[ring.link],secondFinger)
    BS.Scan()
    check(row(3).letter=="M" and row(4).letter=="V","unique rings cannot claim both slots on one recipient")
    local anotherAlt=BS.Copy(secondFinger);anotherAlt.guid="Alt2";anotherAlt.name="Other Kal"
    table.insert(offers[ring.link],anotherAlt)
    BS.Scan()
    check(row(4).altEquipmentUpgrade==anotherAlt,"unique rings can go to separate recipients")
    sword.bound=nil;BS.Scan();check(row(1).letter~="M" and not BS.CanMailAltEquipment(sword,mh),"unknown binding leaves gear local")
    sword.bound=false;sword.supplyFacts.keep.gear.upgrade=true;BS.Scan()
    check(row(1).letter=="K" and not BS.CanMailAltEquipment(sword,mh),"sender's own upgrade is protected")
    sword.supplyFacts.keep.gear.upgrade=false
    sword.supplyFacts.keep.gear.off=true;BS.Scan()
    check(row(1).letter=="M" and BS.CanMailAltEquipment(sword,mh),"turning off the sender's ItemTree gear scoring still permits a known alt upgrade")
    sword.supplyFacts.keep.gear.off=nil
    C_EquipmentSet={GetEquipmentSetIDs=function()return {3}end,GetItemIDs=function()return {[16]=sword.id}end}
    BS.Scan()
    check(not row(1).altEquipmentUpgrade and not BS.CanMailAltEquipment(sword,mh),"gear in a sender equipment set cannot be routed")
    C_EquipmentSet=nil
    oh.blocksMainHand=true;oh.gain=22
    BS.Scan()
    check(row(2).altEquipmentUpgrade==oh and not row(1).altEquipmentUpgrade,"higher ranked offhand blocks an incompatible two-hander")
    AltSteward=nil
    BS.Scan()
    check(row(2).letter~="M","missing optional Alt Steward keeps regular appraisal")
end
