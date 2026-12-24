# Bag Steward

**Bags full?** Bag Steward finds the cheapest stack you can drop to make room for your loot. Choose **Drop stack and loot** to trade up in one click, or **Leave loot** if the swap would cost you money.

Hover over an item to see its whole-stack value and why Bag Steward recommends keeping, selling or sending it. **You make the call.** Shift-click a stack in **Review all bags** to drop it, even if it says **Keep**. Your manual Keep stays in place for future copies.

A **+** on a bag badge means the stack has more than one destination. Hover over the stack for the quantities and any outstanding requests. Split the stack before selling or mailing the surplus.

![With all 44 slots full, Bag Steward recommends dropping Dalaran Sharp worth 6 copper to loot Baron Longshore’s Head for a quest.](assets/make-room-baron-longshore.png)

Click the Bag Steward minimap icon or type `/bstew` to open **Make room**. Choose **Review all bags** to browse your inventory. Right-click a stack and choose **Details** to see why it got its recommendation.

## Named settings profiles

Open **Profiles** to save review layout, advice, confirmations and controls. Each character starts with a separate profile. Choose a profile under **Current profile** to share future edits. **Copy from** replaces the active settings once. Use **Save as** first if you want a separate copy. Switching profiles takes effect in game.

Review layout, advice, confirmations and controls transfer. Keeps, bank assignments and history stay here.

## Bank mail overrides

Open **Review all bags** > **...** > **Bank mail overrides** to see the last 300 recorded exceptions on this character. When WoW confirms a send to the bank alt configured in Mail Steward, the report records items with a different recommendation and the reason for it. Failed sends, bank recommendations and ambiguous stacks are skipped. The report does not change your rules or send mail.

Use **Actions...** or right-click a stack and choose **Always keep all copies** to move it to the end of the drop list.

## What the letters mean

- **K** Keep this item in your bags.
- **K\*** Always keep every copy on this character. This choice stays in effect when you replace gear. In **Review all bags**, select **Your keeps**, right-click the item and choose **Use automatic advice** to clear the override. **Stop keeping** saves a separate instruction to skip automatic keeps.
- **B** Store it in your bank or send it to your bank alt. You may only need to bank part of the stack.
- **M** Mail it to an alt who can use it. Open **Send to alt** (`/bstew mail`) to see who needs the bag, gear, or recipe.
- **A** List it on the auction house.
- **V** Sell it to a vendor.
- **D** Disenchant it. The materials are expected to be worth more than the gear would sell for.
- **X** Leftover quest item. Sell it if a vendor will pay for it, or discard it when you need room. Open **Details** to see why.
- **?** Review a Waylaid Crate. Open **Details** to check the last auction quote and see why Bag Steward held off on recommending a sale.

Bag Steward draws these letters in Baganator and Daylight bags. A **+** beside a letter means the stack has more than one destination. Open **Details** to see the quantities. Shaman spell totems have no badge and stay out of the broker’s discard suggestions.

<a id="bank-plan"></a>

## What’s worth a slot in your bank?

You’ve got 33 Ruined Leather Scraps. Your leatherworker needs 27 for the next few skill points and already has 5. Bank Plan can show you exactly what to do with that stack: save 22 and sell the other 11. If you already have the finished Light Leather, those scraps can go, too.

Bag Steward uses the professions and supplies Alt Steward has recorded across your characters. Explicit orders come first. The next training step carries more weight than a craft fifty skill points away. When space gets tight, the plan also considers what each material would cost to replace.

Recipes have a destination, too. An **M** on a recipe means one of your alts can learn it now. Withdraw it, open **Alt deliveries** in Mail Steward, and the right character is already picked.

Click **Bank Plan** at the bank or type `/bstew bank` anywhere. On your bank alt, select any stack to see who needs it, how much to save, and what you can sell. Click **Family plan** to see the same overview your other characters open by default.

