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

-- A saved portfolio from an older version and data-only consumers may only
-- identify an existing protection. Current observations carry complete claims.
local function legacyProtection(item,row)
    if BS.char.ignored[item.id] then return "Marked Keep.","Keep","K" end
    if BS.IsAltBagExcluded and BS.IsAltBagExcluded(item) then return "You chose to keep this item here.","Keep","K" end
    if BS.char.banked[item.id] then return "Marked Keep in bank.","Bank","B" end
    if row and (row.userReleased or row.ignored or row.questKeep or row.protectedTool or row.protectedByProvider
        or row.supplyReserve or row.altBagUpgrade or row.altEquipmentUpgrade or row.altMailExcluded) then
        return row.reason or "Protected by Bag Steward.",row.verdict,row.letter
    end
    if item.quest or item.tool then return "Quest item or profession tool.","Keep","K" end
end

local function marketQuote(item,facts,canDE)
    local q=BS.SaleQuote and BS.SaleQuote(item,facts,canDE) or BS.GetQuote(item) or {}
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
    if not row and BS.EvaluateUsingProvider and BS.context and BS.context.ignored then
        row=BS.EvaluateUsingProvider(item,BS.context,BS.db)
    end
    local facts=row and row.facts or (BS.ItemTreeFacts and BS.ItemTreeFacts(item))
    local canDE=BS.context and BS.context.canDE and BS.IsDisenchantGear(item)
        and BS.CanDisenchant and BS.CanDisenchant(item,facts)
    local s={item=item,bank=bank,owner=UnitGUID("player"),quote=marketQuote(item,facts,canDE),canDE=canDE}
    if row and row.appraisal and row.claims then
        s.base,s.claims=row.appraisal,row.claims
    else
        s.protection,s.verdict,s.letter=legacyProtection(item,row)
        if row and s.protection then
            s.fields={altEquipmentUpgrade=row.altEquipmentUpgrade,altBagUpgrade=row.altBagUpgrade,
                userReleased=row.userReleased,altMailExcluded=row.altMailExcluded}
        end
    end
    if item.bound==true and not item.locked and item.loaded then
        for _,claim in ipairs(s.claims or {}) do
            if claim.kind=="storage" and claim.evidence~=false then s.selfStorage=true; break end
        end
    end
    return s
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
                castNeeds=c.guid==player and BS.context and BS.context.castNeeds or nil,
                professionDemand=P.ProjectDemandFor and P.ProjectDemandFor(c.guid),
                materialDeliveries=BS.db.materialDeliveries and BS.db.materialDeliveries[c.guid],
                recipeDeliveries=BS.db.recipeDeliveries and BS.db.recipeDeliveries[c.guid],
                bank=c.guid~=bankGUID and alt.Inventory(c,"bank") or nil}
        end
    end
    table.sort(roster,function(a,b) return a.guid<b.guid end)
    return roster,bank
end

-- The resolver's physical-stack decision is shared by the planner and every
-- bag consumer. Preserve references held by open panels during a refresh.
local function publish(plan)
    local carried={}
    for _,row in ipairs(BS.rows) do carried[row.item.bag..":"..row.item.slot]=row end
    for index,result in ipairs(plan.rows) do
        local key=result.item.bag..":"..result.item.slot
        local row=carried[key]
        if row then
            for field in pairs(row) do row[field]=nil end
            for field,value in pairs(result) do row[field]=value end
            plan.rows[index],plan.bySlot[key],BS.bySlot[key]=row,row,row
        end
    end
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
        -- Persist plain facts and claims only. Appraisals contain live price readers.
        result[#result+1]={item=item,bank=s.bank,special=s.special,owner=s.owner,
            claims=BS.Copy(s.claims or {}),protection=s.protection,verdict=s.verdict,letter=s.letter,selfStorage=s.selfStorage}
    end
    return result
end

