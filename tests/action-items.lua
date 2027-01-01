return function(BS,check,timers,items)
    local tree=ItemTreeAPI
    ItemTreeAPI=nil
    local slots,reads={},0
    local macroLink="|Hitem:2:0|h[Second item]|h"
    MAX_ACTION_BUTTONS=180
    function GetActionInfo(slot)
        reads=reads+1
        local v=slots[slot]
        if v then return v[1],v[2] end
    end
    function GetMacroItem(index)
        assert(index==12)
        return "Macro item",macroLink
    end
    local macroName="AutoDrink"
    function GetMacroInfo(index) assert(index==12);return macroName end
    local function fire(name,slot)
        check(BS.events.events[name],"registered "..name)
        BS.events.scripts.OnEvent(BS.events,name,slot)
    end
    local function drain()
        for i=1,12 do
            if #timers==0 then return end
            table.remove(timers,1).fn()
        end
        error("action updates looped")
    end
    local function row(i) return BS.bySlot["0:"..i] end
    BS.Initialize()
    BS.UpdateBroker=function() end
    BS.CreateUI()
    slots[1]={"spell",1}
    slots[180]={"item",2}
    BS.Scan()
    check(row(1).verdict=="Vendor" and row(2).verdict=="Keep","only an item button counts, including the last bar")
    check(row(2).reason:find("action bar",1,true) and BS.DetailText(row(2)):find("Action bar items",1,true),"explain the Keep rule")
    check(BS.BadgeLetter(nil,items[2],0,2,true)=="K","bag badge reflects the same decision")
    check(row(2).reason:find("slot 180") and row(2).reason:find("inactive pages"),"identify the actual paged slot")
    local n=reads
    BS.Scan(); BS.Scan()
    check(reads==n,"bag scans reuse action data")
    for i=1,100 do fire("ACTIONBAR_SLOT_CHANGED",1) end
    check(#timers==0 and reads<=n+100,"spell changes do not rescan bags or other buttons")
    slots[5]={"item",2};fire("ACTIONBAR_SLOT_CHANGED",5)
    slots[180]=nil;fire("ACTIONBAR_SLOT_CHANGED",180);drain()
    check(row(2).verdict=="Keep","moving an item keeps the remaining button")
    check(row(2).reason:find("slot 5") and not row(2).reason:find("180"),"a move refreshes the reason")
    slots[5]=nil;fire("ACTIONBAR_SLOT_CHANGED",5);drain()
    check(row(2).verdict=="Vendor","last button removed clears automatic advice")
    slots[9]={"macro",12};fire("ACTIONBAR_SLOT_CHANGED",9);drain()
    check(row(2).verdict=="Keep","macro with a resolved item link")
    check(row(2).reason:find("slot 9") and row(2).reason:find("AutoDrink"),"identify macro and slot")
    macroName="NewDrink";fire("UPDATE_MACROS");drain()
    check(row(2).reason:find("NewDrink"),"macro rename refreshes the reason")
    slots[1]={"item",2};fire("ACTIONBAR_SLOT_CHANGED",1);drain()
    check(row(2).reason:find("slot 1, action bar slot 9"),"both references shown")
    slots[1]=nil;fire("ACTIONBAR_SLOT_CHANGED",1);drain()
    GetMacroInfo=nil;fire("UPDATE_MACROS");drain()
    check(row(2).reason:find("macro #12"),"preserve macro reference without a readable name")
    macroLink="item:1";fire("UPDATE_MACROS");drain()
    check(row(1).verdict=="Keep" and row(2).verdict=="Vendor","macro change releases old item")
    macroLink=nil;fire("UPDATE_MACROS");drain()
    check(row(1).verdict=="Vendor","an unresolved macro is not a guess")
    slots[2]={"item",1};fire("ACTIONBAR_SLOT_CHANGED",0);drain()
    check(row(1).verdict=="Keep" and row(1).keep==2,"whole stack reserved after a full bar change")
    local copy=BS.Copy(row(1).item);copy.slot=4
    check(BS.EvaluateUsingProvider(copy,BS.context,BS.db).verdict=="Keep","another stack of the same item")
    check(BS.ranked[1].item.id~=1,"ordinary items are suggested first")
    BS.options.keepRules.scripts.OnClick()
    local toggle=BS.rulePanel.checks.keepActionBar
    check(toggle.checked,"default on")
    toggle.scripts.OnClick()
    check(row(1).verdict=="Vendor","turning off the rule removes its suggestion")
    BS.rulePanel.reset.scripts.OnClick()
    check(row(1).verdict=="Keep","reset restores it")
    BS.char.releasedKeeps[1]=true;BS.Scan()
    check(row(1).verdict=="Vendor","manual Stop keeping overrides the button")
    BS.char.releasedKeeps[1]=nil;BS.Scan()
    BS.atVendor=true
    check(BS.ValidateTarget(row(1).item,true),"a deliberate sale stays available")
    BS.atVendor=false
    ItemTreeAPI=tree
    for _,key in ipairs({"practical","legacy","itemtree"}) do
        BS.db.evaluator=key; BS.Scan()
        check(row(1).verdict=="Keep" and row(1).letter=="K","same advice with "..key)
    end
    BS.char.ignored[1]=true
    slots[2]=nil;fire("ACTIONBAR_SLOT_CHANGED",2);drain()
    check(row(1).ignored,"manual Keep survives unpinning")
end
