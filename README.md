# Bag Steward

Running out of space in your bags? Bag Steward protects quest items and supplies you or your alts still need, then finds the cheapest thing to drop. It compares that with the new loot and shows you which is worth keeping. Choose **Drop stack and loot** to make room or **Leave loot** to keep what you have.

A **+** on a bag badge means the stack has more than one destination. Hover over the stack for the quantities and any outstanding requests. Split the stack before selling or mailing the surplus.

![With all 44 slots full, Bag Steward recommends dropping Dalaran Sharp worth 6 copper to loot Baron Longshore’s Head for a quest.](assets/make-room-baron-longshore.png)

Click the Bag Steward minimap icon or type `/bstew` to open **Make room**. Choose **Review all bags** to browse your inventory. Right-click a stack and choose **Details** to see why it got its recommendation.

## Named settings profiles

Open **Profiles** to save review layout, advice, confirmations and controls. Each character starts with a separate profile. Choose a profile under **Current profile** to share future edits. **Copy from** replaces the active settings once. Use **Save as** first if you want a separate copy. Switching profiles takes effect in game.

Review layout, advice, confirmations and controls transfer. Keeps, bank assignments and history stay here.

## Bank mail overrides

Open **Review all bags** > **...** > **Bank mail overrides** to see the last 300 recorded exceptions on this character. When WoW confirms a send to the bank alt configured in Mail Steward, the report records items with a different recommendation and the reason for it. Failed sends, bank recommendations and ambiguous stacks are skipped. The report does not change your rules or send mail.

Use **Actions...** or right-click a stack and choose **Always keep all copies** to protect it. Ctrl-right-click no longer toggles that choice.

## What the letters mean

- **K** Keep this item in your bags.
- **K\*** Always keep every copy on this character. This choice stays in effect when you replace gear. In **Review all bags**, select **Your keeps**, right-click the item and choose **Use automatic advice** to clear the override. **Stop keeping** saves a separate instruction to skip automatic keeps.
- **B** Store it in your bank or send it to your bank alt. You may only need to bank part of the stack.
- **M** Mail it to an alt who can use it. Open **Send to alt** (`/bstew mail`) to see who needs the bag, gear, or recipe.
- **A** List it on the auction house.
- **V** Sell it to a vendor.
- **D** Disenchant it. The materials are expected to be worth more than the gear would sell for.
- **X** Leftover quest item. Sell it if a vendor will pay for it, or discard it when you need room. Open **Details** to see why.

Bag Steward draws these letters in Baganator and Daylight bags. A **+** beside a letter means the stack has more than one destination. Open **Details** to see the quantities. Shaman spell totems have no badge and stay out of the broker’s discard suggestions.

<a id="bank-plan"></a>

## What’s worth a slot in your bank?

You’ve got 33 Ruined Leather Scraps. Your leatherworker needs 27 for the next few skill points and already has 5. Bank Plan can show you exactly what to do with that stack: save 22 and sell the other 11. If you already have the finished Light Leather, those scraps can go, too.

Bag Steward uses the professions and supplies Alt Steward has recorded across your characters. Explicit orders come first. The next training step carries more weight than a craft fifty skill points away. When space gets tight, the plan also considers what each material would cost to replace.

Recipes have a destination, too. An **M** on a recipe means one of your alts can learn it now. Withdraw it, open **Alt deliveries** in Mail Steward, and the right character is already picked.

On your bank alt, click **Bank Plan** at the bank or type `/bstew bank`. Select any stack to see who needs it, how much to save, and what you can sell.

**Banker: Auto** follows Mail Steward’s designated bank alt. You can also select **On** for the character at the bank. In Baganator, the bank and bag badges use the plan for the matching stack. Select it in **Bank Plan** to see the reserve and surplus. Mail Steward 1.7.1 or later supports named recipe deliveries.

## When your bags fill up

**Make room** compares one carried stack with one item in the loot window. If the loot is worth 9 copper and your cheapest spare stack sells for 20, you’ll see **Leave loot** and the 11-copper difference. **Drop stack and loot** discards the carried stack shown on the card and tries to pick up the selected loot. Use the arrows on either card to compare another choice.

## What’s worth keeping?