**Family bank plan** compares your faction’s targets with the bank alt’s recorded stock. Select an item to see which characters need it, what they already have and how much you’re carrying. Targets include training forecasts, quest and crafting needs, open orders and bank minimums. If the bank record is over seven days old, **Last seen** shows the historical count and **Short** stays blank until you open the bank on your bank alt.

At another character’s bank, click **Personal bank** to find free slots or set that character’s minimums. Switching views leaves your bank alt and mail destination unchanged.

**Banker: Auto** follows Mail Steward’s designated bank alt. You can also select **On** for the character at the bank. In Baganator, the bank and bag badges use the plan for the matching stack. Select it in **Bank Plan** to see the reserve and surplus. Mail Steward 1.7.1 or later supports named recipe deliveries.

## When your bags fill up

Bag Steward looks for the cheapest **whole stack** that frees a usable slot. A stack of seven bandages costs seven times the price of one. An ordinary stack comes before a Keep, even when the Keep is cheaper. If only Keeps can free the slot, **Make room** shows one **Last resort**. The same drop button works for every stack.

Open **Details** or use `/bstew why` to see the recommendation, matching rules, quantities, competing needs and prices. Try `/bstew why Heavy Linen Bandage` to compare every stack or `/bstew why 0:3` for backpack slot 3. Item links and IDs work too. The short command `/bs why` works when the alias is free.

**Make room** compares one carried stack with one item in the loot window. If the loot is worth 9 copper and your cheapest spare stack sells for 20, you’ll see **Leave loot** and the 11-copper difference. **Drop stack and loot** discards the carried stack shown on the card and tries to pick up the selected loot. Use the arrows on either card to compare another choice.

## What’s worth keeping?

Open **Settings → Keep rules** to switch individual rules on or off. **Reset Keep rules** restores the defaults. Your manual choices stay on this character. Automatic Keeps expire as soon as the reason goes away. For example, Heavy Linen Bandages can lose their Keep when you learn to use Wool Bandages and have some in your bags.

The **Practical** evaluator checks these groups of rules. Each entry has its own switch.

- **Adventuring** covers quest items, Hearthstone, Shaman totems, spell reagents, ammunition and Windstones.
- **Working supplies** covers best bandages, food, drinks and potions, food buffs and pet food.
- **Crafting** covers profession tools, active crafting projects, training materials, tracked professions and intermediate materials.
- **Other uses** covers usable gear upgrades, bag upgrades, Waylaid Crates, ready-to-use items, Darkmoon Faire, collectibles and camping, legendary items and ItemTree’s current use count.

An explicit Always Keep in ItemTree is managed there. Choosing ItemTree as your evaluator uses its own verdicts.

Bag Steward checks your quest log and recognizes reusable profession tools. Questie, RestedXP, and Zygor can add recorded quest needs and upcoming guide turn-ins. In **Review all bags**, choose **Quest leftovers** to inspect items after a hand-in, or **Your keeps** to revisit choices you made yourself.

**Practical** starts with your bags, vendor values and available auction prices. Auctionator and TradeSkillMaster can supply market prices. Bag Steward checks the price age, fees and deposit before recommending a sale.

If another character is short on materials, Bank Plan checks what the banker already has. For example, a miner can send spare Copper Bars to the banker even though Mining uses copper. Manual Keeps and materials reserved for your own projects stay with you. Use **Details** or `/bs why` to see the reason, quantities and estimated needs.

If you use **Poise**, Practical marks each usable upgrade for your main scale **Keep**. Hover over the item to see the scale and gain. Equipping new gear updates the advice. You can still sell or drop the item, or turn off **Usable gear upgrades** under **Settings → Keep rules**.

