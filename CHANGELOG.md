# Tradewinds

What changed for players, newest first. The full guide is at
[github.com/WolffM/hadoku-tradewinds](https://github.com/WolffM/hadoku-tradewinds/blob/main/docs/guide/features.md).

## v3.15.0

- **Advance** has a **Then** column: what to do with each step's crafts, **AH**,
  **Disenchant** or **Vendor**, the best of the ways ticked beside To. When the plan makes
  more than the house sells in a week, it says where the rest go ("AH, rest DE").

## v3.14.0

- **Shift-click** any row to link it in chat: an item on every tab, and on Power-up's
  Enchants page an enchant or tinker links its spell, so others can hover it to see what it
  does. With no chat box open, one opens with the link in it. An item the game has not
  loaded yet links on the second click.

## v3.13.0

- **Power-up**'s Enchants page holds every lasting enhancement for gear, not only enchants:
  Engineering's belt tinkers, and the items you use on gear, such as armor kits, scopes,
  shield spikes, the Iron Counterweight and Mithril Spurs, each at its own price. A **From**
  column says Enchanting, Engineering or Item. Scopes are under Ranged, and an armor kit
  shows under each slot it fits: chest, legs, hands and feet.

## v3.12.1

- **Power-up**'s Enchants page lists every enchant, not three a slot: procs such as
  Crusader and Fiery Weapon, resistances, gathering skill and speed too, each with the
  game's own words for what it does. A dropdown shows one slot, or all, and the search
  finds an effect as well as a name ("crusader", "resistance"). The most power for your role
  comes first; what Tradewinds cannot weigh follows, by name. An enchant whose reagent
  nobody lists stays, its cost a dash.

## v3.12.0

- **Power-up** has a third page, **Enchants** (`/tw enchants`): what Enchanting puts on
  gear for its stats, with the slot, the power for your role, the power per gold of the
  reagents, what the reagents cost in your faction's house (or from a vendor, if cheaper)
  and that against their usual price. Only the best of each keeps three a slot; Options has
  **Only what your characters know**, learned from their profession window. Right-click a
  row to put its reagents on the shopping list. Enchants that only proc (Crusader) or give
  resistances are left out.
- Consumables has a **Stacks** column: an icon for each buff of which only the strongest
  counts, class buffs among them (a Greater Intellect elixir does nothing under Arcane
  Intellect). It shows only where something clashes: food, flasks and ranks of one kind are
  left alone, and a potion stacks with an elixir. Picking one kind lists 18 of it, not 6.
- **History**'s Trades no longer charges what you gather for what you bought before. What
  your characters were seen without for a minute (handed in, drunk, traded) is noted as
  Used, so what comes in after it is own stock at no cost. Mail to your own characters
  counts as held until it is opened.

## v3.11.0

- **Power-up**'s Consumables page has a **Lasts** column: how long each lasts, Perm. for
  an enchant that stays. Click it to sort.
- **Full scan** no longer sits on "Scanning..." for good. The button counts the seconds,
  then how much is read, and a click on it stops the scan. If the server does not answer
  in 20 seconds it is asked again; after a minute the scan stops, and you can try again
  at once instead of waiting 15 minutes. An answer that comes late while the auction
  house is still open is still read. Reading stops after a minute and a half, and an
  error stops the scan with a message instead of leaving it stuck.

## v3.10.0

- **Settings**' switches show what is on. Under Options > AddOns they all read off the
  first time the page opened.
- **Power-up**'s Consumables page is one list, the most power per gold first, with room
  for long names and what each gives. A dropdown shows one kind: Food, Elixir, Potion,
  Enhancement (armor kits, scopes, stones, oils) or Misc (scrolls and the rest). It has
  no Shopping list button: right-click a row to put it on the list. Armor, health and other staying-alive stats count only for a Tank, so a caster
  is no longer offered cheap elixirs of armor, and a caster's school damage counts only
  for a class that casts it (no fire for a druid), on Gear too.
- Fewer tabs: **Disenchant**, **Writs**, **Crates** and the new Gamble page share one tab,
  **More**, shown from the start. The Settings page is in parts under headings, its tab
  switches two a row, and scrolls where it is too short.
- A new page under More, **Gamble** (`/tw gamble`): turn-ins you can make again and again for a box of
  this and that, such as Morrowgrain in Darnassus. Each shows what it takes at auction
  against what the box holds on average, the chance a box pays for itself, its dearest
  find, where to hand it in and the quest to do first. Gear in a box counts at what a vendor
  pays, the rest at auction. The boxes are as classic had them.
- **Gathering** counts herbs as the December 17 hotfix left them: twice the herbs a node,
  and a Black Lotus 2% of the time from high-level herbs. Herbs your loops gathered before
  it price a node as it gives now. Loops now also price Arthas' Tears and Khadgar's Whisker
  nodes, whose names did not match the game's.
- **Speculation** opens on a new tab, **Signals**: only what to act on now. **Sell** is
  what you hold that is at twice its usual price or more, **Listed** the same with all of it
  up already, and **Buy?** a crafting material selling 100 a day or more that is running out of stock at
  its usual price, has spiked before and is cheap to keep listed. **Stock** shows how much is
  listed against usual. It needs prices under three hours old.

## v3.9.0

- **Cancelling**: clicking **Cancel undercut** quickly no longer leaves the page stuck. A
  cancelled auction leaves the list at once, the house is not asked for the whole list
  after each one, and a cancel that gets no answer is let go after five seconds.
- **Power-up › Consumables** is laid out as Gear is: **Best for each stat** on the left,
  up to four a stat, and **Most efficient** on the right, the most power per gold first.
  The four lists by kind are gone; the kind is a column now.
- **Power-up** has a second level box, before the cap: the least level an item may need,
  so 30 to 39 leaves out what a lower character would use. It holds on Gear too.
- **Shopping**: buying several auctions of gear or other single items no longer waits for
  the house between clicks. The game asks a click for each auction, so the button now
  reads "Buyout 1 of 12" instead of "Buyout (12)", and the next is ready at once.
- **Gathering** knows that most nodes come back somewhere else in their pool, not where
  they were taken: a tight loop of a few rich spots no longer counts them as back every
  lap. It also counts the nodes you pass within 100 yards of the way, shown as small dots.
  A route through most of a zone is worth more than before, a loop of four or five spots
  in a wide pool much less.
- **Gathering**'s fishing rows mark the waters that have a catch of their own (a coast, a
  river, a lake), price each, and put the waypoint on the best one your skill can fish.

