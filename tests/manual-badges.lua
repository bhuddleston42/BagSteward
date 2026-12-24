local source=assert(arg[1])
local BS={}
local noop=function() end
local login,display,paint
local button={GetID=function() return 1 end,GetFrameLevel=function() return 1 end, IsShown=function() return true end}
local font={SetText=function(self,x)self.value=x end, GetStringWidth=function(self)return 7*#self.value end,
    SetFont=noop,SetPoint=noop,SetTextColor=noop}
function CreateFrame(_,_,parent)
    if parent==button then
        display={SetSize=noop,SetFrameLevel=noop,EnableMouse=noop,SetPoint=noop,ClearAllPoints=noop,
            SetWidth=function(self,x)self.width=x end,Show=function(self)self.shown=true end,Hide=function(self)self.shown=false end,
            CreateTexture=function()return {SetAllPoints=noop,SetColorTexture=noop}end,
            CreateFontString=function()return font end}
        return display
    end
    return {RegisterEvent=noop,SetScript=function(_,key,fn) if key=="OnEvent" then login=fn end end}
end
function hooksecurefunc(obj,k,fn) local old=obj[k];obj[k]=function(...)old(...);fn(...)end end
local bags={ItemTree={Paint=noop,Refresh=noop,Facts=noop},Items={Parts=function()return {}end},Setting=noop,Saved={Is=noop}}
local extraReads=0
bags.ItemTree.Facts=function() extraReads=extraReads+1 end
DaylightUI={GetModule=function()return {ns=bags} end}
Baganator={API={RegisterCornerWidget=function(_,_,fn)paint=fn end}}
for _,file in ipairs({"Engine","Providers","Integrations","DaylightBadges"}) do
    assert(loadfile(source.."/"..file..".lua"))("BagSteward",BS)
end
local id=12345
local row={item={id=id,count=1,bag=0,slot=1,link="item:12345"},verdict="Keep",letter="K"}
BS.initialized,BS.db,BS.char,BS.bySlot=true,{bagMarks=true},{ignored={}}, {["0:1"]=row}
login(nil,"PLAYER_LOGIN")
BS.RegisterBaganator()
local info={itemID=id,stackCount=1,hyperlink=row.item.link,itemLink=row.item.link,itemLocation={bagID=0,slotIndex=1}}
local widget={label={SetText=font.SetText},SetWidth= function(self,w) self.width=w end}
bags.ItemTree.Paint(button,info,0)
local function verify(text)
    assert(display.shown and font.value==text and display.width>=font:GetStringWidth(),"Daylight failed to repaint "..text)
    assert(paint(widget,info) and widget.label.value==BS.Color(text,row.verdict) and widget.width>=7*#text,"Baganator "..text)
end
verify("K")
BS.char.ignored[id],row.ignored="Saved item",true
BS.NotifyDecisionsChanged()
verify("K*")
BS.char.ignored[id],row.ignored=nil,nil
BS.NotifyDecisionsChanged()
verify("K")
row.split=true
BS.NotifyDecisionsChanged()
verify("K+")
print("PASS automatic, manual and split badges on reused Daylight and Baganator buttons")

-- A tradeable Waylaid Crate has no vendor return. Its auction tag can
-- arrive before a market price, or the quote can fail the sale threshold.
local crate={id=248682,link="item:248682",name="Waylaid Crate: Apprentice Herbs",
    bag=0,slot=1,count=1,loaded=true,noValue=true,vendor=0,bound=false}
local facts={known=true,keep={tags={"auction"},crate={verdict="auction"},noAuctionData=true}}
ItemTreeAPI={}
local function repaint(context)
    info.itemID,info.hyperlink,info.itemLink=crate.id,crate.link,crate.link
    row=BS.EvaluateUsingProvider(crate,context or {},BS.db,facts)
    BS.bySlot["0:1"]=row
    bags.ItemTree.Paint(button,info,0)
end
repaint()
assert(row.verdict=="Review" and row.unknown)
verify("?")
local age=0
BS.db.maxAge=3
function GetTime() return 123 end
Auctionator={API={v1={
    GetAuctionPriceByItemLink=function(_,link) assert(link==crate.link) return 1700 end,
    GetAuctionAgeByItemLink=function() return age end,
}}}
assert(loadfile(source.."/Prices.lua"))("BagSteward",BS)
repaint({pressure=1,level=18})
verify("A")
age=8
BS.ClearPrices()
facts.price={copper=99000,source="Auctionator"}
facts.keep.noAuctionData=false
repaint()
assert(row.unknown and row.quoteStale and row.grossAH==1700 and row.reason:find("8 days"))
assert(BS.ProviderDetail(row):find("Last auction quote"))
verify("?")
facts.price=nil
age=0
BS.ClearPrices()
facts.keep={tags={"keep"},byUse=true,crate={verdict="keep"}}
repaint()
verify("K")
facts.keep={tags={"auction"},crate={verdict="auction"},noAuctionData=true}
BS.char.ignored[crate.id]=true
repaint(BS.char)
verify("K*")
BS.char.ignored[crate.id]=nil
ItemTreeAPI=nil
facts=nil
repaint()
verify("A")
local order={}
local get=BS.GetQuote
BS.GetQuote=function(item) order[#order+1]="price" return get(item) end
ItemTreeAPI={version=1,IsReady=function() order[#order+1]="context" error("temporarily unavailable") end}
repaint()
assert(table.concat(order,",")=="price,context","read native quote once before any optional context")
verify("A")
BS.GetQuote=get
ItemTreeAPI=nil
Auctionator=nil
BS.ClearPrices()
repaint()
verify("?")
facts={known=true,price={copper=1700,source="Vendor"},keep={tags={"auction"}}}
repaint()
verify("?")
facts.price.source="Other market"
repaint()
verify("A")
facts=nil
crate.id,crate.link=248700,"item:248700"
repaint()
assert(not display.shown and not paint(widget,info),"ordinary Review clears both reused corners")
assert(extraReads==0,"Daylight repaints should use the exact slot without asking ItemTree")
BS.bySlot={}
bags.ItemTree.Paint(button,info,0)
assert(extraReads==1,"optional facts lookup remains available for uncached slots")
print("PASS Waylaid Crate badges, independent quotes, overrides and slot reuse")
