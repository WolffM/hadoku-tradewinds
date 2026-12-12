-- Profession leveling, under plain Lua 5.1: crafts noted with the skill they raised, then
-- the history replayed, what came of those crafts summed apart from the rest.
-- Usage: lua tests/test_leveling.lua <addon dir> <fixture dir>
local addonDir, dataDir = arg[1], arg[2]
package.path = arg[0]:match("^(.*)/[^/]*$") .. "/?.lua;" .. package.path
local Stub = require("wow_stub")

local failures, checks = 0, 0
local function eq(actual, expected, label)
	checks = checks + 1
	if actual ~= expected then
		failures = failures + 1
		io.stderr:write(("FAIL %s: got %s, expected %s\n"):format(label, tostring(actual), tostring(expected)))
	end
end

-- The fixture has no gathering profession's craft: Camp Chair, skinning's, one Herb A.
local ns = Stub.LoadAddon(addonDir, dataDir, function(file)
	if file == "Recipes.lua" then
		Tradewinds_Recipes.professions.skinning = "Skinning"
		table.insert(Tradewinds_Recipes.recipes, { "Camp Chair", "skinning", 110, 1, { { 100, 1 } }, 9010, nil, 20, 20, nil })
		Tradewinds_Recipes.items[110] = { "Camp Chair", 1, 0, 1 }
	end
end)

local now = os.time()
local KYTHE = "Player-91-0000000A"
local HOUSE = "Alliance Auction House"
local ALCHEMY, SKINNING = 171, 393
Stub.professions = { ALCHEMY, SKINNING }
Stub.professionRank[ALCHEMY], Stub.professionRank[SKINNING] = 60, 1

-- Kythe bought ten Herb A at 100 each; holds the Elixir E it will make.
TradewindsDB = {
	vendorBuy = { [3371] = 4 },
	holdings = { characters = {
		[KYTHE] = { name = "Kythe", surname = "Fiddlepaw", house = "us-rppvp-alliance", bags = { [104] = 1, [100] = 4 } },
	} },
	history = { events = {
		{ t = now - 86400, who = KYTHE, kind = "bought", key = 100, name = "Herb A", count = 10, price = 1000, from = HOUSE },
	} },
}
Stub.Fire("ADDON_LOADED", "Tradewinds")
Stub.Fire("PLAYER_LOGIN")
Stub.Fire("PLAYER_ENTERING_WORLD", true, false)
local Trades, db = ns.Trades, ns.db
local events = db.history.events

local function Skill(run)
	return ("%s +%s to %s"):format(tostring(run.profession), tostring(run.skillUp), tostring(run.skill))
end

------------------------------------------------------------------------
-- Noting the skill a run raised
------------------------------------------------------------------------
-- The point already shown when the cast succeeds.
Stub.professionRank[ALCHEMY] = 61
Stub.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-1", 9001)
local potions = events[2]
eq(Skill(potions), "alchemy +1 to 61", "a point shown by the time the craft is noted is its run's")

-- The point shown only after the cast, with SKILL_LINES_CHANGED.
Stub.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-2", 9001)
eq(Skill(potions), "alchemy +1 to 61", "a craft with no point yet adds none")
Stub.professionRank[ALCHEMY] = 62
Stub.Fire("SKILL_LINES_CHANGED")
eq(Skill(potions) .. " x" .. potions.crafts, "alchemy +2 to 62 x2", "a point shown just after goes on the run just made")

