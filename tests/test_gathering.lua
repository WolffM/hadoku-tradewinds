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
-- The route: the zone is 1200 by 800 yards, its grid's cells 20 yards a side, a step aslant
-- 28.28. The corners A (cell 6 across, 4 down), B (54, 4), C (54, 36), D (6, 36) and the
-- middle E (30, 20), half a Bloom. The ground is open but for a ridge under row 20 from the
-- west edge to column 25. Over the ground A-B and C-D are 48 cells, 960 yards; B-C 32, 640;
-- E to each corner 16 aslant and 8 straight, 612.5. A-D goes round the ridge's end: 16 aslant
-- and 4 straight, one down, 15 aslant and 5 back, 1076.8, past the 1000 a leg may be, as corner
-- to corner is (1225.1). Level 60 rides 11.2 yards a second; a lap is 5 minutes at least.
-- Grown from A, the richest, westmost and northmost. B there and back: 1920 yards, a lap of
-- 300 s, 684 x 12 = 8208 an hour, its 342 for 175.4 s of its own; E gives 199.5 for 111.4 s,
-- less. Then E between A and B, 612.5 x 2 - 960 = 265.1 more: 883.5 a lap, 10,602. Then C
-- between E and B, 640 more: 1225.5, 14,706. Then D between E and C, 960 more: 3785.1 yards,
-- 338 s riding and 4.5 nodes at 4 s: 356 s for 1567.5, 15,853.
local route = {}
for index, stop in ipairs(herb.route) do route[index] = stop.x .. "," .. stop.y end
eq(table.concat(route, " "), "100,100 500,500 100,900 900,900 900,100",
	"from the richest, westmost corner, through the middle and round; not over the ridge")
