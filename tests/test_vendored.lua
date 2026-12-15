-- Sales to a vendor, under plain Lua 5.1: noted from the merchant's buyback list as it
-- grows, once across a /reload, taken back when bought back, then replayed in the Trades
-- view as sales with no cut.
-- Usage: lua tests/test_vendored.lua <addon dir> <fixture dir>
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

local function Load()
	local ns = Stub.LoadAddon(addonDir, dataDir, function(name)
		if name == "Recipes.lua" then
			Tradewinds_Recipes.items[120] = { "Page X", 1, 15, 0 }
		end
	end)
	Stub.Fire("ADDON_LOADED", "Tradewinds")
	Stub.Fire("PLAYER_LOGIN")
	return ns
end

local now = os.time()
local DAY = 86400
local KYTHE = "Player-91-0000000A"
local HOUSE = "Alliance Auction House"
-- Kythe bought ten Page X at 1s each, listed them, and they came back: 30c of deposit lost.
TradewindsDB = {
	holdings = { characters = {
		[KYTHE] = { name = "Kythe", surname = "Fiddlepaw", house = "us-rppvp-alliance", bags = { [120] = 2 } },
	} },
	history = { events = {
		{ t = now - 3 * DAY, who = KYTHE, kind = "bought", key = 120, name = "Page X", count = 10, price = 1000, from = HOUSE },
		{ t = now - 3 * DAY + 60, who = KYTHE, kind = "listed", key = 120, name = "Page X", count = 10, open = 0, each = 300,
			deposit = 30, hours = 24 },
		{ t = now - 2 * DAY + 60, who = KYTHE, kind = "expired", key = 120, name = "Page X", count = 10, deposit = 30, from = HOUSE },
	} },
}
local ns = Load()
Stub.Fire("PLAYER_ENTERING_WORLD", true, false)
local function Vendored()
	local found = {}
	for _, event in ipairs(ns.db.history.events) do
		if event.kind == "vendored" then
			found[#found + 1] = ("%s x%d %d"):format(tostring(event.key), event.count, event.price)
		end
	end
	return table.concat(found, ", ")
end
local LINK = "|cffffffff|Hitem:120::::::::60:::::::::|h[Page X]|h|r"

-- Noting a sale ---------------------------------------------------------------------------
Stub.buyback = {}
Stub.Fire("MERCHANT_SHOW")
eq(Vendored(), "", "an empty buyback list notes nothing")
Stub.buyback = { { link = LINK, name = "Page X", price = 200, count = 4 } }
Stub.Fire("MERCHANT_UPDATE")
eq(Vendored(), "120 x4 200", "four pages sold for 2s: what is new on the buyback list")
Stub.Fire("BAG_UPDATE_DELAYED")
eq(Vendored(), "120 x4 200", "read again, it is not noted twice")
Stub.buyback[2] = { link = "|cff9d9d9d|Hitem:121::::::::60:::::::::|h[Broken Tooth]|h|r", name = "Broken Tooth", price = 7, count = 1 }
Stub.Fire("MERCHANT_UPDATE")
eq(Vendored(), "120 x4 200", "junk the history has never seen is left out")
Stub.Fire("MERCHANT_CLOSED")

-- A /reload keeps the buyback list, and Tradewinds what it last read of it.
ns = Load()
Stub.Fire("PLAYER_ENTERING_WORLD", false, true)
Stub.buyback = {}
Stub.Fire("MERCHANT_SHOW")
eq(Vendored(), "120 x4 200", "a list not read yet is not taken for everything bought back")
Stub.buyback = { { link = LINK, name = "Page X", price = 200, count = 4 } }
Stub.Fire("MERCHANT_UPDATE")
eq(Vendored(), "120 x4 200", "after a /reload what was noted is not noted again")
Stub.buyback[2] = { link = LINK, name = "Page X", price = 100, count = 2 }
Stub.Fire("MERCHANT_UPDATE")
eq(Vendored(), "120 x4 200, 120 x2 100", "two more sold")
table.remove(Stub.buyback, 2)
Stub.Fire("MERCHANT_UPDATE")
eq(Vendored(), "120 x4 200", "and bought back: no longer a sale")
Stub.Fire("MERCHANT_CLOSED")

-- A new login empties the buyback list: the same four pages sold again are a new sale.
Stub.Fire("PLAYER_ENTERING_WORLD", true, false)
Stub.buyback = { { link = LINK, name = "Page X", price = 200, count = 4 } }
Stub.Fire("MERCHANT_SHOW")
eq(Vendored(), "120 x4 200, 120 x4 200", "after a logout the same sale is a new one")
Stub.Fire("MERCHANT_CLOSED")

-- Deleting -----------------------------------------------------------------------------------
-- The two pages left, deleted: the game asks with them on the cursor, then its dialog deletes.
local function Deleted()
	local found = {}
	for _, event in ipairs(ns.db.history.events) do
		if event.kind == "deleted" then
			found[#found + 1] = ("%s x%d %d"):format(tostring(event.key), event.count, event.price)
		end
	end
	return table.concat(found, ", ")
end
Stub.containers[0] = { Stub.Slot(120, 2), Stub.Slot(121, 1) }
Stub.cursor = ItemLocation:CreateFromBagAndSlot(0, 2)
Stub.Fire("DELETE_ITEM_CONFIRM", "Broken Tooth", 0, 0, 0)
DeleteCursorItem()
eq(Deleted(), "", "junk the history has never seen is left out")
Stub.cursor = ItemLocation:CreateFromBagAndSlot(0, 1)
Stub.Fire("DELETE_ITEM_CONFIRM", "Page X", 1, 0, 0)
eq(Deleted(), "", "asked is not deleted: the dialog may be turned down")
DeleteCursorItem()
eq(Deleted(), "120 x2 0", "deleted: both pages, a sale for nothing")
DeleteCursorItem()
eq(Deleted(), "120 x2 0", "once")

-- The Trades view --------------------------------------------------------------------------
-- The 30c deposit lost on the ten pages is 3c a page, on each sale of them. The first four:
-- 2s with no cut, less 12c, less 4 x 1s = -2s 12c; the next four the same. The two left were
-- deleted: nothing back, less 6c and 2 x 1s.
local events = ns.db.history.events
events[#events - 1].t, events[#events].t = now - DAY, now - 60
local sales = {}
for _, row in ipairs(ns.Trades:List({ days = 0, search = "" })) do
	sales[#sales + 1] = ("%s %s %d got %d lost %d cost %d profit %d"):format(row.statusLabel, row.status, row.units, row.got or 0,
		row.lost or 0, row.cost or 0, row.profit or 0)
end
table.sort(sales)
eq(table.concat(sales, " / "), "Deleted sold 2 got 0 lost 6 cost 200 profit -206 / "
	.. "Vendored sold 4 got 200 lost 12 cost 400 profit -212 / Vendored sold 4 got 200 lost 12 cost 400 profit -212",
	"each sale to a vendor is a sale with no cut, set against what the pages cost; the deleted two, a loss of what they cost;"
	.. " each charged its pages' share of the deposit lost")
-- The deleted pages count against the way they were had, as a sale for nothing.
local how
for _, row in ipairs(ns.Trades:List({ days = 0, search = "" })) do
	if row.statusLabel == "Deleted" then how = row.how end
end
local deletedIn
for _, sum in ipairs(ns.Trades:Breakdown({ days = 0, search = "" })) do
	if sum.how == how then deletedIn = sum.sales .. " sales, profit " .. sum.profit end
end
eq(deletedIn, "3 sales, profit -630", "in its way's row: 3 sales, -200 - 230 - 200")

-- Every event: a sale to a vendor adds to what was sold.
local list, summary = ns.History:List({ days = 0, ownOnly = false, search = "", listings = true, sales = true,
	purchases = true, returns = true, crafts = true, mail = true })
local vendored = 0
for _, entry in ipairs(list) do
	if entry.kind == "vendored" then vendored = vendored + entry.gain end
	if entry.kind == "deleted" then vendored = vendored + 1000 * entry.gain end
end
eq(vendored .. " " .. summary.sold .. " " .. summary.gain, "400 400 -630", "sold 4s, less 10s bought and 30c lost; deleting adds nothing")

io.write(("%d checks, %d failed\n"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
