-- Generated from CHANGELOG.md by tools/release-notes.cjs --write.
local addon, ns = ...
local notes = {
    {"version", "Unreleased"},
    {"heading", "New"},
    {"item", "Items on your action bars now get Keep, including items WoW identifies in macros. Hover to see the slot and macro name, including other pages. Remove the last button to restore normal advice, or turn off Action bar items under Settings > Keep rules."},
    {"version", "0.9.1"},
    {"heading", "Fixed"},
    {"item", "Fixed stuttering when unrelated item data loaded or nearby characters cast spells. Bag advice still updates when missing item details arrive."},
}
function ns.ShowWhatsNew()
    LibStub("StewardProfiles-1.0"):ShowNews(addon, "Bag Steward", notes)
end
