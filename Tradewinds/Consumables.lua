-- The Power-up tab's Consumables page: what is for sale that makes a character stronger, in
-- one list, what gives the most for its price first, of one kind or all: food, elixirs
-- (flasks too), potions, what enchants gear, and the rest (scrolls among them), by the game's
-- item subclasses. The stats each adds are the game's own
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

-- The kinds, in the order the page's dropdown offers them.
local FOOD, ELIXIR, POTION, ENHANCEMENT, MISC = "Food", "Elixir", "Potion", "Enhancement", "Misc"
Consumables.KINDS = { FOOD, ELIXIR, POTION, ENHANCEMENT, MISC }
-- The game's consumable subclasses of each kind: food and drink; elixirs and flasks; potions;
-- armor kits, scopes and coatings. Scrolls (4) and Other (8) are Misc, unless eaten or put
-- on gear, as weightstones and oils are.
local KIND_OF_SUBCLASS = { [5] = FOOD, [2] = ELIXIR, [3] = ELIXIR, [1] = POTION, [6] = ENHANCEMENT,
	[14] = ENHANCEMENT, [15] = ENHANCEMENT }
-- How many of each kind the best-only list keeps, no two of them adding the same stats; three
-- times as many with one kind chosen (the user, 2026-12-28).
local KEEP = 6
local KEEP_ONE_KIND = KEEP * 3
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
-- What only keeps a character standing: worth buying for a tank alone. Every role's gear
-- weights count a little armor and health, which put cheap elixirs of armor at the top of a
-- caster's list (the user, 2026-12-18: "druid caster doesn't need armor potions").
local SURVIVAL = { ARMOR = true, HEALTH = true, HEALTH_REGEN = true, DEFENSE_SKILL_RATING = true,
	DODGE_RATING = true, PARRY_RATING = true, BLOCK_RATING = true, BLOCK_VALUE = true }
local TANK = "tank"