Bag Steward checks your quest log and protects profession tools. Questie, RestedXP, and Zygor can add recorded quest needs and upcoming guide turn-ins. In **Review all bags**, choose **Quest leftovers** to inspect items after a hand-in, or **Your keeps** to revisit choices you made yourself.

We recommend **ItemTree**, by Rockjaw Bonesnapper Co. It tells Bag Steward what an item is used for. Try looking up Linen Cloth in ItemTree. You can follow it through a Bolt of Linen Cloth to the bags you can sew, then look up where to find more cloth. The default **Practical** setting uses ItemTree when available and switches to Bag Steward’s own appraisal when you play without it. Auctionator or TradeSkillMaster can supply market prices. [Get ItemTree](https://www.curseforge.com/wow/addons/itemtree)

## Put Bag Steward on your bar

A broker is a small icon or readout on a data bar. Pick **Bag Steward** to see which stack Bag Steward would give up first, how many items it holds, and what the stack is worth. Left-click for **Make room**, Alt-left-click for **Bank Plan**, or right-click for settings.

Broker Steward brings your existing position over automatically. If a slot in another display is empty after updating, select the new name above.

- **Ellesmere UI** — In **Data Bars**, add a **Broker Plugin** and choose **Bag Steward**.
- **Daylight** — In **Info Panel**, choose **Bag Steward** for a **Data Texts** slot.
- **Standalone bars** — Try [Broker Steward](https://github.com/bhuddleston42/BrokerWarden), Titan Panel, or Bazooka.

## UI support

The review window uses your **Daylight** bag skin and accent color. With the standard **Blizzard UI**, it uses its own window. You can see action badges directly on stacks in **Daylight** and **Baganator**.

The **Profiles** window automatically matches **Daylight**, **Ellesmere UI** or **ForeverForge UI**. With the standard **Blizzard UI**, it uses Blizzard controls.

## Player reference

### Setup and controls

Open settings from the broker, the **…** menu in the bag review, or `/bstew options`. Settings include the optional Ctrl+D binding for **Make room**, automatic opening at vendors and the auction house, the minimap button, and confirmations for selling or dropping a stack.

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

At a merchant, use **Sell stack** on the item you want to sell. Ctrl-click uses your sell confirmation setting. Ctrl-Shift-click sells the selected stack immediately. At the auction house, **Search AH** starts an exact-name search when Auctionator is available. An enchanter can choose **Disenchant item…** to review a specific piece of gear before casting. Bag Steward rechecks the stack when you act. Overriding a Keep to drop that stack requires confirmation.

With Alt Steward, the gear and spare-bag checks compare transferable items with eligible characters on the same realm and faction. A bag recommendation shows the slot gain. Use the right-click keep-here option to take an upgrade out of outgoing mail. With Mail Steward you can review the named recipient at the mailbox before sending.

### Quest and supply reserves

Bag Steward can reserve ordinary materials for active quests and upcoming item objectives in your loaded RestedXP or Zygor guide. The same requirement reported by two sources counts once. If a stack holds both required and spare items, split the excess before selling. **Quest leftovers** shows the quest evidence behind a recommendation. Completing a quest can release its reserve while another active quest still needs the same item.

With ItemTree, Practical also compares carried supplies such as food, water, and restoration potions. The strength and quantity you actually have matter. Your last usable stack can still earn a **K**. Profession tools and explicit keeps have their own protections. You can also choose ItemTree’s own verdicts or **Bag Steward appraisal** in settings.

### Bank space and partial stacks

Bank Plan uses recorded professions, known recipes, inventory, and Forever training data. It can look past a current profession skill cap. Select a stack to see the training steps, materials already owned, replacement prices when available, and the quantities to reserve or sell. **Free bank slots** lets you plan toward a free-slot goal. **Minimum to bank for this item** sets a personal reserve. The plan identifies older or missing records and labels the last bank visit when you’re using a saved snapshot.

### Baganator

Bag Steward supplies a corner widget for matching stacks in your bags and, when Bank Plan has a bank record, your bank. It starts in the top-left corner. Use Baganator’s widget settings to move it or turn off Bag Steward’s route letters in Bag Steward settings. The widget displays advice. Baganator’s junk provider is a separate choice.

### Pricing in Bag Steward appraisal

These estimates apply to the built-in financial appraisal, including when Practical runs without ItemTree. The review shows values for the whole stack.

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
