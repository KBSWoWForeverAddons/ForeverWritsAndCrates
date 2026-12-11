-- Forever Writs and Crates: Auction House side panel & SearchBar toggle button.
-- Provides Crates tab (cost/favor) and Writs tab (sortable by Fastest Travel or Cheapest),
-- with one-click AH Browse-list display, material highlighting, and quantity pre-fill.
local _, FWC = ...

local Panel = {}
FWC.AuctionPanel = Panel

local PANEL_WIDTH = 400
local ROW_HEIGHT = 58
local TAB_PADDING = 20
local MIN_TAB_WIDTH = 74
local TAB_GAP = 12

local COLOR_ACCEPTED = { 1, 0.82, 0 }
local COLOR_TURNED_IN = { 0.5, 0.5, 0.5 }

local panelFrame, toggleBtn, lastRepResult, lastFavorResult
local lastListKey = nil

--------------------------------------------------------------------------------
-- Shared Formatting Helpers (also used by Tooltips.lua)
--------------------------------------------------------------------------------
local function QuoteShort(q)
	if q and q.cost then return FWC.FormatMoney(q.cost) end
	if not q or q.unknown then return "unknown" end
	if q.listed and q.short then return string.format("%d/%d listed", q.count - q.short, q.count) end
	return "not listed"
end

local function QuoteDetail(q)
	if q.cost then
		local src = (q.source == "auctionator") and ("Auctionator, " .. FWC.SeenText(q.seenDays))
			or (q.exact and "exact" or "estimate")
		local s = FWC.FormatMoney(q.cost) .. " (" .. src .. ")"
		if q.surplus and q.surplus > 0 then s = s .. ", " .. q.surplus .. " extra" end
		return s
	elseif q.unknown then
		return "unknown (not scanned)"
	elseif q.listed then
		return string.format("only %d listed (%d missing)", q.count - q.short, q.short)
	end
	return "not listed"
end

local function ItemWithOwned(itemID, count)
	local text = string.format("%d x %s", count, FWC.ItemName(itemID))
	local inBag = FWC.BagCount(itemID)
	local inMail = FWC.InMailCount and FWC.InMailCount(itemID) or 0
	if inBag > 0 and inMail > 0 then
		text = text .. string.format(" (have %d + %d mail)", inBag, inMail)
	elseif inBag > 0 then
		text = text .. string.format(" (have %d)", inBag)
	elseif inMail > 0 then
		text = text .. string.format(" (%d in mail)", inMail)
	end
	return text
end

function Panel.AddCrateTooltipLines(tip, row)
	local minLvl = FWC.CrateMinLevel(row.crate)
	if minLvl > 1 then
		if FWC.CrateMeetsLevel(row.crate) then
			tip:AddLine(string.format("Requires level %d", minLvl), 0.7, 0.7, 0.7)
		else
			tip:AddLine(string.format("Requires level %d (you are level %d)", minLvl, FWC.Writs.PlayerLevel()), 1, 0.25, 0.25)
		end
	end
	local bp = row.bagProgress
	if bp and bp.bagCount > 0 then
		if bp.remaining > 0 then
			tip:AddLine(string.format("In your bags: %d crate(s) — %d covered (bags/mail), %d still need mats",
				bp.bagCount, bp.covered, bp.remaining), 1, 0.85, 0.25, true)
		else
			tip:AddLine(string.format("In your bags: %d crate(s) — all covered by bags/AH mail!", bp.bagCount), 0.25, 1, 0.4, true)
		end
	end
	if row.bagCount and row.bagCount > 0 then
		tip:AddLine(string.format("In bags: %d unfilled crate%s", row.bagCount, row.bagCount == 1 and "" or "s"), 0.25, 1, 0.5)
	end
	if row.ownedMode then
		if row.perFavor then
			tip:AddLine(string.format("Fill per favor: %s%s / favor",
				row.estimate and "~" or "", FWC.FormatMoney(row.perFavor)), 1, 0.82, 0)
		end
	else
		if row.totalPerFavor then
			tip:AddLine(string.format("Total per favor: %s%s / favor",
				row.estimate and "~" or "", FWC.FormatMoney(row.totalPerFavor)), 1, 0.82, 0)
		end
		if row.total then
			tip:AddLine(string.format("Total %s = crate %s + fill %s",
				FWC.FormatMoney(row.total), QuoteShort(row.crateQuote), QuoteShort(row.fill)), 0.9, 0.9, 0.9, true)
		end
	end
	tip:AddLine("Fill options:", 1, 0.82, 0)
	for _, q in ipairs(row.bundles or {}) do
		local best = (q == row.fill and q.cost ~= nil)
		if best then
			tip:AddDoubleLine(ItemWithOwned(q.item, q.count), QuoteDetail(q), 0.1, 1, 0.1, 0.1, 1, 0.1)
		else
			tip:AddDoubleLine(ItemWithOwned(q.item, q.count), QuoteDetail(q), 0.9, 0.9, 0.9, 0.7, 0.7, 0.7)
		end
	end
end

function Panel.AddWritTooltipLines(tip, row)
	if FWC.Writs.IsAccepted(row.writ) then
		tip:AddLine("Quest accepted (in your quest log)", 1, 0.82, 0)
	end
	if FWC.Writs.IsCompleted(row.writ) then
		tip:AddLine("Already completed (one-time quest)", 1, 0.25, 0.25)
	end
	local minLvl = FWC.Writs.MinLevel(row.writ)
	if minLvl > 1 then
		if FWC.Writs.MeetsLevel(row.writ) then
			tip:AddLine(string.format("Requires level %d", minLvl), 0.7, 0.7, 0.7)
		else
			tip:AddLine(string.format("Requires level %d (you are level %d)", minLvl, FWC.Writs.PlayerLevel()), 1, 0.25, 0.25)
		end
	end
	local safety = FWC.Writs.ZoneSafety(row.writ)
	if safety and safety.rank >= 2 then
		tip:AddLine(string.format("Zone safety: %s (lvl %d+ zone)", safety.label, safety.minLevel), safety.r, safety.g, safety.b)
	end
	if row.goldReward and row.goldReward > 0 then
		tip:AddLine("Gold reward: up to " .. FWC.FormatMoney(row.goldReward), 1, 0.82, 0)
	end
	if row.bagHopSecs then
		local nearName = row.bagHopAnchor and row.bagHopAnchor.loc and row.bagHopAnchor.loc.zoneName or "bag writ"
		tip:AddLine(string.format("Hop from bag writ (%s): +%s", nearName, FWC.FormatTime(row.bagHopSecs)), 0.25, 1, 0.5)
	end
	if row.travelSecs then
		tip:AddLine(string.format("Est. travel time: ~%s (all flights & boats assumed)", FWC.FormatTime(row.travelSecs)), 0.4, 0.9, 1)
	end
	if row.perHundred then
		if row.perHundred < 0 then
			tip:AddLine(string.format("Net profit per 100 rep: %s+%s", row.estimate and "~" or "", FWC.FormatMoney(math.abs(row.perHundred))), 0.25, 1, 0.5)
		else
			tip:AddLine(string.format("Net cost per 100 rep: %s%s", row.estimate and "~" or "", FWC.FormatMoney(row.perHundred)), 1, 0.82, 0)
		end
	end
	if row.total then
		if row.goldReward and row.goldReward > 0 then
			tip:AddLine(string.format("Upfront %s (writ %s + items %s) -> Net %s",
				FWC.FormatMoney(row.grossTotal), QuoteShort(row.writQuote), QuoteShort(row.fill), FWC.FormatNetCost(row.total)), 0.9, 0.9, 0.9, true)
		else
			tip:AddLine(string.format("Total %s = writ %s + items %s",
				FWC.FormatMoney(row.total), QuoteShort(row.writQuote), QuoteShort(row.fill)), 0.9, 0.9, 0.9, true)
		end
	end
	tip:AddLine("Required items:", 1, 0.82, 0)
	for _, q in ipairs(row.needs or {}) do
		local r, g, b = q.cost and 0.1 or 0.9, q.cost and 1 or 0.9, q.cost and 0.1 or 0.9
		tip:AddDoubleLine(ItemWithOwned(q.item, q.count), QuoteDetail(q), r, g, b, r, g, b)
	end
	local where = FWC.Writs.TurnInText(row.writ)
	tip:AddLine("Hand in: " .. where, 0.85, 0.85, 0.85, true)
end

--------------------------------------------------------------------------------
-- Row Building & Sorting
--------------------------------------------------------------------------------
local function ActiveTab()
	return (FWC.db and FWC.db.panelTab == "crates") and "crates" or "writs"
end

local SORT_CYCLE = { fastest = "nearbags", nearbags = "cheapest", cheapest = "fastest" }
local SORT_LABELS = { fastest = "Sort: Fast", nearbags = "Sort: Bags", cheapest = "Sort: Cost" }

local function WritSortMode()
	local m = FWC.db and FWC.db.writSort
	if m == "cheapest" or m == "nearbags" then return m end
	return "fastest"
end

local function CrateMode()
	return (FWC.db and FWC.db.crateMode == "bags") and "bags" or "all"
end

local lastBagAnchorCount = 0
local lastOwnedWritCount = 0