## v3.8.0

- **Speculation** also lists reagents that keep spiking though no craft that sells pays
  for them: Black Vitriol, which goes only into stones alchemists keep, and Frostsaber
  Leather were missing. A reagent that spiked on two days or more this month and sells 10
  a day is listed with Room empty and its Peak filled in; its tooltip says it is there by
  its spikes. With Only big volume ticked it must sell 100 a day itself.

## v3.7.1

- **Gathering**: a route no longer shrinks to a single spot when the zone's richest spot
  stands on ground with no way off it (Alterac Mountains' herbs, and ore in four other
  zones). It starts among the spots that have ways between them.
- **Selling** goes to the row under the one you posted, however the list is sorted: it
  could skip a row when prices seen since had moved the posted item's place.

## v3.7.0

- **Selling**'s Profit counts what you hold past what you bought or crafted as own stock,
  free and posted first: units that came some other way no longer show the cost of the
  ones you bought.
- **History** has a **Merge** box at the top: an item's rows as one, with units and money
  added up and prices averaged, so sales at several prices read as one line.
- **Shopping** lists auctions at one price in the order they are bought, so a click marks
  the rows down to it and no others; before, the marks fell among rows of the same price.
- **Gathering** counts the foes standing by each node: a spot in a crowd costs fighting
  time, more of it the closer your level is to theirs, so routes lean to quieter spots.
- **Gathering**'s My level & skill goes by the foes round each spot: a herb or vein counts
  only where they are four levels or more under you, so a zone's hard corners stay off the
  route, and a zone you can barely enter shows little.
- **Power-up** no longer overrates critical strike, hit, dodge, parry and block on gear:
  each point of rating counted as a whole percent (14 critical strike scored 140 for a
  strength fighter; it is 1%, and scores 10). A row's tooltip shows them in percent.
- **Power-up**: shorter column names leave the item names room. Upgrade is **Gain**,
  Upgrade/1g and Power/1g are **Per 1g**, vs usual is **Usual**.
