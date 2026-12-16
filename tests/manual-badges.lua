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
            SetWidth=function(self,x)self.width=x end,Show=noop,Hide=noop,
            CreateTexture=function()return {SetAllPoints=noop,SetColorTexture=noop}end,
            CreateFontString=function()return font end}
        return display
    end
    return {RegisterEvent=noop,SetScript=function(_,key,fn) if key=="OnEvent" then login=fn end end}
end
function hooksecurefunc(obj,k,fn) local old=obj[k];obj[k]=function(...)old(...);fn(...)end end
local bags={ItemTree={Paint=noop,Refresh=noop,Facts=noop},Items={Parts=function()return {}end},Setting=noop,Saved={Is=noop}}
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
    assert(font.value==text and display.width>=font:GetStringWidth(),"Daylight failed to repaint "..text)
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
