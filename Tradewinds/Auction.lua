-- Tradewinds' own pages of the auction house, Shopping, Selling and Cancelling, for players
-- without Auctionator, whose tabs of those names they stand in for. With Auctionator loaded they are
-- not made at all.
-- Nothing is written into the game's frame: tabs of Tradewinds' own hang after its
-- Auctions tab, and a frame of Tradewinds' own covers the game's while one of them is
-- chosen. Anything that changes what the game's frame shows, a click on one of its tabs
-- among them, takes that frame away again (hooksecurefunc on its SetDisplayMode).
local _, ns = ...
local W = ns.Widgets

local Pages = {}
ns.AuctionPages = Pages

local SHOPPING, SELLING, CANCELLING = "shopping", "selling", "cancelling"
Pages.SHOPPING, Pages.SELLING, Pages.CANCELLING = SHOPPING, SELLING, CANCELLING
local ORDER = { SHOPPING, SELLING, CANCELLING }
local LABELS = { [SHOPPING] = "Shopping", [SELLING] = "Selling", [CANCELLING] = "Cancelling" }
-- The game sizes its own auction house tabs to their text on showing them, with this padding
-- and least width (AuctionHouseFrameTabMixin:OnShow, Blizzard_AuctionHouseTab.lua).
local TAB_PADDING, TAB_MIN_WIDTH = 20, 70
-- And places them a little apart, each after the last: PanelTemplates_SetNumTabs anchors its
-- tabs this way when the auction house loads (PanelTemplates_AnchorTabs), whatever its XML
-- says. Overlapping them by its XML's -15 stacked ours one on another in the game.
local TAB_GAP = 3

local frame, holder, money, credit
local tabs = {}    -- page -> its tab
local modules = {} -- page -> what draws it: { Build(self, parent), SetShown(self, shown) }
local current      -- the page shown, or nil while the game's own frame is
local isOpen = false
-- The page the game's frame last took over from, and when: a bag item right-clicked while
-- Selling showed goes to the game's sell frame first, in the same frame of the game.
local left, leftAt

-- Whether Tradewinds shows pages of its own at the auction house: not beside Auctionator's.
function Pages:Wanted()
	return Auctionator == nil
end

function Pages:Register(page, module)
	modules[page] = module
end

-- The page shown, or nil.
function Pages:Current()
	return current
end

local function UpdateMoney()
	if money then
		money:SetText(W.Money(GetMoney()))
	end
end

-- Takes Tradewinds' page away, leaving the game's own frame as it was.
function Pages:HidePage()
	if not frame then
		return
	end
	current = nil
	for _, tab in pairs(tabs) do
		PanelTemplates_DeselectTab(tab)
	end
	-- The game's tab of the mode it is in, selected again by its own selectedTab.
	PanelTemplates_UpdateTabs(AuctionHouseFrame)
	for _, module in pairs(modules) do
		module:SetShown(false)
	end
	frame:Hide()
end

-- Shows one of Tradewinds' pages over the game's frame; false when it cannot be.
function Pages:Show(page)
	if not frame or not isOpen then
		return false
	end
	current = page
	-- None of the game's tabs looks chosen, and none is disabled as the chosen one is: a click
	-- on the one of the mode it was in still reaches SetDisplayMode, which takes the page away.
	-- The game's own PanelTemplates functions, which show, enable and place the tab's parts
	-- and write nothing into it.
	for _, tab in ipairs(AuctionHouseFrame.Tabs) do
		if not tab.isDisabled then -- one the game turned off stays so
			PanelTemplates_DeselectTab(tab)
		end
	end
	for name, tab in pairs(tabs) do
		if name == page then
			PanelTemplates_SelectTab(tab)
		else
			PanelTemplates_DeselectTab(tab)
		end
	end
	frame:SetTitle("Tradewinds " .. LABELS[page])
	frame:Show()
	for name, module in pairs(modules) do
		if name ~= page then
			module:SetShown(false)
		end
	end
	modules[page]:SetShown(true)
	UpdateMoney()
	return true
end