- **Crafting**: Fishing lists Seasonal Fish Steaks, made by using a Chef's Knife on a Raw
  Winter Squid or a Raw Summer Bass, with the knife where a recipe item would be. One fish
  for one steak is a guess: tell us if yours gave more.
- **Gathering** routes follow the game's own terrain: legs go round mountains and deep
  water instead of through them, and are drawn that way. Nodes in caves and mines (most
  Ghost Mushrooms, many veins) no longer count in a route or its hour; the tooltip says
  how many a zone has.
- **Gathering**: click the map to put the waypoint on the stop nearest your click (a row's
  click still takes its richest); the stop it is on shows white, and a row that can take
  no waypoint says why.
- **Gathering**'s columns are named shorter (**Gold/h**, **Usual**, **Yours/h**) so the zone's
  name has room. **Yours/h** sits beside Gold/h as the same kind of figure; its tooltip
  has what your loops gathered there, its gold and the minutes.

## v3.6.0

- **Selling** finds what is up for gear: it asked the house under the wrong key, and stayed on
  "Searching...". Shopping and Selling also ask for an item's auctions by buyout, as the game's
  own tabs do, and a name search no longer waits without end for the server.
- **Gathering**: the map shows the whole zone, explored or not; routes keep to one loop of
  spots near each other and no longer cross mountains or sea; each zone has its icon; and
  My level & skill keeps to zones your level is for (Winterspring no longer shows at 44).
  The map is larger; Skill, Per node and Best moved into a row's tooltip. A route fills
  with the spots nearest it before a richer one far off.
- **Disenchant line in item tooltips**, off until you switch it on under Options > AddOns:
  gear shows what disenchanting it gives, right under its Auction price, and how much more
  or less that is than selling it. With Auctionator it replaces Auctionator's own Disenchant line.
- **Trades** has a **Price** column: what a unit sold for, what it is listed at, or today's
  price for what you hold.
- A lost deposit is no longer charged whole to the next sale. Each sale takes the share its
  units are of the listing that lost it; the rest waits for the other units, or goes on what
  you still hold.
- **Gathering**, a new tab (`/tw gather`): where herbs, ore, skins and fish pay best by the
  hour at today's prices, with a vs-usual column for what is squeezed now. Its map draws a
  route through the zone's richest spots; the arrows flip through the five best, and a click
  on a row sets your waypoint there. **My level & skill** keeps to what your character can
  gather. **Start loop** notes what you gather until you stop it, for your own gold an hour
  and for the Scarce materials your nodes really give. Luremaster's extra fish count.
- **New installs** start with settings that suit trading better: prices at the lowest buyout,
  what a buyer pays now, in place of the market value; the minimap button shown; Blackwater
  keeping to items that sell at least once a day; Speculation listing any reagent crafters can
  pay more for, not only those with room to double; and Advance crafting with your own mats.
  Settings you have already chosen stay as they are.
- **Advance**: the three ways of counting back what crafts make are ticks beside To now,
  **Auction**, **Vendor** and **Disenchant**, in place of Options. **Use holdings**,
  **Your mats** and **Shop all** moved to a row at the bottom, and Your mats waits for Use
  holdings to be ticked.
- **Advance** keeps a step on one line where your own mats run out within it, in place of
  splitting it in two.
- **Crafting**: a new **Safe margin** column, in place of Past profit, shows the margin if a craft
  sells at its usual price instead of today's higher one, with its reagents bought now. A craft
  whose price is up today, made from reagents bought at today's prices, may not sell that high
  by the time it is listed. Point at a row to see the reagents and the sale against their usual
  prices.

## v3.5.5

- The game's addon list files Tradewinds under **Auctions**, beside Auctionator, instead of
  Professions.

## v3.5.4

- **Selling** no longer says "Searching..." for good when nobody has the item up: it asks the
  house anyway after a few seconds, and gives up after half a minute.

## v3.5.3

- **Power-up › Gear** is two lists side by side: **Best upgrade**, the strongest piece for
  each slot, and **Most efficient**, what adds the most for its price. A new Upgrade/1g
  column shows how much each piece adds per gold.
- **Power-up › Consumables** shows six of each kind, up from three, and no two that give the
  same stats: of two Strength elixirs, only the one with more per gold.
