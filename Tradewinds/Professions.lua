-- Tradewinds on the game's profession window: under the selected recipe's reagents, what
-- one craft costs and makes at the auction house, priced as the Crafting tab prices it, and
-- a Search button that puts its reagents on the shopping list. Made only without
-- Auctionator, which adds its own there.
-- The frame is Tradewinds' own, a child of the game's recipe form; the form's Init, hooked
-- with hooksecurefunc, is all that is touched of it.
local _, ns = ...
local Market, W = ns.Market, ns.Widgets

local Professions = {}
ns.Professions = Professions

local panel, form

-- The reagent of a recipe that has no price, or nil.
local function Unpriced(recipe)
	for _, line in ipairs(Market:Reagents(recipe)) do
		if not line.unit then
			return Market:ItemName(line.item) or tostring(line.item)
		end
	end
end

-- What one craft makes at the usual prices: the product's after the cut, less the reagents'
-- (Market:CraftCost's usual). Nil without a usual price for either.
function Professions.UsualProfit(recipe)
	local sell = Market:UsualIn(ns.ActiveHouseKey(), recipe.product)
	local cost = Market:CraftCost(recipe, true)
	return sell and cost and sell * recipe.made * (1 - Market:Cut()) - cost or nil
end

-- Profit against the usual: "+20% vs usual", or the usual profit itself when that is none
-- or a loss, which a percent cannot be taken of.
local function AgainstUsual(profit, usual)
	if not usual then
		return ""
	elseif usual <= 0 then
		return (" (usual %s)"):format(W.SignedMoney(usual))
	end
	return (" (%s vs usual)"):format(W.SignedPercent(profit / usual - 1))
end

-- What one craft of a recipe costs and makes: a line for each.
function Professions.Text(recipe)
	local evaluated = Market:Evaluate(recipe)
	local lines = {}
	lines[1] = evaluated.cost and ("To craft: %s"):format(W.Money(evaluated.cost))
		or ("To craft: no price for %s"):format(Unpriced(recipe) or "a reagent")
	if not evaluated.sell then
		lines[2] = "Profit: none listed"
	elseif evaluated.profit then
		lines[2] = ("Profit: %s%s"):format(W.SignedMoney(evaluated.profit),
			AgainstUsual(evaluated.profit, Professions.UsualProfit(recipe)))
	end
	return table.concat(lines, "\n")
end

-- The reagents bought at the auction house for this many crafts: { { name, count, id }, ... }.
function Professions.Wanted(recipe, crafts)
	local wanted = W.ReagentsToBuy(recipe)
	for _, want in ipairs(wanted) do
		want[2] = want[2] * crafts
	end
	return wanted
end

local function Recipe()
	local info = form:GetRecipeInfo()
	return info and Market:RecipeOfSpell(info.recipeID)
end

-- The crafts asked for in the window's own count box, at least one.
local function Crafts()
	local box = ProfessionsFrame.CraftingPage.CreateMultipleInputBox
	return math.max(1, box and tonumber(box:GetValue()) or 1)
end

function Professions:Update()
	if not panel then
		return
	end
	local recipe = Recipe()
	panel:SetShown(recipe ~= nil)
	if not recipe then
		return
	end
	local optional = form.OptionalReagents
	panel:ClearAllPoints()
	panel:SetPoint("TOPLEFT", optional and optional:IsShown() and optional or form.Reagents, "BOTTOMLEFT", 0, -8)
	panel.text:SetText(self.Text(recipe))
end

-- Adds the panel the first time the profession window opens.
function Professions:Attach()
	if panel or Auctionator ~= nil or not ProfessionsFrame then
		return
	end
	form = ProfessionsFrame.CraftingPage.SchematicForm
	panel = CreateFrame("Frame", nil, form)
	panel:SetSize(300, 36)
	panel.text = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	panel.text:SetPoint("TOPLEFT")
	panel.text:SetJustifyH("LEFT")

	local search = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
	search:SetSize(80, 22)
	search:SetPoint("TOPRIGHT", 0, 4)
	search:SetText("Search")
	search:SetScript("OnClick", function()
		local recipe = Recipe()
		if recipe then
			W.Shop(Professions.Wanted(recipe, Crafts()))
		end
	end)
	search:SetScript("OnEnter", function(self)
		W.ShowTip(self, "Search", "Puts its reagents from the auction house on the shopping list, "
			.. "for as many crafts as the count beside Create All.")
	end)
	search:SetScript("OnLeave", GameTooltip_Hide)
	panel.search = search

	hooksecurefunc(form, "Init", function()
		Professions:Update()
	end)
	panel:SetScript("OnShow", function()
		Professions:Update()
	end)
	self:Update()
end
