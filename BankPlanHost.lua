local _, BS = ...
local P = BS.BankPlanner

function P.Settings()
    BS.char.bankPlan = BS.char.bankPlan or {mode="Auto", floors={}, slots=5}
    return BS.char.bankPlan
end

local function rosterKey()
    local player=UnitGUID("player")
    return table.concat({player and player:match("^Player%-(%d+)%-") or GetRealmName() or "",
        UnitFactionGroup("player") or "",AltSteward and AltSteward.CurrentRuleset and AltSteward.CurrentRuleset() or ""},"/")
end

function P.SetMode(mode)
    local key=rosterKey()
    BS.db.plannerBankers=BS.db.plannerBankers or {}
    if mode=="On" then BS.db.plannerBankers[key]=UnitGUID("player")
    elseif BS.db.plannerBankers[key]==UnitGUID("player") then BS.db.plannerBankers[key]=nil end
    P.Settings().mode=mode
end

local function bankerStatus()
    local api=MailStewardOrderAPI
    local ok,status=false,nil
    if api and api.MaterialStatus then ok,status=pcall(api.MaterialStatus) end
    if not ok or type(status)~="table" then status={} end
    local chosen=BS.db.plannerBankers and BS.db.plannerBankers[rosterKey()]
    return chosen or status.bankGUID,status
end

function P.Active()
    if not BS.initialized or not BS.char then return false end
    local mode=P.Settings().mode
    if mode=="Off" then return false end
    local guid=bankerStatus()
    return guid~=nil and guid==UnitGUID("player")
end