local function BuildRows()
	local book = FWC.Prices()
	if ActiveTab() == "crates" then
		if CrateMode() == "bags" then
			return FWC.Valuation.EvaluateOwnedCrates(book)
		end
		return FWC.Valuation.EvaluateAllCrates(book)
	end

	local allRows = FWC.Valuation.EvaluateAllWrits(book)
	local startPt = FWC.Travel.PlayerPoint()
	local mode = WritSortMode()
	local bagInfo = FWC.RoutePlanner.GetOwnedWritAnchors()
	lastBagAnchorCount = (bagInfo and #bagInfo.anchors) or 0
	lastOwnedWritCount = 0
	if bagInfo and bagInfo.ownedIDs then
		for _ in pairs(bagInfo.ownedIDs) do lastOwnedWritCount = lastOwnedWritCount + 1 end
	end

	local rows = {}
	for _, r in ipairs(allRows) do
		r.isOwnedWrit = bagInfo.ownedIDs[r.writ.id] or false
		if r.isOwnedWrit then
			r.missingItems = FWC.RoutePlanner.MissingItemCount(r.writ)
		end
		if r.isOwnedWrit or FWC.Writs.MatchesContinent(r.writ) then
			r.travelSecs = FWC.RoutePlanner.EstimateWritTravelSecs(r.writ, startPt)
			if mode == "nearbags" and lastBagAnchorCount > 0 then
				r.bagHopSecs, r.bagHopAnchor = FWC.RoutePlanner.MinTravelFromAnchors(r.writ, bagInfo)
			end
			rows[#rows + 1] = r
		end
	end

	local receipt = FWC.Valuation.EvaluateReceipt(book, FWC.EligibleCrates())
	rows[#rows + 1] = receipt

	local function OwnedPriority(r)
		if r.isOwnedWrit and (r.missingItems or 0) > 0 then return 1 end
		if r.isOwnedWrit then return 2 end
		return 3
	end

	local function CanDoWrit(r)
		return (r.kind == "writ") and (r.score ~= nil)
			and not r.isOwnedWrit and not FWC.Writs.IsCompleted(r.writ) and FWC.Writs.MeetsLevel(r.writ)
			and FWC.Writs.IsZoneSafe(r.writ)
	end

	if mode == "nearbags" and lastBagAnchorCount > 0 then
		table.sort(rows, function(a, b)
			local oa, ob = OwnedPriority(a), OwnedPriority(b)
			if oa ~= ob then return oa < ob end
			if oa < 3 then
				local sa = a.score or a.fillScore or math.huge
				local sb = b.score or b.fillScore or math.huge
				if sa ~= sb then return sa < sb end
				return a.id < b.id
			end
			local aBuy = CanDoWrit(a) and (a.bagHopSecs ~= nil)
			local bBuy = CanDoWrit(b) and (b.bagHopSecs ~= nil)
			if aBuy ~= bBuy then return aBuy end
			if aBuy and bBuy then
				if math.abs(a.bagHopSecs - b.bagHopSecs) > 10 then
					return a.bagHopSecs < b.bagHopSecs
				end
				return (a.score or math.huge) < (b.score or math.huge)
			end
			local ha, hb = a.bagHopSecs or math.huge, b.bagHopSecs or math.huge
			if ha ~= hb then return ha < hb end
			return (a.score or math.huge) < (b.score or math.huge)
		end)
	elseif mode == "fastest" or (mode == "nearbags" and lastBagAnchorCount == 0) then
		table.sort(rows, function(a, b)
			local oa, ob = OwnedPriority(a), OwnedPriority(b)
			if oa ~= ob then return oa < ob end
			if oa < 3 then
				local sa = a.score or a.fillScore or math.huge
				local sb = b.score or b.fillScore or math.huge
				if sa ~= sb then return sa < sb end
				return a.id < b.id
			end
			local aAvail = CanDoWrit(a) and (a.travelSecs ~= nil)
			local bAvail = CanDoWrit(b) and (b.travelSecs ~= nil)
			if aAvail ~= bAvail then return aAvail end
			if aAvail and bAvail then
				local ea = a.travelSecs / math.max(1, (a.rep or 175) / 100)
				local eb = b.travelSecs / math.max(1, (b.rep or 175) / 100)
				if math.abs(ea - eb) > 5 then return ea < eb end
				return (a.score or math.huge) < (b.score or math.huge)
			end
			local ra = a.travelSecs or math.huge
			local rb = b.travelSecs or math.huge
			if ra ~= rb then return ra < rb end
			return (a.score or math.huge) < (b.score or math.huge)
		end)
	else
		table.sort(rows, function(a, b)
			local oa, ob = OwnedPriority(a), OwnedPriority(b)
			if oa ~= ob then return oa < ob end
			if oa < 3 then
				local sa = a.score or a.fillScore or math.huge
				local sb = b.score or b.fillScore or math.huge
				if sa ~= sb then return sa < sb end
				return a.id < b.id
			end
			local aAvail = (a.kind == "receipt" and a.score ~= nil) or CanDoWrit(a)
			local bAvail = (b.kind == "receipt" and b.score ~= nil) or CanDoWrit(b)
			if aAvail ~= bAvail then return aAvail end
			local sa = a.score or a.fillScore or math.huge
			local sb = b.score or b.fillScore or math.huge
			if sa ~= sb then return sa < sb end
			return a.id < b.id
		end)
	end
	return rows
end

--------------------------------------------------------------------------------
-- Row Rendering & Interaction
--------------------------------------------------------------------------------
local function ShowRowTooltip(btn)
	local row = btn.row
	if not row or not GameTooltip then return end
	local tip = GameTooltip
	tip:SetOwner(btn, "ANCHOR_RIGHT")
	local r, g, b = FWC.QualityColor(row.quality)
	tip:AddLine(FWC.ItemName(row.id), r, g, b)
	if row.kind == "crate" then
		if row.favor then tip:AddLine(string.format("Gives %d %s", row.favor, FWC.FavorName()), 1, 0.82, 0) end
		tip:AddLine(" ")
		Panel.AddCrateTooltipLines(tip, row)
		tip:AddLine(" ")
		tip:AddLine("Left-click: show crate & materials in AH list (auto pre-fills qty).", 0.6, 0.8, 1, true)
		tip:AddLine("Right-click: exact price check for this crate.", 0.6, 0.6, 0.6, true)
	elseif row.kind == "writ" then
		if row.rep then tip:AddLine(string.format("Gives %d reputation with %s", row.rep, FWC.Rep.FactionName()), 1, 0.82, 0) end
		tip:AddLine(" ")
		Panel.AddWritTooltipLines(tip, row)
		tip:AddLine(" ")
		tip:AddLine("Left-click: show writ & required item in AH list (auto pre-fills qty).", 0.6, 0.8, 1, true)
		tip:AddLine("Right-click: exact price check for this writ.", 0.6, 0.6, 0.6, true)
	elseif row.kind == "receipt" then
		tip:AddLine(string.format("Gives %d reputation (15 %s + empty crate, Friendly+)", row.rep, FWC.FavorName()), 1, 0.82, 0, true)
		if row.total then
			tip:AddLine(string.format("Est. per receipt: %s (%s / 100 rep)", FWC.FormatMoney(row.total), FWC.FormatMoney(row.perHundred)), 0.9, 0.9, 0.9)
		end
		if lastRepResult and lastRepResult.receipts and not lastRepResult.receipts.locked and (lastRepResult.receipts.rep or 0) > 0 then
			local rp = lastRepResult.receipts
			tip:AddLine(" ")
			tip:AddLine(string.format("For your %s goal (%d receipts): %s%s",
				FWC.Rep.StandingLabel(lastRepResult.targetStanding),
				rp.receiptsNeeded or 0,
				rp.estimate and "~" or "",
				FWC.FormatMoney(rp.cost)), 0.25, 1, 0.5, true)
		end
		tip:AddLine(" ")
		tip:AddLine("Click: open full Forged Delivery Receipt shopping list in Planner.", 0.6, 0.8, 1, true)
	end
	tip:Show()
end

local function OnRowClick(row, mouse)
	if not row then return end
	if row.kind == "receipt" then
		if FWC.PlannerWindow and FWC.PlannerWindow.OpenWithPlan then
			FWC.PlannerWindow.OpenWithPlan("receipts")
		elseif FWC.PlannerWindow then
			FWC.PlannerWindow.Show()
		end
		return
	end
	local entry = (row.kind == "writ") and row.writ or row.crate
	if mouse == "RightButton" then
		FWC.Scanner.StartExact(entry)
	else
		local wantedCount = (row.kind == "crate" and row.bagProgress and row.bagProgress.remaining > 1)
			and row.bagProgress.remaining or nil
		FWC.Scanner.ShowInAuctionHouse(entry, wantedCount)
	end
	Panel.Refresh()
end

local function InitRow(btn, row)
	if not btn.Icon then
		btn:SetHeight(ROW_HEIGHT)
		btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
		btn.Icon = btn:CreateTexture(nil, "ARTWORK")
		btn.Icon:SetSize(36, 36)
		btn.Icon:SetPoint("LEFT", btn, "LEFT", 4, 0)

		btn.RightTop = btn:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		btn.RightTop:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -6, -4)
		btn.RightTop:SetJustifyH("RIGHT")
		btn.RightTop:SetWordWrap(false)

		btn.Name = btn:CreateFontString(nil, "ARTWORK", "GameFontNormal")
		btn.Name:SetPoint("TOPLEFT", btn.Icon, "TOPRIGHT", 6, 2)
		btn.Name:SetPoint("RIGHT", btn.RightTop, "LEFT", -6, 0)
		btn.Name:SetJustifyH("LEFT")
		btn.Name:SetWordWrap(false)

		btn.Line2 = btn:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
		btn.Line2:SetPoint("TOPLEFT", btn.Name, "BOTTOMLEFT", 0, -3)
		btn.Line2:SetPoint("RIGHT", btn, "RIGHT", -6, 0)
		btn.Line2:SetJustifyH("LEFT")
		btn.Line2:SetWordWrap(false)

		btn.Line3 = btn:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
		btn.Line3:SetPoint("TOPLEFT", btn.Line2, "BOTTOMLEFT", 0, -2)
		btn.Line3:SetPoint("RIGHT", btn, "RIGHT", -6, 0)
		btn.Line3:SetJustifyH("LEFT")
		btn.Line3:SetWordWrap(false)
		btn.Line3:SetTextColor(0.7, 0.7, 0.7)

		btn:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
		btn:SetScript("OnClick", function(self, mouse) OnRowClick(self.row, mouse) end)
		btn:SetScript("OnEnter", ShowRowTooltip)
		btn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	end

	btn.row = row
	local info = FWC.ItemInfo(row.id)
	local r, g, b = FWC.QualityColor(row.quality)

	if row.kind == "writ" then
		local completed = FWC.Writs.IsCompleted(row.writ)
		local meetsLvl = FWC.Writs.MeetsLevel(row.writ)
		local safety = FWC.Writs.ZoneSafety(row.writ)
		if FWC.Writs.IsAccepted(row.writ) or row.isOwnedWrit then
			r, g, b = unpack(COLOR_ACCEPTED)
		elseif completed then
			r, g, b = unpack(COLOR_TURNED_IN)
		elseif not meetsLvl then
			r, g, b = 0.75, 0.35, 0.35
		elseif safety and not safety.safe then
			r, g, b = safety.r, safety.g, safety.b
		end
		btn.Icon:SetTexture(info.icon or FWC.WRIT_ICON)
		local namePrefix = ""
		if row.isOwnedWrit then
			if (row.missingItems or 0) > 0 then
				namePrefix = "|cffffd100[Bag - Fill]|r "
			else
				namePrefix = "|cff40ff40[Bag - Ready]|r "
			end
		elseif completed then
			namePrefix = "|cff888888[Done]|r "
		elseif not meetsLvl then
			namePrefix = string.format("|cffff4444[Lvl %d]|r ", FWC.Writs.MinLevel(row.writ))
		elseif safety and not safety.safe then
			namePrefix = string.format("%s[%s]|r ", safety.hex, safety.label)
		end
		btn.Name:SetText(namePrefix .. (info.name or ("#" .. row.id)))
		btn.Name:SetTextColor(r, g, b)

		local priceStr = "-"
		if row.perHundred then
			local money = (row.estimate and "~" or "") .. FWC.FormatMoney(row.perHundred) .. "/100"
			priceStr = (row.perHundred <= 0) and ("|cff40ff40" .. money .. "|r") or money
		end
		local timeStr
		if row.bagHopSecs and WritSortMode() == "nearbags" and not row.isOwnedWrit then
			timeStr = "|cff40ff80+" .. FWC.FormatTime(row.bagHopSecs) .. "|r  "
		else
			timeStr = row.travelSecs and ("|cff66ddff" .. FWC.FormatTime(row.travelSecs) .. "|r  ") or ""
		end
		btn.RightTop:SetText(timeStr .. priceStr)

		if row.total then
			if row.goldReward and row.goldReward > 0 then
				btn.Line2:SetText(string.format("Net %s = writ %s + item %s - %s",
					FWC.FormatMoney(row.total), QuoteShort(row.writQuote), QuoteShort(row.fill), FWC.FormatMoney(row.goldReward)))
			else
				btn.Line2:SetText(string.format("Total %s = writ %s + item %s",
					FWC.FormatMoney(row.total), QuoteShort(row.writQuote), QuoteShort(row.fill)))
			end
		else
			local rewardNote = (row.goldReward and row.goldReward > 0) and string.format(" (reward up to %s)", FWC.FormatMoney(row.goldReward)) or ""
			btn.Line2:SetText(string.format("Writ %s, item %s%s", QuoteShort(row.writQuote), QuoteShort(row.fill), rewardNote))
		end

		local needParts = {}
		for _, q in ipairs(row.needs) do needParts[#needParts + 1] = string.format("%dx %s", q.count, FWC.ItemName(q.item)) end
		local loc = FWC.Writs.Location(row.writ)
		btn.Line3:SetText(table.concat(needParts, ", ") .. "  |  " .. (loc and FWC.Writs.LocationText(loc) or "Unknown zone"))

	elseif row.kind == "crate" then
		btn.Icon:SetTexture(info.icon or FWC.CRATE_ICON)
		local bp = row.bagProgress
		local meetsLvl = FWC.CrateMeetsLevel(row.crate)
		local namePrefix = ""
		if not meetsLvl then
			namePrefix = string.format("|cffff4444[Lvl %d]|r ", FWC.CrateMinLevel(row.crate))
			r, g, b = 0.75, 0.35, 0.35
		end
		if bp and bp.bagCount > 0 then
			if bp.remaining > 0 then
				namePrefix = namePrefix .. string.format("|cffffd100[%d to fill]|r ", bp.remaining)
			else
				namePrefix = namePrefix .. string.format("|cff40ff40[%d Ready]|r ", bp.bagCount)
				if meetsLvl then r, g, b = 0.55, 0.85, 0.55 end
			end
		elseif row.bagCount and row.bagCount > 0 then
			namePrefix = namePrefix .. ((row.bagCount > 1)
				and string.format("|cff40ff40[In Bag x%d]|r ", row.bagCount)
				or "|cff40ff40[In Bag]|r ")
		end
		btn.Name:SetText(namePrefix .. (info.name or ("#" .. row.id)))
		btn.Name:SetTextColor(r, g, b)
		if row.ownedMode then
			btn.RightTop:SetText(row.perFavor and ((row.estimate and "~" or "") .. FWC.FormatMoney(row.perFavor) .. "/fav") or "-")
			btn.Line2:SetText("Best fill: " .. (row.fill and QuoteDetail(row.fill) or "unknown"))
		else
			btn.RightTop:SetText(row.totalPerFavor and ((row.estimate and "~" or "") .. FWC.FormatMoney(row.totalPerFavor) .. "/fav") or "-")
			if row.total then
				btn.Line2:SetText(string.format("Total %s = crate %s + fill %s",
					FWC.FormatMoney(row.total), QuoteShort(row.crateQuote), QuoteShort(row.fill)))
			else
				btn.Line2:SetText(string.format("Crate %s, fill %s", QuoteShort(row.crateQuote), QuoteShort(row.fill)))
			end
		end
		if row.fill and row.fill.item then
			btn.Line3:SetText("Fill: " .. ItemWithOwned(row.fill.item, row.fill.count))
		else
			btn.Line3:SetText("")
		end

	else -- receipt
		if FWC.Rep.RepToReceipts() > 0 then r, g, b = unpack(COLOR_TURNED_IN) end
		btn.Icon:SetTexture(info.icon or FWC.RECEIPT_ICON)
		btn.Name:SetText(info.name or "Forged Delivery Receipt")
		btn.Name:SetTextColor(r, g, b)
		btn.RightTop:SetText(row.perHundred and ((row.estimate and "~" or "") .. FWC.FormatMoney(row.perHundred) .. "/100") or "-")
		btn.Line2:SetText(row.total and string.format("Total %s (15 favor + empty crate)", FWC.FormatMoney(row.total)) or "Scan crates to price receipts")
		btn.Line3:SetText("Uncertified Scribe (Friendly+) -> +50 rep")
	end
end

--------------------------------------------------------------------------------
-- Frame Construction
--------------------------------------------------------------------------------
local function ResizeTabs(f)
	if not PanelTemplates_TabResize or type(f.Tabs) ~= "table" then return end
	for _, t in ipairs(f.Tabs) do
		pcall(PanelTemplates_TabResize, t, TAB_PADDING, nil, MIN_TAB_WIDTH)
	end
end

local function EnsureButton()
	if toggleBtn or not AuctionHouseFrame then return toggleBtn end
	local ah = AuctionHouseFrame
	-- Parent to TitleContainer (or AuctionHouseFrame) above CloseButton's frame level
	-- so NineSlice / TitleContainer artwork never covers it, on every AH tab.
	local parent = ah.TitleContainer or ah
	local b = CreateFrame("Button", "FWC_AuctionToggleBtn", parent, "UIPanelButtonTemplate")
	b:SetSize(106, 20)
	if ah.CloseButton then
		b:SetPoint("RIGHT", ah.CloseButton, "LEFT", -4, 0)
		b:SetFrameLevel((ah.CloseButton:GetFrameLevel() or 500) + 5)
	else
		b:SetPoint("TOPRIGHT", parent, "TOPRIGHT", -28, -2)
		b:SetFrameLevel(520)
	end
	b:SetText("Writs & Crates")
	b:Show()
	b:SetScript("OnClick", function() Panel.Toggle() end)
	b:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine("Forever Writs and Crates", 1, 0.82, 0)
		GameTooltip:AddLine("Show or hide the Writs & Crates Auction House side panel.", 1, 1, 1, true)
		GameTooltip:Show()
	end)
	b:SetScript("OnLeave", function() GameTooltip:Hide() end)
	toggleBtn = b
	return b
end

local function EnsurePanel()
	if panelFrame or not AuctionHouseFrame then return panelFrame end
	local ah = AuctionHouseFrame

	local f = CreateFrame("Frame", "FWC_AuctionPanel", ah, "ButtonFrameTemplate")
	f:SetWidth(PANEL_WIDTH)
	f:SetPoint("TOPLEFT", ah, "TOPRIGHT", 2, 0)
	f:SetPoint("BOTTOMLEFT", ah, "BOTTOMRIGHT", 2, 0)
	f:SetFrameLevel((ah.GetFrameLevel and ah:GetFrameLevel() or 1) + 10)
	f:EnableMouse(true)
	f:Hide()

	local title = (f.TitleContainer and f.TitleContainer.TitleText) or f.TitleText
	if title then title:SetText("Forever Writs & Crates") end
	if f.SetPortraitToAsset then
		f:SetPortraitToAsset(FWC.CRATE_ICON)
	elseif f.PortraitContainer and f.PortraitContainer.portrait then
		f.PortraitContainer.portrait:SetTexture(FWC.CRATE_ICON)
	end
	if f.CloseButton then
		f.CloseButton:SetScript("OnClick", function() Panel.Hide() end)
	end

	-- Attic: status text + Sort button + Scan button
	local status = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	status:SetPoint("TOPLEFT", f, "TOPLEFT", 64, -28)
	status:SetPoint("RIGHT", f, "RIGHT", -174, 0)
	status:SetHeight(30)
	status:SetJustifyH("LEFT")
	status:SetJustifyV("TOP")
	status:SetWordWrap(true)
	f.Status = status

	local scanBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	scanBtn:SetSize(74, 22)
	scanBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -31)
	scanBtn:SetText("Scan")
	scanBtn:SetScript("OnClick", function()
		if FWC.Scanner.IsRunning() then
			FWC.Scanner.Cancel("Scan stopped.")
		elseif ActiveTab() == "crates" and CrateMode() == "bags" then
			FWC.Scanner.StartQuick("bagcrates")
		elseif ActiveTab() == "crates" then
			FWC.Scanner.StartQuick("crates")
		else
			FWC.Scanner.StartQuick("all")
		end
		Panel.Refresh()
	end)
	scanBtn:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine("Scan Auction House", 1, 0.82, 0)
		if ActiveTab() == "crates" and CrateMode() == "bags" then
			GameTooltip:AddLine("Scans prices for unfilled crates currently in your bags and their fill materials.", 1, 1, 1, true)
		elseif ActiveTab() == "crates" then
			GameTooltip:AddLine("Scans all Waylaid Crates and their fill materials to find the cheapest way to reach your Merchant's Favor goal.", 1, 1, 1, true)
		else
			local cf = FWC.Writs.ContinentFilter()
			if cf == "ek" then
				GameTooltip:AddLine("Scans Eastern Kingdoms Writs (ignoring Kalimdor), Waylaid Crates, and fill materials.", 1, 1, 1, true)
			elseif cf == "kalimdor" then
				GameTooltip:AddLine("Scans Kalimdor Writs (ignoring Eastern Kingdoms), Waylaid Crates, and fill materials.", 1, 1, 1, true)
			else
				GameTooltip:AddLine("Scans all Writs, Waylaid Crates, and their fill materials so you can compare the cheapest and fastest way to reach your reputation goal.", 1, 1, 1, true)
			end
		end
		GameTooltip:Show()
	end)
	scanBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
	f.ScanBtn = scanBtn

	local sortBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	sortBtn:SetSize(84, 22)
	sortBtn:SetPoint("RIGHT", scanBtn, "LEFT", -4, 0)
	sortBtn:SetText("Fastest")
	sortBtn:SetScript("OnClick", function()
		if FWC.db then
			FWC.db.writSort = SORT_CYCLE[WritSortMode()] or "fastest"
		end
		Panel.Refresh()
	end)
	sortBtn:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine("Writ Sort Order", 1, 0.82, 0)
		GameTooltip:AddLine("Click to cycle between:", 1, 1, 1)
		GameTooltip:AddLine("• Sort: Fast — fastest travel from your current location", 0.4, 0.9, 1, true)
		GameTooltip:AddLine("• Sort: Bags — closest in travel time to writs already in your bags/quest log", 0.25, 1, 0.5, true)
		GameTooltip:AddLine("• Sort: Cost — cheapest gold per 100 reputation", 1, 0.85, 0.3, true)
		GameTooltip:Show()
	end)
	sortBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
	f.SortBtn = sortBtn

	local crateModeBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	crateModeBtn:SetSize(84, 22)
	crateModeBtn:SetPoint("RIGHT", scanBtn, "LEFT", -4, 0)
	crateModeBtn:SetText("Show: All")
	crateModeBtn:SetScript("OnClick", function()
		if FWC.db then
			FWC.db.crateMode = (CrateMode() == "bags") and "all" or "bags"
		end
		Panel.Refresh()
	end)
	crateModeBtn:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine("Crate List & Scan Mode", 1, 0.82, 0)
		GameTooltip:AddLine("Click to toggle between:", 1, 1, 1)
		GameTooltip:AddLine("• Show: All — all crates, sorted by total gold / favor (crate + fill)", 0.4, 0.9, 1, true)
		GameTooltip:AddLine("• Show: Bags — only unfilled crates in your bags, sorted by best fill gold / favor (Scan also targets only bag crates)", 0.25, 1, 0.5, true)
		GameTooltip:Show()
	end)
	crateModeBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
	f.CrateModeBtn = crateModeBtn

	-- Bottom bar: Planner button, Bag Route button, Auctionator source info
	local planBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	planBtn:SetSize(88, 22)
	planBtn:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -8, 4)
	planBtn:SetText("Planner")
	planBtn:SetScript("OnClick", function()
		if FWC.PlannerWindow then FWC.PlannerWindow.Toggle() end
	end)
	f.PlanBtn = planBtn

	local bagBtn = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
	bagBtn:SetSize(86, 22)
	bagBtn:SetPoint("RIGHT", planBtn, "LEFT", -4, 0)
	bagBtn:SetText("Bag Route")
	bagBtn:SetScript("OnClick", function()
		local plan = FWC.RoutePlanner.PlanOwnedWrits()
		if #plan.route == 0 then
			FWC.Print("No turn-in ready writs or completed quests found.")
		else
			FWC.RouteGuide.StartPlan(plan, "My Turn-in Route")
			FWC.Print("Started route: %d writ(s)%s (~%s).",
				plan.writCount or #plan.route,
				(plan.questCount and plan.questCount > 0) and string.format(" + %d quest(s)", plan.questCount) or "",
				FWC.FormatTime(plan.secs))
		end
		FWC.RoutePlanner.ReportSkipped(plan)
	end)
	bagBtn:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine("Create Route for Bag Writs", 1, 0.82, 0)
		GameTooltip:AddLine("Calculates the fastest turn-in order for writs currently in your bags/quest log (assumes all flights & boats).", 1, 1, 1, true)
		GameTooltip:Show()
	end)
	bagBtn:SetScript("OnLeave", function() GameTooltip:Hide() end)
	f.BagBtn = bagBtn

	local autoFillChk = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
	autoFillChk:SetSize(20, 20)
	autoFillChk:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 6, 4)
	autoFillChk.Label = autoFillChk:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
	autoFillChk.Label:SetPoint("LEFT", autoFillChk, "RIGHT", 1, 0)
	autoFillChk.Label:SetText("Auto-fill qty")
	autoFillChk:SetScript("OnClick", function(self)
		if FWC.db then
			FWC.db.autoFillQty = self:GetChecked() and true or false
		end
	end)
	autoFillChk:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
		GameTooltip:AddLine("Auto-fill AH Quantity", 1, 0.82, 0)
		GameTooltip:AddLine("When checked, clicking a crate or writ in this panel automatically fills the required material quantity in the Auction House buy box. Uncheck to turn off completely (also toggleable via /fwc autofill).", 1, 1, 1, true)
		GameTooltip:Show()
	end)
	autoFillChk:SetScript("OnLeave", function() GameTooltip:Hide() end)
	f.AutoFillChk = autoFillChk

	local source = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	source:SetPoint("LEFT", autoFillChk.Label, "RIGHT", 8, 0)
	source:SetPoint("RIGHT", bagBtn, "LEFT", -6, 0)
	source:SetJustifyH("LEFT")
	source:SetWordWrap(false)
	source:SetTextColor(0.75, 0.75, 0.75)
	f.Source = source

	-- Tabs below the frame
	local function MakeTab(idx, label, tabKey)
		local t = CreateFrame("Button", "FWC_AuctionPanelTab" .. idx, f, "PanelTabButtonTemplate")
		t:SetID(idx)
		t:SetText(label)
		t:SetScript("OnClick", function()
			if FWC.db then FWC.db.panelTab = tabKey end
			Panel.Refresh()
		end)
		return t
	end
	local tab1 = MakeTab(1, "Writs", "writs")
	tab1:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 20, -28)
	local tab2 = MakeTab(2, "Crates", "crates")
	tab2:SetPoint("LEFT", tab1, "RIGHT", TAB_GAP, 0)
	f.Tabs = { tab1, tab2 }
	f.numTabs = 2
	f.tabPadding, f.minTabWidth = TAB_PADDING, MIN_TAB_WIDTH

	-- Goal header & Writs-vs-Receipts recommendation inside Inset
	local inset = f.Inset or f
	local goalHeader = CreateFrame("Frame", nil, inset, "BackdropTemplate")
	goalHeader:SetPoint("TOPLEFT", inset, "TOPLEFT", 4, -4)
	goalHeader:SetPoint("TOPRIGHT", inset, "TOPRIGHT", -4, -4)
	goalHeader:SetHeight(118)
	goalHeader:SetBackdrop({
		bgFile = "Interface\\BUTTONS\\WHITE8X8",
		edgeFile = "Interface\\BUTTONS\\WHITE8X8",
		edgeSize = 1,
	})
	goalHeader:SetBackdropColor(0.08, 0.08, 0.11, 0.88)
	goalHeader:SetBackdropBorderColor(0.32, 0.32, 0.38, 1)
	f.GoalHeader = goalHeader

	local repNeed = goalHeader:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	repNeed:SetPoint("TOPRIGHT", goalHeader, "TOPRIGHT", -6, -6)
	repNeed:SetJustifyH("RIGHT")
	repNeed:SetWordWrap(false)
	f.RepNeed = repNeed

	local repCurrent = goalHeader:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	repCurrent:SetPoint("TOPLEFT", goalHeader, "TOPLEFT", 6, -6)
	repCurrent:SetPoint("RIGHT", repNeed, "LEFT", -6, 0)
	repCurrent:SetJustifyH("LEFT")
	repCurrent:SetWordWrap(false)
	f.RepCurrent = repCurrent

	local goalLabel = goalHeader:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
	goalLabel:SetPoint("TOPLEFT", goalHeader, "TOPLEFT", 6, -24)
	goalLabel:SetText("Goal:")

	f.GoalRadios = {}
	local prevAnchor = goalLabel
	for idx, st in ipairs(FWC.TARGET_STANDINGS) do
		local r = CreateFrame("CheckButton", nil, goalHeader, "UIRadioButtonTemplate")
		r:SetSize(16, 16)
		if idx == 1 then
			r:SetPoint("LEFT", prevAnchor, "RIGHT", 6, 0)
		else
			r:SetPoint("LEFT", prevAnchor.text, "RIGHT", 8, 0)
		end
		if not r.text then
			r.text = r:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
			r.text:SetPoint("LEFT", r, "RIGHT", 2, 0)
		end
		r.text:SetText(FWC.Rep.StandingLabel(st))
		r.standing = st
		r:SetScript("OnClick", function(self)
			FWC.Rep.SetGoalStanding(self.standing)
		end)
		f.GoalRadios[#f.GoalRadios + 1] = r
		prevAnchor = r
	end

	local contLabel = goalHeader:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
	contLabel:SetPoint("TOPLEFT", goalHeader, "TOPLEFT", 6, -42)
	contLabel:SetText("Zones:")

	local CONTINENT_OPTIONS = {
		{ key = "all", label = "Both" },
		{ key = "ek", label = "Eastern Kingdoms" },
		{ key = "kalimdor", label = "Kalimdor" },
	}
	f.ContinentRadios = {}
	local prevCont = contLabel
	for idx, opt in ipairs(CONTINENT_OPTIONS) do
		local r = CreateFrame("CheckButton", nil, goalHeader, "UIRadioButtonTemplate")
		r:SetSize(16, 16)
		if idx == 1 then
			r:SetPoint("LEFT", prevCont, "RIGHT", 6, 0)
		else
			r:SetPoint("LEFT", prevCont.text, "RIGHT", 10, 0)
		end
		if not r.text then
			r.text = r:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
			r.text:SetPoint("LEFT", r, "RIGHT", 2, 0)
		end
		r.text:SetText(opt.label)
		r.continent = opt.key
		r:SetScript("OnClick", function(self)
			FWC.Writs.SetContinentFilter(self.continent)
		end)
		f.ContinentRadios[#f.ContinentRadios + 1] = r
		prevCont = r
	end

	local recBox = CreateFrame("Button", nil, goalHeader, "BackdropTemplate")
	recBox:SetPoint("TOPLEFT", goalHeader, "TOPLEFT", 4, -62)
	recBox:SetPoint("BOTTOMRIGHT", goalHeader, "BOTTOMRIGHT", -4, 4)
	recBox:SetBackdrop({
		bgFile = "Interface\\BUTTONS\\WHITE8X8",
		edgeFile = "Interface\\BUTTONS\\WHITE8X8",
		edgeSize = 1,
	})
	recBox:SetBackdropColor(0.11, 0.13, 0.16, 0.85)
	recBox:SetBackdropBorderColor(0.24, 0.28, 0.34, 0.9)
	recBox:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")

	recBox.Line1 = recBox:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	recBox.Line1:SetPoint("TOPLEFT", recBox, "TOPLEFT", 6, -4)
	recBox.Line1:SetPoint("RIGHT", recBox, "RIGHT", -6, 0)
	recBox.Line1:SetJustifyH("LEFT")
	recBox.Line1:SetWordWrap(false)

	recBox.Line2 = recBox:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	recBox.Line2:SetPoint("TOPLEFT", recBox.Line1, "BOTTOMLEFT", 0, -2)
	recBox.Line2:SetPoint("RIGHT", recBox, "RIGHT", -6, 0)
	recBox.Line2:SetJustifyH("LEFT")
	recBox.Line2:SetWordWrap(false)

	recBox.Line3 = recBox:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	recBox.Line3:SetPoint("TOPLEFT", recBox.Line2, "BOTTOMLEFT", 0, -2)
	recBox.Line3:SetPoint("RIGHT", recBox, "RIGHT", -6, 0)
	recBox.Line3:SetJustifyH("LEFT")
	recBox.Line3:SetWordWrap(false)

	recBox:SetScript("OnClick", function()
		if not FWC.PlannerWindow then return end
		local res = lastRepResult or FWC.RoutePlanner.PlanForStanding()
		local kind = "fastest"
		if WritSortMode() == "cheapest" then
			kind = (res and res.bestCheapest and res.bestCheapest.method == "receipts") and "receipts" or "cheapest"
		else
			kind = (res and res.bestFastest and res.bestFastest.method == "receipts") and "receipts" or "fastest"
		end
		if FWC.PlannerWindow.OpenWithPlan then
			FWC.PlannerWindow.OpenWithPlan(kind)
		else
			FWC.PlannerWindow.Show()
		end
	end)

	recBox:SetScript("OnEnter", function(self)
		if not GameTooltip then return end
		local tip = GameTooltip
		tip:SetOwner(self, "ANCHOR_RIGHT")
		local res = lastRepResult or FWC.RoutePlanner.PlanForStanding()
		local st = res.status
		tip:AddLine(string.format("%s — Goal: %s", st.name, FWC.Rep.StandingLabel(res.targetStanding)), 1, 0.82, 0)
		local ownedCrates = 0
		for _, c in ipairs(FWC.EligibleCrates()) do ownedCrates = ownedCrates + (FWC.BagCount(c.id) or 0) end
		local ownedReceipts = FWC.BagCount(FWC.RECEIPT_ITEM) or 0
		local ownedFavor = FWC.FavorOwned() or 0
		tip:AddLine(string.format("Owned: %s %s · %d empty crate(s) · %d receipt(s)",
			FWC.FormatNumber(ownedFavor), FWC.FavorName(), ownedCrates, ownedReceipts), 0.85, 0.9, 1, true)
		if res.needRep <= 0 then
			tip:AddLine("Target standing already reached!", 0.25, 1, 0.4)
		else
			tip:AddLine(" ")
			if res.cheapest then
				local upfrontStr = res.cheapest.upfrontCost and (", upfront " .. FWC.FormatMoney(res.cheapest.upfrontCost)) or ""
				tip:AddLine(string.format("Cheapest Writs: %s (%d writs, +%s rep, ~%s%s)%s",
					FWC.FormatNetCost(res.cheapest.cost), res.cheapest.writCount or 0,
					FWC.FormatNumber(res.cheapest.rep), FWC.FormatTime(res.cheapest.secs),
					upfrontStr, res.cheapest.complete and "" or " [Incomplete]"), 1, 0.85, 0.3, true)
			end
			if res.fastest then
				local upfrontStr = res.fastest.upfrontCost and (", upfront " .. FWC.FormatMoney(res.fastest.upfrontCost)) or ""
				tip:AddLine(string.format("Fastest Writs: ~%s (%d writs, +%s rep, %s%s)%s",
					FWC.FormatTime(res.fastest.secs), res.fastest.writCount or 0,
					FWC.FormatNumber(res.fastest.rep), FWC.FormatNetCost(res.fastest.cost),
					upfrontStr, res.fastest.complete and "" or " [Incomplete]"), 0.4, 0.9, 1, true)
			end
			local rp = res.receipts
			if rp and rp.locked then
				tip:AddLine(string.format("Forged Delivery Receipts: Locked until Friendly (%s rep needed)",
					FWC.FormatNumber(rp.repToFriendly or 0)), 0.65, 0.65, 0.65, true)
			elseif rp then
				tip:AddLine(string.format("Forged Delivery Receipts: %s (~%s, +%s rep)%s",
					FWC.FormatMoney(rp.cost), FWC.FormatTime(rp.secs), FWC.FormatNumber(rp.rep),
					rp.complete and "" or " [Incomplete]"), 0.25, 1, 0.5, true)
				if rp.unlockWrits and (rp.unlockWrits.writCount or 0) > 0 then
					tip:AddLine(string.format("  • Unlock Friendly: %d writ(s) (%s)",
						rp.unlockWrits.writCount, FWC.FormatMoney(rp.unlockWrits.cost)), 0.9, 0.9, 0.9)
				end
				if (rp.bagShellCount or 0) > 0 then
					tip:AddLine(string.format("  • Stamp %d empty bag crate(s) (0g)", rp.bagShellCount), 0.9, 0.9, 0.9)
				end
				if (rp.buyShellCount or 0) > 0 then
					tip:AddLine(string.format("  • Buy %d cheapest empty crate(s) (%s)",
						rp.buyShellCount, FWC.FormatMoney(rp.shellCost)), 0.9, 0.9, 0.9)
				end
				if (rp.bagFavorCount or 0) > 0 then
					tip:AddLine(string.format("  • Fill %d bag crate(s) for Favor", rp.bagFavorCount), 0.9, 0.9, 0.9)
				end
				if (rp.buyFavorCount or 0) > 0 then
					tip:AddLine(string.format("  • Buy & fill %d crate(s) for Favor", rp.buyFavorCount), 0.9, 0.9, 0.9)
				end
			end
		end
		tip:AddLine(" ")
		tip:AddLine("Click to open the full shopping list & route in Planner.", 0.6, 0.8, 1, true)
		tip:Show()
	end)
	recBox:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	f.RecBox = recBox

	-- Merchant's Favor Goal header (shown when Crates tab is active)
	local favorHeader = CreateFrame("Frame", nil, inset, "BackdropTemplate")
	favorHeader:SetPoint("TOPLEFT", inset, "TOPLEFT", 4, -4)
	favorHeader:SetPoint("TOPRIGHT", inset, "TOPRIGHT", -4, -4)
	favorHeader:SetHeight(98)
	favorHeader:SetBackdrop({
		bgFile = "Interface\\BUTTONS\\WHITE8X8",
		edgeFile = "Interface\\BUTTONS\\WHITE8X8",
		edgeSize = 1,
	})
	favorHeader:SetBackdropColor(0.08, 0.08, 0.11, 0.88)
	favorHeader:SetBackdropBorderColor(0.32, 0.32, 0.38, 1)
	favorHeader:Hide()
	f.FavorGoalHeader = favorHeader

	local favorNeed = favorHeader:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	favorNeed:SetPoint("TOPRIGHT", favorHeader, "TOPRIGHT", -6, -6)
	favorNeed:SetJustifyH("RIGHT")
	favorNeed:SetWordWrap(false)
	f.FavorNeed = favorNeed

	local favorCurrent = favorHeader:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	favorCurrent:SetPoint("TOPLEFT", favorHeader, "TOPLEFT", 6, -6)
	favorCurrent:SetPoint("RIGHT", favorNeed, "LEFT", -6, 0)
	favorCurrent:SetJustifyH("LEFT")
	favorCurrent:SetWordWrap(false)
	f.FavorCurrent = favorCurrent

	local favorGoalLabel = favorHeader:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
	favorGoalLabel:SetPoint("TOPLEFT", favorHeader, "TOPLEFT", 6, -24)
	favorGoalLabel:SetText("Goal:")

	local favorGoalBox = CreateFrame("EditBox", "FWC_AHFavorGoalInput", favorHeader, "InputBoxTemplate")
	favorGoalBox:SetSize(66, 18)
	favorGoalBox:SetPoint("LEFT", favorGoalLabel, "RIGHT", 10, 0)
	favorGoalBox:SetAutoFocus(false)
	favorGoalBox:SetNumeric(true)
	favorGoalBox:SetMaxLetters(6)
	favorGoalBox:SetScript("OnTextChanged", function(self, userInput)
		if userInput then
			FWC.Favor.SetGoal(tonumber(self:GetText()) or 0)
		end
	end)
	favorGoalBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	favorGoalBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	f.FavorGoalBox = favorGoalBox

	local favorGoalHint = favorHeader:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	favorGoalHint:SetPoint("LEFT", favorGoalBox, "RIGHT", 6, 0)
	favorGoalHint:SetPoint("RIGHT", favorHeader, "RIGHT", -6, 0)
	favorGoalHint:SetJustifyH("LEFT")
	favorGoalHint:SetWordWrap(false)
	f.FavorGoalHint = favorGoalHint

	local favorRecBox = CreateFrame("Button", nil, favorHeader, "BackdropTemplate")
	favorRecBox:SetPoint("TOPLEFT", favorHeader, "TOPLEFT", 4, -44)
	favorRecBox:SetPoint("BOTTOMRIGHT", favorHeader, "BOTTOMRIGHT", -4, 4)
	favorRecBox:SetBackdrop({
		bgFile = "Interface\\BUTTONS\\WHITE8X8",
		edgeFile = "Interface\\BUTTONS\\WHITE8X8",
		edgeSize = 1,
	})
	favorRecBox:SetBackdropColor(0.11, 0.13, 0.16, 0.85)
	favorRecBox:SetBackdropBorderColor(0.24, 0.28, 0.34, 0.9)
	favorRecBox:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")

	favorRecBox.Line1 = favorRecBox:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	favorRecBox.Line1:SetPoint("TOPLEFT", favorRecBox, "TOPLEFT", 6, -4)
	favorRecBox.Line1:SetPoint("RIGHT", favorRecBox, "RIGHT", -6, 0)
	favorRecBox.Line1:SetJustifyH("LEFT")
	favorRecBox.Line1:SetWordWrap(false)

	favorRecBox.Line2 = favorRecBox:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	favorRecBox.Line2:SetPoint("TOPLEFT", favorRecBox.Line1, "BOTTOMLEFT", 0, -2)
	favorRecBox.Line2:SetPoint("RIGHT", favorRecBox, "RIGHT", -6, 0)
	favorRecBox.Line2:SetJustifyH("LEFT")
	favorRecBox.Line2:SetWordWrap(false)

	favorRecBox.Line3 = favorRecBox:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	favorRecBox.Line3:SetPoint("TOPLEFT", favorRecBox.Line2, "BOTTOMLEFT", 0, -2)
	favorRecBox.Line3:SetPoint("RIGHT", favorRecBox, "RIGHT", -6, 0)
	favorRecBox.Line3:SetJustifyH("LEFT")
	favorRecBox.Line3:SetWordWrap(false)

	favorRecBox:SetScript("OnClick", function()
		if not FWC.PlannerWindow then return end
		if FWC.PlannerWindow.OpenFavorTab then
			FWC.PlannerWindow.OpenFavorTab()
		else
			FWC.PlannerWindow.Show()
		end
	end)

	favorRecBox:SetScript("OnEnter", function(self)
		if not GameTooltip then return end
		local tip = GameTooltip
		tip:SetOwner(self, "ANCHOR_RIGHT")
		local res = lastFavorResult or FWC.Valuation.PlanFavorGoal()
		tip:AddLine(FWC.FavorName() .. " Goal", 1, 0.82, 0)
		tip:AddLine(string.format("Current: %s · Goal: %s · Need: %s",
			FWC.FormatNumber(res.owned),
			res.goal > 0 and FWC.FormatNumber(res.goal) or "Not set",
			FWC.FormatNumber(res.need)), 0.85, 0.9, 1, true)
		if res.bagCratesTotal > 0 then
			tip:AddLine(string.format("Unfilled crates in bags: %d (0g shell cost)", res.bagCratesTotal), 0.25, 1, 0.5)
		end
		local cheap = res.cheapest or res.plan
		local fast = res.fastest
		if res.goal <= 0 then
			tip:AddLine(" ")
			tip:AddLine("Type how much total Merchant's Favor you want (e.g. 30, 60, 270).", 0.9, 0.9, 0.9, true)
		elseif res.need <= 0 then
			tip:AddLine("Target Merchant's Favor already reached!", 0.25, 1, 0.4)
		elseif (cheap and cheap.achieved > 0) or (fast and fast.achieved > 0) then
			tip:AddLine(" ")
			if cheap and cheap.achieved > 0 then
				tip:AddLine(string.format("Cheapest: %s%s (%d crate%s: %d bag, %d AH -> +%s Fav)%s",
					cheap.estimate and "~" or "", FWC.FormatMoney(cheap.cost),
					cheap.crateCount, cheap.crateCount == 1 and "" or "s",
					cheap.bagCount or 0, cheap.buyCount or 0,
					FWC.FormatNumber(cheap.achieved),
					cheap.complete and "" or " [Partial]"), 0.25, 1, 0.5, true)
			end
			if fast and fast.achieved > 0 then
				local diffStr = (cheap and fast.crateCount < cheap.crateCount)
					and string.format(", %d fewer", cheap.crateCount - fast.crateCount) or ""
				tip:AddLine(string.format("Fastest (Fewest Crates): %d crate%s (%s%s -> +%s Fav%s)%s",
					fast.crateCount, fast.crateCount == 1 and "" or "s",
					fast.estimate and "~" or "", FWC.FormatMoney(fast.cost),
					FWC.FormatNumber(fast.achieved), diffStr,
					fast.complete and "" or " [Partial]"), 0.4, 0.9, 1, true)
			end
			local preview = (cheap and cheap.achieved > 0) and cheap or fast
			local shown = 0
			for _, p in ipairs(preview.picks or {}) do
				shown = shown + 1
				if shown > 6 then
					tip:AddLine(string.format("  ... and %d more in Planner", #preview.picks - 6), 0.7, 0.7, 0.7)
					break
				end
				local tag = p.fromBag and "|cff40ff40[Bag]|r" or "|cffffd100[Buy]|r"
				tip:AddLine(string.format("  %s %dx %s + %dx %s (%s, +%s Fav)",
					tag, p.n, FWC.ItemName(p.crate.id),
					p.bundle.count * p.n, FWC.ItemName(p.item),
					FWC.FormatMoney(p.cost), FWC.FormatNumber(p.value)), 0.9, 0.9, 0.9, true)
			end
		end
		tip:AddLine(" ")
		tip:AddLine("Click to compare & buy in Planner.", 0.6, 0.8, 1, true)
		tip:Show()
	end)
	favorRecBox:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	f.FavorRecBox = favorRecBox

	-- Scroll list
	if CreateScrollBoxListLinearView and ScrollUtil and ScrollUtil.InitScrollBoxListWithScrollBar then
		local scrollBox = CreateFrame("Frame", nil, inset, "WowScrollBoxList")
		scrollBox:SetPoint("TOPLEFT", inset, "TOPLEFT", 3, -106)
		scrollBox:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -22, 3)
		local scrollBar = CreateFrame("EventFrame", nil, inset, "MinimalScrollBar")
		scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 4, -2)
		scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 4, 2)
		local view = CreateScrollBoxListLinearView()
		view:SetElementExtent(ROW_HEIGHT)
		view:SetElementInitializer("Button", InitRow)
		ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)
		f.ScrollBox = scrollBox
	end

	panelFrame = f
	return f