local length = 960 + 640 + 960 + 2 * (16 * math.sqrt(800) + 160)
eq(("%.3f"):format(herb.length), ("%.3f"):format(length), "3785.1 yards a lap")
-- Round the ridge's end from (6, 16) to (6, 24): 4 aslant and 16 straight to (26, 20), one
-- down, 3 aslant and 17 back: 878 yards, a way with turns in it.
local yards, way = Gathering.Way(Tradewinds_Sources.gathering.places[1433].walk, { 1200, 800 }, { x = 100, y = 410 }, { x = 100, y = 610 })
eq(("%.2f %s"):format(yards, tostring(#way > 2)), ("%.2f true"):format(7 * math.sqrt(800) + 34 * 20), "round the ridge's end: 878 yards")
length = herb.length
-- Two foes of 28 stand by C's Patch. A level 60 is attacked from 5 yards, the least, so of
-- the two within 30 yards (5 / 30) squared are fought, 5 seconds each, the least: 0.28 s a lap.
local fight = 2 * (5 / 30) ^ 2 * 5
eq(("%.4f"):format(herb.fight), ("%.4f"):format(fight), "0.28 seconds a lap fighting the foes by one Patch")
local lap = length / 11.2 + 18 + fight
eq(herb.lap, lap, "338 seconds riding, 18 gathering and 0.28 fighting")
eq(herb.perHour, 1567.5 / lap * 3600, "an hour: 10.1 laps of 1567.5")
-- Two Copper Veins at one spot, 3 x 85.5 each: a lap of 18 seconds waits for the five
-- minutes a node takes to come back.
local ore = Place(entries, "ore")
eq(ore.perNode .. " " .. ore.lap, "256.5 300", "a vein 256.5; a lap no shorter than 5 minutes")
eq(ore.perHour, 513 / 300 * 3600, "12 laps of 513 an hour")
-- A cast's catch every 15 seconds, in the best of the zone's waters: its own give 85.5, area
-- 9001 half of that, area 9002 an Oil O, 456.
local fish = Place(entries, "fish")
eq(fish.perNode .. " " .. fish.perHour .. " " .. fish.water, "456 109440 9002", "fishing: 456 a cast in area 9002, 240 casts an hour")
eq(("%s %s, %s %s"):format(fish.spots[1].name, fish.spots[1].value, fish.spots[2].name, fish.spots[2].value),
	"Area A9002 456, Area A9001 42.75", "the waters with a catch of their own, the best first")
-- Four creatures give Cloth C (1900), two Potion P (855): 9310 over 6 a skinning, one each 40s.
local skin = Place(entries, "skin")
eq(skin.perNode, 9310 / 6, "skinning: 1551.67 a creature")
eq(skin.perHour, 9310 / 6 * 90, "90 an hour")

-- Luremaster 2/2: half a fish more a cast, with a lure on.
Stub.legacyRanks[110293] = 2
fish = Place(List(false), "fish")
eq(fish.perNode .. " " .. fish.extra, "684 0.5", "Luremaster 2/2: 456 x 1.5")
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
-- The Bloom asks 200: the four Patches alone. From A only B can be reached; C and D only
-- from each other and B, and from neither A nor B's leg back: A and B, 684 a lap of 300 s.
eq(herb.perNode .. " " .. herb.nodes, "342 4", "herbs: the Patches only")
eq(herb.perHour .. " " .. #herb.route, "8208 2", "an hour of two corners, there and back")
eq(Place(entries, "skin").perNode, 1900, "skinning 150: the creatures at 100 only")
-- Area 9002 asks fishing 150: the zone's own water, 85.5, is the best left, over area 9001's.
fish = Place(entries, "fish")
eq(fish.perNode .. " " .. tostring(fish.water) .. " " .. #fish.spots, "85.5 nil 1", "fishing 1: the zone's own waters, one lesser marked")
eq(Gathering:Pin(fish), false, "no waypoint where any water of the zone is the best")
-- A zone for levels 20 to 30 is beyond a level 10.
Stub.character.level = 10
eq(#List(true) .. " " .. #List(false), "0 4", "level 10: none of the zone; all of it without the tick")
-- The foes round the south-east Patch are 28: a level 30, not four levels over them, gathers
-- the other three. The zone's lowest are 20, so a level 22 does not fish there yet.
Stub.character.level = 30
eq(Place(List(true), "herb").nodes .. " " .. tostring(Place(List(true), "fish") ~= nil), "3 true", "level 30: the Patch among foes of 28 left out")
Stub.character.level = 22
eq(Place(List(true), "herb").nodes .. " " .. tostring(Place(List(true), "fish") ~= nil), "3 false", "level 22: herbs, no fishing among foes of 20")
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
eq(herb.yoursTotal .. " " .. herb.yours, 30 * 171 .. " " .. 30 * 171 / 1500 * 3600, "your herbs: 5,130 gathered, 12,312 an hour")
local ore = Place(List(false), "ore")
eq(ore.yoursTotal .. " " .. ore.yours, 3 * 85.5 .. " " .. 3 * 85.5 / 600 * 3600, "your ore: 256.5 in 10 minutes, 1,539 an hour")
-- Forever doubled a node's herbs on 2026-12-17 (1797555600). Were those ten Patches gathered
-- the second before, their Herb A counts twice, 6 each, as a Patch gives now: with an eleventh
-- giving 6 today, 66 over 11 visits, 6 x 171 = 1026 a visit. Yours is what was gathered: 36.
local times = {}
for _, noted in ipairs(loops) do
	for _, seen in ipairs(noted.visits) do
		if seen.node == "Herb Patch" then
			times[seen], seen.t = seen.t, 1797555600 - 1
		end
	end
end
Stub.playerPosition = { 0.95, 0.5 }
Gather("Herb Patch", 2366, { { 100, 6 } })
herb = Place(List(false), "herb")
eq(herb.perNode, (1026 * 4 + 199.5) / 4.5, "herbs gathered before the doubling count as a Patch gives now")
eq(herb.yoursTotal, 36 * 171, "yours as it was gathered")
table.remove(loops[2].visits)
for seen, t in pairs(times) do
	seen.t = t
end
eq(Place(List(false), "herb").perNode, (513 * 4 + 199.5) / 4.5, "and gathered since, as they were")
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
-- herbs, two Patches at 513, 1026 a lap of 300 seconds: 12,312.
eq(table.concat(kinds, " "), "skin fish herb", "the rows by their hour")
eq(box.rows[1].cells[2].text .. " " .. box.rows[1].cells[3].text, "Skins 20-30", "the way and the zone's levels")
local title
for _, frame in ipairs(Stub.frames) do
	if frame.kind == "FontString" and frame.text and frame.text:find("Zone Z1433 · ", 1, true) then title = frame end
end
eq(title.text, "1/3  Zone Z1433 · Skinning", "the map shows the best, first of three")
-- A click on the herbs: they go on the map, with their route, and the waypoint goes on the
-- richest spot, the westmost corner.
box.rows[3].scripts.OnClick(box.rows[3], "LeftButton")
eq(title.text, "3/3  Zone Z1433 · Herbalism", "the herbs on the map")
-- Under the map: the two corners, a Patch up at each, 960 yards apart (0.8 of 1,200) there and
-- back; the lap is the five minutes at least. The other two Patches are 640 yards off the way.
local note
for _, frame in ipairs(Stub.frames) do
	if frame.kind == "FontString" and frame.text and frame.text:find("yards a lap", 1, true) then note = frame end
end
eq(note.text, "2 stops, 2 nodes, 1920 yards a lap, 5 min with gathering", "the note under the map")
eq(("%d %.1f %.1f %s"):format(Stub.waypoint.uiMapID, Stub.waypoint.x, Stub.waypoint.y, tostring(Stub.superTracked)),
	"1433 0.1 0.1 true", "the waypoint on the richest corner, tracked")
-- A click on the map moves the waypoint to the stop of the route nearest it: of the two
-- shown, at 100,100 and 900,100, a click at 880,300 is by the second.
Gathering:PinNear(880, 300)
eq(("%.1f %.1f"):format(Stub.waypoint.x, Stub.waypoint.y), "0.9 0.1", "a click on the map: the waypoint on the nearest stop")
box.rows[3].scripts.OnClick(box.rows[3], "LeftButton")
eq(("%.1f %.1f"):format(Stub.waypoint.x, Stub.waypoint.y), "0.1 0.1", "the row again: back on the richest")
local tiles, lines = 0, 0
for _, frame in ipairs(Stub.frames) do
	if frame.kind == "Texture" and type(frame.texture) == "number" then tiles = tiles + 1 end
	if frame.kind == "Line" and frame.shown then lines = lines + 1 end
end
-- 12 tiles of the map, two of its overlay (300 wide: 256, then 44 of a 64 file), and the
-- three rows' icons; the herbs' route there and back, a line each way.
eq(tiles .. " " .. lines, "17 2", "the zone's map tiles and overlay; the line between two corners")
local overlay
for _, frame in ipairs(Stub.frames) do
	if frame.kind == "Texture" and frame.texture == 92 then overlay = frame end
end
eq(("%.4f %.4f"):format(overlay.texCoord[2], overlay.texCoord[4]), "0.6875 0.7812", "the overlay's last tile cut: 44 of 64, 200 of 256")
eq(box.rows[1].Icon.texture, 12345, "a zone's row shows its Explore achievement's icon")
-- The arrows flip through the best rows.
local forward
for _, frame in ipairs(Stub.frames) do
	if frame.template == "UIPanelButtonTemplate" and frame.text == ">" then forward = frame end
end
forward.scripts.OnClick(forward)
eq(title.text, "1/3  Zone Z1433 · Skinning", "> shows the next, round to the first")
forward.scripts.OnClick(forward)
eq(title.text, "2/3  Zone Z1433 · Fishing", "and on")

-- A lap shorter than the five minutes makes every stop free: of those the route takes what is
-- near before what is rich. The richest spot, 31 of 10 a herb every 5 yards east of it, and
-- one of 50 that is 450 yards south: the lap with the 29 nearest is 290 yards and 30 herbs,
-- 290 / 11.2 + 30 x 4 = 146 s, so the route fills to its 30 stops before the far one's turn.
local line = { { x = 500, y = 500, n = 1, parts = { { value = 100, respawn = 300 } } },
	{ x = 500, y = 950, n = 1, parts = { { value = 50, respawn = 300 } } } }
for index = 1, 31 do
	line[#line + 1] = { x = 500 + index * 5, y = 500, n = 1, parts = { { value = 10, respawn = 300 } } }
end
local grown, far = ns.Gathering.Route(line, { 1000, 1000 }, "herb"), 0
for _, stop in ipairs(grown) do
	if stop.y ~= 500 then far = far + 1 end
end
eq(#grown .. " " .. far, "30 0", "a short lap fills with the near spots, not the rich one far off")

-- The richest spot with no way to another (3,000 yards off, legs being 1,000 at most): the
-- route starts among the three that have ways between them, worth 60 together to its 50.
local apart = { { x = 100, y = 100, n = 1, parts = { { value = 50, respawn = 300 } } } }
for index = 1, 3 do
	apart[#apart + 1] = { x = 900, y = 800 + index * 10, n = 1, parts = { { value = 20, respawn = 300 } } }
end
local joined, alone = ns.Gathering.Route(apart, { 4000, 4000 }, "herb"), 0
for _, stop in ipairs(joined) do
	if stop.x == 100 then alone = alone + 1 end
end
eq(#joined .. " " .. alone, "3 0", "a route starts where spots have ways between them, not at a rich one alone")

-- Nodes of a pool come back anywhere in it. A stop worth 100 holding half its pool, a lap of
-- 600 s, a session of 1,800: three laps give 1 + 0.5 + 0.25 = 1.75 of it, 3.5 an hour, 350.
-- The whole pool, or nodes of none, are there every lap: 6 an hour, 600.
local function Stop(pool, share)
	return { { x = 500, y = 500, n = 1, parts = { { value = 100, respawn = 300, pool = pool, share = share } } } }
end
eq(ns.Gathering.Hour(Stop(7, 0.5), 600) .. " " .. ns.Gathering.Hour(Stop(7, 1), 600) .. " " .. ns.Gathering.Hour(Stop(), 600),
	"350 600 600", "half a pool comes back by halves; a whole one, and nodes of no pool, every lap")
-- Two stops of the same pool hold their shares together: 0.25 each, 0.5, so 2 x 350.
local pair = { Stop(7, 0.25)[1], Stop(7, 0.25)[1] }
eq(ns.Gathering.Hour(pair, 600), 700, "the stops of a pool share it")
-- A lap longer than the session is a part of one lap: 100 every 3,600 s.
eq(ns.Gathering.Hour(Stop(7, 0.5), 3600), 100, "a lap past the session")

-- Spots within 100 yards of the way are taken in passing. The way runs from 100,100 to 900,100
-- of a zone 1000 yards square: a spot at 500,150 is 50 yards off it, one at 500,300 is 200. Half a node up at the
-- first: leaving the way and coming back, 100 yards, half the time.
local way = { { x = 100, y = 100 }, { x = 900, y = 100 } }
local passed, aside = ns.Gathering.Passed(way, { { x = 500, y = 150, n = 0.5 }, { x = 500, y = 300, n = 1 } }, { 1000, 1000 })
eq(#passed .. " " .. passed[1].y .. " " .. aside, "1 150 50", "a spot by the way is taken in passing")

-- Loops' catches go to the water they were made in, by the area's name: ten casts in area
-- 9001 that gave a Potion P each (855) price that water, and leave the zone's own and 9002's.
Stub.professions, Stub.professionRank = { 356 }, { [356] = 300 }
local casts = { who = "x", start = 0, stop = 600, visits = {} }
for index = 1, 10 do
	casts.visits[index] = { t = index, zone = 1433, area = "Area A9001", x = 0.2, y = 0.3, kind = "fish", opens = 1, loot = { [102] = 1 } }
end
table.insert(ns.db.gathering.loops, casts)
fish = Place(List(true), "fish")
eq(fish.perNode .. " " .. fish.water .. " " .. fish.spots[2].value, "855 9001 456", "a water priced by what loops caught in it")
-- Its row's waypoint goes on that water; a click on the map by the other moves it there.
eq(Gathering:Pin(fish), true, "a waypoint on the best water")
eq(("%.1f %.1f"):format(Stub.waypoint.x, Stub.waypoint.y), "0.2 0.3", "at its shore")
Gathering:ShowOnMap(fish)
Gathering:PinNear(680, 320)
eq(("%.1f %.1f"):format(Stub.waypoint.x, Stub.waypoint.y), "0.7 0.3", "a click on the map: the water nearest")

io.write(("%d checks, %d failed\n"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
