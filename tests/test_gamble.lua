-- The Gamble tab, under plain Lua 5.1: turn-ins for a box, what they cost at auction against
-- what the box holds, worked against hand-made numbers, then the page that shows it.
-- Usage: lua tests/test_gamble.lua <addon dir> <fixture dir>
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

-- Four turn-ins and two boxes.
-- 7001, for either side: 10 Herb A for box 960, after quests 6999 and 7000. The box rolls four
--   times: two Oil O half the time; an Elixir E (10%) or five Cloth C (40%), never both; an item
--   nobody knows, always; a Potion P 5% of the time; gear (Batch B stands in) a vendor pays 8
--   for, a quarter of the time.
-- 7002, the Alliance's: 100 Cloth C and 200 Oil O for box 961, which always holds ten Herb A.
-- 7003, the Horde's, for the same box. 7004 takes an item nobody lists.
local ns = Stub.LoadAddon(addonDir, dataDir, function(name)
	if name == "Recipes.lua" then
		local items = Tradewinds_Recipes.items
		items[960] = { "Box of Oils", 1, 15, 0 }
		items[961] = { "Sack of Herbs", 1, 15, 0 }
	elseif name == "Sources.lua" then
		Tradewinds_Sources.gambles = {
			bets = {
				[7001] = { name = "Herbs for Oil", box = 960, cost = { { 100, 10 } }, npc = 77, at = { 1433, 50, 25 }, level = 30,
					after = { 6999, 7000 } },
				[7002] = { name = "Cloth for the Guard", box = 961, cost = { { 108, 100 }, { 103, 200 } }, side = "A" },
				[7003] = { name = "Cloth for the Horde", box = 961, cost = { { 108, 100 } }, side = "H" },
				[7004] = { box = 961, cost = { { 777, 1 } } },
			},
			boxes = {
				[960] = { { { 103, 0.5, 2 } }, { { 104, 0.1, 1 }, { 108, 0.4, 5 } }, { { 999, 1, 1 } }, { { 102, 0.05, 1 } },
					{ { 105, 0.25, 1, 8 } } },
				[961] = { { { 100, 1, 10 } } },
			},
			quests = { [6999] = "A Druid's Errand" },
		}
	end
end)
-- id:market:lowest:median:listed:sold. Nobody lists a Potion P; it usually goes for 600. The
-- gear is listed at 5000, which counts for nothing: it goes to the vendor.
local house = Tradewinds_Prices.houses["us-rppvp-alliance"]
house.data = "100:20:18:22:2000:900;103:50:40:52:100:800;104:1000:1000:1000:5:1;108:40:40:40:3000:500;105:5000:5000:5000:1:1"
house.usual = "102:600:14:0"
Stub.questTitles[7000] = "Oil Research"
Stub.questTitles[7004] = "Odd Jobs"
Stub.questsDone[6999] = true
Stub.Fire("ADDON_LOADED", "Tradewinds")
Stub.Fire("PLAYER_LOGIN")
local Gamble = ns.Gamble

local function List(filter)
	local found = Gamble:List({ listed = filter.listed, search = filter.search or "" })
	ns.Market:Sort(found, "profit", true)
	return found
end
local function Keys(found)
	local keys = {}
	for index, entry in ipairs(found) do keys[index] = entry.quest end
	return table.concat(keys, " ")
end

-- The list ------------------------------------------------------------------------------
-- What a find fetches is its cheapest listing after the 5% cut: Oil O 40 -> 38, Elixir E
-- 1000 -> 950, Cloth C 40 -> 38, Herb A 18 -> 17.1; a Potion P, unlisted, its usual 600 -> 570.
-- 7001 costs 10 Herb A at their market value, 20: 200. Its box, on average:
--   0.5 x 2 x 38 = 38, 0.1 x 950 = 95, 0.4 x 5 x 38 = 76, 0.05 x 570 = 28.5, and the gear at
--   the vendor's 8, 0.25 x 8 = 2: 239.5, 39.5 over.
--   It pays its 200 with a Potion (570), an Elixir (950), or Cloth and Oil together (190 + 76);
--   Cloth alone (190) or Oil alone (76) do not, with the gear's 8 or without. Without a Potion: 0.1 + 0.4 x 0.5 = 0.3; so
--   0.05 + 0.95 x 0.3 = 0.335.
-- 7002 costs 100 x 40 + 200 x 50 = 14000, with only 100 Oil O listed; its box is ten Herb A,
--   171: 13829 under, and it never pays.
local all = List({})
eq(Keys(all), "7001 7002 7004", "the Alliance's bets and those of both, the best first; one with no cost last")
local oil, cloth, odd = all[1], all[2], all[3]
eq(oil.name .. ", " .. oil.takesText .. ", " .. oil.cost .. ", " .. oil.boxName, "Herbs for Oil, 10 x Herb A, 200, Box of Oils",
	"7001: what it takes, at market value, and its box")
