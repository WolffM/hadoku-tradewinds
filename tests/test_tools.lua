-- The Advance page and the tools a recipe needs kept in the bags, under plain Lua 5.1: a
-- plan pays for a tool once, at the first step that needs it, and for none the account has.
-- Usage: lua tests/test_tools.lua <addon dir> <fixture dir>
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

-- Engineering, three recipes; Ore (800) 10c, Leather (801) 2c. Spanner (810) is 1s at
-- auction, Knife (811), which serves as one too, 5s.
--   Bolt B: an Ore, no tool. Comes with the profession; yellow at 40, grey at 60.
--   Goggles G: a Leather and a Spanner or Knife. Comes with it too; yellow 40, grey 60.
--   Gadget D: a Leather and a Spanner. Learnt at 40; yellow 60, grey 70.
--   Widget W: a Leather and a Wrench (812), which nobody lists. Learnt at 60; yellow 80, grey 90.
-- Blacksmithing makes the Spanner of three Ore: 30c.
-- The character's Engineering (202) is 1.
Stub.professions = { 202 }
local ns = Stub.LoadAddon(addonDir, dataDir, function(name)
	if name == "Recipes.lua" then
		Tradewinds_Recipes.professions.engineering = "Engineering"
		Tradewinds_Recipes.professions.blacksmithing = "Blacksmithing"
		Tradewinds_Recipes.professions.fishing = "Fishing"
		local recipes, items = Tradewinds_Recipes.recipes, Tradewinds_Recipes.items
		recipes[#recipes + 1] = { "Bolt B", "engineering", 820, 1, { { 800, 1 } }, 9201, nil, 40, 60, nil }
		recipes[#recipes + 1] = { "Goggles G", "engineering", 821, 1, { { 801, 1 } }, 9202, nil, 40, 60, nil }
		recipes[#recipes + 1] = { "Gadget D", "engineering", 822, 1, { { 801, 1 } }, 9204, nil, 60, 70, nil }
		recipes[#recipes + 1] = { "Widget W", "engineering", 823, 1, { { 801, 1 } }, 9205, nil, 80, 90, nil }
		recipes[#recipes + 1] = { "Spanner S", "blacksmithing", 810, 1, { { 800, 3 } }, 9203, nil, 5, 10, nil }
		items[800] = { "Ore", 1, 7, 8 }
		items[801] = { "Leather", 1, 7, 8 }
		items[810] = { "Spanner", 1, 0, 1 }
		items[811] = { "Knife", 1, 0, 1 }
		items[812] = { "Wrench", 1, 0, 1 }
		items[820] = { "Bolt B", 1, 0, 1 }
		items[821] = { "Goggles G", 1, 0, 1 }
		items[822] = { "Gadget D", 1, 0, 1 }
	elseif name == "Sources.lua" then
		Tradewinds_Sources.starters = { [9201] = 1, [9202] = 1, [9203] = 1 }
		Tradewinds_Sources.learnAt = Tradewinds_Sources.learnAt or {}
		Tradewinds_Sources.learnAt[9204], Tradewinds_Sources.learnAt[9205] = 40, 60
		Tradewinds_Sources.tools = { [9202] = { { 810, 811 } }, [9204] = { { 810, 811 } }, [9205] = { { 812 } } }
		Tradewinds_Sources.conversions = {
			{ "Steaks (Squid)", "fishing", 832, 1, { { 830, 1 } }, 9210, 275, nil, nil, { 833 } },
			{ "Steaks (Bass)", "fishing", 832, 1, { { 831, 1 } }, 9210, 275, nil, nil, { 833 } },
			{ "Stew", "cooking", 834, 1, { { 830, 1 } }, 9211, 1, nil, nil, { 833 } },
		}
	end
end)
local house = Tradewinds_Prices.houses["us-rppvp-alliance"]
house.data = house.data .. ";800:10:10:10:500:100;801:2:2:2:500:100;810:100:100:100:5:1;811:500:500:500:5:1"
	.. ";830:30:30:30:50:10;832:100:100:100:5:1;833:500:500:500:2:1"
Stub.Fire("ADDON_LOADED", "Tradewinds")
Stub.Fire("PLAYER_LOGIN")
local Advance, Market, options = ns.Advance, ns.Market, ns.db.options
options.advance.recoupAuction, options.advance.recoupDisenchant, options.advance.recoupVendor = false, false, false
local KYTHE = "Player-91-0000000A"
ns.db.holdings.characters[KYTHE] = { name = "Kythe", house = "us-rppvp-alliance", bags = {}, bank = {} }

local goggles = Market:RecipeOfSpell(9202)
eq(#goggles.tools .. " " .. table.concat(goggles.tools[1], ","), "1 810,811", "a recipe knows the tools it needs")

local function Tool(tool)
	return ("%s %s %s"):format(tostring(tool.item), tostring(tool.price), tostring(tool.source))
end
eq(Tool(Market:ToolCost({ 810, 811 }, "engineering")), "810 100 auction", "a tool: the cheapest item that serves")
eq(Tool(Market:ToolCost({ 810 }, "blacksmithing")), "810 30 craft", "made by the profession, the crafting counts")
eq(Tool(Market:ToolCost({ 812 }, "engineering")), "812 nil nil", "none priced: no price")

local function Plan(from, to)
	return Advance:Plan(Advance:Candidates("engineering", options.advance), from, to)
end
local function Steps(steps)
	local parts = {}
	for index, step in ipairs(steps) do
		parts[index] = ("%d-%d %s"):format(step.from, step.to, step.candidate and step.candidate.recipe.name or "none")
	end
	return table.concat(parts, ", ")
end

-- 1-10: Bolt, 9 points at 10c, 90c, beats Goggles' 9 at 2c and the Spanner's 1s, 118c.
eq(Steps(Plan(1, 10)), "1-10 Bolt B", "a short way: the tool is not worth it")
-- 1-40: Goggles, 39 points at 2c and the Spanner, 178c, against Bolt's 390c.
local steps = Plan(1, 40)
eq(Steps(steps), "1-40 Goggles G", "a long way: the tool pays")
eq(("%s %d %d %d"):format(Tool(steps[1].tools[1]), steps[1].toolCost, steps[1].learn, steps[1].cost),
	"810 100 auction 100 0 178", "the step pays for the tool, apart from the recipe")
-- 1-60: then Gadget 40-60, 20 points at 2c, the Spanner already got: 218c.
steps = Plan(1, 60)
eq(Steps(steps), "1-40 Goggles G, 40-60 Gadget D", "a second recipe needing the tool")
eq(("%d %d %d"):format(#steps[2].tools, steps[2].toolCost, Advance:Totals(steps).cost), "0 0 218",
	"the tool is got once, for the first step that needs it")
local parts = {}
for index, want in ipairs(Advance:Shopping(steps)) do parts[index] = want[1] .. " x" .. want[2] end
eq(table.concat(parts, ", "), "Spanner x1, Leather x59", "the tool is on the shopping list once")
local entry = Advance:Entries(steps)[1]
eq(entry.learn .. " " .. entry.needs, "100 Spanner", "the row: the tool in Learn and Needs")

-- A Knife in the bags serves: no tool to get.
ns.db.holdings.characters[KYTHE].bags[811] = 1
steps = Plan(1, 10)
eq(Steps(steps) .. " " .. steps[1].cost, "1-10 Goggles G 18", "a tool the character has costs nothing")
-- In another character's bank it counts too, but not with only this character's.
ns.db.holdings.characters[KYTHE].bags[811] = nil
ns.db.holdings.characters["Player-91-0000000B"] = { name = "Tiptoe", house = "us-rppvp-alliance", bags = {}, bank = { [811] = 1 } }
eq(Steps(Plan(1, 10)), "1-10 Goggles G", "another character's tool counts")
options.advance.holdingsOwnOnly = true
eq(Steps(Plan(1, 10)), "1-10 Bolt B", "but not with only this character's bags and bank")
options.advance.holdingsOwnOnly = false

-- A tool with no price is still asked for, at nothing: the plan names it. Widget W 60-70,
-- 10 points at 2c, against Gadget's 2c over (70 - k) / 10 from 60.
steps = Plan(60, 70)
eq(("%s %s %d"):format(Steps(steps), Tool(steps[1].tools[1]), steps[1].toolCost), "60-70 Widget W 812 nil nil 0",
	"an unpriced tool: in the step, costing nothing")

-- A conversion: a Chef's Knife (833, 5s at auction, asks Fishing 275) used on a Squid (830,
-- 30c) or a Bass (831, none listed) makes a Steak (832, 1s). Both are one spell, 9210. The
-- Stew is Cooking's, which the price file has no recipes of.
local fishing = Market:ProfessionRecipes("fishing")
eq(#fishing .. " " .. fishing[1].name .. ", " .. fishing[2].name, "2 Steaks (Squid), Steaks (Bass)",
	"a conversion is a recipe of the profession its item asks")
eq(#Market:ProfessionRecipes("cooking"), 0, "but not of a profession the price file lacks")
eq(Market:RecipeOfSpell(9210), nil, "its spell names no recipe: one cast, either fish")
-- Sale 100c, the cut 5%, the Squid 30c: 100 - 5 - 30 = 65c.
local squid = Market:Evaluate(fishing[1])
eq(("%d %d %d %d"):format(squid.skill, squid.cost, squid.cut, squid.profit), "275 30 5 65",
	"priced as a recipe, at the skill the item asks")
eq(tostring(Market:Evaluate(fishing[2]).profit), "nil", "the fish none lists: no profit")
local knife = Market:RecipeItem(fishing[1])
eq(("%d %d %s"):format(knife.item, knife.price, knife.source), "833 500 auction", "the item used is its recipe item")
local function Learned()
	options.knownOnly = true
	local list = Market:List("fishing", { search = "" })
	options.knownOnly = false
	return #list
end
eq(Learned(), 0, "not learned without the item")
ns.db.holdings.characters[KYTHE].bags[833] = 1
eq(Learned(), 1, "learned with it in the bags: the one that has a price")
eq(#Advance:Candidates("fishing", options.advance), 0, "it gives no skill: none of Advance's")

io.write(("%d checks, %d failed\n"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
