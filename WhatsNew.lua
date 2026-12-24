-- Generated from CHANGELOG.md by tools/release-notes.cjs --write.
local addon, ns = ...
local notes = {
    {"version", "0.9.0"},
    {"heading", "New"},
    {"item", "Open Bank Plan on any character to check shared stock and see who needs it. Older counts are marked Last seen. You can still plan space at your own bank."},
    {"item", "Review automatic Keeps in Settings > Keep rules. Turn off individual rules without losing manual Keeps."},
    {"item", "Open What's New in settings to read recent changes in game."},
    {"heading", "Improved"},
    {"item", "Make room shows the cheapest Keep as a last resort. You can still drop, sell or disenchant a Keep without an extra prompt."},
    {"item", "Bag tooltips show the recommendation, reason and stack value. Details and /bstew why explain the decision first. Full roster details stay in Plan audit."},
    {"item", "Practical checks your prices first and favors the auction house more often when you’re nearby and low on space. ItemTree remains available as an evaluator."},
    {"item", "Practical reserves one stack of your strongest usable bandage. With Poise, wearable upgrades get a fresh comparison when you change gear."},
    {"heading", "Fixed"},
    {"item", "Make room catches more bags-full errors and checks again when loot takes a moment to unlock."},
    {"item", "A possible profession use no longer reserves your entire stack when another character needs materials. Your own projects still get their share first."},
    {"item", "Daylight and Baganator mark Waylaid Crates needing review with ?. Check Details for the age of the auction quote. Bag Steward leaves Daylight’s ItemTree Keep decisions alone."},
    {"version", "0.8.1"},
    {"item", "Hover over a stack with a + badge to see the split and which characters need supplies. Passive guide steps for quests ten or more levels below you no longer reserve materials. Accepted quests and current steps stay protected."},
}
function ns.ShowWhatsNew()
    LibStub("StewardProfiles-1.0"):ShowNews(addon, "Bag Steward", notes)
end
