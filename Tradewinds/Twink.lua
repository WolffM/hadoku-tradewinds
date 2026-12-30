-- The Power-up tab: what to buy to be stronger, for a class at a level cap, among what is
-- for sale in the character's faction house. Its Gear page finds the best gear for each slot
-- by its stats and how much better it is than what the character wears, beside the gear that
-- adds the most for its price; its Consumables page (Consumables.lua) what gives the most for
-- its price. The row at the top, for whom, at what
-- level, the search and Options, is the two pages' own.
local _, ns = ...
local Market, W, UI = ns.Market, ns.Widgets, ns.UI
local Money, DASH, ShortMoney = W.Money, W.DASH, W.ShortMoney

local Twink = {}
ns.Twink = Twink

local STATUS_HEIGHT = 26
local WEAPON, ARMOR = 2, 4
local GEAR, CONSUMABLES, ENCHANTS = "gear", "consumables", "enchants"
Twink.GEAR, Twink.CONSUMABLES, Twink.ENCHANTS = GEAR, CONSUMABLES, ENCHANTS
local COPPER_PER_GOLD = 10000
local DPS = "ITEM_MOD_DAMAGE_PER_SECOND_SHORT"
local ARMOR_STAT = "RESISTANCE0_NAME"

------------------------------------------------------------------------
-- Who can wear what
-- The classic rules: armor and weapon subclasses each class can use. Mail for hunters and
-- shamans and plate for warriors and paladins come at level 40.
------------------------------------------------------------------------
local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local CLASS_LABEL = {
	WARRIOR = "Warrior", PALADIN = "Paladin", HUNTER = "Hunter", ROGUE = "Rogue", PRIEST = "Priest",
	SHAMAN = "Shaman", MAGE = "Mage", WARLOCK = "Warlock", DRUID = "Druid",
}

local function Set(list)
	local set = {}
	for _, value in ipairs(list) do
		set[value] = true
	end
	return set
end

-- Armor: 0 miscellaneous (neck, finger, trinket, held), 1 cloth, 2 leather, 3 mail,
-- 4 plate, 6 shield, 7 libram, 8 idol, 9 totem. Weapons: 0 and 1 axes, 2 bows, 3 guns,
-- 4 and 5 maces, 6 polearms, 7 and 8 swords, 10 staves, 13 fist, 15 daggers, 16 thrown,
-- 18 crossbows, 19 wands; the first of each pair one-handed.
local CAN_WEAR = {
	WARRIOR = { armor = Set({ 0, 1, 2, 3, 4, 6 }), weapons = Set({ 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18 }) },
	PALADIN = { armor = Set({ 0, 1, 2, 3, 4, 6, 7 }), weapons = Set({ 0, 1, 4, 5, 6, 7, 8 }) },
	HUNTER = { armor = Set({ 0, 1, 2, 3 }), weapons = Set({ 0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18 }) },
	ROGUE = { armor = Set({ 0, 1, 2 }), weapons = Set({ 2, 3, 4, 7, 13, 15, 16, 18 }) },
	PRIEST = { armor = Set({ 0, 1 }), weapons = Set({ 4, 10, 15, 19 }) },
	SHAMAN = { armor = Set({ 0, 1, 2, 3, 6, 9 }), weapons = Set({ 0, 1, 4, 5, 10, 13, 15 }) },
	MAGE = { armor = Set({ 0, 1 }), weapons = Set({ 7, 10, 15, 19 }) },
	WARLOCK = { armor = Set({ 0, 1 }), weapons = Set({ 7, 10, 15, 19 }) },
	DRUID = { armor = Set({ 0, 1, 2, 8 }), weapons = Set({ 4, 5, 10, 13, 15 }) },
}
local ARMOR_AT_40 = { HUNTER = 3, SHAMAN = 3, WARRIOR = 4, PALADIN = 4 }
local RANGED_WEAPONS, WANDS = Set({ 2, 3, 16, 18 }), Set({ 19 })
-- Cloth, leather, mail, plate and shields: armor worth wearing for its armor alone.
local BODY_ARMOR = Set({ 1, 2, 3, 4, 6 })

local function CanWear(class, cap, itemClass, subclass)
	local can = CAN_WEAR[class]
	if itemClass == ARMOR then
		return can.armor[subclass] == true and not (ARMOR_AT_40[class] == subclass and cap < 40)
	end
	return itemClass == WEAPON and can.weapons[subclass] == true
end

------------------------------------------------------------------------
-- Slots
------------------------------------------------------------------------
-- Inventory type -> the slot it is shopped for.
local GROUP_OF = {
	[1] = "Head", [2] = "Neck", [3] = "Shoulder", [5] = "Chest", [20] = "Chest", [6] = "Waist", [7] = "Legs",
	[8] = "Feet", [9] = "Wrist", [10] = "Hands", [11] = "Finger", [12] = "Trinket", [16] = "Back",
	[13] = "Main hand", [21] = "Main hand", [17] = "Two-hand", [14] = "Off hand", [22] = "Off hand",
	[23] = "Off hand", [15] = "Ranged", [25] = "Ranged", [26] = "Ranged", [28] = "Ranged",
}
local GROUPS = {
	"Head", "Neck", "Shoulder", "Back", "Chest", "Wrist", "Hands", "Waist", "Legs", "Feet", "Finger", "Trinket",
	"Main hand", "Two-hand", "Off hand", "Ranged",
}
local GROUP_ORDER = {}
for index, group in ipairs(GROUPS) do
	GROUP_ORDER[group] = index
end
-- The character's equipment slots each is held against.
local SLOTS_OF = {
	Head = { 1 }, Neck = { 2 }, Shoulder = { 3 }, Back = { 15 }, Chest = { 5 }, Wrist = { 9 }, Hands = { 10 },
	Waist = { 6 }, Legs = { 7 }, Feet = { 8 }, Finger = { 11, 12 }, Trinket = { 13, 14 }, ["Main hand"] = { 16 },
	["Two-hand"] = { 16, 17 }, ["Off hand"] = { 17 }, Ranged = { 18 },
}

-- How many of each slot the best-only list keeps.
local function Keep(group)
	return (group == "Finger" or group == "Trinket") and 2 or 1
