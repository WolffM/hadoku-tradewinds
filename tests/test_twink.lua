-- The Power-up tab, under plain Lua 5.1: on its Gear page the best gear for sale a class can
-- wear under a level cap, scored from its stats and held against what the character wears; on
-- its Consumables page what gives the most power for its price; then the pages that show them,
-- sharing one row of filters.
-- Usage: lua tests/test_twink.lua <addon dir> <fixture dir>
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

-- Items: name, quality, class (0 consumable, 2 weapon, 4 armor), subclass, item level,
-- required level, inventory type.
local ns = Stub.LoadAddon(addonDir, dataDir, function(name)
	if name == "Recipes.lua" then
		local items = Tradewinds_Recipes.items
		items[800] = { "Chain Vest", 2, 4, 3, 20, 15, 5 }
		items[801] = { "Leather Tunic", 2, 4, 2, 23, 18, 5 }
		items[802] = { "Plate Chest", 2, 4, 4, 23, 18, 5 }
		items[803] = { "Silk Robe", 2, 4, 1, 30, 25, 20 }
		items[804] = { "Great Axe", 2, 2, 1, 22, 17, 17 }
		items[805] = { "Oak Wand", 2, 2, 19, 20, 15, 26 }
		items[806] = { "Stout Ring", 2, 4, 0, 15, 10, 11 }
		items[807] = { "Strong Ring", 2, 4, 0, 15, 10, 11 }
		items[808] = { "Quick Ring", 2, 4, 0, 15, 10, 11 }
		items[809] = { "Bracers", 2, 4, 2, 17, 12, 9 }
		items[810] = { "Rage Potion", 1, 0, 1, 22, 12, 0 }
		items[811] = { "Greater Rage Potion", 1, 0, 1, 31, 21, 0 }
		items[832] = { "Scroll of Strength", 1, 0, 4, 10, 5, 0 } -- none listed
		items[840], items[841], items[842], items[843] = { "Item 840", 1, 7, 12, 10, 1, 0 },
			{ "Item 841", 1, 7, 12, 10, 1, 0 }, { "Item 842", 1, 7, 12, 10, 1, 0 }, { "Item 843", 1, 7, 12, 10, 1, 0 }
		items[812] = { "Minor Rage Potion", 1, 0, 1, 5, 1, 0 }
		items[813] = { "Elixir of Might", 1, 0, 2, 12, 2, 0 }
		items[816] = { "Plain Helm", 1, 4, 3, 12, 7, 1 }
		items[817] = { "Plain Mantle", 1, 4, 2, 12, 7, 3 }
		items[818] = { "Dull Ring", 1, 4, 0, 12, 7, 11 }
		items[820] = { "Quick Blade", 2, 2, 7, 18, 13, 13 }
		items[821] = { "Fine Blade", 2, 2, 7, 18, 13, 13 }
		items[822] = { "Heavy Blade", 2, 2, 7, 18, 13, 13 }
		items[823] = { "Dull Blade", 2, 2, 7, 18, 13, 13 }
		items[824] = { "Fire Goggles", 2, 4, 1, 41, 0, 1 }
		items[825] = { "Green Tinted Goggles", 2, 4, 1, 30, 0, 1 }
		items[826] = { "Tasty Steak", 1, 0, 5, 10, 5, 0 }
		items[827] = { "Rough Stone", 1, 0, 8, 5, 1, 0 }
		items[828] = { "Light Kit", 1, 0, 6, 5, 1, 0 }
		items[829] = { "Mageblood Potion", 1, 0, 1, 10, 5, 0 }
		items[830] = { "Giant Potion", 1, 0, 1, 10, 5, 0 }
		items[831] = { "Healing Potion", 1, 0, 1, 10, 5, 0 }
		items[846] = { "Medium Kit", 1, 0, 6, 10, 5, 0 }
		items[847] = { "Fine Scope", 1, 0, 14, 10, 5, 0 } -- none listed
		Tradewinds_Recipes.suffixes[501] = "of the Bear"
	elseif name == "Sources.lua" then
		-- What each consumable adds, as tools/build_sources.py reads it from the game's tables.
		-- The Healing Potion adds no stat, so it is not there.
		Tradewinds_Sources.consumables = {
			[810] = { stats = { STRENGTH = 20, AGILITY = 5 }, lasts = 20 },
			[811] = { stats = { STRENGTH = 40 }, lasts = 20 },
			[812] = { stats = { STRENGTH = 10 }, lasts = 20 },
			[813] = { stats = { STRENGTH = 8, STAMINA = 4 }, lasts = 3600 },
			[826] = { stats = { AGILITY = 10 }, lasts = 900, eat = true },
			[827] = { stats = { DAMAGE = 2 }, lasts = 1800, enchant = true },
			[828] = { stats = { ARMOR = 8, STAMINA = 1 } },
			[829] = { stats = { POWER_REGEN0 = 6 }, lasts = 3600 },
			[830] = { stats = { STRENGTH = 8 }, lasts = 120 },
			[832] = { stats = { STRENGTH = 5 }, lasts = 1800 },
		}
		-- What each enchant gives, its slot and reagents, as tools/build_sources.py reads them, and
		-- the game's text for some. 840 a dust, 841 an essence, 842 none listed, 843 at a vendor
		-- for less than its listing. 9107 a proc, of no stat.
		Tradewinds_Sources.enchants = {
			[9100] = { stats = { STAMINA = 3 }, slot = "Wrist", reagents = { { 840, 2 } } },
			[9101] = { stats = { STRENGTH = 3 }, slot = "Wrist", reagents = { { 840, 1 }, { 841, 1 } } },
			[9102] = { text = "Strength +5", stats = { STRENGTH = 5 }, slot = "Wrist", reagents = { { 841, 2 } } },
			[9103] = { stats = { INTELLECT = 3 }, slot = "Chest", reagents = { { 840, 1 } } },
			[9104] = { stats = { AGILITY = 5 }, slot = "Feet", reagents = { { 842, 1 } } },
			[9105] = { stats = { STRENGTH = 7 }, slot = "Hands", reagents = { { 843, 1 } } },
			[9106] = { stats = { STRENGTH = 15 }, slot = "Weapon", reagents = { { 840, 1 } }, level = 40 },
			[9107] = { text = "Crusader", stats = {}, slot = "Weapon", reagents = { { 840, 4 } } },
			[9108] = { text = "Teleport", stats = {}, slot = "Waist", reagents = { { 840, 1 } }, by = "Engineering" },
		}
		-- The items that enchant gear for good: a kit for four slots, a scope none has listed.
		Tradewinds_Sources.enhancements = {
			[846] = { text = "Stamina +3 and Armor +16", stats = { STAMINA = 3, ARMOR = 16 }, slot = "Chest",
				slots = { "Chest", "Feet", "Hands", "Legs" } },
			[847] = { text = "Scope (+3 Damage)", stats = { RANGED_DAMAGE = 3 }, slot = "Ranged" },
		}
	end
end)
-- id:market:lowest:median:listed:sold per day. 814 and 815 are in no data: the game tells.
local house = Tradewinds_Prices.houses["us-rppvp-alliance"]
house.data = "800:5000:5000:5000:3:1;801:3000:3000:3000:1:1;802:900:900:900:1:1;803:100:100:100:1:1;"
	.. "804:20000:20000:20000:1:0.5;805:700:700:700:1:1;806:400:400:400:1:1;807:300:300:300:1:1;808:200:200:200:1:1;"
	.. "810:50:50:50:20:9;811:90:90:90:20:9;812:10:10:10:40:9;813:30:30:30:5:2;815:1:1:1:1:1;"
	.. "816:150:150:150:2:1;817:120:120:120:2:1;818:90:90:90:2:1;"
	.. "826:200:200:200:6:3;827:20:20:20:10:4;828:500:500:500:2:1;829:40:40:40:8:2;830:30:30:30:4:1;"
	.. "831:5:5:5:50:20;814:2500:2500:2500:1:0.1;840:10:10:10:50:20;841:100:100:100:5:2;843:500:500:500:1:1;846:300:300:300:2:1"