- **Writs**: the Reputation and Profit tabs no longer sit on top of Writs and Crates.
- **Writs**: Done works. A writ is marked done when you turn it in, and Alt-right-click marks
  one you did before. The gold a quest pays counts only once you have seen it, in its quest
  window or at turn-in; until then Profit shows nothing and Per 1k rep is the cost before gold.

## v3.5.2

- **Holdings** says what your characters are worth at the bottom: their gold and the
  account bank's, what they hold priced as History prices it, and what they have up for
  auction. Each character's gold counts once you log it in.
- **Shopping**: click a listing to buy it and every cheaper one. The quantity becomes
  all the units from the cheapest down to the one clicked, so a click further down the
  list takes more. This replaces clicking an auction to buy that one alone.

## v3.5.1

- **Settings** has a switch for every tab under the window: switch off the ones you
  do not use. Asking for one by name (`/tw bank`, `/tw history`, ...) brings it back.

## v3.5.0

- **Settings tab**: the last tab under the window (`/tw settings`) shows what the
  Options › AddOns page does, its switches included, without leaving the window.
- **Twink** is now **Power-up**, with two pages at its top: **Gear**, the gear as
  before (`/tw gear`), and **Consumables** (`/tw consumables`), the food, elixirs,
  flasks, scrolls, potions, stones, oils and armor kits up for sale, ranked by the
  power they give your role for each gold. They come in four lists: Food,
  Enhancement, Elixir (30 minutes or more) and Potion, each with Power/1g beside
  Power and a **vs usual** column, green when an item is cheaper than usual. An hour
  of a buff counts against its price; a potion for one fight counts once. The class,
  level, search and Options above them hold on both pages.
- **Power-up** prices in your faction's auction house only: the Blackwater, Where,
  Listed, Sold and Req columns are gone. Gear shows Upgrade without Score, held
  against nothing worn when shopping for another class. A role **Any** counts each
  item for the role it suits best.
- **Speculation**: **Held**, what your characters hold of an item, is now the first
  column on all three tabs.
- **Speculation**: a **Level** column on the Volume tab, the levels a reagent is
  mostly found at (1, 20, 30, 40, 50 or 60 and up), for telling what few players farm.
- **Selling**: once all of an item is posted, the item chosen next is the one after it
  as the list is sorted now; it could jump to another row when prices had changed.
- **Speculation**: Can pay is gone (Room says the same), and Deposit moves to the
  Price tab beside **Dep/1g**, a day's deposit for each gold a unit would make.
- An item clicked on one tab stays chosen on the others: open another tab and its
  row is chosen there and scrolled to.
- **Writs** counts the gold a writ's quest pays back. A **Profit** tab beside
  **Reputation** shows what each writ makes, and the cost per 1000 reputation is
  now what is left after the gold. The gold is what the quest window showed once
  you have seen it, else the most the patch notes give, in grey.
- **Shopping**: a quantity over what is up comes down to what can be bought, in
  place of "Too few up".
- **Speculation**'s tabs fit the window: the item column no longer takes the room of
  the other tabs' columns, none is cut off on the right, and none is stretched: a
  tab with few columns leaves room on the right.
- **The profession window** shows, under a recipe's reagents, what one craft costs
  and what it makes after the cut against what it usually makes, and a **Search** button that puts its reagents on
  the shopping list, for as many crafts as the count beside Create All. Only without
  Auctionator, which has its own.
- **Speculation** splits its columns into tabs at the top: Price, Volume and
  Yours. Price adds the weekly price trend, Volume the units listed now, and
  Yours what you have bought and sold of it here before and what that made.
- **Speculation** has Supply/wk: units listed on an average day of the last week
  against the week before, red when more are listed. Room now sits beside Peak.
  Supply/wk needs the price updater's next daily history, within six hours.
- **History**'s summary drops a way of trading you have not used in two weeks.
  Tick Keep every way of trading under Options > AddOns to keep them all.
- **Crafting** has Past sold and Past profit: how many of a recipe's product you
  crafted and sold, and what they made. They appear once one of your crafts has
  sold, and can be switched off under Columns.
- **History** notes an item you destroy as **Deleted**, a sale for nothing: what
  it cost counts as a loss in the way it was had, crafting, a flip or leveling.
- **Selling**'s table has **Total Deposit**: what the item's expired and
  cancelled listings have lost since you last sold all of it. The usual price
  and yours against it share a line; Cost is gone, as Profit takes it off
  already.
