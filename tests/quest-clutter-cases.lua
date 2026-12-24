return function(BS,check)
    local saved={log=C_QuestLog,lib=LibQuestieDB,map=BS.questNeeds,rxp=BS.GetRXP,rows=BS.rows,
        filter=BS.filter,page=BS.page,open=BS.OpenReview,db=BS.db,selected=BS.selected,notice=BS.notice}
    local done,level,questRows={},30,{}
    C_QuestLog={GetNumQuestLogEntries=function()return 0 end,IsQuestFlaggedCompleted=function(id)return done[id]==true end}
    questRows[59]={name="Cloth and Leather Armor",questLevel=10,requiredLevel=7,reputationReward={{72,25}}}
    questRows[38]={name="Old quest",questLevel=5,requiredLevel=1}
    questRows[39]={name="Another quest",questLevel=20,requiredLevel=1}
    LibQuestieDB={RequireContract=function()return true end,Quest={Get=function(id,key)return questRows[id] and questRows[id][key]end}}
    BS.GetRXP=function()return nil end
    BS.db=BS.Copy(BS.defaults)
    local function reset()
        done={};BS.questNeeds={logKnown=true,active={},byID={},byName={},future={byID={},byName={}}}
    end
    local function item(id)
        return {id=id or 800,name="Quest token",link="item:"..(id or 800),count=1,bag=0,slot=1,
            loaded=true,quest=true,bound=true,classID=12,vendor=0}
    end
    local function facts(kind,id)
        local f={known=true,keep={tags={"vendor"},finished={titles={[id or 38]="Old quest"}}},quests={needs={},starts={}}}
        f.keep.finished[kind]={id or 38};return f
    end
    local function ctx()return {level=level,ignored={},banked={},releasedKeeps={},releasedQuestKeeps={}}end
    reset()
    check(not BS.QuestClutter(item(),{known=true,quests={needs={38}}},ctx()),"not in log is not sufficient evidence of an obsolete item")
    check(not BS.QuestClutter(item(),nil,ctx()),"missing provider evidence does not invent abandoned quests")
    local f=facts("complete");done[38]=true
    local result=BS.QuestClutter(item(),f,ctx())
    check(result and result.quests[1].kind=="complete" and result.summary:find("Old quest",1,true),"completed quest evidence names the quest")
    check(f.keep.finished.complete[1]==38 and #f.quests.needs==0,"annotation does not rewrite provider facts")
    reset();result=BS.QuestClutter(item(),facts("abandoned"),ctx())
    check(result and result.quests[1].kind=="abandoned","provider-confirmed abandoned quest is reviewable")
    check(result.text:find("may still be worth",1,true),"abandoned is explained as review rather than proven worthless")
    result=BS.QuestClutter(item(),facts("below"),ctx())
    check(result and result.quests[1].kind=="below","provider outlevelled use is reviewable without inventing its level")
    BS.questNeeds.active[38]=true
    check(not BS.QuestClutter(item(),facts("abandoned"),ctx()),"reaccepted quest suppresses old abandoned evidence")
    reset();local i=item();i.questUse={blocked=true,quests={{id=38}}}
    check(not BS.QuestClutter(i,facts("complete"),ctx()),"active or guide reservation suppresses generic leftovers")
    reset();BS.questNeeds.future.byID[800]={x={id=39,title="Future guide quest"}}
    check(not BS.QuestClutter(item(),facts("complete"),ctx()),"future guide reservation is respected")
    reset();f=facts("complete");f.quests.needs={39}
    check(not BS.QuestClutter(item(),f,ctx()),"an unfinished second quest suppresses the completed-use hint")
    reset();BS.questNeeds.logKnown=false
    check(not BS.QuestClutter(item(),facts("abandoned"),ctx()),"unknown native quest log cannot be treated as empty")
    reset();i=item();i.loaded=false
    check(not BS.QuestClutter(i,facts("below"),ctx()),"unloaded item data stays unclassified")
    reset();f=facts("abandoned");f.known=false
    check(not BS.QuestClutter(item(),f,ctx()),"provider unknown result cannot supply finished evidence")
    reset();i=item(748);f={known=true,keep={tags={"keep"}},quests={needs={59}}}
    result=BS.QuestClutter(i,f,ctx())
    check(result and result.quests[1].kind=="reward" and result.quests[1].id==59,"Stormwind Armor Marker is a separate old reward turn-in")
    check(result.summary:find("level 10",1,true) and result.text:find("level 30",1,true),"old marker explains quest level and player level")
    check(result.text:find("25 with Stormwind",1,true),"old marker retains the database reputation reward explanation")
    level=19;check(not BS.QuestClutter(i,f,ctx()),"marker is not outgrown before the ten-level gap");level=30
    BS.questNeeds.active[59]=true;i.questUse={blocked=true,quests={{id=59}}}
    result=BS.QuestClutter(i,f,ctx())
    check(result and result.text:find("Still in your quest log",1,true),"old active reward quest is shown with explicit protection explanation")
    i.questUse.quests[2]={id=39}
    check(not BS.QuestClutter(i,f,ctx()),"a second active reservation suppresses the voucher exception")
    i.questUse={blocked=true,quests={{id=59}}};BS.questNeeds.active[59]=nil
    check(not BS.QuestClutter(i,f,ctx()),"a guide-planned voucher turn-in retains its reservation")
    i.questUse=nil;questRows[59].questLevel=nil
    check(not BS.QuestClutter(i,f,ctx()),"missing voucher level cannot imply it is outgrown");questRows[59].questLevel=10
    reset();i=item();done[38]=true;f=facts("complete")
    local context=ctx();context.ignored[i.id]=true
    local row=BS.EvaluateUsingProvider(BS.Copy(i),context,BS.db,f)
    check(row.questClutter and row.letter=="K" and row.ignored,"manual Keep survives adding review evidence")
    context.ignored={};context.banked[i.id]=true
    local bank=BS.EvaluateUsingProvider(BS.Copy(i),context,BS.db,f)
    check(bank.questClutter and bank.letter=="B" and bank.bankKeep,"manual Bank survives adding review evidence")
    context.banked={};local annotated=BS.EvaluateUsingProvider(BS.Copy(i),context,BS.db,f)
    local classify=BS.QuestClutter;BS.QuestClutter=nil
    local prior=BS.EvaluateUsingProvider(BS.Copy(i),context,BS.db,f);BS.QuestClutter=classify
    check(annotated.verdict==prior.verdict and annotated.loss==prior.loss and annotated.reason==prior.reason,"annotation does not change appraisal or disposal classification")
    check(BS.ProviderDetail(row):find("QUEST LEFTOVERS",1,true) and BS.DetailText(row):find("Current Keep",1,true),"details expose evidence and retained protection")
    local ordinary={item=item(801),verdict="Review",reason="No evidence",count=1}
    BS.rows={row,bank,ordinary};BS.review:Show();BS.SetReviewFilter("Quest leftovers")
    check(#BS.VisibleRows()==2,"dedicated review filter includes annotated Keep and Bank rows only")
    check(BS.review.footer:GetText():find("Shift-left drops",1,true),"review footer explains the direct drop shortcut")
    local opened=false;BS.OpenReview=function()opened=true end
    SlashCmdList.BAGSTEWARD("quests")
    check(opened and BS.filter=="Quest leftovers","quests subcommand opens the review filter")
    C_QuestLog.GetNumQuestLogEntries=function()return nil end
    local legacy=GetNumQuestLogEntries;GetNumQuestLogEntries=nil;BS.RebuildQuestNeeds()
    check(BS.questNeeds.logKnown==false,"missing log API explicitly records unknown log state")
    C_QuestLog.GetNumQuestLogEntries=function()return 1 end;C_QuestLog.GetInfo=function()return nil end
    local title=GetQuestLogTitle;GetQuestLogTitle=nil;BS.RebuildQuestNeeds()
    check(BS.questNeeds.logKnown==false,"an unreadable quest-log entry is not silently treated as absent")
    GetNumQuestLogEntries=legacy;GetQuestLogTitle=title
    C_QuestLog=saved.log;LibQuestieDB=saved.lib;BS.questNeeds=saved.map;BS.GetRXP=saved.rxp;BS.rows=saved.rows
    BS.filter=saved.filter;BS.page=saved.page;BS.OpenReview=saved.open;BS.db=saved.db;BS.selected=saved.selected;BS.notice=saved.notice
end