-- What does not stack, as Forever's players report it: the game's tables do not say (no
-- label or category joins the Greater Intellect elixir, 11394, to Arcane Intellect), and
-- classic's server data (`spell_elixir`) lets every elixir stack but a flask. Of two buffs of
-- one stat, only the strongest counts, class buffs among them (the user, 2026-12-28: a Greater
-- Intellect elixir under Arcane Intellect); one flask, one Well Fed, one enchant a piece of
-- gear. A flask and food stack with the rest. Every crit counts as one stat. A potion's buff
-- is left out of the stats' groups: the user doubted (2026-12-28) that a Greater Arcane Elixir
-- and a Greater Spellblasting Potion are exclusive, and no report says so.
local FLASK_SUBCLASS = 3
local POTION_SUBCLASS = 1
local SCROLL_SUBCLASS = 4
-- A scroll of these is one of a kind: it stacks with the elixirs of its stat, which clash
-- only with each other (mythicsim-forever-engine's `consumes.rs`: the scroll alone in its
-- stat's group). Of Intellect, Spirit and Stamina a scroll clashes with the class buff, as
-- the user has seen (2026-12-28).
local SCROLL_APART = { STRENGTH = true, AGILITY = true, ARMOR = true }
local WELL_FED_SPELL = 19705
local WELL_FED, FLASK, WEAPON, SCOPE, KIT = "WELL_FED", "FLASK", "WEAPON", "SCOPE", "KIT"
local STAT_GROUP = { CRIT_RATING = "CRIT", CRIT_MELEE_RATING = "CRIT", CRIT_SPELL_RATING = "CRIT" }
-- Class buffs in a stat's group, by name and spell: the first one's icon stands for it.
local CLASS_BUFFS = {
	INTELLECT = { { "Arcane Intellect", 10157 }, { "Arcane Brilliance", 23028 } },
	SPIRIT = { { "Divine Spirit", 27841 }, { "Prayer of Spirit", 27681 } },
	STAMINA = { { "Power Word: Fortitude", 10938 }, { "Prayer of Fortitude", 21564 } },
}
local ONE_OF = { [WELL_FED] = "One Well Fed at a time.", [FLASK] = "One flask at a time.",
	[WEAPON] = "One oil or stone a weapon.", [SCOPE] = "One scope a ranged weapon.",
	[KIT] = "One kit a piece of armor." }
local ICONS_SHOWN = 3

-- Whether the data carries any effects: a copy without them lists nothing.
function Consumables:Known()
	return next(effects) ~= nil
end

local function Label(stat)
	return LABEL[stat] or Twink.StatName(Twink.StatKey(stat))
end
Consumables.Label = Label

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

-- A consumable's kind.
function Consumables.Group(subclass, effect)
	if effect.eat then
		return FOOD
	elseif effect.enchant or not effect.lasts then
		return KIND_OF_SUBCLASS[subclass] == FOOD and FOOD or ENHANCEMENT
	end
	return KIND_OF_SUBCLASS[subclass] or MISC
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

-- The groups a consumable is in, of which only one counts, the largest share of it first.
function Consumables.StackGroups(effect, subclass)
	if effect.eat then
		return { WELL_FED }
	elseif subclass == FLASK_SUBCLASS then
		return { FLASK }
	elseif effect.enchant or not effect.lasts then
		return { effect.stats.RANGED_DAMAGE and SCOPE or effect.stats.ARMOR and KIT or WEAPON }
	elseif subclass == POTION_SUBCLASS then
		return {}
	end
	local amounts = {}
	for stat, amount in pairs(effect.stats) do
		-- Ranged attack power comes with melee's: one stat.
		if not (stat == "RANGED_ATTACK_POWER" and effect.stats.ATTACK_POWER) then
			local group = STAT_GROUP[stat] or stat
			if subclass == SCROLL_SUBCLASS and SCROLL_APART[group] then
				group = group .. "_SCROLL"
			end
			amounts[group] = math.max(amounts[group] or 0, amount)
		end
	end
	local groups = {}
	for group in pairs(amounts) do
		groups[#groups + 1] = group
	end
	table.sort(groups, function(a, b)
		if amounts[a] ~= amounts[b] then
			return amounts[a] > amounts[b]
		end
		return a < b
	end)
	return groups
end

-- Each group's icon: its class buff's, Well Fed's, else that of the item with the most of it
-- (the lowest id of those even); and the kinds of what is in it.
local icons, kindsIn
local function Survey()
	if not icons then
		icons, kindsIn = {}, {}
		local best = {}
		for itemID, effect in pairs(effects) do
			local _, subclass = Market:ItemClass(itemID)
			local kind = Consumables.Group(subclass, effect)
			for _, each in ipairs(Consumables.StackGroups(effect, subclass)) do
				kindsIn[each] = kindsIn[each] or {}
				kindsIn[each][kind] = true
				local amount = effect.stats[each] or 0
				for stat, value in pairs(effect.stats) do
					if STAT_GROUP[stat] == each then
						amount = math.max(amount, value)
					end
				end
				local held = best[each]
				if not held or amount > held[2] or amount == held[2] and itemID < held[1] then
					best[each] = { itemID, amount }
				end
			end
		end
		for each, held in pairs(best) do
			icons[each] = C_Item.GetItemIconByID(held[1])
		end
		for stat, buffs in pairs(CLASS_BUFFS) do
			icons[stat] = C_Spell.GetSpellTexture(buffs[1][2]) or icons[stat]
		end
		icons[WELL_FED] = C_Spell.GetSpellTexture(WELL_FED_SPELL) or icons[WELL_FED]
	end
end

local function Icon(group)
	Survey()
	return icons[group]
end

-- The groups worth showing on a row of a kind: those with a class buff or another kind in
-- them. That a stronger food, potion or oil of the same sort does not stack goes without
-- saying (the user, 2026-12-28).
function Consumables.Clashes(groups, kind)
	Survey()
	local shown = {}
	for _, group in ipairs(groups) do
		local others = CLASS_BUFFS[group] ~= nil
		for each in pairs(kindsIn[group] or {}) do
			others = others or each ~= kind
		end
		if others then
			shown[#shown + 1] = group
		end
	end
	return shown
end

-- The icons of a row's groups, as text.
function Consumables.StacksText(groups)
	local texts = {}
	for index = 1, math.min(#groups, ICONS_SHOWN) do
		local icon = Icon(groups[index])
		texts[#texts + 1] = icon and ("|T%s:16:16|t"):format(icon) or "?"
	end
	return table.concat(texts, " ")
end

-- What a group means, for the tooltip: "Intellect: only the strongest counts, with Arcane
-- Intellect and Arcane Brilliance."
function Consumables.StackLine(group)
	if ONE_OF[group] then
		return ONE_OF[group]
	end
	local names = {}
	for _, buff in ipairs(CLASS_BUFFS[group] or {}) do
		names[#names + 1] = buff[1]
	end
	local name = group == "CRIT" and Label("CRIT_RATING") or Label(group)
	return ("%s: only the strongest counts%s."):format(name,
		#names > 0 and (", with " .. table.concat(names, " and ")) or "")
end

-- Power per gold: for an hour of what lasts HOURLY or more, else for one use.
function Consumables.Value(power, lasts, price)
	local value = power / (price / COPPER_PER_GOLD)
	if lasts >= HOURLY and lasts ~= PERMANENT then
		value = value * lasts / 3600
	end
	return value
end

-- What is for sale that passes the filter and adds to the role's power, the most power per
-- gold first. Each row has its kind (`group`), power, what it gives (`effect`), how long it lasts (PERMANENT for an enchant that stays),
-- power per gold (`value`) and its price against its usual one (`vsUsual`). The best-only
-- list keeps the best values of each kind, the best only of those whose power is the same
-- stats (two potions of Strength alone). With `filter.kind`, only that kind.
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
		local group = self.Group(entry.subclass, effect)
		if entry.power > 0 and entry.price > 0 and (not filter.kind or filter.kind == group) then
			entry.group = group
			entry.effect = self.Describe(effect)
			entry.lasts = effect.lasts or PERMANENT
			entry.groups = self.Clashes(self.StackGroups(effect, entry.subclass), group)
			-- Sorted by the first group, so what does not stack sits together.
			entry.stacks = entry.groups[1] and entry.groups[1]:lower()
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
	local keep = filter.kind and KEEP_ONE_KIND or KEEP
	local kept, counts, had = {}, {}, {}
	for _, entry in ipairs(entries) do
		local count = (counts[entry.group] or 0) + 1
		local same = entry.group .. ":" .. Consumables.StatsOf(entry.parts)
		if count <= keep and not had[same] then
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
	{ key = "name", label = "Consumable", width = 180, left = true },
	{ key = "effect", label = "Effect", width = 160, left = true },
	{ key = "lasts", label = "Lasts", width = 40, tip = "How long it lasts. Perm.: an enchant that stays." },
	{ key = "stacks", label = "Stacks", width = 60,
		tip = "The same icon does not stack: only the strongest counts. Point at a row for which." },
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
	cells[1]:SetText(W.ColoredItemName(entry.item, entry.name))
	cells[2]:SetText(entry.effect)
	cells[3]:SetText(Consumables.LastsLabel(entry.lasts))
	cells[4]:SetText(Consumables.StacksText(entry.groups))
	cells[5]:SetText(Twink.Points(entry.power))
	cells[6]:SetText(Twink.PerGoldLabel(entry.value))
	cells[7]:SetText(ShortMoney(entry.price))
	cells[8]:SetText(entry.vsUsual and W.SignedPercent(entry.vsUsual, true) or DASH)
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
	GameTooltip_AddHighlightLine(GameTooltip, ("%s, lasts %s"):format(entry.group, Consumables.LastsLabel(entry.lasts)))
	for _, group in ipairs(entry.groups) do
		GameTooltip_AddNormalLine(GameTooltip, Consumables.StackLine(group), true)
	end
	GameTooltip:Show()
end
