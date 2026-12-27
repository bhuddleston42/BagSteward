-- Run in a fresh copy of the UI harness. Start without optional addons.
return function(BS,check,timers,items,data)
    local tree=ItemTreeAPI
    ItemTreeAPI=nil
    BS.Initialize()
    BS.UpdateBroker=function() end
    BS.CreateUI()
    local f=BS.loot
    ERR_INV_FULL,ERR_BAG_FULL,ERR_LOOT_NO_SPACE="inventory full","bag full","no room"
    local count,locked,kind=1,false,1
    data[783]={name="Light Hide",price=50,class=7,quality=1}
    function GetNumLootItems() return count end
    function GetLootSlotType() return kind end
    function GetLootSlotInfo() return 133784,"Light Hide",1,nil,1,locked end
    function GetLootSlotLink() return "item:783" end
    function LootSlot() error("must not loot on a timer") end
    function CloseLoot() error("must not close on a timer") end
    local function fire(event,...)
        check(BS.events.events[event],"missing "..event)
        BS.events.scripts.OnEvent(BS.events,event,...)
    end
    local function drain()
        for i=1,24 do
            if #timers==0 then return end
            table.remove(timers,1).fn()
        end
        error("rechecks did not stop")
    end
    do
        local before=#timers
        for i=1,533 do fire("ITEM_DATA_LOAD_RESULT",i,true) end
        fire("GET_ITEM_INFO_RECEIVED",1,true)
        fire("UNIT_SPELLCAST_SUCCEEDED","target","other",13262)
        fire("UNIT_SPELLCAST_START","player","other",1234)
        check(#timers==before,"unrelated item and spell traffic must not rescan inventory")
        local requests=0
        local request=C_Item.RequestLoadItemDataByID
        C_Item.RequestLoadItemDataByID=function() requests=requests+1 end
        local old=data[1]
        data[1]=nil
        BS.ReadItem(0,1); BS.ReadItem(0,1)
        fire("ITEM_DATA_LOAD_RESULT",1,false)
        fire("GET_ITEM_INFO_RECEIVED",1,true)
        check(requests==1 and #timers==before,"unresolved items do not loop")
        data[1]=old
        fire("ITEM_DATA_LOAD_RESULT",1,true)
        check(#timers==before+1,"a resolved carried item wakes the scanner")
        drain()
        fire("GET_ITEM_INFO_RECEIVED",1,true)
        check(#timers==0,"a duplicate completion cannot restart a scan")
        C_Item.RequestLoadItemDataByID=request
    end
    local function hideSeen()
        return f:IsShown() and f.need and f.need.id==783 and f.row
    end
    local function close()
        fire("LOOT_CLOSED")
        drain()
        check(not f:IsShown(),"closed visit stays closed")
    end

    locked=true
    fire("LOOT_OPENED")
    fire("UI_ERROR_MESSAGE",1,ERR_INV_FULL)
    drain()
    check(f:IsShown() and not f.need,"full bags still show Make room if the only loot is locked")
    locked=false
    fire("LOOT_SLOT_CHANGED",1)
    drain()
    check(hideSeen(),"unlocked Light Hide becomes an actionable comparison")
    close()

    locked=true
    fire("LOOT_OPENED")
    table.remove(timers,1).fn()
    locked=false
    drain()
    check(hideSeen(),"lock clears without a bag change or a second click")
    close()

    count=0
    fire("LOOT_OPENED")
    table.remove(timers,1).fn()
    count=1
    drain()
    check(hideSeen(),"late loot slots recover")
    close()

    fire("LOOT_READY")
    fire("UI_ERROR_MESSAGE",ERR_BAG_FULL)
    fire("LOOT_OPENED")
    drain()
    check(hideSeen() and BS.inventoryFull,"early full error survives open")
    f:Hide()
    fire("UI_ERROR_MESSAGE",1,ERR_INV_FULL)
    fire("LOOT_SLOT_CHANGED",1)
    drain()
    check(not f:IsShown(),"dismissal survives a retry")
    close()

    fire("UI_ERROR_MESSAGE",1,ERR_LOOT_NO_SPACE)
    drain()
    check(hideSeen(),"a rejected click recovers a missed open with actual loot")
    close()

    local old=items[1]
    items[1]={itemID=783,hyperlink="item:783",stackCount=3,isBound=false,guid="partial"}
    fire("LOOT_OPENED")
    drain()
    check(not f:IsShown(),"ordinary loot fits a partial stack")
    fire("UI_ERROR_MESSAGE",1,ERR_BAG_FULL)
    drain()
    check(f:IsShown() and not f.need and f.recommended~="drop","a server rejection overrides predicted room without promising a swap")
    fire("LOOT_SLOT_CLEARED",1)
    drain()
    check(not f:IsShown(),"full warning expires after successful pickup")
    items[1]=old
    close()

    locked=true
    fire("LOOT_OPENED")
    drain()
    check(not f:IsShown(),"locked loot alone does not recommend dropping anything")
    LE_GAME_ERR_INV_FULL=888
    fire("UI_ERROR_MESSAGE",888,"localized message")
    table.remove(timers,1).fn()
    check(f:IsShown(),"numeric full error after the initial checks")
    locked=false
    drain()
    check(hideSeen(),"a later failed click gets its own unlock checks")
    items[1]=nil
    fire("BAG_UPDATE_DELAYED",0)
    drain()
    check(not f:IsShown() and not BS.inventoryFull,"making room clears the previous rejection")
    items[1]=old
    close()

    count=0
    fire("UI_ERROR_MESSAGE",1,ERR_INV_FULL)
    drain()
    check(not f:IsShown() and not BS.lootOpen,"unrelated full error outside loot")
    count,kind=1,2
    fire("LOOT_OPENED")
    fire("UI_ERROR_MESSAGE",1,ERR_INV_FULL)
    drain()
    check(not f:IsShown(),"no Make room for currency alone")
    close()

    kind,locked=1,true
    fire("LOOT_OPENED")
    table.remove(timers,1).fn()
    close()
    locked=false
    BS.db.lootHelper=false
    fire("LOOT_OPENED")
    fire("UI_ERROR_MESSAGE",1,ERR_INV_FULL)
    drain()
    check(not f:IsShown(),"auto-open preference is honored")
    close()
    BS.db.lootHelper=true
    ItemTreeAPI=tree
    fire("LOOT_READY")
    drain()
    check(hideSeen(),"ready-only loot with optional provider")
    close()
end