house.variants = "809-501:1500:1500:1500:2:0.5"
-- Usually: the Elixir of Might 40c, the Minor Rage Potion 5c.
house.usual = "813:40:14;812:5:14;840:5:14"
-- Blackwater's vest is cheaper, but the page prices in the faction house only.
Tradewinds_Prices.houses["us-rppvp-neutral"].data = "800:4000:4000:4000:1:0.2"

-- What the game says each adds.
local BEAR = "item:809::::::::::::1:501"
-- Each consumable's icon is 9000 and its id, to tell them apart.
Stub.itemIcons = {}
for itemID = 810, 831 do Stub.itemIcons[itemID] = 9000 + itemID end
Stub.spellTextures[10157] = 135932 -- Arcane Intellect
Stub.itemStats = {
	[800] = { ITEM_MOD_STRENGTH_SHORT = 5, ITEM_MOD_STAMINA_SHORT = 4, RESISTANCE0_NAME = 100 },
	[801] = { ITEM_MOD_AGILITY_SHORT = 6, ITEM_MOD_STAMINA_SHORT = 3, RESISTANCE0_NAME = 60 },
	[802] = { ITEM_MOD_STRENGTH_SHORT = 9, RESISTANCE0_NAME = 300 },
	[803] = { ITEM_MOD_INTELLECT_SHORT = 9 },
	[804] = { ITEM_MOD_STRENGTH_SHORT = 4, ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 10 },
	[805] = { ITEM_MOD_INTELLECT_SHORT = 2, ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 12 },
	[806] = { ITEM_MOD_STAMINA_SHORT = 3 },
	[807] = { ITEM_MOD_STRENGTH_SHORT = 2 },
	[808] = { ITEM_MOD_AGILITY_SHORT = 1 },
	[BEAR] = { ITEM_MOD_STRENGTH_SHORT = 3, ITEM_MOD_STAMINA_SHORT = 3 },
	[814] = { ITEM_MOD_AGILITY_SHORT = 4 },
	[850] = { ITEM_MOD_STAMINA_SHORT = 1 },
	[851] = { ITEM_MOD_STAMINA_SHORT = 2 },
	[860] = { ITEM_MOD_STRENGTH_SHORT = 4, ITEM_MOD_CRIT_RATING_SHORT = 14, ITEM_MOD_HIT_RATING_SHORT = 5,
		ITEM_MOD_DODGE_RATING_SHORT = 12, ITEM_MOD_PARRY_RATING_SHORT = 30, ITEM_MOD_BLOCK_RATING_SHORT = 5 },
	-- White gear: a helm with armor only, and a mantle and a ring the game says nothing of.
	[816] = { RESISTANCE0_NAME = 40 },
	[817] = {},
	[818] = {},
}
-- Every item of the data is loaded; 814, uncommon leather gloves of level 20 for level 14,
-- the game knows; 815 it is still loading.
for id = 800, 831 do Stub.itemInfo[id] = { 2, 20, 4 } end
Stub.itemInfo[814], Stub.itemInfo[815] = nil, nil
Stub.itemInfo[814] = { 2, 20, 4, 14, 2 }
Stub.inventoryType[814] = 10

-- A level 19 warrior wearing a chest of score 0.8 and one ring of 1.6.
Stub.character.class, Stub.character.level = "WARRIOR", 19
Stub.equipped = {
	[5] = "|cffffffff|Hitem:850::::::::19:0::::|h[Old Shirt]|h|r",
	[11] = "|cffffffff|Hitem:851::::::::19:0::::|h[Old Ring]|h|r",
}
Stub.itemInfo[850], Stub.itemInfo[851] = { 1, 10, 4, 5, 1 }, { 1, 10, 4, 5, 0 }
TradewindsDB = {}
Stub.Fire("ADDON_LOADED", "Tradewinds")
Stub.Fire("PLAYER_LOGIN")
local Twink, options = ns.Twink, ns.db.options.twink

local function List(filter)
	local base = Twink:Filter("")
	for key, value in pairs(filter or {}) do base[key] = value end
	local entries, loading, wearing, efficient = Twink:List(base)
	table.sort(entries, function(a, b) return a.rank < b.rank end)
	return entries, loading, wearing, efficient
end
local function Keys(entries)
	local keys = {}
	for index, entry in ipairs(entries) do keys[index] = tostring(entry.key) end
	return table.concat(keys, " ")
end
local function Find(entries, key)
	for _, entry in ipairs(entries) do
		if entry.key == key then return entry end
	end
end

-- Who for, and at what level ---------------------------------------------------------------
local filter = Twink:Filter("")
eq(filter.class .. " " .. filter.role .. " " .. filter.cap .. " " .. filter.view, "WARRIOR strength 19 gear",
	"the character's class, its usual role, the bracket of its level, gear first")
Stub.character.level = 60
eq(Twink:Filter("").cap, 19, "a character past the brackets shops for 19")
Stub.character.level = 23
eq(Twink:Filter("").cap, 29, "one of 23 for 29")
Stub.character.level = 19

-- Scoring -----------------------------------------------------------------------------------
-- Any role: the best role's. The vest for a tank: 5 x 0.6 + 4 x 1.2 + 100 x 0.05 = 12.8, above
-- a strength role's 10.2.
eq((Twink:Score({ ITEM_MOD_STRENGTH_SHORT = 5, ITEM_MOD_STAMINA_SHORT = 4, RESISTANCE0_NAME = 100 },
	Twink:Role({ role = "any" }), 4, 3)), 12.8, "any role: the best role's score")
-- A caster's schools are its class's: 10 fire damage at 0.5 a point is 5 for a mage, nothing
-- for a druid, who has 10 nature damage at 5 instead; Any as the druid plays every role.
local fire, nature = { ITEM_MOD_FIRE_DAMAGE_DONE_SHORT = 10 }, { ITEM_MOD_NATURE_DAMAGE_DONE_SHORT = 10 }
eq(("%g %g %g %g"):format(Twink:Score(fire, Twink:Role({ class = "MAGE", role = "caster" }), 0, 0),
	Twink:Score(fire, Twink:Role({ class = "DRUID", role = "caster" }), 0, 0),
	Twink:Score(nature, Twink:Role({ class = "DRUID", role = "caster" }), 0, 0),
	Twink:Score(fire, Twink:Role({ class = "DRUID", role = "any" }), 0, 0)), "5 0 5 0",
	"a caster's schools are its class's")
-- Melee, strength: Strength 1, Stamina 0.8, armor 0.02 a point; melee weapon DPS 7.
local role
local score = Twink:Score({ ITEM_MOD_STRENGTH_SHORT = 5, ITEM_MOD_STAMINA_SHORT = 4, RESISTANCE0_NAME = 100 },
	{ weights = { ITEM_MOD_STRENGTH_SHORT = 1, ITEM_MOD_STAMINA_SHORT = 0.8, RESISTANCE0_NAME = 0.02 },
		melee = 7, ranged = 1, wand = 0 }, 4, 3)
eq(score, 10.2, "a vest: 5 + 3.2 + 2")
-- Gear's ratings count as the percent they give: 14 critical strike is 1%, 5 hit half of one
-- (10 a percent), 12 dodge 1%, 30 parry 2% (15), 5 block 1%; strength stays 4.
local rated = Twink.ItemStats("item:860")
eq(("%g %g %g %g %g %g"):format(rated.ITEM_MOD_STRENGTH_SHORT, rated.ITEM_MOD_CRIT_RATING_SHORT, rated.ITEM_MOD_HIT_RATING_SHORT,
	rated.ITEM_MOD_DODGE_RATING_SHORT, rated.ITEM_MOD_PARRY_RATING_SHORT, rated.ITEM_MOD_BLOCK_RATING_SHORT), "4 1 0.5 1 2 1",
	"gear's ratings as percent")
