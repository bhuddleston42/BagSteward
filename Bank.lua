local _, BS = ...
local function key(item) return tostring(item.bag)..":"..tostring(item.slot) end
local function mark(ctx,item,source,reason)
    ctx.bankSurplus[key(item)]={id=item.id,link=item.link,guid=item.guid,reason=reason,source=source}
end
local function read(fn,...)
    if type(fn)~="function" then return nil end
    local ok,value=pcall(fn,...)
    if ok and not (issecretvalue and issecretvalue(value)) then return value end
end
local recipeTable,recipeIndex,faireCache
function BS.ResetFutureBankData() faireCache=nil end
local function recipeContext()
    local api=DaylightRecipes and DaylightRecipes.API
    if not api or api.major~=1 then return end
    local recipes=read(api.Recipes)
    if type(recipes)~="table" then return end
    if recipes~=recipeTable then
        recipeTable,recipeIndex=recipes,{}
        for spell,data in pairs(recipes) do
            for i=1,type(data[3])=="table" and #data[3] or 0,2 do
                local id=data[3][i]
                if type(id)=="number" then
                    recipeIndex[id]=recipeIndex[id] or {}
                    recipeIndex[id][#recipeIndex[id]+1]={spell=spell,data=data,quantity=data[3][i+1]}
                end
            end
        end
    end
    local ranks,names={},{}
    if GetProfessions and GetProfessionInfo then
        for _,index in pairs({GetProfessions()}) do
            local name,_,rank,_,_,_,line=GetProfessionInfo(index)
            if type(line)=="number" and type(rank)=="number" then ranks[line],names[line]=rank,name end
        end
    end
    local guid=UnitGUID and UnitGUID("player")
    -- Read-only learned-book snapshot, written by DaylightRecipes after a full
    -- own-profession scan. Absence is unknown, not proof a recipe is unlearned.
    local char=guid and DaylightRecipesDB and DaylightRecipesDB.chars and DaylightRecipesDB.chars[guid]
    return {api=api,ranks=ranks,names=names,saved=char and char.known or {},
        open=read(api.Profession),known=read(api.Known),faction=read(api.Faction)}
end
local function recipeUse(item,ctx)
    local book=ctx.recipeBook
    if not book then return end
    local future,unknown,known,relevant
    for _,entry in ipairs(recipeIndex[item.id] or {}) do
        local spell,data=entry.spell,entry.data
        local line,thresholds=data[1],data[2]
        local rank=book.ranks[line]
        local grey=type(thresholds)=="table" and thresholds[4]
        local side=read(book.api.VariantFaction,spell)
        if rank and type(grey)=="number" and rank<grey and
            (not side or side==book.faction) then
            relevant=true
            local ownOpen=book.open and not book.open.linked and book.open.line==line
            local set=book.saved[line] or (ownOpen and book.known)
            local native=not (book.open and book.open.linked) and read(C_TradeSkillUI and C_TradeSkillUI.GetRecipeInfo,spell)
            local yes=read(C_SpellBook and C_SpellBook.IsSpellKnown,spell)==true or
                type(native)=="table" and native.learned==true or type(set)=="table" and set[spell]==true
            if yes then known=true
            elseif type(set)=="table" or type(native)=="table" and native.learned==false then
                local at=tonumber(read(book.api.LearnAt,spell)) or tonumber(thresholds[1]) or 0
                if not future or at<future.at or at==future.at and spell<future.spell then
                    local name=read(C_Spell and C_Spell.GetSpellName,spell) or read(GetSpellInfo,spell) or ("recipe "..spell)
                    future={spell=spell,at=at,rank=rank,quantity=entry.quantity,text="Unlearned "..(book.names[line] or "profession").." recipe: "..name..
                        (at>0 and (" (skill "..at..").") or ".")}
                end
            else unknown=true end
        end
    end
    return {known=known,unknown=unknown or not relevant,future=not known and not unknown and future or nil}
end
local holidays={[263]=true,[264]=true}
local textures={[235446]=true,[235447]=true,[235448]=true,[235449]=true,[235450]=true,[235451]=true}
function BS.FaireAvailable()
    local today=read(C_DateAndTime and C_DateAndTime.GetCurrentCalendarTime)
    local api=C_Calendar
    local shown=api and read(api.GetMonthInfo,0)
    if type(today)~="table" or type(shown)~="table" or not today.year or not today.month or not today.monthDay
        or not shown.year or not shown.month or not api.GetNumDayEvents or not api.GetDayEvent then return end
    local stamp=GetTime and GetTime() or 0
    local dayKey=today.year..":"..today.month..":"..today.monthDay
    if faireCache and faireCache.day==dayKey and stamp-faireCache.stamp<60 then return faireCache.open end
    local base=(today.year-shown.year)*12+today.month-shown.month
    local upcoming=false
    for offset=base,base+1 do
        local month=read(api.GetMonthInfo,offset)
        if type(month)=="table" and type(month.numDays)=="number" then
            for day=offset==base and today.monthDay or 1,month.numDays do
                local count=read(api.GetNumDayEvents,offset,day)
                for index=1,type(count)=="number" and count or 0 do
                    local event=read(api.GetDayEvent,offset,day,index)
                    if type(event)=="table" and event.calendarType=="HOLIDAY" and
                        (holidays[event.eventID] or textures[event.iconTexture]) then
                        if offset==base and day==today.monthDay then
                            faireCache={day=dayKey,stamp=stamp,open=true};return true
                        end
                        upcoming=true
                    end
                end
            end
        end
    end
    -- A future Faire proves the calendar is populated. No data is not "closed".
    if upcoming then faireCache={day=dayKey,stamp=stamp,open=false};return false end
end
local function futureReason(row,item,ctx)
    if row.verdict~="Keep" or BS.ActiveEvaluator()~="practical" then return end
    local keep=row.facts and row.facts.keep
    if not keep or keep.always or keep.never or keep.off or keep.camp or keep.toy or
        keep.action and keep.action.now or keep.gear and keep.gear.upgrade then return end
    -- ItemTree distinguishes spare bank bags from upgrades for the worn set.
    -- Translate that structured purpose into B, not the provider's broad Keep.
    local bag=keep.bag
    if not row.questKeep and type(bag)=="table" and bag.keep==true and bag.spare==true then
        if item.bound==true or bag.reason=="bank" then
            return "Spare bag for this character's bank. Soulbound bags cannot be mailed to an alt.","spareBag",1
        end
        return "Spare bag for bank storage or an alt; not an upgrade for your equipped bags.","spareBag",1
    end
    local recipe=ctx.recipeUses and ctx.recipeUses[item.id]
    if recipe and recipe.known then return end
    local trade=keep.stock or keep.why and (keep.why.kind=="trade" or keep.why.kind=="recipe")
    if recipe and recipe.future and trade then
        local f=recipe.future
        return f.text,"futureRecipe",f.quantity,1+math.max(0,f.at-f.rank),"recipe:"..f.spell
    end
    if trade and (not recipe or recipe.unknown) then return end
    local moon=keep.darkmoon
    if moon and not moon.handIn then
        if moon.level and moon.level>(ctx.level or UnitLevel("player")) then
            return "Darkmoon Faire turn-in for a future level (requires "..moon.level..").",
                "faire",moon.count,1+moon.level-(ctx.level or UnitLevel("player")),"faire:"..tostring(moon.quest)
        elseif ctx.faireAvailable==false then
            return "Darkmoon Faire is not up; store this turn-in until it returns.","faire",moon.count,2,"faire:"..tostring(moon.quest)
        end
    end
    if BS.FutureQuestReason then
        local reason,quest=BS.FutureQuestReason(item,row.facts,ctx)
        if reason then
            local levels=quest and quest.level and math.max(0,quest.level-(ctx.level or UnitLevel("player"))) or 0
            return reason,"futureQuest",quest and quest.amount,1+levels,quest and ("quest:"..quest.id)
        end
    end
end

local function transferableBagSize(item, facts)
    if not item.loaded or item.classID~=1 or item.subClassID~=0 or item.count~=1
        or item.bound~=false or type(item.requiredLevel)~="number" then return end
    local keep=facts and facts.known and facts.keep
    if not keep or keep.off or keep.never or keep.always or keep.camp or keep.toy
        or (keep.action and keep.action.now) or (keep.gear and keep.gear.upgrade) then return end
    local bag=keep.bag
    if not bag or bag.kind~="normal" or (bag.keep and not bag.spare)
        or type(bag.slots)~="number" or bag.slots<=0 then return end
    -- A recipient's equipped slots cannot establish eligibility for a unique bag.
    if read(C_Item and C_Item.GetItemUniquenessByID,item.id)==true then return end
    return bag.slots
end

function BS.AltBagExclusionScope(item)
    local exclusions=BS.char and BS.char.altMailExclusions
    if type(item.guid)=="string" and item.guid~="" and not (exclusions and exclusions[item.id]) then
        return "copy",item.guid
    end
    return "item",item.id
end
function BS.IsAltBagExcluded(item)
    if not item or not BS.char or not BS.char.altMailExclusions then return false end
    local _,identity=BS.AltBagExclusionScope(item)
    return BS.char.altMailExclusions[identity]==true
end
function BS.AltUpgrade(row)
    return row and (row.altBagUpgrade or row.altEquipmentUpgrade or row.altRecipe or row.altMaterial)
end

function BS.SetAltBagExcluded(row,exclude)
    if not row or not (BS.AltUpgrade(row) or row.altMailExcluded) then return false end
    local expected=row.item
    local item=BS.ReadItem(expected.bag,expected.slot)
    if not item or item.guid~=expected.guid or item.id~=expected.id or item.link~=expected.link
        or (not item.guid and item.revision~=expected.revision) then
        BS.Print("That item changed. Refresh and choose it again.")
        return false
    end
    local _,identity=BS.AltBagExclusionScope(item)
    BS.char.altMailExclusions=BS.char.altMailExclusions or {}
    BS.char.altMailExclusions[identity]=exclude or nil
    BS.notice=nil
    BS.Scan()
    return true
end

local function upgradeFits(slot, item, capacity)
    return type(slot)=="table" and type(slot.guid)=="string" and slot.guid~=""
        and type(slot.slot)=="number" and slot.slot>0 and type(slot.at)=="number" and slot.at>0
        and type(slot.name)=="string" and slot.name~="" and type(slot.size)=="number"
        and slot.size>=0 and slot.size<capacity and type(slot.level)=="number" and slot.level>=item.requiredLevel
end

-- An attachment can leave the sender's bags before the server confirms the
-- letter. Recheck the promised recipient directly, independently of bag order.
function BS.CanMailAltBag(item,upgrade)
    if type(item)~="table" or type(upgrade)~="table" or not BS.initialized or not BS.char
        or BS.ActiveEvaluator()~="practical" or not (AltSteward and AltSteward.BagUpgradeSlots)
        or item.id~=upgrade.itemID or item.quest or item.tool or item.questUse or BS.IsAltBagExcluded(item)
        or BS.char.ignored[item.id] or BS.char.banked[item.id] or BS.char.releasedKeeps[item.id] then return false end
    local facts=BS.ItemTreeFacts(item)
    local capacity=transferableBagSize(item,facts)
    if not capacity or capacity~=upgrade.capacity then return false end
    BS.RebuildQuestNeeds()
    local ctx=BS.context or {}
    if BS.GetQuestUse(item) or (item.questID and BS.questNeeds.active[item.questID])
        or BS.FutureQuestReason(item,facts,ctx) or BS.SupplyReason(item,facts,ctx) then return false end
    local slots=read(AltSteward.BagUpgradeSlots)
    for _,slot in ipairs(type(slots)=="table" and slots or {}) do
        if upgradeFits(slot,item,capacity) and slot.guid==upgrade.guid and slot.name==upgrade.name
            and slot.slot==upgrade.slot and slot.size==upgrade.size then return true end
    end
    return false
end

local function savedSetItems()
    local protected={}
    local sets=C_EquipmentSet
    if not (sets and sets.GetEquipmentSetIDs and sets.GetItemIDs) then return protected end
    local setIDs=read(sets.GetEquipmentSetIDs)
    if type(setIDs)~="table" then return end
    for _,setID in ipairs(setIDs) do
        local ids=read(sets.GetItemIDs,setID)
        if type(ids)~="table" then return end
        for _,id in pairs(ids) do if type(id)=="number" and id>0 then protected[id]=true end end
    end
    return protected
end

local function transferableEquipment(item,facts)
    if BS.PlayerGearUpgrade and BS.PlayerGearUpgrade(item) then return false end
    local keep=facts and facts.known and facts.keep
    if not keep or not item.loaded or not item.link or item.count~=1 or item.bound~=false
        or (item.classID~=2 and item.classID~=4) or not item.equipLoc or item.equipLoc==""
        or keep.off or keep.never or keep.always or keep.toy or keep.camp or keep.marked or keep.byUse
        or (keep.action and keep.action.now) or (keep.gear and keep.gear.upgrade) then return false end
    for _,tag in ipairs(keep.tags or {}) do if tag=="keep" then return false end end
    return true
end

local function validOffer(u,item)
    return type(u)=="table" and u.kind=="equipment" and u.itemID==item.id
        and type(u.guid)=="string" and u.guid~="" and type(u.name)=="string" and u.name~=""
        and type(u.slot)=="number" and u.slot>0 and type(u.at)=="number" and u.at>0
        and type(u.gain)=="number" and u.gain>0 and type(u.reason)=="string" and u.reason~=""
        and type(u.signature)=="string" and u.signature~=""
end

function BS.CanMailAltEquipment(item,upgrade)
    if type(item)~="table" or not validOffer(upgrade,item) or not BS.initialized or not BS.char
        or BS.ActiveEvaluator()~="practical" or not (AltSteward and AltSteward.EquipmentUpgradeSlots)
        or item.quest or item.tool or item.questUse or BS.IsAltBagExcluded(item)
        or BS.char.ignored[item.id] or BS.char.banked[item.id] or BS.char.releasedKeeps[item.id] then return false end
    local facts=BS.ItemTreeFacts(item)
    if not transferableEquipment(item,facts) then return false end
    local protected=savedSetItems()
    if not protected or protected[item.id] then return false end
    BS.RebuildQuestNeeds()
    local ctx=BS.context or {}
    if BS.GetQuestUse(item) or (item.questID and BS.questNeeds.active[item.questID])
        or BS.FutureQuestReason(item,facts,ctx) or BS.SupplyReason(item,facts,ctx) then return false end
    local slots=read(AltSteward.EquipmentUpgradeSlots,item.link)
    for _,u in ipairs(type(slots)=="table" and slots or {}) do
        if validOffer(u,item) and u.signature==upgrade.signature and u.guid==upgrade.guid and
            u.slot==upgrade.slot and u.name==upgrade.name then return true end
    end
    return false
end

local function reserveEquipment(candidates,ctx)
    if #candidates==0 then return end
    local protected=savedSetItems()
    local recipients=read(AltSteward.EquipmentUpgradeRecipients)
    if not protected or type(recipients)~="table" or #recipients==0 then return end
    local offers,byLink={},{}
    for _,item in ipairs(candidates) do
        if not protected[item.id] then
            local slots=byLink[item.link]
            if not slots then
                slots=read(AltSteward.EquipmentUpgradeSlots,item.link,recipients)
                slots=type(slots)=="table" and slots or {}
                byLink[item.link]=slots
            end
            for _,u in ipairs(slots) do
                if validOffer(u,item) then offers[#offers+1]={item=item,u=u} end
            end
        end
    end
    table.sort(offers,function(a,b)
        if a.u.gain~=b.u.gain then return a.u.gain>b.u.gain end
        if a.u.guid~=b.u.guid then return a.u.guid<b.u.guid end
        if a.u.slot~=b.u.slot then return a.u.slot<b.u.slot end
        if a.item.bag~=b.item.bag then return a.item.bag<b.item.bag end
        return a.item.slot<b.item.slot
    end)
    local assigned={}
    for _,offer in ipairs(offers) do
        local item,u=offer.item,offer.u
        local location=key(item)
        local used=assigned[u.guid] or {}
        if not ctx.altEquipmentUpgrades[location] and not used[u.slot] and not (u.uniqueKey and used[u.uniqueKey])
            and not (u.blocksOffHand and used[17]) and not (u.blocksMainHand and used[16]) then
            assigned[u.guid]=used
            used[u.slot]=true
            if u.uniqueKey then used[u.uniqueKey]=true end
            if u.blocksOffHand then used[17]=true end
            if u.blocksMainHand then used[16]=true end
            ctx.altEquipmentUpgrades[location]={id=item.id,link=item.link,guid=item.guid,
                reason=("Send to %s. %s"):format(u.name,u.reason),recipient=u}
        end
    end
end

local function reserveAltBags(candidates, ctx)
    if #candidates==0 then return end
    local slots=read(AltSteward and AltSteward.BagUpgradeSlots)
    if type(slots)~="table" or #slots==0 then return end
    table.sort(candidates,function(a,b)
        if a.size~=b.size then return a.size>b.size end
        if a.item.requiredLevel~=b.item.requiredLevel then return a.item.requiredLevel>b.item.requiredLevel end
        if a.item.bag~=b.item.bag then return a.item.bag<b.item.bag end
        return a.item.slot<b.item.slot
    end)
    local assigned={}
    for _,candidate in ipairs(candidates) do
        local item,size=candidate.item,candidate.size
        -- Alt Steward returns compatible slots ordered smallest first.
        for i,slot in ipairs(slots) do
            if not assigned[i] and upgradeFits(slot,item,size) then
                assigned[i]=true
                local change=slot.size==0 and "Fills an empty bag slot" or ("Replaces their "..slot.size.."-slot bag")
                local reason=string.format("Send to %s. %s with a %d-slot bag (+%d slots).",
                    slot.name,change,size,size-slot.size)
                local recipient={guid=slot.guid,name=slot.name,level=slot.level,slot=slot.slot,
                    size=slot.size,at=slot.at,capacity=size,itemID=item.id}
                ctx.altBagUpgrades[key(item)]={id=item.id,link=item.link,guid=item.guid,reason=reason,recipient=recipient}
                break
            end
        end
    end
end

function BS.BuildBankContext(items,ctx)
    ctx.bankSurplus,ctx.altBagUpgrades,ctx.altEquipmentUpgrades={},{},{}
    if BS.ActiveEvaluator()~="practical" then return end
    ctx.recipeBook,ctx.recipeUses=recipeContext(),{}
    local moon
    for _,item in ipairs(items) do
        ctx.recipeUses[item.id]=recipeUse(item,ctx)
        local facts=item.supplyFacts
        if facts and facts.keep and facts.keep.darkmoon then moon=true end
    end
    ctx.faireAvailable=moon and BS.FaireAvailable()
    local materials,bagCandidates,gearCandidates={},{},{}
    for _,item in ipairs(items) do
        local facts=item.supplyFacts or BS.ItemTreeFacts(item)
        local keep=facts and facts.keep
        local explicit=(ctx.ignored and ctx.ignored[item.id]) or (ctx.banked and ctx.banked[item.id])
            or (ctx.releasedKeeps and ctx.releasedKeeps[item.id])
        if not explicit and keep and not keep.off and not keep.never and not keep.always
            and not item.quest and not item.questUse and not item.tool then
            if AltSteward and AltSteward.BagUpgradeSlots and not BS.IsAltBagExcluded(item) then
                local size=transferableBagSize(item,facts)
                if size and not (BS.FutureQuestReason and BS.FutureQuestReason(item,facts,ctx)) then
                    bagCandidates[#bagCandidates+1]={item=item,size=size}
                end
            end
            if AltSteward and AltSteward.EquipmentUpgradeSlots and transferableEquipment(item,facts)
                and not BS.IsAltBagExcluded(item) and not (item.questID and BS.questNeeds and BS.questNeeds.active[item.questID])
                and not BS.FutureQuestReason(item,facts,ctx) and not BS.SupplyReason(item,facts,ctx) then
                gearCandidates[#gearCandidates+1]=item
            end
            local info=BS.SupplyInfo(item,facts,ctx)
            if info and not BS.SupplyReason(item,facts,ctx) then
                for _,pool in ipairs(info.pools) do
                    local best=ctx.supplies and ctx.supplies.best[pool]
                    -- Store useful equal-tier spares, not outgrown consumables.
                    if best and info.strength>=best.strength then
                        mark(ctx,item,"spareSupply","Useful spare supply; a working stack stays in your bags.")
                        break
                    end
                end
            end
            local stock=keep.stock
            local skills=facts.uses and facts.uses.reagentSkills
            if item.classID==7 and not (ctx.materialClaims and ctx.materialClaims[key(item)])
                and stock and (stock.every or tonumber(stock.cap))
                and type(skills)=="table" and #skills>0 then
                local group=materials[item.id] or {items={},need=tonumber(stock.cap)}
                materials[item.id]=group;group.items[#group.items+1]=item
            end
        end
    end
    reserveAltBags(bagCandidates,ctx)
    reserveEquipment(gearCandidates,ctx)
    for _,group in pairs(materials) do
        table.sort(group.items,function(a,b)
            if a.count~=b.count then return a.count>b.count end
            if a.bag~=b.bag then return a.bag<b.bag end
            return a.slot<b.slot
        end)
        local required=math.max(1,group.need or group.items[1].count)
        local carried=0
        for _,item in ipairs(group.items) do
            if carried<required then carried=carried+item.count
            else mark(ctx,item,"spareMaterial","Surplus crafting material; working stock stays in your bags.") end
        end
    end
end

-- Classify ItemTree's reason for holding an item before deciding its destination.
-- A future use and the provider Keep it explains are the same demand.
function BS.BankClaims(claims,row,item,ctx)
    if BS.IsAltBagExcluded(item) then
        claims[#claims+1]={kind="excluded",route="Keep",reason="You chose to keep this item here. Manage it in Send to alt.",
            fields={altMailExcluded=true,protectedByProvider=true}}
    end
    if ctx.banked and ctx.banked[item.id] then
        claims[#claims+1]={kind="manualBank",route="Bank",reason="You chose Keep in bank / bank alt.",
            fields={bankKeep=true}}
    end
    if item.questUse and item.questUse.blocked~=false or
        item.questID and BS.questNeeds and BS.questNeeds.active and BS.questNeeds.active[item.questID] then return end
    if row.keepRule=="keepGear" then return end
    local location=key(item)
    local upgrade=(ctx.altBagUpgrades and ctx.altBagUpgrades[location]) or
        (ctx.altEquipmentUpgrades and ctx.altEquipmentUpgrades[location])
    if upgrade and BS.ActiveEvaluator()=="practical" and item.bound==false
        and upgrade.id==item.id and upgrade.link==item.link and (not upgrade.guid or upgrade.guid==item.guid)
        and (upgrade.recipient.kind~="equipment" or transferableEquipment(item,row.facts)) then
        local fields={protectedByProvider=true}
        if upgrade.recipient.kind=="equipment" then fields.altEquipmentUpgrade=upgrade.recipient
        else fields.altBagUpgrade=upgrade.recipient end
        claims[#claims+1]={kind="transfer",route="Send to alt",recipient=upgrade.recipient,
            reason=upgrade.reason,fields=fields}
    end

    local reason,source,units,depth,demandKey=futureReason(row,item,ctx)
    if not reason then
        local spare=ctx.bankSurplus and ctx.bankSurplus[location]
        if spare and spare.id==item.id and spare.link==item.link and (not spare.guid or spare.guid==item.guid) then
            reason,source=spare.reason,spare.source
        end
    end
    if reason then
        claims[#claims+1]={kind="storage",route="Bank",reason=reason,source=source,units=units or item.count,
            depth=depth or 1,demandKey=demandKey,demandUnits=units,
            evidence=source~="spareBag" or item.bound==true or row.facts.keep.bag.reason=="bank",fields={bankKeep=true}}
        return true
    end
end