-- The frame over the game's, the same size, with the character's money, which it covers,
-- and the credit Umbral Market asks for while the updater's prices are loaded. A child of the game's frame that hands it the
-- clicks none of its own widgets take: a window mover (MoveAny, BlizzMove) drags the game's
-- frame from its OnMouseDown, which a frame of UIParent's over it kept from ever coming.
local function Build()
	frame = CreateFrame("Frame", "TradewindsAuctionFrame", AuctionHouseFrame, "ButtonFrameTemplate")
	frame:SetAllPoints(AuctionHouseFrame)
	frame:SetFrameStrata("HIGH")
	frame:EnableMouse(true)
	frame:SetPropagateMouseClicks(true)
	frame:SetPortraitToAsset("Interface\\Icons\\INV_Misc_Coin_02")
	frame.Inset:Hide()
	-- Its close button closes the auction house, as the game's own does.
	frame.CloseButton:SetScript("OnClick", function()
		C_AuctionHouse.CloseAuctionHouse()
	end)
	frame:Hide()

	credit = frame:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	credit:SetPoint("BOTTOMRIGHT", -12, 9)
	credit:SetText(ns.CREDIT)
	money = frame:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	money:SetPoint("BOTTOMLEFT", 14, 9)

	for _, page in ipairs(ORDER) do
		local parent = CreateFrame("Frame", nil, frame)
		parent:SetAllPoints()
		parent:Hide()
		modules[page]:Build(parent)
	end

	-- The tabs live as long as the auction house is open, whichever frame shows.
	holder = CreateFrame("Frame", nil, UIParent)
	holder:SetAllPoints(AuctionHouseFrame)
	holder:SetFrameStrata(AuctionHouseFrame:GetFrameStrata())
	local previous = AuctionHouseFrame.Tabs[#AuctionHouseFrame.Tabs]
	for _, page in ipairs(ORDER) do
		-- The game's own tab template, placed as the game places its tabs.
		local tab = CreateFrame("Button", nil, holder, "AuctionHouseFrameTabTemplate")
		tab:SetText(LABELS[page])
		-- Made inside a frame already shown, the tab hears no OnShow until the auction house
		-- opens again, and stays the template's 10 wide: sized here to its word.
		PanelTemplates_TabResize(tab, TAB_PADDING, nil, TAB_MIN_WIDTH)
		tab:SetPoint("TOPLEFT", previous, "TOPRIGHT", TAB_GAP, 0)
		tab:SetScript("OnClick", function()
			PlaySound(SOUNDKIT.IG_CHARACTER_INFO_TAB)
			Pages:Show(page)
		end)
		PanelTemplates_DeselectTab(tab)
		tabs[page] = tab
		previous = tab
	end

	hooksecurefunc(AuctionHouseFrame, "SetDisplayMode", function()
		left, leftAt = current, GetTime()
		if current then
			Pages:HidePage()
		end
	end)
	-- A bag item right-clicked while Selling showed: the game's sell frame takes it, and
	-- Selling takes it back.
	hooksecurefunc(AuctionHouseFrame, "SetPostItem", function(_, location)
		local was, at = left, leftAt
		left, leftAt = nil, nil
		if was == SELLING and at == GetTime() and Pages:Show(SELLING) then
			modules[SELLING]:SelectLocation(location)
		end
	end)
end

local function OnOpen()
	-- The game loads its auction house the first time it is opened: the frame may come
	-- after the event.
	if not isOpen or not Pages:Wanted() or not AuctionHouseFrame or not AuctionHouseFrame.AuctionsTab then
		return
	end
	if not frame then
		Build()
	end
	credit:SetShown(ns.ShowsCredit())
	holder:Show()
end

local events = CreateFrame("Frame")
events:RegisterEvent("AUCTION_HOUSE_SHOW")
events:RegisterEvent("AUCTION_HOUSE_CLOSED")
events:RegisterEvent("ADDON_LOADED")
events:RegisterEvent("PLAYER_MONEY")
events:SetScript("OnEvent", function(_, event, name)
	if event == "AUCTION_HOUSE_SHOW" then
		isOpen = true
		OnOpen()
	elseif event == "ADDON_LOADED" then
		if name == "Blizzard_AuctionHouseUI" then
			OnOpen()
		end
	elseif event == "AUCTION_HOUSE_CLOSED" then
		isOpen = false
		Pages:HidePage()
		if holder then
			holder:Hide()
		end
	else
		UpdateMoney()
	end
end)

------------------------------------------------------------------------
-- Asking what is up for an item
------------------------------------------------------------------------
-- As Auctionator asks it on Forever (SearchScan.lua, Throttling.lua): a search goes only once
-- the server takes messages and the game knows the item key, as the house often ignores one
-- sent before; an answer with nothing loaded and more to come is asked again, as is a search
-- with no answer after SEARCH_WAIT seconds, SEARCH_TRIES times in all. The item key waited for
-- is not waited for past INFO_WAIT seconds when the asker knows whether it is a commodity, as the
-- game's own sell frame never waits for it; and no search lasts past SEARCH_WAIT x SEARCH_TRIES
-- seconds, answered or not, so none says it is searching for ever.
local SEARCH_WAIT, SEARCH_TRIES, INFO_WAIT = 10, 3, 5
local searches = {} -- asker -> { key, commodity, send, read, tries, startedAt, sentAt, answered }

-- The order a search asks for, as the game's own frames ask (g_auctionHouseSortsBySearchContext
-- in Blizzard_AuctionHouseFrame.lua): a commodity's units and a name's results by price, an
-- item's auctions by buyout, then bid. Auctionator 358 asks the same of each. Gear asked for
-- by price stayed "Searching..." in the game on 2026-12-15.
function Pages.Sorts(commodity)
	local order = Enum.AuctionHouseSortOrder
	if commodity == false then
		return { { sortOrder = order.Buyout, reverseSort = false }, { sortOrder = order.Bid, reverseSort = false } }
	end
	return { { sortOrder = order.Price, reverseSort = false } }