-- For a role with strength 1, critical strike 10 and hit 10 a percent: 4 + 10 + 5 = 19.
eq((Twink:Score(rated, { weights = { ITEM_MOD_STRENGTH_SHORT = 1, ITEM_MOD_CRIT_RATING_SHORT = 10,
	ITEM_MOD_HIT_RATING_SHORT = 10 } }, 4, 4)), 19, "14 critical strike rating scores as 1%, not 14")
eq(tostring(Twink.IsPercent("ITEM_MOD_CRIT_RATING_SHORT")) .. " " .. tostring(Twink.IsPercent("ITEM_MOD_STRENGTH_SHORT")),
	"true false", "which stats a tooltip shows in percent")
local axe, parts = Twink:Score({ ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 10 }, { weights = {}, melee = 7, ranged = 1, wand = 3 }, 2, 1)
eq(axe .. " " .. parts[1][1], "70 ITEM_MOD_DAMAGE_PER_SECOND_SHORT", "a melee weapon's damage at the melee weight")
eq((Twink:Score({ ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 10 }, { weights = {}, melee = 7, ranged = 1, wand = 3 }, 2, 19)), 30,
	"a wand's at the wand weight")
eq((Twink:Score({ ITEM_MOD_DAMAGE_PER_SECOND_SHORT = 10 }, { weights = {}, melee = 7, ranged = 1, wand = 3 }, 4, 6)), 0,
	"armor's never")

-- The gear ------------------------------------------------------------------------------------
-- The vest 10.2 over the tunic 9; plate needs 40 and the robe 25. The axe: 4 + 70 = 74.
-- Rings: Stamina 3 = 2.4 against no second ring, Strength 2 against the worn ring's 1.6.
-- The Bear bracers 3 + 2.4; the gloves, Agility 4 x 0.9. White gear: the
-- helm's 40 armor, 0.8; the mantle scores nothing but is armor, so it stays; the ring goes.
local gear, loading, wearing = List()
eq(Keys(gear), "816 817 800 809-501 814 806 807 804", "the best a warrior of 19 can wear, a slot at a time in the pane's order")
eq(("%g %g"):format(Find(gear, 816).score, Find(gear, 817).score), "0.8 0", "white helm and mantle: the best of their slots")
eq(loading, 1, "one item still loading")
eq(Stub.requested ~= nil, true, "and asked for")
local vest = Find(gear, 800)
eq(("%s %g %g %d"):format(vest.group, vest.score, vest.upgrade, vest.price),
	"Chest 10.2 9.4 5000", "the vest: its score over the worn chest's 0.8, at the faction house's price")
eq(("%g %g"):format(Find(gear, 806).upgrade, Find(gear, 807).upgrade), "2.4 0.4",
	"the best ring is held against the empty finger, the next against the worn ring")
eq(("%g %g"):format(Find(gear, 804).score, Find(gear, 804).upgrade), "74 74", "the axe against empty hands")
eq(("%g %s %d"):format(Find(gear, "809-501").score, Find(gear, "809-501").name, Find(gear, "809-501").price),
	"5.4 Bracers of the Bear 1500", "a variant by its own stats and price")
eq(("%g %s %d"):format(Find(gear, 814).score, Find(gear, 814).group, Find(gear, 814).req), "3.6 Hands 14",
	"an item in no data, from what the game says")
eq(wearing[5].score, 0.8, "what is worn is scored too")
eq(Twink:Total(gear), 150 + 120 + 5000 + 1500 + 2500 + 400 + 300 + 20000, "and what it all costs")

-- The most efficient: each gain over the weakest worn there, per gold. The Strong Ring 2 for
-- 3c: 66.7; the Stout Ring 2.4 for 4c: 60, second of the fingers, so held against the worn
-- ring's 1.6: 0.8, 20; the Quick Ring 0.9 for 2c, a third: gone. The helm 0.8 for 1s 50c: 53.3;
-- the axe 74 for 2g: 37; the bracers 5.4 for 15s: 36; the tunic's 9 over the worn chest's 0.8,
-- 8.2 for 30s: 27.3, above the vest's 9.4 for 50s, 18.8; the gloves 3.6 for 25s: 14.4. The
-- mantle adds nothing.
local function Efficient(entries)
	local values = {}
	for index, entry in ipairs(entries) do values[index] = ("%s %g %.1f"):format(entry.key, entry.upgrade, entry.value) end
	return table.concat(values, ", ")
end
local efficient = select(4, List())
eq(Efficient(efficient), "807 2 66.7, 816 0.8 53.3, 804 74 37.0, 809-501 5.4 36.0, 801 8.2 27.3, 806 0.8 20.0, 814 3.6 14.4",
	"the most upgrade per gold first, the best of each slot")
eq(Find(gear, 806).upgrade .. " " .. Find(efficient, 806).upgrade, "2.4 0.8",
	"a ring can be another upgrade there than in the best list, held against the other finger")
eq(Keys((select(4, List({ bestOnly = false })))), "807 816 804 809-501 801 806 800 814",
	"everything that adds: the vest too, 18.8, but not a third ring, under the worn one")

eq(Keys((List({ bestOnly = false }))), "816 817 800 801 809-501 814 806 807 808 804", "everything, not only the best")
eq(Keys((List({ search = "ring" }))), "806 807", "search")
Stub.itemStats[850] = { ITEM_MOD_STRENGTH_SHORT = 20 }
eq(Keys((List({ upgrades = true }))), "816 809-501 814 806 807 804",
	"only upgrades: the vest is not one on a chest of 20, nor a mantle of 0 on bare shoulders")
Stub.itemStats[850] = { ITEM_MOD_STAMINA_SHORT = 1 }

-- Another class: a mage shops for a caster, and what this warrior wears is not counted.
gear, loading, wearing = List({ class = "MAGE", role = "caster" })
eq(Keys(gear), "806 805", "cloth and a wand: the robe needs 25; rings with nothing a caster wants are left out")
eq(Keys((List({ cap = 6 }))), "", "at 6, nothing: the helm and mantle need 7")
eq(("%g %s %s"):format(Find(gear, 805).score, tostring(Find(gear, 805).upgrade), tostring(wearing)), "37.2 37.2 false",
	"the wand: Intellect 2 x 0.6 and 12 DPS x 3; for another class, an upgrade on nothing worn")
eq(Keys((List({ cap = 29, class = "MAGE", role = "caster" }))), "803 806 805", "at 29 the robe too")
eq(Keys((List({ cap = 40 }))):find("802", 1, true) ~= nil, true, "plate for a warrior at 40")

-- Consumables -----------------------------------------------------------------------------------
-- The list, a kind at a time here to read it more easily; the page sorts it by power per gold.
-- The game's names for the stats, as its global strings give them.
ITEM_MOD_STRENGTH_SHORT, ITEM_MOD_STAMINA_SHORT, ITEM_MOD_AGILITY_SHORT, ITEM_MOD_INTELLECT_SHORT = "Strength", "Stamina", "Agility",
	"Intellect"
RESISTANCE0_NAME = "Armor"
local Consumables = ns.Consumables
local GROUP_ORDER = { Food = 1, Enhancement = 2, Elixir = 3, Potion = 4, Misc = 5 }
local function Consume(filter)
	local base = Twink:Filter("", "consumables")
	for key, value in pairs(filter or {}) do base[key] = value end
	local entries, loading = Consumables:List(base)
	table.sort(entries, function(a, b)
		if a.group ~= b.group then return GROUP_ORDER[a.group] < GROUP_ORDER[b.group] end
		return a.value > b.value
	end)
	return entries, loading
