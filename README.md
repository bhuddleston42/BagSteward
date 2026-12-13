# Bag Steward

A calmer way to answer “what can leave my bags?” in **WoW Forever**. Review one shared decision for each carried stack: **K — Keep**, **V — Vendor**, **A — Auction**, or **B — keep in Bank / bank alt**.

![Stack recommendations and values in the Daylight bag review](https://media.forgecdn.net/attachments/2352/727/bag-review-png.png)

<a id="bank-plan"></a>

## What’s worth a slot in your bank?

You’ve got 33 Ruined Leather Scraps. Your leatherworker needs 27 for the next few skill points and already has 5. Bank Plan can show you exactly what to do with that stack: save 22 and sell the other 11. If you already have the finished Light Leather, those scraps can go, too.

Bag Steward uses the professions and supplies Alt Steward has recorded across your characters. Explicit orders come first. The next training step carries more weight than a craft fifty skill points away. When space gets tight, the plan also considers what each material would cost to replace.

Recipes have a destination, too. An **M** on a recipe means one of your alts can learn it now. Withdraw it, open **Alt deliveries** in Mail Steward, and the right character is already picked.

On your bank alt, click **Bank Plan** at the bank or type `/bstew bank`. Select any stack to see who needs it, how much to save, and what you can sell.

You can also open Bank Plan by Alt-left-clicking the Bag Steward broker. A **B** can cover part of a stack. The details identify optional crafts that require a pattern. Recipe deliveries require Mail Steward 1.7.1 or later.

## Why we recommend ItemTree

Bag Steward works on its own, but we really recommend installing **Rockjaw Bonesnapper Co’s excellent [ItemTree](https://www.curseforge.com/wow/addons/itemtree)**. It makes Bag Steward’s recommendations a lot smarter. Take a six-slot bag. Is it an upgrade you should equip, or a spare you could use in the bank? ItemTree helps Bag Steward tell the difference and mark it **Keep** or **Bank**.

ItemTree is worth exploring in its own right. Start with a stack of Linen Cloth, follow it through a Bolt of Linen Cloth to the bags you can sew, then look up what drops the cloth or which quests use it. A huge thank-you to Rockjaw Bonesnapper Co for making those connections available to other addons.

## Context matters

The Practical evaluator uses ItemTree facts with your current quests, professions, available supplies, and storage needs. Your only usable food is useful even when it is a tier below you. Surplus supplies and useful future quest, recipe, or Faire items can belong in the bank. Completed quest leftovers lose obsolete quest protection when completion data confirms it. A separate reserve keeps a whole stack your current hunter pet can eat, even when it is a low-tier or buff food for your character. Working food-buff stock stays carried too, using ItemTree’s class suitability and comparisons with usable buffs already in your bags.

Auction advice uses a configurable minimum gain; an item below your threshold is not marked A. Bag Steward, Mail Steward, and the Daylight Steward Badges companion can share this same evaluator.

## Stay in control

With Alt Steward enabled, Practical checks transferable equipment and spare general-purpose bags against your alts' recorded gear on the same realm and faction. An **M** marks **Send to alt**. Open `/bs mail` to see the recipient and why the item helps. Equipment comparisons use the recipient's eligible slots. A bag recommendation shows how many slots they gain. Gear reserved for the sender, including items in saved equipment sets, stays out of alt mail.

Right-click a recommendation and choose **Keep this item here** to take that copy out of outgoing mail. It stays in the filter so you can restore it. When the game cannot identify individual copies, the menu offers an all-copies choice. Mail Steward can send the selected upgrades directly to those alts.

*   Sort the review by column, inspect whole-stack value and reasons, and filter your manual Keeps.
*   Right-click to Keep, Stop keeping, Keep in bank, carry here, sell, or request a whole-stack drop. Your explicit choice wins; kept and banked items stay out of automatic discard suggestions.
*   Named confirmations recheck the item and quantity. A kept-item override always asks for confirmation.
*   Optional guidance attaches to the loot window when general bags are full. Ctrl+D can toggle Make room without deleting anything.
*   Make room uses item cards with icons, quantities and colored advice. When blocked loot is available, compare it beside the carried stack, including whole-stack values and the quoted difference.
*   LibDataBroker and minimap controls show the next candidate and its value.

## Setup

Use `/bstew` to review or `/bstew options` for settings. Enable the optional Ctrl+D shortcut and optional pause of RestedXP automatic discard there.

For price-based advice without ItemTree, choose **Bag Steward appraisal** in settings. It uses vendor values and optional Auctionator or TradeSkillMaster quotes. Questie, RestedXP and Zygor add quest context when available.

Selling and dropping require your input. Auction quotes are estimates, not guaranteed sales.

[Source and full guide](https://github.com/bhuddleston42/BagSteward) · [Report an issue](https://github.com/bhuddleston42/BagSteward/issues)

## What's a broker?

A broker is a small icon or live readout from an addon. Choose **BagSteward** to see the next bag candidate and its stack value.

- **Ellesmere UI** — In Data Bars, add a **Broker Plugin** block and choose the source.
- **Daylight** — Pick the broker for a **Data Texts** slot in the Info Panel.
- **Standalone bars** — Try the new [Broker Warden](https://github.com/bhuddleston42/BrokerWarden), Titan Panel or Bazooka. One display is enough.

## Publishing

Push a stable annotated version tag matching the TOC, such as `v0.4.0`, to publish. GitHub Actions validates the source and packages a GitHub release; the connected CurseForge native packager handles the CurseForge Release file through its push webhook. No CurseForge publishing token belongs in this repository or its Actions secrets.

## Feedback

[Report an issue](https://github.com/bhuddleston42/BagSteward/issues) with the addon version, expected behavior and Lua error if available.

## Testing

Release packaging and Lua syntax are checked automatically. Included regression tests use simulated game APIs. Real gameplay and combinations of third-party addons can expose additional issues; please report them.

## Detailed guide


**Useful later belongs in B.** Automatic Keeps become Bank when their relevant use is an applicable future-level quest, a useful non-grey recipe for a profession you actually have but have not learned, or a Faire-only turn-in while the in-game calendar confirms the Darkmoon Faire is not up. Current quest/guide reservations, learned useful recipes, working supplies, tools and explicit Keep in bags take precedence. Recipe knowledge must be established by a complete own-character recipe-book snapshot or native learned status; missing data is unknown. An empty calendar is also unknown, not proof the Faire is closed. Rules are re-evaluated as levels, quests, recipes and calendar data change. These rules reclassify existing automatic Keeps instead of giving every otherwise unkept item a hypothetical future use.

**One shared K/V/A/B/D decision.** K means keep in bags; V means vendor; A means auction after the shared minimum gain; B means keep in the bank or on the bank alt; D means disenchant on this character. Mail Steward consumes this same per-stack evaluation. In Bag Steward, open Kept items and right-click an item -> Mark as Bank. The same action appears in Mail Steward. A Bank item offers Keep in bags to reverse it, alongside Stop keeping. B is protected from automatic disposal, while explicit right-click overrides remain available.

**Disenchant for enchanters.** The default Practical evaluator recommends D for unkept eligible gear when Auctionator or TSM expected material prices, after the configured realization allowance, AH cut and handling cost, beat the selling alternative by your configurable minimum copper/percentage gain. Missing prices do not create a D recommendation. Current-use Keeps and Bank choices remain protected. Daylight's automatic seller leaves D items for you, and Mail Steward does not automatically mail them away. Right-click a carried item -> Disenchant item to review its name and estimate, then click its spell button. A kept item can be explicitly disenchanted without changing its Keep flag. The game checks actual Enchanting skill and item eligibility. Each click targets one exact bag slot; there is no automatic disenchant batch.

Practical automatically banks useful equal-tier spare food/water/potions beyond the carried reserve, and surplus materials for current crafting professions beyond working stock. It retains a whole working stack, or enough whole stacks for ItemTree's known crafting requirement. Outgrown consumables, unknown uses, active quest reserves, tools and explicit Keep in bags do not become automatic bank clutter. Explicit bank choices are remembered per character and item.

**Auction thresholds are configurable and shared.** The default minimum is the greater of 100 copper and 25% of vendor value. Practical subtracts the configured AH cut, half of the estimated listing deposit for relisting, and 30 copper postage before testing that minimum. Bag Steward's minimum gain/relative gain settings and Mail Steward's minimum gain/percentage settings edit the same account-wide values. At the screenshot's prices, the Fire Wand's 528c auction quote and 293c vendor price yield 94c modeled gain, so it is V at the 100c default. Raw ItemTree verdicts remain a deliberately selectable alternative evaluator.

**Your right-click choice wins.** Kept items stay out of automatic Make room suggestions. In Review all bags, right-click any carried item to **Stop keeping** or **Drop stack (override Keep...)**. Every kind of Keep can be overridden, including quest items, profession tools, current supplies and your manual keeps. A right-click deletion of a kept item always gets a named whole-stack confirmation explaining the advice; it does not un-keep future copies. Stop keeping is remembered per character/item and overrides every automatic rule until you choose Keep item again. Item identity, stack-count, cursor and client combat/lock checks still prevent acting on the wrong stack. Ctrl+D never overrides a Keep or deletes anything.

**Click a review column heading to sort; click again to reverse.** Sorting works across all pages and filters, including absent manual keeps. Unknown values stay last. Expand adds a separate Qty column alongside Item, Route, Vendor, AH, DE and Reason. **Your keeps** filters only items you explicitly marked; **Kept items** includes automatic advice too. Right-click -> Stop keeping works from either list.

Details docks to the right or left of its source panel when space permits. On narrow screens it temporarily replaces the source and returns to it on close. Review all bags and Make room replace each other instead of stacking.

**Handed-in quests stop reserving their leftovers.** A permanent quest item class or bind flag no longer forces Keep once native completion or ItemTree's public completion facts establish that the relevant quest is finished. Active quests, guide reservations, unfinished other quests and repeatables currently in the log still take precedence. Manual Keeps and the selected evaluator's other uses or auction value remain intact. No manual Keep setting is erased by a quest turn-in.

**Carried supplies count.** Practical keeps one whole stack of your strongest currently usable food, water and restoration potion in each identified resource category, even when ItemTree calls it too weak for your level. Equal-strength stacks prefer the largest stack, then a stable slot. A stronger usable replacement must actually be in your carried bags before it displaces the reserve. Future tiers, bank supplies, merchant stock and hypothetical conjures do not count. Potion health/mana categories are separated using the client's localized tooltip; an unidentified potion never displaces a known health/mana supply. Unknown facts stay unknown, and class/level/skill restrictions and explicit ItemTree Never Keep are respected. Bandages and temporary buffs retain their existing rules.

The panel and K/V/A badges share the same stack-specific decision. A disposal confirmation rebuilds current supply context, so using up the better stack cannot leave an essential fallback exposed while a rescan is queued. This rule belongs to Practical; selecting the raw ItemTree evaluator preserves its verdicts.

The selected evaluator now drives both the loot helper and Daylight K/V/A badges. The default **Practical / ItemTree facts** uses ItemTree facts, with no automatic gear Keep for future training or levels when the client confirms the item is not usable now. Explicit manual keeps, current quest reserves and profession tools remain protected. **ItemTree** (unchanged verdicts) and **Bag Steward appraisal** (the previous model) are alternatives in settings; only one runs at a time. Missing provider data stays Unknown.

**When enabled, Ctrl+D opens or closes Make room.** The panel compares whole stacks and highlights the recommended action. **Leave loot** keeps the carried stack. **Drop stack and loot** discards the displayed stack and tries to pick up the selected loot after the bag change. **Always keep** protects every copy on this character. Item details and Review all bags appear below the cards.

**Drop stack in Make room discards the displayed unkept stack and picks up the incoming item shown beside it.** Routine drop confirmation defaults off; you can enable **Confirm routine stack drops** in settings. With that option enabled, Shift-click skips the routine popup. A right-click override of a kept item always requires its named confirmation. Bag Steward waits for the deletion's matching bag change before attempting to loot that one item. It does not loop through candidates or loot the rest of the corpse. Without incoming loot, Drop simply discards the displayed stack. Every action rechecks the exact carried stack and Keep decision. A changed/closed loot visit, changed item/count/source, occupied cursor, combat, lock or lost space cancels the follow-up. Native bind/quest loot dialogs still apply.

Use the arrows in each card header to browse bag items and incoming loot independently. With several items available, **Leave loot** skips the displayed item for this visit. Reopen Make room to reconsider skipped items.

**Quest leftovers** in the review filter, or `/bs quests` when the short alias is available (`/bstew quests` always), lists possible clutter with quest evidence. ItemTree's public facts distinguish completed, abandoned and outlevelled quest uses. Missing from the quest log alone does not prove an item is obsolete. Right-click **Details** for quest names and explanations.

**X means obsolete quest item.** Under the default Practical evaluator, bound quest-only items whose known quest uses are all confirmed completed and which have no remaining known use enter ordinary recommendations: **Vendor** if they have a vendor return, **Discard** / **Make room** otherwise. The same X appears in Daylight and Baganator, the review window, loot comparison and broker tooltip. Manual Keep/Bank, active or planned quests, future uses and other current uses take precedence. Actions recheck the evidence; a stale X recommendation stops for review. Abandoned and outlevelled items retain their review caveats. Nothing is removed automatically.

The **Stormwind Armor Marker** is also shown as an old reward turn-in once you are at least ten levels above its level-10 **Cloth and Leather Armor** quest. Its reputation reward is explained; the marker is not declared worthless just because the armour is old. If the quest is still active, its protection stays in effect. Other voucher families need their own verified quest/reward links before being added.

Pausing RXP automatic discarding is optional. Its previous setting is retained for undo. The optional Ctrl+D shortcut uses a runtime override and leaves saved binding maps intact.

The earlier valuation model described below applies only when **Bag Steward appraisal** is explicitly selected. No items are automatically deleted or sold by Bag Steward.

# Bag Steward appraisal reference

One financial appraisal for two jobs: choosing a stack to discard when bags fill up, and deciding what to auction, vendor, or disenchant.

## Getting started

Enable **Bag Steward** in the character's AddOns list and log in. A newly installed folder may require restarting WoW rather than reloading.

- **/bstew** or **/bagsteward** — toggle the review window.
- **/bstew options** — settings, also available under Options → AddOns → Bag Steward.
- **/bstew refresh** — discard cached quotes and appraise again.
- **/bstew status** — pricing availability and bag totals.
- **/bstew resetposition** — restore the review window's position.
- **/bstew restore 12345** — remove a manual ignore by item ID.
- Key Bindings → Bag Steward provides review and settings bindings. No bindings are assigned automatically.

A standard **LibDBIcon minimap button** wraps the same LDB entry and is shown by default. Drag it to move it; position is saved per character. Hide it with **Show minimap button** in settings.

## Broker controls

The LDB text shows the next candidate, its quantity and the modeled loss for the **whole stack**. It does not repeat the free-slot count already available in bag addons. Hover for the first eight candidates. The minimap button shares the same tooltip and click controls.

| Input | Action |
|---|---|
| Left-click | Toggle the review window |
| Shift-left-click | Drop the current candidate; routine confirmation is optional |
| Right-click | Settings |
| Ctrl-right-click | Keep that item on this character |
| Ctrl-left-click | Sell the candidate at an open vendor, with confirmation by default |

Review rows share the broker's modifiers:

| Input on a row | Action |
|---|---|
| Left-click | Select |
| Right-click | Item actions: Details, Keep / Stop keeping, Sell, Drop, Search AH |
| Ctrl-right-click | Keep this item |
| Ctrl-left-click | Sell this stack at an open vendor |
| Shift-left-click | Drop this stack |

Selling and dropping use the same confirmation and live stack/quest checks as before. Protected actions are disabled in the menu. A menu retains the named stack's identity through list refreshes. A right-click menu on a kept item provides **Stop keeping**, including for keeps not currently carried. The **Kept items** dropdown filter only changes the view; it does not mark an item.

Manual keeps apply to every copy of that item ID on the current character. They survive filter changes, rescans, bag moves, reacquiring an item and reloads. Kept items stay out of Vendor/AH/DE and discard suggestions, and cannot be sold or destroyed through Bag Steward until released. The **Kept items** filter can release keeps even when no copies are currently carried. Existing manual ignores are preserved as keeps in the same saved-variable field.

## Bags full

The loot helper appears below the loot frame when looting with full general bags. It offers Drop, Keep and Review. It disappears when looting ends or space becomes available. A specialty bag's free slots do not count as room for ordinary loot. When general bags are full, items in general bags rank ahead of specialty-bag items.

**Quest items and needed turn-in quantities appear in Kept items by default.** Right-click a row and select **Stop keeping** to release all copies of that item on this character. The choice is saved across reloads. Choose **Keep item** to keep it again. Automatic quest keeps use the native quest log and bag flags, Quest item category, quest binding, QuestieDB's public quest-objective data, and quest-linked steps in the loaded RestedXP and Zygor guides.

Ordinary items such as Murloc Eyes or cooking meats can therefore appear as **Keep** even though their item type is food or trade goods. Right-click a row → **Details** to see the quest name, source, needed quantity and carried quantity. A finished collection objective stays reserved until hand-in unless you release the item. Completed quests and obsolete guide-only needs stop contributing to the reserve when their source updates.

Requirements for the same item in different quests are added together. Multiple sources describing the same quest are deduplicated. A whole stack is eligible only if enough carried items remain after its removal. If a stack mixes required and excess items, it stays protected as a whole; split the excess manually. Requirements and live carried counts are checked again at the click/confirmation so two actions cannot both consume the same reserve.

**Auto-keep quest items** also covers native Quest-category/bound items and quest starters regardless of surplus, and required source items without a published quantity. These keeps can be released individually from the same menu.

Scope: active quests, plus linked needs in the **currently loaded guides**. For Zygor, Bag Steward reads applicable collection, acceptance and turn-in goals from the current step onward. Advancing or switching guides updates the reserves. RXP completed collect steps are not mistaken for completed hand-ins. QuestieDB supplies quantities for active quests and RXP's upcoming hand-ins, rather than blacklisting every item ever used by any quest. Unlinked shopping lists and profession-leveling collections are not automatically treated as turn-in reserves. Unloaded chapters, guide prose without structured item/quest links, and missing database records can require a manual Keep.

Questie readiness/quest updates and native quest events trigger refreshes. A lightweight poll detects RestedXP and Zygor guide/step changes. The read-only RXP adapter uses the installed v4.11.35 guide structure; future RXP changes may require an adapter update. Optional addons can be absent; native quest-log protection remains. **/bstew status** reports the available sources.

**Profession tools are also protected by default**, with a separate **Ignore profession tools** checkbox. Mining picks, skinning knives, blacksmith hammers, engineering tools, runed enchanting rods, alchemy tools, Flint and Tinder, fishing poles and the known Forever tool variants appear as Keep. Drop/sell actions are blocked while protection is on. Raw rods, vials, consumed wood and other crafting materials are not treated as reusable tools. This uses known tool IDs and item categories, not English name matching; custom items outside those known categories/IDs may need a manual ignore.

Food, drink, potions, soulbound items and items with no vendor price remain eligible unless manually ignored or covered by quest/tool protection. Unknown values remain visible and sort after known values; an unknown value is not silently treated as zero.

Each drop frees one occupied slot by destroying the whole stack. The selection is checked again after confirmation. A different link, quantity or GUID, a locked stack, occupied cursor or combat blocks the action. Without a GUID, any intervening bag update blocks the pending action.

## Vendor and AH review

The same movable review window opens at vendors and the auction house by default. These are independent settings.

The review window starts **compact: 430 × 350 UI units, seven rows**, with Item and Value per stack. A small **A/V/D/K/? badge on the item icon** conveys its route. There is no separate route column or bottom action-button row. Text size is unchanged. Value follows the recommendation (vendor return, expected AH net, or expected DE net).

**Hover shows the standard item tooltip**, using the actual carried bag slot so normal tooltip addons can contribute. For moved items or saved keeps not currently carried, it falls back to the item's link or ID. No Bag Steward appraisal lines are appended.

**Right-click → Details** opens the appraisal separately in a scrollable, read-only panel: prices, sources, fees, chance assumptions, time costs, quest reserves and the recommendation's explanation. It opens only when requested and retains a snapshot until reopened; hover never opens it.

A standard WoW dropdown selects **All / Vendor / AH / DE / Kept items / Review**. The **...** menu contains Refresh prices and Settings. **Expand** restores the comparison columns and twelve rows in a 1010 × 520 frame; **Compact** shrinks it again. The choice is remembered per character, along with the movable window position. Pagination and mouse-wheel paging work in both sizes.

- At a **vendor**, the **Vendor filter** is selected automatically and only vendor recommendations appear. Ctrl-left-click a row, or right-click → **Sell stack**, to sell that one stack with confirmation.
- At the **AH**, the **AH filter** is selected automatically. Right-click a row → **Search AH** launches an exact-name Auctionator search.
- Manual review outside those contexts opens **All**. You can explicitly choose All or another filter during a visit; scans preserve that choice. A new visit selects the relevant context filter again. The native dropdown shows the active filter. Changing filters clears the previous selection.
- Protected quest items and profession tools appear in Kept items with an explanation.
- Right-click a row → **Details** for raw prices, expected returns, sources, uncertainty, deposit assumptions, sale probability and time costs.

No automatic selling, deleting, posting or disenchanting. AH posting and disenchanting remain manual in version 0.1. Economic advice does not determine whether an item is an upgrade, crafting reagent or something you personally want.

## Baganator

A corner widget displays **A** (auction), **V** (vendor), **D** (disenchant), **K** (manual keep), or **?** (review). Registered through Baganator's public corner-widget API, enabled at the top-left by default. Change the corner in Baganator, or switch marks off in Bag Steward.

Marks apply to live carried items on this character. Bank and other-character items are not guessed from item ID. This addon does **not** register a junk provider, change Baganator's existing junk provider or classify the financial recommendations as auto-sell junk. KeepOrToss can still provide its separate quest/crafting-use context.

## Pricing and the model

All amounts are copper internally and stack totals in the review window.

Sources:

1. Auctionator scan price when its scan age is known and at most three days old.
2. TSM DBRecent / DBMarket, converted through the public ToItemString API. Their age is not exposed here and is labeled unknown.
3. Older or age-unknown Auctionator quotes, then TSM regional-sale/historical fallback.
4. Vendor-only appraisal if market data is unavailable.

The model allows 100% of a fresh Auctionator quote, 80% of an age-unknown TSM local quote, or 60% of a fallback quote. An observed quote above twice the regional-sale/historical reference is capped **only for modeling**, with the raw quote still shown. These are conservative estimates, not measured confidence intervals.

TSM's regional sale rate is used as a *per-listing proxy*. Without it, the assumed chance is 35% per listing. Two listings are allowed by default. If neither sells, the model credits the vendor fallback:

    expected AH net =
        probability of eventual sale × allowed quote × (1 − AH cut)
        + probability of no sale × vendor return
        − expected failed listings × deposit
        − listing time cost − bag holding cost

A deposit is refunded on success; it is charged as a cost only when the modeled listing fails. At the AH, the game deposit API is tried using the actual item location/count and selected duration. Otherwise, the displayed estimate is the greater of a configurable 1s floor or 15% / 30% / 60% of vendor value for 12h / 24h / 48h. This fallback is an assumption, not a claim about current server rules. A valid game deposit of zero stays zero. The default AH cut is 5%; configure it if your market differs.

Default hourly time value is **600 + 8 × (level − 1)² copper** (about 29s/hour at level 18). This is adjustable, not observed income. Handling takes 15 modeled seconds per listing. At 75–100% general-bag occupancy, an extra holding penalty grows from zero to two minutes of that hourly value.

AH must beat vendor by at least **1s or 25% of vendor value**, whichever is greater. That hurdle grows up to threefold under bag pressure. An unaffordable deposit blocks an AH recommendation. Settings expose the time value, hurdle, sale-rate fallback, attempts, duration, AH cut, deposit floor and acceptable scan age.

For gear, Auctionator's expected disenchant value is preferred, with TSM **destroy** as fallback. DE net uses an 85% materials realization allowance, the assumed AH cut and five seconds per cast. Materials price age is unknown. DE recommendations require Disenchant to be known, but **per-item eligibility and skill requirements still need checking in game**. No claim is made that every green/blue can actually be disenchanted.

The discard score is the greatest modeled realizable return from vendor, AH or DE, for the whole stack. It is an economic opportunity-cost estimate, not a replacement for checking personal use.

## Validation and limits

Lua 5.1 syntax checked; behavior executed with Fengari and mocked WoW APIs, including the actual embedded LDB and LibDBIcon libraries. Tests cover valuation, missing/stale data, full general versus specialty bags, quest/tool protection, turn-in reserves and surplus, completed collections awaiting hand-in, RXP/QuestieDB deduplication and shared quest items, provider notifications, UI Keep → All → Vendor behavior, keep persistence through saved-variable serialization/reinitialization, compact LDB text, minimap controls/position, Baganator marks, vendor/AH contexts, public price APIs and action revalidation. Keeping an item also blocks previously opened sale/destruction confirmations for it.

**Client appearance and live vendor/auction interactions need checking in game.** Check /bstew, visit a vendor and an AH, then verify the letters and appraisal math in Details against a few known items. Native tooltip routing, unchanged item identity, explicit details opening and preserved appraisal text are covered by offline checks. Actions require an explicit click. Routine drop confirmation is optional; kept-item overrides always confirm.

TSM/Auctionator may still have missing, stale or unrealistic data. Recommendations should be read with their quoted source and assumptions. An API failure falls back to the remaining data instead of inventing a market value.

## Local installation / removal

Copy the **BagSteward** folder into the Forever client's **Interface/AddOns** folder. Do not nest it twice. This addon does not modify other addons or their settings. If DropTheCheapestThing is installed again, disable its broker/helper to avoid duplicate discard controls.

To undo, disable Bag Steward in AddOns; no other addon needs restoring. Removing its folder removes the code. Its independent BagStewardDB and per-character BagStewardCharDB saved variables may be retained.

## Components and attribution

Original Bag Steward files are provided under the MIT license in LICENSE.txt. Embedded libraries retain their upstream ownership:

- LibStub: public domain; credits in its source header. https://www.wowace.com/projects/libstub
- CallbackHandler-1.0: Ace3 Development Team; accompanying Ace3 license retained. https://www.wowace.com/projects/callbackhandler
- LibDataBroker-1.1: tekkub and contributors, retained unmodified as an embedded library. Upstream embedding instructions: https://www.wowace.com/projects/libdatabroker-1-1 ; source/API: https://github.com/tekkub/libdatabroker-1-1
- LibDBIcon-1.0: Funkeh, nebula169 and contributors; embedded unmodified, Ace3 Style BSD license. https://www.wowace.com/projects/libdbicon-1-0

No addon-specific code is copied from KeepOrToss or DropTheCheapestThing. Standard libraries were copied unmodified from installed distributions. Integrations use the public TSM, Auctionator, Baganator and QuestieDB APIs, plus native quest data and read-only guide adapters. No quest database or guide content is redistributed.

## Other addons worth trying

Addons are a personal choice. If Bag Steward isn't for you, take a look at Kemayo's excellent [DropTheCheapestThing](https://www.curseforge.com/wow/addons/dropthecheapestthing). It was my go-to for many years.
