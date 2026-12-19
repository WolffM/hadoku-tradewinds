-- The Crates tab, under plain Lua 5.1: the cheapest way to fill each Waylaid Crate, worked
-- against hand-made numbers, then the page that shows it.
-- Usage: lua tests/test_crates.lua <addon dir> <fixture dir>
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

-- Three crates. 950 holds herbs: 20 Herb A or 10 Oil O. 951 holds bars, crafted goods: 3000
-- Herb A, more than are listed, or 2 Elixir E. 952 holds parts; nobody lists that crate.
local ns = Stub.LoadAddon(addonDir, dataDir, function(name)
	if name == "Recipes.lua" then
		local items = Tradewinds_Recipes.items
		items[950] = { "Waylaid Crate: Apprentice Herbs", 1, 15, 0 }
		items[951] = { "Waylaid Crate: Expert Ingots", 2, 15, 0 }
		items[952] = { "Waylaid Crate: Artisan Parts", 2, 15, 0 }
	elseif name == "Sources.lua" then
		Tradewinds_Sources.crates = {
			[950] = { tier = "Apprentice", gathered = true, fills = { { 100, 20 }, { 103, 10 } } },
			[951] = { tier = "Expert", gathered = false, fills = { { 100, 3000 }, { 104, 2 } } },
			[952] = { tier = "Artisan", gathered = false, fills = { { 108, 5 } } },
		}
	end
end)
-- id:market:lowest:median:listed:sold
Tradewinds_Prices.houses["us-rppvp-alliance"].data = "100:18:17:19:2000:900;103:50:48:52:1300:800;104:39000:38000:40000:150:190;"
	.. "108:40:40:40:3000:500;950:400:300:450:5:2;951:1000:800:1100:1:1"
Stub.Fire("ADDON_LOADED", "Tradewinds")
Stub.Fire("PLAYER_LOGIN")
local Crates, options = ns.Crates, ns.db.options

local function List(filter)
	local found = Crates:List({ tier = filter.tier, listed = filter.listed, search = filter.search or "" })
	ns.Market:Sort(found, "perFavor", false)
	return found
end
local function Keys(found)
	local keys = {}
	for index, entry in ipairs(found) do keys[index] = entry.item end
	return table.concat(keys, " ")
end

-- The list ------------------------------------------------------------------------------
-- 950: 20 Herb A at 18c = 360, 10 Oil O at 50c = 500: Herb A. The crate's cheapest buyout is
--   300: 660 in all, for 5 Favor (an Apprentice crate of gathered goods): 132 a Favor.
-- 951: 3000 Herb A = 54000, but only 2000 are listed; 2 Elixir E = 78000. With the crate at
--   800: 78800, for 30 Favor (an Expert crate of crafted goods, twice 15): 2626.67 a Favor.
-- 952: 5 Cloth C = 200, but no crate to buy; 40 Favor (Artisan, crafted).
local all = List({})
eq(Keys(all), "950 951 952", "the cheapest Favor first; a crate nobody lists last")
local herbs, ingots, parts = all[1], all[2], all[3]
eq(herbs.name .. ", " .. herbs.fillName .. " " .. herbs.fill.count .. " " .. herbs.fillCost .. " " .. herbs.total
	.. " " .. herbs.favor .. " " .. herbs.copper, "Apprentice Herbs, Herb A 20 360 660 5 250", "950: its cheapest fill, total and pay")
eq(herbs.perFavor, 132, "950: per Favor")
eq(ingots.fillName .. " " .. ingots.total .. " " .. ingots.favor .. " " .. ingots.copper, "Elixir E 78800 30 1500",
	"951: a fill with too few listed loses to one that can be bought, though dearer")
eq(ingots.perFavor, 78800 / 30, "951: per Favor")
eq(tostring(parts.total) .. " " .. parts.favor .. " " .. tostring(parts.copper) .. " " .. tostring(parts.unconfirmed),
	"nil 40 nil true", "952: no crate to buy; Artisan pay is players' report, and its silver unknown")
eq(Crates:Cheapest(all), 3 * 660, "You're Hired!: three of the cheapest crate, since five are listed")
eq(Crates:Cheapest({ ingots, parts }), nil, "and nothing when fewer than three can be bought")
eq(Keys(List({ tier = "Expert" })), "951", "one tier")
eq(Keys(List({ listed = true })), "950 951", "only crates on the auction house")
eq(Keys(List({ search = "elixir" })), "951", "search by the fill too")