end
-- A warrior's strength: Strength 1, Agility 0.9, Stamina 0.8 a point, melee weapon damage a
-- second 7; armor only for a tank on this page. Per gold: an hour of what lasts 10 minutes or more, one use of the rest.
-- Minor Rage Potion: 10 for 20 seconds, a use, for 10c (0.001g): 10000 a gold.
-- Rage Potion: 20 + 5 x 0.9 = 24.5 for 50c: 4900. The greater needs 21.
-- Giant Potion: 8 for two minutes, a use, for 30c: 2666.7.
-- Elixir of Might: 8 + 4 x 0.8 = 11.2 for an hour, for 30c: 3733.3.
-- Tasty Steak: 10 x 0.9 = 9 for a quarter hour, for 2s: 9 / 0.02 x 0.25 = 112.5.
-- Rough Stone: 2 damage a swing at 2.5 seconds, 0.8 a second x 7 = 5.6 for half an hour, for
-- 20c: 5.6 / 0.002 x 0.5 = 1400.
-- Light Kit: its Stamina alone, 1 x 0.8 = 0.8, for good, a use, for 5s: 16.
-- The Mageblood Potion's mana gives a warrior nothing; the Healing Potion adds no stat.
-- Food is eaten; the stone and the kit enchant gear; the elixir and the potions are so by
-- their subclasses (2 and 1).
local used = Consume()
eq(Keys(used), "826 827 828 813 812 810", "food, enhancements, elixirs, potions, each by value; the Giant "
	.. "Potion's Strength alone is the Minor Rage Potion's, which gives more for the gold")
local function Values(entries)
	local values = {}
	for index, entry in ipairs(entries) do values[index] = ("%s %g %g"):format(entry.key, entry.power, entry.value) end
	return table.concat(values, ", ")
end
eq(Values(used), "826 9 112.5, 827 5.6 1400, 828 0.8 16, 813 11.2 3733.33, 812 10 10000, 810 24.5 4900",
	"power, and power per gold")
-- 30c against a usual 40c: 25% under; 10c against 5c: twice; the rest have no usual price.
eq(("%g %g %s"):format(Find(used, 813).vsUsual, Find(used, 812).vsUsual, tostring(Find(used, 810).vsUsual)),
	"-0.25 1 nil", "each price against its usual")
local elixir = Find(used, 813)
eq(("%s / %s / %s %g, %s %g"):format(elixir.group, elixir.effect, elixir.parts[1][1], elixir.parts[1][3],
	elixir.parts[2][1], elixir.parts[2][3]), "Elixir / +8 Strength, +4 Stamina / STRENGTH 8, STAMINA 3.2",
	"what it gives, and what each part adds")
eq(Find(used, 827).effect .. " / " .. Find(used, 828).effect, "+2 Weapon damage / +8 Armor, +1 Stamina",
	"a stone and a kit")
eq(("%s %s %s %s %s"):format(Consumables.LastsLabel(Find(used, 812).lasts), Consumables.LastsLabel(elixir.lasts),
	Consumables.LastsLabel(Find(used, 826).lasts), Consumables.LastsLabel(Find(used, 828).lasts),
	Consumables.LastsLabel(5400)), "20s 1h 15m Perm. 1.5h", "how long each lasts")
eq(Keys((Consume({ search = "potion" }))), "812 810", "search")
eq(Keys((Consume({ cap = 4 }))), "827 828 813 812", "at 4: the Rage Potion needs 12, the Giant Potion and the steak 5")
-- At 29 the Greater Rage Potion too: 40 for 90c, 4444.4, Strength alone again.
eq(Keys((Consume({ cap = 29 }))), "826 827 828 813 812 810", "no two potions of the same stats")
eq(Keys((Consume({ cap = 29, bestOnly = false }))), "826 827 828 813 812 810 811 830", "and all four, not only the best")
-- A mage's caster: mana a 5 seconds 1, Stamina 0.8 a point; no Strength, Agility, weapon
-- damage, nor armor. The Mageblood Potion: 6 for an hour, for 40c: 1500, a potion by its
-- subclass though it lasts. The elixir's Stamina alone, 3.2: 1066.7; the kit's 0.8: 16.
eq(Values((Consume({ class = "MAGE", role = "caster" }))), "828 0.8 16, 813 3.2 1066.67, 829 6 1500",
	"a caster's: its own stats only")
eq(Keys((Consume({ kind = "Potion" }))), "812 810", "one kind only")
-- The game's subclasses: a flask (3) is an elixir; a scroll (4), and Other (8) neither eaten
-- nor put on gear, Misc; a scope (14) and a weightstone of Other enchant gear.
eq(("%s %s %s %s %s"):format(Consumables.Group(3, { lasts = 7200 }), Consumables.Group(4, { lasts = 1800 }),
	Consumables.Group(8, { lasts = 3600 }), Consumables.Group(14, { enchant = true }),
	Consumables.Group(8, { lasts = 1800, enchant = true })), "Elixir Misc Misc Enhancement Enhancement",
	"each kind by its subclass")
-- What does not stack: a stat's buffs, the largest share first; every crit one; ranged attack
-- power with melee's one; food one Well Fed whatever it gives; a flask (3) one flask; an
-- enchant its piece of gear.
local function Groups(effect, subclass) return table.concat(Consumables.StackGroups(effect, subclass), " ") end
eq(Groups({ stats = { AGILITY = 25, CRIT_RATING = 2 }, lasts = 1800 }, 2), "AGILITY CRIT", "Elixir of the Mongoose")
eq(Groups({ stats = { CRIT_SPELL_RATING = 1, CRIT_MELEE_RATING = 2 }, lasts = 1800 }, 4), "CRIT", "two crits, one stat")
eq(Groups({ stats = { ATTACK_POWER = 6, RANGED_ATTACK_POWER = 6 }, lasts = 1800 }, 4), "ATTACK_POWER",
	"attack power, melee and ranged")
eq(Groups({ stats = { RANGED_ATTACK_POWER = 6 }, lasts = 1800 }, 4), "RANGED_ATTACK_POWER", "ranged alone")
eq(Groups({ stats = { STRENGTH = 3 }, eat = true, lasts = 900 }, 5), "WELL_FED", "food")
eq(Groups({ stats = { INTELLECT = 65 }, lasts = 7200 }, 3), "FLASK", "a flask")
eq(Groups({ stats = { SPELL_DAMAGE_DONE = 40 }, lasts = 15 }, 1), "", "a potion's buff stacks with an elixir's")
-- A scroll of Strength, Agility or armor is one of a kind; of Intellect, Spirit or Stamina it
-- is in the stat's group, with the class buff.
eq(Groups({ stats = { STRENGTH = 17 }, lasts = 1800 }, 4) .. " " .. Groups({ stats = { STAMINA = 15 }, lasts = 1800 }, 4),
	"STRENGTH_SCROLL STAMINA", "a scroll of Strength, of Stamina")
-- Shown only where it clashes with a class buff or another kind: Strength holds the elixir
-- (813) alone, the scroll (832) apart and the potions left out; Stamina the elixir and
-- Fortitude.
local function Clashes(groups, kind) return table.concat(Consumables.Clashes(groups, kind), " ") end
eq(Clashes({ "STRENGTH", "STAMINA" }, "Elixir"), "STAMINA", "an elixir: Fortitude's Stamina; only elixirs of Strength")
eq(Clashes({ "STRENGTH_SCROLL" }, "Misc"), "", "the scroll of Strength stacks with all")
eq(Clashes({ "INTELLECT" }, "Elixir"), "INTELLECT", "a class buff's stat always")
eq(Clashes({ "WEAPON", "KIT" }, "Enhancement") .. Clashes({ "WELL_FED" }, "Food"), "",
	"a stronger stone, kit or food of the same sort goes without saying")
