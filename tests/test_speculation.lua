-- The Speculation tab, under plain Lua 5.1: the list worked against hand-made numbers, then
-- the page that shows it.
-- Usage: lua tests/test_speculation.lua <addon dir> <fixture dir>
local addonDir, dataDir = arg[1], arg[2]
package.path = arg[0]:match("^(.*)/[^/]*$") .. "/?.lua;" .. package.path
local Stub = require("wow_stub")

local failures, checks = 0, 0
local function eq(actual, expected, label)
	checks = checks + 1
	local same = actual == expected
	if type(actual) == "number" and type(expected) == "number" then
		same = math.abs(actual - expected) < 1e-6
	end
	if not same then
		failures = failures + 1
		io.stderr:write(("FAIL %s: got %s, expected %s\n"):format(label, tostring(actual), tostring(expected)))
	end
end

local DASH = "|cff808080-|r"
-- What a vendor pays. A day's listing costs 60% of it: 3c for Herb A, 7.2c for Oil O.
Stub.sellPrice = { [100] = 5, [103] = 12, [106] = 2 }
-- Kythe knows Oil O: one Herb A makes two.
Stub.known = { [9002] = true }

local ns = Stub.LoadAddon(addonDir, dataDir)
-- The fixture's recipes: Herb A goes into Potion P (2 and a vial), Oil O (1 makes 2), Batch
-- B (1 makes 5) and Rare R; Oil O into Elixir E (2 and a vial) and Cloth C (1); reagent 106
-- into Mystery M. Oil O and Elixir E are Fire Oil and Elixir of Holy Power in small.
-- id:market:lowest:median:listed:sold per day, and id:usual:days:trend.
local houses = Tradewinds_Prices.houses
houses["us-rppvp-alliance"].data = "100:18:17:19:2000:900;102:300:300:300:30:5;103:50:48:52:1300:800;"
	.. "104:39000:38000:40000:150:190;105:100:100:100:40:2;106:38:37:39:300:60;107:200:200:200:80:30;"
	.. "108:40:40:40:3000:500;3371:5:5:5:500:50"
houses["us-rppvp-alliance"].usual = "100:20:14:0;102:300:14:0;103:55:14:0;104:6500:14:0;105:100:14:0;106:40:14:0;"
	.. "107:200:14:0;108:40:14:0;3371:5:14:0"
-- Oil O spiked on six days; five had a day after them, and four of those were gone by it.
houses["us-rppvp-alliance"].spikes = "103:1200:6:250:300:5:4"
-- Oil O: 12 listed on an average day of the last week, 8 the week before.
houses["us-rppvp-alliance"].supply = "103:12:8;105:3.5:0"
Stub.Fire("ADDON_LOADED", "Tradewinds")
Stub.Fire("PLAYER_LOGIN")
TradewindsDB.options.basis = 1 -- the market value these sums are worked on
local Speculation, options = ns.Speculation, ns.db.options

local function List(filter)
	local found, counted = Speculation:List({
		cheaperThan = filter.cheaperThan or 1000, notYet = filter.notYet or false, wave = filter.wave or false,
		craftable = filter.craftable or false, busy = filter.busy ~= false, room = filter.room, type = filter.type,
		search = filter.search or "",
	})
	ns.Market:Sort(found, "canPay", true)
	return found, counted
end
local function Items(found)
	local ids = {}
	for index, entry in ipairs(found) do ids[index] = entry.item end
	return table.concat(ids, " ")
end

