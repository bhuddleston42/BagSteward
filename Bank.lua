local _, BS = ...
local function key(item) return tostring(item.bag)..":"..tostring(item.slot) end
local function mark(ctx,item,reason)
    ctx.bankSurplus[key(item)]={id=item.id,link=item.link,guid=item.guid,reason=reason}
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
                    recipeIndex[id][#recipeIndex[id]+1]={spell=spell,data=data}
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
                    future={spell=spell,at=at,text="Unlearned "..(book.names[line] or "profession").." recipe: "..name..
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
    local recipe=ctx.recipeUses and ctx.recipeUses[item.id]
    if recipe and recipe.known then return end
    local trade=keep.stock or keep.why and (keep.why.kind=="trade" or keep.why.kind=="recipe")
    if recipe and recipe.future and trade then return recipe.future.text end
    if trade and (not recipe or recipe.unknown) then return end
    local moon=keep.darkmoon
    if moon and not moon.handIn then
        if moon.level and moon.level>(ctx.level or UnitLevel("player")) then
            return "Darkmoon Faire turn-in for a future level (requires "..moon.level..")."
        elseif ctx.faireAvailable==false then return "Darkmoon Faire is not up; store this turn-in until it returns." end
    end
    return BS.FutureQuestReason and BS.FutureQuestReason(item,row.facts,ctx)
end
function BS.BuildBankContext(items,ctx)
    ctx.bankSurplus={}
    if BS.ActiveEvaluator()~="practical" then return end
    ctx.recipeBook,ctx.recipeUses=recipeContext(),{}
    local moon
    for _,item in ipairs(items) do
        ctx.recipeUses[item.id]=recipeUse(item,ctx)
        local facts=item.supplyFacts
        if facts and facts.keep and facts.keep.darkmoon then moon=true end
    end
    ctx.faireAvailable=moon and BS.FaireAvailable()
    local materials={}
    for _,item in ipairs(items) do
        local facts=item.supplyFacts or BS.ItemTreeFacts(item)
        local keep=facts and facts.keep
        local explicit=(ctx.ignored and ctx.ignored[item.id]) or (ctx.banked and ctx.banked[item.id])
            or (ctx.releasedKeeps and ctx.releasedKeeps[item.id])
        if not explicit and keep and not keep.off and not keep.never and not keep.always
            and not item.quest and not item.questUse and not item.tool then
            local info=BS.SupplyInfo(item,facts,ctx)
            if info and not BS.SupplyReason(item,facts,ctx) then
                for _,pool in ipairs(info.pools) do
                    local best=ctx.supplies and ctx.supplies.best[pool]
                    -- Store useful equal-tier spares, not outgrown consumables.
                    if best and info.strength>=best.strength then
                        mark(ctx,item,"Useful spare supply; a working stack stays in your bags.")
                        break
                    end
                end
            end
            local stock=keep.stock
            local skills=facts.uses and facts.uses.reagentSkills
            if item.classID==7 and stock and (stock.every or tonumber(stock.cap))
                and type(skills)=="table" and #skills>0 then
                local group=materials[item.id] or {items={},need=tonumber(stock.cap)}
                materials[item.id]=group;group.items[#group.items+1]=item
            end
        end
    end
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
            else mark(ctx,item,"Surplus crafting material; working stock stays in your bags.") end
        end
    end
end

function BS.ApplyBankDecision(row,item,ctx)
    if ctx.banked and ctx.banked[item.id] then
        row.verdict,row.letter,row.bankKeep="Bank","B",true
        row.reason="You chose Keep in bank / bank alt."
        return
    end
    if ctx.ignored and ctx.ignored[item.id] or row.protectedTool or row.supplyReserve or item.questUse then return end
    if item.questID and BS.questNeeds and BS.questNeeds.active and BS.questNeeds.active[item.questID] then return end
    local later=futureReason(row,item,ctx)
    if later then
        row.verdict,row.letter,row.bankKeep,row.reason="Bank","B",true,later
        row.questKeep=nil
        return
    end
    if row.questKeep then return end
    local reserve=ctx.bankSurplus and ctx.bankSurplus[key(item)]
    if reserve and reserve.id==item.id and reserve.link==item.link and
        (not reserve.guid or reserve.guid==item.guid) then
        row.verdict,row.letter,row.bankKeep="Bank","B",true
        row.reason=reserve.reason
    end
end
