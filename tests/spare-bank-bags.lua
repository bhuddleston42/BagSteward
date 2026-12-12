local source=assert(arg[1]);local BS={}
ItemTreeAPI={version=1,GetItemFacts=function() return nil end} -- facts supplied directly below
function UnitLevel()return 20 end
function InCombatLockdown()return false end
for _,file in ipairs({'Engine','Providers','Bank'})do assert(loadfile(source..'/'..file..'.lua'))('BagSteward',BS)end
local total=0;local function check(v,why)assert(v,why);total=total+1 end
BS.db=BS.Copy(BS.defaults);BS.IsQuestKept=function(it)return it.quest==true end
local native={kind='normal',slots=8,keep=true,spare=true,reason='bank',words='Useful for your bank',against=10};local K={BagFacts=function(r)if r.cs==12 then return {keep=true,slots=12,words='Bag upgrade'}end;return {keep=true,spare=true,reason='bankAlts',words='Useful for bank and alts'}end}
check(native.keep and native.spare and native.reason=='bank' and native.words=='Useful for your bank','structured spare bag facts match screenshot')
local function facts(bag)return {known=true,keep={marked=true,tags={'keep','vendor'},bag=bag,line=bag and bag.words or 'Keep'}}end
local function item()return {id=2082,name="Wizbang's Gunnysack",link='item:2082',count=1,bag=0,slot=1,loaded=true,bound=true,vendor=250,classID=1,subClassID=0}end
local function judge(it,f,ctx)return BS.EvaluateUsingProvider(it or item(),ctx or {},BS.db,f or facts(native))end
local row=judge();check(row.verdict=='Bank' and row.letter=='B' and row.bankKeep,'bank purpose translates to B');check(row.reason:find("this character's bank",1,true) and row.reason:find('cannot be mailed',1,true),'personal bank explanation');check(BS.IsProtected(row) and #BS.Rank({row},true)==0,'bank bag is not automatically disposed')
BS.initialized=true;BS.char={ignored={}};BS.rows={row};BS.bySlot={['0:1']=row};check(BS.BadgeLetter(facts(native),{itemID=2082,hyperlink='item:2082',stackCount=1},0,1)=='B','exact bag badge is B');BS.initialized=false
C_Item={GetItemInfo=function()return "Wizbang's Gunnysack",'item:2082',1,1,1,'Container','Bag',1,'INVTYPE_BAG',133634,250,1,0 end}
check(BS.BadgeLetter(facts(native),{itemID=2082,hyperlink='item:2082',stackCount=1,isBound=true},0,1)=='B','uncached badge uses same decision')
check(judge(nil,nil,{ignored={[2082]=true}}).letter=='K','manual Carry wins')
local explicit=judge(nil,nil,{banked={[2082]=true}});check(explicit.letter=='B' and explicit.reason:find('You chose',1,true),'explicit Bank preserved')
check(judge(nil,nil,{releasedKeeps={[2082]=true}}).letter=='V','Stop keeping overrides automatic bank reserve')
local f=facts(native);f.keep.always=true;check(judge(nil,f).letter=='K','provider explicit Always Keep preserved')
f=facts(native);f.keep.action={now=true};check(judge(nil,f).letter=='K','immediate action stays carried')
f=facts(native);f.keep.gear={upgrade=true};check(judge(nil,f).letter=='K','gear upgrade protection wins')
f=facts(native);f.keep.camp=true;check(judge(nil,f).letter=='K','camp use preserved')
f=facts(native);f.keep.toy=true;check(judge(nil,f).letter=='K','toy use preserved')
local it=item();it.quest=true;check(judge(it).letter=='K','quest keep is not replaced by bag storage')
it=item();it.questUse={text='Active quest'};check(judge(it).letter=='K','active quest use preserved')
it=item();it.tool=true;check(judge(it).letter=='K','profession tool preserved')
BS.SupplyReason=function()return 'Working supply'end;check(judge().letter=='K','carried supply reserve preserved');BS.SupplyReason=nil
local bag=K.BagFacts({c=1,sc=0,cs=12,b=1},state,8,{},nil,2082,20);check(bag.keep and not bag.spare and judge(nil,facts(bag)).letter=='K','real equipped-bag upgrade remains K')
bag=K.BagFacts({c=1,sc=0,cs=8,b=2},state,8,{},nil,2082,20);it=item();it.bound=false;row=judge(it,facts(bag));check(row.letter=='B' and row.reason:find('or an alt',1,true),'unbound spare identifies bank or alt')
check(judge(nil,facts({keep=false,spare=true})).letter~='B','provider cap rejects spare keep')
check(judge(nil,facts({keep=true,spare=false})).letter=='K','only explicit spare bags are banked')
f=facts(native);f.known=false;check(judge(nil,f).letter~='B','unknown facts do not invent bank advice')
BS.db.evaluator='itemtree';check(judge().letter=='K','strict ItemTree evaluator retains its original answer');BS.db.evaluator='practical'
print("Passed "..total.." spare bank bag assertions.")
