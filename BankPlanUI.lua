local _,BS=...
local P=BS.BankPlanner
local frame,launcher
local page,slotView,selected=1,false,nil
local pageSize=7

local function numberBox(parent,x,y)
    local e=CreateFrame("EditBox",nil,parent,"InputBoxTemplate")
    e:SetAutoFocus(false); e:SetNumeric(true); e:SetMaxLetters(6); e:SetSize(52,24)
    e:SetPoint("TOPLEFT",x,y)
    e:SetScript("OnEscapePressed",function(self) self:ClearFocus() end)
    return e
end

local physicalView
local function familyDetail(family,active)
    local lines={}
    if active then
        lines[1]=active.name.."  •  Target "..active.need
        local who={}
        for _,r in pairs(active.requests or {}) do
            who[#who+1]=("%s  •  %s  •  %d needed, %d covered, %d left"):format(
                r.name,r.source,r.need,r.have,r.shortfall)
        end
        table.sort(who)
        for _,line in ipairs(who) do lines[#lines+1]=line end
        if active.floor>0 then lines[#lines+1]="Bank minimum  •  "..active.floor end
        if active.orders>0 then lines[#lines+1]="Open orders  •  "..active.orders end
        if active.carried>0 and not P.plan then lines[#lines+1]="In your bags  •  "..active.carried end
        if active.need==0 then lines[#lines+1]="No recorded demand for this item." end
        for _,line in ipairs(active.notes or {}) do lines[#lines+1]=line end
    else
        lines[1]=#family.rows==0 and "No recorded needs or shared stock yet." or
            "Select an item to see who needs it and why."
        lines[2]="Targets include outstanding needs, orders and bank minimums."
        lines[3]="Family  •  "..table.concat(family.members,", ")
        if #family.gaps>0 then lines[#lines+1]="Missing or older than seven days  •  "..table.concat(family.gaps,", ") end
        if #family.steps>0 then lines[#lines+1]="\nTraining plans\n"..table.concat(family.steps,"\n") end
    end
    return table.concat(lines,"\n")
end

local function refresh()
    if not frame or not frame:IsShown() then return end
    local cfg,plan=P.Settings(),P.personal or P.plan
    local report=P.FamilyPlan()
    -- Start on the banker's stacks at home and the family overview on alts.
    local showStacks=plan and (physicalView==true or (physicalView==nil and P.plan))
    local family=not showStacks and report
    if frame.inFamily~=(family and true or false) then
        frame.inFamily=family and true or false
        page,slotView,selected=1,false,nil
        frame.floor:ClearFocus(); frame.goal:ClearFocus()
        frame.scroll:SetVerticalScroll(0)
    end
    frame.title:SetText(family and "Family bank plan" or "Bank Plan")
    frame.scope:SetShown(report and plan and true or false)
    frame.scope:SetText(family and (P.plan and "Bank stacks" or "Personal bank") or "Family plan")
    for _,widget in ipairs(frame.physicalControls) do widget:SetShown(not family) end
    for _,widget in ipairs(frame.familyControls) do widget:SetShown(frame.inFamily) end
    local hasSlots=not family and plan and plan.freeNow~=nil or false
    frame.switch:SetEnabled(hasSlots)
    frame.find:SetEnabled(hasSlots)
    frame.goal:SetEnabled(hasSlots)
    if not hasSlots then slotView=false end
    frame.mode:SetText("Banker: "..cfg.mode)
    frame.gaps:SetShown(not family and P.atBank and plan and #plan.gaps>0 or false)
    frame.gaps:SetText(P.acceptGaps and "Restore cautious advice" or "Use incomplete records")
    frame.switch:SetText(slotView and "Show all stacks" or "Free bank slots")
    local rows=family and family.rows or plan and (slotView and plan.freeable or plan.rows) or {}
    local count=#rows
    page=math.max(1,math.min(page,math.ceil(count/pageSize)))
    frame.pages:SetText(page.." / "..math.max(1,math.ceil(count/pageSize)))
    frame.prev:SetEnabled(page>1); frame.next:SetEnabled(page*pageSize<count)
    if family then
        local hours=math.max(0,math.floor((time()-family.at)/3600))
        local when=family.live and "Bank open" or family.at<=0 and "No bank visit recorded" or
            hours<1 and "Seen this hour" or hours<24 and ("Seen "..hours.."h ago") or
            (hours<48 and "Seen yesterday" or "Seen "..math.floor(hours/24).." days ago")
        frame.familyStatus:SetText(family.banker.."  •  "..#family.members.." characters  •  "..when)
        frame.stockLabel:SetText(family.fresh and "Stock" or "Last seen")
        local scope=family.bagsIncluded and "Stock includes the bank alt’s recorded bags and bank." or
            "Stock includes the recorded bank only."
        frame.hint:SetText(family.fresh and scope or
            ("Open the bank on "..family.banker.." to refresh stock and shortages."))
    elseif not plan then
        frame.status:SetText(P.StatusText())
    elseif plan.freeNow then
        frame.status:SetText(("%s%d free now  •  %d after plan  •  goal %d"):format(
            P.personal and "Personal bank  •  " or plan.cached and "Last bank visit: " or "",plan.freeNow,math.max(0,plan.freeAfter),cfg.slots))
    else
        frame.status:SetText(("%d faction characters  •  %s  •  %d records to check"):format(
            plan.alts,plan.hasBank and "Bags and personal bank" or "Bags only — visit your bank",#plan.gaps))
    end
    local active
    for n,b in ipairs(frame.list) do
        local index=(page-1)*pageSize+n
        local r=index<=count and rows[index]
        b.row=r
        b.action:SetShown(not family)
        for _,column in ipairs(b.numbers) do column:SetShown(frame.inFamily) end
        if family and r then
            b.label:SetText(r.name)
            b.numbers[1]:SetText(r.need)
            b.numbers[2]:SetText(r.stock or "—")
            b.numbers[3]:SetText(r.short and r.short>0 and ("|cffffb347"..r.short.."|r") or r.short or "—")
            if selected==r.id then active=r end
            b:Show()
        elseif r then
            local action=r.split and P.AllocationText(r) or r.verdict
            b.label:SetText((r.bank and "Bank" or "Bags").."   "..r.item.name.." ×"..r.item.count)
            b.action:SetText(action)
            b:Show()
            if selected==r.item.bag..":"..r.item.slot then active=r end
        else b:Hide() end
    end
    if family then
        frame.selected,frame.editID=nil,nil
        frame.detail:SetText(familyDetail(family,active))
        frame.content:SetHeight(math.max(132,frame.detail:GetStringHeight()+8))
        return
    end
    frame.selected=active
    local id=active and active.item.id
    if frame.editID~=id then
        frame.editID=id; frame.floor:ClearFocus()
        frame.floor:SetText(id and tostring(cfg.floors[id] or 0) or "")
    end
    frame.save:SetEnabled(id~=nil)
    local detail = active and (active.item.name.."  •  "..(active.bank and "Bank" or "Bag").." "..
        active.item.bag..", slot "..active.item.slot.."\n"..P.DecisionText(active,true).."\n"..P.Explain(active)) or
        (count>0 and "Select a stack for quantities, prices and reserve details." or "")
    if not active and not P.plan then
        if P.personal and count==0 then
            detail=slotView and "No whole stacks to free." or "Your personal bank is empty."
        elseif not plan and cfg.mode~="Off" then
            detail=P.atBank and "Waiting for your personal bank slots." or "Open your personal bank to plan its slots."
        end
        local trace=P.provenance
        if trace and trace.needsBankVisit then
            detail=detail.."\n\n"..trace.reason.." Open the bank on "..trace.banker.." to refresh shared stock."
        elseif trace and trace.banker then
            detail=detail.."\n\nBank alt  •  "..trace.banker
        end
        if P.personal and #plan.steps>0 then detail=detail.."\n\nProfession training plans\n"..table.concat(plan.steps,"\n") end
    end
    if plan and not active and #plan.gaps>0 then detail=detail.."\n\nMissing or older than seven days\n"..table.concat(plan.gaps,"\n") end
    if P.plan then detail=detail.."\n\nFaction roster\n"..table.concat(plan.names,", ") end
    if P.plan and not active and plan.steps then
        detail="Bank targets\n"..table.concat(plan.targets or {},"\n")..
            "\n\nProfession training plans\n"..table.concat(plan.steps,"\n").."\n\n"..detail
    end
    frame.detail:SetText(detail)
    frame.content:SetHeight(math.max(132,frame.detail:GetStringHeight()+8))
end
P.UpdateWindow=refresh

function BS.OpenBankPlan()
    if not BS.initialized then return end
    if not frame then
        local ui=BS.BankWidgets
        frame=ui.Window("BagStewardBankPlan","Bank Plan",620,570)
        frame:SetPoint("CENTER")
        frame.scope=ui.Button(frame,"Family plan",150,414,-10,function()
            physicalView=frame.inFamily
            refresh()
        end)
        frame.mode=ui.Button(frame,"",130,18,-46,function()
            local cfg=P.Settings()
            P.SetMode(({Auto="On",On="Off",Off="Auto"})[cfg.mode] or "Auto")
            selected,physicalView=nil,nil; BS.Scan(); refresh()
        end)
        frame.switch=ui.Button(frame,"Free bank slots",146,160,-46,function()
            slotView=not slotView; selected=nil; page=1; refresh()
        end)
        frame.slotsLabel=ui.Text(frame,"GameFontHighlight",322,-51,70,"Free slots")
        frame.goal=numberBox(frame,389,-46)
        local function saveGoal()
            local cfg=P.Settings()
            cfg.slots=math.max(0,math.min(100,math.floor(tonumber(frame.goal:GetText()) or 5)))
            frame.goal:SetText(tostring(cfg.slots)); frame.goal:ClearFocus()
            slotView=true; page=1; BS.Scan(); refresh()
        end
        frame.goal:SetScript("OnEnterPressed",saveGoal)
        frame.find=ui.Button(frame,"Find slots",118,460,-46,saveGoal)
        frame.status=ui.Text(frame,"GameFontHighlight",18,-86,585,"")
        frame.familyStatus=ui.Text(frame,"GameFontHighlight",160,-51,442,"")
        frame.stockLabel=ui.Text(frame,"GameFontNormal",417,-86,94,"Stock")
        frame.hint=ui.Text(frame,"GameFontHighlight",20,-529,580,"")
        frame.familyControls={frame.familyStatus,frame.stockLabel,frame.hint,
            ui.Text(frame,"GameFontNormal",21,-86,292,"Item"),
            ui.Text(frame,"GameFontNormal",320,-86,90,"Target"),
            ui.Text(frame,"GameFontNormal",514,-86,86,"Short")}
        frame.list={}
        for n=1,pageSize do
            local b=CreateFrame("Button",nil,frame)
            b:SetPoint("TOPLEFT",18,-112-(n-1)*28); b:SetSize(580,27)
            b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
            b.label=ui.Text(b,"GameFontHighlight",3,-5,305,"")
            b.action=ui.Text(b,"GameFontNormal",316,-5,260,"")
            b.label:SetWordWrap(false)
            b.numbers={}
            for i=1,3 do b.numbers[i]=ui.Text(b,"GameFontHighlight",302+(i-1)*97,-5,86,"") end
            b:SetScript("OnClick",function(self)
                selected=frame.inFamily and self.row.id or self.row.item.bag..":"..self.row.item.slot
                frame.scroll:SetVerticalScroll(0); refresh()
            end)
            frame.list[n]=b
        end
        frame.prev=ui.Button(frame,"Previous",90,18,-312,function() page=page-1; selected=nil; refresh() end)
        frame.pages=ui.Text(frame,"GameFontNormal",122,-317,74,"")
        frame.next=ui.Button(frame,"Next",90,190,-312,function() page=page+1; selected=nil; refresh() end)
        frame.audit=ui.Button(frame,"Audit",65,284,-312,function() BS.ShowPlanReport() end)
        frame.gaps=ui.Button(frame,"Use incomplete records",220,357,-312,function()
            P.acceptGaps=not P.acceptGaps; BS.Scan()
        end)
        local scroll=CreateFrame("ScrollFrame",nil,frame,"UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT",20,-354); scroll:SetSize(554,149)
        frame.content=CreateFrame("Frame",nil,scroll); frame.content:SetSize(548,149)
        scroll:SetScrollChild(frame.content); frame.scroll=scroll
        frame.detail=ui.Text(frame.content,"GameFontHighlight",0,0,540,"")
        frame.detail:SetJustifyV("TOP")
        frame.minimum=ui.Text(frame,"GameFontHighlight",20,-531,230,"Minimum to bank for this item")
        frame.floor=numberBox(frame,257,-524)
        local function saveFloor()
            if not frame.selected then return end
            local n=tonumber(frame.floor:GetText())
            if not n then return end
            P.Settings().floors[frame.selected.item.id]=n>0 and n or nil
            frame.editID=nil; BS.Scan(); refresh()
        end
        frame.floor:SetScript("OnEnterPressed",saveFloor)
        frame.save=ui.Button(frame,"Set minimum",134,330,-524,saveFloor)
        frame.reset=ui.Button(frame,"Reset",100,478,-524,function()
            if frame.selected then frame.floor:SetText("0");saveFloor() end
        end)
        frame.physicalControls={frame.switch,frame.slotsLabel,frame.goal,frame.find,frame.status,
            frame.audit,frame.minimum,frame.floor,frame.save,frame.reset}
    end
    physicalView=nil
    frame.goal:SetText(tostring(P.Settings().slots))
    frame:Show(); BS.Scan(); refresh()
end

local bankViews={}
local watchedSkins

local function attachToBankView(view)
    launcher:SetParent(view)
    launcher:ClearAllPoints()
    launcher:SetPoint("BOTTOMRIGHT",view,"TOPRIGHT",-4,2)
    launcher:Show()
end

local function watchBank(view)
    if not view or bankViews[view] then return end
    bankViews[view]=true
    view:HookScript("OnShow",function(self)
        if P.atBank and launcher then attachToBankView(self) end
    end)
    if P.atBank and launcher and view:IsVisible() then attachToBankView(view) end
end

local function registerBankView(entry)
    if entry.regionType~="ButtonFrame" then return end
    for _,tag in ipairs(entry.tags or {}) do
        if tag=="bank" then watchBank(entry.region); return end
    end
end

function P.BankButton(open)
    if not open then if launcher then launcher:Hide() end; return end
    if not launcher then
        launcher=BS.BankWidgets.Button(UIParent,"Bank Plan",118,0,0,BS.OpenBankPlan)
        launcher:SetFrameStrata("DIALOG"); launcher:SetClampedToScreen(true)
    end
    local skins=Baganator and Baganator.API and Baganator.API.Skins
    watchBank(DaylightUIBank)
    watchBank(EUI_BankFrame)
    if skins and skins~=watchedSkins and skins.GetAllFrames and skins.RegisterListener then
        watchedSkins=skins
        skins.RegisterListener(registerBankView)
        for _,entry in ipairs(skins.GetAllFrames()) do registerBankView(entry) end
    end
    for view in pairs(bankViews) do
        if view:IsVisible() then attachToBankView(view); return end
    end
    launcher:SetParent(UIParent)
    launcher:ClearAllPoints()
    if BankFrame and BankFrame:IsVisible() then launcher:SetPoint("TOPLEFT",BankFrame,"TOPRIGHT",4,-24)
    else launcher:SetPoint("TOP",UIParent,"TOP",0,-60) end
    launcher:Show()
end
