-- The Power-up tab's Enchants page: what Enchanting puts on gear for the stats it adds, the
-- most power for what its reagents cost first. The enchants, their slots, stats and reagents
-- are the game's own (Sources.lua, from its spell tables); the reagents are priced in the
-- faction's house, or at a vendor where that is cheaper, as an enchanter asks for them. The
-- power is the stats weighted for the role, as the Consumables page weighs them; an enchant
-- stays, so per gold counts it once. Enchants that only proc (Crusader), resist or speed
-- add no stat and are not listed. The row at the top, Options and the status line are the
-- Gear page's.
local _, ns = ...
local W, UI, Twink, Market = ns.Widgets, ns.UI, ns.Twink, ns.Market
local DASH, ShortMoney = W.DASH, W.ShortMoney

local Enchants = {}
ns.Enchants = Enchants

local COPPER_PER_GOLD = 10000
-- How many of each slot the best-only list keeps, no two of them adding the same stats.
local KEEP = 3
-- spell -> { stats = { STAMINA = 3, ... }, slot = "Wrist", reagents = { { item, count } },
-- level = the least level of the gear, when it has one }.
local enchants = Tradewinds_Sources and Tradewinds_Sources.enchants or {}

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

-- The enchants that pass the filter and add to the role's power, the most power per gold
-- first. Each row has its slot (`group`), power, what it gives (`effect`), what its reagents
-- cost (`price`), power per gold (`value`) and the cost against its usual (`vsUsual`). An
-- enchant whose reagents have no price is left out. The best-only list keeps the best
-- values of each slot, the best only of those whose power is the same stats. nil when the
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
		local cost = self.Cost(enchant.reagents, homeKey)
		if cost and cost > 0 and (enchant.level or 0) <= filter.cap
			and (filter.search == "" or name:lower():find(filter.search, 1, true))
			and (not filter.known or #ns.WhoKnows(spell) > 0) then
			local power, parts = Consumables:Power(enchant, role)
			if power > 0 then
				local usual = self.Cost(enchant.reagents, homeKey, true)
				entries[#entries + 1] = {
					key = "enchant:" .. spell, spell = spell, name = name, group = enchant.slot,
					reagents = enchant.reagents, power = power, parts = parts,
					effect = Consumables.Describe(enchant), price = cost,
					value = power / (cost / COPPER_PER_GOLD),
					vsUsual = usual and usual > 0 and cost / usual - 1 or nil,
				}
			end
		end
	end
	table.sort(entries, function(a, b)
		if a.value ~= b.value then
			return a.value > b.value
		end
		return a.spell < b.spell
	end)
	if not filter.bestOnly then
		return entries, 0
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
	return kept, 0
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
	cells[4]:SetText(Twink.Points(entry.power))
	cells[5]:SetText(Twink.PerGoldLabel(entry.value))
	cells[6]:SetText(ShortMoney(entry.price))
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
	local parts = {}
	for _, part in ipairs(entry.parts) do
		parts[#parts + 1] = ("%s %g: %s"):format(ns.Consumables.Label(part[1]), part[2], Twink.Points(part[3]))
	end
	GameTooltip_AddHighlightLine(GameTooltip, ("Power %s: %s"):format(Twink.Points(entry.power), table.concat(parts, ", ")),
		true)
	local homeKey = ns.Transfer:Houses()
	for _, reagent in ipairs(entry.reagents) do
		local name = Market:KnownItemName(reagent[1]) or ("item " .. reagent[1])
		GameTooltip_AddNormalLine(GameTooltip, ("%s x%d: %s"):format(name, reagent[2],
			ShortMoney(Enchants.Cost({ { reagent[1], reagent[2] } }, homeKey) or 0)))
	end
	local who = ns.WhoKnows(entry.spell)
	if #who > 0 then
		GameTooltip_AddNormalLine(GameTooltip, "Known by " .. table.concat(who, ", "), true)
	end
	GameTooltip:Show()
end