eq(Groups({ stats = { DAMAGE = 2 }, enchant = true }, 8) .. " " .. Groups({ stats = { RANGED_DAMAGE = 7 }, enchant = true }, 14)
	.. " " .. Groups({ stats = { ARMOR = 8 } }, 6), "WEAPON SCOPE KIT", "a stone, a scope, a kit (none lasts)")
eq(Consumables.StackLine("INTELLECT"), "Intellect: only the strongest counts, with Arcane Intellect and Arcane Brilliance.",
	"Intellect's class buffs")
eq(Consumables.StackLine("STRENGTH") .. " / " .. Consumables.StackLine("WELL_FED"),
	"Strength: only the strongest counts. / One Well Fed at a time.", "a stat without one, and food")
-- Icons: a class buff's where it has one (Fortitude's none here, so the elixir's, 4: the
-- kit's is the kit's group); else the item with the most of it: Strength the elixir's 8
-- (813; the potions are in no stat's group), a weapon's the Rough Stone, the one stone.
eq(Consumables.StacksText({ "INTELLECT", "STRENGTH", "STAMINA", "WEAPON" }),
	"|T135932:16:16|t |T9813:16:16|t |T9813:16:16|t", "Arcane Intellect's, then the most of each; three at most")
eq(Consumables.StacksText({ "WEAPON" }), "|T9827:16:16|t", "the stone's")
-- A tank: Stamina 1.2, armor 0.05 a point. The kit: 8 x 0.05 + 1.2 = 1.6, for 5s: 32.
eq(Find(Consume({ role = "tank" }), 828).power, 1.6, "a tank's: armor counts")
-- Any role: the Mageblood Potion's mana at a healer's 1.5, 9; the elixir at strength's 11.2;
-- the kit at a tank's 1.6.
local any = Consume({ role = "any" })
eq(("%g %g %g"):format(Find(any, 829).power, Find(any, 813).power, Find(any, 828).power), "9 11.2 1.6",
	"any role: each at the role it suits best")

-- Enchants ---------------------------------------------------------------------------------------
-- A level 19 warrior, melee and strength: Strength 1, Stamina 0.8 a point. The reagents: the
-- dust 10c, the essence 1s, 843 at the vendor's 50c, not its 5s listing; 842 has no price.
-- The gloves' Strength 7 for 50c: 1400 a gold; the bracer's Stamina 2.4 for 20c: 1200; its
-- Strength 3 for 1.1s: 272.7, 5 for 2s: 250. Every enchant is listed, the most power first:
-- Intellect adds nothing for a warrior, nor the Crusader proc, so they come last, by name; the
-- boots' reagent has no price, so their cost is unknown. The weapon's needs level 40.
ns.db.vendorBuy[843] = 50
Stub.spellNames[9108] = "Tinker: Teleport"
Stub.spellNames[9100], Stub.spellNames[9101], Stub.spellNames[9105] = "Enchant Bracer - Minor Stamina",
	"Enchant Bracer - Minor Strength", "Enchant Gloves - Strength"
local Enchants = ns.Enchants
local function Enchanting(filter)
	local base = Twink:Filter("", "enchants")
	for key, value in pairs(filter or {}) do base[key] = value end
	local entries = Enchants:List(base)
	local keys = {}
	for index, entry in ipairs(entries) do keys[index] = entry.spell or entry.item end
	return table.concat(keys, " "), entries
end
-- The kit's Stamina 3 is 2.4 for 3s, 80 a gold, its armor nothing but to a tank; it ties the
-- bracer's and comes after it by name. The scope's damage counts on a warrior's ranged weapon.
-- The tinker, of no stat, comes last by its name.
eq((Enchanting()), "9105 9102 9104 9101 9100 846 847 9103 9107 9108",
	"every enhancement, enchants, items and tinkers, the most power first, those of none after")
local _, enchanted = Enchanting({ bestOnly = true })
eq(#enchanted, 10, "Only the best of each is not this page's")
eq(("%s / %s / %s / %g / %g / %d / %s"):format(enchanted[5].name, enchanted[5].group, enchanted[5].effect,
	enchanted[5].power, enchanted[5].value, enchanted[5].price, tostring(enchanted[5].vsUsual)),
	"Bracer - Minor Stamina / Wrist / +3 Stamina / 2.4 / 1200 / 20 / 1", "a row; its dust usually 5c: twice its usual")
eq(tostring(enchanted[4].vsUsual), "nil", "no usual price for the essence: none against it")
eq(("%s %s %s"):format(tostring(enchanted[3].price), tostring(enchanted[3].value), enchanted[3].power), "nil nil 4.5",
	"a reagent none has listed: no cost, nor per gold")
eq(("%s / %s / %s / %d"):format(enchanted[9].effect, tostring(enchanted[9].power), tostring(enchanted[9].value),
	enchanted[9].price), "Crusader / nil / nil / 40", "a proc: the game's text, no power")
eq(("%s / %s / %s / %s / %g / %d / %s"):format(enchanted[6].name, enchanted[6].group, enchanted[6].by,
	enchanted[6].effect, enchanted[6].value, enchanted[6].price, tostring(enchanted[6].vsUsual)),
	"Medium Kit / Armor / Item / Stamina +3 and Armor +16 / 80 / 300 / nil",
	"an item: priced itself, on more slots than one, its own row")
eq(("%s / %s / %s"):format(enchanted[7].group, tostring(enchanted[7].price), tostring(enchanted[7].value)),
	"Ranged / nil / nil", "a scope none has listed: no price")
eq(("%s / %s / %s / %d"):format(enchanted[10].name, enchanted[10].by, enchanted[10].group, enchanted[10].price),
	"Tinker: Teleport / Engineering / Waist / 10", "an Engineering tinker, its reagents' cost")
eq(enchanted[2].effect, "Strength +5", "the game's text where it has one")
eq((Enchanting({ slot = "Wrist" })), "9102 9101 9100", "one slot")
eq((Enchanting({ slot = "Hands" })), "9105 846", "an armor kit on each of its slots")
eq((Enchanting({ search = "strength" })), "9105 9102 9101", "search, by name or effect")
eq((Enchanting({ search = "crusader" })), "9107", "a proc found by its effect")
eq((Enchanting({ cap = 40 })), "9106 9105 9102 9104 9101 9100 846 847 9103 9107 9108", "at 40 the weapon's")
eq((Enchanting({ known = true })), "", "only what the account's characters know: none yet")
ns.NoteKnownRecipe(9100)
eq((Enchanting({ known = true })), "9100", "known once the profession window listed it")
ns.db.known[UnitGUID("player")][9100] = nil

-- The page ----------------------------------------------------------------------------------------
SlashCmdList.TRADEWINDS("twink")
eq(TradewindsFrame.selectedTab .. " " .. tostring(ns.db.options.twinkTab), "8 true", "/tw twink opens the eighth tab, and switches it on")
SlashCmdList.TRADEWINDS("gear")
eq(ns.char.tab, 9, "/tw gear opens it on the Gear page")
-- The page's lists, the last made: Gear's two, then Consumables' one.
local boxes = {}
for _, frame in ipairs(Stub.frames) do
	if frame.template == "WowScrollBoxList" then boxes[#boxes + 1] = frame end
end
local box, efficientBox, valueBox, enchantBox = boxes[#boxes - 3], boxes[#boxes - 2], boxes[#boxes - 1], boxes[#boxes]
eq(#box.provider.list .. " " .. #efficientBox.provider.list, "8 7", "the page lists the best gear, and the most efficient")
local efficientRows = {}
for index, entry in ipairs(efficientBox.provider.list) do efficientRows[index] = tostring(entry.key) end
eq(table.concat(efficientRows, " "), "807 816 804 809-501 801 806 814", "the most efficient first")
local function Row(index)
	local cells = {}
	for column, cell in ipairs(box.rows[index].cells) do cells[column] = cell.text end
	return table.concat(cells, " | ")
end
eq(Row(3), "Chest | Chain Vest | |cff808080-|r | +9 | 19 | 50s", "a row: slot, item, speed, upgrade, upgrade per gold, price")
box.rows[3].scripts.OnEnter(box.rows[3])
local tip = table.concat(Stub.tooltip, " / ")
eq(tip:find("Score 10: ", 1, true) ~= nil and tip:find("Worn there: 1", 1, true) ~= nil, true,
	"the tooltip: the score's sum and what is worn there")
local function StatusText()
	for _, frame in ipairs(Stub.frames) do
		if frame.kind == "FontString" and frame.text and frame.text:find("Level 19 Warrior", 1, true) then return frame.text end
	end
end
eq(StatusText() and StatusText():find("Alliance   |   Level 19 Warrior, melee, strength, against what you wear   |   Best upgrades 2g 99s 70c   |   "
	.. "Most efficient 2g 78s 50c", 1, true) ~= nil,
	true, "the status line: for whom, and what it all costs")

local fromBox, capBox -- the page's two level boxes, the last made: from, then the cap
for _, frame in ipairs(Stub.frames) do
	if frame.template == "InputBoxTemplate" then fromBox, capBox = capBox, frame end
end
capBox:SetText("10")
capBox.scripts.OnTextChanged(capBox, true)
eq(options.cap, 10, "the level as it is typed")
eq(StatusText() == nil, true, "and the list follows it")
local status10
for _, frame in ipairs(Stub.frames) do
	if frame.kind == "FontString" and frame.text and frame.text:find("Level 10 Warrior", 1, true) then status10 = frame.text end
end
eq(status10 ~= nil, true, "at 10")
eq(#box.provider.list, 4, "only what 10 allows: the white helm and mantle, and the two rings of 10")
capBox:SetText("")
capBox.scripts.OnTextChanged(capBox, true)
eq(options.cap, nil, "an empty box: back to the bracket")

-- One-hand swords: damage per second 10 at 1.5, 11 at 2.0 with Strength, 9.5 at 2.8, and 7 at
-- 3.0, under 85% of the best 11. The best, then the fastest and slowest near the top.
for id, sword in pairs({ [820] = { 10, "1.50" }, [821] = { 11, "2.00" }, [822] = { 9.5, "2.80" }, [823] = { 7, "3.00" } }) do
	Stub.itemStats[id] = { ITEM_MOD_DAMAGE_PER_SECOND_SHORT = sword[1], ITEM_MOD_STRENGTH_SHORT = id == 821 and 2 or nil }
	Stub.itemLines[id] = { { "10 - 20 Damage", "Speed " .. sword[2] } }
end
-- Goggles the data says need no level, which the game's tooltip says need 36.
local alliance = ns.Market:HouseListings("us-rppvp-alliance")
for id = 820, 824 do
	alliance[id] = { 1000, 1000, 1000, 1, 1 }
	Stub.itemInfo[id] = { 2, 18, 2 }
end
Stub.itemStats[824] = { ITEM_MOD_STAMINA_SHORT = 20 }
Stub.itemLines[824] = { { "Requires Level 36" } }
eq(Keys((List({ search = "goggles" }))), "", "the level the tooltip asks, not the data's 0: none at 19")
local goggles = Find((List({ search = "goggles", cap = 40 })), 824)
eq(goggles and goggles.req, 36, "at 40 they are there, needing 36")

local swords = List({ search = "blade" })
local paced = {}
for index, entry in ipairs(swords) do paced[index] = ("%s %s %.2f"):format(entry.key, tostring(entry.pace), entry.speed) end
eq(table.concat(paced, ", "), "821 nil 2.00, 820 fast 1.50, 822 slow 2.80",
	"the best sword, the fastest and the slowest near the top; the 7 is too far below")
eq(#(List({ search = "blade", bestOnly = false })), 4, "not only the best: all four")

-- Goggles for engineers of 150: shown only to one, unless the professions are not asked.
Stub.itemInfo[825] = { 2, 18, 4 }
Stub.itemStats[825] = { ITEM_MOD_STAMINA_SHORT = 30 }
Stub.itemLines[825] = { { "Requires Engineering (150)" } }
alliance[825] = { 1000, 1000, 1000, 1, 1 }
local function Goggles(filter)
	local entry = Find((List(filter)), 825)
	return entry and "shown" or "hidden"
end
eq(Goggles({ search = "tinted" }), "hidden", "no engineering: the goggles are not for this character")
Stub.professions, Stub.professionName[202], Stub.professionRank[202] = { 202 }, "Engineering", 140
eq(Goggles({ search = "tinted" }), "hidden", "an engineer of 140 is short of 150")
Stub.professionRank[202] = 150
eq(Goggles({ search = "tinted" }), "shown", "an engineer of 150 can wear them")
Stub.professions = {}
eq(Goggles({ search = "tinted", professions = false }), "shown", "with professions not asked, they are shown to anyone")

-- The Shopping list button fills a list, or says why it cannot, rather than doing nothing.
local shopButton
for _, frame in ipairs(Stub.frames) do
	if frame.template == "UIPanelButtonTemplate" and frame.text == "Shopping list" then shopButton = frame end
end
shopButton.scripts.OnClick(shopButton)
eq(Stub.printed[#Stub.printed], "|cffffd100Tradewinds|r Tradewinds shopping list: Plain Helm, Plain Mantle, Chain Vest, "
	.. "Bracers of the Bear, Item 814, Stout Ring, Strong Ring, Great Axe, Leather Tunic",
	"without Auctionator, the button fills Tradewinds' own list with every row shown: the best, then the most efficient")
eq(#ns.db.shopping.lists.Tradewinds, 9, "one entry an item, though both lists have it")
rawset(_G, "Auctionator", { API = { v1 = {} } })
shopButton.scripts.OnClick(shopButton)
eq(Stub.printed[#Stub.printed], "|cffffd100Tradewinds|r this Auctionator is too old to take a shopping list.",
	"an Auctionator too old for the calls says so: its own pages stand aside for Tradewinds'")
Stub.UseAuctionator()
shopButton.scripts.OnClick(shopButton)
eq(Stub.printed[#Stub.printed]:find("Auctionator's Tradewinds shopping list: Plain Helm", 1, true) ~= nil, true,
	"with Auctionator, the button fills its list")
rawset(_G, "Auctionator", nil)

-- The Consumables page ------------------------------------------------------------------------
SlashCmdList.TRADEWINDS("consumables")
local powerTabs = Stub.FindByTemplate("TabSystemTemplate", 3)
eq(("%d %d %s %d"):format(TradewindsFrame.selectedTab, ns.char.tab, table.concat(powerTabs.tabLabels, ", "),
	powerTabs.selectedTabID), "8 11 Gear, Consumables, Enchants 2", "/tw consumables opens Power-up on its second page")
eq(tostring(box.parent.shown) .. " " .. tostring(valueBox.parent.shown), "false true", "its list in place of the gear")
local function Rows(list)
	local rows = {}
	for index, entry in ipairs(list.provider.list) do rows[index] = tostring(entry.key) end
	return table.concat(rows, " ")
end
-- One list, the most power per gold first, as worked above.
eq(Rows(valueBox), "812 810 813 827 826 828", "the most power per gold first")
local headers = {}
for _, frame in ipairs(Stub.frames) do
	if frame.template == "ColumnDisplayButtonShortTemplate" and frame.parent.parent == valueBox.parent then
		headers[#headers + 1] = frame.column.label
	end
end
eq(table.concat(headers, ", "), "Consumable, Effect, Lasts, Stacks, Power, Per 1g, Price, Usual", "its columns")
-- The dropdown before the Shopping list button: one kind, or all.
local kindMenu
for _, frame in ipairs(Stub.frames) do
	if frame.template == "WowStyle1DropdownTemplate" and frame.parent == valueBox.parent then kindMenu = frame end
end
local function KindElement(text)
	for _, element in ipairs(kindMenu:GenerateMenu().elements) do
		if element.text == text then return element end
	end
end
KindElement("Elixir").setSelected()
eq(Rows(valueBox) .. " " .. ns.db.options.twink.kind, "813 Elixir", "the kind dropdown: elixirs only")
KindElement("Enhancement").setSelected()
eq(Rows(valueBox), "827 828", "the stone and the kit")
KindElement("All kinds").setSelected()
eq(Rows(valueBox) .. " " .. tostring(ns.db.options.twink.kind), "812 810 813 827 826 828 nil", "and every kind")
local function RowOf(list, index)
	local cells = {}
	for column, cell in ipairs(list.rows[index].cells) do cells[column] = cell.text end
	return table.concat(cells, " | ")
end
eq(RowOf(valueBox, 3), "Elixir of Might | +8 Strength, +4 Stamina | 1h | |T9813:16:16|t | 11 | 3733 | 30c | " .. ns.Widgets.SignedPercent(-0.25, true),
	"a row: the item, what it gives, how long, what it does not stack with, power, power per gold, price; against its usual (green: cheaper)")
eq(RowOf(valueBox, 1), "Minor Rage Potion | +10 Strength | 20s |  | 10 | 10000 | 10c | " .. ns.Widgets.SignedPercent(1, true),
	"per use for a potion; dearer than usual, red")
eq(RowOf(valueBox, 4), "Rough Stone | +2 Weapon damage | 30m |  | 6 | 1400 | 20c | " .. ns.Widgets.DASH, "no usual price")
valueBox.rows[3].scripts.OnEnter(valueBox.rows[3])
eq(table.concat({ unpack(Stub.tooltip, #Stub.tooltip - 2) }, " / "),
	"Power 11: Strength 8: 8, Stamina 4: 3 / Elixir, lasts 1h / "
		.. "Stamina: only the strongest counts, with Power Word: Fortitude and Prayer of Fortitude.",
	"the tooltip: the power's sum, its kind, how long it lasts and what it does not stack with")
eq(StatusText() and StatusText():find("Level 19 Warrior, melee, strength   |   ", 1, true) ~= nil
	and not StatusText():find("Most efficient", 1, true), true, "the status line: for whom, and no cost")

-- The row at the top is both pages': the levels, the search, the class and Options.
capBox:SetText("4")
capBox.scripts.OnTextChanged(capBox, true)
-- At 4: the stone, the Minor Rage Potion, the elixir and the kit.
eq(Rows(valueBox), "812 813 827 828", "the level here")
powerTabs:SetTab(1, true)
eq(("%d %s %s"):format(ns.char.tab, tostring(box.parent.shown), tostring(valueBox.parent.shown)), "9 true false",
	"the first tab at the top goes back to the gear")
local status4
for _, frame in ipairs(Stub.frames) do
	if frame.kind == "FontString" and frame.text and frame.text:find("Level 4 Warrior", 1, true) then status4 = frame.text end
end
eq(status4 ~= nil and #box.provider.list == 0, true, "the same level there: no gear at 4")
capBox:SetText("")
capBox.scripts.OnTextChanged(capBox, true)

-- The box before it: the least level an item may need. Gear from 13: the vest (15), the
-- gloves (14), the three swords (13) and the axe (17); the helm and mantle (7), the bracers
-- (12) and the rings (10) go. Consumables from 5: the Rage Potion (12), the steak and the
-- Giant Potion (5); the rest need 1 or 2.
fromBox:SetText("13")
fromBox.scripts.OnTextChanged(fromBox, true)
eq(Rows(box), "800 814 821 820 822 804", "from 13: no gear a lower level could wear")
fromBox:SetText("5")
fromBox.scripts.OnTextChanged(fromBox, true)
eq(ns.db.options.twink.from, 5, "a level typed in the first box is kept")
powerTabs:SetTab(2, true)
eq(Rows(valueBox), "810 830 826", "from 5: nothing a lower level could use")
local status5
for _, frame in ipairs(Stub.frames) do
	if frame.kind == "FontString" and frame.text and frame.text:find("Level 5-19 Warrior", 1, true) then status5 = true end
end
eq(status5, true, "and the status line says from where")
fromBox:SetText("")
fromBox.scripts.OnTextChanged(fromBox, true)
eq(tostring(ns.db.options.twink.from) .. " " .. Rows(valueBox), "nil 812 810 813 827 826 828", "an empty box: any level again")
powerTabs:SetTab(1, true)

local searchBox, classMenu, optionsMenu
for _, frame in ipairs(Stub.frames) do
	if frame.parent == capBox.parent then
		if frame.template == "SearchBoxTemplate" then searchBox = frame end
		if frame.template == "WowStyle1DropdownTemplate" then classMenu = frame end
		if frame.template == "WowStyle1FilterDropdownTemplate" then optionsMenu = frame end
	end
end
searchBox:SetText("ring")
searchBox.scripts.OnTextChanged(searchBox)
eq(Rows(box), "806 807", "a search on the gear")
powerTabs:SetTab(2, true)
eq(Rows(valueBox), "", "holds on the consumables: no ring there")
searchBox:SetText("potion")
searchBox.scripts.OnTextChanged(searchBox)
-- The Giant Potion's Strength alone is the Minor Rage Potion's, which gives more for the gold.
eq(Rows(valueBox), "812 810", "and searches them")
searchBox:SetText("")
searchBox.scripts.OnTextChanged(searchBox)

local function Element(menu, text)
	for _, element in ipairs(menu.elements) do
		if element.text == text then return element end
	end
end
Element(classMenu:GenerateMenu(), "Mage").setSelected()
-- Mana a 5 seconds 1, Stamina 0.8: the Mageblood Potion, the elixir's Stamina, the kit's.
eq(Rows(valueBox), "829 813 828", "a mage's consumables")
powerTabs:SetTab(1, true)
eq(Rows(box), "806 805", "and a mage's gear")
Element(classMenu:GenerateMenu(), "Warrior").setSelected()
Element(classMenu:GenerateMenu(), "Any").setSelected()
eq(Twink:Filter().role, "any", "any role, from the class menu")
powerTabs:SetTab(2, true)
-- Each at the role it suits best. The Mageblood Potion at a healer's 9 for 40c: 2250 a gold.
-- The steak's Agility at 1.2: 12 / 0.02 x 0.25 = 150; the kit a tank's 8 x 0.05 + 1.2 = 1.6: 32.
eq(Rows(valueBox), "812 810 813 829 827 826 828", "the Mageblood Potion's mana counts for any role")
Element(classMenu:GenerateMenu(), "Melee, strength").setSelected()
powerTabs:SetTab(1, true)

local gearOptions = optionsMenu:GenerateMenu()
eq(Element(gearOptions, "Only upgrades on what you wear") ~= nil, true, "the gear's Options: upgrades")
powerTabs:SetTab(2, true)
local consumableOptions = optionsMenu:GenerateMenu()
eq(Element(consumableOptions, "Only upgrades on what you wear") == nil, true, "which consumables have not")
Element(consumableOptions, "Only the best of each").setSelected()
eq(Rows(valueBox), "812 810 813 830 827 826 828", "all of them: the Giant Potion too")
powerTabs:SetTab(1, true)
-- The ten of before and the four swords; the best of them eight and three swords.
eq(#box.provider.list, 14, "and every piece of gear")
Element(gearOptions, "Only the best of each").setSelected()
eq(options.bestOnly and #box.provider.list or 0, 11, "back to the best")
local columns = {}
for _, element in ipairs(Element(consumableOptions, "Columns").elements) do columns[#columns + 1] = element.text end
eq(table.concat(columns, ", "), "Lasts, Stacks, Power, Per 1g, Price, Usual", "each page's own columns")

-- A click on a header sorts by it; a column can be switched off.
powerTabs:SetTab(2, true)
local priceHeader, effectHeader
for _, frame in ipairs(Stub.frames) do
	if frame.template == "ColumnDisplayButtonShortTemplate" and frame.parent.parent == valueBox.parent then
		if frame.column.key == "price" then priceHeader = frame end
		if frame.column.key == "effect" then effectHeader = frame end
	end
end
priceHeader.scripts.OnClick(priceHeader)
-- The dearest first: the kit (5s), the steak (2s), down to the Minor Rage Potion (10c).
eq(Rows(valueBox), "828 826 810 813 827 812", "a click on Price sorts by price")
effectHeader.scripts.OnClick(effectHeader)
effectHeader.scripts.OnClick(effectHeader)
-- +10 Agility, +10 Strength, +2 Weapon damage, +20 Strength..., +8 Armor..., +8 Strength...
eq(Rows(valueBox), "826 812 827 810 828 813", "and by what it gives, A to Z")
Element(Element(optionsMenu:GenerateMenu(), "Columns"), "Price").setSelected()
eq(priceHeader.shown, false, "Price switched off")
Element(Element(optionsMenu:GenerateMenu(), "Columns"), "Price").setSelected()

powerTabs:SetTab(2, true)
eq(tostring(shopButton.parent.shown) .. " " .. tostring(kindMenu.parent.shown), "false true",
	"no Shopping list button on the consumables, the kind dropdown instead")

-- Power-up, asked for by name, opens on the page last open.
TradewindsFrame:Hide()
SlashCmdList.TRADEWINDS("powerup")
eq(ns.char.tab, 11, "/tw powerup: Consumables, last open")

-- The Enchants page, the third: its rows, the reagents' shopping, the tooltip.
powerTabs:SetTab(3, true)
eq(ns.char.tab, 15, "Enchants")
eq(Rows(enchantBox), "enchant:9105 enchant:9102 enchant:9104 enchant:9101 enchant:9100 846 847 enchant:9103 "
	.. "enchant:9107 enchant:9108", "the page's list: every enhancement")
local function EnchantRow(index)
	local cells = {}
	for column, cell in ipairs(enchantBox.rows[index].cells) do cells[column] = cell.text end
	return table.concat(cells, " | ")
end
eq(EnchantRow(5), "Bracer - Minor Stamina | Wrist | Enchanting | +3 Stamina | 2 | 1200 | 20c | " .. ns.Widgets.SignedPercent(1, true),
	"a row: the enchant, its slot, what it gives, power (2.4, shown whole), per gold, the reagents' cost, against usual")
enchantBox.rows[4].scripts.OnEnter(enchantBox.rows[4])
eq(table.concat({ unpack(Stub.tooltip, #Stub.tooltip - 2) }, " / "),
	"Power 3: Strength 3: 3 / Item 840 x1: 10c / Item 841 x1: 1s",
	"the tooltip: the power's sum and each reagent's cost")
eq(EnchantRow(9), "Enchant 9107 | Weapon | Enchanting | Crusader | " .. ns.Widgets.DASH .. " | " .. ns.Widgets.DASH .. " | 40c | " .. ns.Widgets.SignedPercent(1, true),
	"a proc's row: no power, nor per gold")
enchantBox.rows[3].scripts.OnEnter(enchantBox.rows[3])
eq(table.concat({ unpack(Stub.tooltip, #Stub.tooltip - 1) }, " / "),
	"Power 5: Agility 5: 5 / Item 842 x1: none listed", "a reagent nobody lists: Agility 0.9 a point, 4.5 shown whole")
enchantBox.rows[6].scripts.OnEnter(enchantBox.rows[6])
eq(table.concat({ unpack(Stub.tooltip, #Stub.tooltip - 1) }, " / "),
	"Goes on Chest, Feet, Hands, Legs / Power 2: Stamina 3: 2",
	"an item's tooltip: every slot it goes on, its power, no reagents")
-- Shift-click puts the row into chat: an enchant's spell link, an item's item link. With no
-- box being typed in, one is opened with it; with one, it goes in there.
Stub.modifiedClick = true
enchantBox.rows[5].scripts.OnClick(enchantBox.rows[5], "LeftButton")
eq(tostring(Stub.chatLink) .. " " .. tostring(Stub.chatOpened), "|Hspell:9100|h[Enchant Bracer - Minor Stamina]|h true",
	"an enchant's spell link, in a chat box opened for it")
Stub.chatOpened, Stub.chatBoxOpen = nil, true
enchantBox.rows[10].scripts.OnClick(enchantBox.rows[10], "LeftButton")
eq(tostring(Stub.chatLink) .. " " .. tostring(Stub.chatOpened), "|Hspell:9108|h[Tinker: Teleport]|h nil",
	"a tinker's, into the box being typed in")
Stub.sellPrice[846] = 25
enchantBox.rows[6].scripts.OnClick(enchantBox.rows[6], "LeftButton")
eq(Stub.chatLink, "|Hitem:846|h", "an item's row links the item")
local requested = Stub.requested or 0
enchantBox.rows[7].scripts.OnClick(enchantBox.rows[7], "LeftButton")
eq(tostring(Stub.chatLink) .. " " .. (Stub.requested or 0) - requested, "|Hitem:846|h 1",
	"an item the game has not loaded links nothing yet, and is asked for")
Stub.modifiedClick, Stub.chatBoxOpen, Stub.chatOpened, Stub.sellPrice[846] = false, nil, nil, nil
eq(tostring(shopButton.parent.shown) .. " " .. tostring(kindMenu.parent.shown), "false false",
	"neither the Shopping list button nor the kind dropdown")
local enchantOptions = optionsMenu:GenerateMenu()
eq(tostring(Element(enchantOptions, "Only what your characters know") ~= nil) .. " "
	.. tostring(Element(enchantOptions, "Only what your professions allow") == nil), "true true",
	"its Options: what the characters know, in place of the professions")
eq(Element(enchantOptions, "Only the best of each") == nil, true, "and no best only: every enchant shows")
local slotMenu
for _, frame in ipairs(Stub.frames) do
	if frame.template == "WowStyle1DropdownTemplate" and frame.parent == enchantBox.parent then slotMenu = frame end
end
local slotNames = {}
for _, element in ipairs(slotMenu:GenerateMenu().elements) do slotNames[#slotNames + 1] = element.text end
eq(table.concat(slotNames, ", "), "All slots, Weapon, Ranged, Chest, Wrist, Hands, Waist, Legs, Feet", "the slot dropdown, in the slots' order")
Element(slotMenu:GenerateMenu(), "Wrist").setSelected()
eq(Rows(enchantBox) .. " " .. ns.db.options.twink.enchantSlot, "enchant:9102 enchant:9101 enchant:9100 Wrist", "one slot's")
Element(slotMenu:GenerateMenu(), "All slots").setSelected()
eq(tostring(ns.db.options.twink.enchantSlot), "nil", "and every slot again")
SlashCmdList.TRADEWINDS("enchants")
eq(ns.char.tab, 15, "/tw enchants")

io.write(("%d checks, %d failed\n"):format(checks, failures))
os.exit(failures == 0 and 0 or 1)
