local _, BS = ...
-- Native quest log + public QuestieDB contract 2 + a read-only RXP adapter.
-- No worldwide "ever used in a quest" blacklist, and no writes to other addons.
local function Safe(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if ok then return value end
end
local function Done(id)
    return Safe(C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted, id) == true
        or Safe(IsQuestFlaggedCompleted, id) == true
end
local function Name(text)
    if type(text) ~= "string" then return nil end
    return text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):match("^%s*(.-)%s*$")
end
function BS.GetRXP()
    local ace = LibStub and LibStub("AceAddon-3.0", true)
    return ace and Safe(ace.GetAddon, ace, "RXPGuides", true)
end
local function Library()
    local lib = LibQuestieDB
    if lib and lib.Quest and Safe(lib.RequireContract, 2) then return lib end
end
local function DB(lib, id, key)
    return lib and Safe(lib.Quest.Get, id, key)
end
local function Add(map, id, name, amount, questID, title, source)
    if type(amount) ~= "number" or amount <= 0 then return end
    local entries
    if type(id) == "number" and id > 0 then
        map.byID[id] = map.byID[id] or {}; entries = map.byID[id]
    elseif name and name ~= "" then
        name = Name(name); map.byName[name] = map.byName[name] or {}; entries = map.byName[name]
    end
    if not entries then return end
    local key = "q:" .. tostring(questID)
    local old = entries[key]
    if not old or amount > old.amount then
        entries[key] = {id=questID, title=type(title)=="string" and title~="" and title or ("Quest "..tostring(questID)),
            amount=amount, source=source}
    end
end
local function QuestItems(map, lib, id, title, source)
    local objectives = DB(lib,id,"objectives")
    for _, entry in ipairs(type(objectives)=="table" and type(objectives[3])=="table" and objectives[3] or {}) do
        if type(entry)=="table" then Add(map, entry[1], nil, tonumber(entry[3]) or math.huge, id, title, source) end
    end
    -- These have no public quantity; keep their copies conservatively.
    for _, itemID in ipairs(DB(lib,id,"requiredSourceItems") or {}) do
        Add(map,itemID,nil,math.huge,id,title,source.." (required source item)")
    end