[ItemTree](https://www.curseforge.com/wow/addons/itemtree), by Rockjaw Bonesnapper Co., adds context about upgrades, materials and other uses. A recorded need or an explicit Always Keep can change the recommendation. To use ItemTree’s own recommendations directly, choose **ItemTree** in settings.

## Put Bag Steward on your bar

A broker is a small icon or readout on a data bar. Pick **Bag Steward** to see which stack Bag Steward would give up first, how many items it holds, and what the stack is worth. **Shift-click to drop the displayed stack**. Left-click for **Make room**, Alt-left-click for **Bank Plan**, or right-click for settings.

Broker Steward brings your existing position over automatically. If a slot in another display is empty after updating, select the new name above.

- **Ellesmere UI** — In **Data Bars**, add a **Broker Plugin** and choose **Bag Steward**.
- **Daylight** — In **Info Panel**, choose **Bag Steward** for a **Data Texts** slot.
- **Standalone bars** — Try [Broker Steward](https://github.com/bhuddleston42/BrokerWarden), Titan Panel, or Bazooka.

## UI support

The review window uses your **Daylight** bag skin and accent color. With the standard **Blizzard UI**, it uses its own window. You can see action badges directly on stacks in **Daylight** and **Baganator**.

The **Profiles** window automatically matches **Daylight**, **Ellesmere UI** or **ForeverForge UI**. With the standard **Blizzard UI**, it uses Blizzard controls.

## Player reference

### Setup and controls

Open settings from the broker, the **…** menu in the bag review, or `/bstew options`. Turn off **Show advice on bag tooltips** to hide the extra lines in your bags. Settings also include the optional Ctrl+D binding for **Make room**, automatic opening at vendors and the auction house, the minimap button, and confirmations for selling or dropping a stack.

| Command | Opens or updates |
| --- | --- |
| `/bstew` | Make room |
| `/bstew bank` | Bank Plan |
| `/bstew mail` | Send to alt |
| `/bstew triage` | Triage keeps |
| `/bstew quests` | Quest leftovers |
| `/bstew refresh` | Refresh prices and rescan bags |
| `/bstew status` | Pricing and quest data sources |

### Reviewing and changing advice

**Review all bags** lets you filter or sort stacks by item, route, quantity, or value. **Expand** shows the vendor, auction, and disenchant estimates side by side. Right-click a carried item for **Details**, **Always keep all copies**, or **Mark as Bank**. **Triage keeps** shows why you are holding each stack. **Kept items** includes automatic recommendations. **Your keeps** shows your explicit choices. Manual keeps apply to copies of that item on this character.

At a merchant, use **Sell stack** on the item you want to sell. Ctrl-click uses your sell confirmation setting. Ctrl-Shift-click sells the selected stack immediately. At the auction house, **Search AH** starts an exact-name search when Auctionator is available. An enchanter can choose **Disenchant item…** to review a specific piece of gear before casting. Bag Steward rechecks the stack when you act. By default, **Drop stack** acts immediately. **Confirm stack drops** adds the same prompt for every stack. Shift-click the **Drop stack** button to skip that optional prompt. WoW may still show its own prompts.

With Alt Steward, the gear and spare-bag checks compare transferable items with eligible characters on the same realm and faction. A bag recommendation shows the slot gain. Use the right-click keep-here option to take an upgrade out of outgoing mail. With Mail Steward you can review the named recipient at the mailbox before sending.

### Quest and supply reserves

Bag Steward can reserve ordinary materials for active quests and upcoming item objectives in your loaded RestedXP or Zygor guide. The same requirement reported by two sources counts once. If a stack holds both required and spare items, split the excess before selling. **Quest leftovers** shows the quest evidence behind a recommendation. Completing a quest can release its reserve while another active quest still needs the same item.

With ItemTree, Practical also compares carried supplies such as food, water, and restoration potions. The strength and quantity you actually have matter. Your last usable stack can still earn a **K**. Bag Steward leaves other addons’ automatic sale rules alone. You can also choose ItemTree’s own verdicts or **Bag Steward appraisal** in settings.

### Bank space and partial stacks

Bank Plan uses recorded professions, known recipes, inventory, and Forever training data. It can look past a current profession skill cap. Select a stack to see the training steps, materials already owned, replacement prices when available, and the quantities to reserve or sell. **Free bank slots** lets you plan toward a free-slot goal. **Minimum to bank for this item** sets a personal reserve. The plan identifies older or missing records and labels the last bank visit when you’re using a saved snapshot.

### Baganator

Bag Steward supplies a corner widget for matching stacks in your bags and, when Bank Plan has a bank record, your bank. It starts in the top-left corner. Use Baganator’s widget settings to move it or turn off Bag Steward’s route letters in Bag Steward settings. The widget displays advice. Baganator’s junk provider is a separate choice.

### Pricing in Bag Steward appraisal

These estimates apply to **Practical** and **Bag Steward appraisal**. The review shows values for the whole stack.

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

Default hourly time value is **600 + 8 × (level − 1)² copper** (about 29s/hour at level 18). Handling takes 15 modeled seconds per listing. By default, an auction must beat the vendor by **1s or 25% of the stack's vendor value**, whichever is greater.

Once your general bags are more than 75% full, Bag Steward weighs how far you have to carry the stack. Both penalties increase gradually. At full bags they reach these limits.

| Where you are | Minimum auction gain | Time charged for carrying the stack |
| --- | --- | --- |
| Out adventuring or location unknown | 3× your minimum | 2 minutes |
| Near an auction house | 2× your minimum | 1 minute |
| Auction house open | Your minimum | None |

Bag Steward recognizes your faction’s capitals, the Crossroads, Booty Bay, Gadgetzan, Everlook and the market on Zephras Isle. Open the auction house anywhere to get the lowest threshold. Check **Details** for the minimum gain and holding cost. The deposit, sale chance, price age, fees and listing time still matter.

For gear, Auctionator's expected disenchant value is preferred, with TSM **destroy** as fallback. DE net uses an 85% materials realization allowance, the assumed AH cut and five seconds per cast. Materials price age is unknown. Disenchant recommendations require the spell and eligible equipment. The client checks your skill and the item when you cast.

The discard score is the greatest modeled realizable return from vendor, AH or DE, for the whole stack. It is an economic opportunity-cost estimate, not a replacement for checking personal use.

### Installation and feedback

Install Bag Steward for WoW Forever through your addon manager, or put the `BagSteward` folder directly inside `Interface/AddOns`. To report an issue, include your Bag Steward version, which bag UI you use, the item and badge you saw, and what you expected. [Report an issue](https://github.com/bhuddleston42/BagSteward/issues)

### Publishing and testing

Stable version tags trigger GitHub packaging and the connected CurseForge packager. CI checks Lua syntax and runs the regression suite against simulated game APIs. See [the release history](CHANGELOG.md) for changes by version.

## Components and attribution

Original Bag Steward files are provided under the MIT license in LICENSE.txt. Embedded libraries retain their upstream ownership:

- LibStub: public domain; credits in its source header. https://www.wowace.com/projects/libstub
- CallbackHandler-1.0: Ace3 Development Team; accompanying Ace3 license retained. https://www.wowace.com/projects/callbackhandler
- LibDataBroker-1.1: tekkub and contributors, retained unmodified as an embedded library. Upstream embedding instructions: https://www.wowace.com/projects/libdatabroker-1-1 ; source/API: https://github.com/tekkub/libdatabroker-1-1
- LibDBIcon-1.0: Funkeh, nebula169 and contributors; embedded unmodified, Ace3 Style BSD license. https://www.wowace.com/projects/libdbicon-1-0

No addon-specific code is copied from KeepOrToss or DropTheCheapestThing. Standard libraries were copied unmodified from installed distributions. Integrations use the public TSM, Auctionator, Baganator and QuestieDB APIs, plus native quest data and read-only guide adapters. No quest database or guide content is redistributed.

Bank Plan’s profession and recipe data sources are listed in [the data credits](DATA-CREDITS.txt).

## Other addons worth trying

Addons are a personal choice. If Bag Steward isn't for you, take a look at Kemayo's excellent [DropTheCheapestThing](https://www.curseforge.com/wow/addons/dropthecheapestthing). It was my go-to for many years.
