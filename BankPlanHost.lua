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
    if BS.char.banked[item.id] then return "Marked Keep in bank.", "Bank", "B" end
    if row and (row.ignored or row.questKeep or row.protectedTool or row.protectedByProvider
        or row.supplyReserve or row.altBagUpgrade or row.altEquipmentUpgrade) then
        return row.reason or "Protected by Bag Steward.",row.verdict,row.letter
    end
    if item.quest or item.tool then return "Quest item or profession tool.", "Keep","K" end
end

local function stockRow(item,bank,row)
    local why,decision,badge=protection(item,row)
    return {item=item,bank=bank,quote=BS.GetQuote(item),protection=why,verdict=decision,letter=badge}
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
                quests=c.quests,recipes=c.recipes,bags=bags,spells=c.spells}
        end
    end
    return roster,bank
end

local function applyPick(row,pick)
    if pick.protected then return end
    row.verdict=pick.verdict=="Auction" and "AH" or pick.verdict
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

local function adviseSender()
    if not (AltSteward and AltSteward.db) then return end
    local candidates,names={},{}
    local creditsElsewhere={}
    for _,row in ipairs(BS.rows) do
        local i=row.item
        names[i.name:lower()]=i.id
        if row.verdict=="Bank" and i.bound==false and not i.quest and not i.tool and not i.questUse and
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
    local need,notes,gaps,uncertain,credits=P.Demand(roster,{},names,now)
    local hold,personal={},{}
    for _,s in ipairs(candidates) do
        local id=s.item.id
        local orders=status.reserved and status.reserved[banker] or {}
        -- Remote senders only see aggregate orders. Counting these in addition
        -- to forecasts is conservative until the banker can reconcile by owner.
        local target=math.max((need[id] or 0)+(orders[id] or 0), (cfg.floors or {})[id] or 0)
        local localCredit=(credits[UnitGUID("player")] or {})[id] or 0
        local owned=known[id] or 0
        personal[id]=math.max(0,localCredit-(creditsElsewhere[id] or 0))
        hold[id]=math.max(0,target-owned)+personal[id]
        notes[id]=notes[id] or {}
        if not notes[id].bank then
            table.insert(notes[id],1,("%s has %d of %d needed (stock seen %d days ago)."):format(
                bank.name,owned,target,math.floor((now-observed)/86400)))
            notes[id].bank=true
        end
    end
    local picks=P.Build(candidates,hold,notes,gaps,uncertain,{},BS.db)
    P.sender=picks
    for _,pick in ipairs(picks.rows) do
        local i=pick.item
        local here=math.min(personal[i.id] or 0,pick.keep)
        if here>0 then
            personal[i.id]=personal[i.id]-here
            pick.reason="Keep "..here.." here for this character."
            if here==pick.keep then pick.verdict,pick.letter="Keep","K" end
        end
        if pick.keep>0 and pick.extra>0 or here>0 and here<pick.keep then
            pick.verdict,pick.letter="Review","?"
            pick.reason=("Split this stack: keep %d here, bank %d, %s %d."):format(
                here,pick.keep-here,pick.surplusAction:lower(),pick.extra)
        end
        local row=BS.bySlot[i.bag..":"..i.slot]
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
    local function append(item,bank,row)
        if not item then return end
        names[item.name:lower()]=item.id
        stacks[#stacks+1]=stockRow(item,bank,row)
    end
    for _,row in ipairs(BS.rows) do append(row.item,false,row) end
    local slots=0
    for _,bag in ipairs(bankContainers()) do
        local n=C_Container.GetContainerNumSlots(bag) or 0
        slots=slots+n
        for slot=1,n do append(BS.ReadItem(bag,slot),true) end
    end
    local api=MailStewardOrderAPI
    local ok,orders=false,nil
    if api and api.OpenOrders then ok,orders=pcall(api.OpenOrders) end
    if type(orders)~="table" then orders={} end
    local guid=UnitGUID("player")
    local roster=rosterFor(guid)
    local alt=AltSteward
    local needs,reasons,gaps,uncertain=P.Demand(roster,orders,names,time())
    if not (alt and alt.db and alt.Characters and alt.Inventory) then
        gaps[#gaps+1]="Alt Steward roster unavailable"; gaps.all=true
    elseif #roster==0 then gaps[#gaps+1]="No eligible alts recorded"; gaps.all=true end
    if api and not ok then gaps[#gaps+1]="Mail Steward orders unavailable"; gaps.all=true end
    P.plan=P.Build(stacks,needs,reasons,gaps,uncertain,P.Settings().floors,BS.db,P.acceptGaps)
    P.plan.hasBank=slots>0
    P.plan.alts=#roster
    P.plan.names={}
    for _,c in ipairs(roster) do table.insert(P.plan.names,c.name) end
    if guid then
        BS.db.bankPlanTargets=BS.db.bankPlanTargets or {}
        local record=BS.db.bankPlanTargets[guid] or {}
        BS.db.bankPlanTargets[guid]=record
        record.floors=BS.Copy(P.Settings().floors)
        if slots>0 then
            record.bankAt=time()
            record.deposited={}
            for _,s in ipairs(stacks) do
                local i=s.item
                if s.bank and i.bound==false then record.deposited[i.id]=(record.deposited[i.id] or 0)+i.count end
            end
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

function P.Explain(r)
    local details={}
    if r.keep>0 then details[#details+1]="Reserve "..r.keep.." of "..r.item.count end
    if r.extra>0 and r.keep>0 then details[#details+1]=r.surplusAction.." "..r.extra.." separately" end
    if r.reason then details[#details+1]=r.reason end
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
events:RegisterEvent("BANKFRAME_OPENED")
events:RegisterEvent("BANKFRAME_CLOSED")
events:RegisterEvent("PLAYERBANKSLOTS_CHANGED")
pcall(events.RegisterEvent,events,"BANK_TABS_CHANGED")
events:SetScript("OnEvent",function(_,event)
    if event=="BANKFRAME_OPENED" then P.atBank=true
    elseif event=="BANKFRAME_CLOSED" then P.atBank=false; P.plan=nil; P.acceptGaps=nil end
    if P.BankButton then P.BankButton(P.atBank) end
    if P.atBank or event=="BANKFRAME_CLOSED" then BS.QueueScan() end
end)
