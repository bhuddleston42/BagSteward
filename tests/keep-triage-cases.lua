return function(BS,check)
    local f=BS.review
    BS.OpenReview("manual",false)
    f.triage.scripts.OnClick()
    check(BS.filter=="Triage keeps" and not f.release.enabled,"triage waits for an explicit stack selection")
    BS.char.ignored[9001]="Absent keep"
    BS.UpdateReview()
    local rows=BS.VisibleRows()
    check(#rows==1 and rows[1]==BS.bySlot["0:3"],"triage includes the carried upgrade and omits absent keeps and vendor goods")
    f.lines[1].scripts.OnClick(f.lines[1],"LeftButton")
    check(f.keepReason:GetText():find(rows[1].reason,1,true) and f.release.enabled,"selection explains the current evaluator decision")
    local oldSelection=BS.bySlot["0:3"]
    BS.bySlot["0:3"]=nil
    f.release.scripts.OnClick()
    check(not BS.char.releasedKeeps[3],"a stale selection cannot release a different stack")
    BS.bySlot["0:3"]=oldSelection
    f.lines[1].scripts.OnClick(f.lines[1],"LeftButton")
    f.release.scripts.OnClick()
    check(BS.char.releasedKeeps[3] and #BS.VisibleRows()==0 and BS.bySlot["0:3"],"release reapprises the item while leaving it carried")
    check(f.keepReason:GetText():find("No carried stacks",1,true) and not f.release.enabled,"empty triage clears item actions")
    BS.char.releasedKeeps[3]=nil
    BS.Scan()
    f.lines[1].scripts.OnClick(f.lines[1],"LeftButton")
    f.toBank.scripts.OnClick()
    check(BS.char.banked[3] and #BS.VisibleRows()==0,"marking an item for the bank removes it from carried keeps")
    f.triage.scripts.OnClick()
    check(BS.filter=="All" and not f.keepReason:IsShown(),"returning to all items restores the ordinary review")
    SlashCmdList.BAGSTEWARD("triage")
    check(BS.filter=="Triage keeps" and f.keepReason:IsShown(),"slash shortcut opens the same triage view")
    BS.char.ignored[9001],BS.char.banked[3]=nil,nil
    BS.Scan()
    BS.OpenReview("vendor",true)
    check(BS.filter=="Vendor" and not f.release:IsShown(),"opening a different review context restores its controls")
    f:Hide()
end