local function bankContainers()
    if not P.atBank then return {} end
    local kind=Enum and Enum.BankType and Enum.BankType.Character
    if kind and C_Bank and C_Bank.FetchPurchasedBankTabData and C_Bank.CanViewBank then
        if not C_Bank.CanViewBank(kind) then return {} end
        local tabs=C_Bank.FetchPurchasedBankTabData(kind)
        if tabs and #tabs>0 then
            local ids={}
            for _,tab in ipairs(tabs) do if tab.ID then ids[#ids+1]=tab.ID end end
            return ids
        end
    end
    local ids={BANK_CONTAINER or -1}
    for n=1,(NUM_BANKBAGSLOTS or 7) do ids[#ids+1]=(NUM_BAG_SLOTS or 4)+n end
    return ids
end

local function protection(item,row)
    if BS.char.ignored[item.id] then return "Marked Keep.", "Keep", "K" end
    if BS.IsAltBagExcluded and BS.IsAltBagExcluded(item) then return "You chose to keep this item here.","Keep","K" end
    if BS.char.banked[item.id] then return "Marked Keep in bank.", "Bank", "B" end
    if row and (row.ignored or row.questKeep or row.protectedTool or row.protectedByProvider
        or row.supplyReserve or row.altBagUpgrade or row.altEquipmentUpgrade) then
        return row.reason or "Protected by Bag Steward.",row.verdict,row.letter
    end
    if item.quest or item.tool then return "Quest item or profession tool.", "Keep","K" end
end

local function marketQuote(item)
    local q=BS.GetQuote(item) or {}
    local vendors=BS.db.bankPlanVendors
    local record=vendors and vendors[rosterKey()]
    local offer=record and record[item.id]
    if offer and time()-offer.at<=7*86400 then q.vendorBuy=offer.unit end
    return q
end

-- Record only repeatable, gold-only purchases. Limited stock is never treated
-- as a guaranteed cheap way to replace an ingredient later.
local function observeMerchant()
    if not BS.db or not GetMerchantNumItems or not GetMerchantItemID then return end
    local key=rosterKey()
    BS.db.bankPlanVendors=BS.db.bankPlanVendors or {}
    local book=BS.db.bankPlanVendors[key] or {}
    BS.db.bankPlanVendors[key]=book
    for index=1,GetMerchantNumItems() do
        local id=GetMerchantItemID(index)
        local price,count,available,extended,usable
        if C_MerchantFrame and C_MerchantFrame.GetItemInfo then
            local info=C_MerchantFrame.GetItemInfo(index)
            if info then
                price,count,available,extended,usable=info.price,info.stackCount,info.numAvailable,info.hasExtendedCost,info.isPurchasable
            end
        elseif GetMerchantItemInfo then
            local _,_,p,n,a,purchasable,_,ext=GetMerchantItemInfo(index)
            price,count,available,extended,usable=p,n,a,ext,purchasable
        end
        if id and available==-1 and not extended and usable~=false and price and price>0 and count and count>0 then
            local unit=price/count
            local old=book[id]
            if not old or unit<=old.unit or time()-old.at>7*86400 then book[id]={unit=unit,at=time()} end
        end
    end
end

local function stockRow(item,bank,row)
    local why,decision,badge=protection(item,row)
    return {item=item,bank=bank,quote=marketQuote(item),protection=why,verdict=decision,letter=badge}
end

local skillLines={["First Aid"]=129,Blacksmithing=164,Leatherworking=165,Alchemy=171,Cooking=185,
    Mining=186,Tailoring=197,Engineering=202,Enchanting=333,Jewelcrafting=755,Inscription=773}
local function skillsFor(c)
    if c.skills and (c.skillsAt or 0)>=(c.professionsAt or 0) then return c.skills,c.skillsAt end
    if type(c.professions)=="string" then
        local skills={}
        for name,rank,cap in c.professions:gmatch("([^;]+) (%d+)/(%d+)") do
            name=name:match("^%s*(.-)%s*$")
            skills[#skills+1]={name=name,line=skillLines[name],rank=tonumber(rank),maximum=tonumber(cap)}
        end
        if #skills>0 then return skills,c.professionsAt end
    end
    return c.skills,c.skillsAt
end

local function rosterFor(bankGUID)
    local alt=AltSteward
    local roster,bank={},nil
    if not (alt and alt.db and alt.Characters and alt.Inventory) then return roster end
    local player=UnitGUID("player")
    local realm=player and player:match("^Player%-(%d+)%-")
    local rules=alt.CurrentRuleset and alt.CurrentRuleset()
    for _,c in ipairs(alt.Characters()) do
        if c.faction==UnitFactionGroup("player") and
            ((realm and c.guid:match("^Player%-(%d+)%-")==realm) or c.realm==GetRealmName()) and
            (not rules or not c.ruleset or c.ruleset==rules) then
            local bags=alt.Inventory(c,"bags")
            if c.guid==bankGUID then
                bank={bags=bags,bank=alt.Inventory(c,"bank"),name=c.name}
                -- Banker stock is the supply for this plan. Do not credit it twice.
                bags={at=time(),items={}}
            elseif c.guid==player then
                bags={at=time(),items={}}
                for _,row in ipairs(BS.rows) do table.insert(bags.items,row.item) end
            end
            local skills,at=skillsFor(c)
            roster[#roster+1]={guid=c.guid,name=c.name,skills=skills,skillsAt=at,
                quests=c.quests,recipes=c.recipes,bags=bags,spells=c.spells,mail=c.mail,isBanker=c.guid==bankGUID,
                recipeDeliveries=BS.db.recipeDeliveries and BS.db.recipeDeliveries[c.guid],
                bank=c.guid~=bankGUID and alt.Inventory(c,"bank") or nil}
        end
    end
    table.sort(roster,function(a,b) return a.guid<b.guid end)
    return roster,bank
end

local function applyPick(row,pick)
    if pick.protected then return end
    row.verdict=pick.verdict=="Auction" and "AH" or pick.verdict
    row.altRecipe=pick.altRecipe
    row.letter=pick.letter
    row.bankKeep=pick.keep>0 or pick.letter=="?" or nil
    row.unknown=pick.letter=="?"
    row.reason=P.Explain(pick)
    if pick.letter=="V" or pick.letter=="A" then
        row.vendor,row.auctionNet,row.ah=pick.vendor,pick.ah,pick.ah
        row.auctionGain=pick.ah and (pick.ah-(pick.vendor or 0)) or nil
        row.loss=pick.letter=="A" and pick.ah or pick.vendor
        row.priceSource=pick.quote.source or "Vendor"
    end
end

-- A single plausible craft can compete for uncommon materials that lack an
-- observed unlimited vendor. Count alternatives for one slot only once.
local function optionalMaterials(stacks,materials)
    materials=materials or {}
    for _,s in ipairs(stacks or {}) do
        if (s.item.quality or 0)>=2 and not (s.quote and s.quote.vendorBuy) then materials[s.item.id]=true end
    end
    return materials
end

local function trainingPrices()
    return setmetatable({}, {__index=function(prices,id)
        local q=marketQuote({id=id,link="item:"..id})
        local price=P.Replacement(q,BS.db) or false
        prices[id]=price
        return price
    end})
end

-- Keep the physical stock that competed for the last observed bank space.
-- A sender reruns the allocation with its possible deposit added.
local function savedStacks(rows)
    local result={}
    for _,s in ipairs(rows) do
        local item={}
        for _,key in ipairs({"id","name","count","bag","slot","link","maxStack","bound","loaded","locked",
            "noValue","vendor","quality","quest","tool"}) do item[key]=s.item[key] end
        result[#result+1]={item=item,bank=s.bank,special=s.special,protection=s.protection,
            verdict=s.verdict,letter=s.letter}
    end
    return result
end

local function restoreStock(rows,destination,bankOnly,remote)
    for _,saved in ipairs(rows or {}) do
        if not bankOnly or saved.bank then
            local s=BS.Copy(saved)
            -- A saved slot is not a physical item location on this character.
            s.quote=marketQuote({id=s.item.id,link=s.item.link,loaded=s.item.loaded})
            if remote then s.item.bag=-1000-s.item.bag end
            destination[#destination+1]=s
        end
    end
end

local function adviseSender()
    if not (AltSteward and AltSteward.db) then return end
    local candidates,names={},{}
    local creditsElsewhere={}
    for _,row in ipairs(BS.rows) do
        local i=row.item
        names[i.name:lower()]=i.id
        local ordinary=(row.letter=="V" or row.letter=="A") and not row.protectedByProvider
        if (row.verdict=="Bank" or ordinary) and i.bound==false and not i.quest and not i.tool and not i.questUse and
            not (i.equipLoc and i.equipLoc~="") and not BS.char.banked[i.id] and not BS.char.ignored[i.id]
            and not row.supplyReserve and not row.questKeep and not row.protectedTool and not row.altMailExcluded
            and not (BS.FutureQuestReason and BS.FutureQuestReason(i,row.facts,BS.context or {}))
            and not (row.facts and row.facts.keep and row.facts.keep.darkmoon) then
            candidates[#candidates+1]=stockRow(i,false)
        elseif row.verdict=="Keep" or row.supplyReserve then
            creditsElsewhere[i.id]=(creditsElsewhere[i.id] or 0)+i.count
        end
    end
    if #candidates==0 then return end
    local banker,status=bankerStatus()
    if not banker or banker==UnitGUID("player") then return end
    local roster,bank=rosterFor(banker)
    if not bank then return end
    local now=time()
    local cfg=BS.db.bankPlanTargets and BS.db.bankPlanTargets[banker] or {}
    local observed=bank.bank and bank.bank.at or 0
    local known={}
    if cfg.stock and (cfg.bankAt or 0)>=observed-5 then
        known=cfg.stock
        -- A newer Alt Steward bank read invalidates the earlier bag/bank pairing.
        observed=cfg.bankAt or 0
    elseif bank.bank then
        for _,i in ipairs(bank.bank.items or {}) do known[i.id]=(known[i.id] or 0)+(i.count or 1) end
        -- Two reads several hours apart can contain the same physical stack.
        if bank.bags and math.abs((bank.bags.at or 0)-observed)<=60 then
            for _,i in ipairs(bank.bags.items or {}) do known[i.id]=(known[i.id] or 0)+(i.count or 1) end
        end
    end
    if now-observed>7*86400 then return end
    local needs,notes,gaps,uncertain,credits,_,firm,horizons=P.Demand(roster,{},names,now,known,trainingPrices(),optionalMaterials(candidates,optionalMaterials(cfg.portfolio)))
    local hold,personal={},{}
    local orders=status.reserved and status.reserved[banker] or {}
    local paired=cfg.portfolio and cfg.capacity and cfg.bankAt==observed
    for n=#candidates,1,-1 do
        local i=candidates[n].item
        if BS.bySlot[i.bag..":"..i.slot].verdict~="Bank" and not needs[i.id] and not firm[i.id]
            and not orders[i.id] and not (cfg.floors or {})[i.id] then table.remove(candidates,n) end
    end
    local supply={}
    if paired then restoreStock(cfg.portfolio,supply,false,true) end
    local function committed(id)
        -- A remote order summary lacks requester attribution. Cover every open
        -- order; after a deposit the banker's full roster reconciles the overlap.
        return math.max(orders[id] or 0,firm[id] or 0,(cfg.floors or {})[id] or 0)
    end
    for id in pairs(orders) do firm[id]=committed(id) end
    for id,n in pairs(needs) do hold[id]=math.max(n,committed(id)) end
    for id in pairs(firm) do hold[id]=math.max(hold[id] or 0,committed(id)) end
    for id,n in pairs(cfg.floors or {}) do hold[id]=math.max(hold[id] or 0,n) end
    for _,s in ipairs(candidates) do
        local id=s.item.id
        if personal[id]==nil then
            personal[id]=math.max(0,((credits[UnitGUID("player")] or {})[id] or 0)-(creditsElsewhere[id] or 0))
            if not paired then
                hold[id]=math.max(0,(hold[id] or 0)-(known[id] or 0))
                firm[id]=math.max(0,committed(id)-(known[id] or 0))
            end
        end
        -- Personal supplies never occupy the bank's proposed deposit slots.
        local localCount=math.min(personal[id],s.item.count)
        personal[id]=personal[id]-localCount
        s.localCount=localCount
        if localCount<s.item.count then
            local copy=BS.Copy(s)
            copy.item.count=copy.item.count-localCount
            if localCount>0 then copy.quote.deposit=nil end
            supply[#supply+1]=copy
        end
    end
    local space=paired and {capacity=cfg.capacity,goal=cfg.goal or 5} or nil
    local picks=P.Build(supply,hold,notes,gaps,uncertain,paired and cfg.floors or {},BS.db,false,firm,horizons,space)
    P.sender={bySlot={}}
    for _,s in ipairs(candidates) do
        local i=s.item
        local key=i.bag..":"..i.slot
        local here=s.localCount
        local pick=picks.bySlot[key] or {keep=0,extra=0,quote=s.quote,notes=notes[i.id],surplusAction="Keep"}
        local deposit=pick.keep
        pick.item=i
        pick.keep=pick.keep+here
        if here>0 then
            pick.reason="Keep "..here.." here for this character."
            if here==i.count then pick.verdict,pick.letter="Keep","K" end
        end
        if pick.keep>0 and pick.extra>0 or here>0 and deposit>0 then
            pick.verdict,pick.letter="Review","?"
            pick.reason=("Split this stack: keep %d here, bank %d, %s %d."):format(
                here,deposit,pick.surplusAction:lower(),pick.extra)
        end
        local row=BS.bySlot[key]
        P.sender.bySlot[key]=pick
        if pick.letter=="A" or pick.letter=="V" then row.protectedByProvider=nil end
        applyPick(row,pick)
    end
end

function P.Refresh()
    P.plan=nil
    P.sender=nil
    if not P.Active() then
        if P.Settings().mode~="Off" then adviseSender() end
        return
    end
    local stacks,names={},{}
    local function append(item,bank,row,special)
        if not item then return end
        names[item.name:lower()]=item.id
        local s=stockRow(item,bank,row)
        s.special=special
        stacks[#stacks+1]=s
    end
    for _,row in ipairs(BS.rows) do append(row.item,false,row) end
    local slots,bankSeen=0,false
    for _,bag in ipairs(bankContainers()) do
        local n=C_Container.GetContainerNumSlots(bag) or 0
        local family=0
        if n>0 and C_Container.GetContainerNumFreeSlots then
            family=select(2,C_Container.GetContainerNumFreeSlots(bag)) or 0
        end
        bankSeen=bankSeen or n>0
        if family==0 then slots=slots+n end
        for slot=1,n do append(BS.ReadItem(bag,slot),true,nil,family~=0) end
    end
    local api=MailStewardOrderAPI
    local ok,orders=false,nil
    if api and api.OpenOrders then ok,orders=pcall(api.OpenOrders) end
    if type(orders)~="table" then orders={} end
    local guid=UnitGUID("player")
    local roster=rosterFor(guid)
    local alt=AltSteward
    local stock,prices={},trainingPrices()
    local saved=BS.db.bankPlanTargets and BS.db.bankPlanTargets[guid]
    local recent=saved and time()-(saved.bankAt or 0)<=7*86400
    if not bankSeen and recent then
        if saved.portfolio then restoreStock(saved.portfolio,stacks,true)
        else stock=BS.Copy(saved.deposited or {}) end
    end
    for _,s in ipairs(stacks) do
        if s.item.bound==false then stock[s.item.id]=(stock[s.item.id] or 0)+s.item.count end
        local q=s.quote
        local price=P.Replacement(q,BS.db)
        if price then prices[s.item.id]=price end
    end
    local needs,reasons,gaps,uncertain,_,steps,firm,horizons,learners=P.Demand(roster,orders,names,time(),stock,prices,optionalMaterials(stacks))
    if not (alt and alt.db and alt.Characters and alt.Inventory) then
        gaps[#gaps+1]="Alt Steward roster unavailable"; gaps.all=true
    elseif #roster==0 then gaps[#gaps+1]="No eligible alts recorded"; gaps.all=true end
    if api and not ok then gaps[#gaps+1]="Mail Steward orders unavailable"; gaps.all=true end
    local toHold,floors=BS.Copy(needs),BS.Copy(P.Settings().floors)
    if not bankSeen and recent and not saved.portfolio then
        for id,n in pairs(saved.deposited or {}) do
            if toHold[id] then toHold[id]=math.max(0,toHold[id]-n) end
            if floors[id] then floors[id]=math.max(0,floors[id]-n) end
            if firm[id] then firm[id]=math.max(0,firm[id]-n) end
        end
    end
    local capacity=bankSeen and slots or (recent and saved.portfolio and saved.capacity)
    local space=capacity and {capacity=capacity,goal=P.Settings().slots or 5}
    for _,s in ipairs(stacks) do s.preferCarried=learners[s.item.id]~=nil end
    P.plan=P.Build(stacks,toHold,reasons,gaps,uncertain,floors,BS.db,P.acceptGaps,firm,horizons,space)
    -- Leave enough copies for explicit orders and the banker's minimum.
    local committed=BS.Copy(floors)
    for _,order in ipairs(orders) do
        if order.fulfiller and order.remaining>0 then
            committed[order.itemID]=(committed[order.itemID] or 0)+order.remaining
        end
    end
    local assigned={}
    for _,row in ipairs(P.plan.rows) do
        local i=row.item
        local list=learners[i.id]
        local n=(assigned[i.id] or 0)+1
        if list and list[n] and n<=row.allocated-(committed[i.id] or 0)
            and row.letter=="B" and not row.protected and row.keep==1 and i.count==1
            and i.bound==false and i.loaded and not i.locked then
            row.altRecipe=list[n]
            row.verdict,row.letter="Send to alt","M"
            assigned[i.id]=n
        end
    end
    P.plan.steps=steps
    P.plan.targets={}
    for id,n in pairs(needs) do
        if n>0 then
            local name=(C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)) or ("Item #"..id)
            P.plan.targets[#P.plan.targets+1]=("%s: %d forecast, %d stocked, %d reserved"):format(name,n,stock[id] or 0,P.plan.allocated[id] or 0)
        end
    end
    table.sort(P.plan.targets)
    P.plan.hasBank=bankSeen
    P.plan.cached=not bankSeen and capacity~=nil
    P.plan.alts=#roster
    P.plan.names={}
    for _,c in ipairs(roster) do table.insert(P.plan.names,c.name) end
    if guid then
        BS.db.bankPlanTargets=BS.db.bankPlanTargets or {}
        local record=BS.db.bankPlanTargets[guid] or {}
        BS.db.bankPlanTargets[guid]=record
        record.floors=BS.Copy(P.Settings().floors)
        if bankSeen then
            record.capacity=slots
            record.bankAt=time()
            record.deposited={}
            for _,s in ipairs(stacks) do
                local i=s.item
                if s.bank and i.bound==false then record.deposited[i.id]=(record.deposited[i.id] or 0)+i.count end
            end
        end
        if space then
            record.portfolio=savedStacks(stacks)
            record.goal=space.goal
        end
        if record.deposited then
            record.stock=BS.Copy(record.deposited)
            for _,row in ipairs(BS.rows) do
                local i=row.item
                if i.bound==false then record.stock[i.id]=(record.stock[i.id] or 0)+i.count end
            end
        end
    end
    -- Preserve other providers' explicit protections and upgrade recipients.
    -- Keep inspection, ranking and badges on this same physical-stack decision.
    for _,row in ipairs(BS.rows) do
        local pick=P.plan.bySlot[row.item.bag..":"..row.item.slot]
        if pick then applyPick(row,pick) end
    end
end

function BS.CanMailAltRecipe(item,recipient)
    if not P.Active() or not recipient or recipient.kind~="recipe" or item.id~=recipient.itemID
        or item.count~=1 or item.bound~=false or item.quest or item.tool or BS.char.ignored[item.id]
        or BS.char.banked[item.id] or BS.IsAltBagExcluded(item) then return false end
    local roster=rosterFor(UnitGUID("player"))
    for _,c in ipairs(roster) do
        if c.guid==recipient.guid and c.name==recipient.name and not c.isBanker then
            local ready=P.ReadyLearner(c,item.id,time())
            return ready~=nil and ready.slot==recipient.slot
        end
    end
    return false
end

function BS.RecordRecipeDelivery(recipient)
    local deliveries=BS.db.recipeDeliveries or {}
    BS.db.recipeDeliveries=deliveries
    deliveries[recipient.guid]=deliveries[recipient.guid] or {}
    deliveries[recipient.guid][recipient.itemID]=time()+30*86400
    BS.QueueScan()
end

function P.Explain(r)
    local details={}
    if r.altRecipe then details[#details+1]="Mail to "..r.altRecipe.name.." to learn this recipe." end
    if r.keep>0 then details[#details+1]="Reserve "..r.keep.." of "..r.item.count end
    if r.extra>0 and r.keep>0 then details[#details+1]=r.surplusAction.." "..r.extra.." separately" end
    if r.reason then details[#details+1]=r.reason end
    if r.saleAction and r.saleNow then details[#details+1]=r.saleAction.." whole stack: "..BS.Money(r.saleNow) end
    if r.weightedSaving and r.weightedSaving>0 and r.keep>0 then
        details[#details+1]="Expected saving from keeping these units: "..BS.Money(r.weightedSaving).." (later steps count less)."
    end
    if r.spaceLimited then details[#details+1]="The free-slot goal limits the reserves available across materials." end
    if (r.need or 0)>0 and not r.replacement then details[#details+1]="Replacement price unknown." end
    if r.replacement then
        details[#details+1]="Replace for "..BS.Money(r.replacement).." each ("..r.replacementSource..")."
    end
    if r.allocated and r.need and r.need>0 then
        details[#details+1]=("Bank plan reserves %d across stacks against %d forecast."):format(r.allocated,r.need)
    end
    if r.floor then details[#details+1]="Your minimum: "..r.floor end
    for _,note in ipairs(r.notes or {}) do details[#details+1]=note end
    if r.ah then details[#details+1]="Expected auction net "..BS.Money(r.ah) end
    if r.vendor then details[#details+1]="Vendor "..BS.Money(r.vendor) end
    local q=r.quote
    if q.source then details[#details+1]=q.source.." ("..(q.age and (q.age.." days old") or "age unknown")..")" end
    return table.concat(details,"\n")
end

function P.Lookup(bag,slot,id,link,count)
    local source=P.plan or P.sender
    local r=source and bag~=nil and slot~=nil and source.bySlot[bag..":"..slot]
    if r and r.item.id==id and (not count or count==r.item.count) and (not link or link==r.item.link) then return r end
end

local events=CreateFrame("Frame")
events:RegisterEvent("MERCHANT_SHOW")
events:RegisterEvent("MERCHANT_UPDATE")
events:RegisterEvent("BANKFRAME_OPENED")
events:RegisterEvent("BANKFRAME_CLOSED")
events:RegisterEvent("PLAYERBANKSLOTS_CHANGED")
pcall(events.RegisterEvent,events,"BANK_TABS_CHANGED")
events:SetScript("OnEvent",function(_,event)
    if event=="MERCHANT_SHOW" or event=="MERCHANT_UPDATE" then observeMerchant(); return end
    if event=="BANKFRAME_OPENED" then
        P.atBank=true
        if C_Timer and C_Timer.After then
            C_Timer.After(0,function() if P.atBank and P.BankButton then P.BankButton(true) end end)
        end
    elseif event=="BANKFRAME_CLOSED" then P.atBank=false; P.plan=nil; P.acceptGaps=nil end
    if P.BankButton then P.BankButton(P.atBank) end
    if P.atBank or event=="BANKFRAME_CLOSED" then BS.QueueScan() end
end)
