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

local function refresh()
    if not frame or not frame:IsShown() then return end
    local cfg,plan=P.Settings(),P.plan
    frame.mode:SetText("Banker: "..cfg.mode)
    frame.gaps:SetShown(P.atBank and plan and #plan.gaps>0 or false)
    frame.gaps:SetText(P.acceptGaps and "Restore cautious advice" or "Use incomplete records")
    frame.switch:SetText(slotView and "Show all stacks" or "Free bank slots")
    local rows=plan and (slotView and plan.freeable or plan.rows) or {}
    local count=#rows
    page=math.max(1,math.min(page,math.ceil(count/pageSize)))
    frame.pages:SetText(page.." / "..math.max(1,math.ceil(count/pageSize)))
    frame.prev:SetEnabled(page>1); frame.next:SetEnabled(page*pageSize<count)
    if not plan then
        frame.status:SetText("Auto follows Mail Steward’s bank alt. Choose On to plan for this character.")
    elseif plan.freeNow then
        frame.status:SetText(("%s%d free now  •  %d after plan  •  goal %d"):format(
            plan.cached and "Last bank visit: " or "",plan.freeNow,math.max(0,plan.freeAfter),cfg.slots))
    else
        frame.status:SetText(("%d faction characters  •  %s  •  %d records to check"):format(
            plan.alts,plan.hasBank and "Bags and personal bank" or "Bags only — visit your bank",#plan.gaps))
    end
    local active
    for n,b in ipairs(frame.list) do
        local index=(page-1)*pageSize+n
        local r=index<=count and rows[index]
        b.row=r
        if r then
            local action=r.keep>0 and r.extra>0 and not r.protected and
                ("Reserve %d  /  %s %d"):format(r.keep,r.surplusAction,r.extra) or r.verdict
            b.label:SetText((r.bank and "Bank" or "Bags").."   "..r.item.name.." ×"..r.item.count)
            b.action:SetText(action)
            b:Show()
            if selected==r.item.bag..":"..r.item.slot then active=r end
        else b:Hide() end
    end
    frame.selected=active
    local id=active and active.item.id
    if frame.editID~=id then
        frame.editID=id; frame.floor:ClearFocus()
        frame.floor:SetText(id and tostring(cfg.floors[id] or 0) or "")
    end
    frame.save:SetEnabled(id~=nil)
    local detail = active and (active.item.name.."  •  "..(active.bank and "Bank" or "Bag").." "..
        active.item.bag..", slot "..active.item.slot.."\n"..P.Explain(active)) or
        (count>0 and "Select a stack for quantities, prices and reserve details." or "")
    if plan and #plan.gaps>0 then detail=detail.."\n\nMissing or older than seven days\n"..table.concat(plan.gaps,"\n") end
    if plan then detail=detail.."\n\nFaction roster\n"..table.concat(plan.names,", ") end
    if plan and not active and plan.steps then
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
        frame.mode=ui.Button(frame,"",130,18,-46,function()
            local cfg=P.Settings()
            P.SetMode(({Auto="On",On="Off",Off="Auto"})[cfg.mode] or "Auto")
            selected=nil; BS.Scan(); refresh()
        end)
        frame.switch=ui.Button(frame,"Free bank slots",146,160,-46,function()
            slotView=not slotView; selected=nil; page=1; refresh()
        end)
        ui.Text(frame,"GameFontHighlight",322,-51,70,"Free slots")
        frame.goal=numberBox(frame,389,-46)
        local function saveGoal()
            local cfg=P.Settings()
            cfg.slots=math.max(0,math.min(100,math.floor(tonumber(frame.goal:GetText()) or 5)))
            frame.goal:SetText(tostring(cfg.slots)); frame.goal:ClearFocus()
            slotView=true; page=1; BS.Scan(); refresh()
        end
        frame.goal:SetScript("OnEnterPressed",saveGoal)
        ui.Button(frame,"Find slots",118,460,-46,saveGoal)
        frame.status=ui.Text(frame,"GameFontHighlight",18,-86,585,"")
        frame.list={}
        for n=1,pageSize do
            local b=CreateFrame("Button",nil,frame)
            b:SetPoint("TOPLEFT",18,-112-(n-1)*28); b:SetSize(580,27)
            b:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight")
            b.label=ui.Text(b,"GameFontHighlight",3,-5,305,"")
            b.action=ui.Text(b,"GameFontNormal",316,-5,260,"")
            b:SetScript("OnClick",function(self)
                selected=self.row.item.bag..":"..self.row.item.slot
                frame.scroll:SetVerticalScroll(0); refresh()
            end)
            frame.list[n]=b
        end
        frame.prev=ui.Button(frame,"Previous",90,18,-312,function() page=page-1; selected=nil; refresh() end)
        frame.pages=ui.Text(frame,"GameFontNormal",122,-317,74,"")
        frame.next=ui.Button(frame,"Next",90,190,-312,function() page=page+1; selected=nil; refresh() end)
        frame.gaps=ui.Button(frame,"Use incomplete records",220,357,-312,function()
            P.acceptGaps=not P.acceptGaps; BS.Scan()
        end)
        local scroll=CreateFrame("ScrollFrame",nil,frame,"UIPanelScrollFrameTemplate")
        scroll:SetPoint("TOPLEFT",20,-354); scroll:SetSize(554,149)
        frame.content=CreateFrame("Frame",nil,scroll); frame.content:SetSize(548,149)
        scroll:SetScrollChild(frame.content); frame.scroll=scroll
        frame.detail=ui.Text(frame.content,"GameFontHighlight",0,0,540,"")
        frame.detail:SetJustifyV("TOP")
        ui.Text(frame,"GameFontHighlight",20,-531,230,"Minimum to bank for this item")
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
        ui.Button(frame,"Reset",100,478,-524,function()
            if frame.selected then frame.floor:SetText("0");saveFloor() end
        end)
    end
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