- **Shopping**, **Selling** and **Cancelling** no longer leave the game's Buy
  tab looking chosen beside them, and a click on Buy from them works again.

## v3.4.3

- **Selling**: after a post the quantity is what is left in your bags, without
  clicking the item again.
- **Blackwater**'s row tooltip is short: how many are cheap enough, the total,
  and the usual price, each on one line.

## v3.4.2

- **History** files something you bought and then used, drank, equipped or put
  in a crate under Own stock, at what it cost, not under Speculation or
  Blackwater: it was never a trade.

## v3.4.1

- **Advance** plans with the recipes you know and a trainer's, no longer ones you
  would have to buy a recipe item for; tick Buy recipe items under its Options
  for those.

## v3.4.0

- **Selling** moves on to the next item in the list once all of one is posted,
  not back to the top.
- **Shopping** takes a quantity for anything sold by the auction, not only for
  commodities: the cheapest auctions holding it are marked, and each click of
  Buyout buys the next of them.
- **History** keeps profession leveling apart: crafts that raised a skill, what
  they made and what disenchanting it gave sum up as Profession leveling, not
  as crafting for profit. Herbalism, fishing and skinning are left out. Untick
  Profession leveling under Options > AddOns to count them as before, and to
  hide the Advance page.
- **History**'s table under the list shows only the ways of trading you have
  used.
- **Advance** plans buy the tools a recipe needs, such as an Arclight Spanner,
  once, unless one of your characters already has it.
- The price updater is optional: the window no longer asks you to get it, and
  shows Umbral Market's credit only with the prices it fetched. The prices that
  come with a release are credited under Options > AddOns.
- **History**: what you hold and have up for auction now says Listed instead
  of Holding.
- **Advance** can count back what your crafts make: under Options, tick sold at
  the auction house, disenchanted or sold to a vendor, and each craft costs its
  reagents less what it brings back. The auction house is counted on for no
  more than a week of what it sells; the bottom line says what you spend and
  what comes back. Shop all no longer asks you to buy what an earlier step
  makes.
- **Advance** reads your trainers: open a profession's trainer once and the plan
  uses the skill each of its recipes really needs and its fee, and no longer
  sends you for a recipe that trainer does not teach.
- **Shopping** and **Selling** no longer stay on "Searching..." when the auction
  house drops a search: they wait until it takes one, ask again when no answer
  comes, and say so if none ever does.
- The auction house window can be dragged by MoveAny or BlizzMove on the
  Shopping, Selling and Cancelling tabs too.

## v3.3.0

- **Crafting** has two pages, chosen at its top: **Profit**, the recipe list as
  before, and **Advance**, new, or `/tw advance`: the cheapest way to raise a
  profession from your skill to the one you choose, at today's prices. It lists
  which recipe to make at each step, how many crafts, the chance of a point, and
  what it costs, buying a recipe item only where that pays, and how the
  reagents stand against their usual prices, so you can tell a dear time to
  level from a cheap one. The recipes that come with a profession count from
  skill 1. **Use holdings** crafts with your characters' own mats where that
  beats selling them, and leaves them off the shopping list; a Yours column
  says how many each step uses, and a step splits where they run out. **Your
  mats** lists the ones the plan uses and which bag, bank or character has them;
  an option keeps it to the character you are on. Right-click a step, or click Shop all, to put what it needs on the
  shopping list.
- **Shopping, Selling and Cancelling tabs** at the auction house sit side by
  side after the game's own, a little apart as its tabs are, each as wide as
  its name, instead of stacked on one another.
- **Cancelling:** Check prices sits at the bottom beside Cancel undercut and
  Cancel, with its progress to its left.
- **Selling:** what is up for an item shows again: the page asks the house as
  the game's own sell frame does, where it found nothing for goods such as
  Bruiseweed, and says "Searching..." until the answer comes. It lists one row
  a price, with a Yours column saying whether any of it is yours. Beside the price, a
  table: deposit and total price, as the game's Sell tab words them, what the
  units cost where History knows it, profit, the usual price, and yours against
  it. Unit Price, Quantity and Duration are named as the game names them.
- **Selling:** clicking an item sets the price under the cheapest listing found
  once the house answers; the usual price it showed meanwhile no longer stuck
  as if typed. Max is off when the quantity is already all you can post.
