-- The Gathering tab: where herbs, ore, skins and fish pay best now. Each row is a zone and a
-- way of gathering, priced at the auction house today: what a node (a cast, a skinning) gives,
-- and an hour of it on a route through the zone's best spots. The map beside the list draws
-- the route; the five best rows can be flipped through on it, and a click on a row sets the
-- game's waypoint on its richest spot.
--
-- Where things are comes from cmangos' classic-db (Sources.lua's gathering), the world of
-- classic WoW: Forever's own zones (Riverglades, Hyjal) are not in it, and its other changes
-- are not either. A loop, started and stopped by hand, notes what each node gave and where:
-- its own gold an hour shows beside the estimate, and a node seen often enough is priced by
-- what it gave, Scarce materials and seeds included.
local _, ns = ...
local Market, W, UI = ns.Market, ns.Widgets, ns.UI
local Money, ShortMoney, DASH = W.Money, W.ShortMoney, W.DASH

local Gathering = {}
ns.Gathering = Gathering

local data = Tradewinds_Sources and Tradewinds_Sources.gathering or {}
local NODES, PLACES = data.nodes or {}, data.places or {}

local STATUS_HEIGHT = 26
local BUTTON_ROW_HEIGHT = 28
local MAP_WIDTH, MAP_HEIGHT = 528, 352 -- a zone's map is 1002 x 668: three to two
local CELL = 25 -- per mille of a zone's map, as Sources.lua sums the nodes

