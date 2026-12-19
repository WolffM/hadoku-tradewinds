-- The Power-up tab's Consumables page: what is for sale that makes a character stronger, in
-- one list, what gives the most for its price first. Each is of a kind: food, what enchants gear, and the rest by how long it lasts,
-- elixirs half an hour or more and potions less. The stats each adds are the game's own
-- (Sources.lua, from its spell tables), and its power those stats weighted for the role as
-- the Gear page weighs gear's; per gold it counts an hour of what lasts, and one use of the
-- rest. What only restores health or mana adds no power and is not listed. The row at the
-- top, Options and the status line are the Gear page's.
local _, ns = ...
local W, UI, Twink, Market = ns.Widgets, ns.UI, ns.Twink, ns.Market
local DASH, ShortMoney = W.DASH, W.ShortMoney

local Consumables = {}
ns.Consumables = Consumables

local CONSUMABLE = 0
local COPPER_PER_GOLD = 10000
-- item -> { stats = { STRENGTH = 25, ... }, lasts = seconds, none for an enchant that stays,
-- eat = true for food and drink, enchant = true for what enchants gear }.
local effects = Tradewinds_Sources and Tradewinds_Sources.consumables or {}

-- The kinds.
local FOOD, ENHANCEMENT, ELIXIR, POTION = "Food", "Enhancement", "Elixir", "Potion"
-- The game's item subclasses of food and drink, and of item enhancements.
local FOOD_SUBCLASS, ENHANCEMENT_SUBCLASS = 5, 6
-- What lasts this long or more is an elixir, the rest a potion.
local ELIXIR_SECONDS = 1800
-- How many of each kind the best-only list keeps, no two of them adding the same stats.
local KEEP = 6
-- A weapon enchant adds damage a swing: counted as damage a second on a weapon this slow, a
-- guess, at the role's weight for a melee or a ranged weapon's damage a second.
local SWING_SECONDS = 2.5
-- What lasts this long or more is worth its price by the hour; the rest a use at a time.
local HOURLY = 600
-- An enchant that stays: last of all when sorted by how long it lasts.
local PERMANENT = math.huge
local PERCENT = { CRIT_RATING = true, CRIT_MELEE_RATING = true, CRIT_SPELL_RATING = true, HIT_RATING = true,
	HIT_SPELL_RATING = true }
-- Names for what the game has no stat of.
local LABEL = { DAMAGE = "Weapon damage", RANGED_DAMAGE = "Ranged damage" }
-- A stat's three letters in the list's Stat column.
local SHORT = {
	STRENGTH = "STR", AGILITY = "AGI", STAMINA = "STA", INTELLECT = "INT", SPIRIT = "SPI", ARMOR = "ARM",
	ATTACK_POWER = "AP", MELEE_ATTACK_POWER = "AP", RANGED_ATTACK_POWER = "RAP", DAMAGE = "DMG",
	RANGED_DAMAGE = "RDM", SPELL_DAMAGE_DONE = "SPD", SPELL_POWER = "SPD", SPELL_HEALING_DONE = "HEA",
	FIRE_DAMAGE_DONE = "FIR", FROST_DAMAGE_DONE = "FRO", SHADOW_DAMAGE_DONE = "SHA", ARCANE_DAMAGE_DONE = "ARC",
	NATURE_DAMAGE_DONE = "NAT", HOLY_DAMAGE_DONE = "HOL", CRIT_RATING = "CRT", CRIT_MELEE_RATING = "CRT",
	CRIT_RANGED_RATING = "CRT", CRIT_SPELL_RATING = "SCR", HIT_RATING = "HIT", HIT_MELEE_RATING = "HIT",
	HIT_RANGED_RATING = "HIT", HIT_SPELL_RATING = "SHT", HEALTH = "HP", HEALTH_REGEN = "HP5", MANA = "MP",
	MANA_REGENERATION = "MP5", POWER_REGEN0 = "MP5", DEFENSE_SKILL_RATING = "DEF", DODGE_RATING = "DOD",
	PARRY_RATING = "PAR", BLOCK_RATING = "BLK", BLOCK_VALUE = "BLV", SPELL_PENETRATION = "PEN",
}
-- What only keeps a character standing: worth buying for a tank alone. Every role's gear
-- weights count a little armor and health, which put cheap elixirs of armor at the top of a
-- caster's list (the user, 2026-12-18: "druid caster doesn't need armor potions").
local SURVIVAL = { ARMOR = true, HEALTH = true, HEALTH_REGEN = true, DEFENSE_SKILL_RATING = true,
	DODGE_RATING = true, PARRY_RATING = true, BLOCK_RATING = true, BLOCK_VALUE = true }
