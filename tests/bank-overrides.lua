local BS={BankPlanner={},char={}}
for _,file in ipairs({"Engine","Providers","Integrations","PlanDetails"}) do
    assert(loadfile(arg[1].."/"..file..".lua"))("BagSteward",BS)
end
local event,send,items,bank=nil,nil,{},"Bank Test"
function GetRealmName()return "PvE" end
function UnitLevel()return 18 end
function time()return 1000 end
date=os.date
function CreateFrame()return {RegisterEvent=function()end,SetScript=function(_,_,cb)event=function(e)cb(nil,e)end end}end
function hooksecurefunc(key,cb)assert(key=="SendMail");send=cb end
function SendMail()error("observer must never send mail")end
function GetSendMailItem(i) if items[i] then return "X",items[i],1,4 end end
function GetSendMailItemLink(i) if items[i] then return "|Hitem:"..items[i].."|h[X]|h" end end
MailStewardOrderAPI={MaterialStatus=function()return {bankName=bank} end}
local function row(id,badge)
    return {letter=badge,verdict=badge=="K" and "Keep" or "Other",reason="initial "..badge,
        allocations={{claim={kind="supply"}}},item={id=id,name="Item "..id,link="item:"..id,count=4,classID=7}}
end
BS.WatchBankMail()
BS.WatchBankMail()
BS.rows={row(1,"K"),row(2,"B"),row(3,"V"),row(4,"A"),row(5,"D"),row(6,"M"),row(7,"?"),row(8,"K"),row(8,"B")}
event("MAIL_SHOW")
items={1,2,3,4,5,6,7,8}
event("MAIL_SEND_INFO_UPDATE")
BS.rows={}
BS.NotifyDecisionsChanged()
BS.NotifyDecisionsChanged()
send("Other Test");event("MAIL_SEND_SUCCESS")
send("Bank Test-Other");event("MAIL_SEND_SUCCESS")
send(bank);event("MAIL_FAILED");event("MAIL_SEND_SUCCESS")
send(bank);event("SECURE_TRANSFER_CANCEL");event("MAIL_SEND_SUCCESS")
send(bank);send("Other Test");event("MAIL_SEND_SUCCESS")
assert(not BS.char.bankOverrides,"unconfirmed, canceled or wrong recipient")
BS.rows={row(1,"K"),row(2,"B"),row(3,"V"),row(4,"A"),row(5,"D"),row(6,"M"),row(7,"?"),row(8,"K"),row(8,"B")}
event("MAIL_SHOW")
event("MAIL_SEND_INFO_UPDATE")
BS.rows={}
BS.NotifyDecisionsChanged()
BS.NotifyDecisionsChanged()
send("  BANK Test-PvE ")
assert(not BS.char.bankOverrides)
items={}
event("MAIL_SEND_INFO_UPDATE")
event("MAIL_SEND_SUCCESS");event("MAIL_SEND_SUCCESS")
local log=BS.char.bankOverrides
assert(#log==5)
local seen={}
for _,v in ipairs(log)do seen[v.badge]=true;assert(v.count==4 and v.rule=="supply" and v.reason=="initial "..v.badge) end
assert(seen.K and seen.V and seen.M and seen.D and seen.A and not seen.B)
BS.rows={row(1,"K")}
items={1}
event("MAIL_SHOW");send(bank);event("MAIL_CLOSED");event("MAIL_SEND_SUCCESS")
assert(#log==5)
event("MAIL_SHOW");send(bank);event("MAIL_SEND_SUCCESS")
assert(BS.BankOverrideReport():find("2 stacks") and BS.BankOverrideReport():find("initial K"))
for i=1,310 do send(bank);event("MAIL_SEND_SUCCESS") end
assert(#log==300)
print("PASS confirmed bank sends, original advice, ambiguous stacks, recipient, cancellations, repeated events, report and retention")
