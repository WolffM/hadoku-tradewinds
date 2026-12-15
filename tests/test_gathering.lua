-- The Gathering tab, under plain Lua 5.1: zones priced by what their nodes, casts and
-- skinnings give, the route through a zone's best spots, the character's level and skills,
-- Luremaster, the loops that note what was gathered, and the page with its map.
-- Usage: lua tests/test_gathering.lua <addon dir> <fixture dir>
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

local ns = Stub.LoadAddon(addonDir, dataDir)
-- Herb A usually goes for 200 in the Alliance house.
Tradewinds_Prices.houses["us-rppvp-alliance"].usual = "100:200:14:0"
Stub.mapLevels[1433] = { 20, 30 }
Stub.spellNames[2366], Stub.spellNames[2575] = "Herbalism", "Mining"
Stub.Fire("ADDON_LOADED", "Tradewinds")
Stub.Fire("PLAYER_LOGIN")
local Gathering, Market = ns.Gathering, ns.Market
Market:LoadHouse(ns.ActiveHouseKey())

local function Place(entries, kind)
	for _, entry in ipairs(entries) do
		if entry.kind == kind then return entry end
	end
end
local function List(fit)
	return Gathering:List({ fit = fit, search = "" })
end

------------------------------------------------------------------------
-- Every way, the character's level and skills left out
------------------------------------------------------------------------
-- At the lowest buyout, after the 5% cut: Herb A 180 -> 171, Oil O 480 -> 456, Mystery M
-- 90 -> 85.5, Cloth C 2000 -> 1900, Potion P 900 -> 855.
local entries = List(false)
eq(#entries, 4, "zone 1433 has herbs, ore, skins and fish")
local herb = Place(entries, "herb")
-- A Herb Patch is 2 x 171 = 342, a Rare Bloom 171 + 0.5 x 456 = 399. Four Patches and half a
-- Bloom up: 1368 + 199.5 = 1567.5 over 4.5 nodes.
eq(herb.perNode, 1567.5 / 4.5, "herbs: 348.33 a node, the Patches and half a Bloom")
eq(herb.nodes, 4.5, "4.5 nodes up at once")
eq(herb.skill, 1, "the best node, the Patches, asks skill 1")
-- Herb A now 171 against its usual 190, the only item with a usual price: 10% under.
eq(herb.vsUsual, -0.1, "its loot 10% under usual")
eq(herb.top, "Herb A, Oil O", "Herb A first, then Oil O")
-- The route: the corners at (300, 200), (2700, 200), (2700, 1800), (300, 1800) yards and the
-- middle at (1500, 1000). The shortest round goes about the edge and through the middle
-- between two corners 2400 apart: 1600 + 1600 + 2400 + 2 x sqrt(1200^2 + 800^2) = 8484.44.
local route = {}
for index, stop in ipairs(herb.route) do route[index] = stop.x .. "," .. stop.y end
eq(table.concat(route, " "), "100,100 100,900 500,500 900,900 900,100",
	"from the richest, westmost corner: down, through the middle, round")
local length = 5600 + 2 * math.sqrt(1200 ^ 2 + 800 ^ 2)
eq(herb.length, length, "8484.44 yards a lap")
-- Level 60 rides at 11.2 yards a second, and gathers 4.5 nodes at 4 seconds each.
local lap = length / 11.2 + 18
eq(herb.lap, lap, "757.5 seconds riding and 18 gathering")
eq(herb.perHour, 1567.5 / lap * 3600, "an hour: 4.64 laps of 1567.5")
-- Two Copper Veins at one spot, 3 x 85.5 each: a lap of 18 seconds waits for the five
-- minutes a node takes to come back.
local ore = Place(entries, "ore")
eq(ore.perNode .. " " .. ore.lap, "256.5 300", "a vein 256.5; a lap no shorter than 5 minutes")
eq(ore.perHour, 513 / 300 * 3600, "12 laps of 513 an hour")
-- A cast's catch, 85.5, every 15 seconds.
local fish = Place(entries, "fish")
eq(fish.perNode .. " " .. fish.perHour, "85.5 20520", "fishing: 85.5 a cast, 240 casts an hour")
-- Four creatures give Cloth C (1900), two Potion P (855): 9310 over 6 a skinning, one each 40s.
local skin = Place(entries, "skin")
eq(skin.perNode, 9310 / 6, "skinning: 1551.67 a creature")
eq(skin.perHour, 9310 / 6 * 90, "90 an hour")

-- Luremaster 2/2: half a fish more a cast, with a lure on.
Stub.legacyRanks[110293] = 2
fish = Place(List(false), "fish")
eq(fish.perNode .. " " .. fish.extra, "128.25 0.5", "Luremaster 2/2: 85.5 x 1.5")
Stub.legacyRanks[110293] = nil

------------------------------------------------------------------------
-- The character's level and skills
------------------------------------------------------------------------
-- Herbalism 150 and Skinning 150, Fishing 1, no Mining.
Stub.professions = { 182, 393, 356 }
Stub.professionRank = { [182] = 150, [393] = 150, [356] = 1 }
entries = List(true)
eq(Place(entries, "ore"), nil, "no Mining, no ore")
herb = Place(entries, "herb")
-- The Bloom asks 200: four Patches alone, round the edge, 8000 yards and 16 seconds.
eq(herb.perNode .. " " .. herb.nodes, "342 4", "herbs: the Patches only")
eq(herb.perHour, 1368 / (8000 / 11.2 + 16) * 3600, "an hour of the four corners")
eq(Place(entries, "skin").perNode, 1900, "skinning 150: the creatures at 100 only")
eq(Place(entries, "fish") ~= nil, true, "fishing 1 reaches the zone's waters")
-- A zone for levels 20 to 30 is beyond a level 10.
Stub.character.level = 10
eq(#List(true) .. " " .. #List(false), "0 4", "level 10: none of the zone; all of it without the tick")
Stub.character.level = 60

------------------------------------------------------------------------
-- Loops
------------------------------------------------------------------------
local loops = ns.db.gathering.loops
Stub.playerMap, Stub.playerPosition = 1433, { 0.1, 0.1 }
local function Gather(node, spell, loot)
	Stub.Fire("UNIT_SPELLCAST_SENT", "player", node, "Cast", spell)
	Stub.loot = loot
	Stub.Fire("LOOT_OPENED", false, false)
end
Gather("Herb Patch", 2366, { { 100, 3 } })
eq(#loops, 0, "nothing is noted without a loop")

Gathering:Start()
local loop = loops[1]
eq(loop.who .. " " .. tostring(Gathering:Running() == loop), Stub.character.guid .. " true", "a loop of this character runs")
Gather("Herb Patch", 2366, { { 100, 3 } })
local visit = loop.visits[1]
eq(("%s %s %s %s %s %d"):format(visit.zone, visit.kind, visit.node, visit.x, visit.y, visit.loot[100]),
	"1433 herb Herb Patch 0.1 0.1 3", "a herb: where, which node, what it gave")
-- A vein mined three times, where the character stands: one visit.
Stub.playerPosition = { 0.5, 0.1 }
for _ = 1, 3 do
	Gather("Copper Vein", 2575, { { 105, 1 } })
end
visit = loop.visits[2]
eq(#loop.visits .. " " .. visit.kind .. " " .. visit.opens .. " " .. visit.loot[105], "2 ore 3 3", "three loots of one vein, one visit")
-- A loot no gathering cast came before (a chest, a creature) is not gathering.
Stub.loot = { { 108, 1 } }
Stub.Fire("LOOT_OPENED", false, false)
eq(#loop.visits, 2, "a loot without a gathering cast is left out")
-- A catch is known by the loot window alone.
Stub.fishing, Stub.loot = true, { { 105, 1 } }
Stub.Fire("LOOT_OPENED", false, false)
Stub.fishing = false
eq(#loop.visits .. " " .. loop.visits[3].kind, "3 fish", "a catch")
Gathering:Stop()
eq(tostring(Gathering:Running()) .. " " .. tostring(loop.stop ~= nil), "nil true", "stopped")
loop.start = loop.stop - 1800

-- A second loop: nine more Herb Patches, three Herb A each, at spots apart. With ten seen,
-- a Patch is priced by what it gave: 3 x 171 = 513 a visit.
Gathering:Start()
for index = 1, 9 do
	Stub.playerPosition = { 0.1 * index, 0.9 }
	Gather("Herb Patch", 2366, { { 100, 3 } })
end
loops[2].start = time() - 900
herb = Place(List(false), "herb")
eq(herb.perNode, (513 * 4 + 199.5) / 4.5, "a Patch at the 513 ten visits gave")
eq(herb.seenNodes, 1, "one node priced by what loops saw")
-- Yours: the first loop's half hour goes a third to each of its herb, vein and catch; the
-- second's 15 minutes to herbs. Herbs: 30 Herb A (5130) in 1500 seconds.
eq(herb.yours, 30 * 171 / 1500 * 3600, "your herbs: 12,312 an hour")
eq(Place(List(false), "ore").yours, 3 * 85.5 / 600 * 3600, "your ore: 256.5 in 10 minutes")
Gathering:Stop()

------------------------------------------------------------------------
-- The page
------------------------------------------------------------------------
Stub.mapArt[1433] = { layer = { layerWidth = 1002, layerHeight = 668, tileWidth = 256, tileHeight = 256 },
	textures = { 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12 } }
SlashCmdList.TRADEWINDS("gather")
eq(TradewindsFrame.shown, true, "/tw gather opens the window")
local box
for _, frame in ipairs(Stub.frames) do
	if frame.template == "WowScrollBoxList" and frame.provider and frame.provider.list[1]
		and frame.provider.list[1].kindLabel then box = frame end
end
local kinds = {}
for index, entry in ipairs(box.provider.list) do kinds[index] = entry.kind end
-- My level & skill is ticked to begin with: no ore. By the hour: skinning; fishing, 20,520;
-- herbs, the four Patches at 513 round the edge, 2052 a lap of 730.29 seconds: 10,115.5.
eq(table.concat(kinds, " "), "skin fish herb", "the rows by their hour")
eq(box.rows[1].cells[2].text .. " " .. box.rows[1].cells[3].text, "Skinning 20-30", "the way and the zone's levels")
local title
for _, frame in ipairs(Stub.frames) do
	if frame.kind == "FontString" and frame.text and frame.text:find("Zone Z1433 · ", 1, true) then title = frame end
end
eq(title.text, "1/3  Zone Z1433 · Skinning", "the map shows the best, first of three")
-- A click on the herbs: they go on the map, with their route, and the waypoint goes on the
-- richest spot, the westmost corner.
box.rows[3].scripts.OnClick(box.rows[3], "LeftButton")
eq(title.text, "3/3  Zone Z1433 · Herbalism", "the herbs on the map")
eq(("%d %.1f %.1f %s"):format(Stub.waypoint.uiMapID, Stub.waypoint.x, Stub.waypoint.y, tostring(Stub.superTracked)),
	"1433 0.1 0.1 true", "the waypoint on the richest corner, tracked")
local tiles, lines = 0, 0
for _, frame in ipairs(Stub.frames) do
	if frame.kind == "Texture" and type(frame.texture) == "number" then tiles = tiles + 1 end
	if frame.kind == "Line" and frame.shown then lines = lines + 1 end
end
eq(tiles .. " " .. lines, "12 4", "the zone's 12 map tiles; a line round the four corners")
-- The arrows flip through the best rows.
local forward
for _, frame in ipairs(Stub.frames) do
	if frame.template == "UIPanelButtonTemplate" and frame.text == ">" then forward = frame end
end
forward.scripts.OnClick(forward)
eq(title.text, "1/3  Zone Z1433 · Skinning", "> shows the next, round to the first")
forward.scripts.OnClick(forward)
eq(title.text, "2/3  Zone Z1433 · Fishing", "and on")

io.write(("%d checks, %d failed\n"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
