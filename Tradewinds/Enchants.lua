-- The Power-up tab's Enchants page: a lookup of everything Enchanting puts on gear, one slot
-- or all, the most power first. The user found a list of the three best a slot of little
-- use (2026-12-29): the enchants hardest to weigh, procs like Crusader, were not in it. The
-- enchants, their text, slots, stats and reagents are the game's own (Sources.lua, from its
-- spell tables); the reagents are priced in the faction's house, or at a vendor where that is
-- cheaper, as an enchanter asks for them. The power is the stats weighted for the role, as
-- the Consumables page weighs them; an enchant stays, so per gold counts it once. A proc, a
-- resistance or a speed has no power, and comes after those that do. The row at the top,
-- Options and the status line are the Gear page's.
local _, ns = ...
local W, UI, Twink, Market = ns.Widgets, ns.UI, ns.Twink, ns.Market
local DASH, ShortMoney = W.DASH, W.ShortMoney

local Enchants = {}
ns.Enchants = Enchants

local COPPER_PER_GOLD = 10000
-- spell -> { text = "+3 Stamina", stats = { STAMINA = 3, ... } (none for a proc), slot = "Wrist",
-- reagents = { { item, count } }, level = the least level of the gear, when it has one }.
local enchants = Tradewinds_Sources and Tradewinds_Sources.enchants or {}

-- The slots, in the dropdown's order; any other the data has goes after them.
local SLOT_ORDER = { "Weapon", "2H Weapon", "Shield", "Off-hand", "Neck", "Back", "Chest", "Wrist", "Hands", "Feet" }

