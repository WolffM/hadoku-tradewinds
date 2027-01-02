# Tradewinds (hadoku-tradewinds)

A World of Warcraft: Forever addon that shows which trades are worth making
(crafting, carrying goods between a faction's auction house and Blackwater,
selling from the bank) and what they earned, plus the updater that feeds it prices from outside the game. What it does for a player is
in [docs/guide/features.md](docs/guide/features.md); how the parts fit is in
[docs/guide/contributing.md](docs/guide/contributing.md). This file is what an
agent needs that those do not say.

## Layout

| Path                        | What it is                                                                 |
| --------------------------- | -------------------------------------------------------------------------- |
| `Tradewinds/`              | The addon, exactly as it sits in the game's `Interface/AddOns`             |
| `Tradewinds/Data/`         | Not in the repo: written into the installed copy by the updater            |
| `tools/update_prices.py`    | The updater: fetches houses, counts sales, writes `Data/*.lua`             |
| `tools/build_sources.py`    | Rebuilds `tools/recipe_sources.lua` from AllTheThings and wago.tools       |
| `tools/install.sh`          | Copies the addon into the game, runs the updater, manages the systemd timer (the developer's, always on) |
| `tools/windows_updater.py`  | `TradewindsUpdater.exe`: installs the addon, fetches on demand; optionally a watcher that fetches while the game runs |
| `tools/tradewinds_install.py` | Installs the newest release; the exe's install, and the Linux one-line install (`curl … \| python3 -`) |
| `tests/`                    | Lua 5.1 tests behind a stand-in for the game's API, and Python unit tests  |

## Rules that are easy to break

- **The profession window's line and Search button stand in for Auctionator's, and
  only without it** (`Professions.lua`). A frame of Tradewinds' own, a child of
  `ProfessionsFrame.CraftingPage.SchematicForm`, made on `TRADE_SKILL_SHOW`, placed
  under the form's `Reagents` (or `OptionalReagents` when shown), as Auctionator 358
  places its own on Forever, and refreshed by `hooksecurefunc` on the form's `Init`.
  The recipe is the form's `GetRecipeInfo().recipeID`, a spell, read through
  `Market:RecipeOfSpell`. Checked against the client's interface code and the stub
  only, not yet seen in the game.
- **A writ's gold counts only once seen** (`Writs.lua`); the hotfix notes' "up to" is in the
  tooltip only, as the user found it misleading on 2026-12-14. `Writs:NoteQuestReward` reads
  `GetQuestID` and `GetRewardMoney` on `QUEST_DETAIL` and `QUEST_COMPLETE`, as the client's
  `QuestInfo.lua` shows the reward, and `Writs:NoteTurnedIn` the gold `QUEST_TURNED_IN` gives,
  into `TradewindsDB.writGold` per quest, account-wide. Unseen in the game: that a writ's
  quest window gives its quest id there, and whether the gold differs by level.
- **A writ is done when Tradewinds saw it turned in, was told so by hand, or the game flags
  it** (`Writs.lua`, `TradewindsCharDB.writsDone`). On 2026-12-14 the user had done writs that
  `C_QuestLog.IsQuestFlaggedCompleted` did not report, though the 150 writ quests matched
  `ItemSparse.StartQuestID`: likely kept as repeatable quests, unverified. Alt-right-click marks
  one by hand (ctrl-right-click shops, as on every page).
- **Holdings' Worth counts gold the game gave at its last look** (`Holdings:Worth`).
  `GetMoney` on `PLAYER_ENTERING_WORLD` and `PLAYER_MONEY` into each character's record,
  and `C_Bank.FetchDepositedMoney` (as the client's `MoneyFrame.lua` reads the account
  bank's) on `ACCOUNT_MONEY` into `TradewindsDB.holdings.accountMoney`, beside the
  account bank's `{ items, seen }`, which other tabs read as only what it holds. Unseen in
  the game: that the account bank's gold reads away from the bank.
- **Verify every template and API against the client's own source before using
  it.** Forever is interface 16001, build 1.60.1, game type "camelot": the
  retail (Mainline) UI code with a classic ruleset. Its FrameXML is the
  `forever` branch of `github.com/Gethe/wow-ui-source`. Clone it and grep; a
  template that exists in retail or in Classic may not exist here, and the tests
  cannot tell, because `tests/wow_stub.lua` accepts any template name.
- **The stub checks logic, not looks.** Nothing in this repo can show how the
  window draws. Say so when reporting a UI change; never claim a layout works.
- **Touch the game's own frames only with `hooksecurefunc` and `HookScript`.**
  Replacing a method or writing a field of a Blizzard frame taints it, and the
  auction house's purchase code then stops working. `Tooltip.lua` anchors a
  frame of its own to the Buy Now dialog instead of writing into it. The one
  other touch is the game's own `PanelTemplates_DeselectTab` and
  `PanelTemplates_UpdateTabs` on its auction house tabs (`Auction.lua`): they
  call the tab's widget methods and write no field.
- **Umbral Market's terms are part of the design.** One whole-house request per
  house per hourly scan, never a loop over `/item/{id}` or `/history/{id}`; a
  User-Agent that names the tool; the "Data by Umbral Market" credit visible in
  the window while the updater's prices are loaded (`ns.ShowsCredit`); no price
  data committed to the repo. With the prices a release shipped the credit is in
  Options > AddOns and the TOC notes only, and the window does not point at the
  updater: the user chose this on 2026-12-12, to make the updater optional. A handful of per-item calls
  to investigate something is fine; a feature built on them is not.
- **The addon cannot reach the web.** Anything it needs from outside arrives as
  a Lua file in `Data/`, read at login and on `/reload`.
- **Sold per day is an estimate with a stated basis.** It is counted per house
  from units leaving between two scans in a row, times TSM's regional sale rate,
  and leans on the regional figure until a house has been watched
  (`track_sales`, `sold_per_day` in the updater). Do not present it as a sales
  count. The player's full scans count too (`add_scan`): `Scan.lua` saves each
  one's units per item in `TradewindsDB.unitScans`, and the updater places it
  among 12 hours of snapshots by when each was taken, Umbral Market's by when it
  read the house (`scanned`, not the hour's label). On 2026-12-11 units changed on
  59% of items over an hour but on 5.5% between Umbral's 14:29 read and a full
  scan at 14:30, so the read is when its units were listed. A scan splitting that
  hour counted 69,193 units leaving against 66,768. Seen in the stub and on a copy
  of the cache only; not yet with a scan saved in the game.
- **Only a listing can be bought.** `Prices.lua` also carries prices of the
  past (`past`: an item's last listing in a house, or TSM's regional average
  sale price) so the Blackwater page can compare what one house has none of.
  They stand on the selling side only and show grey. Never cost a recipe in
  one, and never offer one as a place to buy.
- **A random-suffix variant is its item plus one bonus list** (`306-12725`,
  "of the Boar"). The key is checked against the game's `ItemBonus` table; the
  item string built from it (`Market:ListingLink`) is not yet seen working in
  the game.
- **A bank is read only while it is open.** Closed, its tabs read as empty and
  a scan would wipe what was seen. `Holdings.lua` reads it between
  `BANKFRAME_OPENED` and `BANKFRAME_CLOSED`; the bank here is the tabbed one
  (`C_Bank.FetchPurchasedBankTabData`), not Classic's slots and bank bags.
- **The usual price is a median of daily market values, today left out**
  (`usual_prices`). The trend beside it is shown only when a Mann-Kendall test
  says the days agree on a direction (`steady_trend`); never show a rate for a
  price that merely differs between two dates. It comes from the house's daily history, a second
  whole-house request, asked for every six hours and not with every scan.
- **Prices seen at the auction house overlay the price file** (`ns.db.live`,
  `Market:SeenAll`): Tradewinds' own commodity searches, browses and full scan,
  and every `Auctionator.Database:SetPrice` (hooked with `hooksecurefunc` once
  the auction house opens), tagged with the house whose auctioneer is open. They
  change the rows in place, so every tab prices with them, and are kept until a
  price file newer than them. Gear keys (`g:`) are left out. Seen working only in
  the stub: how long a full scan's 10,000 or so calls take with the hook is not
  yet seen.
- **Selling asks what is up as the game's sell frame does** (`QueryItem` in
  `Blizzard_AuctionHouseFrame.lua`): `SendSearchQuery` for anything but gear,
  `SendSellSearchQuery` only for equipment, neither with the owner's items apart.
  The sell search for everything found nothing up for Bruiseweed in the game on
  2026-12-12, and with the owner's items apart filled the list with your own.
- **The full scan is `C_AuctionHouse.ReplicateItems`, read as Auctionator 358
  reads it on Forever** (`Scan.lua`): indexes from 0, a buyout for the whole
  stack, a link only once the item is loaded. A price of 0 seen is "none
  listed": the row goes, since only a listing can be bought. The server's limit
  of one in 15 minutes is retail's, kept by Auctionator for Forever too
  (`TimeOfLastReplicateScan`, which counts here as well); unseen in this client.
  Seen working in the game once, at Blackwater on 2026-12-11: 982 items read within
  the minute, and of the 874 that Umbral Market's scan an hour before also priced, 839
  had the same cheapest unit and the units listed matched. Two of the rest (Basilisk
  Brain, Scroll: VOCE WELL) read 1s for as many units as Umbral's 2g and 30s: new
  listings or a misread, not yet told apart. A faction house's scan is not yet seen. On 2026-12-26 a scan
  stayed "Scanning..." past a minute where it takes under 15 seconds; the saved file had not
  been written since, so the step it stuck at is unknown. Then only the wait for the answer had
  a limit (2 minutes), and an error while reading left the scan under way until the auction
  house closed. Now every step has one (`Watch`): the ask is sent again at 20 seconds and given
  up at 60, when it no longer holds the 15 minutes and a late answer is read still; reading
  stops at 90; an error stops the scan and goes to the game's error handler (`Guard`). That a
  second ask helps, or that the server answers it, is unseen. `REPLICATE_ITEM_LIST_UPDATE` fires
  again and again once answered (the user, the same day: a read begun anew on each never ended):
  only the first is read, as Auctionator does, the rest counted in the trace. `TradewindsDB.scanTrace` keeps
  the last 40 steps: read it in the saved file when a scan sticks, and drop the trace once the
  cause is seen.
- **The auction history notes mail when it is collected, never when it is
  seen** (`History.lua`), or every visit to the mailbox would note it again.
  What was asked for out of a mail (`Attempt`) and is then gone from the inbox
  (`Reconcile`) was collected; asking alone is not, since full bags leave the
  mail as it was. The posting and mail paths are checked against the client's
  interface code and the stub only, not yet seen working in the game.
- **Deposit and cut rates are the classic ruleset's**: 5% cut (15% at
  Blackwater); deposit 5%, 20%, 60% of the vendor price for 2, 8, 24 hours, five
  times that at Blackwater. In the Alliance house the cut, the 8- and the 24-hour
  deposit match about 230 sales and 300 listings the history noted by 2026-12-10
  (the game's own `CalculateItemDeposit` and invoice `cut`). The 2-hour deposit
  and Blackwater's rates are unseen: nothing has been listed there.
- **The item tooltip's Disenchant line is opt-in** (`disenchantTooltip`, off by default; the
  user asked for it on 2026-12-14). Its sum is the Disenchant tab's (`Disenchant:Versus`),
  against a sale in the faction house or to a vendor. With Auctionator it goes inside the
  swapped `AddAuctionTip`, right under the Auction line, and a swapped `AddDisenchantTip`
  drops Auctionator's own where Tradewinds has one. Unseen in the game.
- **Disenchant results are the classic table; only its odds are untested.** The
  brackets are the game's (`ItemDisenchantLoot`; `build_sources.py` stops when
  they change); the materials and odds in `Disenchant.lua` are warcraft.wiki.gg's
  classic table. Its materials and amounts matched all 21 disenchants (five
  brackets) noted by 2026-12-10, too few to test the odds. wago.tools'
  `ItemSparse` for Forever lacks most old items, so the no-disenchant flag it gives is a list of what cannot be, never of what can;
  item level comes from Umbral Market's `ilvl`, or from the game. How History
  notes a disenchant is unverified too. The first way, spell 13262 and its target
  the gear the game locks in the bags, noted nothing in game on 2026-12-09. Now the
  spell is also known by its name (`C_Spell.GetSpellName`), and the target is the
  gear the bags hold fewer of after the cast; the materials are read from the loot
  window within 10 seconds. `TradewindsDB.disenchantTrace` keeps the last 40 steps
  of what was seen: read it in the saved file when a disenchant goes unnoted, and
  drop the trace once disenchants are seen noted.
