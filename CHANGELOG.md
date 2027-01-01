## Unreleased

### New

- Items on your action bars now get **Keep**, including items WoW identifies in macros. Hover to see the slot and macro name, including other pages. Remove the last button to restore normal advice, or turn off **Action bar items** under **Settings > Keep rules**.

## 0.9.1

### Fixed

- Fixed stuttering when unrelated item data loaded or nearby characters cast spells. Bag advice still updates when missing item details arrive.

## 0.9.0

### New

- Open **Bank Plan** on any character to check shared stock and see who needs it. Older counts are marked **Last seen**. You can still plan space at your own bank.
- Review automatic Keeps in **Settings > Keep rules**. Turn off individual rules without losing manual Keeps.
- Open **What's New** in settings to read recent changes in game.

### Improved

- **Make room** shows the cheapest Keep as a last resort. You can still drop, sell or disenchant a Keep without an extra prompt.
- Bag tooltips show the recommendation, reason and stack value. **Details** and `/bstew why` explain the decision first. Full roster details stay in **Plan audit**.
- Practical checks your prices first and favors the auction house more often when you’re nearby and low on space. ItemTree remains available as an evaluator.
- Practical reserves one stack of your strongest usable bandage. With Poise, wearable upgrades get a fresh comparison when you change gear.

### Fixed

- **Make room** catches more bags-full errors and checks again when loot takes a moment to unlock.
- A possible profession use no longer reserves your entire stack when another character needs materials. Your own projects still get their share first.
- Daylight and Baganator mark Waylaid Crates needing review with **?**. Check **Details** for the age of the auction quote. Bag Steward leaves Daylight’s ItemTree Keep decisions alone.

## 0.8.1

- Hover over a stack with a + badge to see the split and which characters need supplies. Passive guide steps for quests ten or more levels below you no longer reserve materials. Accepted quests and current steps stay protected.

## 0.8.0

- Save named profiles for review layout, advice, confirmations and controls. Share future changes or copy settings once.
- Keep the loot helper available through temporary free slots and item locks while working through multiple drops.
- Choose Always keep all copies from the item menu. Ctrl-right-click no longer changes keeps. K* shows an explicit keep. Choose Use automatic advice to remove it.
- Review confirmed sends to your configured bank alt that differed from Bag Steward advice under Review all bags > ... > Bank mail overrides.

## 0.7.1

- Protect reagents used by learned spells, including Maple Seeds and Light Feathers. Offer eligible surplus to an alt with a shortfall before suggesting auction. Choose Bag Steward in your broker display.

## 0.7.0

- Bank Plan allocates each stack across orders, active projects and later needs, credits existing stock, and shows how much is available to sell or mail.
- Bag Steward now draws its own Daylight badges. Baganator badges follow the physical stack after a level change or inventory refresh.
- Shaman spell totems are protected from discard advice, including the broker.

## 0.6.1

- Open Triage keeps from the bag review or with /bstew triage to see why each stack is held and change its advice.
- Ctrl-click offers to sell a stack at a merchant. Ctrl-Shift-click sells it immediately after checking the stack and merchant.
- Leave loot recommendations use amber, and alt mail uses a readable M.

## 0.6.0

- Bank Plan projects training beyond the current profession cap, credits materials alts already own, and weighs later crafts against replacement prices and available slots. Explicit orders take priority.
- Select a stack in Bank Plan to see the planned reserve and any surplus. Open it at the bank, with Alt-left-click on the Bag Steward broker, or with `/bstew bank`.
- A recipe an alt can learn now gets an M badge naming a recipient in the plan details. Mail Steward 1.7.1 can address it to that learner.

- Preserve quest turn-in equipment and Practical’s local Windstone reserve on Zephras Isle when sharing advice with the mailbox.

## 0.5.0

- Plan how much the bank alt should reserve for trained professions. Review surplus for auction or vendor and check upcoming guide steps when deciding which quest materials to keep.

## 0.4.8

- Remember the Make room window position and avoid the loot window where space permits. Highlight navigation when multiple loot items are available and clarify the recommended action.

## 0.4.7

- Show the mail envelope and named recipient for eligible equipment upgrades across armor, weapons and accessories. Review or exclude individual upgrades with `/bs mail`.

## 0.4.5

- Practical can mark a spare general-purpose bag Keep for a named Alt Steward character and show the slot gain. Vendor and Make room checks protect the recommended bag.
- Keep Bag Steward window controls together when its review overlaps Alt Steward.

## 0.4.4

- Add a Quest leftovers review filter and `quests` subcommand, using completed, abandoned and outlevelled quest evidence while preserving current quest and manual keeps. Explain the outgrown Stormwind Armor Marker's remaining reward.
- Integrate confirmed obsolete quest-only items into normal Vendor/Make room advice with a distinct X badge. Preserve caveats and keeps; recheck obsolete evidence before acting.