end

-- A short record of what was asked of the house and what came back, in the saved file
-- (TradewindsDB.searchTrace), so a search that stays unanswered can be traced afterwards.
local TRACE_KEPT = 80
function Pages.Trace(text)
	local trace = ns.db.searchTrace or {}
	ns.db.searchTrace = trace
	trace[#trace + 1] = date("%H:%M:%S ") .. text
	while #trace > TRACE_KEPT do
		table.remove(trace, 1)
	end
end

local function KeyText(key)
	return ("%d:%d:%d"):format(key.itemID, key.itemLevel or 0, key.itemSuffix or 0)
end

-- What the house holds for a search, for the trace.
local function HeldText(search)
	local key = search.key
	if search.commodity then
		return ("has %s full %s units %d"):format(tostring(C_AuctionHouse.HasSearchResults(key)),
			tostring(C_AuctionHouse.HasFullCommoditySearchResults(key.itemID)),
			C_AuctionHouse.GetCommoditySearchResultsQuantity(key.itemID))
	end
	return ("has %s full %s units %d"):format(tostring(C_AuctionHouse.HasSearchResults(key)),
		tostring(C_AuctionHouse.HasFullItemSearchResults(key)), C_AuctionHouse.GetItemSearchResultsQuantity(key))
end

local function SameKey(a, b)
	return a.itemID == b.itemID and a.itemLevel == b.itemLevel and a.itemSuffix == b.itemSuffix
		and a.battlePetSpeciesID == b.battlePetSpeciesID
end

-- Whether the house holds an answer for the search: nothing loaded with more to come is none.
local function Loaded(search)
	local key = search.key
	if not C_AuctionHouse.HasSearchResults(key) then
		return false
	end
	if search.commodity then
		return C_AuctionHouse.HasFullCommoditySearchResults(key.itemID)
			or C_AuctionHouse.GetCommoditySearchResultsQuantity(key.itemID) > 0
	end
	return C_AuctionHouse.HasFullItemSearchResults(key) or C_AuctionHouse.GetItemSearchResultsQuantity(key) > 0
end

local SendSearch

local function Answer(search)
	if not search.answered then
		Pages.Trace(("%s answered: %s"):format(KeyText(search.key), HeldText(search)))
	end
	search.answered = true
	search.read(search.key)
end

local function GiveUp(asker, search)
	Pages.Trace(("%s %s given up after %d sent, %ds"):format(asker, KeyText(search.key), search.tries, time() - search.startedAt))
	searches[asker] = nil
	search.read(nil)
end

-- No answer yet: asked again, or given up, read(nil).
local function Again(asker, search)
	if search.tries < SEARCH_TRIES and time() - search.startedAt < SEARCH_WAIT * SEARCH_TRIES then
		SendSearch(asker)
	else
		GiveUp(asker, search)
	end
end

function SendSearch(asker)
	local search = searches[asker]
	if not search or search.answered then
		return
	end
	local info = C_AuctionHouse.GetItemKeyInfo(search.key)
	local waited = time() - search.startedAt
	local noInfo = not info and not (search.knownCommodity ~= nil and waited >= INFO_WAIT)
	if noInfo or not C_AuctionHouse.IsThrottledMessageSystemReady() then
		if waited >= SEARCH_WAIT * SEARCH_TRIES then
			GiveUp(asker, search)
			return
		end
		-- AUCTION_HOUSE_THROTTLED_SYSTEM_READY or ITEM_KEY_ITEM_INFO_RECEIVED sends it, or failing those a second.
		if not search.traced then
			search.traced = true
			Pages.Trace(("%s %s waits: %s"):format(asker, KeyText(search.key), noInfo and "no item key info" or "server not ready"))
		end
		if not search.waiting then
			search.waiting = true
			C_Timer.After(1, function()
				if searches[asker] == search and search.waiting then
					search.waiting = false
					SendSearch(asker)
				end
			end)
		end
		return
	end
	search.waiting = false
	if info then
		search.commodity = info.isCommodity
	else
		search.commodity = search.knownCommodity
	end
	search.tries, search.sentAt = search.tries + 1, time()
	Pages.Trace(("%s %s sent, try %d, %s%s"):format(asker, KeyText(search.key), search.tries,
		search.commodity and "commodity" or "item", info and "" or ", no item key info"))
	search.send(search.key, search.commodity)
	local sentAt = search.sentAt
	local function Check()
		if searches[asker] ~= search or search.answered or search.sentAt ~= sentAt then
			return
		end
		if time() - sentAt < SEARCH_WAIT then
			C_Timer.After(2, Check)
		elseif Loaded(search) then
			Answer(search) -- answered under a key the event did not name
		else
			Pages.Trace(("%s no answer in %ds: %s"):format(KeyText(search.key), SEARCH_WAIT, HeldText(search)))
			Again(asker, search)
		end
	end
	C_Timer.After(2, Check)
end

-- Asks what is up for an item key for `asker` (a page's name), in place of what it asked
-- before: send(key, commodity) sends the search; read(key) reads the answer, and every update to it
-- after, read(nil) when none came. commodity, when the asker knows it (true or false), lets
-- the search go without the game's item key info.
function Pages:Search(asker, key, send, read, commodity)
	searches[asker] = { key = key, send = send, read = read, tries = 0, startedAt = time(), knownCommodity = commodity }
	SendSearch(asker)
end

-- Stops reading what was asked for `asker`.
function Pages:StopSearch(asker)
	searches[asker] = nil
end

local searchEvents = CreateFrame("Frame")
for _, event in ipairs({ "COMMODITY_SEARCH_RESULTS_UPDATED", "ITEM_SEARCH_RESULTS_UPDATED",
	"AUCTION_HOUSE_THROTTLED_SYSTEM_READY", "ITEM_KEY_ITEM_INFO_RECEIVED", "AUCTION_HOUSE_CLOSED" }) do
	searchEvents:RegisterEvent(event)
end
searchEvents:SetScript("OnEvent", function(_, event, arg1)
	if event == "AUCTION_HOUSE_CLOSED" then
		wipe(searches)
		return
	end
	for asker, search in pairs(searches) do
		if event == "AUCTION_HOUSE_THROTTLED_SYSTEM_READY" or event == "ITEM_KEY_ITEM_INFO_RECEIVED" then
			if search.waiting then
				search.waiting = false
				SendSearch(asker)
			end
		elseif search.sentAt and not search.answered and event == "ITEM_SEARCH_RESULTS_UPDATED" and not search.commodity
			and arg1.itemID == search.key.itemID and not SameKey(arg1, search.key) then
			-- The item's, under another key: the wait's end reads it if the house holds the one asked.
			Pages.Trace(("%s answered as %s"):format(KeyText(search.key), KeyText(arg1)))
		elseif search.sentAt and search.commodity == (event == "COMMODITY_SEARCH_RESULTS_UPDATED")
			and (search.commodity and arg1 == search.key.itemID or not search.commodity and SameKey(arg1, search.key)) then
			if search.answered or Loaded(search) then
				Answer(search)
			else
				Pages.Trace(("%s answer with nothing loaded: %s"):format(KeyText(search.key), HeldText(search)))
				Again(asker, search)
			end
		end
	end
end)
