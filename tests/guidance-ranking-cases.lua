return function(BS, env)
    local check, itemData, items, facts = env.check, env.itemData, env.items, env.facts
    local before = env.counts()
    BS.lootOpen, BS.pendingDisposal = false, nil
    BS.char.ignored, BS.char.banked = {}, {}
    BS.char.releasedKeeps, BS.char.releasedQuestKeeps = {}, {}
    BS.db.evaluator = "practical"
    itemData[90001] = {name="Flimsy Chain Boots",price=3,class=4,quality=0,usable=true}
    itemData[1372] = {price=2,class=4,quality=0,usable=true}
    itemData[90003] = {name="Protected item",price=1,class=4,quality=0,usable=true}
    items[1] = {itemID=90001,hyperlink="item:90001",stackCount=1,isBound=false,guid="boots"}
    items[2] = {itemID=1372,hyperlink="item:1372",stackCount=1,isBound=false,guid="cloak"}
    items[3] = {itemID=90003,hyperlink="item:90003",stackCount=1,isBound=false,guid="kept"}
    facts[90001] = {known=true,keep={tags={"vendor"},line="No current use"}}
    facts[1372] = nil
    facts[90003] = {known=true,keep={always=true,tags={"keep"}}}
    BS.loot.target, BS.loot.candidateChosen = nil, nil
    BS.OpenGuidance()
    check(BS.loot.target.id==90001 and BS.loot.row.loss==3,"known 3c boots precede an unresolved cloak")
    itemData[1372].name = "Ragged Cloak"
    facts[1372] = {known=true,keep={tags={"vendor"},line="No current use"}}
    BS.Scan()
    check(BS.ranked[1].item.id==1372 and BS.ranked[1].loss==2,"real scan ranks the 2c cloak before the 3c boots")
    check(BS.loot.target.id==1372,"automatic recommendation follows the cheaper cloak after its data resolves")
    check(BS.loot.adviceTitle.text=="Recommended · Drop stack","cheapest eligible item is the recommended drop")
    local cloak=items[2]
    items[2]={itemID=90003,hyperlink="item:90003",stackCount=1,isBound=false,guid="kept-2"}
    BS.Scan()
    check(BS.loot.target.id==90001,"boots are the cheapest eligible stack before a cloak enters the bags")
    items[2]=cloak; BS.Scan()
    check(BS.loot.target.id==1372,"a newly carried 2c cloak replaces the old 3c recommendation")
    itemData[90001].price=1; BS.Scan()
    check(BS.loot.target.id==90001,"price changes update the automatic target without a bag-slot change")
    itemData[90001].price=3; BS.Scan()
    check(BS.loot.target.id==1372,"reversing the prices restores the cheapest current stack")
    BS.loot.carriedCard.next.scripts.OnClick()
    check(BS.loot.target.id==90001,"deliberate paging can inspect the 3c boots")
    check(BS.loot.adviceTitle.text=="Selected item · Drop stack" and not BS.loot.recommended,
        "a more expensive browsed item is not presented as the recommended drop")
    BS.Scan()
    check(BS.loot.target.id==90001,"rescan preserves an explicit browsed target")
    BS.loot:Hide(); BS.OpenGuidance()
    check(BS.loot.target.id==1372,"reopening Make room starts with the cheapest eligible stack")
    BS.loot.carriedCard.next.scripts.OnClick()
    items[1] = nil
    BS.Scan()
    check(BS.loot.target.id==1372 and not BS.loot.candidateChosen,"a vanished browsed item returns to automatic selection")
    items[1] = {itemID=90001,hyperlink="item:90001",stackCount=1,isBound=false,guid="boots-2"}
    itemData[90001].price=1
    BS.Scan()
    check(BS.loot.target.id==90001,"later cheaper stacks continue to update the automatic selection")
    BS.loot.carriedCard.next.scripts.OnClick()
    BS.loot.carriedCard.next.scripts.OnClick()
    check(BS.loot.target.id==90001 and BS.loot.recommended=="drop","paging back to the cheapest item restores its recommendation")
    BS.char.ignored[90001]=true
    BS.Scan()
    check(BS.loot.target.id==1372,"a protected cheaper item is excluded from recommendations")
    BS.char.ignored[1372]=true
    BS.Scan()
    check(BS.loot.row.lastResort and BS.loot.row.ignored and BS.loot.target.id==90001,"only Keeps left shows the cheapest Keep")
    check(#BS.ranked==1 and not BS.bySlot["0:1"].lastResort,"only the one last resort is offered without changing the item")
    local confirm=BS.db.confirmDrop
    BS.db.confirmDrop=true
    PopupData=nil
    BS.loot.drop.scripts.OnClick(BS.loot.drop,"LeftButton")
    check(PopupData and PopupData.target.id==90001 and not PopupDetail:find("Override",1,true),"opt-in confirmation treats a Keep like any other stack")
    PopupData=nil
    BS.char.ignored[1372]=nil
    BS.Scan()
    check(BS.loot.target.id==1372 and not BS.loot.row.lastResort,"ordinary option displaces a last resort on the next scan")
    check(env.counts()==before,"scanning, reopening and paging never dispose of any item")
    BS.char.ignored[1372]=true
    BS.db.confirmDrop=false
    BS.Scan()
    BS.loot.drop.scripts.OnClick(BS.loot.drop,"LeftButton")
    check(not PopupData and env.counts()==before+1 and not items[1] and items[2] and BS.char.ignored[90001],"one click discards only the cheapest Keep with no special prompt")
    BS.db.confirmDrop=confirm
    BS.char.ignored[1372]=nil
    BS.pendingDisposal=nil
end