end
function BS.RebuildQuestNeeds()
    local map = {byID={},byName={},future={byID={},byName={}}}
    local lib, active = Library(), {}
    local log = C_QuestLog or {}
    local n = Safe(log.GetNumQuestLogEntries) or Safe(GetNumQuestLogEntries) or 0
    for index=1,n do
        local info = Safe(log.GetInfo,index)
        if not info and GetQuestLogTitle then
            local title,_,_,header,_,_,_,id = GetQuestLogTitle(index)
            info = {questID=id,title=title,isHeader=header}
        end
        local id = info and not info.isHeader and info.questID
        if type(id)=="number" and id > 0 then
            active[id]=true
            local title = info.title or DB(lib,id,"name") or ("Quest "..id)
            -- Keep complete-but-unturned quests in the reservation.
            QuestItems(map,lib,id,title,"QuestieDB / active quest")
            for _, objective in ipairs(Safe(log.GetQuestObjectives,id) or {}) do
                if objective.type=="item" then
                    local text=Name(objective.text)
                    local name, parsed
                    if text then
                        name, parsed = text:match("^(.-):%s*%d+%s*/%s*(%d+)%s*$")
                        if not name then parsed,name=text:match("^%d+%s*/%s*(%d+)%s+(.+)$") end
                    end
                    Add(map,objective.itemID,name,tonumber(objective.numRequired) or tonumber(parsed) or math.huge,
                        id,title,"Active quest log")
                end
            end
            local link=Safe(GetQuestLogSpecialItemInfo,index)
            if type(link)=="string" then
                Add(map,tonumber(link:match("item:(%d+)")),nil,1,id,title,"Active quest item")
            end
        end
    end
    local rxp=BS.GetRXP()
    local guide=type(rxp)=="table" and rxp.currentGuide
    if type(guide)=="table" and type(guide.steps)=="table" then
        local current=tonumber(Safe(rxp.GetGuideProgress,guide)) or
            tonumber(RXPCData and RXPCData.currentStep) or 1
        for index,step in ipairs(guide.steps) do
            for _, element in ipairs(type(step)=="table" and step.elements or {}) do
                local id=tonumber(element.questId)
                local usable=id and id>0 and (active[id] or not Done(id)) and
                    not (type(rxp.disabledQuests)=="table" and rxp.disabledQuests[id]==true)
                local title=usable and (DB(lib,id,"name") or element.title or ("Quest "..id))
                local minimum=usable and tonumber(DB(lib,id,"requiredLevel"))
                local questLevel=usable and tonumber(DB(lib,id,"questLevel"))
                local later=usable and not active[id] and
                    ((minimum and minimum>UnitLevel("player")) or
                    (not step.active and index>current and questLevel and questLevel>UnitLevel("player")))
                local target=later and map.future or map
                -- The parsed guide already filters class/race. Read only linked
                -- quest collects; don't protect ordinary consumable-shopping lists.
                -- completed/skip on collect means "gathered", not "handed in".
                if usable and element.tag=="collect" and not element.profession then
                    local amount=tonumber(element.qty)
                    if step.active and type(element.numRequired)=="number" and
                        (element.numRequired>0 or element.completed) then amount=element.numRequired end
                    Add(target,tonumber(element.id),nil,amount or 1,id,title,"RXP "..(guide.name or "guide"))
                elseif usable and (element.tag=="turnin" or element.tag=="dailyturnin") and
                    (index>=current or step.active or active[id]) then
                    QuestItems(target,lib,id,title,"RXP turn-in / QuestieDB")
                end
            end
        end
    end
    map.active=active
    BS.questNeeds=map
    BS.questTotals=nil
    BS.questStatus=string.format("Quest log; QuestieDB %s; RXP %s.",
        lib and "available" or "absent", guide and (guide.name or "loaded guide") or "no loaded guide")
end
local function AllowedMask(mask,id)
    if mask==nil or mask==0 then return true end
    local band=bit and bit.band or bit32 and bit32.band
    if type(mask)~="number" or type(id)~="number" or id<1 or id>32 or not band then return false end
    return band(mask,2^(id-1))~=0
end
function BS.FutureQuestReason(item,facts,ctx)
    local map=BS.questNeeds or {}
    local future=map.future or {byID={},byName={}}
    local candidates,guided={},{}
    for _,entries in ipairs({future.byID[item.id] or {},future.byName[Name(item.name)] or {}}) do
        for _,entry in pairs(entries) do candidates[entry.id]=true;guided[entry.id]=entry end
    end
    local quests=facts and facts.quests or {}
    for _,list in ipairs({quests.needs or {},quests.starts or {}})do for _,id in ipairs(list)do candidates[id]=true end end
    local lib=Library()
    local related=lib and lib.Item and Safe(lib.Item.Get,item.id,"relatedQuests")
    for _,id in ipairs(type(related)=="table" and related or {})do candidates[id]=true end
    if item.questID then candidates[item.questID]=true end
    local race,class
    if UnitRace then race=select(3,UnitRace("player")) end
    if UnitClass then class=select(3,UnitClass("player")) end
    local rxp=BS.GetRXP()
    local chosen
    for id in pairs(candidates) do
        local active=map.active and map.active[id]
        local disabled=rxp and rxp.disabledQuests and rxp.disabledQuests[id]
        local minimum=tonumber(DB(lib,id,"requiredLevel"))
        local applicable=guided[id] or (minimum and minimum>(ctx.level or UnitLevel("player"))
            and AllowedMask(DB(lib,id,"requiredRaces"),race) and AllowedMask(DB(lib,id,"requiredClasses"),class))
        if applicable and not active and not disabled and not Done(id) and (not chosen or id<chosen.id) then
            local required=minimum and minimum>(ctx.level or UnitLevel("player"))
            chosen={id=id,name=DB(lib,id,"name") or guided[id] and guided[id].title or ("Quest "..id),
                level=required and minimum or tonumber(DB(lib,id,"questLevel")),
                label=required and "requires level " or "guide quest level "}
        end
    end
    if chosen then
        return "Future quest: "..chosen.name..(chosen.level and chosen.level>0 and (" ("..chosen.label..chosen.level..").") or ".")
    end
