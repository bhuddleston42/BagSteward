return function(BS,check)
    local control,shift=IsControlKeyDown,IsShiftKeyDown
    local use,pickup=C_Container.UseContainerItem,C_Container.PickupContainerItem
    local oldVendor,confirm=BS.atVendor,BS.db.confirmSell
    local oldPopup=StaticPopup_Show
    local sold,prompt=0,nil
    IsControlKeyDown=function() return true end
    IsShiftKeyDown=function() return true end
    C_Container.PickupContainerItem=function() error("sell shortcut reached the deletion path") end
    C_Container.UseContainerItem=function(bag,slot)
        assert(bag==0 and slot==(sold==0 and 3 or 1),"sold the wrong stack")
        sold=sold+1
    end
    StaticPopup_Show=function(key) prompt=key end
    local row=BS.bySlot["0:1"]
    BS.db.confirmSell=true
    BS.atVendor=false
    check(BS.QuickItemClick(row,"LeftButton") and sold==0 and not prompt,"combined click away from vendor is consumed without disposal")
    BS.atVendor=true
    BS.QuickItemClick(BS.bySlot["0:3"],"LeftButton")
    check(sold==1 and not prompt,"combined click sells the chosen Keep with no extra prompt")
    BS.pendingDisposal=nil
    local stale=BS.Copy(row)
    stale.item.count=stale.item.count+1
    BS.QuickItemClick(stale,"LeftButton")
    check(sold==1 and not prompt,"combined click rejects a stale stack")
    BS.QuickItemClick(row,"LeftButton")
    check(sold==2 and not prompt,"combined click sells the exact stack without a popup when confirmations are enabled")
    IsShiftKeyDown=function() return false end
    BS.QuickItemClick(row,"LeftButton")
    check(sold==2 and prompt=="BAGSTEWARD_SELL","plain control-click respects the sale confirmation preference")
    BS.pendingDisposal=nil
    BS.atVendor,BS.db.confirmSell=oldVendor,confirm
    StaticPopup_Show=oldPopup
    IsControlKeyDown,IsShiftKeyDown=control,shift
    C_Container.UseContainerItem,C_Container.PickupContainerItem=use,pickup
end
