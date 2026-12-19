-- The Gamble tab: turn-ins that are a bet. A quest done again and again takes goods the
-- auction house sells and gives a box of this and that; each row sets what the goods cost
-- there beside what the box holds on average, sold there after the cut, with the chance a
-- box pays for itself and its dearest find. Gear among the finds goes to a vendor, as it
-- seldom sells; of the rest only what the house takes counts: a find that binds, or that
-- nobody lists and that has no usual price, is worth nothing here.
--
-- Which turn-ins Forever has, what they take, where and after which quests is
-- AllTheThings'; what a box holds, and how often, is cmangos' classic-db (Sources.lua's
-- gambles): the boxes of classic WoW, which Forever may have changed.
local _, ns = ...
local Market, W, UI = ns.Market, ns.Widgets, ns.UI
local Money, DASH, ShortMoney = W.Money, W.DASH, W.ShortMoney

local Gamble = {}
ns.Gamble = Gamble

-- bets: quest -> { name, box, cost = { { item, count } }, side, npc, at = { map, x, y }, level,
-- after = { quests before it, the earliest first } }; boxes: box item -> its rolls, each a
-- list of { item, chance, units, what a vendor pays (gear only) } of which it gives one at
-- most; quests: quest -> title.
local data = Tradewinds_Sources and Tradewinds_Sources.gambles or {}
local BETS, BOXES, QUESTS = data.bets or {}, data.boxes or {}, data.quests or {}

local STATUS_HEIGHT = 26
-- The cost of a bet in this many steps, for the chance a box pays it: each find is counted
-- at whole steps, rounded down, so the chance is a little under what it is.
local STEPS = 200
-- The finds a row's tooltip lists at most.
local FINDS_SHOWN = 12
local SIDE = { alliance = "A", horde = "H" }

------------------------------------------------------------------------
-- A box
------------------------------------------------------------------------
-- What one of an item fetches in a house: its cheapest listing after the cut, else what it
-- usually goes for, after the cut; nil when the house has neither.
local function UnitValue(listings, houseKey, item, keep)
	local row = listings[item]
	local price = row and (row[2] or row[1]) or Market:UsualIn(houseKey, item)
	return price and price * keep or nil
end

-- What one of an outcome's item brings: gear what a vendor pays, the rest what worth says.
local function Each(outcome, worth)
	return outcome[4] or worth(outcome[1])
end