- Add shared purple D recommendations for enchanters when expected materials beat selling by the configured gain threshold. Preserve current-use Keep and Bank choices; keep D items out of Daylight's automatic seller and Mail Steward's automatic mail selection.
- Add right-click Disenchant item with a named review and a secure single-item spell button. Recheck exact stack identity, locks, cursor, combat and Keep changes; confirm history only after successful casting and matching item loss.
- Place Next bag item and Next loot item beneath their respective item cards, with separate counts and stable selection during loot rescans.
- Ordinary Make room Drop now uses the single-stack drop-and-loot flow. Routine confirmations default off and remain optional in settings; explicit kept-item overrides always confirm.
- Shift-click Drop stack in Make room to discard the displayed unkept stack without confirmation.
- After a confirmed deletion, attempt to loot only the incoming item shown beside it. Without incoming loot, the shortcut only discards the displayed stack.
- Recheck stack identity, Keep decisions, the loot visit/source/item/count, bag space, cursor, combat and locks. Repeated clicks cannot discard another stack while disposal is pending; follow-up loot is attempted once.
- Retain optional routine confirmations, explicit kept-item override confirmations and the Ctrl+D open/close toggle.

## 0.4.3

- Redesign Make room with item icons, stack quantities, colored advice and a quieter action history.
- Show carried and incoming loot as separate item cards when blocked loot is available, with whole-stack values, reasons and item tooltips.
- Show the quoted value difference for a higher-value incoming stack. Unknown prices and useful incoming items retain their existing advice.
- Preserve candidate selection, Keep protections and named drop confirmations.

## 0.4.2

- Keep working food-buff stock for the character, separately from restorative food and hunter pet food.
- Use ItemTree’s class/spec suitability and carried-buff comparisons; an active buff does not make its refresh stack disposable.
- Keep qualifying XP-food refresh stock, while preserving requirements, manual choices and stronger carried-buff rejections.
- Share the reserve with Mail Steward, bag badges and Daylight’s automatic seller.

## 0.4.1

- Keep a working stack of food the current hunter pet can eat, independently of the character’s own food tier.
- Prevent buff foods such as Herb Baked Egg from being offered for disposal or selected for mail when they are the pet’s working food.
- Refresh pet-food decisions when the pet changes; retain known food during dismissal, death or a temporary client-data failure.
- Preserve explicit Carry, Bank, Stop keeping and confirmed manual disposal choices.

## 0.4.0

- Published the standalone Bag Steward companion for WoW Forever.
- Context-aware current and future quest, profession, supply and Faire decisions.
- Named whole-stack confirmations, manual Carry/Bank overrides and disposal history.
- Sortable review, optional loot guidance and LibDataBroker controls.
- Added stable GitHub-tag releases and automated package validation.

## 0.3.1

- Existing automatic Keeps become B for applicable future-level quests, useful unlearned profession recipes, and Faire-only turn-ins when the calendar confirms the Faire is unavailable.
- Future guide collections no longer count as current carried quest reserves; they return to K as they become current.
- Preserved current uses, working supplies and explicit choices; missing recipe/calendar data stays unknown.

## 0.3.0

- Added B: keep in bank / bank alt, with manual storage/carry choices and automatic useful surplus classification.
- Shared the Practical auction threshold with Mail Steward; badges no longer say A for items below the selected minimum gain.
- Kept K and B out of automatic disposal, preserving explicit overrides for both.

## 0.2.2

- Right-click Stop keeping and Drop stack can override every Keep; automatic suggestions still exclude Keeps. A Keep override always shows the named-stack confirmation.
- Click column headings to sort; click again to reverse. Your keeps isolates manual Keeps, and expanded view adds quantity.
- Details docks beside its source, or temporarily replaces it when the screen is too narrow.
- Completed-quest leftovers lose their permanent quest-type protection when public completion facts confirm it; active quest reservations, manual Keeps and other uses still apply.

## 0.1.11

- Quest items appear in Kept items and can be released with Stop keeping. The release is saved per item and character.

## 0.1.9

- Fixed startup XML warnings in WoW Forever. The game loads Bag Steward's two keybinds automatically and shows them under Bag Steward.

## 0.1.8

First public release for World of Warcraft: Forever.

- Appraise bag stacks for auction, vendor, disenchant, or discard using available Auctionator and TradeSkillMaster prices.
- Review recommendations at a vendor or auction house, in Baganator, or through the DataBroker and minimap button.
- Protect quest turn-ins, profession tools, and items marked Keep. Selling and dropping require a click and prompt for confirmation by default.
- Show the standard item tooltip on hover. Open Details for price sources, estimates, and quest reserves.