local TANK = "tank"

-- Whether the data carries any effects: a copy without them lists nothing.
function Consumables:Known()
	return next(effects) ~= nil
end

local function Label(stat)
	return LABEL[stat] or Twink.StatName(Twink.StatKey(stat))
end

local function PowerFor(effect, role)
	local power, parts = 0, {}
	for stat, amount in pairs(effect.stats) do
		local weight = stat == "DAMAGE" and role.melee / SWING_SECONDS
			or stat == "RANGED_DAMAGE" and role.ranged / SWING_SECONDS
			or (role.key == TANK or not SURVIVAL[stat]) and role.weights[Twink.StatKey(stat)]
		if weight and weight > 0 then
			power = power + amount * weight
			parts[#parts + 1] = { stat, amount, amount * weight }
		end
	end
	table.sort(parts, function(a, b)
		return a[3] > b[3]
	end)
	return power, parts
end

-- What a consumable is worth for a way of playing, and what each part added:
-- { name, amount, points }, the largest first; what keeps one standing counts for a tank
-- only. For Any, the best role's.
function Consumables:Power(effect, role)
	local best, bestParts
	for _, each in ipairs(Twink.Roles(role)) do
		local power, parts = PowerFor(effect, each)
		if not best or power > best then
			best, bestParts = power, parts
		end
	end
	return best, bestParts
end

-- The stats a power comes from, by name: "STAMINA STRENGTH".
function Consumables.StatsOf(parts)
	local names = {}
	for index, part in ipairs(parts) do
		names[index] = part[1]
	end
	table.sort(names)
	return table.concat(names, " ")
end

-- Which of the page's lists a consumable is in.
function Consumables.Group(subclass, effect)
	if subclass == FOOD_SUBCLASS or effect.eat then
		return FOOD
	elseif subclass == ENHANCEMENT_SUBCLASS or effect.enchant or not effect.lasts then
		return ENHANCEMENT
	end
	return effect.lasts >= ELIXIR_SECONDS and ELIXIR or POTION
end

-- What it gives, the most first: "+25 Agility, +2% Critical Strike".
function Consumables.Describe(effect)
	local stats, texts = {}, {}
	for stat in pairs(effect.stats) do
		stats[#stats + 1] = stat
	end
	table.sort(stats, function(a, b)
		local x, y = effect.stats[a], effect.stats[b]
		if x ~= y then
			return x > y
		end
		return a < b
	end)
	for _, stat in ipairs(stats) do
		texts[#texts + 1] = ("+%d%s %s"):format(effect.stats[stat], PERCENT[stat] and "%" or "", Label(stat))
	end
	return table.concat(texts, ", ")
end

-- Power per gold: for an hour of what lasts HOURLY or more, else for one use.
function Consumables.Value(power, lasts, price)
	local value = power / (price / COPPER_PER_GOLD)
	if lasts >= HOURLY and lasts ~= PERMANENT then
		value = value * lasts / 3600
	end
	return value
end

-- The Stat column: the stats that add the most of its power, the most first, at most two:
-- "INT/SPI".
function Consumables.ShortStats(parts)
	local names = {}
	for index = 1, math.min(2, #parts) do
		local stat = parts[index][1]
		names[index] = SHORT[stat] or Label(stat):sub(1, 3):upper()
	end
	return table.concat(names, "/")
end

-- What is for sale that passes the filter and adds to the role's power, the most power per
-- gold first. Each row has its kind (`group`), power, what it gives (`effect`) and from which
-- stats (`stats`, the Stat column), how long it lasts (PERMANENT for an enchant that stays),
-- power per gold (`value`) and its price against its usual one (`vsUsual`). The best-only
-- list keeps the best values of each kind, the best only of those whose power is the same
-- stats (two potions of Strength alone).
-- nil when the house has no prices; the second value is how many items the game is still
-- loading.
function Consumables:List(filter)
	local found, loading = Twink:Candidates(filter, { [CONSUMABLE] = true }, effects)
	if not found then
		return nil, 0
	end
	local role = Twink:Role(filter)
	local homeKey = ns.Transfer:Houses()
	local entries = {}
	for _, entry in ipairs(found) do
		local effect = effects[entry.item]
		entry.power, entry.parts = self:Power(effect, role)
		if entry.power > 0 and entry.price > 0 then
			entry.group = self.Group(entry.subclass, effect)
			entry.effect = self.Describe(effect)
			entry.stats = self.ShortStats(entry.parts)
			entry.lasts = effect.lasts or PERMANENT
			entry.value = self.Value(entry.power, entry.lasts, entry.price)
			local usual = Market:UsualIn(homeKey, entry.key)
			entry.vsUsual = usual and usual > 0 and entry.price / usual - 1 or nil
			entries[#entries + 1] = entry
		end
	end
	table.sort(entries, function(a, b)
		if a.value ~= b.value then
			return a.value > b.value
		end
		return a.price < b.price
	end)
	if not filter.bestOnly then
		return entries, loading
	end
	local kept, counts, had = {}, {}, {}
	for _, entry in ipairs(entries) do
		local count = (counts[entry.group] or 0) + 1
		local same = entry.group .. ":" .. Consumables.StatsOf(entry.parts)
		if count <= KEEP and not had[same] then
			counts[entry.group], had[same] = count, true
			kept[#kept + 1] = entry
		end
	end
	return kept, loading
end

------------------------------------------------------------------------
-- The list
------------------------------------------------------------------------
Consumables.COLUMNS = {
	{ key = "stats", label = "Stat", width = 56, tip = "The stats it adds most. Point at a row for all." },
	{ key = "name", label = "Consumable", width = 220, left = true },
	{ key = "power", label = "Power", width = 44, tip = "Stats weighted for the role. Point at a row for the sum." },
	{ key = "value", label = "Per 1g", width = 46,
		tip = "Power per gold: an hour of it if it lasts 10 minutes or more, else one use." },
	{ key = "price", label = "Price", width = 48, tip = function()
		return ("Price in %s."):format(Twink.HomeLabel())
	end },
	{ key = "vsUsual", label = "Usual", width = 44, tip = "Price against its usual. Green: cheap today." },
}

-- "30m", "1h", "20s".
function Consumables.LastsLabel(lasts)
	if lasts == PERMANENT then
		return "Perm."
	elseif lasts < 60 then
		return ("%ds"):format(lasts)
	elseif lasts < 3600 then
		return ("%dm"):format(math.floor(lasts / 60 + 0.5))
	end
	return ("%gh"):format(math.floor(lasts / 360 + 0.5) / 10)
end

function Consumables.FillRow(cells, entry)
	cells[1]:SetText(entry.stats)
	cells[2]:SetText(W.ColoredItemName(entry.item, entry.name))
	cells[3]:SetText(Twink.Points(entry.power))
	cells[4]:SetText(Twink.PerGoldLabel(entry.value))
	cells[5]:SetText(ShortMoney(entry.price))
	cells[6]:SetText(entry.vsUsual and W.SignedPercent(entry.vsUsual, true) or DASH)
end

function Consumables.ShowTooltip(row, entry)
	UI.ShowItemTooltip(row, entry.link or entry.item)
	GameTooltip_AddBlankLineToTooltip(GameTooltip)
	local parts = {}
	for _, part in ipairs(entry.parts) do
		parts[#parts + 1] = ("%s %s: %s"):format(Label(part[1]), ("%g"):format(part[2]), Twink.Points(part[3]))
	end
	GameTooltip_AddHighlightLine(GameTooltip, ("Power %s: %s"):format(Twink.Points(entry.power), table.concat(parts, ", ")),
		true)
	GameTooltip_AddHighlightLine(GameTooltip, ("%s: %s, lasts %s"):format(entry.group, entry.effect,
		Consumables.LastsLabel(entry.lasts)), true)
	GameTooltip:Show()
end