end
-- Weapons: besides the best of a slot, the fastest and the slowest of those whose damage per
-- second is at least this share of the slot's highest.
local NEAR_TOP_DPS = 0.85
local FAST, SLOW = "fast", "slow"

------------------------------------------------------------------------
-- Scoring
-- A rough worth of each stat point for each way of playing, in points of a main stat.
-- Weapon damage per second is worth `melee` points a point on a melee weapon, `ranged`
-- on a bow, gun, crossbow or thrown weapon, and `wand` on a wand.
------------------------------------------------------------------------
-- The name the game's stats go by: ITEM_MOD_STRENGTH_SHORT for STRENGTH; armor is its own.
function Twink.StatKey(name)
	return name == "ARMOR" and ARMOR_STAT or ("ITEM_MOD_%s_SHORT"):format(name)
end

local function Weights(list)
	local weights = {}
	for name, weight in pairs(list) do
		weights[Twink.StatKey(name)] = weight
	end
	return weights
end

local ROLES = {
	{ key = "strength", label = "Melee, strength", melee = 7, ranged = 1, wand = 0, weights = Weights({
		STRENGTH = 1, AGILITY = 0.9, STAMINA = 0.8, ATTACK_POWER = 0.5, MELEE_ATTACK_POWER = 0.5,
		CRIT_RATING = 10, CRIT_MELEE_RATING = 10, HIT_RATING = 10, HIT_MELEE_RATING = 10,
		HEALTH = 0.08, HEALTH_REGEN = 1, DODGE_RATING = 5, PARRY_RATING = 4, DEFENSE_SKILL_RATING = 0.5, ARMOR = 0.02 }) },
	{ key = "agility", label = "Melee, agility", melee = 7, ranged = 1, wand = 0, weights = Weights({
		AGILITY = 1.2, STRENGTH = 0.8, STAMINA = 0.8, ATTACK_POWER = 0.5, MELEE_ATTACK_POWER = 0.5,
		CRIT_RATING = 12, CRIT_MELEE_RATING = 12, HIT_RATING = 12, HIT_MELEE_RATING = 12,
		HEALTH = 0.08, HEALTH_REGEN = 1, DODGE_RATING = 5, ARMOR = 0.02 }) },
	{ key = "ranged", label = "Ranged", melee = 1, ranged = 10, wand = 0, weights = Weights({
		AGILITY = 1.2, STAMINA = 0.8, INTELLECT = 0.3, RANGED_ATTACK_POWER = 0.5, ATTACK_POWER = 0.4,
		CRIT_RATING = 12, CRIT_RANGED_RATING = 12, HIT_RATING = 12, HIT_RANGED_RATING = 12,
		HEALTH = 0.08, HEALTH_REGEN = 1, POWER_REGEN0 = 0.5, ARMOR = 0.02 }) },
	{ key = "caster", label = "Caster", melee = 0, ranged = 0, wand = 3, weights = Weights({
		INTELLECT = 0.6, SPIRIT = 0.2, STAMINA = 0.8, SPELL_DAMAGE_DONE = 1, SPELL_POWER = 1,
		FIRE_DAMAGE_DONE = 0.5, FROST_DAMAGE_DONE = 0.5, SHADOW_DAMAGE_DONE = 0.5, ARCANE_DAMAGE_DONE = 0.5,
		NATURE_DAMAGE_DONE = 0.5, HOLY_DAMAGE_DONE = 0.5, SPELL_HEALING_DONE = 0.1,
		CRIT_SPELL_RATING = 10, CRIT_RATING = 8, HIT_SPELL_RATING = 8, HIT_RATING = 4, SPELL_PENETRATION = 0.3,
		POWER_REGEN0 = 1, MANA_REGENERATION = 1, MANA = 0.03, HEALTH = 0.08, HEALTH_REGEN = 1, ARMOR = 0.01 }) },
	{ key = "healer", label = "Healer", melee = 0, ranged = 0, wand = 1, weights = Weights({
		INTELLECT = 0.7, SPIRIT = 0.4, STAMINA = 0.8, SPELL_HEALING_DONE = 0.6, SPELL_DAMAGE_DONE = 0.6,
		SPELL_POWER = 0.6, CRIT_SPELL_RATING = 8, CRIT_RATING = 6,
		POWER_REGEN0 = 1.5, MANA_REGENERATION = 1.5, MANA = 0.03, HEALTH = 0.08, HEALTH_REGEN = 1, ARMOR = 0.01 }) },
	{ key = "tank", label = "Tank", melee = 3, ranged = 0.5, wand = 0, weights = Weights({
		STAMINA = 1.2, AGILITY = 0.8, STRENGTH = 0.6, DEFENSE_SKILL_RATING = 1.5, DODGE_RATING = 15,
		PARRY_RATING = 12, BLOCK_RATING = 8, BLOCK_VALUE = 0.3, HIT_RATING = 6, ATTACK_POWER = 0.2,
		HEALTH = 0.12, HEALTH_REGEN = 1.5, ARMOR = 0.05 }) },
}
-- Any way of playing: an item is worth what the role it suits best makes of it.
local ANY = { key = "any", label = "Any", any = true }
local ROLE_BY_KEY = { [ANY.key] = ANY }
for _, role in ipairs(ROLES) do
	ROLE_BY_KEY[role.key] = role
end

-- The roles a role stands for: every one for Any (the class's own, once Twink:Role made
-- them), else itself.
function Twink.Roles(role)
	return role.roles or role.any and ROLES or { role }
end

-- The schools of magic each class casts in, by the classic spell books: a druid has no use
-- for fire damage. A class not here keeps every school.
local SCHOOLS = {
	DRUID = { "NATURE", "ARCANE" }, MAGE = { "FIRE", "FROST", "ARCANE" }, WARLOCK = { "SHADOW", "FIRE" },
	PRIEST = { "SHADOW", "HOLY" }, SHAMAN = { "NATURE", "FIRE", "FROST" }, PALADIN = { "HOLY" },
}
local ALL_SCHOOLS = { "FIRE", "FROST", "SHADOW", "ARCANE", "NATURE", "HOLY" }

