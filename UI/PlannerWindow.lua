-- Forever Writs and Crates: Unified Reputation/Route Planner & Favor/Zone Calculator.
-- Features auto-populated reputation goals (next standing automatically),
-- Fastest Route vs Cheapest Plan cards, My Bag Writs route button,
-- and one-click AH Browse-list purchasing right from any planned row.
local _, FWC = ...

local PlannerUI = {}
FWC.PlannerWindow = PlannerUI

local WIN_W, WIN_H = 510, 560
local ROW_H = 42
local TAB_PADDING = 18
local MIN_TAB_W = 80
local TAB_GAP = 10

local frame
local activeTab = "rep" -- "rep", "favor", "zones", "quests"
local selectedPlanKind = "fastest" -- "fastest", "cheapest", or "receipts"
local selectedFavorKind = "cheapest" -- "fastest" or "cheapest"
local lastRepResult = nil

local function ResizeTabs(f)
	if not PanelTemplates_TabResize or type(f.Tabs) ~= "table" then return end
	for _, t in ipairs(f.Tabs) do
		pcall(PanelTemplates_TabResize, t, TAB_PADDING, nil, MIN_TAB_W)
	end
end

--------------------------------------------------------------------------------
-- Zone Grouping (Tab 3)
--------------------------------------------------------------------------------
local function BuildZoneRows()
	local book = FWC.Prices()
	local groups, byMap, unknown = {}, {}, nil

	for _, w in ipairs(FWC.WritsList()) do
		local eval = FWC.Valuation.EvaluateWrit(book, w)
		local loc = FWC.Writs.Location(w)
		local map = loc and loc.map
		local grp
		if map then
			grp = byMap[map]
			if not grp then
				grp = { map = map, name = FWC.MapName(map), writs = {}, count = 0, rep = 0, cost = 0, priced = 0 }
				byMap[map] = grp
				groups[#groups + 1] = grp
			end
		else
			unknown = unknown or { name = "Unknown Hand-in Zone", writs = {}, count = 0, rep = 0, cost = 0, priced = 0, unknown = true }
			grp = unknown
		end
		grp.writs[#grp.writs + 1] = eval
		grp.count = grp.count + 1
		if eval.rep then grp.rep = grp.rep + eval.rep end
		if eval.total then
			grp.cost = grp.cost + eval.total
			grp.priced = grp.priced + 1
		end
	end

	table.sort(groups, function(a, b) return a.name < b.name end)
	if unknown then groups[#groups + 1] = unknown end

	local rows = {}
	for _, grp in ipairs(groups) do
		table.sort(grp.writs, function(a, b)
			local ta = FWC.TIER_ORDER[a.writ.tier] or 9
			local tb = FWC.TIER_ORDER[b.writ.tier] or 9
			if ta ~= tb then return ta < tb end
			return FWC.ItemName(a.id) < FWC.ItemName(b.id)
		end)
		rows[#rows + 1] = { mode = "zoneHeader", group = grp }
		for _, eval in ipairs(grp.writs) do
			rows[#rows + 1] = { mode = "zoneWrit", eval = eval }
		end
	end
	return rows
end

--------------------------------------------------------------------------------
-- Row Rendering & Click-to-Search in AH
--------------------------------------------------------------------------------
local function OnRowClick(row)
	if not row then return end
	if row.mode == "questPick" and row.qStop then
		local qid = row.qStop.questID
		local nowSelected = not FWC.RoutePlanner.IsQuestSelected(row.qStop)
		FWC.RoutePlanner.SetQuestSelected(qid, nowSelected)
		PlannerUI.Refresh()
		return
	end
	if row.mode == "receiptBuyShell" and row.shell and row.shell.crate then
		if FWC.Scanner and FWC.Scanner.ShowItemInAuctionHouse then
			FWC.Scanner.ShowItemInAuctionHouse(row.shell.crate.id, row.shell.n)
		end
		return
	end
	local entry, wantedCount
	if row.mode == "repStop" and row.stop then
		if row.stop.kind == "quest" then return end
		entry = row.stop.writ
	elseif (row.mode == "receiptBagFavor" or row.mode == "receiptBuyFavor") and row.pick then
		entry = row.pick.crate
		wantedCount = row.pick.n
	elseif row.mode == "favorPick" and row.pick and row.pick.offer then
		entry = row.pick.offer.entry
		wantedCount = row.pick.n
	elseif row.mode == "zoneWrit" and row.eval then
		entry = row.eval.writ
	end
	if entry then
		FWC.Scanner.ShowInAuctionHouse(entry, wantedCount)
	end
end

local function OnRowEnter(btn)
	local row = btn.row
	if not row or not GameTooltip then return end
	local tip = GameTooltip
	tip:SetOwner(btn, "ANCHOR_RIGHT")
	if row.mode == "repStop" and row.stop then
		if row.stop.kind == "quest" then
			tip:AddLine(row.stop.title or "Completed Quest", 1, 0.82, 0)
			tip:AddLine("Completed quest in your quest log", 0.4, 1, 0.4)
			if row.stop.loc then
				tip:AddLine(string.format("Turn in: %s (%.1f, %.1f)",
					row.stop.loc.zoneName or FWC.MapName(row.stop.loc.map), row.stop.loc.x or 0, row.stop.loc.y or 0), 0.9, 0.9, 0.9)
			end
		else
			local eval = FWC.Valuation.EvaluateWrit(FWC.Prices(), row.stop.writ)
			tip:AddLine(FWC.ItemName(row.stop.writ.id), FWC.QualityColor(eval.quality))
			tip:AddLine(" ")
			if FWC.AuctionPanel then FWC.AuctionPanel.AddWritTooltipLines(tip, eval) end
			tip:AddLine(" ")
			tip:AddLine("Click (at AH): open writ & item in AH Browse list with auto quantity.", 0.6, 0.8, 1, true)
		end
	elseif row.mode == "favorPick" and row.pick then
		local crate = row.pick.crate or (row.pick.offer and row.pick.offer.entry)
		local eval = FWC.Valuation.EvaluateCrate(FWC.Prices(), crate)
		tip:AddLine(FWC.ItemName(crate.id), FWC.QualityColor(eval.quality))
		if row.pick.fromBag then
			tip:AddLine("Use unfilled crate from your bags (0g crate shell cost).", 0.25, 1, 0.5, true)
		else
			tip:AddLine("Buy crate + fill materials from the Auction House.", 1, 0.82, 0, true)
		end
		tip:AddLine(" ")
		if FWC.AuctionPanel then FWC.AuctionPanel.AddCrateTooltipLines(tip, eval) end
		tip:AddLine(" ")
		tip:AddLine("Click (at AH): open crate & materials in AH Browse list.", 0.6, 0.8, 1, true)
	elseif row.mode == "zoneWrit" and row.eval then
		tip:AddLine(FWC.ItemName(row.eval.id), FWC.QualityColor(row.eval.quality))
		local prof = FWC.Writs.ProfessionsText(row.eval.writ)
		local tier = FWC.TIER_LABELS[row.eval.writ.tier] or ""
		if prof then tip:AddLine(prof .. " · " .. tier, 0.8, 0.8, 0.8) end
		tip:AddLine(" ")
		if FWC.AuctionPanel then FWC.AuctionPanel.AddWritTooltipLines(tip, row.eval) end
		tip:AddLine(" ")
		tip:AddLine("Click (at AH): open writ & item in AH Browse list.", 0.6, 0.8, 1, true)
	elseif row.mode == "zoneHeader" and row.group then
		tip:AddLine(row.group.name, 1, 0.82, 0)
		tip:AddLine(string.format("%d writs, %s total rep", row.group.count, FWC.FormatNumber(row.group.rep)), 0.9, 0.9, 0.9)
	elseif (row.mode == "receiptBagFavor" or row.mode == "receiptBuyFavor") and row.pick then
		local crate = row.pick.crate
		local eval = FWC.Valuation.EvaluateCrate(FWC.Prices(), crate)
		tip:AddLine(FWC.ItemName(crate.id), FWC.QualityColor(eval.quality))
		if row.mode == "receiptBagFavor" then
			tip:AddLine("Use unfilled crate from your bags to earn Merchant's Favor.", 0.25, 1, 0.5, true)
		else
			tip:AddLine("Buy crate + fill materials to earn Merchant's Favor.", 1, 0.82, 0, true)
		end
		tip:AddLine(" ")
		if FWC.AuctionPanel then FWC.AuctionPanel.AddCrateTooltipLines(tip, eval) end
		tip:AddLine(" ")
		tip:AddLine("Click (at AH): open crate & materials in AH Browse list.", 0.6, 0.8, 1, true)
	elseif row.mode == "receiptBagShell" and row.shell then
		local crate = row.shell.crate
		tip:AddLine(FWC.ItemName(crate.id), FWC.QualityColor(FWC.ItemQuality(crate.id, crate.quality)))
		tip:AddLine(string.format("Keep %d empty crate(s) in your bags and stamp Forged Delivery Receipts on them.", row.shell.n), 0.25, 1, 0.5, true)
		tip:AddLine(string.format("Cost: 0g (already in bags) -> +%s rep", FWC.FormatNumber(row.shell.n * FWC.RECEIPT_REP)), 0.9, 0.9, 0.9)
	elseif row.mode == "receiptBuyShell" and row.shell then
		local crate = row.shell.crate
		tip:AddLine(FWC.ItemName(crate.id), FWC.QualityColor(FWC.ItemQuality(crate.id, crate.quality)))
		tip:AddLine("Cheapest empty crate on AH to pair with a Forged Delivery Receipt.", 1, 0.82, 0, true)
		tip:AddLine(string.format("Need %d x (%s total) -> +%s rep",
			row.shell.n, FWC.FormatMoney(row.shell.cost), FWC.FormatNumber(row.shell.n * FWC.RECEIPT_REP)), 0.9, 0.9, 0.9)
		tip:AddLine(" ")
		tip:AddLine("Click (at AH): search this empty crate in AH Browse list.", 0.6, 0.8, 1, true)
	elseif row.mode == "receiptVendor" and row.plan then
		local rp = row.plan
		tip:AddLine("Forged Delivery Receipt", 1, 0.82, 0)
		tip:AddLine("Purchased from the Uncertified Scribe / Supply Quartermaster (Friendly+).", 0.9, 0.9, 0.9, true)
		tip:AddLine(" ")
		tip:AddLine(string.format("Receipts needed: %d (%d owned, %d to buy)",
			rp.receiptsNeeded or 0, rp.ownedReceipts or 0, rp.receiptsToBuy or 0), 1, 1, 1)
		tip:AddLine(string.format("Favor needed: %s (%s owned + %s from crates)",
			FWC.FormatNumber(rp.totalFavorNeeded or 0),
			FWC.FormatNumber(rp.ownedFavor or 0),
			FWC.FormatNumber(rp.favorEarned or 0)), 0.85, 0.95, 1)
		tip:AddLine(string.format("Turn in stamped crates in town for +%s rep.",
			FWC.FormatNumber(rp.receiptOnlyRep or rp.rep or 0)), 0.25, 1, 0.5)
	elseif row.mode == "receiptHeader" then
		tip:AddLine(row.title or "Step", 1, 0.82, 0)
		if row.sub then tip:AddLine(row.sub, 0.9, 0.9, 0.9, true) end
	elseif row.mode == "questPick" and row.qStop then
		local q = row.qStop
		tip:AddLine(q.title or "Completed Quest", 1, 0.82, 0)
		if q.isDungeon then
			tip:AddLine("Dungeon quest (excluded by default)", 1, 0.45, 0.25)
		elseif q.isRaid then
			tip:AddLine("Raid quest (excluded by default)", 1, 0.45, 0.25)
		else
			tip:AddLine("Open-world completed quest", 0.4, 1, 0.4)
		end
		if q.loc then
			tip:AddLine(string.format("Turn in: %s (%.1f, %.1f)", q.loc.zoneName, q.loc.x, q.loc.y), 0.9, 0.9, 0.9)
		else
			tip:AddLine("No turn-in map pin available (cannot route)", 0.7, 0.7, 0.7)
		end
		tip:AddLine("Click to include or exclude from your route.", 0.6, 0.8, 1)
	end
	tip:Show()
end

local function InitRow(btn, row)
	if not btn.Icon then
		btn:SetHeight(ROW_H)
		btn.Back = btn:CreateTexture(nil, "BACKGROUND")
		btn.Back:SetAllPoints(btn)
		btn.Back:SetColorTexture(1, 0.82, 0, 0.10)
		btn.Back:Hide()

		btn.Icon = btn:CreateTexture(nil, "ARTWORK")
		btn.Icon:SetSize(28, 28)
		btn.Icon:SetPoint("LEFT", btn, "LEFT", 4, 0)

		btn.RightTop = btn:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
		btn.RightTop:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -6, -4)
		btn.RightTop:SetJustifyH("RIGHT")

		btn.RightSub = btn:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
		btn.RightSub:SetPoint("TOPRIGHT", btn.RightTop, "BOTTOMRIGHT", 0, -2)
		btn.RightSub:SetJustifyH("RIGHT")
		btn.RightSub:SetTextColor(0.7, 0.7, 0.7)

		btn.Name = btn:CreateFontString(nil, "ARTWORK", "GameFontNormal")
		btn.Name:SetPoint("TOPLEFT", btn.Icon, "TOPRIGHT", 6, 2)
		btn.Name:SetPoint("RIGHT", btn.RightTop, "LEFT", -6, 0)
		btn.Name:SetJustifyH("LEFT")
		btn.Name:SetWordWrap(false)

		btn.Sub = btn:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
		btn.Sub:SetPoint("TOPLEFT", btn.Name, "BOTTOMLEFT", 0, -2)
		btn.Sub:SetPoint("RIGHT", btn.RightSub, "LEFT", -6, 0)
		btn.Sub:SetJustifyH("LEFT")
		btn.Sub:SetWordWrap(false)
		btn.Sub:SetTextColor(0.75, 0.75, 0.75)

		btn:SetHighlightTexture("Interface\\QuestFrame\\UI-QuestTitleHighlight", "ADD")
		btn:SetScript("OnClick", function(self) OnRowClick(self.row) end)
		btn:SetScript("OnEnter", OnRowEnter)
		btn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	end

	btn.row = row
	btn.Back:Hide()

	if row.mode == "repStop" then
		local s = row.stop
		if s.kind == "quest" then
			btn.Icon:SetTexture("Interface\\GossipFrame\\ActiveQuestIcon")
			btn.Name:SetText(string.format("%d. |cffffd100[Quest]|r %s", row.index, s.title or "Completed Quest"))
			btn.Name:SetTextColor(1, 0.92, 0.4)
			local zone = (s.loc and s.loc.zoneName) or "?"
			btn.Sub:SetText(string.format("Completed Quest Turn-in  |  %s (%.1f, %.1f)", zone, s.pos.x, s.pos.y))
			btn.RightTop:SetText("|cff40ff40Ready|r")
			btn.RightSub:SetText("Quest")
		else
			local info = FWC.ItemInfo(s.writ.id)
			btn.Icon:SetTexture(info.icon or FWC.WRIT_ICON)
			if row.bagFill then
				btn.Name:SetText("|cffffd100[Bag - Fill]|r " .. FWC.ItemName(s.writ.id))
			else
				local tag = s.owned and "|cff40ff40[Owned]|r " or "|cffffd100[Buy]|r "
				btn.Name:SetText(string.format("%d. %s%s", row.index, tag, FWC.ItemName(s.writ.id)))
			end
			btn.Name:SetTextColor(1, 1, 1)

			local needText = ""
			if s.writ.needs and s.writ.needs[1] then
				local n = s.writ.needs[1]
				local have = FWC.TotalOwnedCount and FWC.TotalOwnedCount(n.item) or FWC.BagCount(n.item)
				local itemColor = (have >= n.count) and "|cff40ff40" or "|cffffaa44"
				needText = string.format("%s%dx %s|r", itemColor, n.count, FWC.ItemName(n.item))
			end
			local zone = (s.loc and s.loc.zoneName) or "?"
			local npc = (s.loc and s.loc.npcName) or ""
			btn.Sub:SetText(needText .. "  |  " .. zone .. (npc ~= "" and (" (" .. npc .. ")") or ""))

			if row.bagFill and s.cost == nil then
				btn.RightTop:SetText("|cffffaa44Not listed|r")
			elseif (s.upfrontCost or 0) == 0 and (s.cost or 0) == 0 then
				btn.RightTop:SetText("|cff40ff40Ready|r")
			else
				btn.RightTop:SetText(FWC.FormatNetCost(s.cost))
			end
			if (s.upfrontCost or 0) > 0 then
				btn.RightSub:SetText(string.format("Buy %s · +%d rep", FWC.FormatMoney(s.upfrontCost), s.rep))
			else
				btn.RightSub:SetText("+" .. s.rep .. " rep")
			end
		end

	elseif row.mode == "favorPick" then
		local p = row.pick
		local crate = p.crate or (p.offer and p.offer.entry)
		local bundle = p.bundle or (p.offer and p.offer.bundle)
		local itemID = p.item or (p.offer and p.offer.item)
		local info = FWC.ItemInfo(crate.id)
		btn.Icon:SetTexture(info.icon or FWC.CRATE_ICON)
		local tag = p.fromBag and "|cff40ff40[Bag]|r " or "|cffffd100[Buy]|r "
		btn.Name:SetText(string.format("%s%d x %s", tag, p.n, FWC.ItemName(crate.id)))
		btn.Name:SetTextColor(FWC.QualityColor(FWC.ItemQuality(crate.id, crate.quality)))
		if p.fromBag then
			btn.Sub:SetText(string.format("Fill bag crate with %d x %s", bundle.count * p.n, FWC.ItemName(itemID)))
		else
			btn.Sub:SetText(string.format("Buy crate + %d x %s", bundle.count * p.n, FWC.ItemName(itemID)))
		end
		btn.RightTop:SetText(FWC.FormatMoney(p.cost))
		btn.RightSub:SetText("+" .. FWC.FormatNumber(p.value) .. " favor")

	elseif row.mode == "zoneHeader" then
		local g = row.group
		btn.Back:Show()
		btn.Icon:SetTexture("Interface\\Icons\\INV_Misc_Map_01")
		btn.Name:SetText(g.name)
		btn.Name:SetTextColor(1, 0.82, 0)
		btn.Sub:SetText(string.format("%d writs · %s rep", g.count, FWC.FormatNumber(g.rep)))
		btn.RightTop:SetText(g.priced > 0 and FWC.FormatMoney(g.cost) or "")
		btn.RightSub:SetText(g.priced > 0 and string.format("%d/%d priced", g.priced, g.count) or "")

	elseif row.mode == "zoneWrit" then
		local e = row.eval
		local info = FWC.ItemInfo(e.id)
		btn.Icon:SetTexture(info.icon or FWC.WRIT_ICON)
		local completed = FWC.Writs.IsCompleted(e.writ)
		local meetsLvl = FWC.Writs.MeetsLevel(e.writ)
		local safety = FWC.Writs.ZoneSafety(e.writ)
		local prefix = ""
		if completed then
			prefix = "|cff888888[Done]|r "
		elseif not meetsLvl then
			prefix = string.format("|cffff4444[Lvl %d]|r ", FWC.Writs.MinLevel(e.writ))
		elseif safety and not safety.safe then
			prefix = string.format("%s[%s]|r ", safety.hex, safety.label)
		end
		btn.Name:SetText(prefix .. FWC.ItemName(e.id))
		local r, g, b = FWC.QualityColor(e.quality)
		if FWC.Writs.IsAccepted(e.writ) then r, g, b = 1, 0.82, 0
		elseif completed then r, g, b = 0.5, 0.5, 0.5
		elseif not meetsLvl then r, g, b = 0.75, 0.35, 0.35
		elseif safety and not safety.safe then r, g, b = safety.r, safety.g, safety.b end
		btn.Name:SetTextColor(r, g, b)

		local parts = {}
		local prof = FWC.Writs.ProfessionsText(e.writ)
		if prof then parts[#parts + 1] = prof end
		parts[#parts + 1] = FWC.TIER_LABELS[e.writ.tier] or ""
		local loc = FWC.Writs.Location(e.writ)
		if loc and loc.npcName then parts[#parts + 1] = loc.npcName end
		btn.Sub:SetText(table.concat(parts, " · "))
		if e.total then
			btn.RightTop:SetText(FWC.FormatNetCost(e.total))
		else
			btn.RightTop:SetText("-")
		end
		btn.RightSub:SetText(e.rep and ("+" .. e.rep .. " rep") or "")

	elseif row.mode == "questPick" then
		local q = row.qStop
		local checked = FWC.RoutePlanner.IsQuestSelected(q)
		btn.Icon:SetTexture(checked and "Interface\\Buttons\\UI-CheckBox-Check" or "Interface\\Buttons\\UI-CheckBox-Up")
		local tag = q.isDungeon and "|cffff6633[Dungeon]|r " or (q.isRaid and "|cffff4444[Raid]|r " or "")
		btn.Name:SetText(tag .. (q.title or "Completed Quest"))
		if not q.pos then
			btn.Name:SetTextColor(0.5, 0.5, 0.5)
		elseif checked then
			btn.Name:SetTextColor(1, 0.92, 0.4)
		else
			btn.Name:SetTextColor(0.7, 0.7, 0.7)
		end
		if q.loc then
			btn.Sub:SetText(string.format("Turn in: %s (%.1f, %.1f)", q.loc.zoneName, q.loc.x, q.loc.y))
		else
			btn.Sub:SetText("No map pin found for turn-in")
		end
		btn.RightTop:SetText(checked and "|cff40ff40Included|r" or "|cff888888Skipped|r")
		btn.RightSub:SetText(q.isDungeon and "Dungeon" or (q.isRaid and "Raid" or "Open World"))

	elseif row.mode == "receiptHeader" then
		btn.Back:Show()
		btn.Icon:SetTexture(row.icon or FWC.WRIT_ICON)
		btn.Name:SetText(row.title or "Step")
		btn.Name:SetTextColor(1, 0.82, 0)
		btn.Sub:SetText(row.sub or "")
		btn.RightTop:SetText("")
		btn.RightSub:SetText("")

	elseif row.mode == "receiptBagFavor" then
		local p = row.pick
		local info = FWC.ItemInfo(p.crate.id)
		btn.Icon:SetTexture(info.icon or FWC.CRATE_ICON)
		btn.Name:SetText(string.format("|cff40ff40[Bag -> Favor]|r %d x %s", p.n, FWC.ItemName(p.crate.id)))
		btn.Name:SetTextColor(1, 1, 1)
		btn.Sub:SetText(string.format("Buy %d x %s", p.bundle.count * p.n, FWC.ItemName(p.item)))
		btn.RightTop:SetText(FWC.FormatMoney(p.cost))
		btn.RightSub:SetText("+" .. FWC.FormatNumber(p.favor) .. " fav")

	elseif row.mode == "receiptBuyFavor" then
		local p = row.pick
		local info = FWC.ItemInfo(p.crate.id)
		btn.Icon:SetTexture(info.icon or FWC.CRATE_ICON)
		btn.Name:SetText(string.format("|cffffd100[Buy -> Favor]|r %d x %s", p.n, FWC.ItemName(p.crate.id)))
		btn.Name:SetTextColor(1, 1, 1)
		btn.Sub:SetText(string.format("Buy crate + %d x %s", p.bundle.count * p.n, FWC.ItemName(p.item)))
		btn.RightTop:SetText(FWC.FormatMoney(p.cost))
		btn.RightSub:SetText("+" .. FWC.FormatNumber(p.favor) .. " fav")

	elseif row.mode == "receiptBagShell" then
		local s = row.shell
		local info = FWC.ItemInfo(s.crate.id)
		btn.Icon:SetTexture(info.icon or FWC.CRATE_ICON)
		btn.Name:SetText(string.format("|cff40ff40[Use Bag Crate]|r %d x %s", s.n, FWC.ItemName(s.crate.id)))
		btn.Name:SetTextColor(1, 1, 1)
		btn.Sub:SetText("Keep empty for Forged Delivery Receipt")
		btn.RightTop:SetText("|cff40ff400g|r")
		btn.RightSub:SetText("+" .. FWC.FormatNumber(s.n * FWC.RECEIPT_REP) .. " rep")

	elseif row.mode == "receiptBuyShell" then
		local s = row.shell
		local info = FWC.ItemInfo(s.crate.id)
		btn.Icon:SetTexture(info.icon or FWC.CRATE_ICON)
		btn.Name:SetText(string.format("|cffffd100[Buy Empty]|r %d x %s", s.n, FWC.ItemName(s.crate.id)))
		btn.Name:SetTextColor(1, 1, 1)
		btn.Sub:SetText("Cheapest empty crate for Receipt (click at AH)")
		btn.RightTop:SetText(FWC.FormatMoney(s.cost))
		btn.RightSub:SetText("+" .. FWC.FormatNumber(s.n * FWC.RECEIPT_REP) .. " rep")

	elseif row.mode == "receiptVendor" then
		local rp = row.plan
		btn.Back:Show()
		btn.Icon:SetTexture(FWC.RECEIPT_ICON)
		if (rp.receiptsToBuy or 0) > 0 then
			btn.Name:SetText(string.format("Buy %d x Forged Delivery Receipt", rp.receiptsToBuy))
		else
			btn.Name:SetText(string.format("Use %d x Owned Forged Delivery Receipt", rp.receiptsNeeded or 0))
		end
		btn.Name:SetTextColor(1, 0.92, 0.4)
		local shellsUsed = (rp.bagShellCount or 0) + (rp.buyShellCount or 0)
		btn.Sub:SetText(string.format("Costs %s Fav (have %s + %s earned) -> Stamp %d crate(s)",
			FWC.FormatNumber(rp.totalFavorNeeded or 0),
			FWC.FormatNumber(rp.ownedFavor or 0),
			FWC.FormatNumber(rp.favorEarned or 0),
			shellsUsed))
		btn.RightTop:SetText(FWC.FormatNumber(rp.totalFavorNeeded or 0) .. " Fav")
		btn.RightSub:SetText("+" .. FWC.FormatNumber(rp.receiptOnlyRep or rp.rep or 0) .. " rep")
	end
end

--------------------------------------------------------------------------------
-- Frame Construction
--------------------------------------------------------------------------------
local function CreateCard(parent, width, titleText, onClick, height)
	local card = CreateFrame("Button", nil, parent, "BackdropTemplate")
	card:SetSize(width, height or 68)
	card:SetBackdrop({
		bgFile = "Interface\\BUTTONS\\WHITE8X8",
		edgeFile = "Interface\\BUTTONS\\WHITE8X8",
		edgeSize = 1,
	})
	card:SetBackdropColor(0.10, 0.10, 0.12, 0.9)
	card:SetBackdropBorderColor(0.35, 0.35, 0.4, 1)

	card.Badge = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	card.Badge:SetPoint("TOPRIGHT", -6, -6)
	card.Badge:SetJustifyH("RIGHT")

	card.Title = card:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
	card.Title:SetPoint("TOPLEFT", 6, -6)
	card.Title:SetPoint("RIGHT", card.Badge, "LEFT", -4, 0)
	card.Title:SetJustifyH("LEFT")
	card.Title:SetWordWrap(false)
	card.Title:SetText(titleText)

	card.Stats = card:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	card.Stats:SetPoint("TOPLEFT", 6, -22)
	card.Stats:SetPoint("RIGHT", card, "RIGHT", -6, 0)
	card.Stats:SetJustifyH("LEFT")
	card.Stats:SetWordWrap(true)

	card:SetScript("OnClick", onClick)
	return card
end

local function CreateRadio(parent, label, onClick)
	local r = CreateFrame("CheckButton", nil, parent, "UIRadioButtonTemplate")
	if not r.text then
		r.text = r:CreateFontString(nil, "BACKGROUND", "GameFontNormalSmall")
		r.text:SetPoint("LEFT", r, "RIGHT", 3, 0)
	end
	r.text:SetText(label)
	r:SetScript("OnClick", onClick)
	return r
end

local function EnsureFrame()
	if frame then return frame end
	local f = CreateFrame("Frame", "FWC_PlannerWindow", UIParent, "ButtonFrameTemplate")
	f:SetSize(WIN_W, WIN_H)
	f:SetPoint("CENTER", UIParent, "CENTER", 0, 30)
	f:SetFrameStrata("HIGH")
	f:EnableMouse(true)
	f:SetMovable(true)
	f:SetClampedToScreen(true)
	f:RegisterForDrag("LeftButton")
	f:SetScript("OnDragStart", function(self) self:StartMoving() end)
	f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
	f:SetScript("OnShow", function() PlannerUI.Refresh() end)
	f:Hide()
	if ButtonFrameTemplate_HideButtonBar then ButtonFrameTemplate_HideButtonBar(f) end
	if type(UISpecialFrames) == "table" then table.insert(UISpecialFrames, "FWC_PlannerWindow") end

	local title = (f.TitleContainer and f.TitleContainer.TitleText) or f.TitleText
	if title then title:SetText("Forever Writs & Crates — Planner") end
	if f.SetPortraitToAsset then
		f:SetPortraitToAsset(FWC.WRIT_ICON)
	elseif f.PortraitContainer and f.PortraitContainer.portrait then
		f.PortraitContainer.portrait:SetTexture(FWC.WRIT_ICON)
	end

	-- Attic: faction & standing summary
	local headerInfo = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	headerInfo:SetPoint("TOPLEFT", f, "TOPLEFT", 64, -27)
	headerInfo:SetPoint("RIGHT", f, "RIGHT", -12, 0)
	headerInfo:SetHeight(32)
	headerInfo:SetJustifyH("LEFT")
	headerInfo:SetJustifyV("TOP")
	headerInfo:SetWordWrap(true)
	f.HeaderInfo = headerInfo

	local inset = f.Inset or f

	-- === TAB 1 (Rep & Route) Controls ===
	local repGroup = CreateFrame("Frame", nil, inset)
	repGroup:SetPoint("TOPLEFT", inset, "TOPLEFT", 8, -8)
	repGroup:SetPoint("TOPRIGHT", inset, "TOPRIGHT", -8, -8)
	repGroup:SetHeight(188)
	f.RepGroup = repGroup

	local goalLabel = repGroup:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
	goalLabel:SetPoint("TOPLEFT", 2, -2)
	goalLabel:SetText("Goal:")

	f.GoalRadios = {}
	local autoRadio = CreateRadio(repGroup, "Auto (Next)", function()
		FWC.Rep.SetGoalStanding(nil)
	end)
	autoRadio:SetPoint("LEFT", goalLabel, "RIGHT", 6, 0)
	autoRadio.standing = nil
	f.GoalRadios[#f.GoalRadios + 1] = autoRadio

	local prevR = autoRadio
	for _, st in ipairs(FWC.TARGET_STANDINGS) do
		local r = CreateRadio(repGroup, FWC.Rep.StandingLabel(st), function()
			FWC.Rep.SetGoalStanding(st)
		end)
		r:SetPoint("LEFT", prevR.text, "RIGHT", 10, 0)
		r.standing = st
		f.GoalRadios[#f.GoalRadios + 1] = r
		prevR = r
	end

	local gapLine = repGroup:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
	gapLine:SetPoint("TOPLEFT", goalLabel, "BOTTOMLEFT", 0, -10)
	gapLine:SetPoint("RIGHT", repGroup, "RIGHT", 0, 0)
	gapLine:SetJustifyH("LEFT")
	f.RepGap = gapLine

	-- Three plan cards: Fastest Writs vs Cheapest Writs vs Forged Receipts
	local cardW = math.floor((WIN_W - 50) / 3)
	local function AttachPlanCardTooltip(card, getPlan, label)
		card:SetScript("OnEnter", function(self)
			if not GameTooltip then return end
			local plan = getPlan()
			if not plan then return end
			local tip = GameTooltip
			tip:SetOwner(self, "ANCHOR_TOP")
			tip:AddLine(label, 1, 0.82, 0)
			if plan.locked then
				tip:AddLine(string.format("Requires Friendly (%s rep needed)", FWC.FormatNumber(plan.repToFriendly or 0)), 0.8, 0.8, 0.8)
			elseif (plan.rep or 0) > 0 then
				if plan.writCount then
					tip:AddLine(string.format("Writs: %d · +%s rep · ~%s",
						plan.writCount or 0, FWC.FormatNumber(plan.rep or 0), FWC.FormatTime(plan.secs or 0)), 0.9, 0.9, 0.9)
				else
					tip:AddLine(string.format("Receipts: %d · +%s rep · ~%s",
						plan.receiptsNeeded or 0, FWC.FormatNumber(plan.rep or 0), FWC.FormatTime(plan.secs or 0)), 0.9, 0.9, 0.9)
				end
				if (plan.upfrontCost or 0) > 0 then
					tip:AddLine("Upfront AH spend: " .. FWC.FormatMoney(plan.upfrontCost), 1, 1, 1)
				end
				if (plan.goldReward or 0) > 0 then
					tip:AddLine("Quest gold rewards: up to " .. FWC.FormatMoney(plan.goldReward), 1, 0.82, 0)
				end
				tip:AddLine("Net result: " .. FWC.FormatNetCost(plan.cost), 0.9, 0.9, 0.9)
			else
				tip:AddLine("Scan at the Auction House to price this plan.", 0.7, 0.7, 0.7)
			end
			tip:Show()
		end)
		card:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
	end

	f.FastCard = CreateCard(repGroup, cardW, "Fastest Writs", function()
		selectedPlanKind = "fastest"
		if FWC.db then FWC.db.planner.planKind = "fastest" end
		PlannerUI.Refresh()
	end, 78)
	f.FastCard:SetPoint("TOPLEFT", gapLine, "BOTTOMLEFT", 0, -8)
	AttachPlanCardTooltip(f.FastCard, function() return lastRepResult and lastRepResult.fastest end, "Fastest Writs")

	f.CheapCard = CreateCard(repGroup, cardW, "Cheapest Writs", function()
		selectedPlanKind = "cheapest"
		if FWC.db then FWC.db.planner.planKind = "cheapest" end
		PlannerUI.Refresh()
	end, 78)
	f.CheapCard:SetPoint("LEFT", f.FastCard, "RIGHT", 6, 0)
	AttachPlanCardTooltip(f.CheapCard, function() return lastRepResult and lastRepResult.cheapest end, "Cheapest Writs")

	f.ReceiptCard = CreateCard(repGroup, cardW, "Forged Receipts", function()
		selectedPlanKind = "receipts"
		if FWC.db then FWC.db.planner.planKind = "receipts" end
		PlannerUI.Refresh()
	end, 78)
	f.ReceiptCard:SetPoint("LEFT", f.CheapCard, "RIGHT", 6, 0)
	AttachPlanCardTooltip(f.ReceiptCard, function() return lastRepResult and lastRepResult.receipts end, "Forged Receipts")

	-- Action buttons under cards
	local startBtn = CreateFrame("Button", nil, repGroup, "UIPanelButtonTemplate")
	startBtn:SetSize(140, 24)
	startBtn:SetPoint("TOPLEFT", f.FastCard, "BOTTOMLEFT", 0, -8)
	startBtn:SetText("Start Route Guide")
	startBtn:SetScript("OnClick", function()
		if not lastRepResult then return end
		if selectedPlanKind == "receipts" then
			local rp = lastRepResult.receipts
			if rp and rp.unlockWrits and #(rp.unlockWrits.route or {}) > 0 then
				FWC.RouteGuide.StartPlan(rp.unlockWrits, "Unlock Friendly Writs")
				FWC.Print("Route started to unlock Friendly: %d writ(s), +%d rep, ~%s travel.",
					#rp.unlockWrits.route, rp.unlockWrits.rep, FWC.FormatTime(rp.unlockWrits.secs))
			else
				FWC.Print("Forged Delivery Receipts are turned in right in town — no travel route needed!")
			end
			return
		end
		local plan = (selectedPlanKind == "cheapest") and lastRepResult.cheapest or lastRepResult.fastest
		if not plan or #plan.route == 0 then
			FWC.Print("No writs in this plan yet. Scan at the Auction House first.")
			return
		end
		local label = (selectedPlanKind == "cheapest") and "Cheapest Writ Route" or "Fastest Writ Route"
		FWC.RouteGuide.StartPlan(plan, label)
		FWC.Print("Route started: %d writ(s), +%d rep, ~%s travel.", #plan.route, plan.rep, FWC.FormatTime(plan.secs))
	end)
	f.StartRouteBtn = startBtn

	local bagRouteBtn = CreateFrame("Button", nil, repGroup, "UIPanelButtonTemplate")
	bagRouteBtn:SetSize(150, 24)
	bagRouteBtn:SetPoint("LEFT", startBtn, "RIGHT", 8, 0)
	bagRouteBtn:SetText("Route My Bag Writs")
	bagRouteBtn:SetScript("OnClick", function()
		local plan = FWC.RoutePlanner.PlanOwnedWrits()
		if #plan.route == 0 then
			FWC.Print("No turn-in ready writs or completed quests found.")
		else
			FWC.RouteGuide.StartPlan(plan, "My Turn-in Route")
			FWC.Print("Started route: %d writ(s)%s (~%s travel).",
				plan.writCount or #plan.route,
				(plan.questCount and plan.questCount > 0) and string.format(" + %d quest(s)", plan.questCount) or "",
				FWC.FormatTime(plan.secs))
		end
		FWC.RoutePlanner.ReportSkipped(plan)
	end)
	f.BagRouteBtn = bagRouteBtn

	local ahHint = repGroup:CreateFontString(nil, "ARTWORK", "GameFontDisableSmall")
	ahHint:SetPoint("LEFT", bagRouteBtn, "RIGHT", 8, 0)
	ahHint:SetPoint("RIGHT", repGroup, "RIGHT", 0, 0)
	ahHint:SetJustifyH("LEFT")
	ahHint:SetText("Click row at AH to buy")

	local questCheck = CreateFrame("CheckButton", "FWC_IncludeQuestsCheck", repGroup, "UICheckButtonTemplate")
	questCheck:SetSize(22, 22)
	questCheck:SetPoint("TOPLEFT", startBtn, "BOTTOMLEFT", -2, -3)
	if not questCheck.text then
		questCheck.text = questCheck:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
		questCheck.text:SetPoint("LEFT", questCheck, "RIGHT", 4, 0)
	end
	questCheck.text:SetText("Include completed quests")
	questCheck:SetScript("OnClick", function(self)
		if FWC.db then FWC.db.includeCompletedQuests = self:GetChecked() and true or false end
		PlannerUI.Refresh()
	end)
	f.IncludeQuestsCheck = questCheck

	local pickQuestsBtn = CreateFrame("Button", nil, repGroup, "UIPanelButtonTemplate")
	pickQuestsBtn:SetSize(108, 20)
	pickQuestsBtn:SetPoint("LEFT", questCheck.text, "RIGHT", 12, 0)
	pickQuestsBtn:SetText("Pick Quests...")
	pickQuestsBtn:SetScript("OnClick", function()
		activeTab = "quests"
		PlannerUI.Refresh()
	end)
	f.PickQuestsBtn = pickQuestsBtn

	-- === TAB 2 (Favor) Controls ===
	local favorGroup = CreateFrame("Frame", nil, inset)
	favorGroup:SetPoint("TOPLEFT", inset, "TOPLEFT", 10, -10)
	favorGroup:SetPoint("TOPRIGHT", inset, "TOPRIGHT", -10, -10)
	favorGroup:SetHeight(134)
	favorGroup:Hide()
	f.FavorGroup = favorGroup

	local favLbl = favorGroup:CreateFontString(nil, "ARTWORK", "GameFontNormal")
	favLbl:SetPoint("TOPLEFT", 0, -4)
	favLbl:SetText("Target Merchant's Favor:")

	local favBox = CreateFrame("EditBox", "FWC_FavorInput", favorGroup, "InputBoxTemplate")
	favBox:SetSize(72, 22)
	favBox:SetPoint("LEFT", favLbl, "RIGHT", 12, 0)
	favBox:SetAutoFocus(false)
	favBox:SetNumeric(true)
	favBox:SetMaxLetters(6)
	favBox:SetScript("OnTextChanged", function(self, userInput)
		if userInput then
			FWC.Favor.SetGoal(tonumber(self:GetText()) or 0)
		end
	end)
	favBox:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
	favBox:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
	f.FavorBox = favBox

	local favSummary = favorGroup:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
	favSummary:SetPoint("TOPLEFT", favLbl, "BOTTOMLEFT", 0, -10)
	favSummary:SetPoint("RIGHT", favorGroup, "RIGHT", 0, 0)
	favSummary:SetJustifyH("LEFT")
	favSummary:SetWordWrap(false)
	f.FavorSummary = favSummary

	local favorCardW = math.floor((WIN_W - 44) / 2)
	f.FavorFastCard = CreateCard(favorGroup, favorCardW, "Fastest (Fewest Crates)", function()
		selectedFavorKind = "fastest"
		if FWC.db and FWC.db.planner then FWC.db.planner.favorPlanKind = "fastest" end
		PlannerUI.Refresh()
	end)
	f.FavorFastCard:SetPoint("TOPLEFT", favSummary, "BOTTOMLEFT", 0, -8)

	f.FavorCheapCard = CreateCard(favorGroup, favorCardW, "Cheapest", function()
		selectedFavorKind = "cheapest"
		if FWC.db and FWC.db.planner then FWC.db.planner.favorPlanKind = "cheapest" end
		PlannerUI.Refresh()
	end)
	f.FavorCheapCard:SetPoint("LEFT", f.FavorFastCard, "RIGHT", 6, 0)

	-- === TAB 4 (Completed Quests Picker) Controls ===
	local questGroup = CreateFrame("Frame", nil, inset)
	questGroup:SetPoint("TOPLEFT", inset, "TOPLEFT", 10, -8)
	questGroup:SetPoint("TOPRIGHT", inset, "TOPRIGHT", -10, -8)
	questGroup:SetHeight(42)
	questGroup:Hide()
	f.QuestGroup = questGroup

	local selOpenBtn = CreateFrame("Button", nil, questGroup, "UIPanelButtonTemplate")
	selOpenBtn:SetSize(134, 22)
	selOpenBtn:SetPoint("TOPLEFT", 0, -4)
	selOpenBtn:SetText("Select Open-World")
	selOpenBtn:SetScript("OnClick", function()
		for _, q in ipairs(FWC.RoutePlanner.AllCompletedQuestStops()) do
			FWC.RoutePlanner.SetQuestSelected(q.questID, not (q.isDungeon or q.isRaid))
		end
		PlannerUI.Refresh()
	end)

	local deselAllBtn = CreateFrame("Button", nil, questGroup, "UIPanelButtonTemplate")
	deselAllBtn:SetSize(104, 22)
	deselAllBtn:SetPoint("LEFT", selOpenBtn, "RIGHT", 8, 0)
	deselAllBtn:SetText("Deselect All")
	deselAllBtn:SetScript("OnClick", function()
		for _, q in ipairs(FWC.RoutePlanner.AllCompletedQuestStops()) do
			FWC.RoutePlanner.SetQuestSelected(q.questID, false)
		end
		PlannerUI.Refresh()
	end)

	local routeQuestsBtn = CreateFrame("Button", nil, questGroup, "UIPanelButtonTemplate")
	routeQuestsBtn:SetSize(130, 22)
	routeQuestsBtn:SetPoint("LEFT", deselAllBtn, "RIGHT", 8, 0)
	routeQuestsBtn:SetText("Build Route Now")
	routeQuestsBtn:SetScript("OnClick", function()
		local plan = FWC.RoutePlanner.PlanOwnedWrits()
		if #plan.route == 0 then
			FWC.Print("No turn-in ready writs or selected quests found.")
		else
			FWC.RouteGuide.StartPlan(plan, "My Turn-in Route")
			FWC.Print("Started route: %d writ(s)%s (~%s travel).",
				plan.writCount or 0,
				(plan.questCount and plan.questCount > 0) and string.format(" + %d quest(s)", plan.questCount) or "",
				FWC.FormatTime(plan.secs))
		end
	end)

	-- === Shared ScrollBox ===
	if CreateScrollBoxListLinearView and ScrollUtil and ScrollUtil.InitScrollBoxListWithScrollBar then
		local scrollBox = CreateFrame("Frame", nil, inset, "WowScrollBoxList")
		scrollBox:SetPoint("TOPLEFT", inset, "TOPLEFT", 4, -162)
		scrollBox:SetPoint("BOTTOMRIGHT", inset, "BOTTOMRIGHT", -22, 4)
		local scrollBar = CreateFrame("EventFrame", nil, inset, "MinimalScrollBar")
		scrollBar:SetPoint("TOPLEFT", scrollBox, "TOPRIGHT", 4, -2)
		scrollBar:SetPoint("BOTTOMLEFT", scrollBox, "BOTTOMRIGHT", 4, 2)
		local view = CreateScrollBoxListLinearView()
		view:SetElementExtent(ROW_H)
		view:SetElementInitializer("Button", InitRow)
		ScrollUtil.InitScrollBoxListWithScrollBar(scrollBox, scrollBar, view)
		f.ScrollBox = scrollBox
	end

	-- Tabs
	local function MakeTab(idx, label, mode)
		local t = CreateFrame("Button", "FWC_PlannerTab" .. idx, f, "PanelTabButtonTemplate")
		t:SetID(idx)
		t:SetText(label)
		t:SetScript("OnClick", function()
			activeTab = mode
			PlannerUI.Refresh()
		end)
		return t
	end
	local t1 = MakeTab(1, "Rep & Route", "rep")
	t1:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 14, -28)
	local t2 = MakeTab(2, "Favor", "favor")
	t2:SetPoint("LEFT", t1, "RIGHT", TAB_GAP, 0)
	local t3 = MakeTab(3, "By Zone", "zones")
	t3:SetPoint("LEFT", t2, "RIGHT", TAB_GAP, 0)
	local t4 = MakeTab(4, "Quests", "quests")
	t4:SetPoint("LEFT", t3, "RIGHT", TAB_GAP, 0)
	f.Tabs = { t1, t2, t3, t4 }
	f.numTabs = 4
	f.tabPadding, f.minTabWidth = TAB_PADDING, MIN_TAB_W

	frame = f
	return f
end

function PlannerUI.Refresh()
	if not frame or not frame:IsShown() then return end
	if FWC.db and FWC.db.planner.planKind then selectedPlanKind = FWC.db.planner.planKind end
	if FWC.db and FWC.db.planner.favorPlanKind then selectedFavorKind = FWC.db.planner.favorPlanKind end

	local tabIdx = (activeTab == "rep" and 1) or (activeTab == "favor" and 2) or (activeTab == "zones" and 3) or 4
	if PanelTemplates_SetTab then PanelTemplates_SetTab(frame, tabIdx) end
	ResizeTabs(frame)

	frame.RepGroup:SetShown(activeTab == "rep")
	frame.FavorGroup:SetShown(activeTab == "favor")
	frame.QuestGroup:SetShown(activeTab == "quests")

	local topOffset = (activeTab == "rep" and -202) or (activeTab == "favor" and -148) or (activeTab == "quests" and -46) or -8
	if frame.ScrollBox then
		frame.ScrollBox:ClearAllPoints()
		frame.ScrollBox:SetPoint("TOPLEFT", frame.Inset or frame, "TOPLEFT", 4, topOffset)
		frame.ScrollBox:SetPoint("BOTTOMRIGHT", frame.Inset or frame, "BOTTOMRIGHT", -22, 4)
	end

	local rows = {}

	if activeTab == "rep" then
		local res = FWC.RoutePlanner.PlanForStanding()
		local status = res.status
		lastRepResult = res

		local curLabel = FWC.Rep.StandingLabel(status.reaction)
		local goalLabel = FWC.Rep.StandingLabel(res.targetStanding)
		frame.HeaderInfo:SetText(string.format("%s — Current: |cff40ff40%s|r (%s / %s)\nAll faction flights & boats assumed available.",
			status.name, curLabel, FWC.FormatNumber(status.standing - status.bottom), FWC.FormatNumber(status.top - status.bottom)))

		local savedSel = FWC.charDB and FWC.charDB.repGoalStanding or nil
		for _, r in ipairs(frame.GoalRadios) do
			if r.standing and r.standing <= (status.reaction or 4) then
				r:SetChecked(false)
				r:Disable()
				r.text:SetTextColor(0.45, 0.45, 0.45)
			else
				r:Enable()
				local checked = (r.standing == savedSel)
				r:SetChecked(checked)
				if checked then
					r.text:SetTextColor(1, 0.82, 0)
				else
					r.text:SetTextColor(0.9, 0.9, 0.9)
				end
			end
		end
		if frame.IncludeQuestsCheck then
			frame.IncludeQuestsCheck:SetChecked(FWC.RoutePlanner.IncludeQuestsEnabled())
		end

		if res.needRep <= 0 then
			frame.RepGap:SetText("|cff40ff40You have already reached " .. goalLabel .. "!|r")
		else
			local autoTag = res.isAutoTarget and " (Auto)" or ""
			frame.RepGap:SetText(string.format("Goal: |cffffd100%s%s|r — %s reputation needed",
				goalLabel, autoTag, FWC.FormatNumber(res.needRep)))
		end

		local function BadgeText(kind)
			local isCheap = (res.bestCheapest and (
				(kind == "receipts" and res.bestCheapest.method == "receipts")
				or (kind == "cheapest" and res.bestCheapest.method == "writs")
			))
			local isFast = (res.bestFastest and (
				(kind == "receipts" and res.bestFastest.method == "receipts")
				or (kind == "fastest" and res.bestFastest.method == "writs")
			))
			if isCheap and isFast then return "|cff40ff40[Best]|r" end
			if isCheap then return "|cff40ff40[Cheapest]|r" end
			if isFast then return "|cff66ddff[Fastest]|r" end
			return ""
		end

		local function StyleCard(card, selected, badge, statsText)
			if selected then
				card:SetBackdropColor(0.12, 0.24, 0.20, 0.95)
				card:SetBackdropBorderColor(0.25, 0.9, 0.6, 1)
			else
				card:SetBackdropColor(0.10, 0.10, 0.12, 0.9)
				card:SetBackdropBorderColor(0.35, 0.35, 0.4, 1)
			end
			if card.Badge then card.Badge:SetText(badge or "") end
			card.Stats:SetText(statsText)
		end

		local function WritStats(plan)
			if not plan or #plan.route == 0 then
				return "|cffaaaaaaNo writs available.\nScan at AH.|r"
			end
			local qStr = (plan.questCount and plan.questCount > 0) and string.format("+%dq", plan.questCount) or ""
			local incStr = (not plan.complete and res.needRep > 0) and " |cffffaa44(Part)|r" or ""
			local buyStr = FWC.FormatMoney(plan.upfrontCost or 0)
			local netStr = FWC.FormatNetCost(plan.cost)
			return string.format("%dw%s · +%s rep%s\n~%s · Buy %s\nNet: %s",
				plan.writCount or #plan.route, qStr, FWC.FormatNumber(plan.rep), incStr,
				FWC.FormatTime(plan.secs), buyStr, netStr)
		end

		local function ReceiptStats(rp)
			if not rp or res.needRep <= 0 then
				return "|cffaaaaaaGoal reached.|r"
			end
			if rp.locked then
				return "|cffaaaaaaRequires Friendly\nUse Writs first|r"
			end
			if (rp.rep or 0) <= 0 then
				return "|cffaaaaaaScan at AH to price\ncrates & materials|r"
			end
			local uStr = (rp.unlockWrits and (rp.unlockWrits.writCount or 0) > 0)
				and string.format("+%dw", rp.unlockWrits.writCount) or ""
			local incStr = (not rp.complete) and " |cffffaa44(Part)|r" or ""
			return string.format("%d rec%s · +%s%s\n~%s · %s",
				rp.receiptsNeeded or 0, uStr, FWC.FormatNumber(rp.rep), incStr,
				FWC.FormatTime(rp.secs), FWC.FormatMoney(rp.cost))
		end

		StyleCard(frame.FastCard, selectedPlanKind == "fastest", BadgeText("fastest"), WritStats(res.fastest))
		StyleCard(frame.CheapCard, selectedPlanKind == "cheapest", BadgeText("cheapest"), WritStats(res.cheapest))
		StyleCard(frame.ReceiptCard, selectedPlanKind == "receipts", BadgeText("receipts"), ReceiptStats(res.receipts))

		local bagFill = FWC.RoutePlanner.UnfulfilledOwnedWrits()
		if #bagFill > 0 then
			rows[#rows + 1] = {
				mode = "receiptHeader",
				icon = FWC.WRIT_ICON,
				title = string.format("Bag Writs to Fill (%d)", #bagFill),
				sub = "Click any writ at the AH to buy its required item.",
			}
			for _, stop in ipairs(bagFill) do
				rows[#rows + 1] = { mode = "repStop", stop = stop, bagFill = true }
			end
		end

		if selectedPlanKind == "receipts" then
			local rp = res.receipts
			if rp and not rp.locked then
				if rp.unlockWrits and #(rp.unlockWrits.route or {}) > 0 then
					rows[#rows + 1] = {
						mode = "receiptHeader",
						icon = FWC.WRIT_ICON,
						title = string.format("Step 1: %d Writ(s) to reach Friendly (+%s rep)",
							rp.unlockWrits.writCount or 0, FWC.FormatNumber(rp.unlockWrits.rep or 0)),
						sub = string.format("Required before Forged Delivery Receipts unlock · %s · ~%s",
							FWC.FormatMoney(rp.unlockWrits.cost), FWC.FormatTime(rp.unlockWrits.secs)),
					}
					for idx, stop in ipairs(rp.unlockWrits.route) do
						rows[#rows + 1] = { mode = "repStop", index = idx, stop = stop }
					end
				end
				for _, pick in ipairs(rp.bagFavorPicks or {}) do
					rows[#rows + 1] = { mode = "receiptBagFavor", pick = pick }
				end
				for _, pick in ipairs(rp.buyFavorPicks or {}) do
					rows[#rows + 1] = { mode = "receiptBuyFavor", pick = pick }
				end
				for _, shell in ipairs(rp.bagShells or {}) do
					rows[#rows + 1] = { mode = "receiptBagShell", shell = shell }
				end
				for _, shell in ipairs(rp.buyShells or {}) do
					rows[#rows + 1] = { mode = "receiptBuyShell", shell = shell }
				end
				if (rp.receiptsNeeded or 0) > 0 then
					rows[#rows + 1] = { mode = "receiptVendor", plan = rp }
				end
			end
		else
			local chosen = (selectedPlanKind == "cheapest") and res.cheapest or res.fastest
			for idx, stop in ipairs(chosen.route) do
				rows[#rows + 1] = { mode = "repStop", index = idx, stop = stop }
			end
		end

	elseif activeTab == "favor" then
		local res = FWC.Valuation.PlanFavorGoal()
		local cheap = res.cheapest or res.plan
		local fast = res.fastest
		frame.HeaderInfo:SetText(string.format("Current: |cff40ff40%s|r %s · Unfilled bag crates: %d\nSynced with the Auction House Crates tab goal.",
			FWC.FormatNumber(res.owned), FWC.FavorName(), res.bagCratesTotal))
		if not frame.FavorBox:HasFocus() then
			frame.FavorBox:SetText(res.goal > 0 and tostring(res.goal) or "")
		end

		local function StyleFavorCard(card, selected, badge, statsText)
			if selected then
				card:SetBackdropColor(0.12, 0.24, 0.20, 0.95)
				card:SetBackdropBorderColor(0.25, 0.9, 0.6, 1)
			else
				card:SetBackdropColor(0.10, 0.10, 0.12, 0.9)
				card:SetBackdropBorderColor(0.35, 0.35, 0.4, 1)
			end
			if card.Badge then card.Badge:SetText(badge or "") end
			card.Stats:SetText(statsText)
		end

		local function FavorCardStats(p)
			if res.goal <= 0 then
				return "|cffaaaaaaEnter a goal above.|r"
			elseif res.need <= 0 then
				return "|cff40ff40Goal reached.|r"
			elseif not p or p.achieved <= 0 then
				return "|cffaaaaaaNo crate prices yet.\nScan Crates at AH.|r"
			end
			local bd = {}
			if (p.bagCount or 0) > 0 then bd[#bd + 1] = p.bagCount .. "b" end
			if (p.buyCount or 0) > 0 then bd[#bd + 1] = p.buyCount .. "a" end
			local bdStr = (#bd > 0) and (" (" .. table.concat(bd, "+") .. ")") or ""
			local incStr = (not p.complete) and " |cffffaa44(Part)|r" or ""
			return string.format("%d crate%s%s · +%s Fav%s\n%s%s",
				p.crateCount, p.crateCount == 1 and "" or "s", bdStr,
				FWC.FormatNumber(p.achieved), incStr,
				p.estimate and "~" or "", FWC.FormatMoney(p.cost))
		end

		local bothSame = cheap and fast and cheap.achieved > 0 and fast.achieved > 0
			and cheap.crateCount == fast.crateCount and cheap.cost == fast.cost
		local fastBadge = (res.need > 0 and fast and fast.achieved > 0) and (bothSame and "|cff40ff40[Best]|r" or "|cff66ddff[Fastest]|r") or ""
		local cheapBadge = (res.need > 0 and cheap and cheap.achieved > 0) and (bothSame and "|cff40ff40[Best]|r" or "|cff40ff40[Cheapest]|r") or ""

		StyleFavorCard(frame.FavorFastCard, selectedFavorKind == "fastest", fastBadge, FavorCardStats(fast))
		StyleFavorCard(frame.FavorCheapCard, selectedFavorKind == "cheapest", cheapBadge, FavorCardStats(cheap))

		local chosen = (selectedFavorKind == "fastest") and fast or cheap
		if res.goal <= 0 then
			frame.FavorSummary:SetText("Enter your target total Merchant's Favor above (e.g. 30, 60, 270).")
		elseif res.need <= 0 then
			frame.FavorSummary:SetText(string.format("|cff40ff40Goal reached!|r You have %s / %s %s.",
				FWC.FormatNumber(res.owned), FWC.FormatNumber(res.goal), FWC.FavorName()))
		elseif not chosen or chosen.achieved <= 0 then
			frame.FavorSummary:SetText("|cffff8844No crate prices yet. Scan Crates at the Auction House.|r")
		else
			local prefix = chosen.complete and "|cff40ff40" or "|cffffaa44Partial: "
			frame.FavorSummary:SetText(string.format("Need %s more Favor · %s+%s achieved|r — Click any row at AH to buy",
				FWC.FormatNumber(res.need), prefix, FWC.FormatNumber(chosen.achieved)))
		end
		for _, pick in ipairs((chosen and chosen.picks) or {}) do
			rows[#rows + 1] = { mode = "favorPick", pick = pick }
		end

	elseif activeTab == "zones" then
		local status = FWC.Rep.GetStatus()
		frame.HeaderInfo:SetText(string.format("%s — All 150 Craftsman's Writs grouped by hand-in zone.\nClick any writ while at the Auction House to search & buy it.", status.name))
		rows = BuildZoneRows()

	else -- quests
		local allQ = FWC.RoutePlanner.AllCompletedQuestStops()
		local selCount = 0
		for _, q in ipairs(allQ) do
			if q.pos and FWC.RoutePlanner.IsQuestSelected(q) then selCount = selCount + 1 end
			rows[#rows + 1] = { mode = "questPick", qStop = q }
		end
		frame.HeaderInfo:SetText(string.format("Completed Quests: %d of %d selected for routing.\nDungeon & Raid quests are excluded by default. Click any row to toggle.", selCount, #allQ))
	end

	if frame.ScrollBox and CreateDataProvider then
		frame.ScrollBox:SetDataProvider(CreateDataProvider(rows), true)
	end
end

function PlannerUI.Show()
	local f = EnsureFrame()
	f:Show()
	PlannerUI.Refresh()
end

function PlannerUI.OpenWithPlan(planKind)
	activeTab = "rep"
	if planKind == "fastest" or planKind == "cheapest" or planKind == "receipts" then
		selectedPlanKind = planKind
		if FWC.db and FWC.db.planner then FWC.db.planner.planKind = planKind end
	end
	PlannerUI.Show()
end

function PlannerUI.OpenFavorTab(kind)
	activeTab = "favor"
	if kind == "fastest" or kind == "cheapest" then
		selectedFavorKind = kind
		if FWC.db and FWC.db.planner then FWC.db.planner.favorPlanKind = kind end
	end
	PlannerUI.Show()
end

function PlannerUI.Hide()
	if frame then frame:Hide() end
end

function PlannerUI.Toggle()
	if frame and frame:IsShown() then PlannerUI.Hide() else PlannerUI.Show() end
end

FWC.On("UPDATE_FACTION", function() if frame and frame:IsShown() then FWC.RefreshUI() end end)
FWC.On("CURRENCY_DISPLAY_UPDATE", function() if frame and frame:IsShown() then FWC.RefreshUI() end end)
