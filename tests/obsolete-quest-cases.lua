return function(BS,check,source)
    local saved={log=C_QuestLog,lib=LibQuestieDB,map=BS.questNeeds,rows=BS.rows,ranked=BS.ranked,bySlot=BS.bySlot,
        char=BS.char,db=BS.db,context=BS.context,read=BS.ReadItem,carried=BS.ReadCarriedItems,
        rebuild=BS.RebuildQuestNeeds,supply=BS.BuildSupplyContext,facts=BS.ItemTreeFacts,rxp=BS.GetRXP,
        cursor=CursorHasItem,cursorInfo=GetCursorInfo,combat=InCombatLockdown,baganator=Baganator,
        registered=BS.bagRegistered,manual=BS.guidanceManual,lootOpen=BS.lootOpen,blocked=BS.ReadBlockedLoot,
        dismissed=BS.guidanceDismissed,filter=BS.filter,page=BS.page}
    local done=true
    C_QuestLog={IsQuestFlaggedCompleted=function(id)return id==38 and done end}
    LibQuestieDB={RequireContract=function()return true end,Quest={Get=function(id,key)
        if id==38 then if key=='name' then return 'Completed token quest' elseif key=='requiredLevel' then return 1 elseif key=='questLevel' then return 5 end end
    end}}
    BS.GetRXP=function()return nil end
    BS.questNeeds={logKnown=true,active={},byID={},byName={},future={byID={},byName={}}}
    BS.db=BS.Copy(BS.defaults);BS.char={ignored={},banked={},releasedKeeps={},releasedQuestKeeps={},history={},minimap={}}
    local function item(vendor)
        return {id=900,name='Retired token',link='item:900',count=2,bag=0,slot=1,guid='obsolete-fixture',
            loaded=true,quest=true,bound=true,classID=12,vendor=vendor or 0,quality=1,questID=38,revision=BS.bagRevision}
    end
    local function facts()
        return {known=true,keep={tags={'vendor'},finished={complete={38},abandoned={},below={},titles={[38]='Completed token quest'}}},
            quests={needs={},starts={}},uses={current=0}}
    end
    local ctx={level=30,ignored=BS.char.ignored,banked=BS.char.banked,releasedKeeps=BS.char.releasedKeeps,releasedQuestKeeps=BS.char.releasedQuestKeeps}
    local function judge(i,f)return BS.EvaluateUsingProvider(i or item(),ctx,BS.db,f or facts())end
    local zero=judge()
    check(zero.obsoleteQuest and zero.letter=='X' and zero.verdict=='Discard','confirmed valueless completed quest item gets X/Discard')
    check(not zero.unknown and zero.loss==0 and not zero.questKeep and not BS.IsProtected(zero),'known zero-value obsolete item joins ordinary Make room ranking')
    check(#BS.Rank({zero},true)==1 and zero.item.obsoleteQuest,'rank and stable action snapshot retain obsolete status')
    local sale=judge(item(10))
    check(sale.obsoleteQuest and sale.verdict=='Vendor' and sale.letter=='X' and sale.loss==20,'vendable obsolete stack retains its real vendor return and joins Vendor')
    check(BS.BadgeText(sale):find('ffff8059X',1,true) and BS.BadgeText(zero)==BS.BadgeText(sale),'positive and zero value obsolete items share the distinct X badge')
    check(BS.ProviderDetail(zero):find('OBSOLETE QUEST ITEM',1,true),'item details explain the X recommendation')
    local function withheld(change)
        local i,f=item(),facts();change(i,f);return not judge(i,f).obsoleteQuest
    end
    check(withheld(function(i)i.classID=7 end),'ordinary trade materials do not inherit obsolete-quest disposal advice')
    check(withheld(function(i)i.bound=false end),'unbound items retain normal value/use review')
    check(withheld(function(i)i.bound=nil end),'unknown binding withholds X')
    check(withheld(function(i)i.vendor=nil end),'unknown vendor value withholds X')
    check(withheld(function(i)i.vendor=10;i.noValue=true end),'contradictory no-value and vendor data withholds X')
    check(withheld(function(i)i.loaded=false end),'unloaded item withholds X')
    check(withheld(function(i,f)f.known=false end),'unknown provider data withholds X')
    check(withheld(function(i,f)f.uses.current=1 end),'another current use withholds X')
    check(withheld(function(i,f)f.uses=nil end),'missing current-use evidence withholds X')
    check(withheld(function(i,f)f.keep.always=true end),'provider Always Keep wins')
    check(withheld(function(i,f)f.keep.marked=true end),'provider Keep mark wins')
    check(withheld(function(i,f)f.keep.byUse=true end),'provider current-use Keep wins')
    check(withheld(function(i,f)f.keep.action={now=true}end),'immediate-use action wins')
    check(withheld(function(i,f)f.keep.camp=true end),'camp use wins')
    check(withheld(function(i,f)f.keep.toy=true end),'toy use wins')
    local mixed=facts();mixed.keep.finished.abandoned={39};local caveat=judge(item(),mixed)
    check(not caveat.obsoleteQuest and caveat.questKeep,'native completion cannot override a second abandoned-use caveat')
    mixed=facts();mixed.keep.finished.below={39};caveat=judge(item(),mixed)
    check(not caveat.obsoleteQuest and caveat.questKeep,'native completion cannot override a second outlevelled-use caveat')
    check(withheld(function(i,f)f.keep.finished={abandoned={38}}end),'abandonment alone never gets X')
    check(withheld(function(i,f)f.keep.finished={below={38}}end),'outlevelling alone never gets X')
    ctx.ignored[900]=true;check(judge().letter=='K','manual Carry overrides obsolete status');ctx.ignored[900]=nil
    ctx.banked[900]=true;check(judge().letter=='B','manual Bank overrides obsolete status');ctx.banked[900]=nil
    BS.questNeeds.active[38]=true;check(judge().questKeep and not judge().obsoleteQuest,'reaccepted or active repeatable quest stays protected');BS.questNeeds.active[38]=nil
    check(withheld(function(i)i.questUse={blocked=true,text='Active quest reserve',quests={{id=38}}}end),'quest and guide reserve wins')
    BS.questNeeds.future.byID[900]={q={id=39,title='Future guide quest'}}
    check(not judge().obsoleteQuest,'future guide use wins');BS.questNeeds.future.byID[900]=nil
    done=false;check(not judge().obsoleteQuest and judge().questKeep,'native completion disagreement retains protection');done=true
    BS.db.evaluator='itemtree';check(not judge().obsoleteQuest,'strict ItemTree evaluator keeps its native decision');BS.db.evaluator='practical'
    BS.rows={zero,sale};BS.bySlot={['0:1']=zero};BS.ranked={zero};BS.context=ctx
    BS.SetReviewFilter('Vendor');check(#BS.VisibleRows()==1 and BS.VisibleRows()[1]==sale,'ordinary Vendor filter includes vendable obsolete items')
    BS.SetReviewFilter('Discard');check(#BS.VisibleRows()==1 and BS.VisibleRows()[1]==zero,'Discard filter exposes valueless obsolete items')
    BS.guidanceManual=true;BS.guidanceDismissed=false;BS.lootOpen=false;BS.ReadBlockedLoot=function()return {},false end
    BS.RefreshGuidance()
    check(BS.loot.row==zero and BS.loot.carriedCard.route:GetText():find('X  Obsolete quest item',1,true),'normal Make room selects and explains the obsolete candidate')
    local getInfo=C_Item.GetItemInfo
    C_Item.GetItemInfo=function()return 'Retired token','item:900',1,1,1,'Quest','',1,'',134939,0,12,0,4 end
    BS.ItemTreeFacts=function()return facts()end
    local incoming=BS.LootAppraisal({id=900,link='item:900',name='Retired token',quantity=1})
    check(incoming.obsoleteQuest and incoming.loss==0 and incoming.letter=='X','incoming quest-bound loot uses the same obsolete evaluation')
    C_Item.GetItemInfo=getInfo;BS.ItemTreeFacts=saved.facts
    check(BS.BadgeLetter(facts(),{itemID=900,hyperlink='item:900',stackCount=2},0,1)=='X','shared cached bag badge uses X')
    local callback
    Baganator={API={RegisterCornerWidget=function(_,_,fn)callback=fn end}};BS.bagRegistered=nil
    assert(loadfile(source..'/Integrations.lua'))('BagSteward',BS);BS.RegisterBaganator()
    local frame={label={SetText=function(self,text)self.text=text end}}
    check(callback(frame,{itemID=900,itemLink='item:900',guid='obsolete-fixture',itemLocation={bagID=0,slotIndex=1}}) and frame.label.text==BS.BadgeText(zero),'real Baganator corner callback paints the shared X badge')
    check(not callback(frame,{itemID=901,itemLocation={bagID=0,slotIndex=1}}),'recycled Baganator slot cannot retain X for another item')
    for _,letter in ipairs({false,'?'}) do
        BS.bySlot['0:1']={item=zero.item,verdict='Review',letter=letter or nil}
        check(not callback(frame,{itemID=900,itemLocation={bagID=0,slotIndex=1}}),'a review without an action leaves the bag corner empty')
    end
    BS.bySlot['0:1']=zero
    local liveFacts=facts()
    BS.ReadItem=function()return item()end;BS.ReadCarriedItems=function()return {item()}end
    BS.BuildSupplyContext=function()end;BS.RebuildQuestNeeds=function()end;BS.ItemTreeFacts=function()return liveFacts end
    CursorHasItem=function()return false end;GetCursorInfo=function()return nil end;InCombatLockdown=function()return false end
    local target=BS.Copy(zero.item)
    check(BS.ValidateTarget(target,false)~=nil,'ordinary disposal revalidation accepts unchanged obsolete evidence')
    liveFacts.uses.current=1;check(BS.ValidateTarget(target,false)~=nil,'new current use does not veto a chosen drop');liveFacts=facts()
    liveFacts=nil;check(BS.ValidateTarget(target,false)~=nil,'lost provider evidence does not veto a chosen drop');liveFacts=facts()
    BS.questNeeds.active[38]=true;check(BS.ValidateTarget(target,false)~=nil,'reaccepted quest does not veto a chosen drop');BS.questNeeds.active[38]=nil
    ctx.ignored[900]=true;check(BS.ValidateTarget(target,false)~=nil,'new manual Keep does not veto a chosen drop');ctx.ignored[900]=nil
    target.count=3;check(BS.ValidateTarget(target,false)==nil,'exact-stack identity remains required')
    C_QuestLog=saved.log;LibQuestieDB=saved.lib;BS.questNeeds=saved.map;BS.rows=saved.rows;BS.ranked=saved.ranked;BS.bySlot=saved.bySlot
    BS.char=saved.char;BS.db=saved.db;BS.context=saved.context;BS.ReadItem=saved.read;BS.ReadCarriedItems=saved.carried
    BS.RebuildQuestNeeds=saved.rebuild;BS.BuildSupplyContext=saved.supply;BS.ItemTreeFacts=saved.facts;BS.GetRXP=saved.rxp
    CursorHasItem=saved.cursor;GetCursorInfo=saved.cursorInfo;InCombatLockdown=saved.combat;Baganator=saved.baganator;BS.bagRegistered=saved.registered
    BS.guidanceManual=saved.manual;BS.lootOpen=saved.lootOpen;BS.ReadBlockedLoot=saved.blocked;BS.guidanceDismissed=saved.dismissed;BS.filter=saved.filter;BS.page=saved.page
end