end
local function BagTotal(id)
    if BS.questTotals then return BS.questTotals[id] or 0 end
    local totals={}
    local last=NUM_BAG_SLOTS or 4
    if Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag then last=math.max(last,Enum.BagIndex.ReagentBag) end
    for bag=0,last do
        for slot=1,C_Container.GetContainerNumSlots(bag) or 0 do
            local info=C_Container.GetContainerItemInfo(bag,slot)
            if info and info.itemID then totals[info.itemID]=(totals[info.itemID] or 0)+(info.stackCount or 1) end
        end
    end
    BS.questTotals=totals
    return totals[id] or 0
end
function BS.QuestAmount(amount)
    return amount==math.huge and "unknown quantity" or tostring(math.ceil(amount))
end
-- A permanent item class/bind flag is not a lifetime quest reservation. ItemTree's
-- public completed-quest facts let leftovers return to the chosen evaluator.
-- A quest still in the log or the guide (including a repeatable) takes precedence.
function BS.QuestIsRetired(item, facts)
    if item.questUse then return false end
    local quests = facts and facts.quests or {}
    local active = BS.questNeeds and BS.questNeeds.active or {}
    if item.questID and active[item.questID] then return false end
    for _, list in ipairs({quests.needs or {}, quests.starts or {}}) do
        for _, id in ipairs(list) do if active[id] or not Done(id) then return false end end
    end
    if item.questID and Done(item.questID) then return true end
    local finished = facts and facts.keep and facts.keep.finished
    if finished and type(finished.complete)=="table" and #finished.complete>0 then
        for _, id in ipairs(finished.complete) do if active[id] then return false end end
        return true
    end
    if quests.stale then
        for _, id in ipairs(quests.staleAfter or {}) do if active[id] then return false end end
        for _, id in ipairs(quests.staleAfter or {}) do if Done(id) then return true end end
    end
    return false
end
function BS.GetQuestUse(item)
    local map=BS.questNeeds
    if not map then return nil end
    local entries={}
    for _, source in ipairs({map.byID[item.id] or {},map.byName[Name(item.name)] or {}}) do
        for key,entry in pairs(source) do
            if not entries[key] or entry.amount>entries[key].amount then entries[key]=entry end
        end
    end
    local required,quests=0,{}
    for _,entry in pairs(entries) do required=required+entry.amount; quests[#quests+1]=entry end
    if #quests==0 then return nil end
    table.sort(quests,function(a,b)return a.id<b.id end)
    local total=BagTotal(item.id)
    return {required=required,total=total,quests=quests,blocked=total-(item.count or 1)<required,
        text=BS.QuestAmount(required).." reserved for "..quests[1].title..
            (#quests>1 and (" and "..(#quests-1).." other quest(s)") or "")}
end
function BS.WatchQuestGuide()
    if not BS.questCallbacks and Questie and Questie.API then
        Safe(Questie.API.RegisterOnReady,function() BS.QueueScan() end)
        Safe(Questie.API.RegisterForQuestUpdates,function() BS.QueueScan() end)
        BS.questCallbacks=true
    end
    if BS.questTicker or not C_Timer.NewTicker then return end
    local previousGuide,previousStep
    BS.questTicker=C_Timer.NewTicker(2,function()
        local rxp=BS.GetRXP()
        local guide=type(rxp)=="table" and rxp.currentGuide
        local step=guide and Safe(rxp.GetGuideProgress,guide)
        if guide~=previousGuide or step~=previousStep then
            previousGuide,previousStep=guide,step; BS.QueueScan()
        end
    end)
end