-- The slots the enchants go on, in order.
function Enchants:Slots()
	local slots, had = {}, {}
	for _, enchant in pairs(enchants) do
		had[enchant.slot] = true
	end
	for _, slot in ipairs(SLOT_ORDER) do
		if had[slot] then
			slots[#slots + 1], had[slot] = slot, nil
		end
	end
	local rest = {}
	for slot in pairs(had) do
		rest[#rest + 1] = slot
	end
	table.sort(rest)
	for _, slot in ipairs(rest) do
		slots[#slots + 1] = slot
	end
	return slots
end

-- Whether the data carries any enchants: a copy without them lists nothing.
function Enchants:Known()
	return next(enchants) ~= nil
end

-- Its name as the game gives it, less "Enchant ": "Bracer - Minor Stamina".
function Enchants.Name(spell)
	local name = C_Spell.GetSpellName(spell)
	return name and (name:gsub("^Enchant ", "")) or ("Enchant " .. spell)
end

-- What the reagents cost in a house, each at its listing or a vendor's price, whichever is
-- less; usual: at their usual prices. nil, and the first reagent without one, when one has none.
function Enchants.Cost(reagents, houseKey, usual)
	local total = 0
	for _, reagent in ipairs(reagents) do
		local price
		if usual then
			price = Market:UsualIn(houseKey, reagent[1])
		else
			price = Market:PriceIn(houseKey, reagent[1])
		end
		local vendor = ns.GetVendorBuyPrice(reagent[1])
		if vendor and (not price or vendor < price) then
			price = vendor
		end
		if not price then
			return nil, reagent[1]
		end
		total = total + price * reagent[2]
	end
	return total
end

-- The enchants that pass the filter, every one of them: on the slot asked for (filter.slot,
-- nil for all), its name or effect holding the search, the gear's level within the cap. The
-- most power first, those without after by name. Each row has its slot (`group`), power (nil
-- for a proc), what it gives (`effect`), what its reagents cost (`price`, nil while one has no
-- price), power per gold (`value`) and the cost against its usual (`vsUsual`). nil when the
-- house has no prices.
function Enchants:List(filter)
	local homeKey = ns.Transfer:Houses()
	if not (homeKey and Market:HouseListings(homeKey)) then
		return nil, 0
	end
	local Consumables = ns.Consumables
	local role = Twink:Role(filter)
	local entries = {}
	for spell, enchant in pairs(enchants) do
		local name = self.Name(spell)
		local effect = enchant.text and enchant.text ~= "" and enchant.text or Consumables.Describe(enchant)
		if (not filter.slot or enchant.slot == filter.slot) and (enchant.level or 0) <= filter.cap
			and (filter.search == "" or name:lower():find(filter.search, 1, true)
				or effect:lower():find(filter.search, 1, true))
			and (not filter.known or #ns.WhoKnows(spell) > 0) then
			local power, parts = Consumables:Power(enchant, role)
			local cost = self.Cost(enchant.reagents, homeKey)
			local usual = cost and self.Cost(enchant.reagents, homeKey, true)
			power = power > 0 and power or nil
			entries[#entries + 1] = {
				key = "enchant:" .. spell, spell = spell, name = name, group = enchant.slot,
				reagents = enchant.reagents, power = power, parts = parts, effect = effect, price = cost,
				value = power and cost and cost > 0 and power / (cost / COPPER_PER_GOLD) or nil,
				vsUsual = usual and usual > 0 and cost / usual - 1 or nil,
			}
		end
	end
	table.sort(entries, function(a, b)
		if (a.power or 0) ~= (b.power or 0) then
			return (a.power or 0) > (b.power or 0)
		elseif a.name ~= b.name then
			return a.name < b.name
		end
		return a.spell < b.spell
	end)
	return entries, 0
end

------------------------------------------------------------------------
-- The list
------------------------------------------------------------------------
Enchants.COLUMNS = {
	{ key = "name", label = "Enchant", width = 200, left = true },
	{ key = "group", label = "Slot", width = 70, left = true },
	{ key = "effect", label = "Effect", width = 150, left = true },
	{ key = "power", label = "Power", width = 44, tip = "Stats weighted for the role. Point at a row for the sum." },
	{ key = "value", label = "Per 1g", width = 46, tip = "Power per gold of the reagents." },
	{ key = "price", label = "Cost", width = 48, tip = function()
		return ("The reagents in %s, or at a vendor where cheaper."):format(Twink.HomeLabel())
	end },
	{ key = "vsUsual", label = "Usual", width = 44, tip = "Cost against its usual. Green: cheap today." },
}

function Enchants.FillRow(cells, entry)
	cells[1]:SetText(entry.name)
	cells[2]:SetText(entry.group)
	cells[3]:SetText(entry.effect)
	cells[4]:SetText(entry.power and Twink.Points(entry.power) or DASH)
	cells[5]:SetText(entry.value and Twink.PerGoldLabel(entry.value) or DASH)
	cells[6]:SetText(entry.price and ShortMoney(entry.price) or DASH)
	cells[7]:SetText(entry.vsUsual and W.SignedPercent(entry.vsUsual, true) or DASH)
end

function Enchants.Icon(entry)
	return C_Spell.GetSpellTexture(entry.spell)
end

-- The row's reagents, for the shopping list; nil while the game has yet to give a name.
function Enchants.Shop(entry)
	local wanted = {}
	for _, reagent in ipairs(entry.reagents) do
		local want = W.ShoppingItem(reagent[1], reagent[2])
		if not want then
			return nil
		end
		wanted[#wanted + 1] = want
	end
	return wanted
end

function Enchants.ShowTooltip(row, entry)
	GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
	GameTooltip:SetSpellByID(entry.spell)
	GameTooltip_AddBlankLineToTooltip(GameTooltip)
	if entry.power then
		local parts = {}
		for _, part in ipairs(entry.parts) do
			parts[#parts + 1] = ("%s %g: %s"):format(ns.Consumables.Label(part[1]), part[2], Twink.Points(part[3]))
		end
		GameTooltip_AddHighlightLine(GameTooltip, ("Power %s: %s"):format(Twink.Points(entry.power),
			table.concat(parts, ", ")), true)
	else
		GameTooltip_AddDisabledLine(GameTooltip, "No power: its effect is not a stat Tradewinds weighs", true)
	end
	local homeKey = ns.Transfer:Houses()
	for _, reagent in ipairs(entry.reagents) do
		local name = Market:KnownItemName(reagent[1]) or ("item " .. reagent[1])
		local cost = Enchants.Cost({ { reagent[1], reagent[2] } }, homeKey)
		GameTooltip_AddNormalLine(GameTooltip, ("%s x%d: %s"):format(name, reagent[2], cost and ShortMoney(cost) or "none listed"))
	end
	local who = ns.WhoKnows(entry.spell)
	if #who > 0 then
		GameTooltip_AddNormalLine(GameTooltip, "Known by " .. table.concat(who, ", "), true)
	end
	GameTooltip:Show()
end
