-- The Power-up tab's Consumables page: what is for sale that makes a character stronger, in
-- two lists as the Gear page has them: the best for each stat, and what gives the most for
-- its price. Each is of a kind: food, what enchants gear, and the rest by how long it lasts,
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

-- The kinds, in order.
local FOOD, ENHANCEMENT, ELIXIR, POTION = "Food", "Enhancement", "Elixir", "Potion"
local GROUP_ORDER = { [FOOD] = 1, [ENHANCEMENT] = 2, [ELIXIR] = 3, [POTION] = 4 }
-- The game's item subclasses of food and drink, and of item enhancements.
local FOOD_SUBCLASS, ENHANCEMENT_SUBCLASS = 5, 6
-- What lasts this long or more is an elixir, the rest a potion.
local ELIXIR_SECONDS = 1800
-- How many of each kind the best-only efficient list keeps, no two of them adding the same
-- stats, and how many for each stat the best list: the user's count, 2026-12-16, to fit a
-- page of about 26 rows.
local KEEP = 6
local KEEP_STAT = 4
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
			or role.weights[Twink.StatKey(stat)]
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
-- { name, amount, points }, the largest first. For Any, the best role's.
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

-- A copy of an entry for a list: its first column's text (`slot`) and its place by it (`rank`).
local function RowOf(entry, slot, rank)
	local row = {}
	for key, value in pairs(entry) do
		row[key] = value
	end
	row.slot, row.rank = slot, rank
	return row
end

-- The best for each stat the role counts: a row for each stat an entry adds to, the stats in
-- the order of their weight, each one's rows the most of it first. The best-only list keeps
-- KEEP_STAT of a stat: the best of each kind first, as kinds mostly hold together, then the
-- most of the rest.
local function BestByStat(entries, bestOnly)
	local byStat, stats = {}, {}
	for _, entry in ipairs(entries) do
		for _, part in ipairs(entry.parts) do
			local stat = byStat[part[1]]
			if not stat then
				stat = { name = Label(part[1]), weight = part[3] / part[2], rows = {} }
				byStat[part[1]], stats[#stats + 1] = stat, stat
			end
			stat.weight = math.max(stat.weight, part[3] / part[2])
			stat.rows[#stat.rows + 1] = { entry = entry, amount = part[2] }
		end
	end
	table.sort(stats, function(a, b)
		if a.weight ~= b.weight then
			return a.weight > b.weight
		end
		return a.name < b.name
	end)
	local best = {}
	for index, stat in ipairs(stats) do
		table.sort(stat.rows, function(a, b)
			if a.amount ~= b.amount then
				return a.amount > b.amount
			elseif a.entry.price ~= b.entry.price then
				return a.entry.price < b.entry.price
			end
			return a.entry.item < b.entry.item
		end)
		local keep = {}
		if bestOnly then
			local kinds, kept = {}, 0
			for _, row in ipairs(stat.rows) do
				if not kinds[row.entry.group] then
					kinds[row.entry.group], keep[row], kept = true, true, kept + 1
				end
			end
			for _, row in ipairs(stat.rows) do
				if kept < KEEP_STAT and not keep[row] then
					keep[row], kept = true, kept + 1
				end
			end
		end
		local count = 0
		for _, row in ipairs(stat.rows) do
			if not bestOnly or (keep[row] and count < KEEP_STAT) then
				count = count + 1
				best[#best + 1] = RowOf(row.entry, stat.name, index * 10000 + count)
			end
		end
	end
	return best
end

-- What is for sale that passes the filter and adds to the role's power, as the page's two
-- lists: the best for each stat, and (the third value) the most power per gold. Each row has
-- its kind (`group`), power, how long it lasts (PERMANENT for an enchant that stays), power
-- per gold (`value`), its price against its usual one (`vsUsual`), and its first column
-- (`slot`: the stat, or the kind). The best-only efficient list keeps the best values of each
-- kind, the best only of those whose power is the same stats (two potions of Strength alone).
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
	local efficient, counts, had = {}, {}, {}
	for _, entry in ipairs(entries) do
		local count = (counts[entry.group] or 0) + 1
		local same = entry.group .. ":" .. Consumables.StatsOf(entry.parts)
		if not filter.bestOnly or (count <= KEEP and not had[same]) then
			counts[entry.group], had[same] = count, true
			efficient[#efficient + 1] = RowOf(entry, entry.group, GROUP_ORDER[entry.group] * 10000 + count)
		end
	end
	return BestByStat(entries, filter.bestOnly), loading, efficient
end

------------------------------------------------------------------------
-- The list
------------------------------------------------------------------------
-- One list's columns: its kind over the names ("Best for each stat", "Most efficient"), and
-- what its first column tells them apart by, the stat or the kind.
function Consumables:Columns(label, first, firstTip)
	return {
		{ key = "rank", label = first, width = 64, left = true, tip = firstTip },
		{ key = "name", label = label, width = 120, left = true },
		{ key = "effect", label = "Effect", width = 100, left = true },
		{ key = "power", label = "Power", width = 44, tip = "Stats weighted for the role. Point at a row for the sum." },
		{ key = "value", label = "Per 1g", width = 46,
			tip = "Power per gold: an hour of it if it lasts 10 minutes or more, else one use." },
		{ key = "price", label = "Price", width = 48, tip = function()
			return ("Price in %s."):format(Twink.HomeLabel())
		end },
		{ key = "vsUsual", label = "Usual", width = 44, tip = "Price against its usual. Green: cheap today." },
	}
end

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
	cells[1]:SetText(entry.slot)
	cells[2]:SetText(W.ColoredItemName(entry.item, entry.name))
	cells[3]:SetText(entry.effect)
	cells[4]:SetText(Twink.Points(entry.power))
	cells[5]:SetText(Twink.PerGoldLabel(entry.value))
	cells[6]:SetText(ShortMoney(entry.price))
	cells[7]:SetText(entry.vsUsual and W.SignedPercent(entry.vsUsual, true) or DASH)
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
	GameTooltip:Show()
end
