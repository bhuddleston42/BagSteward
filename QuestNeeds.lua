local _, BS = ...
-- Native quest log, QuestieDB and the player's loaded guides.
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
function BS.BankQuestItems(id)
    local map,result={byID={},byName={}},{}
    if id then QuestItems(map,Library(),id,nil,"Quest") end
    for itemID,entries in pairs(map.byID) do
        for _,entry in pairs(entries) do result[itemID]=entry.amount end
    end
    return result
end

local function ZygorProgress()
    local viewer = ZygorGuidesViewer
    local guide = viewer and viewer.CurrentGuide
    local current = viewer and tonumber(viewer.CurrentStepNum)
    if guide and guide.fully_parsed and type(guide.steps)=="table" and current and guide.steps[current] then
        return guide,current
    end
end

-- A guide can retain skipped collections and optional future branches. Only
-- suppress passive entries when both the log and the quest level are known.
local function staleGuideQuest(map,active,id,current,level)
    if not map.logKnown or active[id] or current or not level or level<=0 then return false end
    local player=UnitLevel and UnitLevel("player")
    return player and player>=level+10
end

local function ZygorNeeds(map,lib,active,guide,current)
    local seen = {}
    for index=current,#guide.steps do
        local step = guide.steps[index]
        if step and type(step.goals)=="table" and Safe(step.AreRequirementsMet,step,nil,true) then
            for _,goal in ipairs(step.goals) do
                local id = tonumber(goal.questid)
                local collect = goal.action=="get" or goal.action=="collect"
                local handIn = goal.action=="turnin" or goal.action=="accept"
                if id and id>0 and (collect or handIn) and (active[id] or not Done(id))
                    and Safe(goal.IsVisible,goal)
                    and not staleGuideQuest(map,active,id,index==current,tonumber(DB(lib,id,"questLevel"))) then
                    local title = DB(lib,id,"name") or goal.quest or ("Quest "..id)
                    local source = "Zygor step "..index
                    map.zygorQuests[id] = true
                    if collect then
                        Add(map,tonumber(goal.targetid),goal.target,tonumber(goal.count) or 1,id,title,source)
                    elseif not seen[id] then
                        QuestItems(map,lib,id,title,source)
                        seen[id] = true
                    end
                end
            end
        end
    end
end

function BS.RebuildQuestNeeds()
    local map = {byID={},byName={},future={byID={},byName={}}}
    local lib, active = Library(), {}
    local log = C_QuestLog or {}
    local n = Safe(log.GetNumQuestLogEntries) or Safe(GetNumQuestLogEntries)
    map.logKnown=type(n)=="number" and n>=0
    n=map.logKnown and n or 0
    for index=1,n do
        local info = Safe(log.GetInfo,index)
        if not info and GetQuestLogTitle then
            local title,_,_,header,_,_,_,id = GetQuestLogTitle(index)
            info = {questID=id,title=title,isHeader=header}
        end
        local id = info and not info.isHeader and info.questID
        if not info or (not info.isHeader and (type(id)~="number" or id<=0)) then map.logKnown=false end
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
                if usable and staleGuideQuest(map,active,id,step.active or index==current,questLevel) then
                    usable=false
                end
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
    local zygor,current = ZygorProgress()
    map.zygorQuests = {}
    if zygor then ZygorNeeds(map,lib,active,zygor,current) end
    map.active=active
    BS.questNeeds=map
    BS.questTotals=nil
    BS.questStatus=string.format("Quest log; QuestieDB %s; RXP %s; Zygor %s.",
        lib and "available" or "absent", guide and (guide.name or "loaded guide") or "no loaded guide",
        zygor and ((zygor.title_short or zygor.title or "guide").." (step "..current..")") or "no loaded guide")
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
                amount=guided[id] and guided[id].amount,
                level=required and minimum or tonumber(DB(lib,id,"questLevel")),
                label=required and "requires level " or "guide quest level "}
        end
    end
    if chosen then
        local amount=chosen.amount or BS.BankQuestItems(chosen.id)[item.id]
        -- Quest sources without a count establish a use, but supply no numeric target.
        chosen.amount=amount and amount<math.huge and amount or nil
        return "Future quest: "..chosen.name..(chosen.level and chosen.level>0 and (" ("..chosen.label..chosen.level..").") or "."), chosen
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
    local finished = facts and facts.keep and facts.keep.finished
    if finished then
        if #(finished.abandoned or {})>0 or #(finished.below or {})>0 then return false end
        for _, id in ipairs(finished.complete or {}) do if active[id] or not Done(id) then return false end end
    end
    if item.questID and Done(item.questID) then return true end
    if finished and type(finished.complete)=="table" and #finished.complete>0 then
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