-- The list -----------------------------------------------------------------------------
-- 103 Oil O, usually 55c. Elixir E usually sells for 65s and 190 a day, from 2 Oil O and a
-- 4c vial: crafters can pay (6500 x 0.95 - 4) / 2 = 3085.5 an Oil O, 56 times its price,
-- and use 380 a day. Cloth C sells 500 a day, but at 40c it is worth less than the Oil O
-- it is made from: nobody makes it, so it makes no demand. Sold at 3085.5, Elixir E's crafters
-- still buy all 380: upside 380 x 3030.5 = 1151590.
-- 100 Herb A, usually 20c: Batch B pays 100 x 5 x 0.95 = 475 (0.4 a day), Potion P
-- (300 x 0.95 - 4) / 2 = 140.5 (10 a day), Oil O 55 x 2 x 0.95 = 104.5 (400 a day). Rare R
-- has no price. Need 410.4. One price for all: at 475 only Batch B's crafters buy, 0.4 x 455 =
-- 182 a day; at 140.5 Potion P's too, 10.4 x 120.5 = 1253.2; at 104.5 everyone, 410.4 x 84.5 =
-- 34678.8. The best price is Oil O's, though Batch B pays four times as much a unit.
-- 106: Mystery M pays 190, but crafters use only 30 a day: too little volume.
-- 3371 Empty Vial: a vendor sells it, so it never runs short.
local found, counted = List({})
eq(counted, 3, "three reagents have room to rise")
eq(Items(found), "103 100", "what crafters can pay the most for first")
local oil, herb = found[1], found[2]
eq(oil.bestName .. " " .. oil.canPay .. " " .. oil.room, "Elixir E 3085.5 " .. 3085.5 / 55, "Oil O: its best use, what crafters can pay, and the room")
eq(#oil.uses, 1, "a use that loses money is no use")
eq(oil.need .. " " .. oil.buying, "380 380", "Oil O's need, all of it bought at the best price")
eq(oil.supply, 1300 / 380, "the 1300 listed cover three and a half days")
eq(oil.buyAll, 65000, "buying all 1300 at 50c")
eq(oil.canPayNow, (38000 * 0.95 - 4) / 2, "with Elixir E's cheapest at 380s today, crafters can pay 180s")
eq(oil.waveTop, 38000 / 6500, "Elixir E's cheapest is 5.8 times its usual price while Oil O is not: the wave")
eq(oil.craftCost .. " " .. oil.crafters[1], "9 Kythe", "Kythe crafts Oil O for half a Herb A")
-- Oil O's spikes: the middle spike day 2s 50c, against a usual 55c. Its highest, 3s, is not
-- it: a market value is what was listed, not what sold.
eq(oil.peakTimes, 250 / 55, "Oil O spikes to 4.5 times its usual price")
eq(herb.peakTimes == nil and herb.spikeDays == nil, true, "Herb A never spiked")
-- 12c a vendor pays, at 60% for a day: 7.2c, rounded down as the game does.
eq(oil.deposit .. " " .. oil.spikeDays, "7 6", "a day's listing costs 7c; it spiked on six days")
eq(herb.bestName .. " " .. herb.canPay .. " " .. herb.room, "Oil O 104.5 5.225",
	"Herb A's best price is the one that sells the most gold a day, not what pays the most a unit")
eq(herb.need .. " " .. herb.buying, "410.4 410.4", "its need, and what sells at that price")
eq(herb.uses[1].name .. ", " .. herb.uses[3].name, "Oil O, Batch B", "its uses, the most used first")
eq(herb.waveTop, nil, "nothing Herb A goes into is spiking")
-- Batch B at ten times its usual price: its crafters use 0.4 Herb A a day of some 410, too
-- small a share to make a wave. Oil O at 2.5 times, nearly all of Herb A's use, does.
local alliance = ns.Market:HouseListings("us-rppvp-alliance")
local function HerbWave()
	for _, entry in ipairs((List({ busy = false, cheaperThan = 0 }))) do
		if entry.item == 100 then return entry.waveTop end
	end
end
local batch, oilRow = alliance[105], alliance[103]
alliance[105] = { 1000, 1000, 1000, 40, 2 }
eq(HerbWave(), nil, "a spiking product with a sliver of the reagent's use is no wave")
alliance[105], alliance[103] = batch, { 140, 138, 140, 1300, 800 }
eq(HerbWave(), 138 / 55, "one with most of its use is, at its cheapest listing over its usual price")
alliance[103] = oilRow

-- 106 pays 1s 90c, between Oil O's 30s 86c and Herb A's 1s 4c.
eq(Items(List({ busy = false })), "103 106 100", "without the volume limit, 106 too")
-- Were 106 usually 1s 20c, Mystery M's crafters could pay about 1s 90c: room under twice.
local usual106 = ns.Market:HouseUsual("us-rppvp-alliance")[106]
usual106[1] = 120
eq(Items(List({ busy = false, cheaperThan = 0 })), "103 100", "under twice the usual price: not listed")
local narrow = Items(List({ busy = false, cheaperThan = 0, room = false }))
eq(narrow:find("106", 1, true) ~= nil, true, "with the doubling not asked, any room above the usual lists it")
usual106[1] = 40
eq(Items(List({ cheaperThan = 30 })), "100", "cheaper than 30c: Herb A only")
eq(Items(List({ cheaperThan = 0 })), "103 100", "any price")
eq(Items(List({ wave = true })), "103", "only reagents of what is spiking now")
eq(Items(List({ craftable = true })), "103", "only what a character can craft")
eq(Items(List({ search = "elixir" })), "103", "search finds a reagent by its best use too")
eq(Items(List({ notYet = true })), "103 100", "neither has spiked yet")
-- A reagent no sold craft pays enough for, listed by its own spikes. 106 at a usual 1s 20c:
-- Mystery M pays 1s 90c, under twice that, so it has no best price. With two spike days, the
-- middle one at 4s, and 60 sold a day itself, it is listed all the same: no room, no best use,
-- a peak of 400 / 120. One spike day is no record; nor is one that sells 9 a day.
-- Its vendor price of 2c makes a day's deposit 1.2c, 1c rounded down. Bought at 37c and sold
-- at the 4s a spike brings, less a 5% cut, a unit makes 380 - 37 = 343: 1 x 10000 / 343 a gold.
usual106[1] = 120
local spikes = ns.Market:HouseSpikes("us-rppvp-alliance")
spikes[106] = { 300, 2, 400, 500, 1, 1 }
local bySpikes = List({ busy = false, cheaperThan = 0 })
eq(Items(bySpikes), "103 100 106", "a reagent that spiked on two days is listed without room")
local spiker = bySpikes[3]
eq(tostring(spiker.bySpikes) .. " " .. tostring(spiker.room) .. " " .. tostring(spiker.canPay) .. " " .. tostring(spiker.bestName),
	"true nil nil nil", "by its spikes: no room, no price crafters pay, no best use")
eq(spiker.peakTimes .. " " .. spiker.spikeDays .. " " .. spiker.need, 400 / 120 .. " 2 30", "its peak, its spike days, and the need of the use that pays")
eq(spiker.deposit .. " " .. spiker.depositPerGold, "1 " .. 10000 / 343, "the deposit against a sale at what a spike brings")
eq(Items(List({ busy = false, cheaperThan = 0, search = "elixir" })), "103", "a search passes over a row with no best use")
eq(Items(List({ cheaperThan = 0 })), "103 100", "with big volume asked, 60 sold a day is too few")
alliance[106][5] = 100
eq(Items(List({ cheaperThan = 0 })), "103 100 106", "100 sold a day is big volume, counted on what it sells itself")
alliance[106][5] = 9
eq(Items(List({ busy = false, cheaperThan = 0 })), "103 100", "9 sold a day: too few buyers to list it")
alliance[106][5] = 60
spikes[106][2] = 1
eq(Items(List({ busy = false, cheaperThan = 0 })), "103 100", "one spike day is no record")
spikes[106], usual106[1] = nil, 40
eq(herb.type .. ", " .. oil.type, "Herbs, Gems, dyes & other", "item types from the game's classes")
eq(Items(List({ type = "Herbs" })), "100", "only herbs")
-- Where each is found: Oil O at 30 as the classic world has it; Herb A, which it lacks, by its
-- item level of 25: 20, a guess.
eq(oil.found .. " " .. tostring(oil.foundGuessed) .. ", " .. herb.found .. " " .. tostring(herb.foundGuessed),
	"30 false, 20 true", "the level each is found at")

-- What you hold and have listed: Kythe keeps 40 Oil O in the bank and 5 in its bags, the
-- account bank 10 more: 55. 12 of a listing of 20 are still up.
ns.db.holdings.characters["Player-91-00000001"] = { name = "Kythe", house = "us-rppvp-alliance", bank = { [103] = 40 }, bags = { [103] = 5 } }
ns.db.holdings.account = { items = { [103] = 10 } }
table.insert(ns.db.history.events, { t = time(), kind = "listed", key = 103, name = "Oil O", count = 20, open = 12, hours = 24 })
-- Ten Oil O bought here at 30c and sold here for 6s less a 30c cut: a flip of 6s - 30c - 3s = 2s 70c.
table.insert(ns.db.history.events, { t = time() - 7200, who = "Player-91-00000001", kind = "bought", key = 103,
	name = "Oil O", count = 10, price = 300, from = "Alliance Auction House" })
table.insert(ns.db.history.events, { t = time() - 3600, who = "Player-91-00000001", kind = "sold", key = 103,
	name = "Oil O", count = 10, price = 600, cut = 30, from = "Alliance Auction House" })
local mine = List({})
eq(mine[1].held .. " " .. mine[1].yours, "55 12", "Oil O held and listed")
eq(mine[1].pastSold .. " " .. mine[1].pastProfit, "10 270", "and bought and sold here before: 10, for 2s 70c")
eq(mine[2].held == nil and mine[2].yours == nil, true, "none of Herb A")

-- Signals ---------------------------------------------------------------------------------
-- What to act on now. The house's prices are from 1970 in the fixture: too old to signal.
local house = houses["us-rppvp-alliance"]
local function Signals(filter)
	filter = filter or {}
	local rows, counts, waiting, old = Speculation:Signals({ type = filter.type, search = filter.search or "" })
	ns.Market:Sort(rows, "signal", true)
	local texts = {}
	for index, entry in ipairs(rows) do texts[index] = entry.label .. " " .. entry.name end
	return table.concat(texts, ", "), rows, counts, waiting, old
end
local scannedAt = house.ts
local _, _, _, _, tooOld = Signals()
eq((Signals()) .. " " .. tostring(tooOld), " true", "prices over three hours old signal nothing")
-- Oil O, usually 55c with 1200 listed, spiked on six days. With 420 listed (35%) at 60c (1.09
-- times), it is to buy, but for its deposit: 7c a day of 55c is 13%, over the 10% allowed.
-- Usually 70c it is 10%, and 60c is under that.
house.ts = time() - 3600
local oilUsual = ns.Market:HouseUsual("us-rppvp-alliance")[103]
local oilHeld = ns.db.holdings.characters["Player-91-00000001"]
alliance[103] = { 62, 60, 64, 420, 800 }
eq((Signals()), "", "short, at its usual price, a repeat spiker: but the deposit is too dear")
oilUsual[1] = 70
local text, rows, counts = Signals()
eq(text .. " " .. rows[1].stock .. " " .. rows[1].depositShare .. " " .. counts["Buy?"], "Buy? Oil O 0.35 0.1 1",
	"with a deposit of 10% of its price it is to buy: 35% of its usual stock")
alliance[103][4] = 421
eq((Signals()), "", "a unit over 35% of its usual stock is not short")
alliance[103][4], alliance[103][2] = 420, 78
eq((Signals()), "", "at 1.11 times its usual price it has begun to rise")
alliance[103][2], alliance[103][5] = 60, 99
eq((Signals()), "", "selling 99 a day: too little volume")
alliance[103][5] = 800
-- Elixir E, short at its usual price with six spike days and 190 sold a day, goes into no
-- recipe: no crafting material, so nothing to buy. 30 of the usual 150 listed, at 64s against 65s.
local elixirRow, allSpikes = alliance[104], ns.Market:HouseSpikes("us-rppvp-alliance")
alliance[104], allSpikes[104] = { 6400, 6400, 6400, 30, 190 }, { 150, 6, 20000, 30000, 5, 4 }
eq((Signals()), "Buy? Oil O", "what goes into no recipe is not to buy, however short")
alliance[104], allSpikes[104] = elixirRow, nil
local oilSpikes = ns.Market:HouseSpikes("us-rppvp-alliance")[103]
oilSpikes[2] = 2
eq((Signals()), "", "two spike days are too few")
oilSpikes[2] = 6
local vendorPays = ns.GetVendorSellPrice -- it remembers what it was told
ns.GetVendorSellPrice = function() end
local none, _, _, loading = Signals()
eq(none .. " " .. tostring(loading), " true", "a vendor price still loading: not yet, and the window is to look again")
ns.GetVendorSellPrice = vendorPays
-- At 1s 40c, twice its usual 70c: to sell if held, already up if all of it is listed, else
-- nothing. Held and listed are as above: 55 and 12.
alliance[103][2] = 140
eq((Signals()), "Sell Oil O", "held, at twice its usual price: sell")
alliance[103][2] = 139
eq((Signals()), "", "under twice: not yet")
alliance[103][2] = 140
oilHeld.bank[103], oilHeld.bags[103], ns.db.holdings.account.items[103] = nil, nil, nil
eq((Signals()), "Listed Oil O", "none held but 12 up for auction")
local event = ns.db.history.events[#ns.db.history.events - 2]
event.open = 0
eq((Signals()), "", "what you have none of only spikes")
event.open = 12
oilHeld.bank[103], oilHeld.bags[103], ns.db.holdings.account.items[103] = 40, 5, 10
-- Elixir E is no reagent, and is listed here all the same: 10 held, at 380s against 65s; 20 are
-- usually listed. 5.8 times its usual price, it goes before Oil O's 2.0.
local supplies = ns.Market:HouseSupply("us-rppvp-alliance")
supplies[104] = { 20, 20 }
oilHeld.bank[104] = 10
local both, sells = Signals()
eq(both, "Sell Elixir E, Sell Oil O", "what rose the most first, reagent or not")
eq(tostring(sells[1].canPay) .. " " .. sells[1].stock, "nil 7.5", "no craft pays for it; 150 listed against 20")
eq((Signals({ search = "elixir" })) .. " / " .. (Signals({ type = "Consumables" })), "Sell Elixir E / Sell Elixir E",
	"search and type narrow it")
-- Recipe: Elixir E, usually 1s, now 3s, five held: a recipe signals nothing.
alliance[555], supplies[555], oilHeld.bank[555] = { 300, 300, 300, 30, 20 }, { 30, 30 }, 5
ns.Market:HouseUsual("us-rppvp-alliance")[555] = { 100, 14, 0 }
eq((Signals()), "Sell Elixir E, Sell Oil O", "a recipe signals nothing")
alliance[555], supplies[555], oilHeld.bank[555], ns.Market:HouseUsual("us-rppvp-alliance")[555] = nil, nil, nil, nil
supplies[104] = { 19, 19 }
eq((Signals()), "Sell Oil O", "fewer than 20 usually listed is no market")
supplies[104] = { 20, 20 }
-- Old prices, but Oil O seen at the auction house an hour ago.
house.ts = scannedAt
ns.db.live["us-rppvp-alliance"] = { [103] = { time() - 3600, 62, 140, 420 } }
eq((Signals()), "Sell Oil O", "seen at the auction house since, an item signals again")
ns.db.live["us-rppvp-alliance"] = nil
house.ts = time() - 3600

-- The page opens on Signals.
eq(options.speculation.view, "signals", "the page opens on Signals")
SlashCmdList.TRADEWINDS("spec")
local signalBox
for _, frame in ipairs(Stub.frames) do
	if frame.template == "WowScrollBoxList" then signalBox = frame end
end
eq(#signalBox.provider.list, 2, "it lists what signals")
local signalCells = {}
for index = 1, 9 do signalCells[index] = signalBox.rows[2].cells[index].text end
-- Oil O: 420 of 1200 listed; 1s 40c against 70c, 100% over; its middle spike day 250 / 70.
eq(table.concat(signalCells, " | "), "55 | Oil O | Sell | 35% | 70c | 1.4s | +100% | " .. ns.Widgets.Trend(0) .. " | 3.6x",
	"a row: held, the item, what to do, its stock, usual, now, how far over, (trend, on Price), peak")
signalBox.rows[1].scripts.OnEnter(signalBox.rows[1])
eq(Stub.tooltip[1], "150 listed, usually 20", "its tooltip starts with the stock, and a row no craft pays for has one")

-- As it was, on the Price tab.
supplies[104], oilHeld.bank[104], oilUsual[1], alliance[103], house.ts = nil, nil, 55, oilRow, scannedAt
local views = Stub.FindByTemplate("TabSystemTemplate", 4)
views:SetTab(2, true)

-- The other tabs --------------------------------------------------------------------------
eq(TradewindsFrame.selectedTab, 5, "/tw spec opens the fifth tab")
local box
for _, frame in ipairs(Stub.frames) do
	if frame.template == "WowScrollBoxList" then box = frame end
end
eq(#box.provider.list, 2, "the page lists both")
local cells = {}
for index, cell in ipairs(box.rows[1].cells) do cells[index] = cell.text end
-- Now 48c against a usual 55c: 0.873 of it, 13% under; no steady trend. Supply: 12 a day
-- against 8, 50% more.
-- 1300 listed against the usual 1200: 108%. 7c of 55c: 13% a day.
-- A unit bought at 48c and sold at the 30s 85.5c crafters can pay, less a 5% cut, makes
-- 2931.2 - 48 = 2883.2: the 7c deposit is 7 x 10000 / 2883.2 = 24c for each gold of it.
eq(table.concat(cells, " | "), "55 | Oil O | " .. DASH .. " | 108% | 55c | 48c | -13% | " .. ns.Widgets.Trend(0) .. " | 4.5x | 56.1x | 6 | 13% | 7c | 24c | "
	.. "30 | 1300 | 380 | 3.4d | " .. ns.Widgets.SignedPercent(0.5, true) .. " | 6.5g | 12 | 10 | "
	.. ns.Widgets.ShortSignedMoney(270),
	"a row: held and the item on every tab; Signals' signal (none here), stock and deposit a day; Price's usual, now, against usual, trend, peak, room, spike days, deposit, "
	.. "deposit per gold; Volume's level found at, listed, need, supply, supply a week, buy all; Yours' listed, past sold and profit")
box.rows[1].scripts.OnEnter(box.rows[1])
local tip = table.concat(Stub.tooltip, " / ")
-- The stub leaves the game's plural codes as they are.
eq(tip, "Used in / "
	.. "Elixir E (x2): 190 a day, pays 0g 30s 86c, 1g 80s 48c now (5.8x) / "
	.. "At 0g 30s 86c: 380 a day / "
	.. "Need 380 a day; 1300 listed (3.4 |4day:days;) / "
	.. "Buy all: 6g 50s 0c / "
	.. "Deposit: 0g 0s 7c a day / "
	.. "Spiked 6 |4day:days; this month: usually 0g 2s 50c, peak 0g 3s 0c / "
	.. "4 of 5 spikes gone the next day",
	"the tooltip: its uses, what sells at the best price, how short the supply is, what buying it all costs, the deposit against a sale, its spikes")
-- A row listed by its spikes: no room, and a tooltip that says why it is there. 106 usually 2s,
-- more than the 1s 90c Mystery M's crafters can pay, so no use counts; selling 100 a day to
-- pass the page's big volume. Its middle spike day's 4s is twice its usual price; all 300
-- listed at a market value of 38c cost 1g 14s.
usual106[1], spikes[106], alliance[106][5] = 200, { 300, 2, 400, 500, 1, 1 }, 100
ns.UI:Refresh(true)
eq(#box.provider.list, 3, "the page lists the spiker too")
local spikeRow
for _, row in ipairs(box.rows) do
	if row.cells[2].text == ns.Market:ItemName(106) then spikeRow = row end
end
eq(spikeRow.cells[9].text .. " | " .. spikeRow.cells[10].text .. " | " .. spikeRow.cells[11].text, "2.0x | " .. DASH .. " | 2",
	"its peak, no room, its spike days")
spikeRow.scripts.OnEnter(spikeRow)
eq(table.concat(Stub.tooltip, " / "), "By its spikes: no craft that sells pays for it. Sells 100 a day. / "
	.. "Buy all: 1g 14s 0c / "
	.. "Deposit: 0g 0s 1c a day / "
	.. "Spiked 2 |4day:days; this month: usually 0g 4s 0c, peak 0g 5s 0c / "
	.. "1 of 1 spikes gone the next day",
	"its tooltip: why it is listed, buying it all, the deposit, its spikes")
usual106[1], spikes[106], alliance[106][5] = 40, nil, 60
ns.UI:Refresh(true)

local headers = {}
for _, frame in ipairs(Stub.frames) do
	if frame.template == "ColumnDisplayButtonShortTemplate" and frame.parent.parent == box.parent then
		headers[#headers + 1] = frame.column.label
	end
end
eq(table.concat(headers, ", "), "Made from it, Profession, Takes, Makes, Usual, Now, Sold/day, Can pay, Need/day, Counted, "
	.. "Held, Item, Signal, Stock, Usual, Now, vs usual, Trend, Peak, Room, Spikes, Dep/day, Deposit, Dep/1g, Level, Listed, Need/day, Supply, Supply/wk, "
	.. "Buy all, Yours, Past sold, Past profit",
	"its columns: the recipes of the selected item, then the list")

-- Tabs at the top show one group of columns at a time.
local function Shown()
	local labels = {}
	for _, frame in ipairs(Stub.frames) do
		if frame.template == "ColumnDisplayButtonShortTemplate" and frame.parent.parent == box.parent
			and frame.parent ~= Stub.FindByTemplate("WowScrollBoxList", 1).parent and frame.shown ~= false then
			labels[#labels + 1] = frame.column.label
		end
	end
	return table.concat(labels, ", ")
end
eq(table.concat(views.tabLabels, ", ") .. " / " .. views.selectedTabID, "Signals, Price, Volume, Yours / 2", "four tabs, on Price")
eq(Shown():match("Held.*"), "Held, Item, Usual, Now, vs usual, Trend, Peak, Room, Spikes, Deposit, Dep/1g",
	"Price: what it costs and can reach, and what waiting costs, after what you hold")
views:SetTab(1, true)
eq(Shown():match("Held.*"), "Held, Item, Signal, Stock, Usual, Now, vs usual, Peak, Spikes, Dep/day",
	"Signals: what to do now, and why")
eq(#box.provider.list, 0, "with old prices it lists nothing")
views:SetTab(3, true)
eq(Shown():match("Held.*") .. " / " .. ns.db.options.speculation.view,
	"Held, Item, Level, Listed, Need/day, Supply, Supply/wk, Buy all / volume",
	"Volume: how much there is, remembered")
views:SetTab(4, true)
eq(Shown():match("Held.*"), "Held, Item, Yours, Past sold, Past profit", "Yours: what you did with it")
local columnBoxes = {}
local optionsMenu
for _, frame in ipairs(Stub.frames) do
	if frame.template == "WowStyle1FilterDropdownTemplate" and frame.parent == views.parent then optionsMenu = frame end
end
for _, element in ipairs(optionsMenu:GenerateMenu().elements) do
	if element.text == "Columns" then
		for _, item in ipairs(element.elements) do columnBoxes[#columnBoxes + 1] = item.text end
	end
end
eq(table.concat(columnBoxes, ", "), "Held, Yours, Past sold, Past profit", "Columns lists the tab's own")
-- Each tab within the window's width: the item no wider than 260, each other column from
-- its base (its width, or its label's room: in the stub 6 a character and 24 for the margins
-- and sort arrow) to half as wide again, what is left empty. Yours' four columns leave room.
for tab = 1, 4 do
	views:SetTab(tab, true)
	local total, item, row = 0, nil, nil
	for _, frame in ipairs(Stub.frames) do
		if frame.template == "ColumnDisplayButtonShortTemplate" and frame.column.label == "Item" then
			row, item = frame.parent, frame.width
		end
	end
	local within = true
	for _, frame in ipairs(Stub.frames) do
		if frame.template == "ColumnDisplayButtonShortTemplate" and frame.parent == row and frame.shown ~= false then
			total = total + frame.width
			local base = math.max(frame.column.width, 6 * #frame.column.label + 24)
			if frame.column.label ~= "Item" then
				within = within and frame.width >= base and frame.width <= math.floor(base * 1.5)
			end
		end
	end
	eq(item .. " " .. tostring(within) .. " " .. tostring(total <= ns.UI.LIST_WIDTH), "260 true true",
		("tab %d: the item 260, each column between its base and half again, within the window"):format(tab))
	if tab == 4 then
		eq(total < ns.UI.LIST_WIDTH - 200, true, "Yours: room left empty on the right, not stretched into")
	end
end
-- Options on Signals: the type and the columns, no limits it does not ask.
views:SetTab(1, true)
local offered = {}
for _, element in ipairs(optionsMenu:GenerateMenu().elements) do offered[#offered + 1] = element.text end
eq(table.concat(offered, ", "), "Type, Columns", "Signals offers only what narrows it")
views:SetTab(2, true)


-- The recipes panel under the list: empty until a reagent is clicked.
local recipeBox
for _, frame in ipairs(Stub.frames) do
	if frame.template == "WowScrollBoxList" and frame.parent == box.parent and frame ~= box then recipeBox = frame end
end
eq(#recipeBox.provider.list, 0, "no recipes before a reagent is clicked")
box.rows[1].scripts.OnClick(box.rows[1], "LeftButton")
local function RecipeRow(index)
	local texts = {}
	for i, cell in ipairs(recipeBox.rows[index].cells) do texts[i] = cell.text end
	return table.concat(texts, " | ")
end
eq(#recipeBox.provider.list, 2, "clicking Oil O lists the two recipes it goes into")
-- Elixir E: 2 a craft, 190 sold a day, crafters can pay 3085.5. Cloth C: 1 a craft, 500 a day,
-- but 40c x 0.95 = 38c is less than the 55c Oil O costs.
eq(RecipeRow(1), "Elixir E | Alchemy | 2 | 1 | 65s | 3.8g | 190 | 30.9s | 380 | Yes", "the recipe that counts")
eq(RecipeRow(2), "Cloth C | Tailoring | 1 | 1 | 40c | 40c | 500 | 38c | 500 | [Sells for less than it costs]",
	"and the one that does not, with why")
eq(box.rows[1].Selected.shown and not box.rows[2].Selected.shown, true, "the clicked reagent is marked, and only it")

local menu
for _, frame in ipairs(Stub.frames) do
	if frame.template == "WowStyle1FilterDropdownTemplate" then menu = frame end -- this tab's is the last made
end
local generated = menu:GenerateMenu()
local radio
for _, element in ipairs(generated.elements) do
	if element.text == "Cheaper than 0g 1s 0c" then radio = element end
end
eq(radio ~= nil, true, "Options offers price limits")
radio.setSelected()
eq(options.speculation.cheaperThan, 100, "choosing one is remembered")
eq(#box.provider.list, 2, "both are cheaper than 1s")
local typeMenu
for _, element in ipairs(menu:GenerateMenu().elements) do
	if element.text == "Type" then typeMenu = element end
end
local herbs
for _, element in ipairs(typeMenu.elements) do
	if element.text == "Herbs" then herbs = element end
end
eq(typeMenu.elements[1].text .. ", " .. #typeMenu.elements, "Any type, 14", "Options offers every type, and any")
herbs.setSelected()
eq(options.speculation.type .. " " .. #box.provider.list, "Herbs 1", "choosing herbs lists Herb A only")
typeMenu.elements[1].setSelected()
eq(options.speculation.type == nil and #box.provider.list == 2, true, "and any type lists both again")

-- An item chosen on one page is chosen on the others -------------------------------------
-- The first list a page built: Holdings' own, before its weeks.
local function FirstBox(from)
	for index = from + 1, #Stub.frames do
		if Stub.frames[index].template == "WowScrollBoxList" then return Stub.frames[index] end
	end
end
local function BoxWith(test)
	for _, frame in ipairs(Stub.frames) do
		if frame.template == "WowScrollBoxList" and frame.provider and frame.provider.list[1] and test(frame.provider.list[1]) then
			return frame
		end
	end
end
local function Chosen(listBox)
	local names = {}
	for _, row in ipairs(listBox.rows or {}) do
		if row.Selected:IsShown() then names[#names + 1] = row.entry.name end
	end
	return table.concat(names, ", ")
end
local function ClickItem(listBox, itemID)
	for _, row in ipairs(listBox.rows) do
		if row.entry.item == itemID or (row.entry.recipe and row.entry.recipe.product == itemID) then
			row.scripts.OnClick(row, "LeftButton")
			return
		end
	end
	error("no row of item " .. itemID)
end
local before = #Stub.frames
SlashCmdList.TRADEWINDS("holdings")
local holdings = FirstBox(before)
eq(Chosen(holdings), "", "Holdings: nothing chosen yet")
ClickItem(holdings, 103)
eq(Chosen(holdings), "Oil O", "Oil O chosen in Holdings")
SlashCmdList.TRADEWINDS("spec")
eq(Chosen(box) .. " " .. tostring(box.scrolledTo and box.scrolledTo.item), "Oil O 103",
	"and in Speculation, scrolled to")
SlashCmdList.TRADEWINDS("alchemy")
local crafting = BoxWith(function(entry) return entry.recipe ~= nil end)
eq(Chosen(crafting), "Oil O", "and in Crafting, the recipe making it")
-- Herb A chosen in Speculation: Holdings lists none, so chooses nothing; back on Speculation,
-- a second click on it chooses nothing anywhere.
SlashCmdList.TRADEWINDS("spec")
ClickItem(box, 100)
eq(Chosen(box), "Herb A", "Herb A chosen in Speculation")
SlashCmdList.TRADEWINDS("holdings")
eq(Chosen(holdings), "", "Holdings has none of it: nothing chosen there")
SlashCmdList.TRADEWINDS("alchemy")
eq(Chosen(crafting), "", "nor in Crafting, which makes none")
SlashCmdList.TRADEWINDS("spec")
ClickItem(box, 100)
eq(Chosen(box), "", "a second click on Herb A: none chosen")

-- Hourly ceilings: what the daily history averages away ----------------------------------
-- An hourly scan saw Oil O's cheapest reach 4s, and units leave while it cost 3s.
houses["us-rppvp-alliance"].ceilings = "103:400:300"
local hourly = Stub.LoadAddon(addonDir, dataDir)
Tradewinds_Prices.houses = houses
TradewindsDB = nil
Stub.Fire("ADDON_LOADED", "Tradewinds")
Stub.Fire("PLAYER_LOGIN")
TradewindsDB.options.basis = 1 -- the market value these sums are worked on
local ceiled = hourly.Speculation:List({ cheaperThan = 1000, notYet = false, wave = false, craftable = false, busy = true, search = "" })
hourly.Market:Sort(ceiled, "canPay", true)
eq(ceiled[1].hourHigh .. " " .. ceiled[1].paid, "400 300", "the hourly ceilings are read")
eq(ceiled[1].peakTimes, 300 / 55, "a sale within the hour at 3s, over the middle spike day's 2s 50c, is the peak")
TradewindsDB.options.speculation.view = "price"
SlashCmdList.TRADEWINDS("spec")
local hourBox
for _, frame in ipairs(Stub.frames) do
	if frame.template == "WowScrollBoxList" then hourBox = frame end
end
hourBox.rows[1].scripts.OnEnter(hourBox.rows[1])
eq(table.concat(Stub.tooltip, " / "):find("Hourly high 0g 4s 0c; sold at 0g 3s 0c", 1, true) ~= nil,
	true, "and the tooltip tells what they saw")

-- A product made two ways counts only toward the cheaper -------------------------------------
-- Transmute O makes one Oil O from one of reagent 106, at 40c; Oil O's own recipe makes two
-- from one Herb A, at 10c each. Crafters make Oil O from Herb A, so 106 gets no use from it.
local twoWays = Stub.LoadAddon(addonDir, dataDir, function(name)
	if name == "Recipes.lua" then
		table.insert(Tradewinds_Recipes.recipes, { "Transmute O", "alchemy", 103, 1, { { 106, 1 } }, 9010, nil, 60, 90, nil })
	elseif name == "Sources.lua" then
		Tradewinds_Sources.cooldowns = {} -- the fixture gives Oil O's own recipe one
	end
end)
Tradewinds_Prices.houses = houses
TradewindsDB = nil
Stub.Fire("ADDON_LOADED", "Tradewinds")
Stub.Fire("PLAYER_LOGIN")
TradewindsDB.options.basis = 1 -- the market value these sums are worked on
eq(#twoWays.Market:RecipesMaking(103), 2, "Oil O is made two ways")
local everything = twoWays.Speculation:List({ cheaperThan = 0, notYet = false, wave = false, craftable = false, busy = false, search = "" })
local uses = {}
for _, entry in ipairs(everything) do
	local names = {}
	for _, use in ipairs(entry.uses) do names[#names + 1] = use.name end
	uses[entry.item] = table.concat(names, ", ")
end
eq(uses[106], "Mystery M", "reagent 106: no use as Oil O, which is cheaper made from Herb A")
eq(uses[100], "Oil O, Potion P, Batch B", "Herb A keeps Oil O")

-- Transmute E makes an Elixir E from one Cloth C (40c), far cheaper than two Oil O and a
-- vial (114c). Without a cooldown it is how Elixir E gets made: Cloth C gains the use, and
-- Oil O loses it. With a cooldown of an hour, Elixir E is still made from Oil O.
local function UsesWithTransmute(cooldown)
	local loaded = Stub.LoadAddon(addonDir, dataDir, function(name)
		if name == "Recipes.lua" then
			table.insert(Tradewinds_Recipes.recipes, { "Transmute E", "alchemy", 104, 1, { { 108, 1 } }, 9010, nil, 60, 90, nil })
		elseif name == "Sources.lua" then
			Tradewinds_Sources.cooldowns = { [9010] = cooldown }
		end
	end)
	Tradewinds_Prices.houses = houses
	TradewindsDB = nil
	Stub.Fire("ADDON_LOADED", "Tradewinds")
	Stub.Fire("PLAYER_LOGIN")
	TradewindsDB.options.basis = 1 -- the market value these sums are worked on
	local found = {}
	for _, entry in ipairs(loaded.Speculation:List({ cheaperThan = 0, notYet = false, wave = false, craftable = false, busy = false, search = "" })) do
		local names = {}
		for _, use in ipairs(entry.uses) do names[#names + 1] = use.name end
		found[entry.item] = table.concat(names, ", ")
	end
	return found, loaded
end
local free = UsesWithTransmute(nil)
eq(free[108], "Elixir E", "without a cooldown the transmute makes Elixir E, from Cloth C")
-- Oil O has no use left, and no room: it stays listed only by its six spike days.
eq(free[103], "", "and Oil O makes none: listed by its spikes alone, with no use")
local capped, loaded = UsesWithTransmute(3600)
eq(loaded.Market:RecipeOfSpell(9010).cooldown, 3600, "the transmute's cooldown is read")
eq(capped[108], nil, "with a cooldown of an hour, Cloth C gets no use from it")
eq(capped[103], "Elixir E", "and Elixir E is made from Oil O")


-- Both ways of making Oil O with a cooldown, as Essence of Earth is made from Essence of
-- Fire or Living Essence: only the cheaper, Herb A's at 10c an oil against 106's 40c,
-- counts. Each counted toward every product its way makes, before.
local bothCapped = Stub.LoadAddon(addonDir, dataDir, function(name)
	if name == "Recipes.lua" then
		table.insert(Tradewinds_Recipes.recipes, { "Transmute O", "alchemy", 103, 1, { { 106, 1 } }, 9010, nil, 60, 90, nil })
	elseif name == "Sources.lua" then
		Tradewinds_Sources.cooldowns[9010] = 3600
	end
end)
Tradewinds_Prices.houses = houses
TradewindsDB = nil
Stub.Fire("ADDON_LOADED", "Tradewinds")
Stub.Fire("PLAYER_LOGIN")
TradewindsDB.options.basis = 1 -- the market value these sums are worked on
eq(bothCapped.Market:RecipeOfSpell(9002).cooldown ~= nil and bothCapped.Market:RecipeOfSpell(9010).cooldown ~= nil, true,
	"both ways have a cooldown")
local cappedUses = {}
for _, entry in ipairs(bothCapped.Speculation:List({ cheaperThan = 0, notYet = false, wave = false, craftable = false, busy = false, search = "" })) do
	local names = {}
	for _, use in ipairs(entry.uses) do names[#names + 1] = use.name end
	cappedUses[entry.item] = table.concat(names, ", ")
end
eq(cappedUses[106], "Mystery M", "reagent 106: no use as Oil O, the dearer of two capped ways")
eq(cappedUses[100], "Oil O, Potion P, Batch B", "Herb A keeps Oil O")

io.write(("%d checks, %d failed\n"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