-- A role as a class plays it: its weights without the schools the class does not cast in.
local forClass = {} -- class -> role key -> role
local function ForClass(role, class)
	local schools = SCHOOLS[class]
	if not schools then
		return role
	end
	forClass[class] = forClass[class] or {}
	local made = forClass[class][role.key]
	if made then
		return made
	end
	made = {}
	for key, value in pairs(role) do
		made[key] = value
	end
	made.weights = {}
	for stat, weight in pairs(role.weights) do
		made.weights[stat] = weight
	end
	local casts = {}
	for _, school in ipairs(schools) do
		casts[school] = true
	end
	for _, school in ipairs(ALL_SCHOOLS) do
		if not casts[school] then
			made.weights[Twink.StatKey(school .. "_DAMAGE_DONE")] = nil
		end
	end
	forClass[class][role.key] = made
	return made
end

local DEFAULT_ROLE = {
	WARRIOR = "strength", PALADIN = "strength", SHAMAN = "strength", ROGUE = "agility", DRUID = "agility",
	HUNTER = "ranged", PRIEST = "caster", MAGE = "caster", WARLOCK = "caster",
}

local function ScoreFor(stats, role, itemClass, subclass)
	local score, parts = 0, {}
	for stat, value in pairs(stats) do
		local weight = role.weights[stat]
		if stat == DPS and itemClass == WEAPON then
			weight = WANDS[subclass] and role.wand or RANGED_WEAPONS[subclass] and role.ranged or role.melee
		end
		if weight and weight > 0 and value ~= 0 then
			local points = value * weight
			score = score + points
			parts[#parts + 1] = { stat, value, points }
		end
	end
	table.sort(parts, function(a, b)
		return a[3] > b[3]
	end)
	return score, parts
end

-- An item's worth for a way of playing: the sum of its stats, weighted, and the stats with
-- what each added: { name, value, points }, the largest first. For Any, the best role's.
function Twink:Score(stats, role, itemClass, subclass)
	local best, bestParts
	for _, each in ipairs(Twink.Roles(role)) do
		local score, parts = ScoreFor(stats, each, itemClass, subclass)
		if not best or score > best then
			best, bestParts = score, parts
		end
	end
	return best, bestParts
end

------------------------------------------------------------------------
-- What the game says of an item
------------------------------------------------------------------------
local statsOf = {} -- key -> the game's stats of it, once loaded
local shownOf = {} -- key -> what its tooltip says: { req, speed }

-- An item's class and subclass, required level and inventory type: from the data, else from
-- the game. The fifth value is true while the game is still loading it.
local function InfoOf(itemID, link)
	local itemClass, subclass = Market:ItemClass(itemID)
	local req, inv = Market:ItemReq(itemID), Market:ItemSlot(itemID)
	if itemClass and req and inv then
		return itemClass, subclass, req, inv
	end
	local name, _, _, _, minLevel, _, _, _, _, _, _, gameClass, gameSubclass = C_Item.GetItemInfo(link or itemID)
	if not name then
		C_Item.RequestLoadItemDataByID(itemID)
		return itemClass, subclass, req, inv, true
	end
	return itemClass or gameClass, subclass or gameSubclass, req or minLevel,
		inv or C_Item.GetItemInventoryTypeByID(itemID)
end

-- Gear carries these as rating, and the weights are of a percent: the rating the game counts
-- as 1%, the same at every level in Forever's CombatRatings table (defense is 1 a skill).
local RATING_PER_PERCENT = {}
for name, rating in pairs({ CRIT_RATING = 14, CRIT_MELEE_RATING = 14, CRIT_RANGED_RATING = 14, CRIT_SPELL_RATING = 14,
	HIT_RATING = 10, HIT_MELEE_RATING = 10, HIT_RANGED_RATING = 10, HIT_SPELL_RATING = 10,
	DODGE_RATING = 12, PARRY_RATING = 15, BLOCK_RATING = 5 }) do
	RATING_PER_PERCENT[Twink.StatKey(name)] = rating
end

-- Whether a stat counts in percent: "1.5%" in a row's tooltip.
function Twink.IsPercent(stat)
	return RATING_PER_PERCENT[stat] ~= nil
end

-- What the game says an item adds, its ratings as the percent they give.
function Twink.ItemStats(link)
	local stats = {}
	for stat, value in pairs(C_Item.GetItemStats(link) or {}) do
		stats[stat] = RATING_PER_PERCENT[stat] and value / RATING_PER_PERCENT[stat] or value
	end
	return stats
end

-- The game's stats of an item, by its link; nil while the game loads it.
local function StatsOf(key, itemID, link)
	local stats = statsOf[key]
	if stats then
		return stats
	end
	link = link or select(2, C_Item.GetItemInfo(itemID))
	if not link then
		C_Item.RequestLoadItemDataByID(itemID)
		return nil
	end
	stats = Twink.ItemStats(link)
	statsOf[key] = stats
	return stats
end

-- What an item's tooltip says that the data may not: the level it requires, which Forever's
-- server sets on gear its item table leaves at 0 (engineers' goggles), and a weapon's speed.
-- At least `known`, the level from the data or the game's item info. nil while loading.
local function MinLevelPattern()
	local text = rawget(_G, "ITEM_MIN_LEVEL") or "Requires Level %d"
	return "^" .. text:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%d", "(%%d+)") .. "$"
end
-- "Requires Engineering (150)": the profession and its skill.
local function SkillPattern()
	local text = rawget(_G, "ITEM_MIN_SKILL") or "Requires %s (%d)"
	return "^" .. text:gsub("([%(%)%.%+%-%*%?%[%]%^%$])", "%%%1"):gsub("%%s", "(.+)"):gsub("%%d", "(%%d+)") .. "$"
end
local function SpeedPattern()
	return "^" .. (rawget(_G, "SPEED") or "Speed") .. "%s+(%d+[%.,]%d+)$"
end
local function ShownOf(key, itemID, link, known)
	local shown = shownOf[key]
	if shown then
		return shown
	end
	local name, _, _, _, minLevel = C_Item.GetItemInfo(link or itemID)
	if not name then
		C_Item.RequestLoadItemDataByID(itemID)
		return nil
	end
	shown = { req = math.max(known or 0, minLevel or 0) }
	local tooltips = rawget(_G, "C_TooltipInfo")
	local itemLink = link and link:match("item:[%-%d:]+")
	local data = tooltips and (itemLink and tooltips.GetHyperlink(itemLink) or tooltips.GetItemByID(itemID))
	local levelPattern, speedPattern, skillPattern = MinLevelPattern(), SpeedPattern(), SkillPattern()
	for _, line in ipairs(data and data.lines or {}) do
		local level = line.leftText and tonumber(line.leftText:match(levelPattern))
		if level then
			shown.req = math.max(shown.req, level)
		end
		local skill, rank = (line.leftText or ""):match(skillPattern)
		if skill and tonumber(rank) then
			shown.skill, shown.skillRank = skill, tonumber(rank)
		end
		local speed = line.rightText and line.rightText:match(speedPattern)
		if speed then
			shown.speed = tonumber((speed:gsub(",", ".")))
		end
	end
	shownOf[key] = shown
	return shown
end

-- The character played's professions: name -> skill.
local function Skills()
	local skills = {}
	local slots = { GetProfessions() }
	for slot = 1, select("#", GetProfessions()) do
		local index = slots[slot]
		if index then
			local name, _, rank = GetProfessionInfo(index)
			if name then
				skills[name] = rank or 0
			end
		end
	end
	return skills
end

-- What the character wears, slot -> { link, score, name }, scored for a way of playing.
local function Wearing(role)
	local wearing = {}
	for slot = 1, 18 do
		local link = GetInventoryItemLink("player", slot)
		if link then
			local itemID = tonumber(link:match("item:(%d+)"))
			local itemClass, subclass = InfoOf(itemID, link)
			local stats = Twink.ItemStats(link)
			wearing[slot] = { link = link, name = link:match("|h%[(.-)%]|h"), score = (Twink:Score(stats, role, itemClass, subclass)) }
		end
	end
	return wearing
end

-- What the slots a group is held against score now, the weakest first; a group of two
-- slots that are worn together (a two-hand weapon against main and off hand) sums them.
local function WornScores(group, wearing)
	local scores = {}
	for _, slot in ipairs(SLOTS_OF[group]) do
		scores[#scores + 1] = wearing[slot] and wearing[slot].score or 0
	end
	if group == "Two-hand" then
		return { scores[1] + scores[2] }
	end
	table.sort(scores)
	return scores
end

------------------------------------------------------------------------
-- The list
------------------------------------------------------------------------
-- The character's class, and the bracket a twink of its level plays in: 19, 29 and so on,
-- 19 for a character past them.
function Twink:Defaults()
	local _, class = UnitClass("player")
	local level = UnitLevel("player") or 1
	local cap = level >= 60 and 19 or math.max(19, math.ceil((level + 1) / 10) * 10 - 1)
	return CAN_WEAR[class] and class or "WARRIOR", cap
end

-- The filter the options make, the same on every page: view (GEAR, CONSUMABLES or ENCHANTS),
-- class, role, cap, from (the least level an item may need, 0 for any), kind (Consumables'),
-- slot (Enchants'), bestOnly, upgrades, professions, known (enchants the account's characters
-- know), search.
function Twink:Filter(search, view)
	local options = ns.db.options.twink
	local class, cap = self:Defaults()
	class = options.class or class
	return {
		view = view or GEAR, class = class, role = options.role or DEFAULT_ROLE[class], cap = options.cap or cap,
		from = options.from or 0, kind = options.kind, slot = options.enchantSlot,
		bestOnly = options.bestOnly, upgrades = options.upgrades, professions = options.professions,
		known = options.knownEnchants, search = search or "",
	}
end

-- The way of playing a filter is for, with its weights as the class plays it.
function Twink:Role(filter)
	local role = ROLE_BY_KEY[filter.role] or ROLES[1]
	if not SCHOOLS[filter.class] then
		return role
	elseif not role.any then
		return ForClass(role, filter.class)
	end
	local made = forClass[filter.class] and forClass[filter.class].any
	if not made then
		made = { key = ANY.key, label = ANY.label, any = true, roles = {} }
		for index, each in ipairs(ROLES) do
			made.roles[index] = ForClass(each, filter.class)
		end
		forClass[filter.class].any = made
	end
	return made
end

-- Whether the character played is the one shopped for: then what it wears counts.
function Twink:ShopsForPlayer(filter)
	return select(2, UnitClass("player")) == filter.class
end

-- What is for sale in the character's faction house that both pages would show: of an item
-- class in `classes` (and in `only`, by item id, when given), within the cap, that the
-- character's professions allow when asked and the search finds, each at its price there.
-- nil when the house has no prices; the second value is how many items the game is still
-- loading.
function Twink:Candidates(filter, classes, only)
	local homeKey = ns.Transfer:Houses()
	local home = homeKey and Market:HouseListings(homeKey)
	if not home then
		return nil, 0
	end
	local basis = ns.db.options.basis
	local found, loading = {}, 0
	local skills = filter.professions and Skills() or {}

	local function Consider(key, row)
		local itemID = Market:SplitKey(key)
		if only and not only[itemID] then
			return
		end
		local known = Market:ItemClass(itemID)
		if known and not classes[known] then
			return
		end
		local req = Market:ItemReq(itemID)
		if req and req > filter.cap then
			return
		end
		local link = Market:ListingLink(key)
		local itemClass, subclass, level, inv, waiting = InfoOf(itemID, link)
		if waiting then
			loading = loading + 1
			return
		end
		if not classes[itemClass] or (level or 0) > filter.cap then
			return
		end
		local shown = ShownOf(key, itemID, link, level)
		if not shown then
			loading = loading + 1
			return
		end
		if shown.req > filter.cap or shown.req < (filter.from or 0) then
			return
		end
		if filter.professions and shown.skill and (skills[shown.skill] or -1) < shown.skillRank then
			return
		end
		local name = Market:ListingName(key)
		if filter.search ~= "" and not name:lower():find(filter.search, 1, true) then
			return
		end
		found[#found + 1] = {
			key = key, item = itemID, link = link, name = name, req = shown.req, speed = shown.speed,
			itemClass = itemClass, subclass = subclass, inv = inv, price = row[basis] or row[1],
		}
	end
	for key, row in pairs(home) do
		Consider(key, row)
	end
	return found, loading
end

-- How much a gain is for its price: a gain per gold, nil for none or for nothing paid.
local function PerGold(gain, price)
	if gain > 0 and price > 0 then
		return gain / (price / COPPER_PER_GOLD)
	end
end

-- "3.7", "19", "1,200": power or an upgrade per gold.
function Twink.PerGoldLabel(value)
	if not value then
		return DASH
	end
	return value < 10 and ("%.1f"):format(value) or FormatLargeNumber(math.floor(value + 0.5))
end

-- The upgrades that add the most for their price (`value`, the upgrade per gold), each slot's
-- held against what is worn there as the best list holds them: the first against the weakest
-- worn, the next against the next. Of each slot, the best only when the filter asks, as many
-- as the best list keeps, the most first. Copies, as an entry here may hold another upgrade
-- than in the best list.
local function MostEfficient(entries, wearing, filter)
	local ranked = {}
	for _, entry in ipairs(entries) do
		local worn = wearing and WornScores(entry.group, wearing)[1] or 0
		local value = PerGold(entry.score - worn, entry.price)
		if value then
			ranked[#ranked + 1] = { entry = entry, value = value }
		end
	end
	table.sort(ranked, function(a, b)
		if a.value ~= b.value then
			return a.value > b.value
		end
		return a.entry.price < b.entry.price
	end)
	local kept, counts = {}, {}
	for _, each in ipairs(ranked) do
		local group = each.entry.group
		local count = (counts[group] or 0) + 1
		if not filter.bestOnly or count <= Keep(group) then
			local entry = {}
			for key, value in pairs(each.entry) do
				entry[key] = value
			end
			if wearing then
				local worn = WornScores(group, wearing)
				entry.worn = worn[math.min(count, #worn)]
			end
			entry.upgrade = entry.score - (entry.worn or 0)
			entry.value = PerGold(entry.upgrade, entry.price)
			if entry.value then
				counts[group] = count
				entry.pace, entry.rank = nil, GROUP_ORDER[group] * 10000 + count
				kept[#kept + 1] = entry
			end
		end
	end
	table.sort(kept, function(a, b)
		if a.value ~= b.value then
			return a.value > b.value
		end
		return a.price < b.price
	end)
	return kept
end

-- The gear for sale that passes the filter: what the class can wear with the level the cap
-- allows, by its score, its gain (`upgrade`) on what the character played wears, or on
-- nothing for another, and that gain per gold (`value`). nil when the house has no prices; the
-- second value is how many items the game is still loading, the third what the character
-- wears, when it counts, the fourth the upgrades that add the most for their price.
function Twink:List(filter)
	local found, loading = self:Candidates(filter, { [WEAPON] = true, [ARMOR] = true })
	if not found then
		return nil, 0
	end
	local role = self:Role(filter)
	local wearing = self:ShopsForPlayer(filter) and Wearing(role)
	local entries = {}
	for _, entry in ipairs(found) do
		entry.group = GROUP_OF[entry.inv]
		if entry.group and CanWear(filter.class, filter.cap, entry.itemClass, entry.subclass) then
			local stats = StatsOf(entry.key, entry.item, entry.link)
			if stats then
				entry.speed = entry.itemClass == WEAPON and entry.speed or nil
				entry.score, entry.parts = self:Score(stats, role, entry.itemClass, entry.subclass)
				entry.dps = entry.itemClass == WEAPON and stats[DPS] or nil
				-- Gear of no quality worth the role still counts when it is armor: a white helm
				-- can be the best a low cap allows, though the game may not count its armor.
				if entry.score > 0 or (entry.itemClass == ARMOR and BODY_ARMOR[entry.subclass]) then
					entries[#entries + 1] = entry
				end
			else
				loading = loading + 1
			end
		end
	end

	-- The best of each slot: the highest score; the cheaper of two that tie.
	table.sort(entries, function(a, b)
		if a.score ~= b.score then
			return a.score > b.score
		end
		return a.price < b.price
	end)
	-- Each weapon slot's fastest and slowest of those near its highest damage per second.
	local topDps, paces = {}, {}
	for _, entry in ipairs(entries) do
		if entry.speed and entry.dps then
			topDps[entry.group] = math.max(topDps[entry.group] or 0, entry.dps)
		end
	end
	for _, entry in ipairs(entries) do
		if entry.speed and entry.dps and entry.dps >= topDps[entry.group] * NEAR_TOP_DPS then
			local pace = paces[entry.group] or {}
			paces[entry.group] = pace
			if not pace.fast or entry.speed < pace.fast.speed then
				pace.fast = entry
			end
			if not pace.slow or entry.speed > pace.slow.speed then
				pace.slow = entry
			end
		end
	end
	for _, pace in pairs(paces) do
		if pace.fast.speed < pace.slow.speed then
			pace.fast.pace, pace.slow.pace = FAST, SLOW
		end
	end
	local kept, counts = {}, {}
	for _, entry in ipairs(entries) do
		local count = (counts[entry.group] or 0) + 1
		counts[entry.group] = count
		-- The best is held against the weakest of what is worn, the next against the next;
		-- shopping for another character, against nothing.
		if wearing then
			local worn = WornScores(entry.group, wearing)
			entry.worn = worn[math.min(count, #worn)]
		end
		entry.upgrade = entry.score - (entry.worn or 0)
		entry.value = PerGold(entry.upgrade, entry.price)
		if (not filter.bestOnly or count <= Keep(entry.group) or entry.pace) and (not filter.upgrades or entry.upgrade > 0) then
			-- Slots in the order of the character pane, the best of each first.
			entry.rank = GROUP_ORDER[entry.group] * 10000 + count
			kept[#kept + 1] = entry
		end
	end
	return kept, loading, wearing, MostEfficient(entries, wearing, filter)
end

------------------------------------------------------------------------
-- The page
------------------------------------------------------------------------
local page, capBox, fromBox
local view = GEAR -- the page shown: GEAR, CONSUMABLES or ENCHANTS
local pages = {} -- view -> { holder, lists }: each page's best and most efficient
local search = ""
local shown = {} -- the rows on the page

local function HomeLabel()
	return ns.FACTION_LABEL[ns.home.faction]
end
Twink.HomeLabel = HomeLabel

-- A Gear list's columns, its kind over the names: "Best upgrade" or "Most efficient".
local function Columns(label)
	return {
		{ key = "rank", label = "Slot", width = 76,
			tip = "Gear slot. Fast and slow: the quickest and slowest weapon near the slot's top damage per second." },
		{ key = "name", label = label, width = 140, left = true },
		{ key = "speed", label = "Speed", width = 40, tip = "Seconds between a weapon's swings." },
		{ key = "upgrade", label = "Gain", width = 40,
			tip = "Its stats weighted for the role, over what you wear there. Point at a row for the sum." },
		{ key = "value", label = "Per 1g", width = 46, tip = "Gain per gold of its price." },
		{ key = "price", label = "Price", width = 50, tip = function()
			return ("Price in %s."):format(HomeLabel())
		end },
	}
end

function Twink.Points(value)
	return value and ("%d"):format(value + (value < 0 and -0.5 or 0.5)) or DASH
end
local Points = Twink.Points

local function Signed(value)
	if not value then
		return DASH
	end
	local color = value > 0 and GREEN_FONT_COLOR or value < 0 and RED_FONT_COLOR
	local text = (value > 0 and "+" or "") .. Points(value)
	return color and color:WrapTextInColorCode(text) or text
end

local function FillRow(cells, entry)
	cells[1]:SetText(entry.pace and ("%s, %s"):format(entry.group, entry.pace) or entry.group)
	cells[2]:SetText(W.ColoredItemName(entry.item, entry.name))
	cells[3]:SetText(entry.speed and ("%.2f"):format(entry.speed) or DASH)
	cells[4]:SetText(Signed(entry.upgrade))
	cells[5]:SetText(Twink.PerGoldLabel(entry.value))
	cells[6]:SetText(ShortMoney(entry.price))
end

-- "Strength", from the game's own name for a stat: a global string it may not have.
function Twink.StatName(stat)
	return rawget(_G, stat) or stat
end

local function ShowTooltip(row, entry)
	UI.ShowItemTooltip(row, entry.link or entry.item)
	if entry.parts then
		GameTooltip_AddBlankLineToTooltip(GameTooltip)
		local parts = {}
		for _, part in ipairs(entry.parts) do
			local amount = Twink.IsPercent(part[1]) and ("%.1f%%"):format(part[2]) or ("%g"):format(part[2])
			parts[#parts + 1] = ("%s %s: %s"):format(Twink.StatName(part[1]), amount, Points(part[3]))
		end
		GameTooltip_AddHighlightLine(GameTooltip, ("Score %s: %s"):format(Points(entry.score), table.concat(parts, ", ")), true)
		if entry.worn then
			GameTooltip_AddHighlightLine(GameTooltip, ("Worn there: %s"):format(Points(entry.worn)))
		end
	end
	GameTooltip:Show()
end

-- The rows shown, as the shopping list takes them.
local function Wanted()
	local wanted = {}
	for _, entry in ipairs(shown) do
		wanted[#wanted + 1] = { entry.name }
	end
	return wanted
end

local function BuildClassMenu(_, root)
	local options = ns.db.options.twink
	for _, class in ipairs(CLASSES) do
		root:CreateRadio(CLASS_LABEL[class], function()
			return Twink:Filter().class == class
		end, function()
			options.class, options.role = class, nil
			UI:Refresh(true)
		end)
	end
	root:CreateDivider()
	root:CreateTitle("Role")
	local roles = { ANY }
	for _, role in ipairs(ROLES) do
		roles[#roles + 1] = role
	end
	for _, role in ipairs(roles) do
		root:CreateRadio(role.label, function()
			return Twink:Filter().role == role.key
		end, function()
			options.role = role.key
			UI:Refresh(true)
		end)
	end
end

-- Options: the same for both pages, but for upgrades, which only gear has.
local function BuildOptionsMenu(_, root)
	local options = ns.db.options.twink
	UI.AddPriceOptions(root, "Buy price")
	root:CreateDivider()
	root:CreateTitle("Show")
	local switches = {}
	if view == ENCHANTS then
		switches[#switches + 1] = { "Only what your characters know", "knownEnchants" }
	else
		switches[#switches + 1] = { "Only the best of each", "bestOnly" }
		if view == GEAR then
			switches[#switches + 1] = { "Only upgrades on what you wear", "upgrades" }
		end
		switches[#switches + 1] = { "Only what your professions allow", "professions" }
	end
	for _, option in ipairs(switches) do
		root:CreateCheckbox(option[1], function()
			return options[option[2]]
		end, function()
			options[option[2]] = not options[option[2]]
			UI:Refresh(true)
		end)
	end
	root:CreateDivider()
	W.AddColumnsMenu(root, pages[view] and pages[view].lists[1])
end

-- A list of a page, in the page's frame (holder), filling an inset of it.
local function CreatePageList(holder, inset, config)
	local list
	list = W.CreateList({
		parent = holder, inset = inset, columns = config.columns, sortKey = config.sortKey, width = config.width,
		hidden = config.hidden, follow = true, onColumns = config.onColumns,
		item = function(entry)
			return entry.item
		end,
		link = function(entry)
			return entry.link
		end,
		icon = config.icon,
		chatLink = config.chatLink,
		fill = config.fill,
		tooltip = config.tooltip,
		shop = config.shop or function(entry)
			return { { entry.name } }
		end,
		onSort = function()
			if config.onSort then
				config.onSort(list)
			end
			UI:Refresh(true)
		end,
	})
	list.descending = config.descending
	return list
end

-- A page's frame, which shows only while the page does.
local function CreateHolder()
	local holder = CreateFrame("Frame", nil, page)
	holder:SetAllPoints()
	return holder
end

-- Each inset's top left and bottom right, as points of the page's area and offsets from them:
-- two side by side.
local HALVES = {
	{ { "TOPLEFT", 0, 0 }, { "BOTTOM", -2, 0 } }, { { "TOP", 2, 0 }, { "BOTTOMRIGHT", 0, 0 } },
}
-- One, the page's width.
local WHOLE = { { { "TOPLEFT", 0, 0 }, { "BOTTOMRIGHT", 0, 0 } } }

-- A page of lists, each in an inset of its own at `corners`, made from `configs`: a column
-- switched on one is on all.
local function BuildPanes(frame, corners, configs)
	local holder = CreateHolder()
	local area = CreateFrame("Frame", nil, holder)
	area:SetPoint("TOPLEFT", frame.Inset, "TOPLEFT")
	area:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, STATUS_HEIGHT)
	-- A share of the window's inset, less the gaps between, the scroll bar and the margins.
	local width = math.floor((UI.LIST_WIDTH + W.SCROLLBAR_SPACE + 4) / #corners) - W.SCROLLBAR_SPACE - 8
	local lists = {}
	local function Each(apply)
		for _, list in ipairs(lists) do
			apply(list)
		end
	end
	for index, config in ipairs(configs) do
		local inset = CreateFrame("Frame", nil, holder, "InsetFrameTemplate")
		local topLeft, bottomRight = corners[index][1], corners[index][2]
		inset:SetPoint("TOPLEFT", area, topLeft[1], topLeft[2], topLeft[3])
		inset:SetPoint("BOTTOMRIGHT", area, bottomRight[1], bottomRight[2], bottomRight[3])
		config.width = width
		config.onColumns = function()
			Each(function(list)
				list:ApplyColumns()
			end)
		end
		lists[index] = CreatePageList(holder, inset, config)
	end
	return { holder = holder, lists = lists }
end

-- The Gear page: the best of each slot on the left, by slot; on the right the upgrades that
-- add the most for their price, the most first. Each sorts on its own.
local function BuildGear(frame)
	local function Hidden()
		return ns.db.options.hiddenTwinkColumns
	end
	pages[GEAR] = BuildPanes(frame, HALVES, {
		{ columns = Columns("Best upgrade"), sortKey = "rank", descending = false, fill = FillRow,
			tooltip = ShowTooltip, hidden = Hidden },
		{ columns = Columns("Most efficient"), sortKey = "value", descending = true, fill = FillRow,
			tooltip = ShowTooltip, hidden = Hidden },
	})
end

-- The Consumables page: one list, the most power for its price first, of every kind or one,
-- as the dropdown before Options (`options`) chooses.
local function BuildConsumables(frame, options)
	local Consumables = ns.Consumables
	pages[CONSUMABLES] = BuildPanes(frame, WHOLE, {
		{ columns = Consumables.COLUMNS, sortKey = "value", descending = true, fill = Consumables.FillRow,
			tooltip = Consumables.ShowTooltip, hidden = function()
				return ns.db.options.hiddenConsumableColumns
			end },
	})
	local kinds = CreateFrame("DropdownButton", nil, pages[CONSUMABLES].holder, "WowStyle1DropdownTemplate")
	kinds:SetWidth(100)
	kinds:SetPoint("RIGHT", options, "LEFT", -10, 0)
	kinds:SetupMenu(function(_, root)
		local options = ns.db.options.twink
		root:CreateRadio("All kinds", function()
			return options.kind == nil
		end, function()
			options.kind = nil
			UI:Refresh(true)
		end)
		for _, kind in ipairs(Consumables.KINDS) do
			root:CreateRadio(kind, function()
				return options.kind == kind
			end, function()
				options.kind = kind
				UI:Refresh(true)
			end)
		end
	end)
end

-- The Enchants page: every enchant, the most power first, of every slot or one, as the
-- dropdown before Options (`options`) chooses.
local function BuildEnchants(frame, options)
	local Enchants = ns.Enchants
	pages[ENCHANTS] = BuildPanes(frame, WHOLE, {
		{ columns = Enchants.COLUMNS, sortKey = "power", descending = true, fill = Enchants.FillRow,
			tooltip = Enchants.ShowTooltip, icon = Enchants.Icon, shop = Enchants.Shop, chatLink = Enchants.ChatLink,
			hidden = function()
				return ns.db.options.hiddenEnchantColumns
			end },
	})
	local slots = CreateFrame("DropdownButton", nil, pages[ENCHANTS].holder, "WowStyle1DropdownTemplate")
	slots:SetWidth(100)
	slots:SetPoint("RIGHT", options, "LEFT", -10, 0)
	slots:SetupMenu(function(_, root)
		local options = ns.db.options.twink
		root:CreateRadio("All slots", function()
			return options.enchantSlot == nil
		end, function()
			options.enchantSlot = nil
			UI:Refresh(true)
		end)
		for _, slot in ipairs(Enchants:Slots()) do
			root:CreateRadio(slot, function()
				return options.enchantSlot == slot
			end, function()
				options.enchantSlot = slot
				UI:Refresh(true)
			end)
		end
	end)
end

local function Build(frame)
	page = CreateFrame("Frame", nil, frame)
	page:SetAllPoints()

	local classDropdown = CreateFrame("DropdownButton", nil, page, "WowStyle1DropdownTemplate")
	-- The row ends before the Gear, Consumables and Enchants tabs, which start 455 from the left.
	classDropdown:SetWidth(130)
	classDropdown:SetPoint("TOPLEFT", 70, -30)
	classDropdown:SetupMenu(BuildClassMenu)

	local capLabel = page:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	capLabel:SetPoint("LEFT", classDropdown, "RIGHT", 8, 0)
	capLabel:SetText("Level")
	-- The least level an item may need, to leave out what a lower character would use;
	-- empty for any.
	fromBox = CreateFrame("EditBox", nil, page, "InputBoxTemplate")
	fromBox:SetSize(28, 20)
	fromBox:SetPoint("LEFT", capLabel, "RIGHT", 8, 0)
	fromBox:SetAutoFocus(false)
	fromBox:SetNumeric(true)
	fromBox:SetMaxLetters(2)
	fromBox:SetScript("OnEnterPressed", function(self)
		self:ClearFocus()
	end)
	fromBox:SetScript("OnTextChanged", function(self, userInput)
		if not userInput then
			return
		end
		local from = tonumber(self:GetText())
		ns.db.options.twink.from = from and from >= 1 and math.min(from, 60) or nil
		UI:Refresh(true)
	end)
	fromBox:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip_SetTitle(GameTooltip, "From level")
		GameTooltip_AddNormalLine(GameTooltip, "Leaves out what needs a lower level. Empty: any.", true)
		GameTooltip:Show()
	end)
	fromBox:SetScript("OnLeave", GameTooltip_Hide)
	local toLabel = page:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	toLabel:SetPoint("LEFT", fromBox, "RIGHT", 4, 0)
	toLabel:SetText("to")
	capBox = CreateFrame("EditBox", nil, page, "InputBoxTemplate")
	capBox:SetSize(28, 20)
	capBox:SetPoint("LEFT", toLabel, "RIGHT", 8, 0)
	capBox:SetAutoFocus(false)
	capBox:SetNumeric(true)
	capBox:SetMaxLetters(2)
	capBox:SetScript("OnEnterPressed", function(self)
		self:ClearFocus()
	end)
	-- The list follows the level as it is typed; an empty box goes back to the bracket.
	capBox:SetScript("OnTextChanged", function(self, userInput)
		if not userInput then
			return
		end
		local cap = tonumber(self:GetText())
		ns.db.options.twink.cap = cap and cap >= 1 and math.min(cap, 60) or nil
		UI:Refresh(true)
	end)
	capBox:SetScript("OnEditFocusLost", function(self)
		self:SetText(tostring(Twink:Filter().cap))
	end)

	local searchBox = CreateFrame("EditBox", nil, page, "SearchBoxTemplate")
	searchBox:SetSize(100, 20)
	searchBox:SetPoint("LEFT", capBox, "RIGHT", 12, 0)
	searchBox:HookScript("OnTextChanged", function(self)
		local text = self:GetText():lower()
		if text ~= search then
			search = text
			UI:Refresh(true)
		end
	end)

	local options = CreateFrame("DropdownButton", nil, page, "WowStyle1FilterDropdownTemplate")
	options:SetText("Options")
	options:SetPoint("TOPRIGHT", -12, -32)
	options:SetupMenu(BuildOptionsMenu)

	BuildGear(frame)
	-- The Gear page's alone: a consumable is bought one at a time, by right-click.
	local shop = CreateFrame("Button", nil, pages[GEAR].holder, "UIPanelButtonTemplate")
	shop:SetText("Shopping list")
	shop:SetSize(100, 22)
	shop:SetPoint("RIGHT", options, "LEFT", -10, 0)
	shop:SetScript("OnClick", function()
		W.Shop(Wanted())
	end)
	BuildConsumables(frame, options)
	BuildEnchants(frame, options)
end

-- Shows or hides the tab inside the window on one of its pages, `which`: GEAR, CONSUMABLES
-- or ENCHANTS. Builds it the first time it is shown.
function Twink:SetShown(isShown, frame, which)
	if isShown and not page then
		Build(frame)
	end
	if isShown then
		view = which or GEAR
	end
	if page then
		for each, shownPage in pairs(pages) do
			shownPage.holder:SetShown(each == view)
		end
		page:SetShown(isShown)
	end
end

local function Message(entries, loading)
	if not ns.Holdings:House() then
		return "No faction yet, so no auction house."
	elseif not entries then
		return ("No prices for %s · %s yet.\n/reload, wait two minutes, then /reload again.")
			:format(ns.RealmsLabel(), ns.FACTION_LABEL[ns.home.faction])
	elseif #entries == 0 and loading > 0 then
		return ("Reading %d items from the game..."):format(loading)
	elseif #entries == 0 and view == CONSUMABLES and not ns.Consumables:Known() then
		return "This copy has no consumables' effects.\nUpdate Tradewinds."
	elseif #entries == 0 and view == ENCHANTS and not ns.Enchants:Known() then
		return "This copy has no enchants.\nUpdate Tradewinds."
	elseif #entries == 0 then
		return "Nothing matches.\nClear the search or loosen Options."
	end
end

-- What the rows shown cost together, an item in two rows (a consumable under two stats) once.
function Twink:Total(entries)
	local total, counted = 0, {}
	for _, entry in ipairs(entries or {}) do
		if not counted[entry.key] then
			counted[entry.key] = true
			total = total + entry.price
		end
	end
	return total
end

-- The status line: for whom, and what the rows cost: each list's, as either is a way to spend.
local function UpdateStatus(filter, tables, loading, wearing)
	local homeKey = ns.Transfer:Houses()
	local home = homeKey and Market:House(homeKey)
	if not home then
		UI.SetStatus(ns.RealmsLabel())
		return
	end
	local role = Twink:Role(filter)
	-- What buying the Gear page's lists costs; one of each consumable sums to nothing useful.
	local cost = view == GEAR and ("Best upgrades %s   |   Most efficient %s   |   "):format(
		Money(Twink:Total(tables[1])), Money(Twink:Total(tables[2]))) or ""
	local levels = filter.from > 0 and ("%d-%d"):format(filter.from, filter.cap) or tostring(filter.cap)
	UI.SetStatus(("%s · %s   |   Level %s %s, %s%s   |   %s%s%s"):format(
		ns.RealmsLabel(), HomeLabel(), levels, CLASS_LABEL[filter.class], role.any and "any role" or role.label:lower(),
		wearing and ", against what you wear" or "", cost, UI.PricesAge(home),
		loading > 0 and ("   |   Reading %d items"):format(loading) or ""))
end

-- Recompute the page shown. Returns true while the game is still loading items it needs:
-- the window then redraws when they arrive.
function Twink:Refresh(resetScroll)
	local filter = self:Filter(search, view)
	if capBox and not capBox:HasFocus() then
		capBox:SetText(tostring(filter.cap))
	end
	if fromBox and not fromBox:HasFocus() then
		fromBox:SetText(filter.from > 0 and tostring(filter.from) or "")
	end
	-- Each list's rows: the page's best and most efficient.
	local entries, loading, wearing, efficient
	if view == CONSUMABLES then
		entries, loading = ns.Consumables:List(filter)
	elseif view == ENCHANTS then
		entries, loading = ns.Enchants:List(filter)
	else
		entries, loading, wearing, efficient = self:List(filter)
	end
	local tables = { entries or {}, efficient or {} }
	local message = Message(entries, loading)
	-- What the page shows, each item once though both Gear lists have it.
	shown = {}
	local seen = {}
	for index, list in ipairs(pages[view].lists) do
		local rows = tables[index]
		Market:Sort(rows, list.sortKey, list.descending)
		list:SetEntries(rows, resetScroll)
		for _, entry in ipairs(rows) do
			if not seen[entry.key] then
				seen[entry.key] = true
				shown[#shown + 1] = entry
			end
		end
		-- What is wrong with the whole page, over its first list; a list with none says so.
		list:SetMessage(index == 1 and message or not message and #rows == 0 and "None." or nil)
	end
	UpdateStatus(filter, tables, loading, wearing)
	return loading > 0
end
