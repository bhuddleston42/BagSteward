local _, BS = ...
local defaults = {expanded=false, sort="auto", descending=false, point="RIGHT", relative="RIGHT",
    x=-25, y=20, moved=false, lootX=.5, lootY=.5, angle=225}
local account={}
for k,v in pairs(BS.defaults) do defaults[k]=v; account[k]=true end
local points={"CENTER","TOP","TOPLEFT","TOPRIGHT","LEFT","RIGHT","BOTTOM","BOTTOMLEFT","BOTTOMRIGHT"}
BS.RegisterProfiles({
    title="Bag Steward", note="Review layout, advice, confirmations and controls transfer. Keeps, bank assignments and history stay here.",
    defaults=defaults, account=account,
    rules={
        evaluator={"practical","itemtree","legacy"}, duration={1,3,true}, attempts={1,5,true},
        ahCut={0,.30}, defaultSaleRate={.01,1}, minGain={0,1000000}, relativeGain={0,10},
        copperPerHour={0,100000000}, secondsPerListing={0,600}, deSeconds={0,60},
        deRealization={0,1}, depositFloor={0,100000}, maxAge={0,21},
        sort={"auto","name","count","route","vendor","ah","de","reason"}, point=points, relative=points,
        x={-20000,20000}, y={-20000,20000}, lootX={0,1}, lootY={0,1}, angle={-360,360},
    },
    ready=function() return BS.initialized end,
    read=function()
        local c=BS.char
        local p, loot, sort=c.position or {}, c.lootPosition or {}, c.reviewSort or {}
        local v={expanded=c.expandedReview,sort=sort.key,descending=sort.descending,angle=c.minimap.minimapPos,
            point=p[1],relative=p[2],x=p[3],y=p[4],moved=loot.x~=nil,lootX=loot.x,lootY=loot.y}
        for key in pairs(BS.defaults) do v[key]=BS.db[key] end
        return v
    end,
    write=function(v, old)
        for key in pairs(BS.defaults) do BS.db[key]=v[key] end
        local c=BS.char
        c.expandedReview=v.expanded
        c.reviewSort=v.sort~="auto" and {key=v.sort,descending=v.descending} or nil
        c.position={v.point,v.relative,v.x,v.y}
        c.lootPosition=v.moved and {x=v.lootX,y=v.lootY} or nil
        c.minimap.minimapPos=v.angle
        if BS.options and BS.options:IsShown() then
            for _,field in pairs(BS.options.edits) do field.edit.dirty=false end
            BS.options:Hide()
            BS.options:Show()
        end
        if BS.review then BS.ApplyReviewLayout(); BS.ResetPosition() end
        if v.makeRoomHotkey~=old.makeRoomHotkey or v.pauseRXPDiscard~=old.pauseRXPDiscard then BS.TakeReviewBinding() end
        BS.UpdateMinimap()
        BS.ClearPrices()
        BS.Scan()
    end,
})