- **A stocked Waylaid Crate is noted from its Stock Crate spell, unseen in the game.**
  The crate is the one in the bags whose `C_Item.GetItemSpell` is the spell sent; the
  goods are what of its fills the bags hold fewer of after the cast (`History.lua`). Both
  APIs are in the client's interface code; that the cast goes through
  `UNIT_SPELLCAST_SENT` with the crate still in the bags is unverified. Trades takes the
  goods off the newest lots: on 2026-12-09 thirty Truesilver Bars bought for three
  Artisan Ingots crates were charged to the transmuted bars sold after them.
- **A sale to a vendor is read off the merchant's buyback list, unseen in the game.**
  `History.lua` reads `GetNumBuybackItems`, `GetBuybackItemInfo` and `GetBuybackItemLink`
  (the client's own `MerchantFrame.lua` uses them) on `MERCHANT_SHOW`, `MERCHANT_UPDATE`
  and bag changes while the merchant is open; what is new on it was sold, what went while
  nothing came was bought back. The list as last read is saved per character and dropped
  at an initial login (`PLAYER_ENTERING_WORLD`), as the game empties it then. That the
  list is filled by `MERCHANT_SHOW`, and that its price is the whole stack's, is unverified.
- **A deleted item is a sale for nothing, unseen in the game.** `History.lua` reads the
  cursor's item (`C_Cursor.GetCursorItem`, `C_Item.GetStackCount`) on `DELETE_ITEM_CONFIRM`,
  which the client's `EventRouting.lua` answers with the delete dialog, and notes it as
  `deleted` (price 0) when `DeleteCursorItem`, hooked, is called within two minutes; only an
  item the history knows. Trades replays it as a sale, so its cost is a loss in its way.
  That every delete in this client goes through that event is unverified.
- **What the account was seen without is noted used, unseen in the game** (`Trades:CheckUsed`).
  On 2026-12-28 the user gathered 22 Un'Goro Soil and Trades charged them 45s each: the lots
  of 40 bought on 2026-12-18, of which 28 had gone unseen (handed in, likely Morrowgrain), as
  what was left of the lots was matched against what is held now. Now, 30 seconds after a bag
  read and again 30 seconds later, an item the account holds fewer of than its lots (bags,
  banks, open listings and the mailboxes as last read) gets a `used` event for the fewer of
  the two shortfalls; a craft, a disenchant or a listing is noted within that time. Mail to a
  character of the account whose mailbox was not read since is on its way, not used, for 30
  days. The soil's 28 were put in by hand, `inferred`. That `GetInboxItem` reads every mail's
  attachments without opening it is the client's `MailFrame.lua`'s, unseen here.
- **No profit counts a deposit on a sale.** The house gives it back when the auction sells:
  Crafting, Blackwater and Disenchant take only the cut off; a deposit costs only through
  the listings that expired or were cancelled, the History tab's Lost. The user chose this
  on 2026-12-11.
- **The Power-up tab's rules are classic and its weights a guess, unverified in this
  client.** Its Gear and Consumables pages, priced in the faction house only (the user, 2026-12-13), share one row of filters and Options
  (`Twink.lua`: `Twink:Filter`, `Twink:Candidates`), so a filter added there holds on both. A caster's school
  damage counts only for a class casting that school (`SCHOOLS`, `Twink:Role`), on both pages;
  on Consumables, armor, health and the other survival stats count for Tank alone
  (`SURVIVAL`): the user, 2026-12-18, "druid caster doesn't need armor potions". Who wears what is the classic proficiency table in `Twink.lua`. The
  client's `SkillRaceClassInfo` cannot confirm it: it carries retail rows (one-hand
  axes for rogues, polearms for druids, allied-race masks); the stat
  names are the client's `ITEM_MOD_*_SHORT` global strings (wago.tools `GlobalStrings`),
  but which of them `C_Item.GetItemStats` returns for Forever's items is not yet seen.
  Required level and weapon speed are read from `C_TooltipInfo` lines by the client's
  `ITEM_MIN_LEVEL`, `ITEM_MIN_SKILL` and `SPEED` strings: the user saw Fire Goggles ask level 36 in game
  where the item table and Umbral say 0; that the tooltip data carries it is unverified.