local function restoreStock(rows,destination,bankOnly,remote)
    for _,saved in ipairs(rows or {}) do
        if not bankOnly or saved.bank then
            local s=BS.Copy(saved)
            -- A saved slot is not a physical item location on this character.
            s.quote=marketQuote({id=s.item.id,link=s.item.link,loaded=s.item.loaded})
            if remote then s.item.bag=-1000-s.item.bag; s.remote=true end
            destination[#destination+1]=s
        end
    end
end

-- Confirmed mail and an observed inbox can describe the same attachment.
function P.IncomingMaterial(c,id,onHand,now)
    local inbox=0
    local bagAt=math.max(c.bags and c.bags.at or 0,c.professionDemand and c.professionDemand.at or 0)
    -- An older inbox observation can contain the same units as newer bags.
    if c.mail and (c.mail.at or 0)>=bagAt and now-(c.mail.at or 0)<=7*86400 then
        for _,i in ipairs(c.mail.items or {}) do
            if i.id==id then inbox=inbox+(i.count or 0) end
        end
    end
    local sent=c.materialDeliveries and c.materialDeliveries[id]
    local pending=0
    if sent and sent.expires>now then
        pending=math.max(0,sent.count-math.max(0,onHand-sent.have))
    end
    return math.max(inbox,pending)
end

-- Retire confirmed transfers once a newer inventory shows the units arrived.
-- Later consumption must not make an already-collected parcel reappear.
local function reconcileDeliveries(roster,requests,now)
    for _,c in ipairs(roster) do
        local observed=math.max(c.bags and c.bags.at or 0,c.bank and c.bank.at or 0,
            c.professionDemand and c.professionDemand.at or 0)
        for id,sent in pairs(c.materialDeliveries or {}) do
            local request=requests and requests[id] and requests[id][c.guid]
            if sent.expires<=now then
                c.materialDeliveries[id]=nil
            elseif request and request.onHand and observed>(sent.observed or 0) then
                sent.count=math.max(0,sent.count-math.max(0,request.onHand-sent.have))
                sent.have,sent.observed=request.onHand,observed
                if sent.count==0 then c.materialDeliveries[id]=nil end
            end
        end
    end
end

-- Only a fresh, immediate shortfall for a single other character can generate
-- direct material mail. Forecasts and shared demand remain in bank storage.
local function materialRecipient(id,requests,roster)
    local receiver
    for _,request in pairs(requests and requests[id] or {}) do
        if request.shortfall>0 then
            if receiver then return end
            receiver=request
        end
    end
    if not receiver or receiver.guid==UnitGUID("player") or (receiver.ordered or 0)>0
        or (receiver.direct or 0)<=0 then return end
    for _,c in ipairs(roster) do
        if c.guid==receiver.guid and not c.isBanker then
            return receiver,math.min(receiver.shortfall,receiver.direct)
        end
    end
end

-- Nominate one consistent recipient for an awarded physical stack. The
-- allocator consumes those units as either direct mail or storage, once.
local function transferPolicy(learners,requests,roster,committed)
    local recipesUsed,materialUsed={},{}
    return function(i,allocated,ordered)
        if ordered>0 or not i.loaded or i.locked or i.bound~=false then return end
        local available=allocated-(committed[i.id] or 0)
        if i.count>available then return end
        if BS.BankRecipeScrolls[i.id] then
            local used=recipesUsed[i.id] or {count=0}
            for _,learner in ipairs(learners and learners[i.id] or {}) do
                if learner.guid~=UnitGUID("player") and not used[learner.guid] and i.count==1
                    and used.count<available then
                    used[learner.guid],used.count=true,used.count+1
                    recipesUsed[i.id]=used
                    return learner
                end
            end
        elseif not materialUsed[i.id] then
            local receiver,direct=materialRecipient(i.id,requests,roster)
            if receiver and i.count<=direct then
                materialUsed[i.id]=true
                return {kind="material",guid=receiver.guid,name=receiver.name,slot=i.id,itemID=i.id,
                    count=i.count,have=receiver.onHand,source=receiver.source}
            end
        end
    end
end

-- Older bank snapshots have counts but no physical slots to offer the allocator.
-- The same stored units can satisfy each overlapping minimum only once.
local function creditDeposited(stock,floors,firm,orders)
    for id,n in pairs(stock or {}) do
        if floors[id] then floors[id]=math.max(0,floors[id]-n) end
        if firm[id] then firm[id]=math.max(0,firm[id]-n) end
        if orders[id] then orders[id]=math.max(0,orders[id]-n) end
    end
end

local function sharedStock(banker,bank)
    local cfg=BS.db.bankPlanTargets and BS.db.bankPlanTargets[banker] or {}
    local observed=bank.bank and bank.bank.at or 0
    local known,bagsIncluded={},false
    if cfg.stock and (cfg.bankAt or 0)>=observed-5 then
        known,bagsIncluded=cfg.stock,true
        -- A newer Alt Steward bank read invalidates the earlier bag/bank pairing.
        observed=cfg.bankAt or 0
    elseif bank.bank then
        for _,i in ipairs(bank.bank.items or {}) do known[i.id]=(known[i.id] or 0)+(i.count or 1) end
        -- Two reads several hours apart can contain the same physical stack.
        if bank.bags and math.abs((bank.bags.at or 0)-observed)<=60 then
            bagsIncluded=true
            for _,i in ipairs(bank.bags.items or {}) do known[i.id]=(known[i.id] or 0)+(i.count or 1) end
        end
    end
    return cfg,known,observed,bagsIncluded
end

local requestedNames={}
local function itemName(id,labels)
    local name=labels[id] or (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(id))
    if name then return name end
    -- Core refreshes the view on item data events. Request each miss once.
    if not requestedNames[id] and C_Item and C_Item.RequestLoadItemDataByID then
        requestedNames[id]=true
        C_Item.RequestLoadItemDataByID(id)
    end
    return "Item #"..id
end

-- Build only while the window is open. This is a report by item, never an
-- allocation to physical slots or a source of automatic mail instructions.
function P.FamilyPlan()
    if P.family~=nil then return P.family end
    P.family=false
    if P.Settings().mode=="Off" then return end
    local guid,status=bankerStatus()
    if not guid then return end
    local roster,bank=rosterFor(guid)
    if not (bank and bank.name) then return end
    local cfg,known,at,bagsIncluded=sharedStock(guid,bank)
    local now=time()
    local fresh=at>0 and now-at<=7*86400
    local labels,names,carried={},{},{}
    local function remember(i)
        if not i.id then return end
        local name=i.link and i.link:match("|h%[(.-)%]|h") or i.name
        if name and name~=("Item "..i.id) then labels[i.id]=name; names[name:lower()]=i.id end
    end
    local function catalog(snapshot)
        for _,i in ipairs(snapshot and snapshot.items or {}) do remember(i) end
    end
    for _,s in ipairs(cfg.portfolio or {}) do remember(s.item) end
    catalog(bank.bank)
    catalog(bank.bags)
    for _,c in ipairs(roster) do catalog(c.bags); catalog(c.bank) end
    for _,r in ipairs(BS.rows) do
        local i=r.item
        remember(i)
        carried[i.id]=(carried[i.id] or 0)+i.count
    end
    local orders=status.ordersBySupplier and status.ordersBySupplier[guid]
    local totals=status.reserved and status.reserved[guid] or {}
    local needs,notes,gaps,_,_,steps,_,_,_,requests=P.Demand(roster,orders,names,now,
        fresh and known or {},trainingPrices())
    local rows,seen,members={},{},{}
    for _,c in ipairs(roster) do members[#members+1]=c.name end
    table.sort(members)
    local function add(id)
        if seen[id] then return end
        seen[id]=true
        local floor=(cfg.floors or {})[id] or 0
        local target=math.max(needs[id] or 0,floor,totals[id] or 0)
        local stock=at>0 and (known[id] or 0) or nil
        if target==0 and (stock or 0)==0 then return end
        rows[#rows+1]={id=id,name=itemName(id,labels),need=target,stock=stock,
            short=fresh and math.max(0,target-stock) or nil,carried=carried[id] or 0,
            floor=floor,orders=totals[id] or 0,
            requests=requests[id],notes=notes[id]}
    end
    for _,values in ipairs({needs,cfg.floors or {},totals,known}) do
        for id in pairs(values) do add(id) end
    end
    table.sort(rows,function(a,b)
        if (a.need>0)~=(b.need>0) then return a.need>0 end
        if ((a.short or 0)>0)~=((b.short or 0)>0) then return (a.short or 0)>0 end
        if a.name~=b.name then return a.name<b.name end
        return a.id<b.id
    end)
    P.family={rows=rows,banker=bank.name,at=at,fresh=fresh,members=members,gaps=gaps,steps=steps,bagsIncluded=bagsIncluded,
        live=guid==UnitGUID("player") and P.plan and P.plan.hasBank}
    return P.family
end

-- ItemTree can name a profession without reserving a single unit for a
-- recipe. Only defer that broad hint when another character has a shortage.
-- Never change the claims held by the original bag scan.
local function deferTradeHint(s)
    local base=s.base
    local facts=base and base.facts
    local keep=facts and facts.keep
    if not (base and base.provider=="practical" and s.item.classID==7 and keep and type(keep.why)=="table"
        and keep.why.kind=="trade") then return end
    local parts=keep.upToParts or {}
    if keep.always or keep.crate or (tonumber(keep.need) or 0)>0
        or (tonumber(parts.route) or 0)>0 or (tonumber(parts.stock) or 0)>0
        or (tonumber(parts.crates) or 0)>0 or (keep.stock and (tonumber(keep.stock.cap) or 0)>0)
        or (facts.route and facts.route.needed) then return end
    local claims={}
    for _,claim in ipairs(s.claims) do
        if claim.kind~="providerKeep" or claim.rule~="keepTraining" then
            claims[#claims+1]=claim
        end
    end
    if #claims==#s.claims then return end
    s.claims,s.preview=claims,nil
    P.PrepareStock(s,BS.db,BS.context)
end

local function planSender()
    local trace=P.provenance
    if not (AltSteward and AltSteward.db) then trace.reason="Alt Steward roster unavailable."; return end
    local candidates,names={},{}
    local localStock,carried={},{}
    for _,row in ipairs(BS.rows) do
        local i=row.item
        names[i.name:lower()]=i.id
        local s=stockRow(i,false,row)
        local preview=P.PrepareStock(s,BS.db,BS.context)
        carried[#carried+1]=s
        if i.bound==false and not i.locked and i.loaded and not preview.userReleased then
            candidates[#candidates+1]=s
        end
    end
    local emptyReason="No eligible carried stacks for bank planning."
    if #candidates==0 and not P.atBank then trace.reason=emptyReason; return end

    local banker,status=bankerStatus()
    if not banker then trace.reason="No bank character selected."; return end
    local roster,bank=rosterFor(banker)
    trace.banker,trace.rosterSize=bank and (bank.name or banker),#roster
    if not bank then trace.reason="Bank character missing from the eligible roster."; return end
    local now=time()
    local cfg,known,observed=sharedStock(banker,bank)
    trace.bankAt=observed>0 and observed or nil
    if observed<=0 or now-observed>7*86400 then
        trace.needsBankVisit=true
        trace.reason=observed>0 and ("%s's bank was last seen %d days ago."):format(trace.banker,math.floor((now-observed)/86400))
            or ("No bank visit recorded for %s."):format(trace.banker)
        return
    end
    if #candidates==0 then trace.reason=emptyReason; return end
    local detailed=status.ordersBySupplier and status.ordersBySupplier[banker]
    local needs,notes,gaps,uncertain,credits,_,firm,horizons,learners,requests=P.Demand(roster,detailed,names,now,known,trainingPrices())
    reconcileDeliveries(roster,requests,now)
    trace.path,trace.reason,trace.gaps="sender","Compared carried stacks with the bank inventory.",gaps
    local floors=BS.Copy(cfg.floors or {})
    local orders=status.reserved and status.reserved[banker] or {}
    local paired=cfg.portfolio and cfg.capacity and cfg.bankAt==observed
    local supply={}
    if paired then restoreStock(cfg.portfolio,supply,false,true) end
    if not detailed then
        -- Older mailers expose only a total. Preserve the confirmed minimum
        -- without inventing a requester or adding a possible duplicate.
        for id,n in pairs(orders) do
            needs[id]=math.max(needs[id] or 0,n)
            firm[id]=math.max(firm[id] or 0,n)
        end
    end
    local player=UnitGUID("player")
    local shortages={}
    for id,group in pairs(requests or {}) do
        local short=0
        for guid,request in pairs(group) do
            if guid~=player then short=short+(request.shortfall or 0) end
        end
        if short>(known[id] or 0) then shortages[id]=short-(known[id] or 0) end
    end
    for _,s in ipairs(candidates) do
        if shortages[s.item.id] then deferTradeHint(s) end
    end
    -- Include locked and bound stacks in local credit, even though they
    -- cannot be mailed. Count concrete reserves only once.
    for _,s in ipairs(carried) do
        local id=s.item.id
        localStock[id]=(localStock[id] or 0)+s.preview.localKeep
    end
    local availableCredit={}
    for id,n in pairs(credits[player] or {}) do
        availableCredit[id]=math.max(0,n-(localStock[id] or 0))
    end
    local included={}
    for _,s in ipairs(candidates) do
        local i=s.item
        local storage=false
        for _,claim in ipairs(s.claims or {}) do
            if claim.kind=="storage" then storage=true; break end
        end
        if storage or (needs[i.id] or 0)>0 or (firm[i.id] or 0)>0
            or (floors[i.id] or 0)>0 or (availableCredit[i.id] or 0)>0 then
            s.personal=math.min(availableCredit[i.id] or 0,i.count-s.preview.keep)
            availableCredit[i.id]=(availableCredit[i.id] or 0)-s.personal
            supply[#supply+1]=s
            included[i.bag..":"..i.slot]=true
        end
    end
    local reserved=BS.Copy(cfg.floors or {})
    for id,n in pairs(orders) do reserved[id]=(reserved[id] or 0)+n end
    local space=paired and {capacity=cfg.capacity,goal=cfg.goal or 5} or nil
    local unfundedOrders=BS.Copy(orders)
    if not paired then creditDeposited(known,floors,firm,unfundedOrders) end
    local policy={requests=requests,orders=unfundedOrders,existing=not paired and known,
        transfer=transferPolicy(learners,requests,roster,reserved)}
    local plan=P.Build(supply,needs,notes,gaps,uncertain,floors,BS.db,false,firm,horizons,space,BS.context,policy)
    P.sender={bySlot={},rows={},requests=requests or {},gaps=gaps}
    for _,r in ipairs(plan.rows) do
        local key=r.item.bag..":"..r.item.slot
        if included[key] then
            local first=r.allocations[1] and r.allocations[1].claim
            local short=shortages[r.item.id]
            if short and first and first.kind=="bankAward" and not r.split then
                r.reason=("Send %d to %s. After bank stock, the family is short an estimated %d."):format(
                    r.bankUnits,trace.banker,short)
                first.reason=r.reason
            end
            P.sender.rows[#P.sender.rows+1]=r
            P.sender.bySlot[key]=r
        end
    end
    publish(P.sender)
end

local function scanStock(includeBags)
    local stacks,names={},{}
    local function append(item,bank,row,special)
        if not item then return end
        names[item.name:lower()]=item.id
        local s=stockRow(item,bank,row)
        s.special=special
        stacks[#stacks+1]=s
    end
    if includeBags then
        for _,row in ipairs(BS.rows) do append(row.item,false,row) end
    end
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
    return stacks,names,slots,bankSeen
end

-- A visit to a personal bank supplies physical slots, not a new faction
-- banker. Keep the sender's carried decisions and the shared portfolio intact.
local function planPersonal()
    local stacks,names,slots,seen=scanStock(false)
    if not seen then return end
    local roster,stock,prices={},{},trainingPrices()
    local guid=UnitGUID("player")
    local characters=rosterFor(nil)
    for _,c in ipairs(characters) do
        if c.guid==guid then
            -- Live bags already count toward personal needs. The open bank
            -- is the supply being allocated, so don't also credit a snapshot.
            c.bank=nil
            roster[1]=c
            break
        end
    end
    for _,s in ipairs(stacks) do
        local i=s.item
        stock[i.id]=(stock[i.id] or 0)+i.count
        local price=P.Replacement(s.quote,BS.db)
        if price then prices[i.id]=price end
    end
    local needs,reasons,gaps,uncertain,_,steps,firm,horizons,_,requests=P.Demand(roster,{},names,time(),stock,prices)
    local cfg=P.Settings()
    local plan=P.Build(stacks,needs,reasons,gaps,uncertain,cfg.floors,BS.db,P.acceptGaps,firm,horizons,
        {capacity=slots,goal=cfg.slots or 5},BS.context,{requests=requests})
    plan.hasBank,plan.requests,plan.firm,plan.floors=true,requests,firm,cfg.floors
    plan.steps=steps
    P.personal=plan
end

function P.Refresh()
    P.provenance={path="none",mode=P.Settings().mode,computedAt=time(),gaps={},reason="Bank planning disabled on this character."}
    P.plan,P.sender,P.personal,P.family=nil,nil,nil,nil
    if not P.Active() then
        if P.Settings().mode=="Off" then return end
        planSender()
        if P.atBank then planPersonal() end
        return
    end
    local stacks,names,slots,bankSeen=scanStock(true)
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
    local needs,reasons,gaps,uncertain,_,steps,firm,horizons,learners,requests=P.Demand(roster,orders,names,time(),stock,prices)
    reconcileDeliveries(roster,requests,time())
    if not (alt and alt.db and alt.Characters and alt.Inventory) then
        gaps[#gaps+1]="Alt Steward roster unavailable"; gaps.all=true
    elseif #roster==0 then gaps[#gaps+1]="No eligible alts recorded"; gaps.all=true end
    if api and not ok then gaps[#gaps+1]="Mail Steward orders unavailable"; gaps.all=true end
    local toHold,floors=BS.Copy(needs),BS.Copy(P.Settings().floors)
    local policy={orders={},requests=requests,existing=not bankSeen and recent and not saved.portfolio and saved.deposited}
    local reserved=BS.Copy(floors)
    for _,order in ipairs(orders) do
        if order.fulfiller and order.remaining>0 then
            local id=order.itemID
            policy.orders[id]=(policy.orders[id] or 0)+order.remaining
            reserved[id]=(reserved[id] or 0)+order.remaining
        end
    end
    policy.transfer=transferPolicy(learners,requests,roster,reserved)
    -- The banker's bags are supply. Attribute units already protected locally
    -- to the banker's own request only, never to another character's need.
    local personal={}
    for _,s in ipairs(stacks) do
        s.preferCarried=learners[s.item.id]~=nil
        if not s.bank then
            local held=P.PrepareStock(s,BS.db,BS.context).localKeep
            personal[s.item.id]=(personal[s.item.id] or 0)+held
        end
    end
    for id,n in pairs(personal) do
        local own=requests and requests[id] and requests[id][guid]
        if own and n>0 then
            local credit=math.min(n,math.max(0,own.shortfall-(own.ordered or 0)))
            toHold[id]=math.max(0,(toHold[id] or 0)-credit)
            firm[id]=math.max(0,(firm[id] or 0)-math.min(credit,math.max(0,(own.direct or 0)-(own.ordered or 0))))
        end
    end
    creditDeposited(policy.existing,floors,firm,policy.orders)
    local capacity=bankSeen and slots or (recent and saved.portfolio and saved.capacity)
    local space=capacity and {capacity=capacity,goal=P.Settings().slots or 5}
    P.plan=P.Build(stacks,toHold,reasons,gaps,uncertain,floors,BS.db,P.acceptGaps,firm,horizons,space,BS.context,policy)

    P.plan.requests,P.plan.firm,P.plan.floors=requests or {},firm,floors
    P.provenance.path,P.provenance.rosterSize,P.provenance.gaps="banker",#roster,gaps
    P.provenance.banker=UnitName and UnitName("player") or guid
    P.provenance.bankAt=bankSeen and time() or saved and saved.bankAt
    P.provenance.reason=bankSeen and "Using the open bank and carried stacks." or
        recent and "Using the saved bank inventory and current bags." or "Current bags only. Open the bank to include its inventory."
    publish(P.plan)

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
end

function BS.CanMailAltRecipe(item,recipient)
    if P.Settings().mode=="Off" or not recipient or recipient.kind~="recipe" or item.id~=recipient.itemID
        or recipient.guid==UnitGUID("player") or (BS.char.releasedKeeps and BS.char.releasedKeeps[item.id])
        or item.count~=1 or item.bound~=false or item.quest or item.tool or BS.char.ignored[item.id]
        or BS.char.banked[item.id] or BS.IsAltBagExcluded(item) then return false end
    local banker,status=bankerStatus()
    if not banker or (status.reserved and status.reserved[banker] or {})[item.id] then return false end
    local roster=rosterFor(banker)
    for _,c in ipairs(roster) do
        if c.guid==recipient.guid and c.name==recipient.name and not c.isBanker then
            local ready=P.ReadyLearner(c,item.id,time())
            return ready~=nil and ready.slot==recipient.slot
        end
    end
    return false
end

function BS.CanMailAltMaterial(item,recipient)
    if P.Settings().mode=="Off" or not recipient or recipient.kind~="material" or item.id~=recipient.itemID
        or item.count~=recipient.count or item.bound~=false or item.quest or item.questUse or item.tool
        or BS.char.ignored[item.id] or BS.char.banked[item.id] or BS.IsAltBagExcluded(item)
        or (BS.char.releasedKeeps and BS.char.releasedKeeps[item.id]) then return false end
    local banker,status=bankerStatus()
    if not banker or (status.reserved and status.reserved[banker] or {})[item.id] then return false end
    local roster=rosterFor(banker)
    local names={[item.name:lower()]=item.id}
    local _,_,_,_,_,_,_,_,_,requests=P.Demand(roster,{},names,time(),{},trainingPrices())
    local receiver,available=materialRecipient(item.id,requests,roster)
    return receiver and receiver.guid==recipient.guid and receiver.name==recipient.name and available>=item.count
end

function BS.RecordMaterialDelivery(recipient)
    local deliveries=BS.db.materialDeliveries or {}
    BS.db.materialDeliveries=deliveries
    local byItem=deliveries[recipient.guid] or {}
    deliveries[recipient.guid]=byItem
    local sent=byItem[recipient.itemID]
    local pending=0
    if sent and sent.expires>time() then
        pending=math.max(0,sent.count-math.max(0,recipient.have-sent.have))
    end
    byItem[recipient.itemID]={count=pending+recipient.count,have=recipient.have,observed=time(),expires=time()+30*86400}
    BS.QueueScan()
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
    if r.altMaterial then details[#details+1]="Mail "..r.altMaterial.count.." to "..r.altMaterial.name.." for their current need." end
    if r.altRecipe then details[#details+1]="Mail to "..r.altRecipe.name.." to learn this recipe." end
    if r.split then
        if (r.localKeep or 0)>0 then details[#details+1]="Keep "..r.localKeep.." here" end
        if (r.bankUnits or 0)>0 then details[#details+1]="Bank "..r.bankUnits end
        if r.extra>0 then details[#details+1]=r.surplusAction.." "..r.extra.." separately" end
    elseif r.keep>0 then details[#details+1]="Reserve "..r.keep.." of "..r.item.count end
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
    if bag==nil or slot==nil then return end
    local key=bag..":"..slot
    local source=P.plan or P.sender
    local r=P.personal and P.personal.bySlot[key] or source and source.bySlot[key]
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
    elseif event=="BANKFRAME_CLOSED" then P.atBank=false; P.plan=nil; P.personal=nil; P.family=nil; P.acceptGaps=nil end
    if P.BankButton then P.BankButton(P.atBank) end
    if P.atBank or event=="BANKFRAME_CLOSED" then BS.QueueScan() end
end)