-- The page ------------------------------------------------------------------------------
SlashCmdList.TRADEWINDS("crates")
eq(TradewindsFrame.selectedTab .. " " .. tostring(ns.db.options.moreTab), "7 true",
	"/tw crates opens the seventh tab, More, which four pages share and which is on from the start")
-- The second set of tabs at the top: Crafting's Profit and Advance come first.
local shared = Stub.FindByTemplate("TabSystemTemplate", 2)
eq(table.concat(shared.tabLabels, " ") .. " " .. shared.selectedTabID .. " " .. tostring(shared.shown),
	"Disenchant Writs Crates Gamble 3 true", "at its top, its four pages, on Crates, the third")
local box
for _, frame in ipairs(Stub.frames) do
	if frame.template == "WowScrollBoxList" then box = frame end
end
local function Row(index)
	local cells = {}
	for i, cell in ipairs(box.rows[index].cells) do cells[i] = cell.text end
	return table.concat(cells, " | ")
end
eq(Row(1), "Apprentice Herbs | Apprentice | 3s | 5 | 20 x Herb A | 3.6s | 6.6s | 5 | 1.3s",
	"a row: crate, tier, crate price, listed, cheapest fill, fill, total, Favor, per Favor")
local function Status()
	for _, frame in ipairs(Stub.frames) do
		if frame.kind == "FontString" and frame.text and frame.text:find("You're Hired!", 1, true) then return frame.text end
	end
end
eq(Status():find("You're Hired! (3000 rep): 0g 19s 80c for 3 crates", 1, true) ~= nil, true,
	"the status line: what You're Hired! costs")
local used, rowWidth = 0, nil
for _, frame in ipairs(Stub.frames) do
	if frame.template == "ColumnDisplayButtonShortTemplate" and frame.column and frame.column.key == "fillName" then
		rowWidth = frame.parent.width
		for _, header in ipairs(Stub.frames) do
			if header.template == "ColumnDisplayButtonShortTemplate" and header.parent == frame.parent then used = used + header.width end
		end
	end
end
eq(used, rowWidth, "two text columns share the row: nothing runs past its right edge")
box.rows[2].scripts.OnEnter(box.rows[2])
local tip = table.concat(Stub.tooltip, " / ")
eq(tip:find("3000 Herb A: 5g 40s 0c, 2000 listed, too few / 2 Elixir E: 7g 80s 0c, 150 listed", 1, true) ~= nil, true,
	"the tooltip: every fill, cheapest first, marking one too few are listed for")
eq(tip:find("Pays 30 Favor and 0g 15s 0c", 1, true) ~= nil, true, "and the pay")

Stub.questsDone[100360] = true
ns.UI:Refresh()
eq(Status() ~= nil and Status():find("You're Hired! done", 1, true) ~= nil, true,
	"once done, the status line says so")