- **Item tooltips:** Tradewinds' line reads "Auction".
- **Updater:** counting a full scan of yours no longer writes houses none of your
  characters use into the price file, with their items unnamed.
- **Shopping** is laid out as Selling is: your list on the left, and what is up
  for the item chosen in it on the right, the biggest table on the page, with
  the item, each price, units, whether it is yours, and total. A search box at the top
  finds any name, its items listed on the left to choose from. Under the
  listings, on the row of the list's Add box, set the quantity and its unit and
  total price show before the Buy button, and the listings it buys from are
  marked: one click buys, unless the price rose meanwhile.

## v3.2.1

- **Holdings:** Price is the market value, the average of the cheapest 15% of
  units listed, and its header now says so. Point at a row for the cheapest
  unit and the median beside it: when few units are cheap, dearer listings
  count into the market value and lift it well above the cheapest.

## v3.2.0

- **Right-click a reagent in a recipe's breakdown** (Crafting tab) to put it on
  the shopping list, as many as one craft takes. Right-click the recipe item
  there to shop for the recipe itself.
- **Your own prices are gone.** Right-click in the breakdown no longer sets a
  price of your own for a reagent; reagents are costed at the auction house, a
  vendor or by crafting them.

## v3.1.0

- **Shopping, Selling and Cancelling at the auction house, without Auctionator.**
  Three new tabs after Auctions. Shopping keeps lists of what to buy, searches
  them and buys from the cheapest listings, with each item's usual price beside
  it. Selling lists what your bags can sell, prices it a copper under the
  cheapest listing and posts it. Cancelling lists your auctions, checks which
  have been undercut, and takes them down one click each. With Auctionator
  installed they stay hidden and Auctionator's own tabs serve.
- **Right-click shopping works without Auctionator.** Right-click a row to put it
  on Tradewinds' own shopping list; at the auction house it opens Shopping and
  searches it. Right-click always shops, on every tab, Holdings and History
  included; it no longer gives the item's Umbral Market page, and its switch
  under Options is gone.
- **Minimap button.** Tick "Show a minimap button" under Options › AddOns ›
  Tradewinds, or type `/tw minimap`. Click it to open or close the window,
  right-click for the options, drag it to move it round the minimap.
  Tradewinds is also in the minimap's list of addons, with or without the button.
- **The price updater no longer runs in the background.** It fetches when you
  run it: on Windows, open **Tradewinds prices** from the Start menu (download
  TradewindsUpdater.exe again and double-click it once to get it); on Linux, run
  the install line again. To have it fetch on its own, tick **Fetch prices on
  its own while WoW: Forever runs** in its window, or add `--auto` to the Linux
  line: it then fetches only while the game is open. Set up to fetch on its own
  before? Run the new updater once (on Windows, double-click the new download)
  and it keeps doing so, now only while the game runs.
- **The Blackwater tab starts on buying at Blackwater**, selling in your
  faction's house. The dropdown at its top still turns it round, or shows
  whichever way earns more.
- **Your full scans count into Sold per day.** Each full scan notes how many of
  every item are listed, and the updater counts what left between it and the
  hourly scans around it, catching sales that a single hourly count misses.
  Scans reach the updater when you `/reload` or log out. Hover Sold/day to see
  how many of yours are counted.
- **Get the updater** at the bottom of the window can be clicked: it says what
  to do and gives the install page's address to copy. Prices over three hours
  old say **Update prices**, clicked the same way.

## v3.0.0

- **New tab order:** Holdings, History, Crafting, Blackwater, Speculation,
  Disenchant. **Writs & Crates** (now one tab, with Writs and Crates at its top)
  and **Twink** are off until you tick them under Options › AddOns › Tradewinds,
  or type `/tw writs`, `/tw crates` or `/tw twink`.
- **Roomier lists.** Money shows in its largest coin to one decimal (12.3g,
  45.6s, 78c), and the room goes to item names. Column headers fit their label
  and sort arrow.
- **Crafting:** the reagent breakdown opens only when you click a recipe, and a
  second click closes it. The columns now run money first, then Yours,
  Sold/listed, Sold/day and Listed, with Skill and Station last.