-- Review evidence, not a disposal decision. Missing from the log alone never
-- proves an item is obsolete, and this does not release any Keep protection.
-- ItemTree's public finished facts already check other uses and quest chains.
local rewardTurnIns = {[748]=59} -- Stormwind Armor Marker / Cloth and Leather Armor.
function BS.QuestClutter(item, facts, ctx)
    local map=BS.questNeeds
    if not item.loaded or not map or map.logKnown~=true then return end
    local lib=Library()
    local level=ctx and ctx.level or UnitLevel("player")
    local voucher=rewardTurnIns[item.id]
    local quests=facts and facts.quests or {}
    local finished=facts and facts.known~=false and facts.keep and facts.keep.finished
    if not voucher and type(finished)~="table" and not item.questID and
        not ((item.quest or item.retiredQuest) and (#(quests.needs or {})>0 or #(quests.starts or {})>0)) then return end
    local oldVoucher=voucher and type(level)=="number" and tonumber(DB(lib,voucher,"questLevel"))
    oldVoucher=oldVoucher and oldVoucher>0 and level>=oldVoucher+10
    -- An actively reserved item is useful even if another associated quest ended.
    if item.questUse then
        if not oldVoucher or type(item.questUse.quests)~="table" or #item.questUse.quests==0 then return end
        for _,use in ipairs(item.questUse.quests) do
            if use.id~=voucher or not map.active[voucher] then return end
        end
    end
    if BS.FutureQuestReason and BS.FutureQuestReason(item,facts,ctx or {}) then return end
    local evidence,ids={},{}
    local labels={complete="Completed quest",abandoned="Abandoned quest",below="Outlevelled quest"}
    for _,kind in ipairs({"complete","abandoned","below"}) do
        for _,id in ipairs(type(finished)=="table" and type(finished[kind])=="table" and finished[kind] or {}) do
            if type(id)=="number" and id>0 then evidence[id]=kind;ids[id]=true end
        end
    end
    for _,list in ipairs({quests.needs or {},quests.starts or {}}) do
        for _,id in ipairs(list) do
            if type(id)=="number" and id>0 then
                if not (id==voucher and oldVoucher) then
                    if map.active[id] or not Done(id) then return end
                    evidence[id]="complete"
                end
                ids[id]=true
            end
        end
    end
    if voucher then ids[voucher]=true end
    if type(item.questID)=="number" and item.questID>0 then
        ids[item.questID]=true
        if Done(item.questID) then evidence[item.questID]="complete" end
    end
    local entries={}
    for id in pairs(ids) do
        if map.active[id] and not (id==voucher and oldVoucher) then return end
        local kind=evidence[id]
        if id==voucher and not kind then
            if Done(id) then kind="complete"
            elseif oldVoucher then kind="reward" end
        end
        if kind then
            local title=finished and finished.titles and finished.titles[id] or DB(lib,id,"name") or ("Quest "..id)
            local qlevel=tonumber(DB(lib,id,"questLevel"))
            entries[#entries+1]={id=id,title=title,kind=kind,level=qlevel,active=map.active[id]==true}
        end
    end
    if #entries==0 then return end
    table.sort(entries,function(a,b)return a.id<b.id end)
    local first=entries[1]
    local summary=(labels[first.kind] or "Old reward turn-in")..": "..first.title
    if first.level and first.level>0 then summary=summary.." (level "..first.level..")" end
    local lines={summary.."."}
    for n=2,#entries do
        local e=entries[n];lines[#lines+1]=(labels[e.kind] or "Old reward turn-in")..": "..e.title.."."
    end
    if first.kind=="reward" then
        lines[#lines+1]="You are level "..level..". The quest is still available for review; outlevelling its armour does not remove its other rewards."
        if first.active then lines[#lines+1]="Still in your quest log: quest protection remains in effect." end
        for _,rep in ipairs(DB(lib,first.id,"reputationReward") or {}) do
            if type(rep)=="table" and type(rep[1])=="number" and type(rep[2])=="number" and rep[2]>0 then
                lines[#lines+1]="Database reputation reward: "..rep[2].." with "..(rep[1]==72 and "Stormwind" or ("faction "..rep[1])).."."
            end
        end
    else
        lines[#lines+1]="Review the item before removing it; an abandoned or low-level quest may still be worth returning to."
    end
    return {quests=entries,summary=summary,text=table.concat(lines,"\n")}
end

function BS.QuestClutterDetail(row)
    local info=row and row.questClutter
    if not info then return "" end
    if row.obsoleteQuest then
        return "\n\nOBSOLETE QUEST ITEM — X\n"..info.summary..
            "\nAll known quest uses are completed, with no remaining known use.\n"..row.reason
    end
    return "\n\nQUEST LEFTOVERS — REVIEW\n"..info.text..
        "\nCurrent "..(row.verdict or "Review").." advice and your Keep/Bank choices remain in effect."
end

-- Only completed, quest-only bound items can cross from review into normal
-- recommendations. Abandonment and low-level rewards still carry caveats.
function BS.ObsoleteQuestClaim(item,facts,clutter)
    if BS.ActiveEvaluator()~="practical" or not clutter or not item.loaded or
        item.classID~=12 or item.bound~=true or item.questUse or item.tool then return end
    local keep=facts and facts.keep
    local finished=keep and keep.finished
    local uses=facts and facts.uses
    if not facts or facts.known~=true or not keep or keep.off or keep.always or keep.marked or keep.byUse or
        keep.camp or keep.toy or keep.legendary or keep.valuable or not uses or uses.current~=0 or
        not finished or type(finished.complete)~="table" or #finished.complete==0 or
        #(finished.abandoned or {})>0 or #(finished.below or {})>0 then return end
    if (keep.action and keep.action.now) or (keep.gear and keep.gear.upgrade) or
        (keep.bag and keep.bag.keep) or (keep.stock and keep.stock.every) then return end
    for _,entry in ipairs(clutter.quests) do
        if entry.kind~="complete" or entry.active or not Done(entry.id) then return end
    end
    for _,id in ipairs(finished.complete) do if not Done(id) then return end end
    if type(item.vendor)~="number" or item.vendor<0 or (item.noValue and item.vendor>0) then return end
    local value=item.vendor*(item.count or 1)
    return {kind="obsolete",route=value>0 and "Vendor" or "Discard",
        reason="Obsolete quest item: "..clutter.summary..". "..
            (value>0 and "Sell this stack to a vendor." or "No vendor value; this stack can make room."),
        fields={obsoleteQuest=true,letter="X",vendor=value,loss=value,unknown=false,priceSource="Vendor"}}
end

function BS.WatchQuestGuide()
    if not BS.questCallbacks and Questie and Questie.API then
        Safe(Questie.API.RegisterOnReady,function() BS.QueueScan() end)
        Safe(Questie.API.RegisterForQuestUpdates,function() BS.QueueScan() end)
        BS.questCallbacks=true
    end
    if BS.questTicker or not C_Timer.NewTicker then return end
    local previousGuide,previousStep,previousZygor,previousZygorStep
    BS.questTicker=C_Timer.NewTicker(2,function()
        local rxp=BS.GetRXP()
        local guide=type(rxp)=="table" and rxp.currentGuide
        local step=guide and Safe(rxp.GetGuideProgress,guide)
        local zygor,zygorStep=ZygorProgress()
        if guide~=previousGuide or step~=previousStep or zygor~=previousZygor or zygorStep~=previousZygorStep then
            previousGuide,previousStep=guide,step
            previousZygor,previousZygorStep=zygor,zygorStep
            BS.QueueScan()
        end
    end)
end