-- Right-click: the empty crate and its fill on Auctionator's list.
Stub.UseAuctionator()
box.rows[1].scripts.OnClick(box.rows[1], "RightButton")
eq(table.concat(Stub.shoppingLists.Tradewinds, " / "), [["Waylaid Crate: Apprentice Herbs";;;;;;;;;;;#;;1 / "Herb A";;;;;;;;;;;#;;20]],
	"right-click shops for the crate and its cheapest fill")

-- Disenchant, Writs, Crates and Gamble share a tab ------------------------------------------
shared:SetTab(2, true)
eq(ns.char.tab .. " " .. TradewindsFrame.selectedTab .. " " .. shared.selectedTabID, "6 7 2",
	"Writs at the top shows the writs, under the same tab")
local function Visible(widget)
	while widget do
		if widget.shown == false then return false end
		widget = widget.parent
	end
	return true
end
local visible = 0
for _, frame in ipairs(Stub.frames) do
	if frame.template == "WowScrollBoxList" and Visible(frame) then visible = visible + 1 end
end
eq(visible .. " " .. tostring(Visible(box)), "1 false", "one list shown, the writs', and the crates' hidden")
local tabs = {}
for _, frame in ipairs(Stub.frames) do
	if frame.template == "PanelTabButtonTemplate" then tabs[frame:GetID()] = frame end
end
local labels = {}
for index, tab in ipairs(tabs) do labels[index] = tab:GetText() end
eq(table.concat(labels, ", "), "Holdings, History, Crafting, Blackwater, Speculation, Gathering, More, Power-up, Settings",
	"nine tabs under the window, Disenchant, Writs, Crates and Gamble sharing More")
tabs[3].scripts.OnClick(tabs[3])
eq(shared.shown, false, "another tab hides More's own tabs")
tabs[7].scripts.OnClick(tabs[7])
eq(ns.char.tab .. " " .. shared.selectedTabID .. " " .. tostring(shared.shown), "6 2 true", "and back, on Writs, the last of the four open")
shared:SetTab(3, true)
tabs[8].scripts.OnClick(tabs[8])
tabs[7].scripts.OnClick(tabs[7])
eq(ns.char.tab .. " " .. shared.selectedTabID, "7 3", "or on Crates")

-- Power-up is off until switched on, under Options > AddOns or by asking for it; More is on.
eq(tostring(tabs[7].shown) .. " " .. tostring(tabs[8].shown), "true false", "Power-up's tab is off; More's is on")
eq(tabs[7].points[1][2] == TradewindsFrame, false, "the tabs follow one another")
local switches = {}
for _, frame in ipairs(Stub.frames) do
	if frame.template == "UICheckButtonTemplate" and rawget(frame, "option") then switches[frame.option] = frame end
end
eq(switches.moreTab.Text.text .. " / " .. switches.twinkTab.Text.text, "More / Power-up",
	"the options page has a switch for each, named as its tab")
-- The game's settings window never shows this page for the first time (it is made shown), so
-- the switches are set when made, and again by the OnRefresh the window calls on display.
eq(tostring(switches.moreTab:GetChecked()) .. " " .. tostring(switches.twinkTab:GetChecked()) .. " "
	.. tostring(switches.minimapButton:GetChecked()), "true false true", "its switches are as the settings are, before any show")
ns.db.options.historyTab = false
switches.moreTab.parent.parent.parent:OnRefresh()
eq(switches.historyTab:GetChecked(), false, "and again each time the game displays the page")
ns.db.options.historyTab = true
SlashCmdList.TRADEWINDS("minimap")
eq(switches.minimapButton:GetChecked(), false, "/tw minimap unticks the minimap switch")
SlashCmdList.TRADEWINDS("minimap")
eq(switches.minimapButton:GetChecked(), true, "and ticks it again")
switches.twinkTab:SetChecked(true)
switches.twinkTab.scripts.OnClick(switches.twinkTab)
eq(tostring(tabs[8].shown) .. " " .. tostring(tabs[8].points[1][2] == tabs[7]), "true true", "ticking Power-up's shows its tab, after More")
switches.moreTab:SetChecked(false)
switches.moreTab.scripts.OnClick(switches.moreTab)
eq(tostring(tabs[7].shown) .. " " .. tostring(tabs[8].points[1][2] == tabs[6]) .. " " .. ns.char.tab .. " " .. TradewindsFrame.selectedTab,
	"false true 1 3", "unticking More hides its tab, Power-up moves up, and the window leaves Crates for Crafting")

-- Profession leveling is on until switched off: the Advance page goes with it.
local crafting = Stub.FindByTemplate("TabSystemTemplate", 1)
eq(switches.leveling.Text.text .. " " .. tostring(ns.db.options.leveling) .. " " .. tostring(crafting.tabShown[2]),
	"Profession leveling: the Advance page, and leveling apart in History true true", "leveling is on, Advance with it")
SlashCmdList.TRADEWINDS("advance")
eq(ns.char.tab, 10, "on the Advance page")
switches.leveling:SetChecked(false)
switches.leveling.scripts.OnClick(switches.leveling)
eq(tostring(crafting.tabShown[2]) .. " " .. ns.char.tab .. " " .. crafting.selectedTabID, "false 1 1",
	"unticked, Advance's tab goes, and the window leaves it for Profit")
tabs[2].scripts.OnClick(tabs[2])
tabs[3].scripts.OnClick(tabs[3])
eq(ns.char.tab, 1, "the Crafting tab opens on Profit, not the Advance page last open")
SlashCmdList.TRADEWINDS("advance")
eq(tostring(ns.db.options.leveling) .. " " .. tostring(crafting.tabShown[2]) .. " " .. ns.char.tab, "true true 10",
	"/tw advance switches it back on")

-- The Settings tab: the options page's switches in the window, as the settings are now.
local panelSwitches = {}
for option, check in pairs(switches) do panelSwitches[option] = check end
SlashCmdList.TRADEWINDS("settings")
eq(ns.char.tab .. " " .. TradewindsFrame.selectedTab, "12 9", "/tw settings opens the Settings tab, the ninth")
local inWindow = {}
for _, frame in ipairs(Stub.frames) do
	if frame.template == "UICheckButtonTemplate" and rawget(frame, "option") and frame ~= panelSwitches[frame.option] then
		inWindow[#inWindow + 1] = frame
	end
end
local shownSwitches = {}
for index, check in ipairs(inWindow) do
	shownSwitches[index] = ("%s %s"):format(check.Text.text, tostring(check:GetChecked() == true))
end
eq(table.concat(shownSwitches, " / "), "Holdings true / History true / Crafting true / Blackwater true / Speculation true / Gathering true / "
	.. "More false / Power-up true / Profession leveling: the Advance page, and leveling apart in History true / "
	.. "Keep every way of trading in History's summary, even with none in two weeks false / Minimap button true"
	.. " / What disenchanting gives, in item tooltips false",
	"each switch, the tabs' first, ticked as the setting is")
-- Where they stand, down the body of a scroll frame (a line of text is 12 high in the stub):
-- the title at 8, 18 high; the text 6 under it at 32, 12 high; the Tabs heading 16 under at
-- 60, 18 high; the tabs' switches from 78, two a row, 300 apart and 28 a row: four rows to
-- 190. A heading 16 under at 206; leveling at 224 and History's ways at 252, to 280. A
-- heading at 296; the minimap's at 314 and the tooltip's at 342, to 370. The Data heading
-- at 386, the credits 4 under its 18 at 408, 12 high: 420, and 12 beneath, 432.
local function At(check)
	local point = check.points[1]
	return ("%d %d"):format(point[4], point[5])
end
local body = inWindow[1].parent
eq(body.parent.template .. " " .. tostring(body.parent.scrollChild == body) .. " " .. body.height, "ScrollFrameTemplate true 432",
	"the switches are in a scroll frame's body, as tall as what it holds")
eq(table.concat({ At(inWindow[1]), At(inWindow[2]), At(inWindow[3]), At(inWindow[8]), At(inWindow[9]), At(inWindow[12]) }, " / "),
	"4 -78 / 304 -78 / 4 -106 / 304 -162 / 4 -224 / 4 -342", "the tabs' switches two a row, the rest one, each kind under its heading")
local headings = {}
for _, widget in ipairs(Stub.frames) do
	if widget.parent == body and widget.kind == "FontString" and #(widget.text or "") < 30 then
		headings[#headings + 1] = ("%s %d"):format(widget.text, widget.points[1][5])
	end
end
eq(table.concat(headings, " / "), "Tradewinds -8 / Tabs -60 / History and leveling -206 / Outside the window -296 / Data -386",
	"the title and the headings, each where worked above")
inWindow[7]:SetChecked(true)
inWindow[7].scripts.OnClick(inWindow[7])
eq(tostring(tabs[7].shown) .. " " .. ns.char.tab, "true 12", "ticked here, More's tab comes back, the window staying on Settings")
eq(panelSwitches.moreTab:GetChecked(), true, "and the options page's switch for More is ticked with it")

-- Every tab but Settings can go. Crafting open and switched off, the window goes to the
-- first tab left; with none left, to Settings, which stays.
tabs[3].scripts.OnClick(tabs[3])
inWindow[3]:SetChecked(false)
inWindow[3].scripts.OnClick(inWindow[3])
eq(tostring(tabs[3].shown) .. " " .. ns.char.tab .. " " .. tostring(tabs[4].points[1][2] == tabs[2]), "false 3 true",
	"Crafting's tab goes, the window opens Holdings, and Blackwater's follows History")
for index = 1, 8 do
	inWindow[index]:SetChecked(false)
	inWindow[index].scripts.OnClick(inWindow[index])
end
eq(tostring(tabs[9].shown) .. " " .. ns.char.tab .. " " .. tostring(tabs[9].points[1][2] == TradewindsFrame),
	"true 12 true", "with every other tab off, Settings is first and open")
SlashCmdList.TRADEWINDS("bank")
eq(tostring(ns.db.options.holdingsTab) .. " " .. ns.char.tab, "true 3", "/tw bank brings Holdings back")
TradewindsFrame:Hide()
SlashCmdList.TRADEWINDS("")
eq(ns.char.tab, 3, "/tw opens on it")

io.write(("%d checks, %d failed\n"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