-- The ways of gathering: the profession, the spells whose casts gather (any rank; the game's
-- names of the first, as the client names them), and how long one visit takes, in seconds.
local KINDS = {
	herb = { label = "Herbalism", short = "Herbs", profession = "herbalism", spells = { 2366, 2368, 3570, 11993 }, visit = 4 },
	ore = { label = "Mining", short = "Ore", profession = "mining", spells = { 2575, 2576, 3564, 10248 }, visit = 9 },
	skin = { label = "Skinning", short = "Skins", profession = "skinning", spells = { 8613, 8617, 8618, 10768 }, visit = 40 },
	fish = { label = "Fishing", short = "Fish", profession = "fishing", spells = { 7620, 7731, 7732, 18248 }, visit = 15 },
}
local KIND_ORDER = { "herb", "ore", "skin", "fish" }
-- Yards a second, on foot and on a classic mount (60% faster, from level 40).
local RUN, RIDE, RIDE_LEVEL = 7, 11.2, 40
-- A node is up again about five minutes after it is taken (classic-db's spawn times, median);
-- Sources.lua says so of those that take longer, as Black Lotus's hour.
local RESPAWN = 300
-- Seconds of gathering a route is judged over: half an hour, the longest the user farms.
local SESSION = 1800
-- Yards from a route's way within which a node is taken in passing: tracking shows it.
local PASSING = 100
-- The stops of a route at most: the richest cells of the zone.
local MAX_STOPS = 30
-- The richest spots a route is grown from.
local CANDIDATES = 40
-- Yards a leg of a route goes at most, about 90 seconds riding: a route is one loop of
-- spots near each other, not a dash across the zone for a single node.
-- A gatherer is at ease this many levels over the foes round a node (the user, 2026-12-15).
local LEVELS_OVER = 4
local function AtEase(foes, level)
	return foes + LEVELS_OVER <= level or level >= GetMaxLevelForPlayerExpansion()
end
-- The seconds the foes by a node cost a gatherer of a level, an estimate by classic's rules of
-- thumb: of the crowd within 30 yards, those within the range they attack from (20 yards at
-- the same level, a yard more or less a level, 5 to 45) are fought, each 25 seconds at the
-- same level and 15% less or more a level, 5 to 90.
local function FightSeconds(crowd, foes, level)
	local reach = math.min(45, math.max(5, 20 + foes - level))
	return crowd * (reach / 30) ^ 2 * math.min(90, math.max(5, 25 * 1.15 ^ (foes - level)))
end
-- A stop's time in nodes' worth: its nodes, and its fights as so many more.
local function Busy(stop, kind)
	return stop.n + (stop.fight or 0) / KINDS[kind].visit
end
local MAX_LEG = 1000
-- The five best rows the map flips through.
local CAROUSEL = 5
-- A node (or a zone's fishing) is priced by what loops saw once they saw it this often.
local SEEN_ENOUGH = 10
-- Visits of one node within this long, this near, are one: a vein is mined three times.
local SAME_VISIT_SECONDS, SAME_VISIT_NEAR = 60, 0.003
-- A loot opens this soon after the cast that gathers it.
local CAST_TO_LOOT = 15

-- Forever doubled the herbs of a node on 2026-12-17 (its hotfix notes, posted 01:04 UTC the
-- 18th; the Alliance house's herbs began to fall that hour). Sources.lua's nodes are as they
-- give now, each naming the herb that doubled: a visit before this counts that herb twice.
local HERBS_DOUBLED = 1797555600

-- Forever's Legacy perks, in the professions tree: their trait nodes, and what a rank adds.
local LEGACY_PROFESSIONS_TREE = 1187
local BOUNTIFUL_HARVEST, LUREMASTER = 110291, 110293
local LUREMASTER_EACH = 0.25 -- a chance of an extra fish a cast, with a lure on, by rank
-- Auras of the fishing camp and of a lure.
local FISHING_RACK, FISHING_HUT, LURE = 1280341, 1280342, 1277246

------------------------------------------------------------------------
-- The character
------------------------------------------------------------------------
-- The rank of a Legacy perk, or nil when the game does not say.
function Gathering.PerkRank(node)
	if not (C_Traits and C_Traits.GetConfigIDByTreeID) then
		return nil
	end
	local config = C_Traits.GetConfigIDByTreeID(LEGACY_PROFESSIONS_TREE)
	local info = config and C_Traits.GetNodeInfo(config, node)
	return info and (info.currentRank or info.activeRank) or nil
end

local function HasAura(spell)
	return C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID and C_UnitAuras.GetPlayerAuraBySpellID(spell) ~= nil
end

-- The skill the character has in a way of gathering, or nil without the profession.
local function Skill(kind)
	return ns.ProfessionSkill(KINDS[kind].profession)
end

local function ZoneName(zone)
	local info = C_Map.GetMapInfo and C_Map.GetMapInfo(zone)
	return info and info.name or ("Zone " .. zone)
end

------------------------------------------------------------------------
-- Prices
------------------------------------------------------------------------
-- What one unit fetches: at auction after the cut, else what a vendor pays. Its usual
-- auction price after the cut, when it has one.
local function UnitValue(item, houseKey)
	local price = Market:AuctionPrice(item)
	local keep = 1 - Market:Cut()
	local usual = Market:UsualIn(houseKey, item)
	if price then
		return price * keep, usual and usual * keep
	end
	local vendor = ns.GetVendorSellPrice(item)
	return vendor, vendor
end

-- What a loot of { { item, units } } fetches, today and usually, and its items by worth.
local function LootValue(loot, houseKey)
	local now, usual, against, items = 0, 0, 0, {}
	for _, drop in ipairs(loot) do
		local item, units = drop[1], drop[2]
		local value, usualValue = UnitValue(item, houseKey)
		if value then
			now = now + value * units
			items[#items + 1] = { item = item, units = units, value = value * units }
			if usualValue and usualValue > 0 then
				usual, against = usual + usualValue * units, against + value * units
			end
		end
	end
	table.sort(items, function(a, b)
		return a.value > b.value
	end)
	return now, usual > 0 and against / usual - 1 or nil, items
end

------------------------------------------------------------------------
-- Loops: what the character gathered while one was started
------------------------------------------------------------------------
-- TradewindsDB.gathering.loops: { who, start, stop (nil while it runs), perks = { harvest,
-- luremaster }, visits = { { t, zone, area (the subzone's name), x, y, kind, node (its name), opens,
-- loot = { item -> units } } } }.
local spellKind -- spell name -> kind, from the game's names of the gathering spells
local cast      -- the last gathering cast sent: { kind, node, at }

local function Loops()
	return ns.db.gathering.loops
end

-- The loop this character is running, or nil.
function Gathering:Running()
	local loops = Loops()
	local loop = loops[#loops]
	return loop and not loop.stop and loop.who == UnitGUID("player") and loop or nil
end

function Gathering:Start()
	if self:Running() then
		return
	end
	local loops = Loops()
	loops[#loops + 1] = { who = UnitGUID("player"), start = time(), visits = {},
		perks = { harvest = Gathering.PerkRank(BOUNTIFUL_HARVEST), luremaster = Gathering.PerkRank(LUREMASTER) } }
	ns.Print("gathering loop started.")
	UI:Refresh()
end

function Gathering:Stop()
	local loop = self:Running()
	if loop then
		loop.stop = time()
		ns.Print(("gathering loop stopped: %d nodes in %d min."):format(#loop.visits, math.floor((loop.stop - loop.start) / 60)))
		UI:Refresh()
	end
end

local function KindOfSpell(spellID)
	if not spellKind then
		spellKind = {}
		for kind, info in pairs(KINDS) do
			for _, spell in ipairs(info.spells) do
				local name = C_Spell.GetSpellName(spell)
				if name then
					spellKind[name] = kind
				end
			end
		end
	end
	return spellKind[C_Spell.GetSpellName(spellID) or ""]
end

-- A cast sent: if it gathers, what from (a node's or a creature's name, as the game targets it).
function Gathering:NoteCast(unit, target, spellID)
	if unit ~= "player" or not self:Running() then
		return
	end
	local kind = KindOfSpell(spellID)
	if kind then
		cast = { kind = kind, node = target, at = GetTime() }
	end
end

-- The loot window opened: while a loop runs, what fishing or the last gathering cast gave.
function Gathering:NoteLoot()
	local loop = self:Running()
	if not loop then
		return
	end
	local fishing = IsFishingLoot and IsFishingLoot()
	local kind, node
	if fishing then
		kind = "fish"
	elseif cast and GetTime() - cast.at <= CAST_TO_LOOT then
		kind, node = cast.kind, cast.node
	else
		return
	end
	cast = nil
	local loot = {}
	for slot = 1, GetNumLootItems() do
		local link = GetLootSlotLink(slot)
		local item = link and tonumber(link:match("item:(%d+)"))
		if item then
			local _, _, units = GetLootSlotInfo(slot)
			loot[item] = (loot[item] or 0) + (units or 1)
		end
	end
	if not next(loot) then
		return
	end
	local zone = C_Map.GetBestMapForUnit("player")
	local position = zone and C_Map.GetPlayerMapPosition(zone, "player")
	local x, y = 0, 0
	if position then
		x, y = position:GetXY()
	end
	local last, now = loop.visits[#loop.visits], time()
	-- Another loot of the same vein, where the character still stands: the same visit.
	if last and kind ~= "fish" and last.node == node and last.zone == zone and now - last.t <= SAME_VISIT_SECONDS
		and math.abs(last.x - x) <= SAME_VISIT_NEAR and math.abs(last.y - y) <= SAME_VISIT_NEAR then
		last.opens, last.t = last.opens + 1, now
		for item, units in pairs(loot) do
			last.loot[item] = (last.loot[item] or 0) + units
		end
	else
		loop.visits[#loop.visits + 1] = { t = now, zone = zone, area = GetSubZoneText(), x = x, y = y, kind = kind, node = node,
			opens = 1, loot = loot }
	end
	UI:Refresh()
end

-- A zone's waters with a catch of their own, by the name the game gives the area:
-- name -> area, read once a zone.
local waterNames = {}
local function WaterOf(zone, name)
	local names = waterNames[zone]
	if not names then
		names = {}
		local fish = PLACES[zone] and PLACES[zone].fish
		for _, spot in ipairs(fish and fish.spots or {}) do
			names[C_Map.GetAreaInfo(spot[1]) or ""] = spot[1]
		end
		waterNames[zone] = names
	end
	return name and names[name]
end

-- What loops saw: by node name (fishing: by zone, or zone:area in a water of its own), visits and units of each item, for a
-- node priced by what it gave (a herb gathered before Forever doubled it counted as it gives
-- now); and by zone and kind, the time spent and what it gave, as it was, for
-- the Yours column. A loop's time goes to the places of its visits, by how many each had.
local seenStamp, seen
local function Seen()
	local loops = Loops()
	local last = loops[#loops]
	local stamp = #loops .. ":" .. (last and #last.visits or 0)
	if seen and seenStamp == stamp then
		return seen
	end
	seen, seenStamp = { nodes = {}, fish = {}, places = {} }, stamp
	for _, loop in ipairs(loops) do
		local visits = loop.visits
		local seconds = (loop.stop or time()) - loop.start
		for _, visit in ipairs(visits) do
			local key = visit.node
			if visit.kind == "fish" then
				local water = visit.zone and WaterOf(visit.zone, visit.area)
				key = water and (visit.zone .. ":" .. water) or visit.zone
			end
			local book = visit.kind == "fish" and seen.fish or seen.nodes
			if key then
				local node = book[key] or { visits = 0, loot = {} }
				book[key] = node
				node.visits = node.visits + 1
				local doubled = visit.t < HERBS_DOUBLED and NODES[key] and NODES[key].doubled
				for item, units in pairs(visit.loot) do
					node.loot[item] = (node.loot[item] or 0) + units * (item == doubled and 2 or 1)
				end
			end
			if visit.zone then
				local placeKey = visit.zone .. ":" .. visit.kind
				local place = seen.places[placeKey] or { seconds = 0, loot = {}, visits = 0 }
				seen.places[placeKey] = place
				place.seconds = place.seconds + seconds / #visits
				place.visits = place.visits + 1
				for item, units in pairs(visit.loot) do
					place.loot[item] = (place.loot[item] or 0) + units
				end
			end
		end
	end
	return seen
end

-- What loops saw a node (or a zone's fishing) give a visit, when they saw it often enough.
local function SeenLoot(book, key)
	local node = key and Seen()[book][key]
	if not node or node.visits < SEEN_ENOUGH then
		return nil
	end
	local loot = {}
	for item, units in pairs(node.loot) do
		loot[#loot + 1] = { item, units / node.visits }
	end
	return loot, node.visits
end

------------------------------------------------------------------------
-- Routes
------------------------------------------------------------------------
-- "x,y,n,foes,crowd,pool,of;..." -> { { x, y, n, foes (the level of those round it), crowd (how
-- many stand by a node), pool (nil for nodes of none), of (how many of the pool are up in
-- all) }, ... }, read once.
local parsed = {}
local function Cells(text)
	local cells = parsed[text]
	if not cells then
		cells = {}
		for x, y, n, foes, crowd, pool, of in text:gmatch("(%d+),(%d+),(%d+),?(%d*),?(%d*),?(%d*),?(%d*)") do
			cells[#cells + 1] = { tonumber(x), tonumber(y), tonumber(n) / 100, tonumber(foes) or 0, (tonumber(crowd) or 0) / 10,
				tonumber(pool), (tonumber(of) or 0) / 100 }
		end
		parsed[text] = cells
	end
	return cells
end

local function Distance(a, b, size)
	local dx, dy = (a.x - b.x) / 1000 * size[1], (a.y - b.y) / 1000 * size[2]
	return math.sqrt(dx * dx + dy * dy)
end

-- Where one can go in a zone: Sources.lua's grid of WALK_ACROSS x WALK_DOWN cells over its map,
-- made from the game's own terrain, a hex digit a cell: 1 when its ground joins the cell's east
-- of it, 2 the cell's south of it. A step aslant needs both ways round its corner. Each cell's
-- neighbours with the yards to them, read once.
local WALK_ACROSS, WALK_DOWN = 60, 40
local grounds = {}
local function Ground(text, size)
	if not text then
		return nil
	end
	local ground = grounds[text]
	if ground then
		return ground
	end
	local east, south = {}, {}
	for cell = 1, WALK_ACROSS * WALK_DOWN do
		local digit = tonumber(text:sub(cell, cell), 16) or 0
		east[cell], south[cell] = digit % 2 == 1, digit >= 2
	end
	local wide, tall = size[1] / WALK_ACROSS, size[2] / WALK_DOWN
	local aslant = math.sqrt(wide * wide + tall * tall)
	local near = {}
	for cell = 1, WALK_ACROSS * WALK_DOWN do
		local column, row = (cell - 1) % WALK_ACROSS, math.floor((cell - 1) / WALK_ACROSS)
		local list = {}
		local function Add(joined, other, cost)
			if joined then
				list[#list + 1], list[#list + 2] = other, cost
			end
		end
		local toEast, toWest = column < WALK_ACROSS - 1 and east[cell], column > 0 and east[cell - 1]
		local toSouth, toNorth = row < WALK_DOWN - 1 and south[cell], row > 0 and south[cell - WALK_ACROSS]
		Add(toEast, cell + 1, wide)
		Add(toWest, cell - 1, wide)
		Add(toSouth, cell + WALK_ACROSS, tall)
		Add(toNorth, cell - WALK_ACROSS, tall)
		Add(toEast and toSouth and south[cell + 1] and east[cell + WALK_ACROSS], cell + WALK_ACROSS + 1, aslant)
		Add(toWest and toSouth and south[cell - 1] and east[cell + WALK_ACROSS - 1], cell + WALK_ACROSS - 1, aslant)
		Add(toEast and toNorth and south[cell - WALK_ACROSS + 1] and east[cell - WALK_ACROSS], cell - WALK_ACROSS + 1, aslant)
		Add(toWest and toNorth and south[cell - WALK_ACROSS - 1] and east[cell - WALK_ACROSS - 1], cell - WALK_ACROSS - 1, aslant)
		near[cell] = list
	end
	ground = { near = near, reach = {} }
	grounds[text] = ground
	return ground
end

local function CellOf(stop)
	return math.floor(math.min(999, stop.y) * WALK_DOWN / 1000) * WALK_ACROSS
		+ math.floor(math.min(999, stop.x) * WALK_ACROSS / 1000) + 1
end

-- The yards over the ground from a cell to every cell within MAX_LEG of it, and the cell each
-- is come to from: { yards = { [cell] = yards }, from = { [cell] = cell } }, kept.
local function Reach(ground, start)
	local reach = ground.reach[start]
	if reach then
		return reach
	end
	local yards, from, done = { [start] = 0 }, {}, {}
	local heapCost, heapCell, size = { 0 }, { start }, 1
	while size > 0 do
		local cost, cell = heapCost[1], heapCell[1]
		local lastCost, lastCell = heapCost[size], heapCell[size]
		size = size - 1
		local at = 1
		while true do
			local child = at * 2
			if child > size then
				break
			end
			if child < size and heapCost[child + 1] < heapCost[child] then
				child = child + 1
			end
			if heapCost[child] >= lastCost then
				break
			end
			heapCost[at], heapCell[at] = heapCost[child], heapCell[child]
			at = child
		end
		heapCost[at], heapCell[at] = lastCost, lastCell
		if not done[cell] then
			done[cell] = true
			local list = ground.near[cell]
			for index = 1, #list, 2 do
				local other, further = list[index], cost + list[index + 1]
				if further <= MAX_LEG and further < (yards[other] or math.huge) then
					yards[other], from[other] = further, cell
					size = size + 1
					at = size
					while at > 1 and heapCost[math.floor(at / 2)] > further do
						local parent = math.floor(at / 2)
						heapCost[at], heapCell[at] = heapCost[parent], heapCell[parent]
						at = parent
					end
					heapCost[at], heapCell[at] = further, other
				end
			end
		end
	end
	reach = { yards = yards, from = from }
	ground.reach[start] = reach
	return reach
end

-- The yards from one spot to another over the ground, nil when there is no way of MAX_LEG or
-- less; two spots of one cell, and any two with no ground known, are a straight line apart.
local function Walk(ground, size, a, b)
	local cellA, cellB = CellOf(a), CellOf(b)
	if not ground or cellA == cellB then
		local straight = Distance(a, b, size)
		return straight <= MAX_LEG and straight or nil
	end
	return Reach(ground, cellA).yards[cellB]
end

-- Whether the straight line between two cells' middles keeps to ground: each cell it comes to
-- joined to the one before.
local function Sight(ground, cellA, cellB)
	local columnA, rowA = (cellA - 1) % WALK_ACROSS, math.floor((cellA - 1) / WALK_ACROSS)
	local columnB, rowB = (cellB - 1) % WALK_ACROSS, math.floor((cellB - 1) / WALK_ACROSS)
	local steps = 2 * math.max(math.abs(columnB - columnA), math.abs(rowB - rowA))
	local last = cellA
	for step = 1, steps do
		local cell = math.floor(rowA + (rowB - rowA) * step / steps + 0.5) * WALK_ACROSS
			+ math.floor(columnA + (columnB - columnA) * step / steps + 0.5) + 1
		if cell ~= last then
			local joined, list = false, ground.near[last]
			for index = 1, #list, 2 do
				joined = joined or list[index] == cell
			end
			if not joined then
				return false
			end
			last = cell
		end
	end
	return true
end

-- The way from one spot to another as points of the map, per mille: the spots themselves, and
-- between them the middles of the cells where the way must turn, each the farthest the one
-- before has a clear line to.
local function Path(ground, a, b)
	local points = { { x = a.x, y = a.y } }
	local cellA, cellB = CellOf(a), CellOf(b)
	if ground and cellA ~= cellB then
		local reach = Reach(ground, cellA)
		local cells, cell = { cellB }, reach.from[cellB]
		while cell do
			table.insert(cells, 1, cell)
			cell = reach.from[cell]
		end
		local at = 1
		while at < #cells do
			local far = at + 1
			for index = #cells, at + 2, -1 do
				if Sight(ground, cells[at], cells[index]) then
					far = index
					break
				end
			end
			at = far
			if at < #cells then
				points[#points + 1] = { x = ((cells[at] - 1) % WALK_ACROSS + 0.5) * 1000 / WALK_ACROSS,
					y = (math.floor((cells[at] - 1) / WALK_ACROSS) + 0.5) * 1000 / WALK_DOWN }
			end
		end
	end
	points[#points + 1] = { x = b.x, y = b.y }
	return points
end

-- For the tests: the yards and the way between two spots of a zone's grid.
function Gathering.Way(walk, size, a, b)
	local ground = Ground(walk, size)
	return Walk(ground, size, a, b), Path(ground, a, b)
end

local function TourLength(stops, size, ground)
	local length = 0
	for index = 1, #stops do
		length = length + (Walk(ground, size, stops[index], stops[index % #stops + 1]) or 0)
	end
	return length
end

-- What a lap of a route gives an hour: each stop's nodes as often as a lap goes round, or,
-- slower to come back, once a respawn. A lap is never shorter than the five minutes a node
-- takes to come back.
local function LapOf(length, nodes, kind)
	local speed = UnitLevel("player") >= RIDE_LEVEL and RIDE or RUN
	return math.max(RESPAWN, length / speed + nodes * KINDS[kind].visit)
end
-- How often an hour a pool's nodes on a route are had, the route holding a share of the pool
-- and coming by every turn seconds. A node taken comes back anywhere in its pool, so of a
-- lap's nodes only the share is there the next lap, and of those the share the lap after:
-- summed over a session's laps. A whole pool comes back every turn.
local function Returns(share, turn)
	local laps = SESSION / turn
	if laps <= 1 or share >= 0.999 then
		return 3600 / turn
	end
	return (1 - share ^ laps) / (1 - share) * 3600 / SESSION
end

-- The share of each pool a route's stops hold: pool -> 0 to 1.
local function Shares(stops)
	local shares = {}
	for _, stop in ipairs(stops) do
		for _, part in ipairs(stop.parts) do
			if part.pool then
				shares[part.pool] = math.min(1, (shares[part.pool] or 0) + part.share)
			end
		end
	end
	return shares
end

local function HourOf(stops, lap)
	local perHour, shares = 0, Shares(stops)
	for _, stop in ipairs(stops) do
		for _, part in ipairs(stop.parts) do
			local turn = math.max(lap, part.respawn)
			perHour = perHour + part.value * (part.pool and Returns(shares[part.pool], turn) or 3600 / turn)
		end
	end
	return perHour
end

-- The spots within PASSING yards of a route's way, taken in passing as tracking shows them,
-- and the yards of leaving the way for them and coming back.
local function Passed(route, others, size, ground)
	local way = {}
	for index, stop in ipairs(route) do
		for _, point in ipairs(#route > 1 and Path(ground, stop, route[index % #route + 1]) or { stop }) do
			way[#way + 1] = point
		end
	end
	local passed, aside = {}, 0
	for _, stop in ipairs(others) do
		local least
		for at = 1, math.max(1, #way - 1) do
			local a, b = way[at], way[at + 1] or way[at]
			local ax, ay = (stop.x - a.x) / 1000 * size[1], (stop.y - a.y) / 1000 * size[2]
			local bx, by = (b.x - a.x) / 1000 * size[1], (b.y - a.y) / 1000 * size[2]
			local span = bx * bx + by * by
			local along = span > 0 and math.max(0, math.min(1, (ax * bx + ay * by) / span)) or 0
			local apart = math.sqrt((ax - along * bx) ^ 2 + (ay - along * by) ^ 2)
			if not least or apart < least then
				least = apart
			end
		end
		if least <= PASSING then
			passed[#passed + 1] = stop
			aside = aside + 2 * least * math.min(1, stop.n)
		end
	end
	return passed, aside
end

-- For the tests: what an hour of laps gives, and what a route takes in passing.
function Gathering.Hour(stops, lap)
	return HourOf(stops, lap)
end
function Gathering.Passed(route, others, size)
	return Passed(route, others, size)
end

local routes = {}

-- A closed route through a zone's spots, grown from the richest of those that have ways
-- between them (on 2026-12-15 Alterac Mountains' richest herb spot stood on ground with no
-- way off it, and the route was that spot alone): each step adds the spot,
-- at the place in the loop, that most raises what an hour gives, its two new legs only
-- over the ground (Walk) and no longer than MAX_LEG; it stops when none raises it, or at MAX_STOPS. While a lap is shorter than the respawn a stop
-- costs nothing, so those come first, and of them, as of the rest, the one whose own time pays best, not the richest far off.
-- Nodes of a pool come back anywhere in it (Returns), so a few rich spots of a wide pool give little after the first
-- lap: on 2026-12-16 the user found routes of four or five stops poor, and a loop of theirs through Swamp of Sorrows
-- had 41 herbs at 32 places in 15 minutes, 5 of the places twice. stops are the
-- candidates, richest first, each { x, y, n, parts = { { value, respawn, pool, share } } }. Returns the stops in order.
function Gathering.Route(stops, size, kind, ground)
	if not stops[1] then
		return {}
	end
	local count = #stops
	local distance, clear = {}, {}
	for i = 1, count do
		distance[i], clear[i] = {}, {}
		for j = 1, count do
			if j < i then
				distance[i][j], clear[i][j] = distance[j][i], clear[j][i]
			else
				local yards = i == j and 0 or Walk(ground, size, stops[i], stops[j])
				distance[i][j], clear[i][j] = yards or math.huge, yards ~= nil
			end
		end
	end
	-- A stop's nodes of no pool, those back within five minutes apart from the slower; its
	-- nodes of a pool, and the share of each pool they are; and what it is worth alone.
	local fast, slow, pooled, adds, alone = {}, {}, {}, {}, {}
	for index, stop in ipairs(stops) do
		fast[index], slow[index], pooled[index], adds[index], alone[index] = 0, 0, {}, {}, 0
		for _, part in ipairs(stop.parts) do
			alone[index] = alone[index] + part.value * 3600 / math.max(RESPAWN, part.respawn)
			if part.pool then
				table.insert(pooled[index], part)
				adds[index][part.pool] = (adds[index][part.pool] or 0) + part.share
			elseif part.respawn > RESPAWN then
				slow[index] = slow[index] + part.value * 3600 / part.respawn
			else
				fast[index] = fast[index] + part.value
			end
		end
	end
	local speed = UnitLevel("player") >= RIDE_LEVEL and RIDE or RUN
	-- Spots with a way between them are a group. The route starts at the richest spot of the
	-- group whose spots are worth the most together: the richest of all may stand alone.
	local group = {}
	for index = 1, count do
		group[index] = index
	end
	local function GroupOf(index)
		while group[index] ~= index do
			index = group[index]
		end
		return index
	end
	for i = 1, count do
		for j = i + 1, count do
			if clear[i][j] then
				group[GroupOf(j)] = GroupOf(i)
			end
		end
	end
	local worth = {}
	for index = 1, count do
		local of = GroupOf(index)
		worth[of] = (worth[of] or 0) + alone[index]
	end
	local seed = 1
	for index = 2, count do
		if worth[GroupOf(index)] > worth[GroupOf(seed)] then
			seed = index
		end
	end
	local route, used = { seed }, { [seed] = true }
	local length, nodes, fastValue, slowHour = 0, Busy(stops[seed], kind), fast[seed], slow[seed]
	-- The pooled nodes of the route's stops, and the share of each pool the route holds.
	local held, shares = {}, {}
	local function Take(index)
		for _, part in ipairs(pooled[index]) do
			held[#held + 1] = part
		end
		for pool, share in pairs(adds[index]) do
			shares[pool] = (shares[pool] or 0) + share
		end
	end
	Take(seed)
	-- What an hour gives and the lap, the route that long with that many nodes, a candidate
	-- (or none) added.
	local function Hour(lapLength, lapNodes, candidate)
		local lap = LapOf(lapLength, lapNodes, kind)
		local sum = (fastValue + (candidate and fast[candidate] or 0)) * 3600 / lap + slowHour + (candidate and slow[candidate] or 0)
		local more = candidate and adds[candidate]
		for _, part in ipairs(held) do
			local share = math.min(1, shares[part.pool] + (more and more[part.pool] or 0))
			sum = sum + part.value * Returns(share, math.max(lap, part.respawn))
		end
		for _, part in ipairs(candidate and pooled[candidate] or {}) do
			local share = math.min(1, (shares[part.pool] or 0) + more[part.pool])
			sum = sum + part.value * Returns(share, math.max(lap, part.respawn))
		end
		return sum, lap
	end
	local hour = Hour(length, nodes)
	while #route < MAX_STOPS do
		local best, bestAt, bestPlace, bestLength, bestPays, bestFree
		for candidate = 1, count do
			if not used[candidate] then
				-- Its place in the loop: where it lengthens the lap least.
				local place, least
				for at = 1, #route do
					local a, b = route[at], route[at % #route + 1]
					if clear[a][candidate] and clear[candidate][b] then
						local added = distance[a][candidate] + distance[candidate][b] - (#route > 1 and distance[a][b] or 0)
						if not least or added < least then
							place, least = at, added
						end
					end
				end
				if place then
					local busy = Busy(stops[candidate], kind)
					local gain, lap = Hour(length + least, nodes + busy, candidate)
					-- A lap shorter than the respawn makes a stop free, and the richest may be the
					-- farthest: the free ones before any other, and of either the stop whose own
					-- time pays best.
					local free = lap <= RESPAWN
					local pays = (gain - hour) / math.max(1, least / speed + busy * KINDS[kind].visit)
					if gain > hour and (not best or (free and not bestFree) or (free == bestFree and pays > bestPays)) then
						bestPays, bestFree = pays, free
						best, bestAt, bestPlace, bestLength = gain, candidate, place, length + least
					end
				end
			end
		end
		if not best then
			break
		end
		table.insert(route, bestPlace + 1, bestAt)
		used[bestAt] = true
		length, hour = bestLength, best
		nodes, fastValue, slowHour = nodes + Busy(stops[bestAt], kind), fastValue + fast[bestAt], slowHour + slow[bestAt]
		Take(bestAt)
	end
	local ordered = {}
	for index, at in ipairs(route) do
		ordered[index] = stops[at]
	end
	return ordered
end

------------------------------------------------------------------------
-- The list
------------------------------------------------------------------------
-- A node's loot a visit: what loops saw it give, else the world database's.
local function NodeLoot(name)
	local loot, visits = SeenLoot("nodes", name)
	return loot or NODES[name].loot, visits
end

-- One zone's herbs or ore: { perNode, perHour, vsUsual, nodes (up at once), skill, items,
-- route (stops in order, each { x, y, n, value }), passed (the spots by its way, taken in passing),
-- lapNodes (the nodes up on a lap of both), length, lap, seenNodes }; nil if none can.
local function NodePlace(zone, kind, spots, size, walk, options, houseKey)
	local skill, level = Skill(kind), UnitLevel("player")
	local value, up, usualWeighted, usualTotal, items, bestSkill, bestValue, seenNodes = 0, 0, 0, 0, {}, nil, 0, 0
	local byCell, slow = {}, {}
	for name, text in pairs(spots) do
		local node = NODES[name]
		if node and (not options.fit or (skill and node.skill <= skill)) then
			local loot, visits = NodeLoot(name)
			seenNodes = seenNodes + (visits and 1 or 0)
			local each, vsUsual, worth = LootValue(loot, houseKey)
			local count, respawn = 0, node.respawn or RESPAWN
			for _, cell in ipairs(Cells(text)) do
				if not options.fit or AtEase(cell[4], level) then
					count = count + cell[3]
					local key = math.floor(cell[1] / CELL) .. ":" .. math.floor(cell[2] / CELL)
					local stop = byCell[key] or { x = 0, y = 0, n = 0, value = 0, weight = 0, fight = 0, parts = {} }
					byCell[key] = stop
					stop.x, stop.y = stop.x + cell[1] * cell[3], stop.y + cell[2] * cell[3]
					stop.n, stop.value = stop.n + cell[3], stop.value + cell[3] * each
					stop.fight = stop.fight + cell[3] * FightSeconds(cell[5], cell[4], level)
					-- A node slow to come back weighs less: what it gives over five minutes.
					stop.weight = stop.weight + cell[3] * each * RESPAWN / respawn
					local pooled = cell[6] and cell[7] > 0
					stop.parts[#stop.parts + 1] = { value = cell[3] * each, respawn = respawn,
						pool = pooled and cell[6] or nil, share = pooled and cell[3] / cell[7] or nil }
				end
			end
			value, up = value + each * count, up + count
			if vsUsual then
				usualWeighted, usualTotal = usualWeighted + vsUsual * each * count, usualTotal + each * count
			end
			for _, got in ipairs(worth) do
				items[got.item] = (items[got.item] or 0) + got.value * count
			end
			if each * count > bestValue then
				bestSkill, bestValue = node.skill, each * count
			end
			if respawn > RESPAWN then
				slow[#slow + 1] = { name = name, respawn = respawn }
			end
		end
	end
	if up <= 0 or value <= 0 then
		return nil
	end
	local stops = {}
	for _, stop in pairs(byCell) do
		stop.x, stop.y = stop.x / stop.n, stop.y / stop.n
		stops[#stops + 1] = stop
	end
	-- The richest first, by what each gives in five minutes; of two as rich, the westmost,
	-- then the northmost.
	table.sort(stops, function(a, b)
		if a.weight ~= b.weight then
			return a.weight > b.weight
		end
		return a.x < b.x or (a.x == b.x and a.y < b.y)
	end)
	local every = { unpack(stops) }
	for index = #stops, CANDIDATES + 1, -1 do
		stops[index] = nil
	end
	local ground = Ground(walk, size)
	-- Kept while the spots and what they give stay the same: a route takes a while to grow.
	local parts = { zone, kind, UnitLevel("player") >= RIDE_LEVEL and "ride" or "run" }
	for _, stop in ipairs(stops) do
		parts[#parts + 1] = ("%d,%d,%d,%d"):format(stop.x, stop.y, stop.weight, stop.fight)
	end
	local key = table.concat(parts, ";")
	local route = routes[key]
	if not route then
		route = Gathering.Route(stops, size, kind, ground)
		routes[key] = route
	end
	local on = {}
	for _, stop in ipairs(route) do
		on[stop] = true
	end
	local others = {}
	for _, stop in ipairs(every) do
		if not on[stop] then
			others[#others + 1] = stop
		end
	end
	local passed, aside = Passed(route, others, size, ground)
	local length = (#route > 1 and TourLength(route, size, ground) or 0) + aside
	local lapNodes, fight, taken, upOnLap = 0, 0, { unpack(route) }, 0
	for _, stop in ipairs(passed) do
		taken[#taken + 1] = stop
	end
	for _, stop in ipairs(taken) do
		lapNodes = lapNodes + Busy(stop, kind)
		fight = fight + stop.fight
		upOnLap = upOnLap + stop.n
	end
	local lap = LapOf(length, lapNodes, kind)
	local perHour = HourOf(taken, lap)
	return {
		perNode = value / up, perHour = perHour, nodes = up, skill = bestSkill,
		vsUsual = usualTotal > 0 and usualWeighted / usualTotal or nil, items = items, route = route, passed = passed, lapNodes = upOnLap, ground = ground,
		length = length, lap = lap, fight = fight, seenNodes = seenNodes, slow = slow,
	}
end

-- One zone's fishing: a cast's catch in the best of its waters, the zone's own or an area's
-- with a catch of its own, with Luremaster's extra fish when a lure is on. spots are those
-- areas, best first, each { area, name, x, y, n, value (a cast's), skill }; water the best's
-- area, nil for the zone's own.
local function FishPlace(zone, fish, options, houseKey)
	local skill = Skill("fish")
	local best, spots = nil, {}
	local function Water(skillAsked, known, area, x, y)
		if options.fit and not (skill and skill >= skillAsked) then
			return
		end
		local loot, visits = SeenLoot("fish", area and (zone .. ":" .. area) or zone)
		local each, vsUsual, worth = LootValue(loot or known, houseKey)
		-- Loops saw the extra fish already; the world database's catch is one fish a cast.
		local extra = not loot and (Gathering.PerkRank(LUREMASTER) or 0) * LUREMASTER_EACH or 0
		each = each * (1 + extra)
		if each <= 0 then
			return
		end
		if area then
			spots[#spots + 1] = { area = area, name = C_Map.GetAreaInfo(area) or ("area " .. area), x = x, y = y, n = 1,
				value = each, skill = skillAsked }
		end
		if not best or each > best.each then
			best = { area = area, each = each, skill = skillAsked, vsUsual = vsUsual, worth = worth, extra = extra,
				seen = visits and 1 or 0 }
		end
	end
	Water(fish.skill, fish.loot)
	for _, spot in ipairs(fish.spots or {}) do
		Water(spot[4], spot[5], spot[1], spot[2], spot[3])
	end
	if not best then
		return nil
	end
	table.sort(spots, function(a, b)
		return a.value > b.value or (a.value == b.value and a.area < b.area)
	end)
	local items = {}
	for _, got in ipairs(best.worth) do
		items[got.item] = got.value * (1 + best.extra)
	end
	return { perNode = best.each, perHour = best.each * 3600 / KINDS.fish.visit, skill = best.skill, vsUsual = best.vsUsual,
		items = items, seenNodes = best.seen, extra = best.extra, spots = spots[1] and spots or nil, water = best.area }
end

-- One zone's skinning: the creatures the character can skin, by their spawns.
local function SkinPlace(zone, groups, options, houseKey)
	local skill = Skill("skin")
	local value, count, usualWeighted, usualTotal, items, top = 0, 0, 0, 0, {}, nil
	for _, group in ipairs(groups) do
		local needs, spawns, loot = group[1], group[2], group[3]
		if not options.fit or (skill and needs <= skill) then
			local each, vsUsual, worth = LootValue(loot, houseKey)
			value, count = value + each * spawns, count + spawns
			if vsUsual then
				usualWeighted, usualTotal = usualWeighted + vsUsual * each * spawns, usualTotal + each * spawns
			end
			for _, got in ipairs(worth) do
				items[got.item] = (items[got.item] or 0) + got.value * spawns
			end
			top = math.max(top or 0, needs)
		end
	end
	if count <= 0 or value <= 0 then
		return nil
	end
	local each = value / count
	return { perNode = each, perHour = each * 3600 / KINDS.skin.visit, skill = top, nodes = count,
		vsUsual = usualTotal > 0 and usualWeighted / usualTotal or nil, items = items, seenNodes = 0 }
end

-- Gold an hour of what loops gathered in a zone that way, at today's prices.
local function Yours(zone, kind, houseKey)
	local place = Seen().places[zone .. ":" .. kind]
	if not place then
		return nil
	end
	local loot = {}
	for item, units in pairs(place.loot) do
		loot[#loot + 1] = { item, units }
	end
	local total = LootValue(loot, houseKey)
	return total, place.seconds >= 60 and total / place.seconds * 3600 or nil, place
end

-- Every zone and way of gathering that passes the filter, priced in the active house:
-- { zone, name, kind, kindLabel, low, high (its levels), perNode, perHour, vsUsual, skill,
-- nodes, top (names of its best items), items (item -> value of a node), route, yours (an hour of the
-- loops there, once they ran a minute), yoursTotal (what they gathered) }.
-- filter: kind (nil for any), fit (only what the character's level and skills allow),
-- search (lower case, may be "").
function Gathering:List(filter)
	local houseKey = ns.ActiveHouseKey()
	if not Market.house then
		return nil
	end
	local level = UnitLevel("player")
	local entries = {}
	for zone, place in pairs(PLACES) do
		-- The levels of the zone's foes in the classic world: the game's own map table gives
		-- Forever's wide ranges (Winterspring from far below 54).
		local low, high = place.levels and place.levels[1], place.levels and place.levels[2]
		-- Herbs and ore go by the foes round each spot; fishing wants the zone's lowest that far
		-- under; skinning means fighting them, so the zone's lowest is enough.
		if not filter.fit or not low or low <= level then
			for _, kind in ipairs(KIND_ORDER) do
				local got = place[kind]
				if got and (not filter.kind or filter.kind == kind) and (not filter.fit or Skill(kind))
					and not (filter.fit and kind == "fish" and low and not AtEase(low, level)) then
					local entry
					if kind == "fish" then
						entry = FishPlace(zone, got, filter, houseKey)
					elseif kind == "skin" then
						entry = SkinPlace(zone, got, filter, houseKey)
					else
						entry = NodePlace(zone, kind, got, place.size, place.walk, filter, houseKey)
					end
					if entry then
						entry.zone, entry.kind, entry.kindLabel = zone, kind, KINDS[kind].label
						entry.name, entry.low, entry.high = ZoneName(zone), low, high
						entry.size, entry.icon = place.size, place.icon
						entry.caves = place.caves and place.caves[kind]
						local names, ranked = {}, {}
						for item, worth in pairs(entry.items) do
							ranked[#ranked + 1] = { item = item, worth = worth }
						end
						table.sort(ranked, function(a, b)
							return a.worth > b.worth
						end)
						entry.ranked = ranked
						for index = 1, math.min(2, #ranked) do
							names[index] = Market:ItemName(ranked[index].item) or ("item " .. ranked[index].item)
						end
						entry.top = table.concat(names, ", ")
						entry.yoursTotal, entry.yours = Yours(zone, kind, houseKey)
						if filter.search == "" or entry.name:lower():find(filter.search, 1, true)
							or entry.top:lower():find(filter.search, 1, true) then
							entries[#entries + 1] = entry
						end
					end
				end
			end
		end
	end
	return entries
end

------------------------------------------------------------------------
-- The map
------------------------------------------------------------------------
local mapFrame, mapTiles, mapMarks, mapTitle, mapNote, shown, carousel = nil, {}, {}, nil, nil, nil, {}

-- The zone's map art: its first layer's tiles, scaled to the frame, as the world map lays them.
local function DrawTiles(zone)
	for _, tile in ipairs(mapTiles) do
		tile:Hide()
	end
	local layers = C_Map.GetMapArtLayers and C_Map.GetMapArtLayers(zone)
	local layer = layers and layers[1]
	local textures = layer and C_Map.GetMapArtLayerTextures(zone, 1)
	if not textures then
		return
	end
	local scale = MAP_WIDTH / layer.layerWidth
	local columns = math.ceil(layer.layerWidth / layer.tileWidth)
	local rows = math.ceil(layer.layerHeight / layer.tileHeight)
	for row = 1, rows do
		for column = 1, columns do
			local index = (row - 1) * columns + column
			local tile = mapTiles[index] or mapFrame:CreateTexture(nil, "BACKGROUND")
			mapTiles[index] = tile
			tile:SetDrawLayer("BACKGROUND", 0)
			tile:SetTexture(textures[index])
			tile:SetTexCoord(0, 1, 0, 1)
			tile:SetSize(layer.tileWidth * scale, layer.tileHeight * scale)
			tile:ClearAllPoints()
			tile:SetPoint("TOPLEFT", mapFrame, "TOPLEFT", (column - 1) * layer.tileWidth * scale,
				-(row - 1) * layer.tileHeight * scale)
			tile:Show()
		end
	end
	-- Every overlay of the map, explored or not, laid as the world map lays explored ones
	-- (MapExplorationDataProvider.lua): tiles of the layer's tile size, the last of a row or
	-- column cut to what is left, from a file of the next power of two.
	local place = PLACES[zone]
	local count = rows * columns
	for _, overlay in ipairs(place and place.overlays or {}) do
		local x, y, width, height, files = overlay[1], overlay[2], overlay[3], overlay[4], overlay[5]
		local wide, tall = math.ceil(width / layer.tileWidth), math.ceil(height / layer.tileHeight)
		for j = 1, tall do
			local pixelHeight, fileHeight = layer.tileHeight, layer.tileHeight
			if j == tall then
				pixelHeight = height % layer.tileHeight
				if pixelHeight == 0 then
					pixelHeight = layer.tileHeight
				end
				fileHeight = 16
				while fileHeight < pixelHeight do
					fileHeight = fileHeight * 2
				end
			end
			for k = 1, wide do
				local pixelWidth, fileWidth = layer.tileWidth, layer.tileWidth
				if k == wide then
					pixelWidth = width % layer.tileWidth
					if pixelWidth == 0 then
						pixelWidth = layer.tileWidth
					end
					fileWidth = 16
					while fileWidth < pixelWidth do
						fileWidth = fileWidth * 2
					end
				end
				local file = files[(j - 1) * wide + k]
				if file then
					count = count + 1
					local tile = mapTiles[count] or mapFrame:CreateTexture(nil, "BACKGROUND")
					mapTiles[count] = tile
					tile:SetDrawLayer("BACKGROUND", 1)
					tile:SetTexture(file)
					tile:SetTexCoord(0, pixelWidth / fileWidth, 0, pixelHeight / fileHeight)
					tile:SetSize(pixelWidth * scale, pixelHeight * scale)
					tile:ClearAllPoints()
					tile:SetPoint("TOPLEFT", mapFrame, "TOPLEFT", (x + layer.tileWidth * (k - 1)) * scale,
						-(y + layer.tileHeight * (j - 1)) * scale)
					tile:Show()
				end
			end
		end
	end
end

-- A line or a dot of the route, kept to be drawn again.
local pinned

local function Mark(index, shape)
	local mark = mapMarks[index]
	if not mark or mark.shape ~= shape then
		if mark then
			mark:Hide()
		end
		mark = shape == "line" and mapFrame:CreateLine(nil, "OVERLAY") or mapFrame:CreateTexture(nil, "OVERLAY")
		mark.shape = shape
		mapMarks[index] = mark
	end
	mark:Show()
	return mark
end

local function MapPoint(stop)
	return stop.x / 1000 * MAP_WIDTH, -stop.y / 1000 * MAP_HEIGHT
end

-- The route on the map: the way over the ground from stop to stop, round to the first, and a dot at each,
-- bigger where more nodes are up; a small dot at each spot taken in passing. Fishing: a dot at
-- each water with a catch of its own, the best the biggest.
local function DrawRoute(entry)
	for _, mark in ipairs(mapMarks) do
		mark:Hide()
	end
	local count, route = 0, entry and entry.route
	for index, stop in ipairs(route or {}) do
		if #route > 1 then
			local points = Path(entry.ground, stop, route[index % #route + 1])
			for at = 1, #points - 1 do
				count = count + 1
				local line = Mark(count, "line")
				line:SetThickness(2)
				line:SetColorTexture(1, 0.82, 0, 0.9)
				local x1, y1 = MapPoint(points[at])
				local x2, y2 = MapPoint(points[at + 1])
				line:SetStartPoint("TOPLEFT", mapFrame, x1, y1)
				line:SetEndPoint("TOPLEFT", mapFrame, x2, y2)
			end
		end
	end
	for _, stop in ipairs(entry and entry.passed or {}) do
		count = count + 1
		local dot = Mark(count, "dot")
		dot:SetColorTexture(0.2, 1, 0.2, 0.6)
		dot:SetSize(3, 3)
		local x, y = MapPoint(stop)
		dot:ClearAllPoints()
		dot:SetPoint("CENTER", mapFrame, "TOPLEFT", x, y)
	end
	for index, stop in ipairs(route or entry and entry.spots or {}) do
		count = count + 1
		local dot = Mark(count, "dot")
		local size = route and math.min(10, 4 + stop.n * 2) or (index == 1 and 10 or 6)
		if stop == pinned then
			dot:SetColorTexture(1, 1, 1, 1) -- where the waypoint is
			size = size + 4
		else
			dot:SetColorTexture(0.2, 1, 0.2, 1)
		end
		dot:SetSize(size, size)
		local x, y = MapPoint(stop)
		dot:ClearAllPoints()
		dot:SetPoint("CENTER", mapFrame, "TOPLEFT", x, y)
	end
end

-- Shows a row on the map; the carousel's place among the five best, if it is one of them.
function Gathering:ShowOnMap(entry)
	shown = entry
	if not mapFrame then
		return
	end
	if not entry then
		mapTitle:SetText("")
		mapNote:SetText("Nothing to show.")
		DrawTiles(0)
		DrawRoute(nil)
		return
	end
	local at
	for index, other in ipairs(carousel) do
		if other == entry then
			at = index
		end
	end
	mapTitle:SetText(("%s%s · %s"):format(at and ("%d/%d  "):format(at, #carousel) or "", entry.name, entry.kindLabel))
	DrawTiles(entry.zone)
	DrawRoute(entry)
	if entry.route then
		mapNote:SetText(("%d stops%s, %.0f nodes, %d yards a lap, %d min with gathering%s"):format(#entry.route,
			entry.passed[1] and (" and %d in passing"):format(#entry.passed) or "", entry.lapNodes, entry.length,
			math.floor(entry.lap / 60 + 0.5),
			entry.fight >= 30 and (", %.0f of them fighting"):format(math.max(1, entry.fight / 60)) or ""))
	elseif entry.kind == "fish" then
		mapNote:SetText(entry.water and ("Best in %s."):format(entry.spots[1].name)
			or entry.spots and "Best in any water but the marked." or "Any water of the zone.")
	else
		mapNote:SetText("Its creatures, wherever they roam.")
	end
end

-- The game's waypoint on a stop of a row's route, or on a water of its fishing: the one given,
-- else its richest. Says why when it cannot.
function Gathering:Pin(entry, stop)
	-- With the zone's own water best there is no place to send to.
	for _, other in ipairs(not stop and (entry.route or entry.water and entry.spots) or {}) do
		if not stop or other.value > stop.value then
			stop = other
		end
	end
	if not stop then
		ns.Print(entry.kind == "fish" and "no waypoint: any water of the zone does."
			or ("no waypoint: %s has no route."):format(entry.kindLabel))
		return false
	end
	if not (C_Map.CanSetUserWaypointOnMap and C_Map.CanSetUserWaypointOnMap(entry.zone)) then
		ns.Print(("no waypoint: the game takes none in %s."):format(entry.name))
		return false
	end
	C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(entry.zone, stop.x / 1000, stop.y / 1000))
	if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
		C_SuperTrack.SetSuperTrackedUserWaypoint(true)
	end
	pinned = stop
	if entry == shown and mapFrame then
		DrawRoute(entry)
	end
	ns.Print(("waypoint: %s %.1f, %.1f."):format(entry.name, stop.x / 10, stop.y / 10))
	return true
end

-- A click on the map, at x and y per mille of it: the waypoint on the stop of the route, or the water, nearest.
function Gathering:PinNear(x, y)
	local nearest, least
	for _, stop in ipairs(shown and (shown.route or shown.spots) or {}) do
		local apart = ((stop.x - x) * MAP_WIDTH) ^ 2 + ((stop.y - y) * MAP_HEIGHT) ^ 2
		if not least or apart < least then
			nearest, least = stop, apart
		end
	end
	return nearest ~= nil and self:Pin(shown, nearest)
end

local function Flip(step)
	if #carousel == 0 then
		return
	end
	local at = 0
	for index, other in ipairs(carousel) do
		if other == shown then
			at = index
		end
	end
	at = (at - 1 + step) % #carousel + 1
	Gathering:ShowOnMap(carousel[at])
end

------------------------------------------------------------------------
-- The page
------------------------------------------------------------------------
local page, list, loopButton, fitButton
local search = ""

local COLUMNS = {
	{ key = "name", label = "Zone", width = 110, left = true },
	{ key = "kindLabel", label = "Way", width = 40 },
	{ key = "low", label = "Level", width = 42, tip = "The zone's levels." },
	{ key = "perHour", label = "Gold/h", width = 50,
		tip = "Estimate: laps of the route for 30 min (5 min a lap at least), 4s a herb, 9s a vein, 40s a skin, 15s a cast." },
	{ key = "vsUsual", label = "Usual", width = 46, tip = "Its loot now against usual. Above 0: squeezed." },
	{ key = "yours", label = "Yours/h", width = 50, tip = "An hour of your loops here, at today's prices." },
}

local function FillRow(cells, entry)
	cells[1]:SetText(entry.name)
	cells[2]:SetText(KINDS[entry.kind].short)
	cells[3]:SetText(entry.low and (entry.low == entry.high and tostring(entry.low) or ("%d-%d"):format(entry.low, entry.high)) or DASH)
	cells[4]:SetText(ShortMoney(entry.perHour))
	cells[5]:SetText(entry.vsUsual and W.SignedPercent(entry.vsUsual) or DASH)
	cells[6]:SetText(entry.yours and GREEN_FONT_COLOR:WrapTextInColorCode(ShortMoney(entry.yours)) or DASH)
end

local function Line(text)
	GameTooltip_AddHighlightLine(GameTooltip, text, true)
end

local function ShowTooltip(row, entry)
	GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
	GameTooltip_SetTitle(GameTooltip, ("%s · %s"):format(entry.name, entry.kindLabel))
	for index = 1, math.min(6, #entry.ranked) do
		local got = entry.ranked[index]
		local total = entry.nodes and entry.kind ~= "fish" and got.worth / entry.nodes or got.worth
		GameTooltip_AddColoredDoubleLine(GameTooltip, Market:ItemName(got.item) or ("item " .. got.item),
			Money(total), HIGHLIGHT_FONT_COLOR, HIGHLIGHT_FONT_COLOR, false)
	end
	GameTooltip_AddBlankLineToTooltip(GameTooltip)
	Line(("%s a %s%s"):format(Money(entry.perNode), entry.kind == "fish" and "cast" or entry.kind == "skin" and "skinning" or "node",
		entry.skill and (", skill %d"):format(entry.skill) or ""))
	if entry.nodes and entry.kind ~= "skin" then
		Line(("About %.0f nodes up at once (classic world, nobody else gathering)"):format(entry.nodes))
		if entry.caves then
			Line(("About %.0f more in caves, not counted"):format(math.max(1, entry.caves / 100)))
		end
	end
	for _, slow in ipairs(entry.slow or {}) do
		Line(("%s: back %d min after it is taken"):format(slow.name, math.floor(slow.respawn / 60)))
	end
	for index = 1, math.min(6, #(entry.spots or {})) do
		local spot = entry.spots[index]
		Line(("%s: %s a cast, skill %d"):format(spot.name, Money(spot.value), spot.skill))
	end
	if entry.kind == "fish" and entry.extra and entry.extra > 0 then
		Line(("Luremaster: +%d%% fish with a lure on"):format(entry.extra * 100))
	end
	if entry.kind == "fish" and (HasAura(FISHING_RACK) or HasAura(FISHING_HUT)) then
		Line("Fishing camp up: its Bloated fish are not counted.")
	end
	if entry.kind ~= "fish" then
		local harvest = Gathering.PerkRank(BOUNTIFUL_HARVEST)
		Line(entry.seenNodes > 0 and "Scarce materials as your loops saw them."
			or ("Scarce materials not counted until a loop sees them%s."):format(
				harvest and (" (Bountiful Harvest %d/5)"):format(harvest) or ""))
	end
	if entry.yoursTotal then
		local total, hour, place = Yours(entry.zone, entry.kind, ns.ActiveHouseKey())
		GameTooltip_AddBlankLineToTooltip(GameTooltip)
		Line(("Your loops: %s from %d visits in %d min%s"):format(Money(total), place.visits, math.floor(place.seconds / 60),
			hour and (", %s an hour"):format(Money(hour)) or ""))
		local got = {}
		for item, units in pairs(place.loot) do
			got[#got + 1] = { item = item, units = units }
		end
		table.sort(got, function(a, b)
			return a.units > b.units or (a.units == b.units and a.item < b.item)
		end)
		for index = 1, math.min(6, #got) do
			Line(("%d %s"):format(got[index].units, Market:ItemName(got[index].item) or ("item " .. got[index].item)))
		end
	end
	GameTooltip_AddInstructionLine(GameTooltip, entry.route and "Click: show on the map, waypoint on its richest spot. Click the map for another stop."
		or entry.spots and "Click: show on the map, waypoint on its best water. Click the map for another."
		or "Click: show on the map.")
	GameTooltip:Show()
end

local function BuildOptionsMenu(_, root)
	local options = ns.db.options.gathering
	root:CreateTitle("Way")
	for _, kind in ipairs({ false, unpack(KIND_ORDER) }) do
		root:CreateRadio(kind and KINDS[kind].label or "Any way", function()
			return (options.kind or false) == kind
		end, function()
			options.kind = kind or nil
			UI:Refresh(true)
		end)
	end
	root:CreateDivider()
	W.AddColumnsMenu(root, list)
end

local function UpdateLoopButton()
	local loop = Gathering:Running()
	loopButton:SetText(loop and "Stop loop" or "Start loop")
end

local function Build(frame)
	page = CreateFrame("Frame", nil, frame)
	page:SetAllPoints()

	local searchBox = CreateFrame("EditBox", nil, page, "SearchBoxTemplate")
	searchBox:SetSize(200, 20)
	searchBox:SetPoint("TOPLEFT", 76, -32)
	searchBox:HookScript("OnTextChanged", function(self)
		local text = self:GetText():lower()
		if text ~= search then
			search = text
			UI:Refresh(true)
		end
	end)

	fitButton = CreateFrame("CheckButton", nil, page, "UICheckButtonTemplate")
	fitButton:SetSize(24, 24)
	fitButton:SetPoint("LEFT", searchBox, "RIGHT", 12, 0)
	fitButton.Text:SetText("My level & skill")
	fitButton:SetChecked(ns.db.options.gathering.fit)
	fitButton:SetScript("OnClick", function(self)
		local checked = self:GetChecked()
		ns.db.options.gathering.fit = checked
		PlaySound(checked and SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_ON or SOUNDKIT.IG_MAINMENU_OPTION_CHECKBOX_OFF)
		UI:Refresh(true)
	end)
	fitButton:SetScript("OnEnter", function(self)
		W.ShowTip(self, "My level & skill", "Only zones your level reaches, ways you have the profession for, and nodes your skill can gather.")
	end)
	fitButton:SetScript("OnLeave", GameTooltip_Hide)

	local options = CreateFrame("DropdownButton", nil, page, "WowStyle1FilterDropdownTemplate")
	options:SetText("Options")
	options:SetPoint("TOPRIGHT", -12, -32)
	options:SetupMenu(BuildOptionsMenu)

	-- The map, at the right: its title and arrows over it, a note under it.
	local mapInset = CreateFrame("Frame", nil, page, "InsetFrameTemplate")
	mapInset:SetPoint("TOPRIGHT", frame.Inset, "TOPRIGHT")
	mapInset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, STATUS_HEIGHT + BUTTON_ROW_HEIGHT)
	mapInset:SetWidth(MAP_WIDTH + 12)
	mapTitle = page:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	mapTitle:SetPoint("TOP", mapInset, "TOP", 0, -10)
	local back = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
	back:SetSize(24, 20)
	back:SetPoint("TOPLEFT", mapInset, "TOPLEFT", 6, -6)
	back:SetText("<")
	back:SetScript("OnClick", function()
		Flip(-1)
	end)
	local forward = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
	forward:SetSize(24, 20)
	forward:SetPoint("TOPRIGHT", mapInset, "TOPRIGHT", -6, -6)
	forward:SetText(">")
	forward:SetScript("OnClick", function()
		Flip(1)
	end)
	mapFrame = CreateFrame("Frame", nil, page)
	mapFrame:SetSize(MAP_WIDTH, MAP_HEIGHT)
	mapFrame:SetPoint("TOP", mapInset, "TOP", 0, -32)
	mapFrame:SetClipsChildren(true)
	mapFrame:EnableMouse(true)
	mapFrame:SetScript("OnMouseUp", function(self)
		local x, y = GetCursorPosition()
		local scale = self:GetEffectiveScale()
		Gathering:PinNear((x / scale - self:GetLeft()) / self:GetWidth() * 1000, (self:GetTop() - y / scale) / self:GetHeight() * 1000)
	end)
	mapNote = page:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	mapNote:SetPoint("TOP", mapFrame, "BOTTOM", 0, -8)
	mapNote:SetWidth(MAP_WIDTH)

	local inset = CreateFrame("Frame", nil, page, "InsetFrameTemplate")
	inset:SetPoint("TOPLEFT", frame.Inset, "TOPLEFT")
	inset:SetPoint("BOTTOMRIGHT", mapInset, "BOTTOMLEFT", -4, 0)

	-- The bottom row: a loop, started and stopped by hand.
	loopButton = CreateFrame("Button", nil, page, "UIPanelButtonTemplate")
	loopButton:SetSize(96, 22)
	loopButton:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 10, STATUS_HEIGHT + 3)
	loopButton:SetScript("OnClick", function()
		if Gathering:Running() then
			Gathering:Stop()
		else
			Gathering:Start()
		end
		UpdateLoopButton()
	end)
	loopButton:SetScript("OnEnter", function(self)
		W.ShowTip(self, "Loop", "While a loop runs, what each node, skinning or catch gives is noted, with where."
			.. " Yours/h, and a node's price once seen 10 times, come from it.")
	end)
	loopButton:SetScript("OnLeave", GameTooltip_Hide)
	UpdateLoopButton()

	list = W.CreateList({
		parent = page, inset = inset, columns = COLUMNS, sortKey = "perHour",
		-- What the window leaves beside the map, so the zone's name takes the rest.
		width = UI.LIST_WIDTH - (MAP_WIDTH + 12) - 4,
		hidden = function()
			return ns.db.options.hiddenGatheringColumns
		end,
		item = function()
			return nil
		end,
		icon = function(entry)
			return entry.icon
		end,
		fill = FillRow,
		tooltip = ShowTooltip,
		select = function(entry)
			Gathering:ShowOnMap(entry)
			Gathering:Pin(entry)
			list:UpdateSelection()
		end,
		isSelected = function(entry)
			return entry == shown
		end,
		onSort = function()
			UI:Refresh(true)
		end,
	})
end

function Gathering:SetShown(shown_, frame)
	if shown_ and not page then
		Build(frame)
	end
	if page then
		page:SetShown(shown_)
	end
end

local function Message(entries)
	if not next(PLACES) then
		return "No gathering data."
	elseif not entries then
		return ("No prices for %s yet.\n/reload, wait two minutes, then /reload again."):format(ns.ActiveHouseLabel())
	elseif #entries == 0 then
		return ns.db.options.gathering.fit and "Nothing your level and skills reach.\nUntick My level & skill."
			or "Nothing matches.\nClear the search or loosen Options."
	end
end

local function UpdateStatus()
	local parts = { ns.ActiveHouseLabel() }
	local harvest, luremaster = Gathering.PerkRank(BOUNTIFUL_HARVEST), Gathering.PerkRank(LUREMASTER)
	if harvest or luremaster then
		parts[#parts + 1] = ("Bountiful Harvest %d/5, Luremaster %d/2"):format(harvest or 0, luremaster or 0)
	end
	local loop = Gathering:Running()
	if loop then
		parts[#parts + 1] = ("Loop: %d nodes, %d min"):format(#loop.visits, math.floor((time() - loop.start) / 60))
	end
	if Market.house then
		parts[#parts + 1] = UI.PricesAge(Market.house)
	end
	UI.SetStatus(table.concat(parts, "   |   "))
end

function Gathering:Refresh(resetScroll)
	local options = ns.db.options.gathering
	fitButton:SetChecked(options.fit)
	UpdateLoopButton()
	local entries = self:List({ kind = options.kind, fit = options.fit, search = search })
	Market:Sort(entries or {}, list.sortKey, list.descending)
	list:SetEntries(entries or {}, resetScroll)
	list:SetMessage(Message(entries))
	carousel = {}
	for index = 1, math.min(CAROUSEL, entries and #entries or 0) do
		carousel[index] = entries[index]
	end
	-- The row on the map stays, found again by its zone and way; else the best.
	local again
	for _, entry in ipairs(entries or {}) do
		if shown and entry.zone == shown.zone and entry.kind == shown.kind then
			again = entry
		end
	end
	self:ShowOnMap(again or carousel[1])
	UpdateStatus()
end

------------------------------------------------------------------------
-- Events
------------------------------------------------------------------------
local events = CreateFrame("Frame")
events:RegisterEvent("UNIT_SPELLCAST_SENT")
events:RegisterEvent("LOOT_OPENED")
events:SetScript("OnEvent", function(_, event, ...)
	if not ns.db then
		return
	elseif event == "UNIT_SPELLCAST_SENT" then
		local unit, target, _, spellID = ...
		Gathering:NoteCast(unit, target, spellID)
	elseif event == "LOOT_OPENED" then
		Gathering:NoteLoot()
	end
end)
