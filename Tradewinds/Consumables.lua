-- The Power-up tab's Consumables page: what is for sale that makes a character stronger, for
-- its price. The stats each adds are the game's own (Sources.lua, from its spell tables), and
-- its power those stats weighted for the role as the Twink page weighs gear's; per gold it
-- counts an hour of what lasts, and one use of the rest. What only restores health or mana
-- adds no power and is not listed. The row at the top, Options and the status line are the
-- Twink page's.
local _, ns = ...
local W, UI, Twink = ns.Widgets, ns.UI, ns.Twink
local PerDay = W.PerDay

local Consumables = {}
ns.Consumables = Consumables

local CONSUMABLE = 0
local HOME, AWAY = "home", "away"
local COPPER_PER_GOLD = 10000
-- item -> { stats = { STRENGTH = 25, ... }, lasts = seconds, none for an enchant that stays }.
local effects = Tradewinds_Sources and Tradewinds_Sources.consumables or {}

-- Item subclass -> what it is; the rest are the game's Other (stones, oils, scopes).
local KINDS = {
	[1] = "Potion", [2] = "Elixir", [3] = "Flask", [4] = "Scroll", [5] = "Food", [6] = "Enhancement", [7] = "Bandage",
}
local OTHER = "Other"
local KIND_ORDER = { Potion = 1, Elixir = 2, Flask = 3, Scroll = 4, Food = 5, Enhancement = 6, Bandage = 7, Other = 8 }
-- How many of each kind the best-only list keeps.
local KEEP = 3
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

-- What a consumable is worth for a way of playing, and what each part added:
-- { name, amount, points }, the largest first.
function Consumables:Power(effect, role)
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

-- What is for sale that passes the filter and adds to the role's power, each at the cheaper
-- house: its kind, power, how long it lasts (PERMANENT for an enchant that stays) and power
-- per gold (`value`). The best-only list keeps the best value of each kind.
-- nil when the house has no prices; the second value is how many items the game is still
-- loading.
function Consumables:List(filter)
	local found, loading = Twink:Candidates(filter, { [CONSUMABLE] = true }, effects)
	if not found then
		return nil, 0
	end
	local role = Twink:Role(filter)
	local entries = {}
	for _, entry in ipairs(found) do
		local effect = effects[entry.item]
		entry.power, entry.parts = self:Power(effect, role)
		if entry.power > 0 and entry.price > 0 then
			entry.group = KINDS[entry.subclass] or OTHER
			entry.effect = self.Describe(effect)
			entry.lasts = effect.lasts or PERMANENT
			entry.value = self.Value(entry.power, entry.lasts, entry.price)
			entries[#entries + 1] = entry
		end
	end
	table.sort(entries, function(a, b)
		if a.value ~= b.value then
			return a.value > b.value
		end
		return a.price < b.price
	end)
	local kept, counts = {}, {}
	for _, entry in ipairs(entries) do
		local count = (counts[entry.group] or 0) + 1
		counts[entry.group] = count
		if not filter.bestOnly or count <= KEEP then
			-- Kinds in their order, the best value of each first.
			entry.rank = KIND_ORDER[entry.group] * 10000 + count
			kept[#kept + 1] = entry
		end
	end
	return kept, loading
end

------------------------------------------------------------------------
-- The list
------------------------------------------------------------------------
function Consumables:Columns()
	local home, away = Twink.HomeLabel(), ns.FACTION_LABEL.neutral
	return {
		{ key = "rank", label = "Kind", width = 84, tip = "Kind of consumable." },
		{ key = "name", label = "Item", width = 190, left = true },
		{ key = "effect", label = "Effect", width = 160, left = true },
		{ key = "req", label = "Req", width = 36, tip = "Level needed." },
		{ key = "power", label = "Power", width = 52, tip = "Stats weighted for the role. Point at a row for the sum." },
		{ key = "lasts", label = "Lasts", width = 46, tip = "How long it lasts." },
		{ key = "home", label = home, width = 60, tip = ("Price in %s."):format(home) },
		{ key = "away", label = away, width = 60, tip = ("Price at %s."):format(away) },
		{ key = "where", label = "Where", width = 70, tip = "The cheaper house." },
		{ key = "units", label = "Listed", width = 46, tip = "Units listed where it is cheaper." },
		{ key = "sold", label = "Sold", width = 46, tip = "Sold per day where it is cheaper." },
		{ key = "value", label = "Power/1g", width = 64,
			tip = "Power per gold: an hour of it if it lasts 10 minutes or more, else one use." },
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

local function ValueLabel(value)
	return value < 10 and ("%.1f"):format(value) or FormatLargeNumber(math.floor(value + 0.5))
end

function Consumables.FillRow(cells, entry)
	cells[1]:SetText(entry.group)
	cells[2]:SetText(W.ColoredItemName(entry.item, entry.name))
	cells[3]:SetText(entry.effect)
	cells[4]:SetText(tostring(entry.req))
	cells[5]:SetText(Twink.Points(entry.power))
	cells[6]:SetText(Consumables.LastsLabel(entry.lasts))
	cells[7]:SetText(Twink.Price(entry.home, entry.where == HOME))
	cells[8]:SetText(Twink.Price(entry.away, entry.where == AWAY))
	cells[9]:SetText(Twink.WhereLabel(entry.where))
	cells[10]:SetText(FormatLargeNumber(entry.units))
	cells[11]:SetText(PerDay(entry.sold))
	cells[12]:SetText(ValueLabel(entry.value))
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
	GameTooltip:Show()
end