- **Consumables' Stacks column is what players report, unseen in the client's tables**
  (`Consumables.StackGroups`). Of two buffs of a stat only the strongest counts, class buffs
  among them: the user saw a Greater Intellect elixir do nothing under Arcane Intellect
  (2026-12-28), and players say the same of Spirit under Divine Spirit (forum, wowforever.be,
  the mythicsim-forever-engine's `consumes.rs`). Forever's spell tables join the elixir's
  spell (11394) to Arcane Intellect by no label or category, and classic-db's `spell_elixir`
  lets every elixir stack but flasks, so the rule is the server's own. A flask is one group,
  food one Well Fed, an enchant its piece of gear; those stack with the rest. The user, the
  same day: scrolls of Intellect, Stamina and Spirit clash with the cast buffs; a potion is
  unlikely to clash with an elixir (Greater Spellblasting Potion, Greater Arcane Elixir), so
  potions are in no stat's group. Scrolls of Strength, Agility and Protection are apart
  (`SCROLL_APART`), as `consumes.rs` has them; unseen in the game. An icon shows only where a
  group holds a class buff or another kind (`Consumables.Clashes`): the user did not want
  ranks of the same sort marked. Unverified: the other stats against class buffs (Strength of
  Earth, Mark of the Wild).
- **Power-up's Enchants are the game's tables, their cost the reagents', unseen in the game**
  (`enchants_of` in `build_sources.py`, `Enchants.lua`; the user asked on 2026-12-28).
  Enchanting's `SkillLineAbility` spells with an Enchant Item effect, their stats read as a
  consumable's enchant (`spell_reader`), the slot from `SpellEquippedItems`, the reagents from
  `SpellReagents`. Item mods 41 and 42 are healing and spell damage, 84 to 89 Forever's
  schools (holy, fire, nature, frost, shadow, arcane), told by the gear carrying them. Umbral
  Market's recipes hold only the enchanting recipes that make an item, so the price file has
  none of these. The cost is each reagent at its listing or a vendor's, in the faction house
  as the rest of Power-up; that an enchanter takes nothing more is assumed. Procs (Crusader)
  and resistances add no stat: they have no power, but are listed all the same, with the
  game's text for the enchantment (`text`, SpellItemEnchantment's name, `$k1` its points). The
  user, 2026-12-29: three a slot was of little use and left out what is hard to weigh, so the
  page is a lookup of every enchant, a slot at a time by its dropdown (`enchantSlot`), the most
  power first; it has no best-only. The user, the same day: every lasting enhancement, not just
  enchants. So Engineering's tinkers join them (`by`), and `enhancements_of` adds the items
  whose use spell has an Enchant Item effect (53, not 54's while), of the consumables Umbral
  Market knows: 31 (armor kits, scopes, shield spikes, the counterweight, spurs). The rest of
  the 184 bind or are the game's tests. An item costs its own price; a kit's `slots` are four.
  `recipe_sources.lua`'s `enchants` and `enhancements` were put in by
  hand as `render` writes them, from build 71542's tables, not rebuilt (no terrain of the newest
  build). Known enchants are noted from the profession window (`Market:NoteKnownRecipes`).
  Advance levels on them too (the user, 2027-01-01: its Enchanting plans left enchants out, as
  Umbral Market's recipes make items only): `enchant_learning` adds each one's spell name,
  yellow and grey (`SkillLineAbility`'s trivial ranks), a starter's skill or AllTheThings' level,
  and the formulas or schematics teaching it, told by the item's name ("Formula: " and the
  spell's), 57 formulas and three schematics; every enchant needs its rod (`SpellTotems`).
  `Market:ProfessionRecipes(profession, true)` gives them as recipes of no product, for Advance
  alone: nothing comes back from one. One with no way to learn it known (Forever's own, past
  300) is `unsourced`, left out unless known or a trainer lists it. History notes no enchant
  cast, so Leveling counts none. Unseen in the game: that a trainer's service is the spell's
  name, and the learn levels, which are AllTheThings'.
- **Gear's ratings are scored as the percent they give** (`Twink.ItemStats`). Forever's
  `ItemSparse` carries critical strike and hit as rating stats (32, 31), and its
  `CombatRatings` game table (file 1391669, read from the local install with
  `tools/casc_extract.cpp` on 2026-12-15) is flat from level 1 to 70: 14 critical strike, 10
  hit, 12 dodge, 15 parry, 5 block a percent, defense 1 a skill. The weights were of a
  percent, so the user saw critical strike score 140 that day. Consumables' stats are
  percents already (their auras'). That `C_Item.GetItemStats` gives the rating is inferred
  from that 140, not seen.
- **A consumable's power is the stats the game's spell tables give it, unseen in the game**
  (`consumables_of` in `build_sources.py`, `Consumables.lua`). Its use spell's auras, the
  spells it triggers, and the enchant it puts on gear, by `SpellEffect`,
  `SpellItemEnchantment` and `SpellEquippedItems`. Forever's food gives its Well Fed buff by
  a trigger that carries the amount (aura 227): the spell text "gain $s2 Strength" says the
  food's points are the buff's. Eating and drinking (regeneration on a spell of a minute or
  less) and what only restores health or mana add no power: counted as health, cheap healing
  potions and bandages topped every role's list on 2026-12-13. Per gold counts an hour of
  what lasts 10 minutes or more, one use of the rest; weapon damage a swing counts at a
  2.5-second weapon. That the tooltips agree, and which buffs stack, is not yet seen.
- **The Shopping, Selling and Cancelling tabs stand in for Auctionator's, and only
  without it** (`Auction.lua`, `Shopping.lua`, `Selling.lua`, `Cancelling.lua`). With Auctionator loaded they are
  not made, and right-click shopping fills Auctionator's list as before. They are
  frames of Tradewinds' own over the game's auction house: `hooksecurefunc` on its
  `SetDisplayMode` and `SetPostItem`, and on the post-confirm dialog's `OnAccept`,
  is all they touch of it, but for the look of its tabs: while a page of ours shows,
  none of the game's looks chosen (else the chosen one stayed disabled, and a click
  on Buy from Shopping did nothing), and its own `selectedTab` marks one again when
  the page goes. Unseen in the game. The page is a child of the game's frame that passes it the clicks
  it does not take (`SetPropagateMouseClicks`), so a window mover hooking its `OnMouseDown`
  (MoveAny, BlizzMove) drags it from our tabs too; a player's MoveAny could not, with the
  page a child of `UIParent`. Unseen with a mover in the game. Buying and posting call `C_AuctionHouse` from their own
  buttons, as the game's frames do. Checked against the client's interface code and
  the stub only: not yet seen in the game, nor whether Forever's house takes copper
  (`SupportsCopperValues`). Cancelling reads an owned commodity's `buyoutAmount` as one
  unit's price and an item's as the whole auction's, as retail does; unseen here.
  On 2026-12-17 the user found Cancel undercut, clicked fast, left the page unusable. Not
  reproduced: it asked for the whole owned list after every cancel, which the game's page does
  not (it redraws on `AUCTION_CANCELED`), so the next click met a busy house or the auction just
  gone, and a cancel left unanswered held the buttons for good. Now the auction leaves the list
  at once, nothing is asked, and an unanswered cancel is let go after 5 seconds. Unseen cured.
  Shopping and Selling ask what is up through `Pages:Search` (`Auction.lua`), as
  Auctionator 358 asks on Forever (`SearchScan.lua`, `Throttling.lua`): only once the
  server takes messages and the item key is known, again when an answer has nothing loaded
  and more to come or none comes in 10 seconds, three tries in all. Sent straight after a
  name's answer, a search for Hillman's Shoulders stayed "Searching..." in the game on
  2026-12-12; that the waiting cures it is not yet seen. The wait for the item key was without
  end: on 2026-12-14 the user saw Selling say "Searching..." for good on items none had up. Now
  Selling, which knows from the bags whether it is a commodity, sends after 5 seconds without
  it, as the game's sell frame (`QueryItem`) never waits, and no search lasts past 30 seconds.
  That the game withholds the key's info for an item none has up is a guess, unseen.
  On 2026-12-15 the user saw Shopping say "Searching..." for good on rare gear the game's own
  Buy tab found. Not reproduced: no path in the code waits past 30 seconds, and the game's log
  had no error from these files. Found against the client: every search asked by price, which
  the game asks only of names and commodities; an item's auctions it asks by buyout, then bid
  (`g_auctionHouseSortsBySearchContext`), as Auctionator does. Now `Pages.Sorts`. That this was
  the cause is unverified. `TradewindsDB.searchTrace` keeps the last 80 steps of what was asked
  and what the house held: read it in the saved file when a search stays unanswered, and drop
  the trace once gear is seen found. A name waiting for the server now tries each second, too.
  It was Selling, not Shopping (the user, later that day: Gazlowe's Charm, clicked in Selling's
  list; Shopping found gear). The game's sell frame clears gear's item level and suffix from the
  key before its sell search (`AuctionHouseUtil.ConvertItemSellItemKey`), as Auctionator does
  (`SaleItem.lua`); Selling asked with the bag item's own key, so the answer came under another.
  Now cleared in `Selling.lua`'s `Search`. Not yet seen cured in the game.
- **Nothing of a player's runs in the background unless asked.** Players do not want
  a process running all day (the user, 2026-12-11). Both installers fetch once and
  leave nothing scheduled; fetching on its own is opt-in (`--auto` on Linux, the
  window's box on Windows) and does nothing unless the game itself runs, not the
  Battle.net launcher. On Windows that is one watcher started at logon, never a
  repeating task: each start of the one-file exe unpacks all of it. The game is
  told by `Wow.exe` in the saved `_forever_` folder; the watcher, the window and the
  Start menu entry are tried on a Windows runner only, never seen on a player's PC.
- **The Windows exe runs the updater the addon carries** (`Tradewinds/Updater`,
  staged into the release zip, never committed). It has only the Python modules
  `update_prices.py` imported when the exe was built: a new import, even from the
  standard library, fails in every exe built before it. Keep the updater's imports
  as they are, or tell players to download the exe again.
- **`tradewinds_install.py` runs as one file piped into a player's `python3`.**
  Standard library only, nothing read from beside it, no syntax past the Python 3
  an older distribution ships. It never replaces a copy whose TOC version is not a
  release, and it keeps the installed `Data/`. It does not update the addon on its
  own; the user chose that on 2026-12-10, as a running game would load half a release.
- **The Advance page's chance of a point is the classic rule, unseen in Forever**
  (`Advance.Chance`): certain while orange, then falling evenly from yellow (1) to
  grey (0), the bounds Umbral Market gives. Where it may start is `recipe.learnAt`,
  which for a trainer's recipe is AllTheThings' level: on 2026-12-12 that equalled
  the yellow skill for 144 of 401 trainer recipes (Bolt of Linen Cloth 25, Rough
  Sharpening Stone 15). The 30 of them the game's `SkillLineAbility` has with
  `AcquireMethod` 1 come with the profession, at its `MinSkillLineRank` (1):
  `build_sources.py` writes them as `starters`, and they count from there. For the
  rest `MinSkillLineRank` is 1 too and says nothing; the trainer window
  (`GetTrainerServiceSkillReq`) does: `Market:NoteTrainer` reads it on
  `TRAINER_SHOW` and `TRAINER_UPDATE` into `TradewindsDB.trainers` (level, fee, and
  what a list seen whole up to a skill lacks), and `ApplyTrainers` puts that over
  AllTheThings' level. Unseen in the game: that the skill name it gives is the
  profession's, and that a hidden filter changes what `GetNumTrainerServices` counts. The
  search (`Advance:Plan`) charges a recipe item each time a step begins with it,
  then searches again with what it bought owned, so an item is paid for once.
  The rule is in doubt: on 2026-12-12 Siegfried's 96 Rough Grinding Stones from 35
  (yellow 45, grey 85 in both Forever's and classic's `SkillLineAbility`) gave about
  28 points, worked back from his skill of 100 and the crafts after; the rule expects
  33 crafts to reach 63. He also made Heavy Sharpening Stones below 100, the
  `learnAt` given. What crafts bring back (`Advance.Recoup`) counts the auction house
  for at most a week of the house's sold per day (`SALE_DAYS`), searching again with
  how many each recipe makes.
- **A conversion is a recipe whose recipe item is the item used, its yield a guess.**
  `conversions_of` in `build_sources.py` writes one row per item a use spell's salvage effect
  (295, `ItemSalvageLoot`) takes, under the profession and skill the item asks: a Chef's Knife
  (Fishing 275, "Prepare Fish") on a Raw Winter Squid or a Raw Summer Bass. The game names
  what it gives only by a treasure the server reads, so the product and one for one are
  `tools/conversions.json`'s, by hand (the user named the steaks, 2026-12-15), and the build
  stops when the treasure changes. Crates and writs use the same effect, so only items in
  that file are read. The spell names no row (`RecipeOfSpell`): History notes no such craft,
  and Trades sees the fish and the steaks apart. Unseen in the game.
- **A recipe's tools are the game's `SpellTotems`, and the plan buys each once.**
  `build_sources.py` writes, per recipe, the items serving each tool it needs: an item
  of the same `TotemCategory` type whose mask covers the one asked for, as the client
  matches them (a Gnomish Army Knife, 127, is an Arclight Spanner, 1). Advance charges a
  tool at the first step needing it, nothing when the account's holdings in the house
  have one, and keeps a recipe whose tool has no price in the plan at no cost. The user
  found a plan with Flying Tiger Goggles and no spanner on 2026-12-12. Which items serve
  is checked against the tables only; that holding one in another character's bank counts
  (it must be mailed) is a choice, not the game's.
- **Leveling is what a run of crafts that raised its skill made, unseen in the game.**
  `History.lua` reads each profession's rank (`GetProfessionInfo`, as the game's profession
  book does) when a craft is noted and on `SKILL_LINES_CHANGED` (its rank bar's event), and
  puts a rise on the run of that profession's crafts made within five seconds, or holds it
  as long for the next craft: which comes first in this client is not yet seen. Trades
  carries the run's profession down to what it made, what that made and what disenchanting
  it gave, and sums them as Profession leveling. Herbalism, fishing and skinning are left
  out (the user, 2026-12-12). Runs noted before `skillUp` stay Crafted unless marked by
  hand: `profession` and `inferred = true` on the crafted event, as the user's leveling
  runs of 2026-12-12 were (Siegfried's blacksmithing, Tiptoe's leatherworking).
- **Speculation's Level is cmangos classic-db's, GPL-3.0, credited** (`found_levels` in
  `build_sources.py`). The user chose on 2026-12-13 to ship one band per reagent derived from
  it (item level alone put 396 of 644 droppable trade goods in another band); keep only the
  band, never rows of the database, and the credit in `THIRD-PARTY-NOTICES.md`. The dump is
  read as text by `sql_rows`, never loaded into a database. An item it lacks shows its item
  level's band, grey. Whether Forever's world matches classic's is unverified.
- **Speculation's Signals rule is measured, on little** (`Speculation:Signals`). On 2026-12-17, over
  the archive's hourly scans of the Alliance house (Dec 12-17), Buy?'s picks reached twice their
  usual price within 12 hours 22% of the time and within two days 52%, against 8% and 28% of all
  that had not risen. The user found fireworks and water among them the next day, so Buy? is
  only for reagents selling 100 a day: 29% and 70% against 9% and 32% of reagents, on 85 picks
  of 19 items. Stock against usual carries it; the weekday does nothing (16 houses, five
  weeks: 5% either way, but for one jump everywhere on Dec 9-10), nor is there a weekly cycle.
  Judge spikes by the hourly archive, never by the daily history: its `minp` is the day's lowest
  hour and its `mkt` a mean. A backtest that buys at the cheapest listing flatters every rule, as
  that is often one mispriced unit: pay the market value. Redo the check before moving a threshold.
- **The Gathering tab's world is classic-db's, and its hour an empty world's, unseen in Forever**
  (`gathering_of` in `build_sources.py`, `Gathering.lua`). A node spawn's zone is the one its
  pool's description names (fuzzily: "Stranglehorn Vale"), else the nearest named spawn's within
  300 yards, else the zone map rectangle whose middle is nearest; nodes up at once follow the
  pools' limits and members' chances (`pool_gameobject`, `pool_gameobject_template`, `pool_pool`).
  Kalimdor's veins are mostly unpooled, so all count up; Black Lotus too, at an hour's respawn.
  Forever's own zones (Riverglades, Hyjal, Zephras Isle) are missing. Scarce materials and seeds
  are counted only from loops (a node seen 10 times is priced by what it gave); their base chance
  is published nowhere, and Bountiful Harvest raises that chance, not a node's yield. Herb nodes
  are Forever's since its hotfix of 2026-12-17 (`forever_herbs` in `build_sources.py`): twice the
  node's own herb, and a Black Lotus 2% of the time (the notes say 1-3%) from the seven high-level
  herbs classic has. Left as they were, the notes not saying: a node's other loot, a Black Lotus's
  own flower, Serpentbloom. A loop's herb visit before the change (`HERBS_DOUBLED`) counts the
  node's `doubled` herb twice when pricing the node. The yields are the notes', not yet measured
  by a loop. Black Lotus has no Scarce label (`ItemNameDescriptionID`, which Rosecap has), so
  Bountiful Harvest should not raise the bonus; no source says, and the perk's spell is a dummy
  aura the server reads. `recipe_sources.lua` was patched by hand for this, not rebuilt: a rebuild
  needs client build 71542's terrain. Luremaster
  (trait node 110293, Legacy tree 1187, read by `C_Traits`) adds 25% a rank of a cast's catch. A
  loop ties a loot to the gathering cast sent (`UNIT_SPELLCAST_SENT`, spells known by the game's
  names of 2366, 2575, 8613, 7620) within 15 seconds, or to `IsFishingLoot`: the client has no
  `GetLootSourceInfo`. The map is drawn from `C_Map.GetMapArtLayerTextures` as the world map lays
  its tiles, with every overlay of the game's `WorldMapOverlay` tables over them, explored or
  not, as `MapExplorationDataProvider.lua` lays them. A zone's levels are its loot-dropping
  foes' (10th to 90th percentile): `C_Map.GetMapLevels` gave Winterspring to a level 44 in
  the game on 2026-12-14. A spot of herbs or ore carries the level of the foes within 100 yards
  of its nodes (90th percentile, the highest of the cell), and fits a character four levels over
  them (`LEVELS_OVER`): the user, 45 in the Hinterlands on 2026-12-15, was sent among level-60
  foes and found the zone too hard. The foes within 30 yards of a node cost its stop seconds
  (`FightSeconds`: those inside an attack range of 20 yards plus the level gap, 25 seconds each
  at the same level, 15% a level), numbers of thumb the user asked for the same day, untested. A route's legs are walked over a 60 x 40 grid of the zone made from the game's own terrain
  (`tools/terrain.py`: heights and water of the ADTs, read from a local install through CascLib;
  two cells join where the slope is under 50 degrees and the water under 3 yards) and are no
  longer than 1,000 yards. A spawn more than 4 yards under the ground is in a cave and left out:
  on 2026-12-15 the user ran Desolace's top route and found its Ghost Mushrooms underground, and
  legs over mountains (a grid of where classic-db had anything standing, before). Classic-db's
  surface herbs sit within 0.1 yards of Forever's ground. Bridges, buildings and tunnels are not
  ground. namigator reads MPQ only, not this client. Only the grid and the cave counts ship,
  never heights. While a lap is under the respawn a stop is free, so the nearest-paying is added
  first: the user saw Swamp of Sorrows' route cross the zone for two nodes (2026-12-15). A node of a
  pool comes back anywhere in its pool (the outermost, `pool_pool`'s mother), so a lap gets back only
  the share of a pool a route holds (`Returns`), summed over a session of 30 minutes, the longest the
  user farms; and the nodes within 100 yards of the way are taken in passing (`Passed`). The user
  found routes of four or five stops poor on 2026-12-16; their Swamp loop of the day before had 41
  herbs at 32 places in 15 minutes, 5 of the places twice, steadily. With both, that zone reads 54g an
  hour at 60 with the box unticked against the 71g their loop made, 22g before. The 100 yards and the
  30 minutes are numbers of thumb. A route of a few stops still tops a list where classic-db's pools
  are small (Tanaris' Purple Lotus: one up among 8 places 107 yards across): unseen whether Forever
  keeps those pools. A zone's fishing is the best of its waters: its own table, or that of an area
  with one of its own (`fishing_loot_template` by area), placed where that area's water meets the
  land by the area of each terrain chunk (the ADT's `MCNK`, read by `tools/terrain.py`), at the shore
  spot nearest the middle of that shore. The user asked for fishing waypoints the same day. That the
  catch goes by the bobber's area, and that `GetSubZoneText` names the area as `C_Map.GetAreaInfo`
  does (a loop's catch is booked to its water by that name), are unseen. Row icons are the zone's "Explore" achievement's, which Forever's table has.
  All of it checked against the client's interface code and the stub only. The user
  chose (2026-12-14) that loops run only when started by hand.
- **Disenchant, Writs, Crates and Gamble are pages of one tab, More** (`WRITS_GROUP` in
  `UI.lua`, option `moreTab`, on from the start; the user asked on 2026-12-18, to have fewer
  tabs). The name More is the agent's, not the user's. The old `disenchantTab`, `writsTab`
  and `gambleTab` settings are no longer read. Four page tabs 84 wide stand from 300 to 636
  at the window's top, each page's search box before them and its other controls from
  `UI.WRITS_CONTROLS_X`: that Writs' views and Disenchant's dropdown fit before Options
  there is unseen. The Settings page (`BuildSettings`) lays its parts down a
  `ScrollFrameTemplate`'s child by their heights, the bar hidden when nothing scrolls
  (`SetHideIfUnscrollable`, as `ScrollFrame_OnLoad` calls it); unseen in the game.
- **The Gamble page's turn-ins are AllTheThings', its boxes classic-db's, unseen in Forever**
  (`gambles_of` in `build_sources.py`, `Gamble.lua`). The user asked for it on 2026-12-18:
  the goods handed in must be buyable at auction and only finds sellable there count, with
  the quests before a turn-in noted. So a turn-in asking for anything bound is left out
  (classic-db's `bonding`), a find counts at its cheapest listing after the cut, else its
  usual price, else nothing, and `after` is AllTheThings' `sourceQuests` followed back. Nine
  turn-ins pass; Cuergo's Gold, the egg quests and the slime samples take bound items. On that
  day's prices every listed one lost: ten Morrowgrain cost 2.48g for a cache of 1.06g, a win 2%
  of the time. Win (`Gamble.Win`) takes a box's rolls as apart from each other, which a
  reference's are not always. Gear among the finds (classic-db's class 2 and 4), bound or not, counts
  at classic-db's vendor price, never the auction's: the user, the same day ("assume that gear
  is vendored and everything is auctioned"), after rare greens listed at 66g made the jackpots. `recipe_sources.lua`'s `gambles` was put in by hand as `render` writes it, not rebuilt.
- **Downloaded databases are untrusted input.** `build_sources.py` runs the
  AllTheThings database as Lua inside a stand-in environment
  (`tools/att_extract.lua`); keep downloads in the cache directory and run
  Python that reads them with `-I`.

## Tests

```sh
tests/run_tests.sh                  # everything; needs the addon installed for the last part
tests/run_tests.sh --fixture-only   # what CI runs
```

Expected values in `tests/test_addon.lua`, `tests/test_transfer.lua`,
`tests/test_holdings.lua`, `tests/test_history.lua`, `tests/test_trades.lua`,
`tests/test_tooltip.lua`, `tests/test_professions.lua`, `tests/test_scan.lua`, `tests/test_speculation.lua`,
`tests/test_writs.lua`, `tests/test_crates.lua`, `tests/test_disenchant.lua`,
`tests/test_disenchanted.lua`, `tests/test_stocked.lua`, `tests/test_vendored.lua`, `tests/test_twink.lua`,
`tests/test_auction.lua`, `tests/test_minimap.lua`, `tests/test_advance.lua`,
`tests/test_leveling.lua`, `tests/test_gathering.lua`, `tests/test_gamble.lua` and `tests/test_tools.lua` are
worked by hand from `tests/fixture/`; a comment beside each says how. When a
number changes on purpose, redo the sum in the comment, not just the value.

## The guide

`docs/guide/` is how this repo explains itself and `docs/guide/wiki.yml` is its
page on the hadoku wiki. A feature added, renamed or removed changes the guide
in the same commit.

## Releasing

A tag `v*` runs `.github/workflows/release.yml`: the BigWigs packager builds the
zip from `Tradewinds/` (`.pkgmeta`) and attaches it to a GitHub release, also
as `Tradewinds.zip` for the README's Download button. The
zip carries `Data/` for every house of both regions, written by
`tools/update_prices.py --bundle` in the job and staged so the packager keeps it,
and `Updater/`, the updater and the files it reads, staged the same way; never
commit either. A tag also attaches `tradewinds-install.py`. The `updater` job builds `TradewindsUpdater.exe` on windows-latest,
tries it there and attaches it to the release. `gh workflow run release.yml`
builds a trial zip and exe as artifacts and publishes nothing.
Before a tag, add its section to `CHANGELOG.md`, in words for players: the
packager uploads that file as the changelog (`manual-changelog`), never the
commit log. The CurseForge page is `docs/curseforge/`, pasted in by hand: its
description outlasts releases (no counts, versions or commands), so a release
never needs it pasted again.