-- A box's finds, priced: { value (of a box on average), finds = { { item, chance, units,
-- worth (of that find when it comes), vendor (true for gear) } }, the dearest first, best
-- (the dearest) }.
local function Priced(rolls, worth)
	local value, finds = 0, {}
	for _, roll in ipairs(rolls) do
		for _, outcome in ipairs(roll) do
			local each = Each(outcome, worth)
			if each then
				local find = { item = outcome[1], chance = outcome[2], units = outcome[3], worth = each * outcome[3],
					vendor = outcome[4] ~= nil }
				value = value + find.chance * find.worth
				finds[#finds + 1] = find
			end
		end
	end
	table.sort(finds, function(a, b)
		if a.worth ~= b.worth then
			return a.worth > b.worth
		end
		return a.item < b.item
	end)
	return { value = value, finds = finds, best = finds[1] }
end

-- The chance a box of these rolls is worth `cost` or more. worth: function(item) returning
-- what one fetches, or nil. Each roll gives one of its outcomes or nothing, apart from the
-- other rolls; the sums are kept in STEPS steps of the cost, the last holding all that pay.
function Gamble.Win(rolls, worth, cost)
	if not cost or cost <= 0 then
		return nil
	end
	local step = cost / STEPS
	local odds = { [0] = 1 }
	for index = 1, STEPS do
		odds[index] = 0
	end
	for _, roll in ipairs(rolls) do
		local gains, none = {}, 1
		for _, outcome in ipairs(roll) do
			local each = Each(outcome, worth)
			local steps = each and math.min(STEPS, math.floor(each * outcome[3] / step)) or 0
			if steps > 0 then
				gains[#gains + 1] = { steps, outcome[2] }
				none = none - outcome[2]
			end
		end
		if gains[1] then
			local after = {}
			for index = 0, STEPS do
				after[index] = odds[index] * none
			end
			for index = 0, STEPS do
				if odds[index] > 0 then
					for _, gain in ipairs(gains) do
						local reached = math.min(STEPS, index + gain[1])
						after[reached] = after[reached] + odds[index] * gain[2]
					end
				end
			end
			odds = after
		end
	end
	-- The sums leave a rounding's hair under nothing at times.
	return math.max(0, odds[STEPS])
end

------------------------------------------------------------------------
-- The list
------------------------------------------------------------------------
local function QuestTitle(quest)
	return QUESTS[quest] or (C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(quest))
		or ("Quest %d"):format(quest)
end

local function QuestDone(quest)
	return C_QuestLog.IsQuestFlaggedCompleted ~= nil and C_QuestLog.IsQuestFlaggedCompleted(quest) == true
end

local function ZoneName(map)
	local info = map and C_Map.GetMapInfo and C_Map.GetMapInfo(map)
	return info and info.name or nil
end

-- Every bet this character's side may make, priced in its faction's house, that passes the
-- filter; nil when the house has no prices. filter: listed (only bets whose goods are all
-- listed), search (lower case, may be "").
function Gamble:List(filter)
	local houseKey = ns.Holdings:House()
	local listings = houseKey and Market:HouseListings(houseKey)
	if not listings then
		return nil
	end
	local keep, side = 1 - Market:CutIn(false), SIDE[ns.home.faction]
	local function Worth(item)
		return UnitValue(listings, houseKey, item, keep)
	end
	local boxes, entries = {}, {}
	for quest, bet in pairs(BETS) do
		local rolls = BOXES[bet.box]
		if rolls and (not bet.side or bet.side == side) then
			boxes[bet.box] = boxes[bet.box] or Priced(rolls, Worth)
			local box = boxes[bet.box]
			local entry = {
				key = quest, quest = quest, box = bet.box, boxName = Market:ItemName(bet.box),
				name = bet.name or (C_QuestLog.GetTitleForQuestID and C_QuestLog.GetTitleForQuestID(quest))
					or Market:ItemName(bet.box) or ("Quest %d"):format(quest),
				takes = {}, cost = 0, pays = box.value, finds = box.finds, best = box.best,
				bestName = box.best and Market:ItemName(box.best.item), bestWorth = box.best and box.best.worth,
				npc = bet.npc, at = bet.at, place = bet.at and ZoneName(bet.at[1]), level = bet.level,
				after = bet.after, first = bet.after and bet.after[#bet.after],
			}
			local names = {}
			for index, part in ipairs(bet.cost) do
				local row = listings[part[1]]
				local each = row and (row[1] or row[2])
				local listed = row and row[4] or 0
				entry.takes[index] = { item = part[1], count = part[2], cost = each and each * part[2], listed = listed,
					short = listed < part[2] }
				entry.cost = entry.cost and each and entry.cost + each * part[2] or nil
				entry.short = entry.short or listed < part[2]
				names[index] = ("%d x %s"):format(part[2], Market:ItemName(part[1]) or ("item " .. part[1]))
			end
			entry.takesText = table.concat(names, ", ")
			entry.profit = entry.cost and entry.pays - entry.cost
			entry.win = Gamble.Win(rolls, Worth, entry.cost)
			entry.firstName = entry.first and QuestTitle(entry.first)
			entry.ready = not entry.first or QuestDone(entry.first)
			local text = (entry.name .. " " .. entry.takesText .. " " .. (entry.boxName or "")):lower()
			if (not filter.listed or entry.cost ~= nil) and (filter.search == "" or text:find(filter.search, 1, true)) then
				entries[#entries + 1] = entry
			end
		end
	end
	return entries
end

-- The game's waypoint on who takes a bet.
function Gamble:Pin(entry)
	local at = entry.at
	if not at then
		ns.Print(("no waypoint: where %s is handed in is not known."):format(entry.name))
		return false
	end
	if not (C_Map.CanSetUserWaypointOnMap and C_Map.CanSetUserWaypointOnMap(at[1])) then
		ns.Print(("no waypoint: the game takes none in %s."):format(entry.place or "that zone"))
		return false
	end
	C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(at[1], at[2] / 100, at[3] / 100))
	if C_SuperTrack and C_SuperTrack.SetSuperTrackedUserWaypoint then
		C_SuperTrack.SetSuperTrackedUserWaypoint(true)
	end
	ns.Print(("waypoint: %s, %s %.1f, %.1f."):format(entry.name, entry.place or "", at[2], at[3]))
	return true
end

------------------------------------------------------------------------
-- The page
------------------------------------------------------------------------
local page, list
local search = ""

local COLUMNS = {
	{ key = "name", label = "Turn-in", width = 170, left = true },
	{ key = "takesText", label = "Takes", width = 150, left = true, tip = "What one turn-in takes." },
	{ key = "cost", label = "Cost", width = 60, tip = "At market value." },
	{ key = "pays", label = "Pays", width = 60, tip = "An average box: gear vendored, the rest auctioned after the cut." },
	{ key = "profit", label = "Profit", width = 64, tip = "Pays less Cost." },
	{ key = "win", label = "Win", width = 44, tip = "Chance a box pays its cost." },
	{ key = "bestWorth", label = "Jackpot", width = 150, left = true, tip = "Its dearest find." },
	{ key = "place", label = "Where", width = 104, tip = "Where to hand it in." },
	{ key = "firstName", label = "After", width = 140, left = true, tip = "The quest to do first. Green: done." },
}

local function FillRow(cells, entry)
	cells[1]:SetText(entry.name)
	cells[2]:SetText(entry.short and RED_FONT_COLOR:WrapTextInColorCode(entry.takesText) or entry.takesText)
	cells[3]:SetText(ShortMoney(entry.cost))
	cells[4]:SetText(ShortMoney(entry.pays))
	cells[5]:SetText(W.ShortSignedMoney(entry.profit))
	cells[6]:SetText(entry.win and ("%d%%"):format(entry.win * 100 + 0.5) or DASH)
	cells[7]:SetText(entry.best and ("%s %s"):format(ShortMoney(entry.bestWorth), entry.bestName or "") or DASH)
	cells[8]:SetText(entry.place or DASH)
	cells[9]:SetText(not entry.first and DASH
		or entry.ready and GREEN_FONT_COLOR:WrapTextInColorCode(entry.firstName) or entry.firstName)
end

local function Line(text)
	GameTooltip_AddHighlightLine(GameTooltip, text, true)
end

local function ShowTooltip(row, entry)
	GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
	GameTooltip_SetTitle(GameTooltip, entry.name)
	for _, part in ipairs(entry.takes) do
		local text = ("%d %s: %s, %d listed"):format(part.count, Market:ItemName(part.item) or ("item " .. part.item),
			Money(part.cost), part.listed)
		if part.short then
			GameTooltip_AddColoredLine(GameTooltip, text .. ", too few", RED_FONT_COLOR, true)
		else
			Line(text)
		end
	end
	local who = entry.npc and ns.NPCName(entry.npc)
	if who or entry.place then
		Line(("Hand in: %s%s"):format(who or "its taker", entry.place
			and (", %s %.1f, %.1f"):format(entry.place, entry.at[2], entry.at[3]) or ""))
	end
	if entry.level then
		Line(("Level %d"):format(entry.level))
	end
	if entry.after then
		GameTooltip_AddBlankLineToTooltip(GameTooltip)
		GameTooltip_AddNormalLine(GameTooltip, "Quests first")
		for _, quest in ipairs(entry.after) do
			if QuestDone(quest) then
				GameTooltip_AddColoredLine(GameTooltip, QuestTitle(quest) .. " (done)", GREEN_FONT_COLOR, true)
			else
				Line(QuestTitle(quest))
			end
		end
	end
	GameTooltip_AddBlankLineToTooltip(GameTooltip)
	GameTooltip_AddNormalLine(GameTooltip, entry.boxName or "The box")
	for index = 1, math.min(FINDS_SHOWN, #entry.finds) do
		local find = entry.finds[index]
		local units = find.units ~= 1 and (("%.3g "):format(find.units)) or ""
		GameTooltip_AddColoredDoubleLine(GameTooltip,
			("%.3g%%  %s%s%s"):format(find.chance * 100, units, Market:ItemName(find.item) or ("item " .. find.item),
				find.vendor and " (vendor)" or ""),
			Money(find.worth), HIGHLIGHT_FONT_COLOR, HIGHLIGHT_FONT_COLOR, false)
	end
	if #entry.finds > FINDS_SHOWN then
		Line(("and %d more"):format(#entry.finds - FINDS_SHOWN))
	end
	GameTooltip:Show()
end

-- What a turn-in takes.
local function Shopping(entry)
	local wanted = {}
	for index, part in ipairs(entry.takes) do
		wanted[index] = W.ShoppingItem(part.item, part.count)
	end
	return wanted
end

local function BuildOptionsMenu(_, root)
	local filter = ns.db.options.gamble
	root:CreateTitle("Show")
	root:CreateCheckbox("Only what the auction house lists", function()
		return filter.listed
	end, function()
		filter.listed = not filter.listed
		UI:Refresh(true)
	end)
	root:CreateDivider()
	W.AddColumnsMenu(root, list)
end

local function Build(frame)
	page = CreateFrame("Frame", nil, frame)
	page:SetAllPoints()

	local searchBox = CreateFrame("EditBox", nil, page, "SearchBoxTemplate")
	searchBox:SetSize(200, 20)
	searchBox:SetPoint("TOPLEFT", 76, -32)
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

	local inset = CreateFrame("Frame", nil, page, "InsetFrameTemplate")
	inset:SetPoint("TOPLEFT", frame.Inset, "TOPLEFT")
	inset:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -6, STATUS_HEIGHT)

	list = W.CreateList({
		parent = page, inset = inset, columns = COLUMNS, sortKey = "profit",
		hidden = function()
			return ns.db.options.hiddenGambleColumns
		end,
		item = function(entry)
			return entry.box
		end,
		fill = FillRow,
		tooltip = ShowTooltip,
		shop = Shopping,
		select = function(entry)
			Gamble:Pin(entry)
		end,
		onSort = function()
			UI:Refresh(true)
		end,
	})
end

-- Shows or hides the page inside the window; builds it the first time it is shown.
function Gamble:SetShown(shown, frame)
	if shown and not page then
		Build(frame)
	end
	if page then
		page:SetShown(shown)
	end
end

local function Message(entries)
	if not ns.Holdings:House() then
		return "No faction yet, so no auction house."
	elseif not next(BETS) then
		return "No gamble data."
	elseif not entries then
		return ("No prices for %s · %s yet.\n/reload, wait two minutes, then /reload again.")
			:format(ns.RealmsLabel(), ns.FACTION_LABEL[ns.home.faction])
	elseif #entries == 0 then
		return "Nothing matches.\nClear the search or loosen Options."
	end
end

function Gamble:Refresh(resetScroll)
	local entries = self:List({ listed = ns.db.options.gamble.listed, search = search })
	Market:Sort(entries or {}, list.sortKey, list.descending)
	list:SetEntries(entries or {}, resetScroll)
	local houseKey = ns.Holdings:House()
	local house = houseKey and Market:House(houseKey)
	if house and entries then
		UI.SetStatus(("%s · %s   |   Boxes as classic had them   |   %s"):format(ns.RealmsLabel(),
			ns.FACTION_LABEL[ns.home.faction], UI.PricesAge(house)))
	else
		UI.SetStatus(ns.RealmsLabel())
	end
	list:SetMessage(Message(entries))
end