end

local function MethodLabel(method)
	return (method == "receipts") and "Receipts" or "Writs"
end

local function RefreshGoalHeader(f, isScanning)
	if not f.GoalHeader then return end
	local status = FWC.Rep.GetStatus()
	local goalStanding = FWC.Rep.GetGoalStanding(status)
	local needRep = FWC.Rep.NeededForStanding(status, goalStanding)
	local curLabel = FWC.Rep.StandingLabel(status.reaction)

	if status.known then
		f.RepCurrent:SetText(string.format("|cff40ff40%s|r %s / %s",
			curLabel, FWC.FormatNumber(status.standing - status.bottom), FWC.FormatNumber(status.top - status.bottom)))
	else
		f.RepCurrent:SetText(string.format("|cff40ff40%s|r", curLabel))
	end

	local favor = FWC.FavorOwned()
	if needRep <= 0 then
		f.RepNeed:SetText("|cff40ff40Goal reached!|r")
	else
		f.RepNeed:SetText(string.format("|cffffd100Need %s rep|r%s",
			FWC.FormatNumber(needRep), favor and (" · " .. FWC.FormatNumber(favor) .. " Fav") or ""))
	end

	for _, r in ipairs(f.GoalRadios or {}) do
		if r.standing <= (status.reaction or 4) then
			r:SetChecked(false)
			r:Disable()
			r.text:SetTextColor(0.45, 0.45, 0.45)
		else
			r:Enable()
			local checked = (r.standing == goalStanding)
			r:SetChecked(checked)
			if checked then
				r.text:SetTextColor(1, 0.82, 0)
			else
				r.text:SetTextColor(0.9, 0.9, 0.9)
			end
		end
	end

	local contFilter = FWC.Writs.ContinentFilter()
	for _, r in ipairs(f.ContinentRadios or {}) do
		local checked = (r.continent == contFilter)
		r:SetChecked(checked)
		if checked then
			r.text:SetTextColor(1, 0.82, 0)
		else
			r.text:SetTextColor(0.9, 0.9, 0.9)
		end
	end

	if isScanning then
		f.RecBox.Line1:SetText("|cffffd100Scanning all Writs & Crates...|r")
		f.RecBox.Line2:SetText("Comparing travel speed & total gold cost once scan finishes.")
		f.RecBox.Line3:SetText("")
		return
	end

	local res = FWC.RoutePlanner.PlanForStanding()
	lastRepResult = res

	if res.needRep <= 0 then
		f.RecBox.Line1:SetText("|cff40ff40Goal reached!|r You are already at " .. FWC.Rep.StandingLabel(res.targetStanding) .. ".")
		f.RecBox.Line2:SetText("")
		f.RecBox.Line3:SetText("")
		return
	end

	if not res.hasWritPrices and not res.hasCratePrices then
		f.RecBox.Line1:SetText("|cffffd100No prices yet.|r Click |cffffffffScan|r to price all Writs & Crates.")
		f.RecBox.Line2:SetText("Compares Writs vs Forged Delivery Receipts for your goal.")
		f.RecBox.Line3:SetText("")
		return
	end

	local bc = res.bestCheapest
	if not bc or bc.method == "none" then
		f.RecBox.Line1:SetText("|cffff8844Cheapest:|r No priced options yet — click Scan")
	elseif bc.lockedReceipts then
		f.RecBox.Line1:SetText(string.format("|cff40ff40Cheapest:|r |cffffffffWrits|r %s%s |cffaaaaaa(Receipts at Friendly)|r",
			FWC.FormatNetCost(bc.plan.cost), bc.partial and " (Partial)" or ""))
	else
		local note = ""
		if bc.partial then
			note = " (Partial)"
		elseif bc.savings and bc.savings > 0 then
			note = string.format(" (saves %s)", FWC.FormatMoney(bc.savings))
		elseif bc.altIncomplete then
			note = (bc.method == "receipts") and " (Writs incomplete)" or " (Receipts incomplete)"
		end
		f.RecBox.Line1:SetText(string.format("|cff40ff40Cheapest:|r |cffffffff%s|r %s%s",
			MethodLabel(bc.method), FWC.FormatNetCost(bc.plan.cost), note))
	end

	local bf = res.bestFastest
	if not bf or bf.method == "none" then
		f.RecBox.Line2:SetText("|cffaaaaaaFastest:|r Scan Writs & Crates to compare travel time")
	elseif bf.lockedReceipts then
		f.RecBox.Line2:SetText(string.format("|cff66ddffFastest:|r |cffffffffWrits|r ~%s (%s)",
			FWC.FormatTime(bf.plan.secs), FWC.FormatNetCost(bf.plan.cost)))
	else
		local note = ""
		if bf.partial then
			note = " (Partial)"
		elseif bf.timeSaved and bf.timeSaved > 0 then
			note = string.format(" (%s faster)", FWC.FormatTime(bf.timeSaved))
		end
		f.RecBox.Line2:SetText(string.format("|cff66ddffFastest:|r |cffffffff%s|r ~%s (%s)%s",
			MethodLabel(bf.method), FWC.FormatTime(bf.plan.secs), FWC.FormatNetCost(bf.plan.cost), note))
	end

	local focus = (WritSortMode() == "cheapest") and bc or bf
	if focus and focus.method == "receipts" and focus.plan then
		local rp = focus.plan
		local parts = {}
		if rp.unlockWrits and (rp.unlockWrits.writCount or 0) > 0 then
			parts[#parts + 1] = string.format("%d writ(s) to Friendly", rp.unlockWrits.writCount)
		end
		if (rp.bagShellCount or 0) > 0 then
			parts[#parts + 1] = string.format("%d bag crate(s)", rp.bagShellCount)
		end
		if (rp.buyShellCount or 0) > 0 then
			parts[#parts + 1] = string.format("buy %d empty", rp.buyShellCount)
		end
		local favCrates = (rp.bagFavorCount or 0) + (rp.buyFavorCount or 0)
		if favCrates > 0 then
			parts[#parts + 1] = string.format("fill %d for %d Fav", favCrates, rp.favorEarned or 0)
		end
		if #parts == 0 then
			parts[#parts + 1] = string.format("use %d receipt(s)", rp.receiptsNeeded or 0)
		end
		f.RecBox.Line3:SetText("|cffccccccPlan:|r " .. table.concat(parts, " · ") .. " |cff66bbff(Click)|r")
	elseif focus and focus.method == "writs" and focus.plan then
		local wp = focus.plan
		f.RecBox.Line3:SetText(string.format("|cffccccccPlan:|r %d writ(s) (+%s rep) · Upfront %s |cff66bbff(Click)|r",
			wp.writCount or #wp.route, FWC.FormatNumber(wp.rep), FWC.FormatMoney(wp.upfrontCost or 0)))
	else
		f.RecBox.Line3:SetText("|cff66bbffClick to open Planner|r")
	end
end

local function RefreshFavorGoalHeader(f, isScanning)
	if not f.FavorGoalHeader then return end
	if isScanning then
		local need, owned, goal = FWC.Favor.Needed()
		f.FavorCurrent:SetText(string.format("|cff40ff40Current:|r %s Favor", FWC.FormatNumber(owned)))
		if goal <= 0 then
			f.FavorNeed:SetText("|cffaaaaaaSet a goal below|r")
		elseif need <= 0 then
			f.FavorNeed:SetText("|cff40ff40Goal reached!|r")
		else
			f.FavorNeed:SetText(string.format("|cffffd100Need %s more|r", FWC.FormatNumber(need)))
		end
		if f.FavorGoalBox and not f.FavorGoalBox:HasFocus() then
			f.FavorGoalBox:SetText(goal > 0 and tostring(goal) or "")
		end
		f.FavorRecBox.Line1:SetText("|cffffd100Scanning Crates & fill materials...|r")
		f.FavorRecBox.Line2:SetText("Calculating cheapest & fewest-crate paths once scan finishes.")
		f.FavorRecBox.Line3:SetText("")
		return
	end

	local res = FWC.Valuation.PlanFavorGoal()
	lastFavorResult = res

	f.FavorCurrent:SetText(string.format("|cff40ff40Current:|r %s Favor", FWC.FormatNumber(res.owned)))
	if res.goal <= 0 then
		f.FavorNeed:SetText("|cffaaaaaaSet a goal below|r")
	elseif res.need <= 0 then
		f.FavorNeed:SetText("|cff40ff40Goal reached!|r")
	else
		f.FavorNeed:SetText(string.format("|cffffd100Need %s more|r", FWC.FormatNumber(res.need)))
	end

	if f.FavorGoalBox and not f.FavorGoalBox:HasFocus() then
		f.FavorGoalBox:SetText(res.goal > 0 and tostring(res.goal) or "")
	end
	if res.bagCratesTotal > 0 then
		f.FavorGoalHint:SetText(string.format("total · %d bag crate(s)", res.bagCratesTotal))
	else
		f.FavorGoalHint:SetText("total Favor (e.g. 60, 270)")
	end

	if res.goal <= 0 then
		f.FavorRecBox.Line1:SetText("|cffffd100Enter a Favor goal|r (e.g. 30, 60, 270) above.")
		f.FavorRecBox.Line2:SetText("Accounts for Favor you own and unfilled crates in your bags.")
		f.FavorRecBox.Line3:SetText("|cff66bbffClick to open Favor tab in Planner|r")
		return
	end

	if res.need <= 0 then
		f.FavorRecBox.Line1:SetText(string.format("|cff40ff40Goal reached!|r You have %s / %s %s.",
			FWC.FormatNumber(res.owned), FWC.FormatNumber(res.goal), FWC.FavorName()))
		f.FavorRecBox.Line2:SetText("")
		f.FavorRecBox.Line3:SetText("")
		return
	end

	local cheap = res.cheapest or res.plan
	local fast = res.fastest
	if (not cheap or cheap.achieved <= 0) and (not fast or fast.achieved <= 0) then
		f.FavorRecBox.Line1:SetText("|cffffd100No crate prices yet.|r Click |cffffffffScan|r to price Crates.")
		f.FavorRecBox.Line2:SetText("Compares Cheapest gold vs Fewest crates for your Favor goal.")
		f.FavorRecBox.Line3:SetText("|cff66bbffClick to open Favor tab in Planner|r")
		return
	end

	if cheap and cheap.achieved > 0 then
		local note = ""
		if not cheap.complete then
			note = " |cffffaa44(Partial)|r"
		elseif fast and fast.complete and fast.cost > cheap.cost then
			note = string.format(" (saves %s)", FWC.FormatMoney(fast.cost - cheap.cost))
		end
		f.FavorRecBox.Line1:SetText(string.format("|cff40ff40Cheapest:|r |cffffffff%s%s|r (%d crate%s)%s",
			cheap.estimate and "~" or "", FWC.FormatMoney(cheap.cost),
			cheap.crateCount, cheap.crateCount == 1 and "" or "s", note))
	else
		f.FavorRecBox.Line1:SetText("|cffaaaaaaCheapest:|r No priced crates")
	end

	if fast and fast.achieved > 0 then
		if cheap and fast.crateCount < cheap.crateCount then
			local fewer = cheap.crateCount - fast.crateCount
			local pTag = (not fast.complete) and " |cffffaa44(Partial)|r" or ""
			f.FavorRecBox.Line2:SetText(string.format("|cff66ddffFastest:|r |cffffffff%d crate%s|r (%s%s, %d fewer)%s",
				fast.crateCount, fast.crateCount == 1 and "" or "s",
				fast.estimate and "~" or "", FWC.FormatMoney(fast.cost), fewer, pTag))
		else
			f.FavorRecBox.Line2:SetText(string.format("|cff66ddffFastest:|r |cffffffffSame|r (%d crate%s — cheapest is fastest!)",
				fast.crateCount, fast.crateCount == 1 and "" or "s"))
		end
	else
		f.FavorRecBox.Line2:SetText("")
	end
	f.FavorRecBox.Line3:SetText("|cff66bbffClick to compare & buy in Planner|r")
end

function Panel.Refresh()
	if not panelFrame or not panelFrame:IsShown() then return end
	local tab = ActiveTab()
	local isScanning = FWC.Scanner.IsRunning()
	panelFrame.ScanBtn:SetText(isScanning and "Stop" or "Scan")

	local isWrits = (tab == "writs")
	local mode = WritSortMode()
	local cMode = CrateMode()
	panelFrame.SortBtn:SetShown(isWrits)
	if isWrits then
		panelFrame.SortBtn:SetText(SORT_LABELS[mode] or "Sort: Fast")
	end
	panelFrame.CrateModeBtn:SetShown(not isWrits)
	if not isWrits then
		panelFrame.CrateModeBtn:SetText(cMode == "bags" and "Show: Bags" or "Show: All")
	end

	if panelFrame.GoalHeader then panelFrame.GoalHeader:SetShown(isWrits) end
	if panelFrame.FavorGoalHeader then panelFrame.FavorGoalHeader:SetShown(not isWrits) end
	if panelFrame.ScrollBox then
		panelFrame.ScrollBox:ClearAllPoints()
		panelFrame.ScrollBox:SetPoint("TOPLEFT", panelFrame.Inset or panelFrame, "TOPLEFT", 3, isWrits and -126 or -106)
		panelFrame.ScrollBox:SetPoint("BOTTOMRIGHT", panelFrame.Inset or panelFrame, "BOTTOMRIGHT", -22, 3)
	end

	if panelFrame:IsShown() then
		if isWrits then
			RefreshGoalHeader(panelFrame, isScanning)
		else
			RefreshFavorGoalHeader(panelFrame, isScanning)
		end
	end

	local listKey = tab .. ":" .. (isWrits and (mode .. ":" .. FWC.Writs.ContinentFilter()) or cMode)
	local rebuildList = (not isScanning) or (lastListKey ~= listKey)
	local rows = rebuildList and BuildRows() or nil
	if rebuildList then
		lastListKey = listKey
	end

	local scanStatus = FWC.Scanner.StatusText()
	if scanStatus then
		panelFrame.Status:SetText(scanStatus)
	else
		local book = FWC.PriceBook()
		local line1 = book.at and ("Scanned " .. FWC.FormatAge(time() - book.at)) or "Not scanned yet."
		local line2
		if not isWrits then
			if cMode == "bags" then
				local n = rows and #rows or #FWC.OwnedCrates()
				line2 = (n > 0)
					and string.format("Bag crates (%d): lowest fill cost", n)
					or "No unfilled crates in bags"
			else
				line2 = "Sorted by gold / favor"
			end
		elseif mode == "nearbags" then
			if lastBagAnchorCount > 0 then
				line2 = string.format("Closest to your %d bag writ(s)", lastBagAnchorCount)
			elseif lastOwnedWritCount > 0 then
				line2 = string.format("%d bag writ(s): accept to learn loc", lastOwnedWritCount)
			else
				line2 = "No writs in bags (showing fastest)"
			end
		elseif mode == "fastest" then
			line2 = "Sorted by fastest travel"
		else
			line2 = "Sorted by gold / 100 rep"
		end
		panelFrame.Status:SetText(line1 .. "\n" .. line2)
	end

	if panelFrame.AutoFillChk then
		panelFrame.AutoFillChk:SetChecked(not FWC.db or FWC.db.autoFillQty ~= false)
	end

	local statsScope = isWrits and "writs" or (cMode == "bags" and "bagcrates" or "crates")
	local stats = FWC.PricesStats(statsScope)
	if stats and stats.used > 0 then
		panelFrame.Source:SetText(string.format("Auctionator: %d/%d (%s)", stats.used, stats.total, FWC.SeenText(stats.newest)))
		panelFrame.Source:Show()
	else
		panelFrame.Source:Hide()
	end

	if PanelTemplates_SetTab then
		PanelTemplates_SetTab(panelFrame, isWrits and 1 or 2)
	end
	if not panelFrame:IsShown() then return end
	ResizeTabs(panelFrame)

	if panelFrame.ScrollBox and CreateDataProvider and rows then
		panelFrame.ScrollBox:SetDataProvider(CreateDataProvider(rows), true)
	end
end

function Panel.Show()
	local f = EnsurePanel()
	if not f then return end
	if FWC.db then FWC.db.panelShown = true end
	f:Show()
	Panel.Refresh()
end

function Panel.Hide()
	if panelFrame then panelFrame:Hide() end
	if FWC.db then FWC.db.panelShown = false end
end

function Panel.Toggle()
	if panelFrame and panelFrame:IsShown() then Panel.Hide() else Panel.Show() end
end

local function OnAHReady()
	if not AuctionHouseFrame then return false end
	EnsureButton()
	EnsurePanel()
	if FWC.BrowseAssist then FWC.BrowseAssist.Install() end
	if FWC.db and FWC.db.panelShown then
		Panel.Show()
		return true
	end
	return false
end

FWC.On("ADDON_LOADED", function(name)
	if name == "Blizzard_AuctionHouseUI" then OnAHReady() end
end)
FWC.On("AUCTION_HOUSE_SHOW", function()
	local refreshed = OnAHReady()
	if not refreshed then FWC.RefreshUI() end
end)

if C_AddOns and C_AddOns.IsAddOnLoaded then
	local loadedOrLoading, loaded = C_AddOns.IsAddOnLoaded("Blizzard_AuctionHouseUI")
	if (loaded == nil and loadedOrLoading or loaded) and AuctionHouseFrame then
		OnAHReady()
	end
end