eq(oil.pays, 239.5, "7001: an average box, its gear at what a vendor pays")
eq(oil.profit, 39.5, "7001: over its cost")
eq(oil.win, 0.335, "7001: the chance a box pays its cost")
eq(oil.bestName .. " " .. oil.bestWorth .. " " .. #oil.finds, "Elixir E 950 5", "7001: its dearest find, of five: four the house takes and the gear")
eq(oil.finds[2].item .. " " .. oil.finds[2].worth .. " " .. oil.finds[3].item .. " " .. oil.finds[3].worth, "102 570 108 190",
	"then a Potion P at its usual price, and five Cloth C")
eq(oil.place .. " " .. oil.firstName .. " " .. tostring(oil.ready), "Zone Z1433 Oil Research false",
	"7001: where, and the quest before it, not done")
eq(cloth.cost .. " " .. cloth.pays .. " " .. cloth.profit .. " " .. cloth.win .. " " .. tostring(cloth.short),
	"14000 171 -13829 0 true", "7002: too few Oil O listed, and a box that never pays")
eq(tostring(cloth.first) .. " " .. tostring(cloth.ready) .. " " .. tostring(cloth.place), "nil true nil", "7002: no quest before it, no place known")
eq(odd.name .. " " .. tostring(odd.cost) .. " " .. tostring(odd.profit) .. " " .. tostring(odd.win), "Odd Jobs nil nil nil",
	"7004: named by the game; what it takes is not listed, so no cost, profit or chance")
eq(Keys(List({ listed = true })), "7001 7002", "only what the auction house lists")
eq(Keys(List({ search = "oil o" })), "7002", "search by what it takes")
eq(Keys(List({ search = "box of" })), "7001", "and by the box")
Stub.questsDone[7000] = true
eq(List({})[1].ready, true, "7001: ready once the quest before it is done")
Stub.questsDone[7000] = nil

-- The chance alone: a box of two coins, each 60 half the time. It pays 100 only with both, a
-- quarter of the time; 60, three times in four; 121, never.
local coins = { { { 1, 0.5, 1 } }, { { 1, 0.5, 1 } } }
local function Sixty() return 60 end
eq(Gamble.Win(coins, Sixty, 100) .. " " .. Gamble.Win(coins, Sixty, 60) .. " " .. Gamble.Win(coins, Sixty, 121), "0.25 0.75 0",
	"the chance two coins of 60 pay 100, 60 and 121")
eq(tostring(Gamble.Win(coins, Sixty, nil)), "nil", "no cost, no chance")

-- The page ------------------------------------------------------------------------------
SlashCmdList.TRADEWINDS("gamble")
eq(TradewindsFrame.selectedTab .. " of " .. TradewindsFrame.numTabs .. " " .. tostring(ns.db.options.gambleTab), "10 of 11 true",
	"/tw gamble opens the tenth tab of eleven, and switches it on")
local box
for _, frame in ipairs(Stub.frames) do
	if frame.template == "WowScrollBoxList" then box = frame end
end
local function Row(index)
	local cells = {}
	for i, cell in ipairs(box.rows[index].cells) do cells[i] = cell.text end
	return table.concat(cells, " | ")
end
-- Only what the house lists, to begin with: 7001 and 7002.
eq(#box.provider.list, 2, "two rows: 7004 is left out until Options shows it")
-- 200 is 2s, 239.5 2.4s, 39.5 over 40c in green, 33.5% 34%, the Elixir's 950 9.5s.
eq(Row(1), "Herbs for Oil | 10 x Herb A | 2s | 2.4s | " .. GREEN_FONT_COLOR:WrapTextInColorCode("40c")
	.. " | 34% | 9.5s Elixir E | Zone Z1433 | Oil Research",
	"a row: turn-in, what it takes, cost, an average box, profit, chance, dearest find, where, the quest first")
eq(box.rows[2].cells[2].text, RED_FONT_COLOR:WrapTextInColorCode("100 x Cloth C, 200 x Oil O"), "too few listed shows red")
Stub.questsDone[7000] = true
ns.UI:Refresh(true)
eq(box.rows[1].cells[9].text, GREEN_FONT_COLOR:WrapTextInColorCode("Oil Research"), "the quest first shows green once done")
Stub.questsDone[7000] = nil

-- The tooltip: what it takes, who takes it, the quests first, and the box's finds.
Stub.npcNames[77] = "Oilman Ott"
box.rows[1].scripts.OnEnter(box.rows[1])
local tip = table.concat(Stub.tooltip, " / ")
eq(tip:find("10 Herb A: 0g 2s 0c, 2000 listed", 1, true) ~= nil, true, "the tooltip: what it takes and how many are listed")
eq(tip:find("Hand in: Oilman Ott, Zone Z1433 50.0, 25.0", 1, true) ~= nil, true, "who takes it and where")
eq(tip:find("Quests first / A Druid's Errand (done) / Oil Research", 1, true) ~= nil, true, "the quests before it, the done marked")
eq(tip:find("Box of Oils", 1, true) ~= nil, true, "its box")
eq(tip:find("25%  Batch B (vendor)", 1, true) ~= nil, true, "gear among its finds is marked as the vendor's")

-- A click sets the game's waypoint on who takes it.
box.rows[1].scripts.OnClick(box.rows[1], "LeftButton")
eq(Stub.waypoint.uiMapID .. " " .. Stub.waypoint.x .. " " .. Stub.waypoint.y .. " " .. tostring(Stub.superTracked), "1433 0.5 0.25 true",
	"a click: the waypoint at 50, 25 of its zone")
Stub.waypoint = nil
box.rows[2].scripts.OnClick(box.rows[2], "LeftButton")
eq(tostring(Stub.waypoint), "nil", "none where the place is not known")

io.write(("%d checks, %d failed\n"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
