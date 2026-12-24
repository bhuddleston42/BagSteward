local _,BS=...
local P=BS.BankPlanner

function P.StatusText()
    local p=P.provenance
    if not p then return "Bank Plan has not run this session." end
    if p.path=="none" then return "Local appraisal. "..(p.reason or "Bank Plan is unavailable.") end
    local label=p.path=="sender" and "Sender plan" or "Banker plan"
    local parts={label}
    if p.banker then parts[#parts+1]=p.banker end
    if p.rosterSize then parts[#parts+1]=p.rosterSize.." characters" end
    if p.bankAt and p.bankAt>0 then
        local hours=math.floor(math.max(0,(p.computedAt or time())-p.bankAt)/3600)
        parts[#parts+1]=hours==0 and "bank seen this hour" or "bank seen "..hours.."h ago"
    end
    if p.reason and p.reason~="" then parts[#parts+1]=p.reason end
    return table.concat(parts," · ")
end

local function coverage(row)
    local source=row.bank and P.personal or P.plan or P.sender
    local item=row.item
    local pick=P.Lookup(item.bag,item.slot,item.id,item.link,item.count)
    local requests=source and source.requests and source.requests[item.id]
    -- A locally reserved stack can be ineligible for transfer. Its project's
    -- input amounts are still available even when no sender plan was needed.
    if row.professionReserve then
        local guid=UnitGUID and UnitGUID("player")
        local record=guid and P.ProjectDemandFor(guid)
        if record and not (requests and requests[guid]) then
            local personal={}
            for key,project in pairs(record.projects) do
                local step=project.stages[1]
                local m=step and step.materials[item.id]
                if m and not project.unavailable then
                    personal[key]={name=UnitName("player"),source=step.recipe or project.name,
                        need=m.need,have=m.have,shortfall=m.shortfall}
                end
            end
            if next(personal) then
                for owner,r in pairs(requests or {}) do personal[owner]=r end
                requests=personal
            end
        end
    end
    return pick,requests
end

function P.StackStatus(row)
    if row.bank and P.personal then return "Personal bank · Open bank slots and this character's needs." end
    local pick=coverage(row)
    local status=P.StatusText()
    if not pick and (P.plan or P.sender) then return "Local appraisal for this stack. "..status end
    return status
end

local function demandLines(requests,brief)
    local lines={}
    for _,r in pairs(requests or {}) do
        local name,source=r.name or "Character",r.source or "Recorded demand"
        if brief then
            local amount=r.shortfall>0 and ("short "..r.shortfall) or "covered"
            lines[#lines+1]=name.." · "..amount.." · "..source
        else
            lines[#lines+1]=("%s · %s · needs %d, has %d, short %d"):format(
                name,source,r.need,r.have,r.shortfall)
        end
    end
    table.sort(lines)
    return lines
end

-- The renderer uses the same unit allocations that protect the physical stack.
function P.AllocationText(row)
    local order,totals={},{}
    for _,portion in ipairs(row.allocations or {}) do
        local route=portion.route
        local destination=route=="AH" and "Auction" or route
        if route=="Send to alt" then
            local claim=portion.claim
            local recipient=claim and claim.recipient
            local name=type(recipient)=="table" and recipient.name or recipient
            destination=name and ("Mail to "..name) or "Mail"
        end
        if not totals[destination] then order[#order+1]=destination; totals[destination]=0 end
        totals[destination]=totals[destination]+portion.units
    end
    local parts={}
    for _,destination in ipairs(order) do
        parts[#parts+1]=destination.." "..totals[destination]..(destination=="Keep" and " here" or "")
    end
    return table.concat(parts," · ")
end

-- Read the last scan only. Never appraise items or invoke actions on hover.
local function stackTooltip(tip,bag,slot)
    if BS.db and BS.db.showBagAdvice==false then return end
    if not BS.initialized or not BS.bySlot or type(bag)~="number" or type(slot)~="number"
        or not C_Container or not C_Container.GetContainerItemInfo then return end
    local cached=BS.bySlot[bag..":"..slot]
    if not cached then return end
    local info=C_Container.GetContainerItemInfo(bag,slot)
    if not info or not info.itemID then return end
    local guid=info.itemGUID
    if not guid and cached.item.guid and C_Item and C_Item.GetItemGUID and ItemLocation and ItemLocation.CreateFromBagAndSlot then
        guid=C_Item.GetItemGUID(ItemLocation:CreateFromBagAndSlot(bag,slot))
    end
    local row=BS.Decision(bag,slot,info.itemID,info.hyperlink,info.stackCount or 1,guid)
    if not row then return end
    if not row.split then
        BS.AddStackAdvice(tip,row)
        tip:Show()
        return
    end
    tip:AddLine("Bag Steward  "..BS.BadgeText(row).."  "..P.AllocationText(row),1,.82,0,true)
    local _,requests=coverage(row)
    local needs={}
    for _,request in pairs(requests or {}) do
        if (request.shortfall or 0)>0 then
            needs[#needs+1]=("%s needs %d for %s"):format(request.name or "Alt",request.shortfall,
                request.source or "recorded demand")
        end
    end
    table.sort(needs)
    for i=1,math.min(2,#needs) do tip:AddLine(needs[i],.9,.9,.9,true) end
    if #needs>2 then tip:AddLine(("and %d more in Bank Plan"):format(#needs-2),.8,.8,.8) end
    tip:Show()
end
if GameTooltip and GameTooltip.SetBagItem and hooksecurefunc then
    hooksecurefunc(GameTooltip,"SetBagItem",stackTooltip)
    BS.bagTooltipHooked=true
end

local function competingUses(row)
    local lines,seen={},{}
    for _,entry in ipairs(row.trace or {}) do
        local claim=entry.claim
        if claim and claim.reason and entry.units==0 and not seen[claim.reason] then
            seen[claim.reason]=true
            if entry.storagePlanned then
                lines[#lines+1]="Considered for bank space: "..claim.reason
            elseif (claim.units or row.item.count)>0 and claim.route~=row.verdict then
                lines[#lines+1]="Higher-priority use took the available units: "..claim.reason
            end
        end
    end
    return lines
end

function P.DecisionText(row,showCompetition,brief)
    local pick,requests=coverage(row)
    local lines={}
    if not brief then lines[1]=P.StackStatus(row) end
    local allocation=row.split and row or pick
    if allocation and allocation.split then lines[#lines+1]=P.AllocationText(allocation) end
    for _,line in ipairs(demandLines(requests,brief)) do lines[#lines+1]=line end
    if showCompetition then
        for _,line in ipairs(competingUses(row)) do lines[#lines+1]=line end
    end
    if pick and pick.spaceLimited then
        lines[#lines+1]="Additional free bank slots could cover more of this forecast."
    elseif row.professionReserve then
        lines[#lines+1]="Finishing or changing the project recalculates its reserve."
    elseif not brief and pick and (pick.keep or 0)>0 and not pick.protected then
        lines[#lines+1]="The reserve is recalculated when demand, stock or your bank minimum changes."
    end
    local p=row.bank and P.personal or P.provenance
    if brief and p and p.needsBankVisit then lines[#lines+1]=p.reason end
    if not brief and p and p.gaps and #p.gaps>0 then lines[#lines+1]="Incomplete records: "..table.concat(p.gaps,", ") end
    if brief and #lines==0 then return end
    return table.concat(lines,"\n")
end

-- Enumerate each visible physical stack once. The planner also holds bank
-- slots that are absent from the ordinary bag scan, including its cached bank.
local function stacks()
    local result,seen={},{}
    local function append(row)
        local i=row.item
        local key=i.bag..":"..i.slot
        if seen[key] then return end
        seen[key]=true
        local resolved,pick=BS.Decision(i.bag,i.slot,i.id,i.link,i.count,i.guid)
        if resolved then result[#result+1]={row=resolved,pick=pick} end
    end
    for _,r in ipairs(BS.rows or {}) do append(r) end
    local plan=P.personal or P.plan
    for _,r in ipairs(plan and plan.rows or {}) do append(r) end
    table.sort(result,function(a,b)
        local i,j=a.row.item,b.row.item
        if i.name~=j.name then return (i.name or "")<(j.name or "") end
        if i.bag~=j.bag then return i.bag<j.bag end
        return i.slot<j.slot
    end)
    return result
end

local function location(item)
    return ("%s ×%d  [%d:%d]"):format(item.name or tostring(item.id),item.count,item.bag,item.slot)
end

function P.Audit()
    local entries=stacks()
    local issues,groups={},{}
    for _,entry in ipairs(entries) do
        local row,pick=entry.row,entry.pick
        local item=row.item
        local saleUnits=0
        if row.allocations then
            local total,held=0,0
            for _,allocation in ipairs(row.allocations) do
                local units,route=allocation.units,allocation.route
                if type(units)~="number" or units<=0 or units~=math.floor(units) or not BS.marks[route] then
                    issues[#issues+1]=location(item).." · invalid allocation"
                else
                    total=total+units
                    if route=="Keep" or route=="Bank" or route=="Send to alt" then held=held+units end
                    if route=="AH" or route=="Vendor" or route=="DE" then saleUnits=saleUnits+units end
                end
            end
            if total~=item.count or held~=row.keep or total-held~=row.extra then
                issues[#issues+1]=location(item).." · allocated quantities do not match stack size"
            end
        elseif row.letter=="V" or row.letter=="A" or row.letter=="D" then
            saleUnits=item.count
        end
        if pick then
            if pick.keep+pick.extra~=item.count or pick.keep<0 or pick.extra<0 then
                issues[#issues+1]=location(item).." · allocated quantities do not match stack size"
            end
            if row.letter and pick.letter and row.letter~=pick.letter then
                issues[#issues+1]=location(item).." · bag and plan badges disagree"
            end
            local g=groups[item.id] or {reserved=0,sale=0,name=item.name}
            groups[item.id]=g
            g.reserved=g.reserved+pick.keep
            if not row.userReleased then g.sale=g.sale+saleUnits end
        end
        if row.professionReserve and row.professionReserve>0 and (row.letter=="A" or row.letter=="V" or row.letter=="D") then
            issues[#issues+1]=location(item).." · active project reserve marked for sale"
        end
    end
    local plan=P.personal or P.plan
    -- A later forecast can legitimately lose its slot. Check only commitments,
    -- and only with complete bank supply. Excess in another stack is fine.
    if plan and (plan.hasBank or plan.cached) then
        for id,g in pairs(groups) do
            local hard=math.max((plan.firm or {})[id] or 0,(plan.floors or {})[id] or 0)
            if hard>g.reserved and g.sale>0 then
                issues[#issues+1]=("%s · %d committed, %d reserved, %d marked for sale"):format(g.name or id,hard,g.reserved,g.sale)
            end
        end
    end
    table.sort(issues)
    return entries,issues
end

local auditWindow
local function showText(title,body)
    if not auditWindow then
        local w=BS.BankWidgets
        auditWindow=w.Window("BagStewardPlanReport","Plan audit",610,500)
        auditWindow:SetPoint("CENTER")
        local scroll=CreateFrame("ScrollFrame",nil,auditWindow,"UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT",18,-48)
        scroll:SetPoint("BOTTOMRIGHT",-34,20)
        local content=CreateFrame("Frame",nil,scroll)
        content:SetSize(550,1)
        scroll:SetScrollChild(content)
        local text=w.Text(content,"GameFontHighlight",0,0,548,"")
        text:SetJustifyV("TOP");text:SetSpacing(3)
        auditWindow.scroll,auditWindow.content,auditWindow.body=scroll,content,text
    end
    auditWindow.title:SetText(title)
    auditWindow:Show()
    auditWindow.body:SetText(body)
    auditWindow.content:SetHeight(math.max(1,auditWindow.body:GetStringHeight()+12))
    auditWindow.scroll:SetVerticalScroll(0)
end

function BS.BankOverrideReport()
    local log=BS.char.bankOverrides or {}
    local lines={"Confirmed sends to your bank alt on this character.",
        "Last 300 stacks with a non-bank badge. Your recommendations stay unchanged.",""}
    if #log==0 then return table.concat(lines,"\n").."No confirmed overrides recorded yet." end
    local groups,ordered={},{}
    for _,entry in ipairs(log) do
        local badge=BS.BadgeSymbol(entry.badge,entry.manual)..(entry.split and "+" or "")
        local key=badge.." "..entry.id
        if not groups[key] then
            groups[key]={item=entry.name,badge=badge,stacks=0,total=0}
            ordered[#ordered+1]=groups[key]
        end
        local g=groups[key]
        g.total,g.stacks=g.total+entry.count,g.stacks+1
    end
    table.sort(ordered,function(a,b)
        if a.stacks~=b.stacks then return a.stacks>b.stacks end
        return a.item<b.item
    end)
    lines[#lines+1]="|cffffd100Most frequent overrides|r"
    for i=1,math.min(10,#ordered) do
        local g=ordered[i]
        lines[#lines+1]=("%s  %s   ·   %d stacks   ·   %d items"):format(g.badge,g.item,g.stacks,g.total)
    end
    lines[#lines+1]="\n|cffffd100Recent sends and original advice|r"
    for _,e in ipairs(log) do
        local mark=BS.BadgeSymbol(e.badge,e.manual)..(e.split and "+" or "")
        lines[#lines+1]=("%s   %s   %s x%d   ·   Level %d"):format(date("%b %d %H:%M",e.at),mark,e.name,e.count,e.level)
        lines[#lines+1]=(e.reason or e.verdict).."\n"
    end
    return table.concat(lines,"\n")
end

function BS.ShowBankOverrides()
    showText("Bank mail overrides",BS.BankOverrideReport())
end

function BS.ShowPlanReport(query)
    if not BS.initialized then return end
    BS.Scan()
    local entries,issues=P.Audit()
    local lines={}
    if query then
        if query:match("^%s*$") then
            local first=BS.DropContext()
            if not first then
                showText("Why this badge?", "No drop candidate. Try an exact name, item link, item ID or bag and slot.")
                return
            end
            query=first.item.bag..":"..first.item.slot
        end
        local bag,slot=query:match("^%s*(-?%d+)[%s:]+(%d+)%s*$")
        local id=tonumber(query) or tonumber(query:match("item:(%d+)"))
        local matches=0
        for _,entry in ipairs(entries) do
            local row=entry.row
            local i=row.item
            if (bag and tonumber(bag)==i.bag and tonumber(slot)==i.slot) or (id and id==i.id)
                or (i.name and query:lower()==i.name:lower()) then
                matches=matches+1
                lines[#lines+1]="|cffffd100"..location(i).." · "..row.verdict.."|r"
                lines[#lines+1]=BS.DetailText and BS.DetailText(row) or
                    (P.DecisionText(row,true).."\n"..(row.reason or (entry.pick and P.Explain(entry.pick)) or ""))
                lines[#lines+1]=""
            end
        end
        if matches==0 then lines[#lines+1]=P.StatusText(); lines[#lines+1]="No matching stack. Use an item link, exact name, item ID or bag and slot." end
        showText("Why this badge?",table.concat(lines,"\n"))
        return
    end
    if P.personal then lines[#lines+1]="Personal bank and carried stacks" end
    lines[#lines+1]=P.StatusText()
    lines[#lines+1]=("%d stacks checked · %d allocation conflicts"):format(#entries,#issues)
    for _,problem in ipairs(issues) do lines[#lines+1]=problem end
    local p=P.provenance
    if p and p.gaps and #p.gaps>0 then lines[#lines+1]="Incomplete records: "..table.concat(p.gaps,", ") end
    for _,entry in ipairs(entries) do
        local row,pick=entry.row,entry.pick
        local allocation=row.split and row or pick
        local result=allocation and allocation.split and P.AllocationText(allocation) or row.verdict
        lines[#lines+1]="\n"..location(row.item).." · "..result
        local _,requests=coverage(row)
        for _,line in ipairs(demandLines(requests)) do lines[#lines+1]=line end
        if not pick then lines[#lines+1]=row.reason or "Local appraisal" end
    end
    showText("Plan audit",table.concat(lines,"\n"))
end