-- A point shown before the craft that brought it, with no run of the profession that
-- recent: it waits for the craft.
potions.last = now - 10
Stub.professionRank[ALCHEMY] = 63
Stub.Fire("SKILL_LINES_CHANGED")
eq(#events .. " " .. Skill(potions), "2 alchemy +2 to 62", "a point with no run just made goes on none yet")
Stub.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-3", 9002)
local oils = events[3]
eq(oils.name .. " " .. Skill(oils), "Oil O alchemy +1 to 63", "and on the craft that follows it")

-- A run that raised nothing.
oils.last = now - 120
Stub.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-4", 9003)
local elixir = events[4]
eq(elixir.name .. " " .. tostring(elixir.skillUp), "Elixir E nil", "a run that raised no skill has none")

-- A gathering profession's craft is not leveling, even when its skill rose.
Stub.professionRank[SKINNING] = 2
Stub.Fire("UNIT_SPELLCAST_SUCCEEDED", "player", "Cast-5", 9010)
local chair = events[5]
eq(chair.name .. " " .. tostring(chair.skillUp), "Camp Chair nil", "a gathering profession's rise is none")
Stub.professionRank[SKINNING] = 3
Stub.Fire("SKILL_LINES_CHANGED")
eq(tostring(chair.skillUp), "nil", "nor after")

-- Another profession's rise does not go on a run of this one.
elixir.last = now
Stub.professionRank[ALCHEMY] = 64
Stub.Fire("SKILL_LINES_CHANGED")
eq(tostring(elixir.skillUp), "nil", "a rise goes on a run of its own profession only")

------------------------------------------------------------------------
-- The replay
------------------------------------------------------------------------
-- One Potion P disenchanted into two Cloth C; those and the other potion sold; the chair sold.
for _, event in ipairs({
	{ t = now + 10, who = KYTHE, kind = "disenchanted", key = 102, name = "Potion P", count = 1, got = { { 108, 2, 2000 } } },
	{ t = now + 20, who = KYTHE, kind = "sold", key = 108, name = "Cloth C", count = 2, price = 1600, cut = 80, from = HOUSE },
	{ t = now + 30, who = KYTHE, kind = "sold", key = 102, name = "Potion P", count = 1, price = 1000, cut = 50, from = HOUSE },
	{ t = now + 40, who = KYTHE, kind = "sold", key = 110, name = "Camp Chair", count = 1, price = 300, cut = 15, from = HOUSE },
}) do
	events[#events + 1] = event
end

local rows = Trades:Replay()
local function Row(name, status)
	for _, row in ipairs(rows) do
		if row.name == name and row.status == status then
			return row
		end
	end
end
local function Show(row)
	return row and ("%s %s cost %s got %s profit %s %s"):format(row.how, row.status, tostring(row.cost), tostring(row.got),
		tostring(row.profit), tostring(row.profession)) or "none"
end
-- Potion P: four Herb A at 100 and two vials at 4 for two, 204 each. Its disenchant's two
-- Cloth C carry the 204; sold for 1600 less the 80 cut.
eq(Show(Row("Cloth C", "sold")), "leveling sold cost 204 got 1520 profit 1316 alchemy",
	"what disenchanting a leveling craft gave is leveling")
eq(Show(Row("Potion P", "sold")), "leveling sold cost 204 got 950 profit 746 alchemy", "a leveling craft sold is leveling")
-- Elixir E: two Oil O at 50 (one Herb A for two) and a vial at 4. Its run raised nothing, but
-- its reagents came of leveling.
eq(Show(Row("Elixir E", "holding")):match("^(%S+ %S+ cost %d+)"), "leveling holding cost 104",
	"a craft of what leveling made is leveling")
eq(Show(Row("Camp Chair", "sold")), "crafted sold cost 100 got 285 profit 185 nil", "another craft is crafted")

-- A run marked as leveling afterwards, its points not known: the chair's.
chair.profession, chair.inferred = "skinning", true
rows = Trades:Replay()
eq(Show(Row("Camp Chair", "sold")), "leveling sold cost 100 got 285 profit 185 skinning", "a run marked afterwards is leveling")
chair.profession, chair.inferred = nil, nil
rows = Trades:Replay()

local sums = Trades:Breakdown({ days = 0, search = "" })
local by = {}
for _, sum in ipairs(sums) do
	by[sum.how] = sum
end
local leveling = by.leveling
eq(("%s: %d sales, cost %d, got %d, profit %d, held cost %d"):format(leveling.name, leveling.sales, leveling.cost,
	leveling.got, leveling.profit, leveling.heldCost),
	"Profession leveling: 2 sales, cost 408, got 2470, profit 2062, held cost 104", "the breakdown sums leveling apart")
local alchemy = leveling.professions.alchemy
eq(("%s %d %d %d"):format(alchemy.name, alchemy.cost, alchemy.got, alchemy.heldCost), "Alchemy 408 2470 104",
	"and by profession")
eq(("%d %d %d"):format(by.crafted.sales, by.crafted.cost, by.crafted.profit), "1 100 185", "crafting keeps the rest")
eq(by.disenchanted, nil, "disenchanting, with none of its own, is no row")

-- Switched off under Options > AddOns, leveling is crafting and disenchanting again.
db.options.leveling = false
rows = Trades:Replay()
eq(Show(Row("Cloth C", "sold")):match("^%S+") .. " " .. Show(Row("Potion P", "sold")):match("^%S+"), "disenchanted crafted",
	"leveling off: its trades are crafted and disenchanted")
by = {}
for _, sum in ipairs(Trades:Breakdown({ days = 0, search = "" })) do
	by[sum.how] = sum
end
eq(tostring(by.leveling) .. " " .. by.crafted.sales .. " " .. by.disenchanted.sales, "nil 2 1", "and the breakdown has no row of it")
db.options.leveling = true

-- The option hides it from the list.
db.options.trades.leveling = false
local entries = Trades:List({ days = 0, search = "" })
local shown = 0
for _, entry in ipairs(entries) do
	shown = shown + (entry.how == "leveling" and 1 or 0)
end
eq(shown, 0, "unticked, leveling is not listed")

io.write(("%d checks, %d failed\n"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