- **Blackwater:** one Profit column, the profit on every unit worth carrying,
  with what each unit earns in the row's tooltip. Sold and Listed became one
  Sold/listed ratio per house, coloured like Crafting's.
- **History:** click a way of trading in the table under the list (Crafting,
  Blackwater flip and so on) to list it alone; click again for all. Own stock,
  what you gathered or looted, has its own row, with its sales as gain less the
  deposits and postage lost on it. Tooltips break a trade's profit down by kind.
  The bottom line adds Listed, what your listings up would bring.
- **Holdings:** lost deposits fold into Gain, with the amount in the tooltip.
- **Shopping lists:** at the auction house, a right-click opens Auctionator's
  Shopping tab and searches the list straight away.
- **Prices:** after a full scan, yours or Auctionator's, the bottom line gives
  the scan's time. The line is shorter and never runs under the credit.

## v2.5.0

- **Full scan.** A **Full scan** button under the auction house, or `/tw scan`,
  prices every item of the house you are at in one go, the way the hourly scans
  do, and every tab uses it at once. What it finds none of leaves the lists. The
  server allows one full scan every 15 minutes, Auctionator's included.
- **Deposits.** Profits no longer count the deposit: the auction house gives it
  back when the item sells. A deposit lost to an expired or cancelled listing is
  now its own Lost column in Trades and Holdings, taken off the profit.
- **History.** A returned or sold auction settles the listing it came from, not
  the oldest one open. Selling to a vendor and stocking a Waylaid Crate are
  noted, so their goods no longer cost later sales.
- **Speculation** is now about buying low and waiting for a spike: it opens
  sorted by Peak, what a reagent's spikes bring, with Held, Yours, vs usual and
  Spikes beside it. The wave moved under Options.
- **Holdings** opens sorted by how far above its usual price each item sells
  today; the Extra column is gone.
- Shorter tooltips that add only what the row does not show.

## v2.4.0

- **One step to install.** On Windows, `TradewindsUpdater.exe` now installs the
  addon as well as fresh prices, and updates the addon when you run it again. On
  Linux, one command does the same:
  `curl -fsSL https://github.com/WolffM/hadoku-tradewinds/releases/latest/download/tradewinds-install.py | python3 -`

## v2.3.0

- **Windows:** `TradewindsUpdater.exe`, on the release page, keeps prices
  fresh. Run it once and it checks every five minutes while you are logged in.
  It needs no Python and no admin rights; run it again to remove it.
- **Prices seen at the auction house**, from your searches and from
  Auctionator's scans, now price every tab, not only tooltips. One Auctionator
  full scan makes the prices the addon shipped with current.
- **Speculation tab:** cheap reagents of dear goods, how far their price could
  rise and how much of them is used.
- **Writs tab:** each Craftsman's Writ beside the price of the item that fills
  it, and what that comes to for a thousand reputation.
- **Crates tab:** the cheapest fill of each Waylaid Crate, and its cost per
  Merchant's Favor.
- **Disenchant tab:** gear in either auction house or your banks against what
  disenchanting it should give.
- **Twink tab:** the best gear and consumables for sale for a class held at a
  level cap.
- **Item tooltips** show the auction price against the usual one. With
  Auctionator, this takes the place of its Auction line.
- **Buy Now** warns before you buy a stack at twice its usual price or more,
  or well above what crafting it costs you.
- **Auctionator:** right-click a row to put it on a Tradewinds shopping list.
  Without Auctionator, its switch in Options is hidden and right-click gives
  the item's Umbral Market page.
- **Crafting:** the station a recipe is made at, a filter for where a recipe
  is learned, and a Yours column with what your characters have listed.
- **Blackwater:** total profit across the units listed, and mail postage
  counted in each flip.
- **Holdings:** what held items cost you, the gain from selling them now, and
  each item's price week by week.
- **History:** a breakdown by way of trading, and disenchants noted with the
  gear's cost carried to the materials.
- The bottom line says when the next scan is late.
- Shorter tips and messages throughout.

## v2.2.0

- Renamed from CraftMargin to Tradewinds. The window opens with `/tw`.
- The price updater asks again after a gateway error.

## v2.1.0

- First release: the **Crafting**, **Blackwater**, **Holdings** and
  **History** tabs.
- An Options › AddOns page that opens the window and credits the data.
- The zip carries the prices of every auction house as they were when it was
  built.
