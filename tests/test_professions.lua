-- Tradewinds on the game's profession window, under plain Lua 5.1: the selected recipe's
-- cost and profit under its reagents, and a Search button that puts its reagents on the
-- shopping list; nothing of it with Auctionator loaded, which adds its own.
-- Usage: lua tests/test_professions.lua <addon dir> <fixture dir>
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

-- The game's profession window, as far as Tradewinds uses it: the crafting page's recipe
-- form, its reagents above, and the count beside Create All.
local function ProfessionsWindow()
	local form = Stub.NewWidget("Frame")
	form.Reagents, form.OptionalReagents = Stub.NewWidget("Frame"), Stub.NewWidget("Frame")
	form.OptionalReagents:Hide()
	function form:Init(recipeInfo) self.currentRecipeInfo = recipeInfo end
	function form:GetRecipeInfo() return self.currentRecipeInfo end
	local count = Stub.NewWidget("EditBox")
	count.value = 1
	function count:GetValue() return self.value end
	return { CraftingPage = { SchematicForm = form, CreateMultipleInputBox = count } }
end

-- With Auctionator, its own line and button serve: Tradewinds adds nothing.
Stub.UseAuctionator()
local ns = Stub.LoadAddon(addonDir, dataDir)
Stub.Fire("ADDON_LOADED", "Tradewinds")
Stub.Fire("PLAYER_LOGIN")
TradewindsDB.options.basis = 1 -- the market value these sums are worked on
ProfessionsFrame = ProfessionsWindow()
local frames = #Stub.frames
Stub.Fire("TRADE_SKILL_SHOW")
eq(#Stub.frames, frames, "with Auctionator loaded, nothing on the profession window")

rawset(_G, "Auctionator", nil)
ns = Stub.LoadAddon(addonDir, dataDir)
-- Usual prices in the Alliance house: Herb A 2s 50c, Potion P 12s, Oil O 2s, Batch B 40c.
Tradewinds_Prices.houses["us-rppvp-alliance"].usual = "100:250:14:0;102:1200:14:0;103:200:14:0;105:40:14:0"
Stub.Fire("ADDON_LOADED", "Tradewinds")
Stub.Fire("PLAYER_LOGIN")
TradewindsDB.options.basis = 1 -- the market value these sums are worked on
ProfessionsFrame = ProfessionsWindow()
local form = ProfessionsFrame.CraftingPage.SchematicForm
-- The window opens on a recipe Tradewinds has no data for: nothing shows.
form:Init({ recipeID = 1 })
Stub.Fire("TRADE_SKILL_SHOW")
local panel
for _, frame in ipairs(Stub.frames) do
	if frame.parent == form then panel = frame end
end
eq(panel ~= nil and not panel:IsShown(), true, "a panel under the recipe form, hidden for a recipe it does not know")

local W = ns.Widgets
-- Potion P, at the market values: two Herb A at 2s and an Empty Vial from a vendor at 4c,
-- 4s 4c; it sells for 10s less a 5% cut of 50c: 10s - 50c - 4s 4c = 5s 46c a craft. At the
-- usual prices it makes 12s - 60c - (2 x 2s 50c + 4c) = 6s 36c: 546 / 636 - 1 = 14% less.
form:Init({ recipeID = 9001 })
eq(panel:IsShown(), true, "shown once a recipe it knows is chosen")
eq(panel.text.text, "To craft: " .. W.Money(404) .. "\nProfit: " .. W.SignedMoney(546) .. " ("
	.. W.SignedPercent(546 / 636 - 1) .. " vs usual)",
	"what a craft costs, and makes after the cut against what it usually makes")
eq(W.SignedPercent(546 / 636 - 1):match("%-14%%") ~= nil, true, "14% under")
eq(panel.points[1][2], form.Reagents, "under the reagents")
form.OptionalReagents:Show()
form:Init({ recipeID = 9001 })
eq(panel.points[1][2], form.OptionalReagents, "or under the optional reagents, when shown")
-- Oil O makes two from a Herb A: 2 x 5s = 10s, less a 50c cut and 2s, 7s 50c; usually
-- 2 x 2s = 4s, less 20c and 2s 50c, 1s 30c: 750 / 130 - 1, 477% more.
form:Init({ recipeID = 9002 })
eq(panel.text.text:match("Profit: .*"), "Profit: " .. W.SignedMoney(750) .. " (" .. W.SignedPercent(750 / 130 - 1) .. " vs usual)",
	"a craft that makes two")
-- Batch B makes five: 5 x 1s = 5s, less 25c and 2s, 2s 75c; usually 5 x 40c = 2s, less 10c
-- and 2s 50c: a loss of 60c, which no percent is taken of.
form:Init({ recipeID = 9004 })
eq(panel.text.text:match("Profit: .*"), "Profit: " .. W.SignedMoney(275) .. " (usual " .. W.SignedMoney(-60) .. ")",
	"a usual loss is shown as it is")

-- Rare R's product has no listing (its Herb A, 2s); Mystery M's reagent no price.
form:Init({ recipeID = 9006 })
eq(panel.text.text, "To craft: " .. W.Money(200) .. "\nProfit: none listed", "a product with no listing")
form:Init({ recipeID = 9005 })
eq(panel.text.text:match("^To craft: no price for ") ~= nil, true, "a reagent with no price is named")

-- Search: the reagents not sold by a vendor, for the crafts in the count box.
form:Init({ recipeID = 9001 })
ProfessionsFrame.CraftingPage.CreateMultipleInputBox.value = 3
panel.search.scripts.OnClick(panel.search, "LeftButton")
local list = ns.db.shopping.lists.Tradewinds
eq(#list .. " " .. list[1].name .. " " .. tostring(list[1].count), "1 Herb A 6",
	"three crafts of Potion P: six Herb A; the vial comes from a vendor")

-- The Crafting tab's safe margin: the reagents at today's prices, the sale at the usual price
-- when today's is higher. Oil O makes two, at 5s today and 2s usually, from one Herb A at 2s:
-- 2 x 2s less the 5% cut, 3s 80c, less 2s, 1s 80c over 2s, 90%, where today's margin is
-- 10s less 50c and 2s, 7s 50c over 2s, 375%. Batch B makes five, at 1s today and 40c usually:
-- 5 x 40c less 10c, 1s 90c, less 2s, -10c over 2s, -5%. Potion P sells under its usual 12s
-- today: its safe margin is its margin.
local function Row(name)
	for _, entry in ipairs(ns.Market:List("alchemy", { search = "" })) do
		if entry.name == name then return entry end
	end
end
eq(Row("Oil O").margin .. " " .. Row("Oil O").safeMargin, 750 / 200 .. " " .. 180 / 200,
	"a craft dear today: the safe margin sells it at the usual price")
eq(Row("Batch B").safeMargin, -10 / 200, "and may be a loss there")
eq(Row("Potion P").safeMargin, Row("Potion P").margin, "a craft cheap today: the safe margin is the margin")

Stub.professions = { nil, 171 }
Tradewinds_Toggle()
local scrollBox = Stub.FindByTemplate("WowScrollBoxList")
local oilRow
for _, row in ipairs(scrollBox.rows) do
	if row.entry and row.entry.name == "Oil O" then oilRow = row end
end
eq(oilRow.cells[7].text, W.Percent(0.9), "the safe margin cell, coloured as Margin")
Stub.tooltip = {}
oilRow.scripts.OnEnter(oilRow)
local lines = {}
for _, line in ipairs(Stub.tooltip) do
	if tostring(line):find("today") then lines[#lines + 1] = line end
end
-- Herb A's usual is 2s 50c: the 2s reagents now are 20% under it, which is good; the two oils
-- sell for 10s, 150% over their usual 4s.
eq(table.concat(lines, " | "), "Reagents today: " .. W.Money(200) .. " (" .. W.SignedPercent(-0.2, true) .. " vs usual) | "
	.. "Sells today: " .. W.Money(1000) .. " (" .. W.SignedPercent(1.5) .. " vs usual)",
	"pointing at the row: the reagents and the sale against their usual prices")

io.write(("%d checks, %d failed\n"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
