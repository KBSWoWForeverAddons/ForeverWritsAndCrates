-- Forever Writs and Crates: Market valuation and greedy Favor/Receipt calculator.
local _, FWC = ...

local V = {}
FWC.Valuation = V

V.MAX_PLAN_STEPS = 3000
V.RECEIPT_BASE_SECS = 30
V.RECEIPT_STAMP_SECS = 5
V.RECEIPT_FAVOR_CRATE_SECS = 10

local sortedExactCache = setmetatable({}, { __mode = "k" })

local function GetSortedExact(entry)
	local raw = entry and entry.exact
	if type(raw) ~= "table" then return nil end
	local cached = sortedExactCache[raw]
	if cached then return cached end
	local levels = {}
	for i = 1, #raw do
		local lvl = raw[i]
		if type(lvl.unit) == "number" and type(lvl.qty) == "number" and lvl.qty > 0 then
			levels[#levels + 1] = lvl
		end
	end
	table.sort(levels, function(a, b)
		if a.unit ~= b.unit then return a.unit < b.unit end
		return a.qty < b.qty
	end)
	sortedExactCache[raw] = levels
	return levels
end

local function QuoteCostOnly(entry, count)
	if type(entry) ~= "table" then return nil, false end
	if type(entry.exact) == "table" then
		local levels = GetSortedExact(entry)
		local got, cost = 0, 0
		for i = 1, #levels do
			local lvl = levels[i]
			if got >= count then break end
			local take = lvl.whole and lvl.qty or math.min(count - got, lvl.qty)
			got = got + take
			cost = cost + take * lvl.unit
		end
		if got >= count then return cost, false end
		return nil, false
	end
	local qty = tonumber(entry.qty)
	if qty == nil and type(entry.min) == "number" then
		return entry.min * count, true
	end
	if type(entry.min) == "number" and (qty or 0) >= count then
		return entry.min * count, true
	end
	return nil, false
end

function V.Quote(entry, count)
	local q = { count = count, exact = false, listed = false }
	if type(entry) ~= "table" then
		q.unknown = true
		return q
	end
	q.at = entry.at
	q.source = entry.source
	q.seenDays = entry.seenDays

	if type(entry.exact) == "table" then
		q.exact = true
		local levels = GetSortedExact(entry)
		local got, cost = 0, 0
		for i = 1, #levels do
			local lvl = levels[i]
			if got >= count then break end
			local take = lvl.whole and lvl.qty or math.min(count - got, lvl.qty)
			got = got + take
			cost = cost + take * lvl.unit
		end
		q.listed = got > 0
		if got >= count then
			q.cost = cost
			q.unit = got > 0 and (cost / got) or 0
			q.surplus = got - count
		else
			q.short = count - got
			if levels[1] then q.unit = levels[1].unit end
		end
		return q
	end

	local qty = tonumber(entry.qty)
	if qty == nil and type(entry.min) == "number" then
		q.listed, q.stockUnknown = true, true
		q.cost, q.unit, q.surplus = entry.min * count, entry.min, 0
		return q
	end
	qty = qty or 0
	q.listed = qty > 0
	if type(entry.min) == "number" and qty >= count then
		q.cost = entry.min * count
		q.unit = entry.min
		q.surplus = 0
	else
		q.short = count - qty
		if type(entry.min) == "number" then q.unit = entry.min end
	end
	return q
end

function V.BetterQuote(a, b)
	if not b then return true end
	if a.cost and b.cost then return a.cost < b.cost end
	if a.cost then return true end
	if b.cost then return false end
	if a.unknown ~= b.unknown then return not a.unknown end
	return (a.short or math.huge) < (b.short or math.huge)
end

function V.BundleQuote(book, bundle)
	local best
	for _, id in ipairs(bundle.items or {}) do
		local q = V.Quote(book.items[id], bundle.count)
		q.item = id
		if V.BetterQuote(q, best) then best = q end
	end
	if not best then
		best = { count = bundle.count, unknown = true, exact = false, listed = false }
	end
	best.bundle = bundle
	return best
end

function V.CrateBagProgress(crate)
	local bagCount = FWC.BagCount(crate.id)
	if bagCount <= 0 then
		return { bagCount = 0, covered = 0, remaining = 0 }
	end
	local fillable = 0
	for _, bundle in ipairs(crate.bundles or {}) do
		local need = bundle.count or 1
		if need > 0 then
			for _, matID in ipairs(bundle.items or {}) do
				local have = FWC.TotalOwnedCount and FWC.TotalOwnedCount(matID) or FWC.BagCount(matID)
				if have >= need then
					fillable = fillable + math.floor(have / need)
				end
			end
		end
	end
	local covered = math.min(bagCount, fillable)
	return { bagCount = bagCount, covered = covered, remaining = math.max(0, bagCount - covered) }
end

function V.EvaluateCrate(book, crate)
	local row = { kind = "crate", crate = crate, id = crate.id, bundles = {} }
	row.bagProgress = V.CrateBagProgress(crate)
	local best
	for i, bundle in ipairs(crate.bundles or {}) do
		local q = V.BundleQuote(book, bundle)
		q.index = i
		row.bundles[i] = q
		if V.BetterQuote(q, best) then best = q end
	end
	row.fill = best
	row.crateQuote = V.Quote(book.items[crate.id], 1)
	row.bagCount = FWC.BagCount(crate.id)
	row.quality = FWC.ItemQuality(crate.id, crate.quality)
	row.tier = crate.tier
	row.minLevel = FWC.CrateMinLevel(crate)
	row.meetsLevel = FWC.CrateMeetsLevel(crate)
	row.favor = FWC.CrateFavor(crate)
	if best and best.cost and row.favor then
		row.perFavor = best.cost / row.favor
		if row.crateQuote.cost then
			row.total = best.cost + row.crateQuote.cost
			row.totalPerFavor = row.total / row.favor
		end
	end
	row.score = row.totalPerFavor
	row.fillScore = row.perFavor
	row.estimate = (best ~= nil and best.cost ~= nil and not best.exact)
		or (row.crateQuote.cost ~= nil and not row.crateQuote.exact)
	return row
end

function V.EvaluateWrit(book, writ)
	local row = { kind = "writ", writ = writ, id = writ.id, quest = writ.quest, needs = {} }
	local cost, allKnown, allUnknown, anyListed, est, latestAt = 0, true, true, false, false, nil
	for i, need in ipairs(writ.needs or {}) do
		local q = V.Quote(book.items[need.item], need.count)
		q.item = need.item
		q.index = i
		row.needs[i] = q
		if q.cost then
			cost = cost + q.cost
			if not q.exact then est = true end
		else
			allKnown = false
		end
		if not q.unknown then allUnknown = false end
		if q.listed then anyListed = true end
		if q.at and (not latestAt or q.at > latestAt) then latestAt = q.at end
	end
	if #row.needs == 0 then allKnown = false end
	row.fill = { cost = allKnown and cost or nil, exact = allKnown and not est, unknown = allUnknown, listed = anyListed, at = latestAt }
	row.writQuote = V.Quote(book.items[writ.id], 1)
	row.quality = FWC.ItemQuality(writ.id, 3)
	row.rep = FWC.Writs.Rep(writ)
	row.goldReward = FWC.Writs.GoldReward(writ) or 0
	if row.fill.cost and row.rep then
		row.fillNet = row.fill.cost - row.goldReward
		row.fillPerHundred = row.fillNet / row.rep * 100
		if row.writQuote.cost then
			row.grossTotal = row.fill.cost + row.writQuote.cost
			row.total = row.grossTotal - row.goldReward
			row.perHundred = row.total / row.rep * 100
		end
	end
	row.score = row.perHundred
	row.fillScore = row.fillPerHundred
	row.estimate = (row.fill.cost ~= nil and not row.fill.exact)
		or (row.writQuote.cost ~= nil and not row.writQuote.exact)
	return row
end

function V.CheapestFavorRate(book, crates)
	local best
	for _, c in ipairs(crates or {}) do
		local r = V.EvaluateCrate(book, c)
		if r.totalPerFavor and (not best or r.totalPerFavor < best.totalPerFavor) then best = r end
	end
	return best and best.totalPerFavor or nil, best
end

function V.CheapestEmptyCrate(book, crates)
	local bestQ, bestCrate
	for _, c in ipairs(crates or {}) do
		local q = V.Quote(book.items[c.id], 1)
		if V.BetterQuote(q, bestQ) then bestQ, bestCrate = q, c end
	end
	return bestQ, bestCrate
end

function V.EvaluateReceipt(book, crates)
	local row = {
		kind = "receipt",
		id = FWC.RECEIPT_ITEM,
		favor = FWC.RECEIPT_FAVOR,
		rep = FWC.RECEIPT_REP,
		quality = FWC.ItemQuality(FWC.RECEIPT_ITEM, 1),
	}
	row.favorRate, row.favorRow = V.CheapestFavorRate(book, crates)
	row.emptyQuote, row.emptyCrate = V.CheapestEmptyCrate(book, crates)
	if row.favorRate then row.favorCost = row.favorRate * FWC.RECEIPT_FAVOR end
	if row.favorCost and row.emptyQuote and row.emptyQuote.cost then
		row.total = row.favorCost + row.emptyQuote.cost
		row.perHundred = row.total / row.rep * 100
	end
	row.score = row.perHundred
	row.fill = { unknown = (row.emptyQuote == nil or row.emptyQuote.unknown == true) and row.favorRow == nil }
	row.estimate = (row.favorRow ~= nil and row.favorRow.estimate == true)
		or (row.emptyQuote ~= nil and row.emptyQuote.cost ~= nil and not row.emptyQuote.exact)
	return row
end

local function RowRank(row)
	if row.score then return 1 end
	if row.fillScore then return 2 end
	if row.fill and not row.fill.unknown then return 3 end
	return 4
end

function V.SortByCost(rows)
	table.sort(rows, function(a, b)
		local ra, rb = RowRank(a), RowRank(b)
		if ra ~= rb then return ra < rb end
		if ra == 1 and a.score ~= b.score then return a.score < b.score end
		if ra == 2 and a.fillScore ~= b.fillScore then return a.fillScore < b.fillScore end
		return a.id < b.id
	end)
	return rows
end

function V.EvaluateAllCrates(book)
	local rows = {}
	for _, c in ipairs(FWC.Crates()) do rows[#rows + 1] = V.EvaluateCrate(book, c) end
	table.sort(rows, function(a, b)
		if a.meetsLevel ~= b.meetsLevel then return a.meetsLevel end
		local ra, rb = RowRank(a), RowRank(b)
		if ra ~= rb then return ra < rb end
		if ra == 1 and a.score ~= b.score then return a.score < b.score end
		if ra == 2 and a.fillScore ~= b.fillScore then return a.fillScore < b.fillScore end
		return a.id < b.id
	end)
	return rows
end

function V.EvaluateOwnedCrates(book)
	local rows = {}
	for _, c in ipairs(FWC.OwnedCrates()) do
		local row = V.EvaluateCrate(book, c)
		row.ownedMode = true
		row.score = row.perFavor
		row.estimate = (row.fill ~= nil and row.fill.cost ~= nil and not row.fill.exact)
		rows[#rows + 1] = row
	end
	table.sort(rows, function(a, b)
		if a.meetsLevel ~= b.meetsLevel then return a.meetsLevel end
		local aNeed = (a.bagProgress and a.bagProgress.remaining or 0) > 0
		local bNeed = (b.bagProgress and b.bagProgress.remaining or 0) > 0
		if aNeed ~= bNeed then return aNeed end
		local ca = a.fill and a.fill.cost or nil
		local cb = b.fill and b.fill.cost or nil
		if (ca ~= nil) ~= (cb ~= nil) then return ca ~= nil end
		if ca and cb and ca ~= cb then return ca < cb end
		return a.id < b.id
	end)
	return rows
end

function V.EvaluateAllWrits(book)
	local rows = {}
	for _, w in ipairs(FWC.WritsList()) do rows[#rows + 1] = V.EvaluateWrit(book, w) end
	return V.SortByCost(rows)
end

--------------------------------------------------------------------------------
-- Greedy Favor Calculator (handles stock depletion across shared materials)
--------------------------------------------------------------------------------
local cachedCrateOffers = nil

function V.CrateOffers(crates)
	local isDefault = (crates == nil or crates == FWC.Crates())
	if isDefault and cachedCrateOffers and #cachedCrateOffers > 0 then
		return cachedCrateOffers
	end
	local offers = {}
	for _, c in ipairs(crates or FWC.Crates()) do
		local favor = FWC.CrateFavor(c)
		if favor then
			for _, b in ipairs(c.bundles or {}) do
				for _, itemID in ipairs(b.items or {}) do
					offers[#offers + 1] = {
						kind = "crate",
						entry = c,
						value = favor,
						bundle = b,
						item = itemID,
						items = { { id = c.id, count = 1 }, { id = itemID, count = b.count } },
					}
				end
			end
		end
	end
	if isDefault and #offers > 0 then
		cachedCrateOffers = offers
	end
	return offers
end

local function AvailableStock(entry, usedQty)
	if type(entry) ~= "table" then return 0 end
	if type(entry.exact) == "table" then
		local total = 0
		for _, lvl in ipairs(entry.exact) do
			if type(lvl.unit) == "number" and type(lvl.qty) == "number" and lvl.qty > 0 then
				total = total + lvl.qty
			end
		end
		return math.max(0, total - (usedQty or 0))
	end
	if entry.qty == nil and type(entry.min) == "number" then
		return math.huge
	end
	return math.max(0, (tonumber(entry.qty) or 0) - (usedQty or 0))
end

local function MarginalItemCost(book, usedAH, itemID, count)
	local entry = book.items[itemID]
	if type(entry) ~= "table" then return nil end
	local have = usedAH[itemID] or 0
	if type(entry.exact) ~= "table" then
		local qty = tonumber(entry.qty)
		if type(entry.min) == "number" and (qty == nil or qty >= (have + count)) then
			return entry.min * count, true
		end
		return nil
	end
	local afterCost, est = QuoteCostOnly(entry, have + count)
	if not afterCost then return nil end
	local beforeCost = have > 0 and QuoteCostOnly(entry, have) or 0
	return afterCost - (beforeCost or 0), est
end

function V.PlanFavor(book, targetFavor, mode)
	mode = (mode == "fastest") and "fastest" or "cheapest"
	local plan = {
		mode = mode,
		target = targetFavor or 0,
		achieved = 0,
		cost = 0,
		bagCount = 0,
		buyCount = 0,
		crateCount = 0,
		picks = {},
		estimate = false,
		complete = false,
		short = 0,
		used = {},
	}
	if type(targetFavor) ~= "number" or targetFavor <= 0 then
		plan.complete = true
		return plan
	end

	local crates = FWC.EligibleCrates()
	local bagPool = {}
	for _, c in ipairs(crates) do
		local cnt = FWC.BagCount(c.id) or 0
		if cnt > 0 then
			bagPool[c.id] = cnt
		end
	end

	local offers = V.CrateOffers(crates)
	local used, byKey = plan.used, {}

	for _ = 1, V.MAX_PLAN_STEPS do
		if plan.achieved >= targetFavor then break end
		local remaining = targetFavor - plan.achieved

		local minFavorThreshold = 0
		local maxFavor = nil
		if mode == "fastest" then
			for _, c in ipairs(crates) do
				if (bagPool[c.id] or 0) > 0 then
					local favor = FWC.CrateFavor(c)
					if favor and (not maxFavor or favor > maxFavor) then
						for _, b in ipairs(c.bundles or {}) do
							local hit = false
							for _, itemID in ipairs(b.items or {}) do
								if MarginalItemCost(book, used, itemID, b.count) then
									maxFavor = favor
									hit = true
									break
								end
							end
							if hit then break end
						end
					end
				end
			end
			for _, offer in ipairs(offers) do
				if not maxFavor or offer.value > maxFavor then
					if MarginalItemCost(book, used, offer.entry.id, 1)
						and MarginalItemCost(book, used, offer.item, offer.bundle.count) then
						maxFavor = offer.value
					end
				end
			end
			if not maxFavor then break end
			local minCrates = math.ceil(remaining / maxFavor)
			minFavorThreshold = math.ceil(remaining / minCrates)
		end

		local bestFromBag, bestCrate, bestBundle, bestItem, bestFavor, bestCost, bestRatio, bestEst
		local function Consider(fromBag, c, b, itemID, favor, cost, est)
			if mode == "fastest" and favor < minFavorThreshold then return end
			local effectiveVal = (mode == "fastest") and math.min(favor, remaining) or favor
			local ratio = cost / effectiveVal
			if not bestRatio
				or ratio < bestRatio
				or (ratio == bestRatio and fromBag and not bestFromBag)
				or (ratio == bestRatio and fromBag == bestFromBag and cost < bestCost)
				or (ratio == bestRatio and fromBag == bestFromBag and cost == bestCost and favor > bestFavor) then
				bestFromBag, bestCrate, bestBundle, bestItem, bestFavor, bestCost, bestRatio, bestEst =
					fromBag, c, b, itemID, favor, cost, ratio, est
			end
		end

		-- 1. Unfilled crates already in bags (0g crate shell cost)
		for _, c in ipairs(crates) do
			if (bagPool[c.id] or 0) > 0 then
				local favor = FWC.CrateFavor(c)
				if favor and (mode ~= "fastest" or favor >= minFavorThreshold) then
					for _, b in ipairs(c.bundles or {}) do
						for _, itemID in ipairs(b.items or {}) do
							local matCost, est = MarginalItemCost(book, used, itemID, b.count)
							if matCost then
								Consider(true, c, b, itemID, favor, matCost, est)
							end
						end
					end
				end
			end
		end

		-- 2. Buy empty crate + fill materials on AH
		for _, offer in ipairs(offers) do
			if mode ~= "fastest" or offer.value >= minFavorThreshold then
				local crateCost, est1 = MarginalItemCost(book, used, offer.entry.id, 1)
				if crateCost then
					local matCost, est2 = MarginalItemCost(book, used, offer.item, offer.bundle.count)
					if matCost then
						Consider(false, offer.entry, offer.bundle, offer.item, offer.value, crateCost + matCost, est1 or est2)
					end
				end
			end
		end

		if not bestCrate then break end

		local take = 1
		local mEntry = book.items[bestItem]
		local allowChunk = (mode == "cheapest") or (maxFavor and remaining > maxFavor * 2)
		local targetTake = (mode == "cheapest")
			and math.ceil(remaining / bestFavor)
			or (allowChunk and math.floor((remaining - maxFavor) / bestFavor) or 1)

		if bestFromBag then
			if allowChunk and type(mEntry) == "table" and type(mEntry.exact) ~= "table" then
				local maxTake = math.min(
					targetTake,
					bagPool[bestCrate.id],
					math.floor(AvailableStock(mEntry, used[bestItem] or 0) / bestBundle.count)
				)
				take = math.max(1, math.floor(maxTake))
			end
			bagPool[bestCrate.id] = bagPool[bestCrate.id] - take
		else
			local cEntry = book.items[bestCrate.id]
			if allowChunk and type(cEntry) == "table" and type(cEntry.exact) ~= "table"
				and type(mEntry) == "table" and type(mEntry.exact) ~= "table" then
				local maxTake = math.min(
					targetTake,
					AvailableStock(cEntry, used[bestCrate.id] or 0),
					math.floor(AvailableStock(mEntry, used[bestItem] or 0) / bestBundle.count)
				)
				take = math.max(1, math.floor(maxTake))
			end
			used[bestCrate.id] = (used[bestCrate.id] or 0) + take
		end

		used[bestItem] = (used[bestItem] or 0) + bestBundle.count * take

		local key = (bestFromBag and "bag:" or "buy:") .. bestCrate.id .. ":" .. bestItem
		local pick = byKey[key]
		if not pick then
			pick = {
				offer = { entry = bestCrate, bundle = bestBundle, item = bestItem, value = bestFavor },
				crate = bestCrate,
				bundle = bestBundle,
				item = bestItem,
				fromBag = bestFromBag,
				n = 0,
				cost = 0,
				value = 0,
			}
			byKey[key] = pick
			plan.picks[#plan.picks + 1] = pick
		end

		local addCost = bestCost * take
		local addVal = bestFavor * take
		pick.n = pick.n + take
		pick.cost = pick.cost + addCost
		pick.value = pick.value + addVal
		if bestFromBag then
			plan.bagCount = plan.bagCount + take
		else
			plan.buyCount = plan.buyCount + take
		end
		plan.crateCount = plan.crateCount + take
		plan.cost = plan.cost + addCost
		plan.achieved = plan.achieved + addVal
		if bestEst then plan.estimate = true end
	end

	plan.complete = plan.achieved >= targetFavor
	plan.short = math.max(0, targetFavor - plan.achieved)
	return plan
end

local lastFavorGoalCache = { key = nil, result = nil }

function V.PlanFavorGoal()
	local need, owned, goal = FWC.Favor.Needed()
	local key = goal .. ":" .. owned .. ":" .. FWC.Writs.PlayerLevel() .. ":" .. (FWC.priceVersion or 0) .. ":" .. (FWC.bagVersion or 0) .. ":" .. (FWC.stateVersion or 0)
	if lastFavorGoalCache.key == key and lastFavorGoalCache.result then
		return lastFavorGoalCache.result
	end

	local bagCratesTotal = 0
	for _, c in ipairs(FWC.EligibleCrates()) do
		bagCratesTotal = bagCratesTotal + (FWC.BagCount(c.id) or 0)
	end

	local book = FWC.Prices()
	local cheapest = V.PlanFavor(book, need, "cheapest")
	local fastest = V.PlanFavor(book, need, "fastest")

	local res = {
		goal = goal,
		owned = owned,
		need = need,
		bagCratesTotal = bagCratesTotal,
		cheapest = cheapest,
		fastest = fastest,
		plan = cheapest,
	}
	lastFavorGoalCache.key = key
	lastFavorGoalCache.result = res
	return res
end

--------------------------------------------------------------------------------
-- Full Forged Delivery Receipt Calculator (favor + empty shells + bag crates)
--------------------------------------------------------------------------------

function V.PlanReceipts(book, repNeeded)
	local plan = {
		method = "receipts",
		targetRep = repNeeded or 0,
		rep = 0,
		receiptsNeeded = 0,
		ownedReceipts = 0,
		receiptsToBuy = 0,
		ownedFavor = 0,
		totalFavorNeeded = 0,
		favorToEarn = 0,
		favorEarned = 0,
		bagCratesTotal = 0,
		bagFavorPicks = {},
		buyFavorPicks = {},
		bagShells = {},
		buyShells = {},
		bagFavorCount = 0,
		buyFavorCount = 0,
		bagShellCount = 0,
		buyShellCount = 0,
		favorCost = 0,
		shellCost = 0,
		cost = 0,
		secs = 0,
		estimate = false,
		complete = false,
		shortFavor = 0,
		shortShells = 0,
	}
	if type(repNeeded) ~= "number" or repNeeded <= 0 then
		plan.complete = true
		return plan
	end

	local crates = FWC.EligibleCrates()
	local R = math.ceil(repNeeded / FWC.RECEIPT_REP)
	local ownedReceipts = FWC.BagCount(FWC.RECEIPT_ITEM) or 0
	local receiptsToBuy = math.max(0, R - ownedReceipts)
	local ownedFavor = FWC.FavorOwned() or 0
	local totalFavorNeeded = receiptsToBuy * FWC.RECEIPT_FAVOR
	local favorToEarn = math.max(0, totalFavorNeeded - ownedFavor)

	plan.receiptsNeeded = R
	plan.ownedReceipts = ownedReceipts
	plan.receiptsToBuy = receiptsToBuy
	plan.ownedFavor = ownedFavor
	plan.totalFavorNeeded = totalFavorNeeded
	plan.favorToEarn = favorToEarn

	local bagPool, bagTotal = {}, 0
	for _, c in ipairs(crates) do
		local cnt = FWC.BagCount(c.id) or 0
		if cnt > 0 then
			bagPool[c.id] = cnt
			bagTotal = bagTotal + cnt
		end
	end
	plan.bagCratesTotal = bagTotal

	local usedAH = {}

	local function RemainingAHEmptyCrates()
		local sum = 0
		for _, c in ipairs(crates) do
			local avail = AvailableStock(book.items[c.id], usedAH[c.id] or 0)
			if avail == math.huge then return math.huge end
			sum = sum + avail
		end
		return sum
	end

	local function NextCheapestEmptyCrate()
		local bestC, bestCost, bestEst
		for _, c in ipairs(crates) do
			local cost, est = MarginalItemCost(book, usedAH, c.id, 1)
			if cost and (not bestCost or cost < bestCost or (cost == bestCost and c.id < bestC.id)) then
				bestC, bestCost, bestEst = c, cost, est
			end
		end
		return bestC, bestCost, bestEst
	end

	-- Phase A: Acquire needed Merchant's Favor (using bag crates or AH crates + mats)
	if favorToEarn > 0 then
		local offers = V.CrateOffers(crates)
		local bagFavorByKey, buyFavorByKey = {}, {}

		for _ = 1, V.MAX_PLAN_STEPS do
			if plan.favorEarned >= favorToEarn then break end

			-- Avoid starving Phase B of empty crate shells
			local remAHCrates = RemainingAHEmptyCrates()
			if remAHCrates ~= math.huge and (bagTotal + remAHCrates) <= R then
				break
			end

			local nextEmptyCost = nil
			if bagTotal <= R then
				local _, cCost = NextCheapestEmptyCrate()
				nextEmptyCost = cCost
			end
			local shellReplaceCost = (bagTotal <= R) and nextEmptyCost or 0

			local bestKind, bestData, bestCost, bestEff, bestRatio, bestEst
			local function Consider(kind, data, actualCost, effCost, favor, est)
				local ratio = effCost / favor
				if not bestRatio or ratio < bestRatio or (ratio == bestRatio and effCost < bestEff) then
					bestKind, bestData, bestCost, bestEff, bestRatio, bestEst = kind, data, actualCost, effCost, ratio, est
				end
			end

			-- 1. Fill an owned bag crate (if surplus or replaceable on AH)
			if bagTotal > R or nextEmptyCost ~= nil then
				for _, c in ipairs(crates) do
					if (bagPool[c.id] or 0) > 0 then
						local favor = FWC.CrateFavor(c)
						if favor then
							for _, b in ipairs(c.bundles or {}) do
								for _, itemID in ipairs(b.items or {}) do
									local matCost, est = MarginalItemCost(book, usedAH, itemID, b.count)
									if matCost then
										Consider("bag", { crate = c, bundle = b, item = itemID, favor = favor },
											matCost, matCost + shellReplaceCost, favor, est)
									end
								end
							end
						end
					end
				end
			end

			-- 2. Buy a crate + fill mats on AH
			for _, offer in ipairs(offers) do
				local crateCost, est1 = MarginalItemCost(book, usedAH, offer.entry.id, 1)
				if crateCost then
					local matCost, est2 = MarginalItemCost(book, usedAH, offer.item, offer.bundle.count)
					if matCost then
						local totalCost = crateCost + matCost
						Consider("buy", offer, totalCost, totalCost, offer.value, est1 or est2)
					end
				end
			end

			if not bestKind then break end

			if bestKind == "bag" then
				local c, b, itemID, favor = bestData.crate, bestData.bundle, bestData.item, bestData.favor
				local take = 1
				local mEntry = book.items[itemID]
				if bagTotal > R and type(mEntry) == "table" and type(mEntry.exact) ~= "table" then
					local maxTake = math.min(
						math.ceil((favorToEarn - plan.favorEarned) / favor),
						bagPool[c.id],
						bagTotal - R
					)
					local mAvail = math.floor(AvailableStock(mEntry, usedAH[itemID] or 0) / b.count)
					maxTake = math.min(maxTake, mAvail)
					if remAHCrates ~= math.huge then
						maxTake = math.min(maxTake, (bagTotal + remAHCrates) - R)
					end
					take = math.max(1, math.floor(maxTake))
				end
				bagPool[c.id] = bagPool[c.id] - take
				bagTotal = bagTotal - take
				usedAH[itemID] = (usedAH[itemID] or 0) + b.count * take
				local key = c.id .. ":" .. itemID
				local pick = bagFavorByKey[key]
				if not pick then
					pick = { crate = c, bundle = b, item = itemID, n = 0, cost = 0, favor = 0 }
					bagFavorByKey[key] = pick
					plan.bagFavorPicks[#plan.bagFavorPicks + 1] = pick
				end
				local addCost = bestCost * take
				local addFavor = favor * take
				pick.n = pick.n + take
				pick.cost = pick.cost + addCost
				pick.favor = pick.favor + addFavor
				plan.bagFavorCount = plan.bagFavorCount + take
				plan.favorCost = plan.favorCost + addCost
				plan.favorEarned = plan.favorEarned + addFavor
			else
				local offer = bestData
				local take = 1
				local cEntry = book.items[offer.entry.id]
				local mEntry = book.items[offer.item]
				if type(cEntry) == "table" and type(cEntry.exact) ~= "table"
					and type(mEntry) == "table" and type(mEntry.exact) ~= "table" then
					local maxTake = math.ceil((favorToEarn - plan.favorEarned) / offer.value)
					local cAvail = AvailableStock(cEntry, usedAH[offer.entry.id] or 0)
					local mAvail = math.floor(AvailableStock(mEntry, usedAH[offer.item] or 0) / offer.bundle.count)
					maxTake = math.min(maxTake, cAvail, mAvail)
					if remAHCrates ~= math.huge then
						maxTake = math.min(maxTake, (bagTotal + remAHCrates) - R)
					end
					take = math.max(1, math.floor(maxTake))
				end
				usedAH[offer.entry.id] = (usedAH[offer.entry.id] or 0) + take
				usedAH[offer.item] = (usedAH[offer.item] or 0) + offer.bundle.count * take
				local key = offer.entry.id .. ":" .. offer.item
				local pick = buyFavorByKey[key]
				if not pick then
					pick = { crate = offer.entry, bundle = offer.bundle, item = offer.item, n = 0, cost = 0, favor = 0 }
					buyFavorByKey[key] = pick
					plan.buyFavorPicks[#plan.buyFavorPicks + 1] = pick
				end
				local addCost = bestCost * take
				local addFavor = offer.value * take
				pick.n = pick.n + take
				pick.cost = pick.cost + addCost
				pick.favor = pick.favor + addFavor
				plan.buyFavorCount = plan.buyFavorCount + take
				plan.favorCost = plan.favorCost + addCost
				plan.favorEarned = plan.favorEarned + addFavor
			end
			if bestEst then plan.estimate = true end
		end
	end
	plan.shortFavor = math.max(0, favorToEarn - plan.favorEarned)

	-- Phase B: Acquire R empty crate shells (remaining bag crates first, then cheapest AH empty crates)
	for _, c in ipairs(crates) do
		if plan.bagShellCount >= R then break end
		local have = bagPool[c.id] or 0
		if have > 0 then
			local take = math.min(R - plan.bagShellCount, have)
			bagPool[c.id] = have - take
			plan.bagShellCount = plan.bagShellCount + take
			plan.bagShells[#plan.bagShells + 1] = { crate = c, n = take }
		end
	end

	local shellsNeeded = math.max(0, R - plan.bagShellCount)
	if shellsNeeded > 0 then
		local buyShellByID = {}
		for _ = 1, V.MAX_PLAN_STEPS do
			if plan.buyShellCount >= shellsNeeded then break end
			local bestCrate = NextCheapestEmptyCrate()
			if not bestCrate then break end
			local remNeed = shellsNeeded - plan.buyShellCount
			local entry = book.items[bestCrate.id]
			local take = 1
			if type(entry) == "table" and type(entry.exact) ~= "table" then
				local avail = AvailableStock(entry, usedAH[bestCrate.id] or 0)
				if avail > 1 then
					take = (avail == math.huge) and remNeed or math.min(remNeed, avail)
				end
			end
			local chunkCost, chunkEst = MarginalItemCost(book, usedAH, bestCrate.id, take)
			if not chunkCost then break end
			usedAH[bestCrate.id] = (usedAH[bestCrate.id] or 0) + take
			local shell = buyShellByID[bestCrate.id]
			if not shell then
				shell = { crate = bestCrate, n = 0, cost = 0 }
				buyShellByID[bestCrate.id] = shell
				plan.buyShells[#plan.buyShells + 1] = shell
			end
			shell.n = shell.n + take
			shell.cost = shell.cost + chunkCost
			plan.buyShellCount = plan.buyShellCount + take
			plan.shellCost = plan.shellCost + chunkCost
			if chunkEst then plan.estimate = true end
		end
	end
	plan.shortShells = math.max(0, R - (plan.bagShellCount + plan.buyShellCount))

	plan.cost = plan.favorCost + plan.shellCost
	local usableReceiptsByFavor = ownedReceipts + math.floor((ownedFavor + plan.favorEarned) / FWC.RECEIPT_FAVOR)
	local usableShells = plan.bagShellCount + plan.buyShellCount
	local achievableReceipts = math.min(R, usableReceiptsByFavor, usableShells)
	plan.rep = achievableReceipts * FWC.RECEIPT_REP
	plan.complete = (achievableReceipts >= R) and (plan.shortFavor == 0) and (plan.shortShells == 0)
	if achievableReceipts > 0 then
		plan.secs = V.RECEIPT_BASE_SECS
			+ achievableReceipts * V.RECEIPT_STAMP_SECS
			+ (plan.bagFavorCount + plan.buyFavorCount) * V.RECEIPT_FAVOR_CRATE_SECS
	end
	return plan
end
