-- Racing Tycoon v3 server — chunk 2: upgrades, garage loop and drivers monitor.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local ServerStorage = game:GetService("ServerStorage")
local Shared = require(ReplicatedStorage:WaitForChild("RacingTycoonShared"))
local HttpService = game:GetService("HttpService")
local DataStoreService = game:GetService("DataStoreService")
local MarketplaceService = game:GetService("MarketplaceService")
local PolicyService = game:GetService("PolicyService")
local dataStore = nil
if game.GameId ~= 0 then local ok, value = pcall(function() return DataStoreService:GetDataStore(Shared.DATASTORE_NAME) end); if ok then dataStore = value end end
local LOCAL_STORE_URL = "http://127.0.0.1:51877"
local world = Workspace:WaitForChild("RacingTycoonWorld")
local lotsFolder = world:WaitForChild("Lots")
local waypointsFolder = world:WaitForChild("Waypoints")
local lotTemplateLeft = ServerStorage:WaitForChild("LotTemplateLeft")
local lotTemplateRight = ServerStorage:WaitForChild("LotTemplateRight")
local kioskTemplate = ServerStorage:WaitForChild("ClaimKioskTemplate")
local UP = Vector3.new(0, 1, 0)
local TRACK_LENGTH = world:GetAttribute("TrackLength") or 1267.2
local JOB_ID = game.JobId
if JOB_ID == "" then JOB_ID = HttpService:GenerateGUID(false) end
local LANE_OFFSETS = { -4.5, -1.5, 1.5, 4.5 }

local function ensureRemoteEvent(name)
	local folder = ReplicatedStorage:FindFirstChild("RacingTycoonRemotes")
	if not folder then folder = Instance.new("Folder"); folder.Name = "RacingTycoonRemotes"; folder.Parent = ReplicatedStorage end
	local remote = folder:FindFirstChild(name)
	if not remote then remote = Instance.new("RemoteEvent"); remote.Name = name; remote.Parent = folder end
	return remote
end
local actionRemote = ensureRemoteEvent("ActionRequest")
local stateRemote = ensureRemoteEvent("StateUpdated")
local panelOpened = ensureRemoteEvent("PanelOpened")
local fxEvent = ensureRemoteEvent("FxEvent")

local waypointItems = {}
for _, wp in ipairs(waypointsFolder:GetChildren()) do
	if wp:IsA("BasePart") then table.insert(waypointItems, { pos = wp.Position, order = wp:GetAttribute("Order") or 0 }) end
end
table.sort(waypointItems, function(a, b) return a.order < b.order end)
local trackPoints = {}
for i, item in ipairs(waypointItems) do trackPoints[i] = item.pos end
local TRACK_POINT_COUNT = #trackPoints
local trackSegLengths = {}
for i = 1, TRACK_POINT_COUNT do trackSegLengths[i] = (trackPoints[i % TRACK_POINT_COUNT + 1] - trackPoints[i]).Magnitude end
local trackCumulative = {}
local TRACK_TOTAL = 0
for i = 1, TRACK_POINT_COUNT do trackCumulative[i] = TRACK_TOTAL; TRACK_TOTAL = TRACK_TOTAL + trackSegLengths[i] end
local finishS = nil
local finishPlane = world:FindFirstChild("FinishPlane", true)
if finishPlane and TRACK_POINT_COUNT >= 2 then
	local p = finishPlane.Position; local flatP = Vector3.new(p.X, 0, p.Z)
	local bestDist, bestS = math.huge, nil
	for i = 1, TRACK_POINT_COUNT do
		local a = trackPoints[i]; local b = trackPoints[i % TRACK_POINT_COUNT + 1]
		local flatA = Vector3.new(a.X, 0, a.Z); local flatB = Vector3.new(b.X, 0, b.Z); local ab = flatB - flatA
		local t = 0
		if ab.Magnitude > 0.001 then t = math.clamp((flatP - flatA):Dot(ab) / ab.Magnitude ^ 2, 0, 1) end
		local d = ((flatA + ab * t) - flatP).Magnitude
		if d < bestDist then bestDist = d; bestS = trackCumulative[i] + t * trackSegLengths[i] end
	end
	if bestS and bestDist <= 30 then finishS = bestS end
end
local function trackIndexForPoint(x, z)
	local target = Vector3.new(x, trackPoints[1].Y, z); local index, best = 1, math.huge
	for i, p in ipairs(trackPoints) do local d = (p - target).Magnitude; if d < best then best = d; index = i end end
	return index
end
local lots = {}
for _, lot in ipairs(lotsFolder:GetChildren()) do
	if lot:IsA("Model") and lot:GetAttribute("LotIndex") then table.insert(lots, lot) end
end
table.sort(lots, function(a, b) return (a:GetAttribute("LotIndex") or 0) < (b:GetAttribute("LotIndex") or 0) end)
local states = {}
local tryClaim
local attachLotStation

local function playerStoreKey(player) return "Player_" .. tostring(player.UserId) end
local function todayNumber() return math.floor(os.time() / 86400) end
local function newDefaultData()
	return { version = Shared.VERSION, cash = Shared.STARTING_CASH, cars = { { id = "c1", tier = 1, level = 1, speed = Shared.TIERS[1].speed, income = Shared.TIERS[1].income, laps = 0, totalEarned = 0, upgradeSpent = 0 } }, lotClaim = 0, pityEpic = 0, pityLegendary = 0, lastLogout = 0, nextCarId = 2, buys = 0, rebirths = 0, lastDailyDay = 0, dailyStreak = 0, questDay = todayNumber(), questProgress = { laps = 0, buys = 0, earn = 0 }, questClaimed = {}, discovered = { [1] = true }, tutorialStep = 0, passes = { cash2x = false, slots = false, auto = false, vip = false, rebirth2x = false }, receipts = {}, boostEnd = 0, garageSlots = 0, secretGuaranteed = false, lifeEarned = 0, sfxVolume = 1 }
end
local function normalizeData(raw)
	if type(raw) ~= "table" then return nil end
	local rawVersion = math.floor(Shared.safeNumber(raw.version, 0, 0, 1e9))
	local legacy = rawVersion < 5
	local function nonNeg(value, default) return math.max(0, math.floor(Shared.safeNumber(value, default or 0, 0, 1e15))) end
	local data = {
		version = Shared.VERSION,
		cash = Shared.round2(Shared.safeNumber(raw.cash, Shared.STARTING_CASH, 0, Shared.MAX_CASH)),
		cars = {},
		lotClaim = nonNeg(raw.lotClaim, 0),
		pityEpic = nonNeg(raw.pityEpic, 0),
		pityLegendary = nonNeg(raw.pityLegendary, 0),
		lastLogout = nonNeg(raw.lastLogout, 0),
		nextCarId = math.max(2, nonNeg(raw.nextCarId, 2)),
		buys = nonNeg(raw.buys, 0),
		rebirths = math.min(1000, nonNeg(raw.rebirths, 0)),
		lastDailyDay = nonNeg(raw.lastDailyDay, 0),
		dailyStreak = math.min(Shared.DAILY_STREAK_MAX, nonNeg(raw.dailyStreak, 0)),
		questDay = nonNeg(raw.questDay, 0),
		questProgress = { laps = 0, buys = 0, earn = 0 },
		questClaimed = {},
		discovered = { [1] = true },
		tutorialStep = legacy and 99 or 0,
		passes = { cash2x = false, slots = false, auto = false, vip = false, rebirth2x = false },
		receipts = {},
		boostEnd = 0,
		garageSlots = nonNeg(raw.garageSlots, 0),
		secretGuaranteed = (raw.secretGuaranteed == true),
		lifeEarned = Shared.round2(Shared.safeNumber(raw.lifeEarned, 0, 0, Shared.MAX_CASH)),
		sfxVolume = math.clamp(Shared.safeNumber(raw.sfxVolume, (type(raw.secretSoundVolume) == "number" and raw.secretSoundVolume) or 1, 0, 1), 0, 1),
	}
	if type(raw.questProgress) == "table" then
		for _, key in ipairs({ "laps", "buys", "earn" }) do data.questProgress[key] = nonNeg(raw.questProgress[key], 0) end
	end
	if type(raw.questClaimed) == "table" then
		for id, value in pairs(raw.questClaimed) do
			if type(id) == "string" and value == true and #id <= Shared.MAX_ID_LENGTH then data.questClaimed[id] = true end
		end
	end
	if type(raw.discovered) == "table" then
		for i = 1, #Shared.TIERS do
			if raw.discovered[i] == true or raw.discovered[tostring(i)] == true then data.discovered[i] = true end
		end
	end
	if not legacy and raw.tutorialStep ~= nil then data.tutorialStep = math.clamp(nonNeg(raw.tutorialStep, 99), 0, 99) end
	if type(raw.passes) == "table" then
		for _, key in ipairs({ "cash2x", "slots", "auto", "vip", "rebirth2x" }) do if raw.passes[key] == true then data.passes[key] = true end end
	end
	if type(raw.receipts) == "table" then
		for _, rid in ipairs(raw.receipts) do
			if type(rid) == "string" and rid ~= "" and #rid <= 64 then table.insert(data.receipts, rid) end
		end
		while #data.receipts > Shared.PRODUCT_RECEIPT_LIMIT do table.remove(data.receipts, 1) end
	end
	data.boostEnd = nonNeg(raw.boostEnd, 0)
	if type(raw.cars) == "table" then
		for i, rec in ipairs(raw.cars) do
			if type(rec) == "table" then
				local tier = math.clamp(math.floor(Shared.safeNumber(rec.tier, 1, 1, #Shared.TIERS)), 1, #Shared.TIERS)
				local def = Shared.TIERS[tier]
				local id = tostring(rec.id or ("c" .. i)); if id == "" then id = "c" .. i end; if #id > Shared.MAX_ID_LENGTH then id = string.sub(id, 1, Shared.MAX_ID_LENGTH) end
				local level = math.max(1, math.floor(Shared.safeNumber(rec.level, 1, 1, 1e9)))
				local spent
				if type(rec.upgradeSpent) == "number" and Shared.isFinite(rec.upgradeSpent) then
					spent = Shared.round2(Shared.safeNumber(rec.upgradeSpent, 0, 0, Shared.MAX_CASH))
				else
					-- Old save: estimate cash spent on upgrades from the car level.
					spent = 0
					for lv = 1, math.min(level - 1, 200) do spent = spent + Shared.incomeUpgradeCostAtLevel(def, lv) end
					spent = Shared.round2(math.min(spent, Shared.MAX_CASH))
				end
				table.insert(data.cars, { id = id, tier = tier, level = level, speed = Shared.safeNumber(rec.speed, def.speed, 1, 1e9), income = Shared.safeNumber(rec.income, def.income, 1, 1e9), laps = math.max(0, math.floor(Shared.safeNumber(rec.laps, 0, 0, 1e15))), totalEarned = Shared.round2(Shared.safeNumber(rec.totalEarned, 0, 0, Shared.MAX_CASH)), upgradeSpent = spent, secretType = (type(rec.secretType) == "string" and rec.secretType) or nil })
				data.discovered[tier] = true
			end
		end
	end
	if #data.cars == 0 then
		local starter = Shared.TIERS[1]
		table.insert(data.cars, { id = "c1", tier = 1, level = 1, speed = starter.speed, income = starter.income, laps = 0, totalEarned = 0, upgradeSpent = 0 })
	end
	local maxCars = Shared.MAX_CARS + (data.garageSlots or 0) + ((data.passes.slots and Shared.EXTRA_GARAGE_SLOTS) or 0)
	while #data.cars > maxCars do table.remove(data.cars) end
	local maxId = 1
	for _, rec in ipairs(data.cars) do local n = tonumber(tostring(rec.id):match("%d+")) or 0; if n > maxId then maxId = n end end
	if data.nextCarId <= maxId then data.nextCarId = maxId + 1 end
	return data
end
local function localSaveAttrName(player) return "_LocalSave_" .. tostring(player.UserId) end
local function lockKey(player) return "Lock_" .. tostring(player.UserId) end
local function acquireSessionLock(player)
	if not dataStore then return true end
	for attempt = 1, Shared.LOCK_RETRIES do
		local blocked = false
		local ok = pcall(function()
			return dataStore:UpdateAsync(lockKey(player), function(old)
				local now = os.time()
				if type(old) == "table" and type(old.jobId) == "string" and old.jobId ~= "" and old.jobId ~= JOB_ID and type(old.time) == "number" and (now - old.time) < Shared.LOCK_TTL then
					blocked = true; return nil
				end
				blocked = false; return { jobId = JOB_ID, time = now }
			end)
		end)
		if ok and not blocked then return true end
		task.wait(0.5 * attempt)
	end
	return false
end
local function refreshSessionLock(player)
	if not dataStore then return end
	pcall(function()
		dataStore:UpdateAsync(lockKey(player), function(old)
			return { jobId = JOB_ID, time = os.time() }
		end)
	end)
end
local function releaseSessionLock(player)
	if not dataStore then return end
	pcall(function()
		dataStore:UpdateAsync(lockKey(player), function(old)
			if type(old) == "table" and old.jobId == JOB_ID then return { jobId = "", time = 0 } end
			return old
		end)
	end)
end
local function loadData(player)
	local key = playerStoreKey(player)
	if dataStore then
		if not acquireSessionLock(player) then return nil, "load-failed" end
		local loaded, raw = false, nil
		for attempt = 1, Shared.SAVE_RETRIES do
			local ok, value = pcall(function() return dataStore:GetAsync(key) end)
			if ok then loaded = true; raw = value; break end
			task.wait(0.4 * attempt)
		end
		if not loaded then releaseSessionLock(player); return nil, "load-failed" end
		if raw == nil then return newDefaultData(), "datastore" end
		local normalized = normalizeData(raw)
		if not normalized then releaseSessionLock(player); return nil, "load-failed" end
		return normalized, "datastore"
	end
	if world:GetAttribute("_LocalBridgeEnabled") == true then
		local rawText = world:GetAttribute(localSaveAttrName(player))
		if type(rawText) ~= "string" or rawText == "" then return newDefaultData(), "local-bridge" end
		local decOk, raw = pcall(function() return HttpService:JSONDecode(rawText) end)
		if not decOk then return nil, "load-failed" end
		local normalized = normalizeData(raw)
		if not normalized then return nil, "load-failed" end
		return normalized, "local-bridge"
	end
	return newDefaultData(), "session"
end
local function pendingUpgradeRefund(state)
	local refund = 0
	for _, car in ipairs(state.cars or {}) do
		if car.pendingUpgradeCost then refund = refund + car.pendingUpgradeCost end
	end
	return refund
end
local function serializeState(state)
	local data
	local function safeCash(value)
		return Shared.round2(Shared.safeNumber(value, 0, 0, Shared.MAX_CASH))
	end
	local function carList(list)
		local cars = {}
		for _, car in ipairs(list or {}) do
			table.insert(cars, { id = car.id, tier = car.tier, level = car.level, speed = car.speed, income = car.income, laps = car.laps or 0, totalEarned = car.totalEarned or 0, upgradeSpent = Shared.round2(car.upgradeSpent or 0), secretType = car.secretType })
		end
		return cars
	end
	local function common(source)
		local discovered = {}
		for i = 1, #Shared.TIERS do if state.discovered and state.discovered[i] then discovered[i] = true end end
		local claimed = {}
		for id, value in pairs(state.questClaimed or {}) do if value then claimed[id] = true end end
		local receipts = {}
		if type(state.receipts) == "table" then for _, rid in ipairs(state.receipts) do table.insert(receipts, tostring(rid)) end end
		local progress = state.questProgress or {}
		local baseProgress = (type(source) == "table" and type(source.questProgress) == "table") and source.questProgress or {}
		return {
			version = Shared.VERSION,
			lotClaim = state.lotClaim or (type(source) == "table" and source.lotClaim) or 0,
			pityEpic = state.pityEpic or (type(source) == "table" and source.pityEpic) or 0,
			pityLegendary = state.pityLegendary or (type(source) == "table" and source.pityLegendary) or 0,
			buys = state.buys or (type(source) == "table" and source.buys) or 0,
			rebirths = state.rebirths or (type(source) == "table" and source.rebirths) or 0,
			lastDailyDay = state.lastDailyDay or (type(source) == "table" and source.lastDailyDay) or 0,
			dailyStreak = state.dailyStreak or (type(source) == "table" and source.dailyStreak) or 0,
			questDay = state.questDay or (type(source) == "table" and source.questDay) or 0,
			questProgress = { laps = tonumber(progress.laps) or tonumber(baseProgress.laps) or 0, buys = tonumber(progress.buys) or tonumber(baseProgress.buys) or 0, earn = tonumber(progress.earn) or tonumber(baseProgress.earn) or 0 },
			questClaimed = claimed,
			discovered = discovered,
			tutorialStep = state.tutorialStep or (type(source) == "table" and source.tutorialStep) or 99,
			passes = { cash2x = state.passes ~= nil and state.passes.cash2x == true or false, slots = state.passes ~= nil and state.passes.slots == true or false, auto = state.passes ~= nil and state.passes.auto == true or false, vip = state.passes ~= nil and state.passes.vip == true or false },
			receipts = receipts,
			boostEnd = state.boostEnd or (type(source) == "table" and source.boostEnd) or 0,
			garageSlots = state.garageSlots or (type(source) == "table" and source.garageSlots) or 0,
			secretGuaranteed = state.secretGuaranteed == true,
			lifeEarned = Shared.round2(Shared.safeNumber(state.lifeEarned or 0, 0, 0, Shared.MAX_CASH)),
			sfxVolume = math.clamp(Shared.safeNumber(state.sfxVolume, (type(state.secretSoundVolume) == "number" and state.secretSoundVolume) or 1, 0, 1), 0, 1),
			lastLogout = os.time(),
			nextCarId = state.nextCarId or (type(source) == "table" and source.nextCarId) or 2,
		}
	end
	if state.inLot then
		data = common(state)
		data.cash = safeCash(state.cash + pendingUpgradeRefund(state))
		data.cars = carList(state.cars)
	elseif state.pendingData then
		local base = state.pendingData
		data = common(base)
		data.cash = safeCash(state.cash)
		data.cars = carList(base.cars)
	end
	return data
end
local function saveState(state, isFinal)
	if not state then return false end
	if state.storage ~= "datastore" and state.storage ~= "local-bridge" then return false end
	local data = serializeState(state); if not data then return false end
	local key = playerStoreKey(state.player)
	if state.storage == "datastore" and dataStore then
		local saved = false
		for attempt = 1, Shared.SAVE_RETRIES do
			local ok = pcall(function()
				dataStore:UpdateAsync(key, function(old) return data end)
			end)
			if ok then saved = true; break end
			task.wait(0.4 * attempt)
		end
		if saved then refreshSessionLock(state.player) end
		if isFinal then releaseSessionLock(state.player) end
		return saved
	elseif state.storage == "local-bridge" then
		local ok = pcall(function() world:SetAttribute(localSaveAttrName(state.player), HttpService:JSONEncode(data)) end); return ok
	end
	return false
end

local function incomeMultOf(state)
	local mult = Shared.incomeMultiplier(state.rebirths or 0)
	if state.passes and state.passes.cash2x then mult = mult * Shared.CASH2X_MULT end
	if state.passes and state.passes.rebirth2x then mult = mult * 2 end
	if (state.boostEnd or 0) > os.time() then mult = mult * Shared.BOOST_MULT end
	return mult
end

local function maxCarsFor(state)
	local extra = 0
	if state.passes and state.passes.slots then extra = Shared.EXTRA_GARAGE_SLOTS end
	return Shared.MAX_CARS + (state.garageSlots or 0) + extra
end

local function boostSecondsLeft(state)
	local left = (state.boostEnd or 0) - os.time()
	if left < 0 then left = 0 end
	return left
end

local function hasPass(state, key)
	return state.passes ~= nil and state.passes[key] == true
end

local function shopSnapshot(state)
	local restricted = state.paidRandomRestricted == true
	local items = {}
	for _, pass in ipairs(Shared.PASSES) do
		table.insert(items, { kind = "pass", key = pass.key, name = pass.name, desc = pass.desc, priceRobux = pass.priceRobux, available = Shared.isRealId(pass.passId), owned = state.passes ~= nil and state.passes[pass.grant] == true })
	end
	for _, product in ipairs(Shared.PRODUCTS) do
		local blocked = product.paidRandom == true and restricted
		if not blocked then
			local desc = product.desc
			if product.direct == true and restricted then desc = "Direct car with fixed tier. Offered instead of cash packs for your account." end
			table.insert(items, { kind = "product", key = product.key, name = product.name, desc = desc, priceRobux = product.priceRobux, available = Shared.isRealId(product.productId), owned = false, direct = product.direct == true })
		end
	end
	return { items = items, paidRandomRestricted = restricted, oddsText = Shared.oddsText(incomeMultOf(state), boostSecondsLeft(state) > 0), boostSeconds = boostSecondsLeft(state) }
end

local function hasValidGarage(state)
	if not state or not state.playerHasLot or not state.lot then return false end
	local lot = state.lot
	if lot.Parent ~= lotsFolder then return false end
	if lot:GetAttribute("Claimed") ~= true or lot:GetAttribute("OwnerUserId") ~= state.player.UserId then return false end
	local interior = lot:FindFirstChild("Interior")
	if not interior then return false end
	if not interior:FindFirstChild("UpgradePad", true) then return false end
	if not interior:FindFirstChild("ActiveCars") then return false end
	if not interior:FindFirstChild("GarageFloor", true) then return false end
	return true
end
local function updateMonitorBoard(state)
	local lot = state.lot
	local interior = lot and lot:FindFirstChild("Interior")
	local gui = interior and interior:FindFirstChild("MonitorBoardGui", true)
	local label = gui and gui:FindFirstChild("TextLabel")
	if not label then return end
	local mult = incomeMultOf(state)
	local active, speedSum, laps, totalEarned, incomePerSec = 0, 0, 0, 0, 0
	for _, car in ipairs(state.cars) do
		laps = laps + (car.laps or 0); totalEarned = totalEarned + (car.totalEarned or 0)
		if car.status == "active" or car.status == "launching" then
			active = active + 1; speedSum = speedSum + car.speed; incomePerSec = incomePerSec + Shared.carIncomePerSec(car, TRACK_LENGTH, mult)
		end
	end
	label.Text = string.format("DRIVERS - LOT %d\nActive: %d / %d cars\nSpeed: %.0f studs/s\nLaps: %d\nIncome: %s/sec\nEarned: %s\nRebirth x%.2f  |  Hold E to manage", state.lotIndex or 0, active, #state.cars, speedSum, laps, Shared.money(Shared.round2(incomePerSec)), Shared.money(Shared.round2(totalEarned)), mult)
end
local function updatePlayerAttributes(state)
	local player = state.player
	local mult = incomeMultOf(state)
	local active, laps, totalEarned, incomePerSec = 0, 0, 0, 0
	for _, car in ipairs(state.cars) do
		laps = laps + (car.laps or 0); totalEarned = totalEarned + (car.totalEarned or 0)
		if car.status == "active" or car.status == "launching" then
			active = active + 1; incomePerSec = incomePerSec + Shared.carIncomePerSec(car, TRACK_LENGTH, mult)
		end
	end
	state.activeCarCount = active; state.incomePerSec = Shared.round2(incomePerSec); state.lapsTotal = laps; state.totalEarned = totalEarned
	player:SetAttribute("Cash", Shared.round2(state.cash)); player:SetAttribute("IncomePerSec", state.incomePerSec); player:SetAttribute("ActiveCars", active); player:SetAttribute("OwnedCars", #state.cars); player:SetAttribute("Laps", laps); player:SetAttribute("Claimed", state.inLot); player:SetAttribute("LotIndex", state.lotIndex or 0); player:SetAttribute("LastNotice", tostring(state.notice or "")); player:SetAttribute("StorageMode", state.storage or "session")
	player:SetAttribute("Rebirths", state.rebirths or 0); player:SetAttribute("IncomeMultiplier", mult); player:SetAttribute("CarPrice", Shared.carPrice(state.buys or 0)); player:SetAttribute("RobuxRestricted", state.paidRandomRestricted == true)
	player:SetAttribute("PlayerHasLot", state.playerHasLot == true); player:SetAttribute("HasGarage", hasValidGarage(state))
	updateMonitorBoard(state)
end
local function stateTotalEarned(s)
	local total = 0
	if s.inLot then
		for _, car in ipairs(s.cars or {}) do total = total + (car.totalEarned or 0) end
	elseif s.pendingData then
		for _, car in ipairs(s.pendingData.cars or {}) do total = total + (car.totalEarned or 0) end
	end
	return total
end

local function buildLeaderboard()
	local list = {}
	for otherPlayer, otherState in pairs(states) do
		if not otherState.removing and otherPlayer:IsDescendantOf(Players) then
			table.insert(list, { name = otherPlayer.DisplayName, earned = Shared.round2(stateTotalEarned(otherState)), rebirths = otherState.rebirths or 0 })
		end
	end
	table.sort(list, function(a, b)
		if a.earned == b.earned then
			if a.rebirths == b.rebirths then return a.name < b.name end
			return a.rebirths > b.rebirths
		end
		return a.earned > b.earned
	end)
	while #list > 10 do table.remove(list) end
	return list
end

local function ensureQuestDay(state)
	if type(state.questProgress) ~= "table" then state.questProgress = { laps = 0, buys = 0, earn = 0 } end
	if type(state.questClaimed) ~= "table" then state.questClaimed = {} end
	local today = todayNumber()
	if state.questDay ~= today then
		state.questDay = today
		state.questProgress = { laps = 0, buys = 0, earn = 0 }
		state.questClaimed = {}
	end
end

local function questSnapshot(state)
	ensureQuestDay(state)
	local result = {}
	for _, quest in ipairs(Shared.QUESTS) do
		local progress = math.floor(tonumber(state.questProgress[quest.id]) or 0)
		if progress > quest.goal then progress = quest.goal end
		table.insert(result, { id = quest.id, label = quest.label, goal = quest.goal, reward = quest.reward, progress = progress, claimed = state.questClaimed[quest.id] == true })
	end
	return result
end

local function collectionSnapshot(state)
	local owned = {}
	local list = state.inLot and state.cars or (state.pendingData and state.pendingData.cars or {})
	for _, car in ipairs(list or {}) do owned[car.tier] = (owned[car.tier] or 0) + 1 end
	local result = {}
	for _, tier in ipairs(Shared.TIERS) do
		local count = owned[tier.index] or 0
		table.insert(result, { name = tier.name, discovered = (type(state.discovered) == "table" and state.discovered[tier.index] == true) or count > 0, owned = count, sellBase = tier.sellBase })
	end
	return result
end

local function canRebirthNow(state)
	local cost = Shared.rebirthCost(state.rebirths or 0)
	if (state.cash or 0) + 0.0001 < cost then return false end
	if state.padBusy then return false end
	for _, c in ipairs(state.cars or {}) do
		if c.recallQueued or (c.upgradeQueue and #c.upgradeQueue > 0) or c.status == "upgrading" or c.status == "recalling" or c.status == "launching" then return false end
	end
	return true
end

local function snapshotCars(state)
	local result = {}
	local mult = incomeMultOf(state)
	for _, car in ipairs(state.cars) do
		local queueCount = car.upgradeQueue and #car.upgradeQueue or 0
		local incomeCost = Shared.upgradeCostFor(car, "income")
		local speedCost = Shared.upgradeCostFor(car, "speed")
		local curSpeed = Shared.safeNumber(car.speed, 1, 1, Shared.MAX_CAR_SPEED)
		if curSpeed >= Shared.MAX_CAR_SPEED - 0.001 then speedCost = 0 end
		local incomeCost5, incomeCount5 = Shared.planUpgrades(car, "income", Shared.BULK_BUY_MAX)
		local speedCost5, speedCount5 = Shared.planUpgrades(car, "speed", Shared.BULK_BUY_MAX)
		if speedCount5 <= 0 then speedCost5 = 0; speedCount5 = 0 end
		table.insert(result, { id = car.id, tier = car.tier, level = car.level, speed = car.speed, income = car.income, laps = car.laps or 0, totalEarned = Shared.round2(car.totalEarned or 0), status = car.recallQueued and "queued" or car.status, laneOffset = car.laneOffset, incomePerSec = Shared.round2(Shared.carIncomePerSec(car, TRACK_LENGTH, mult)), upgradeCost = incomeCost, incomeCost = incomeCost, speedCost = speedCost, incomeCost5 = incomeCost5, incomeCost5Count = incomeCount5, speedCost5 = speedCost5, speedCost5Count = speedCount5, sellValue = Shared.sellValue(car), upgradeSpent = Shared.round2(car.upgradeSpent or 0), queueCount = queueCount })
	end
	return result
end

local function makeSnapshot(state, notice, reward)
	local today = todayNumber()
	local canClaimDaily = state.lastDailyDay ~= today
	local nextStreak = 1
	if state.lastDailyDay == today - 1 then nextStreak = math.min(Shared.DAILY_STREAK_MAX, (state.dailyStreak or 0) + 1) end
	local dailyReward = 0
	if canClaimDaily then dailyReward = Shared.DAILY_REWARDS[nextStreak] or Shared.DAILY_REWARDS[1] end
	local rebirths = state.rebirths or 0
	return {
		claimed = state.inLot, playerHasLot = state.playerHasLot == true, hasGarage = hasValidGarage(state), cash = Shared.round2(state.cash), incomePerSec = state.incomePerSec or 0, activeCarCount = state.activeCarCount or 0, ownedCarCount = #state.cars, lotIndex = state.lotIndex or 0, notice = notice, reward = reward, cars = snapshotCars(state), padBusy = state.padBusy and state.padBusy.id or nil, spinSequence = state.spinSequence or 0, lastSpin = state.lastSpin, pityEpic = state.pityEpic or 0, pityLegendary = state.pityLegendary or 0, spinCost = Shared.carPrice(state.buys or 0),
		buys = state.buys or 0, maxCars = maxCarsFor(state), garageSlots = state.garageSlots or 0, slotCost = Shared.slotPrice(state.garageSlots or 0), rebirths = rebirths, rebirthMultiplier = Shared.incomeMultiplier(rebirths), incomeMultiplier = incomeMultOf(state), rebirthCost = Shared.rebirthCost(rebirths), canRebirth = state.inLot == true and canRebirthNow(state) or false,
		passes = { cash2x = hasPass(state, "cash2x"), slots = hasPass(state, "slots"), auto = hasPass(state, "auto"), vip = hasPass(state, "vip") }, boostSeconds = boostSecondsLeft(state), shop = shopSnapshot(state), paidRandomRestricted = state.paidRandomRestricted == true, sfxVolume = math.clamp(Shared.safeNumber(state.sfxVolume, 1, 0, 1), 0, 1),
		dailyStreak = state.dailyStreak or 0, dailyAvailable = canClaimDaily, dailyReward = dailyReward, quests = questSnapshot(state), leaderboard = buildLeaderboard(), collection = collectionSnapshot(state),
		tutorialStep = state.tutorialStep or 99, tutorialText = Shared.tutorialText(state.tutorialStep or 99), offlineReward = state.offlineReward, storage = state.storage or "session",
	}
end
local function publishState(state, notice)
	local player = state.player
	if not player:IsDescendantOf(Players) then return end
	updatePlayerAttributes(state)
	state.notice = notice or state.notice or "Walk into a free lot and hold E to claim it!"
	player:SetAttribute("LastNotice", tostring(state.notice))
	stateRemote:FireClient(player, makeSnapshot(state, state.notice))
end

local function announceStateSoon(player, state)
	task.spawn(function()
		for _, delay in ipairs({ 0.5, 1.0, 2.0 }) do
			task.wait(delay)
			if states[player] == state and player:IsDescendantOf(Players) then publishState(state, state.notice) end
		end
	end)
end
local function syncSoon(state, delay)
	task.spawn(function()
		task.wait(delay)
		if states[state.player] == state and state.inLot then publishState(state, state.notice) end
	end)
end

local function applyKioskLook(kiosk, accent, index)
	if typeof(accent) ~= "Color3" then accent = Color3.fromRGB(255, 151, 31) end
	for _, d in ipairs(kiosk:GetDescendants()) do
		if d:GetAttribute("AccentTint") == true and (d:IsA("BasePart") or d:IsA("UIStroke")) then d.Color = accent end
		if d:IsA("TextLabel") and d.Name == "TitleLabel" then d.Text = "LOT " .. tostring(index) elseif d:IsA("TextLabel") and d.Name == "SubLabel" then d.Text = "HOLD E TO CLAIM" end
	end
	local prompt = kiosk:FindFirstChild("ClaimPrompt", true)
	if prompt then prompt.ObjectText = "Lot " .. tostring(index); prompt.ActionText = "Claim Lot" end
end
local function translateModel(model, dx, dz)
	local shift = CFrame.new(dx, 0, dz)
	for _, d in ipairs(model:GetDescendants()) do if d:IsA("BasePart") then d.CFrame = shift * d.CFrame end end
end
local function wireKiosk(lot, kiosk)
	local prompt = kiosk:FindFirstChild("ClaimPrompt", true)
	if prompt then prompt.Triggered:Connect(function(player) if tryClaim then tryClaim(player, lot) end end) end
end
local function createKiosk(lot)
	local index = lot:GetAttribute("LotIndex") or 0
	local kiosk = kioskTemplate:Clone(); kiosk.Name = "ClaimKiosk"
	applyKioskLook(kiosk, lot:GetAttribute("AccentColor"), index)
	translateModel(kiosk, lot:GetAttribute("CenterX") or 0, lot:GetAttribute("CenterZ") or 0)
	local old = lot:FindFirstChild("ClaimKiosk"); if old then old:Destroy() end
	kiosk.Parent = lot; wireKiosk(lot, kiosk); return kiosk
end
local function setLotLabel(lot, text)
	local interior = lot:FindFirstChild("Interior"); if not interior then return end
	for _, d in ipairs(interior:GetDescendants()) do if d:IsA("TextLabel") and d.Name == "LotLabel" then d.Text = text end end
end

local function makeCarPart(model, parts, name, size, offset, color, material, shape, transparency)
	local p = Instance.new("Part"); p.Name = name; p.Anchored = true; p.CanCollide = false; p.CanTouch = false; p.CanQuery = false; p.Size = size; p.Color = color; p.Material = material or Enum.Material.SmoothPlastic; p.Transparency = transparency or 0; p.TopSurface = Enum.SurfaceType.Smooth; p.BottomSurface = Enum.SurfaceType.Smooth
	if shape then p.Shape = shape end
	p.Parent = model; table.insert(parts, { part = p, offset = offset }); return p
end

local function buildTungTungModel(state, car, model, root, parts)
	local tier = Shared.TIER_BY_INDEX[car.tier] or Shared.TIERS[1]
	-- Tall wooden-figure shape: vertical body + round head + arms
	makeCarPart(model, parts, "Body", Vector3.new(1.6, 4.2, 1.6), CFrame.new(0, 2.3, 0), Color3.fromRGB(120, 78, 42), Enum.Material.Wood)
	makeCarPart(model, parts, "Head", Vector3.new(2.0, 2.0, 2.0), CFrame.new(0, 5.6, 0), Color3.fromRGB(200, 150, 95), Enum.Material.SmoothPlastic, Enum.PartType.Ball)
	makeCarPart(model, parts, "ArmL", Vector3.new(0.5, 2.6, 0.5), CFrame.new(-1.3, 3.0, 0), Color3.fromRGB(120, 78, 42), Enum.Material.Wood)
	makeCarPart(model, parts, "ArmR", Vector3.new(0.5, 2.6, 0.5), CFrame.new(1.3, 3.0, 0), Color3.fromRGB(120, 78, 42), Enum.Material.Wood)
	makeCarPart(model, parts, "LegL", Vector3.new(0.6, 1.4, 0.6), CFrame.new(-0.45, 0.7, 0), Color3.fromRGB(90, 60, 32), Enum.Material.Wood)
	makeCarPart(model, parts, "LegR", Vector3.new(0.6, 1.4, 0.6), CFrame.new(0.45, 0.7, 0), Color3.fromRGB(90, 60, 32), Enum.Material.Wood)
	-- eyes
	makeCarPart(model, parts, "EyeL", Vector3.new(0.35, 0.35, 0.2), CFrame.new(-0.45, 5.7, -0.95), Color3.fromRGB(20, 20, 20), Enum.Material.Neon)
	makeCarPart(model, parts, "EyeR", Vector3.new(0.35, 0.35, 0.2), CFrame.new(0.45, 5.7, -0.95), Color3.fromRGB(20, 20, 20), Enum.Material.Neon)
	-- secret glow
	local highlight = Instance.new("Highlight"); highlight.Name = "TierGlow"; highlight.Adornee = model; highlight.FillColor = Color3.fromRGB(0, 255, 200); highlight.OutlineColor = Color3.fromRGB(255, 255, 255); highlight.FillTransparency = 0.5; highlight.OutlineTransparency = 0; highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop; highlight.Parent = model
	local secretFx = Instance.new("ParticleEmitter"); secretFx.Name = "SecretAura"; secretFx.Color = ColorSequence.new(Color3.fromRGB(0,255,200)); secretFx.LightEmission = 1; secretFx.Size = NumberSequence.new({NumberSequenceKeypoint.new(0,0.6),NumberSequenceKeypoint.new(1,0)}); secretFx.Transparency = NumberSequence.new({NumberSequenceKeypoint.new(0,0),NumberSequenceKeypoint.new(1,1)}); secretFx.Lifetime = NumberRange.new(0.6,1.2); secretFx.Speed = NumberRange.new(1,3); secretFx.SpreadAngle = Vector2.new(180,180); secretFx.Rate = 18; secretFx.Parent = root
	car.secretFx = secretFx
end

local function buildCarModel(state, car)
	local tier = Shared.TIER_BY_INDEX[car.tier] or Shared.TIERS[1]
	if car.secretType == "tung" then
		local model = Instance.new("Model"); model.Name = "Car_" .. tostring(car.id)
		model:SetAttribute("CarId", car.id); model:SetAttribute("OwnerUserId", state.player.UserId); model:SetAttribute("Tier", car.tier); model:SetAttribute("TierId", tier.id); model:SetAttribute("Speed", car.speed); model:SetAttribute("Income", car.income); model:SetAttribute("Level", car.level); model:SetAttribute("SecretType", "tung")
		local parts = {}
		local root = Instance.new("Part"); root.Name = "Root"; root.Anchored = true; root.CanCollide = false; root.CanTouch = false; root.CanQuery = false; root.Transparency = 1; root.Size = Vector3.new(0.2,0.2,0.2); root.TopSurface = Enum.SurfaceType.Smooth; root.BottomSurface = Enum.SurfaceType.Smooth; root.Parent = model; model.PrimaryPart = root
		table.insert(parts, { part = root, offset = CFrame.new() })
		buildTungTungModel(state, car, model, root, parts)
		local interior = state.lot and state.lot:FindFirstChild("Interior")
		local activeCars = interior and interior:FindFirstChild("ActiveCars")
		model.Parent = activeCars
		car.model = model; car.root = root; car.parts = parts
		return model
	end
	local model = Instance.new("Model"); model.Name = "Car_" .. tostring(car.id)
	model:SetAttribute("CarId", car.id); model:SetAttribute("OwnerUserId", state.player.UserId); model:SetAttribute("Tier", car.tier); model:SetAttribute("TierId", tier.id); model:SetAttribute("Speed", car.speed); model:SetAttribute("Income", car.income); model:SetAttribute("Level", car.level); model:SetAttribute("SecretType", car.secretType or "")
	local parts = {}
	local root = Instance.new("Part"); root.Name = "Root"; root.Anchored = true; root.CanCollide = false; root.CanTouch = false; root.CanQuery = false; root.Transparency = 1; root.Size = Vector3.new(0.2, 0.2, 0.2); root.TopSurface = Enum.SurfaceType.Smooth; root.BottomSurface = Enum.SurfaceType.Smooth; root.Parent = model; model.PrimaryPart = root
	table.insert(parts, { part = root, offset = CFrame.new() })
	local bodySize = Vector3.new(2.9, 0.92, 5.7); local bodyHeight = bodySize.Y; local bodyWidth = bodySize.X; local bodyLength = bodySize.Z; local wheelRadius = 0.62; local bodyBottom = 0.52; local bodyCenterY = bodyBottom + bodyHeight / 2
	local cabinSize = Vector3.new(2.15, 0.7, 2.4); local cabinCenterY = bodyCenterY + bodyHeight / 2 + cabinSize.Y / 2 - 0.04; local cabinZ = 0.32; local roofY = cabinCenterY + cabinSize.Y / 2 + 0.085
	makeCarPart(model, parts, "Body", bodySize, CFrame.new(0, bodyCenterY, 0), tier.color, Enum.Material.SmoothPlastic)
	makeCarPart(model, parts, "Cabin", cabinSize, CFrame.new(0, cabinCenterY, cabinZ), Color3.fromRGB(29, 43, 65), Enum.Material.Glass, nil, 0.12)
	makeCarPart(model, parts, "Roof", Vector3.new(cabinSize.X + 0.12, 0.17, cabinSize.Z + 0.12), CFrame.new(0, roofY, cabinZ), tier.accent, Enum.Material.SmoothPlastic)
	local wheelX = bodyWidth / 2 + 0.12; local wheelZ = bodyLength / 2 - 1.02
	for _, sx in ipairs({ -1, 1 }) do for _, sz in ipairs({ -1, 1 }) do makeCarPart(model, parts, "Wheel", Vector3.new(0.56, wheelRadius * 2, wheelRadius * 2), CFrame.new(sx * wheelX, wheelRadius, sz * wheelZ), Color3.fromRGB(18, 20, 27), Enum.Material.Rubber, Enum.PartType.Cylinder) end end
	for _, sx in ipairs({ -1, 1 }) do
		makeCarPart(model, parts, "Headlight", Vector3.new(0.54, 0.24, 0.09), CFrame.new(sx * (bodyWidth / 2 - 0.5), bodyCenterY + 0.1, -bodyLength / 2 - 0.035), Color3.fromRGB(255, 244, 178), Enum.Material.Neon)
		makeCarPart(model, parts, "TailLight", Vector3.new(0.5, 0.22, 0.08), CFrame.new(sx * (bodyWidth / 2 - 0.48), bodyCenterY + 0.1, bodyLength / 2 + 0.035), Color3.fromRGB(255, 64, 74), Enum.Material.Neon)
		makeCarPart(model, parts, "SideStripe", Vector3.new(0.08, 0.2, bodyLength * 0.78), CFrame.new(sx * (bodyWidth / 2 + 0.04), bodyCenterY - 0.2, 0), tier.accent, Enum.Material.SmoothPlastic)
	end
	if car.tier >= 3 then
		makeCarPart(model, parts, "SpoilerWing", Vector3.new(bodyWidth + 0.22, 0.14, 0.74), CFrame.new(0, bodyCenterY + bodyHeight / 2 + 0.26, bodyLength / 2 - 0.18), tier.accent, Enum.Material.SmoothPlastic)
		for _, sx in ipairs({ -1, 1 }) do makeCarPart(model, parts, "SpoilerPost", Vector3.new(0.12, 0.36, 0.28), CFrame.new(sx * (bodyWidth / 2 - 0.48), bodyCenterY + bodyHeight / 2 + 0.1, bodyLength / 2 - 0.24), tier.accent, Enum.Material.SmoothPlastic) end
	end
	-- Tier effects (Phase 4b spec):
	-- Basic: none | Rare: soft blue glow | Epic: purple trail | Legendary: gold sparkles
	-- Mythic: pink-to-cyan trail | Super Ultra: orange fire + cyan lightning
	if tier.effect == "glow" then
		local highlight = Instance.new("Highlight"); highlight.Name = "TierGlow"; highlight.Adornee = model
		highlight.FillColor = Color3.fromRGB(30, 144, 255); highlight.OutlineColor = Color3.fromRGB(255, 255, 255)
		highlight.FillTransparency = 0.86; highlight.OutlineTransparency = 0.5
		highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop; highlight.Parent = model
	elseif tier.effect == "trail" then
		local rear0 = Instance.new("Attachment"); rear0.Name = "TrailA"; rear0.Position = Vector3.new(-1.05, 0.86, 2.55); rear0.Parent = root
		local rear1 = Instance.new("Attachment"); rear1.Name = "TrailB"; rear1.Position = Vector3.new(1.05, 0.86, 2.55); rear1.Parent = root
		local trail = Instance.new("Trail"); trail.Name = "TierTrail"; trail.Attachment0 = rear0; trail.Attachment1 = rear1; trail.FaceCamera = true; trail.LightEmission = 1
		trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
		if tier.id == "mythic" then
			trail.Lifetime = 0.62; trail.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.8), NumberSequenceKeypoint.new(1, 0) })
			trail.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 62, 165)), ColorSequenceKeypoint.new(1, Color3.fromRGB(39, 232, 242)) })
		else
			trail.Lifetime = 0.46; trail.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.25), NumberSequenceKeypoint.new(1, 0) })
			trail.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(155, 77, 255)), ColorSequenceKeypoint.new(1, Color3.fromRGB(43, 16, 85)) })
		end
		trail.Parent = root
	elseif tier.effect == "sparkle" or tier.effect == "rainbow" then
		local spark = Instance.new("ParticleEmitter"); spark.Name = "TierSparkles"; spark.LightEmission = 1
		if tier.id == "mythic" then
			spark.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 62, 165)), ColorSequenceKeypoint.new(0.5, Color3.fromRGB(190, 140, 255)), ColorSequenceKeypoint.new(1, Color3.fromRGB(39, 232, 242)) })
		else
			spark.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 194, 26)), ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 236, 150)) })
		end
		spark.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.24), NumberSequenceKeypoint.new(1, 0) }); spark.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
		spark.Lifetime = NumberRange.new(0.5, 1.1); spark.Speed = NumberRange.new(1.5, 3.5); spark.SpreadAngle = Vector2.new(180, 180); spark.Acceleration = Vector3.new(0, 2, 0); spark.Rate = 18; spark.Parent = root
	elseif tier.effect == "storm" then
		local fire = Instance.new("ParticleEmitter"); fire.Name = "TierFire"; fire.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 245, 150)), ColorSequenceKeypoint.new(0.35, Color3.fromRGB(255, 140, 40)), ColorSequenceKeypoint.new(1, Color3.fromRGB(150, 35, 12)) }); fire.LightEmission = 1; fire.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.95), NumberSequenceKeypoint.new(1, 0) }); fire.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.05), NumberSequenceKeypoint.new(1, 1) }); fire.Lifetime = NumberRange.new(0.4, 0.8); fire.Speed = NumberRange.new(2, 6); fire.SpreadAngle = Vector2.new(22, 22); fire.EmissionDirection = Enum.NormalId.Top; fire.Rate = 34; fire.Parent = root
		local zap = Instance.new("ParticleEmitter"); zap.Name = "TierLightning"; zap.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(39, 232, 242)), ColorSequenceKeypoint.new(1, Color3.fromRGB(225, 253, 255)) }); zap.LightEmission = 1; zap.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 0) }); zap.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }); zap.Lifetime = NumberRange.new(0.18, 0.4); zap.Speed = NumberRange.new(7, 13); zap.SpreadAngle = Vector2.new(180, 180); zap.Rate = 18; zap.Parent = root
	end
	local upgradeGlow = Instance.new("Highlight"); upgradeGlow.Name = "UpgradeGlow"; upgradeGlow.Adornee = model; upgradeGlow.FillColor = Color3.fromRGB(36, 168, 255); upgradeGlow.OutlineColor = Color3.fromRGB(255, 255, 255); upgradeGlow.FillTransparency = 0.35; upgradeGlow.OutlineTransparency = 0; upgradeGlow.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop; upgradeGlow.Enabled = false; upgradeGlow.Parent = model
	car.upgradeHighlight = upgradeGlow
	local interior = state.lot and state.lot:FindFirstChild("Interior")
	local activeCars = interior and interior:FindFirstChild("ActiveCars")
	model.Parent = activeCars
	car.model = model; car.root = root; car.parts = parts
	return model
end

local function setCarCF(car, cf)
	car.root.CFrame = cf
	for i = 2, #car.parts do car.parts[i].part.CFrame = cf * car.parts[i].offset end
end
local function getPadCF(lot)
	local interior = lot:FindFirstChild("Interior"); local pad = interior and interior:FindFirstChild("UpgradePad", true); local sideSign = lot:GetAttribute("SideSign") or 1
	local pos = pad and pad.Position or Vector3.new(lot:GetAttribute("CenterX") or 0, 0.85, lot:GetAttribute("CenterZ") or 0)
	local top = Vector3.new(pos.X, pos.Y + (pad and pad.Size.Y / 2 or 0.08) + 0.02, pos.Z)
	return CFrame.lookAt(top, top + Vector3.new(sideSign, 0, 0), UP), top
end
local function getTrackStart(lot, laneOffset)
	local target = Vector3.new(lot:GetAttribute("MergeX") or 0, trackPoints[1].Y, lot:GetAttribute("MergeZ") or 0)
	local index, best = 1, math.huge
	for i, p in ipairs(trackPoints) do local d = (p - target).Magnitude; if d < best then best = d; index = i end end
	local p0 = trackPoints[index]; local p1 = trackPoints[index % TRACK_POINT_COUNT + 1]; local tangent = (p1 - p0).Unit; local right = Vector3.new(-tangent.Z, 0, tangent.X)
	local pos = Vector3.new(p0.X + right.X * laneOffset, p0.Y, p0.Z + right.Z * laneOffset)
	return index, 0, CFrame.lookAt(pos, pos + tangent, UP), pos, tangent
end
local function playLaunchTransition(state, car, delay)
	local lot = state.lot; local padCF, padPos = getPadCF(lot); local exitPoint = lot:FindFirstChild("TrackExitPoint", true); local control = exitPoint and exitPoint.Position or (padPos + Vector3.new(0, -0.4, 0))
	local laneIndex = ((tonumber(tostring(car.id):match("%d+")) or 1) - 1) % #LANE_OFFSETS + 1
	car.laneOffset = LANE_OFFSETS[laneIndex]
	local startIndex, _, targetCF, targetPos = getTrackStart(lot, car.laneOffset)
	car.status = "launching"
	car.transition = { t = -(delay or 0), duration = 0.65, p0 = padPos, p1 = control, p2 = targetPos, startIndex = startIndex, startCF = padCF, targetCF = targetCF, targetPos = targetPos }
	setCarCF(car, padCF)
end
local function createCarRuntime(state, record, delay)
	if not hasValidGarage(state) then return nil end
	local tierDef = Shared.TIERS[record.tier or 1] or Shared.TIERS[1]
	local car = { id = record.id, tier = record.tier or 1, level = record.level or 1, speed = record.speed or tierDef.speed, income = record.income or tierDef.income, laps = record.laps or 0, totalEarned = record.totalEarned or 0, upgradeSpent = record.upgradeSpent or 0, upgradeQueue = {}, pendingUpgradeCost = 0, recallQueued = false, status = "launching", waypointIndex = 1, offset = 0, laneOffset = 0, pendingUpgrade = nil, secretType = record.secretType, lapPassCount = 0, lapPassedByCount = 0, tungMult = 1 }
	buildCarModel(state, car); playLaunchTransition(state, car, delay or 0); table.insert(state.cars, car); return car
end
local function applyBezier(car, t)
	local tr = car.transition; local p0, p1, p2 = tr.p0, tr.p1, tr.p2; local omt = 1 - t
	local pos = p0 * (omt * omt) + p1 * (2 * omt * t) + p2 * (t * t)
	local deriv = (p1 - p0) * (2 * omt) + (p2 - p1) * (2 * t); local flat = Vector3.new(deriv.X, 0, deriv.Z)
	if flat.Magnitude < 0.01 then local toTarget = p2 - p0; flat = Vector3.new(toTarget.X, 0, toTarget.Z) end
	if flat.Magnitude < 0.01 then flat = Vector3.new(1, 0, 0) end
	setCarCF(car, CFrame.lookAt(pos, pos + flat.Unit, UP))
end
local function updateCarTransform(car)
	local n = TRACK_POINT_COUNT; local i = car.waypointIndex; local p0 = trackPoints[i]; local p1 = trackPoints[i % n + 1]; local tangent = (p1 - p0).Unit; local right = Vector3.new(-tangent.Z, 0, tangent.X); local base = p0:Lerp(p1, car.offset / trackSegLengths[i]); local pos = Vector3.new(base.X + right.X * car.laneOffset, base.Y, base.Z + right.Z * car.laneOffset); setCarCF(car, CFrame.lookAt(pos, pos + tangent, UP)); return pos
end
local beginUpgrade
local function queueRecall(state, car, forUpgrade)
	car.recallQueued = true; car.pendingUpgrade = forUpgrade or nil; state.padBusy = car
end
local function startRecall(state, car)
	local lot = state.lot; local padCF, padPos = getPadCF(lot); local exitPoint = lot:FindFirstChild("TrackExitPoint", true); local control = exitPoint and exitPoint.Position or padPos
	if (control - padPos).Magnitude > 40 then control = padPos end
	car.recallQueued = false; car.status = "recalling"; car.transition = { t = 0, duration = 1.0, p0 = car.root.Position, p1 = control, p2 = padPos, startCF = car.root.CFrame, targetCF = padCF, padPos = padPos, padCF = padCF }
	state.padBusy = car
	spawnDriverCharacter(state, car.root.Position, padPos, (car.id or "car") .. " Driver")
end
local function spawnDriverCharacter(state, fromPos, toPos, driverName)
	pcall(function()
		if not state or not state.lot then return end
		local desc = Instance.new("HumanoidDescription")
		local model = Players:CreateHumanoidModelFromDescription(desc, Enum.HumanoidRigType.R15)
		model.Name = driverName or "Driver"
		model.Parent = state.lot
		local hrp = model:FindFirstChild("HumanoidRootPart")
		if hrp then hrp.CFrame = CFrame.new(fromPos + Vector3.new(0, 3, 0)) end
		local head = model:FindFirstChild("Head")
		if head then
			local bg = Instance.new("BillboardGui"); bg.Size = UDim2.new(0, 100, 0, 30); bg.StudsOffset = Vector3.new(0, 2.5, 0); bg.AlwaysOnTop = true; bg.Parent = head
			local lbl = Instance.new("TextLabel"); lbl.Size = UDim2.new(1, 0, 1, 0); lbl.BackgroundTransparency = 1; lbl.Text = driverName or "Driver"; lbl.TextColor3 = Color3.new(1, 1, 1); lbl.TextScaled = true; lbl.Parent = bg
		end
		local hum = model:FindFirstChildOfClass("Humanoid")
		if hum and toPos then hum:MoveTo(toPos) end
		game:GetService("Debris"):AddItem(model, 6)
	end)
end

local function advanceCar(car, dt, state)
	if car.status == "launching" then
		local tr = car.transition; tr.t = tr.t + dt / tr.duration
		if tr.t < 0 then setCarCF(car, tr.startCF); return 0 end
		if tr.t >= 1 then
			car.status = "active"; car.waypointIndex = tr.startIndex; car.offset = 0; car.transition = nil
			if state and state.padBusy == car then state.padBusy = nil end
			if state and state.lot then
				local padCF2, padPos2 = getPadCF(state.lot)
				spawnDriverCharacter(state, padPos2, car.root.Position, (car.id or "car") .. " Driver")
			end
			if car.upgradeHighlight then car.upgradeHighlight.Enabled = false end
			updateCarTransform(car); return 0
		end
		applyBezier(car, tr.t); return 0
	elseif car.status == "active" then
		local oldS = trackCumulative[car.waypointIndex] + car.offset
		local travel = car.speed * dt
		local laps = 0
		if finishS and TRACK_TOTAL > 0 then
			local newUnwrapped = oldS + travel
			laps = math.floor((newUnwrapped - finishS) / TRACK_TOTAL) - math.floor((oldS - finishS) / TRACK_TOTAL)
			if laps < 0 then laps = 0 end
		end
		local remaining = car.offset + travel; local index = car.waypointIndex; local segmentLength = trackSegLengths[index]
		while remaining >= segmentLength do remaining = remaining - segmentLength; index = index % TRACK_POINT_COUNT + 1; segmentLength = trackSegLengths[index] end
		car.waypointIndex = index; car.offset = remaining; updateCarTransform(car)
		if car.recallQueued and state and state.garageCheckpointS then
			local newS = trackCumulative[car.waypointIndex] + car.offset; local length = TRACK_TOTAL
			local moved = newS - oldS; if moved < 0 then moved = moved + length end
			local d = state.garageCheckpointS - oldS; if d <= 0 then d = d + length end
			if moved > 0 and d <= moved then
				startRecall(state, car)
				state.notice = string.format("%s is at the garage checkpoint and is pulling in.", tostring(car.id))
				publishState(state, state.notice)
				if car.upgradeQueue and #car.upgradeQueue > 0 then syncSoon(state, 2.45) else syncSoon(state, 0.85) end
			end
		end
		return laps
	elseif car.status == "recalling" then
		local tr = car.transition; tr.t = tr.t + dt / tr.duration
		if tr.t >= 1 then
			setCarCF(car, tr.padCF); car.transition = nil
			if car.upgradeQueue and #car.upgradeQueue > 0 then beginUpgrade(state, car, car.upgradeQueue[1]) else car.status = "parked" end
		else applyBezier(car, tr.t) end
		return 0
	elseif car.status == "upgrading" then
		-- 1.15 s upgrade animation: lift raises the car, two spins while the ring brightens,
		-- LEVEL UP popup near the end, then the car lowers and launches.
		local tr = car.transition; tr.t = tr.t + dt / tr.duration; local p = math.max(0, math.min(1, tr.t))
		local liftK = 0
		if p < 0.13 then liftK = p / 0.13
		elseif p <= 0.86 then liftK = 1
		else liftK = math.max(0, 1 - (p - 0.86) / 0.14) end
		liftK = liftK * liftK * (3 - 2 * liftK)
		local lift = 1.0 * liftK
		local spin = 0
		if p > 0.13 then spin = math.clamp((p - 0.13) / 0.69, 0, 1) * math.pi * 4 end
		if p >= 0.78 and not car.levelUpFxSent then
			car.levelUpFxSent = true
			fxEvent:FireClient(state.player, { type = "levelup", kind = car.upgradeKind, count = car.upgradeCount or 1, level = car.level, tier = car.tier, carId = car.id, before = car.upgradeBefore, after = { speed = car.speed, income = car.income }, position = tr.padPos + Vector3.new(0, 4.5, 0) })
		end
		setCarCF(car, tr.padCF * CFrame.new(0, lift, 0) * CFrame.Angles(0, spin, 0))
		if tr.t >= 1 then
			car.pendingUpgrade = nil
			if car.upgradeQueue and #car.upgradeQueue > 0 then
				beginUpgrade(state, car, car.upgradeQueue[1])
			else
				playLaunchTransition(state, car, 0); if state and state.padBusy == car then state.padBusy = car end; syncSoon(state, 0.9)
			end
		end
		return 0
	end
	return 0
end
beginUpgrade = function(state, car, kind)
	if not state or not state.inLot or not car then return end
	if type(car.upgradeQueue) == "table" and #car.upgradeQueue > 0 then
		kind = table.remove(car.upgradeQueue, 1)
	end
	if kind ~= "speed" and kind ~= "income" then return end
	-- Phase 4b: one queued / Buy x5 batch of the same kind plays ONE 1.15 s animation.
	local count = 1
	while type(car.upgradeQueue) == "table" and #car.upgradeQueue > 0 and car.upgradeQueue[1] == kind do
		table.remove(car.upgradeQueue, 1)
		count = count + 1
	end
	local beforeSpeed, beforeIncome, beforeLevel = car.speed, car.income, car.level or 1
	for _ = 1, count do
		local cost = Shared.upgradeCostFor(car, kind)
		car.pendingUpgradeCost = math.max(0, (car.pendingUpgradeCost or 0) - cost)
		car.upgradeSpent = math.max(0, (car.upgradeSpent or 0) + cost)
		if kind == "speed" then car.speed = Shared.carUpgradeSpeed(car) else car.income = Shared.carUpgradeIncome(car) end
		car.level = (car.level or 1) + 1
	end
	car.status = "upgrading"; car.pendingUpgrade = nil
	car.upgradeKind = kind; car.upgradeCount = count; car.levelUpFxSent = false
	car.upgradeBefore = { speed = beforeSpeed, income = beforeIncome, level = beforeLevel }
	if state.tutorialStep == 3 then state.tutorialStep = 99 end
	if car.model then car.model:SetAttribute("Speed", car.speed); car.model:SetAttribute("Income", car.income); car.model:SetAttribute("Level", car.level) end
	local padCF, padPos = getPadCF(state.lot); car.transition = { t = 0, duration = 1.15, padCF = padCF, padPos = padPos }
	if car.upgradeHighlight then
		-- Speed upgrades use blue effects, Income upgrades use yellow.
		if kind == "speed" then car.upgradeHighlight.FillColor = Color3.fromRGB(36, 168, 255); car.upgradeHighlight.OutlineColor = Color3.fromRGB(190, 236, 255)
		else car.upgradeHighlight.FillColor = Color3.fromRGB(255, 212, 59); car.upgradeHighlight.OutlineColor = Color3.fromRGB(255, 250, 210) end
		car.upgradeHighlight.Enabled = true
	end
	setCarCF(car, padCF)
	fxEvent:FireClient(state.player, { type = "upgrade", kind = kind, count = count, level = car.level, tier = car.tier, carId = car.id, position = padPos + Vector3.new(0, 4.5, 0) })
	state.notice = string.format("%s upgraded to level %d!", kind == "speed" and "Speed" or "Income", car.level)
	publishState(state, state.notice); syncSoon(state, 2.05)
	print(string.format("[Racing Tycoon] %s upgraded %s (%s x%d) to level %d: speed %.1f, income %d, queued %d", state.player.Name, tostring(car.id), kind, count, car.level, car.speed, car.income, #car.upgradeQueue))
end
local function crossedFinish(previousPosition, currentPosition, lot)
	local plane = world:FindFirstChild("FinishPlane", true); if not plane then return false end
	local forward = plane:GetAttribute("Forward"); if typeof(forward) ~= "Vector3" then forward = -plane.CFrame.RightVector end
	local d0 = (previousPosition - plane.Position):Dot(forward); local d1 = (currentPosition - plane.Position):Dot(forward)
	if not (d0 < 0 and d1 >= 0) then return false end
	local t = d0 / (d0 - d1); local hit = previousPosition:Lerp(currentPosition, t); local right = Vector3.new(-forward.Z, 0, forward.X); local lateral = (hit - plane.Position):Dot(right)
	return math.abs(lateral) <= (plane:GetAttribute("HalfWidth") or plane.Size.X / 2)
end
local function connectLotPrompts(state, lot)
	local interior = lot:FindFirstChild("Interior"); if not interior then return end
	local upgrade = interior:FindFirstChild("UpgradePrompt", true)
	if upgrade then upgrade.Triggered:Connect(function(who) if who == state.player and states[who] == state and state.inLot and state.lot == lot then panelOpened:FireClient(who, "upgrade") end end) end
	local monitor = interior:FindFirstChild("MonitorPrompt", true)
	if monitor then monitor.Triggered:Connect(function(who) if who == state.player and states[who] == state and state.inLot and state.lot == lot then panelOpened:FireClient(who, "monitor") end end) end
end
local function releaseLot(state)
	local lot = state.lot
	if lot then
		local interior = lot:FindFirstChild("Interior"); if interior then interior:Destroy() end
		lot:SetAttribute("Claimed", false); lot:SetAttribute("ClaimPending", false); lot:SetAttribute("OwnerUserId", 0); lot:SetAttribute("OwnerName", "OPEN")
		createKiosk(lot)
	end
	state.lot = nil; state.lotIndex = 0; state.cars = {}; state.inLot = false; state.playerHasLot = false; state.padBusy = nil; state.garageCheckpointIndex = 1; state.garageCheckpointS = 0
end
local function applyGarageTheme(state)
	if not state or not state.lot then return end
	local lot = state.lot
	local interior = lot:FindFirstChild("Interior")
	if not interior then return end
	local stage = Shared.garageThemeStage(state.lifeEarned or 0)
	local lotColor = lot:GetAttribute("AccentColor")
	if typeof(lotColor) ~= "Color3" then lotColor = Color3.fromRGB(200, 200, 205) end
	-- AccentColor-driven parts: trim, pillars, door frames, threshold stripe, sign, station accents.
	for _, d in ipairs(interior:GetDescendants()) do
		if d:IsA("BasePart") then
			local nm = d.Name
			if nm:sub(1,4) == "Trim" or nm == "CornerPillar" or nm:sub(1,8) == "DoorFrame" or nm == "ThresholdStripe" or nm == "GarageSign" then
				d.Color = lotColor
			end
		end
	end
	local station = interior:FindFirstChild("TurboUpgradeStation", true)
	if station then
		for _, d in ipairs(station:GetDescendants()) do
			if d:IsA("TextLabel") and d.Text == "UPGRADE STATION" then
				d.TextColor3 = lotColor:Lerp(Color3.fromRGB(255,255,255), (stage-1)*0.15)
			elseif d:IsA("BasePart") and (d.Name == "StatusLight" or d.Name:find("Trim") or d.Name:find("Accent")) then
				d.Color = lotColor
			end
		end
	end
	lot:SetAttribute("ThemeStage", stage)
end
local function refreshPassesAndPolicy(player, state)
	if states[player] ~= state or state.removing then return end
	local policyOk, policy = pcall(function() return PolicyService:GetPolicyInfoForPlayerAsync(player) end)
	if policyOk and type(policy) == "table" then
		-- Keep true when the call fails (safer for paid random item rules).
		state.paidRandomRestricted = policy.ArePaidRandomItemsRestricted == true
	end
	for _, pass in ipairs(Shared.PASSES) do
		if Shared.isRealId(pass.passId) then
			local ownsOk, owns = pcall(function() return MarketplaceService:UserOwnsGamePassAsync(player.UserId, pass.passId) end)
			if ownsOk and owns == true then state.passes[pass.grant] = true end
		end
	end
	state.incomeMult = incomeMultOf(state)
	updatePlayerAttributes(state)
	publishState(state, state.notice)
end

local function applyDataToState(state, data)
	data = data or newDefaultData()
	state.cash = data.cash or Shared.STARTING_CASH; state.nextCarId = data.nextCarId or 2
	state.pityEpic = data.pityEpic or 0; state.pityLegendary = data.pityLegendary or 0; state.lotClaim = data.lotClaim or 0
	state.buys = data.buys or 0; state.rebirths = data.rebirths or 0
	local oldPasses = state.passes
	state.passes = { cash2x = false, slots = false, auto = false, vip = false, rebirth2x = false }
	if type(oldPasses) == "table" then for _, key in ipairs({ "cash2x", "slots", "auto", "vip", "rebirth2x" }) do if oldPasses[key] == true then state.passes[key] = true end end end
	if type(data.passes) == "table" then for _, key in ipairs({ "cash2x", "slots", "auto", "vip", "rebirth2x" }) do if data.passes[key] == true then state.passes[key] = true end end end
	state.receipts = type(state.receipts) == "table" and state.receipts or {}
	state.savedReceipts = type(state.savedReceipts) == "table" and state.savedReceipts or {}
	if type(data.receipts) == "table" then
		for _, rid in ipairs(data.receipts) do
			if type(rid) == "string" and rid ~= "" then
				if not table.find(state.receipts, rid) then table.insert(state.receipts, rid) end
				state.savedReceipts[rid] = true
			end
		end
	end
	state.boostEnd = math.max(tonumber(state.boostEnd) or 0, tonumber(data.boostEnd) or 0)
	state.garageSlots = data.garageSlots or 0
	state.secretGuaranteed = (data.secretGuaranteed == true)
	state.lifeEarned = Shared.round2(Shared.safeNumber(data.lifeEarned, 0, 0, Shared.MAX_CASH))
	state.sfxVolume = math.clamp(Shared.safeNumber(data.sfxVolume, (type(data.secretSoundVolume) == "number" and data.secretSoundVolume) or 1, 0, 1), 0, 1)
	state.incomeMult = incomeMultOf(state)
	state.dailyStreak = data.dailyStreak or 0; state.lastDailyDay = data.lastDailyDay or 0
	state.questDay = data.questDay or 0
	state.questProgress = { laps = 0, buys = 0, earn = 0 }
	if type(data.questProgress) == "table" then
		state.questProgress.laps = tonumber(data.questProgress.laps) or 0
		state.questProgress.buys = tonumber(data.questProgress.buys) or 0
		state.questProgress.earn = tonumber(data.questProgress.earn) or 0
	end
	state.questClaimed = {}
	if type(data.questClaimed) == "table" then
		for id, value in pairs(data.questClaimed) do if value == true then state.questClaimed[id] = true end end
	end
	state.discovered = { [1] = true }
	if type(data.discovered) == "table" then
		for i = 1, #Shared.TIERS do if data.discovered[i] == true then state.discovered[i] = true end end
	end
	for _, car in ipairs(data.cars or {}) do if car.tier then state.discovered[car.tier] = true end end
	state.tutorialStep = data.tutorialStep or 99
	ensureQuestDay(state)
end

local function startPlayer(player)
	if states[player] then return end
	local state = { player = player, inLot = false, claiming = false, removing = false, lot = nil, lotIndex = 0, cars = {}, cash = Shared.STARTING_CASH, nextCarId = 2, pityEpic = 0, pityLegendary = 0, storage = "session", notice = "Walk into a free lot and hold E to claim it!", activeCarCount = 0, incomePerSec = 0, padBusy = nil, lapsTotal = 0, totalEarned = 0, lastSpin = nil, spinSequence = 0, lotClaim = 0, offlineReward = nil, playerHasLot = false, garageCheckpointIndex = 1, garageCheckpointS = 0, buys = 0, rebirths = 0, incomeMult = 1, dailyStreak = 0, lastDailyDay = 0, questDay = 0, questProgress = { laps = 0, buys = 0, earn = 0 }, questClaimed = {}, discovered = { [1] = true }, tutorialStep = 99, passes = { cash2x = false, slots = false, auto = false, vip = false, rebirth2x = false }, receipts = {}, savedReceipts = {}, boostEnd = 0, paidRandomRestricted = true, autoClock = 0, policyClock = 0, garageSlots = 0, secretGuaranteed = false, lifeEarned = 0, sfxVolume = 1 }
	local data, mode = loadData(player)
	if not data then data = newDefaultData(); mode = "load-failed"; state.notice = "Save could not load. Progress will not be saved." end
	state.storage = mode; state.pendingData = data
	applyDataToState(state, data)
	local lastLogout = Shared.safeNumber(data.lastLogout, 0, 0, 1e15)
	if lastLogout > 0 then
		local elapsed = math.max(0, math.min(Shared.OFFLINE_CAP_SECONDS, os.time() - lastLogout))
		if elapsed >= 1 then
			local mult = Shared.incomeMultiplier(state.rebirths or 0)
			if state.passes and state.passes.cash2x then mult = mult * Shared.CASH2X_MULT end
			local onlineRate = 0; for _, car in ipairs(data.cars or {}) do onlineRate = onlineRate + Shared.carIncomePerSec(car, TRACK_LENGTH, mult) end
			local rate = Shared.safeNumber(onlineRate * Shared.OFFLINE_RATE_MULT, 0, 0, 1e12)
			local amount = Shared.round2(rate * elapsed)
			if Shared.isFinite(amount) and amount > 0 then
				data.cash = Shared.round2(Shared.safeNumber((tonumber(data.cash) or 0) + amount, Shared.STARTING_CASH, 0, Shared.MAX_CASH)); state.cash = data.cash
				state.lifeEarned = Shared.round2(Shared.safeNumber((state.lifeEarned or 0) + amount, 0, 0, Shared.MAX_CASH)); data.lifeEarned = state.lifeEarned
				state.offlineReward = { amount = amount, seconds = elapsed, rate = Shared.round2(rate) }
				state.notice = string.format("Welcome back! You earned %s while away (25%% of online income, up to 8 hours).", Shared.money(amount))
				print(string.format("[Racing Tycoon] %s offline reward %s for %.1fs at %s/sec (25%% rate)", player.Name, Shared.money(amount), elapsed, Shared.money(Shared.round2(rate))))
			end
		end
	end
	state.pendingData = data; states[player] = state
	updatePlayerAttributes(state); publishState(state, state.notice); announceStateSoon(player, state)
	task.spawn(function() refreshPassesAndPolicy(player, state) end)
	if state.offlineReward then
		task.spawn(function() if states[player] == state then saveState(state) end end)
		task.spawn(function() task.wait(4); if states[player] == state then state.offlineReward = nil end end)
	end
	player.CharacterAdded:Connect(function()
		task.wait(0.2)
		if states[player] == state then publishState(state, state.notice) end
	end)
end
tryClaim = function(player, lot)
	local state = states[player]
	if not state or state.inLot or state.claiming or state.removing then return end
	if not lot or lot:GetAttribute("Claimed") == true or lot:GetAttribute("ClaimPending") == true then return end
	if not player:IsDescendantOf(Players) then return end
	local index = lot:GetAttribute("LotIndex") or 0
	state.claiming = true; lot:SetAttribute("ClaimPending", true); lot:SetAttribute("Claimed", true); lot:SetAttribute("OwnerUserId", player.UserId); lot:SetAttribute("OwnerName", player.DisplayName)
	local kiosk = lot:FindFirstChild("ClaimKiosk"); if kiosk then kiosk:Destroy() end
	local side = lot:GetAttribute("SideSign") or 1; local template = (side < 0) and lotTemplateLeft or lotTemplateRight
	local interior = template:Clone(); interior.Name = "Interior"; translateModel(interior, lot:GetAttribute("CenterX") or 0, lot:GetAttribute("CenterZ") or 0); interior.Parent = lot
	if attachLotStation then attachLotStation(state, lot, interior) end
	state.lot = lot; state.lotIndex = index; state.lotClaim = index; state.playerHasLot = true
	local interior = lot:FindFirstChild("Interior")
	local exitPoint = interior and interior:FindFirstChild("TrackExitPoint", true)
	if exitPoint then lot:SetAttribute("MergeX", exitPoint.Position.X); lot:SetAttribute("MergeZ", exitPoint.Position.Z) end
	state.garageCheckpointIndex = trackIndexForPoint(lot:GetAttribute("MergeX") or 0, lot:GetAttribute("MergeZ") or 0); state.garageCheckpointS = trackCumulative[state.garageCheckpointIndex]; setLotLabel(lot, "GARAGE  -  LOT " .. tostring(index)); applyGarageTheme(state)
	local data = state.pendingData or newDefaultData()
	local oldTutorial = state.tutorialStep
	applyDataToState(state, data)
	if (state.tutorialStep or 0) < (oldTutorial or 0) then state.tutorialStep = oldTutorial end
	if state.tutorialStep == 0 then state.tutorialStep = 1 end
	local savedCars = data.cars or {}
	for i, rec in ipairs(savedCars) do
		local record = { id = rec.id or ("c" .. tostring(i)), tier = rec.tier or 1, level = rec.level or 1, speed = rec.speed or Shared.TIERS[rec.tier or 1].speed, income = rec.income or Shared.TIERS[rec.tier or 1].income, laps = rec.laps or 0, totalEarned = rec.totalEarned or 0, upgradeSpent = rec.upgradeSpent or 0 }
		createCarRuntime(state, record, (i - 1) * 0.14)
	end
	state.pendingData = nil; connectLotPrompts(state, lot); state.inLot = true; state.claiming = false; lot:SetAttribute("ClaimPending", false)
	state.notice = string.format("Lot %d claimed! Your cars are launching onto the shared track.", index)
	publishState(state, state.notice); syncSoon(state, 0.9); announceStateSoon(player, state)
	print(string.format("[Racing Tycoon] %s claimed Lot %d (cash %.2f, cars %d, track %.1f)", player.Name, index, state.cash, #state.cars, TRACK_LENGTH))
end
local function rejectRequest(state, message)
	-- Phase 4b: rejected requests flash the garage station status light red for 1.6 s.
	state.stationErrorUntil = os.clock() + 1.6
	state.notice = message; publishState(state, message)
end
local function findCar(state, id)
	for _, car in ipairs(state.cars) do if car.id == id then return car end end
	return nil
end
local function carDisplayName(car)
	local tier = Shared.TIER_BY_INDEX[car.tier] or Shared.TIERS[1]; local n = tostring(car.id):gsub("^%a+", ""); return tier.name .. " #" .. (n ~= "" and n or "1")
end
local function addCash(state, amount)
	local value = tonumber(amount) or 0
	if not Shared.isFinite(value) or value == 0 then return 0 end
	state.cash = Shared.round2(Shared.safeNumber((tonumber(state.cash) or 0) + value, 0, 0, Shared.MAX_CASH))
	return value
end

actionRemote.OnServerEvent:Connect(function(player, action, id, count)
	local state = states[player]; if not state or state.removing then return end
	local now = os.clock()
	if not state.requestWindow or now - state.requestWindow >= Shared.REQUEST_WINDOW then state.requestWindow = now; state.requestCount = 0 end
	state.requestCount = (state.requestCount or 0) + 1
	if state.requestCount > Shared.REQUEST_BURST then return end
	if type(action) ~= "string" or type(id) ~= "string" or #action > Shared.MAX_ID_LENGTH or #id > Shared.MAX_ID_LENGTH then rejectRequest(state, "Invalid request.") return end
	if action == "shop_policy" then
		local nowClock = os.clock()
		if nowClock - (state.policyClock or 0) >= 5 then
			state.policyClock = nowClock
			task.spawn(function() refreshPassesAndPolicy(player, state) end)
		end
		return
	end
	if action == "prompt_pass" then
		local pass = Shared.passByKey(id)
		if not pass then rejectRequest(state, "Unknown pass."); return end
		if not Shared.isRealId(pass.passId) then rejectRequest(state, "That pass is not on sale yet."); return end
		if state.passes and state.passes[pass.grant] then rejectRequest(state, "You already own that pass."); return end
		local ok = pcall(function() MarketplaceService:PromptGamePassPurchase(player, pass.passId) end)
		if not ok then rejectRequest(state, "Could not open the pass prompt.") end
		return
	end
	if action == "prompt_product" then
		local product = Shared.productByKey(id)
		if not product then rejectRequest(state, "Unknown product."); return end
		if not Shared.isRealId(product.productId) then rejectRequest(state, "That product is not on sale yet."); return end
		if product.paidRandom == true and state.paidRandomRestricted then
			rejectRequest(state, "Cash packs that can buy random cars are not available for your account. Use the Direct Epic Car offer instead.")
			return
		end
		if product.kind == "car" then
			if not state.inLot then rejectRequest(state, "Claim a lot and garage first!"); return end
			if #state.cars >= maxCarsFor(state) then rejectRequest(state, "Your garage is full. Sell a car first."); return end
		end
		local ok = pcall(function() MarketplaceService:PromptProductPurchase(player, product.productId) end)
		if not ok then rejectRequest(state, "Could not open the product prompt.") end
		return
	end
	if action == "tutorial_skip" then
		state.tutorialStep = 99
		state.notice = "Tutorial skipped."
		publishState(state, state.notice)
		return
	end
	if action == "claim_daily" then
		local today = todayNumber()
		if state.lastDailyDay == today then rejectRequest(state, "Daily reward already claimed. Come back tomorrow."); return end
		local nextStreak = 1
		if state.lastDailyDay == today - 1 then nextStreak = math.min(Shared.DAILY_STREAK_MAX, (state.dailyStreak or 0) + 1) end
		local reward = Shared.DAILY_REWARDS[nextStreak] or Shared.DAILY_REWARDS[1]
		state.dailyStreak = nextStreak; state.lastDailyDay = today
		addCash(state, reward)
		state.notice = string.format("Daily reward claimed: %s (streak %d day(s)).", Shared.money(reward), nextStreak)
		publishState(state, state.notice)
		print(string.format("[Racing Tycoon] %s claimed daily reward %s (streak %d)", player.Name, Shared.money(reward), nextStreak))
		return
	end
	if action == "rebirth" then
		local ok, msg = performRebirth(state)
		if not ok then rejectRequest(state, msg); return end
		state.notice = msg
		publishState(state, state.notice); syncSoon(state, 0.9)
		print(string.format("[Racing Tycoon] %s rebirthed to %d", player.Name, state.rebirths))
		return
	end
	if action == "set_sfx_volume" or action == "set_secret_sound" then
		local vol = tonumber(id)
		if vol == nil then vol = tonumber(count) end
		if vol == nil then rejectRequest(state, "Invalid volume."); return end
		if vol > 1 then vol = vol / 100 end
		state.sfxVolume = math.clamp(vol, 0, 1)
		publishState(state, state.notice)
		return
	end
	if action == "claim_quest" then
		ensureQuestDay(state)
		local quest = Shared.questById(id)
		if not quest then rejectRequest(state, "Unknown quest."); return end
		if state.questClaimed[quest.id] then rejectRequest(state, "That quest reward is already claimed today."); return end
		if (state.questProgress[quest.id] or 0) < quest.goal then rejectRequest(state, "That quest is not complete yet."); return end
		state.questClaimed[quest.id] = true
		addCash(state, quest.reward)
		state.notice = string.format("Quest complete: %s. Reward %s.", quest.label, Shared.money(quest.reward))
		publishState(state, state.notice)
		print(string.format("[Racing Tycoon] %s claimed quest %s for %s", player.Name, quest.id, Shared.money(quest.reward)))
		return
	end
	if not state.inLot then rejectRequest(state, "Claim a lot and garage first!") return end
	if action == "spin" then
		ensureQuestDay(state)
		if not state.playerHasLot or not hasValidGarage(state) then rejectRequest(state, "Claim a lot and garage first!"); return end
		if #state.cars >= maxCarsFor(state) then rejectRequest(state, string.format("Your garage is full (%d cars). Sell or upgrade instead!", maxCarsFor(state))); return end
		if state.padBusy then rejectRequest(state, "Garage pad is busy - finish the car in the garage first!"); return end
		local cost = Shared.carPrice(state.buys or 0)
		if state.cash + 0.0001 < cost then rejectRequest(state, string.format("You need %s more cash to buy a randomized car.", Shared.money(cost - state.cash))); return end
		local cashBefore, epicBefore, legendaryBefore, seqBefore, nextBefore, buysBefore = state.cash, state.pityEpic, state.pityLegendary, state.spinSequence, state.nextCarId, state.buys
		state.cash = Shared.round2(state.cash - cost)
		state.buys = (state.buys or 0) + 1
		state.pityEpic = (state.pityEpic or 0) + 1
		state.pityLegendary = (state.pityLegendary or 0) + 1
		local tierIndex = Shared.rollTier(math.random(), state.pityEpic, state.pityLegendary)
		-- Guarantee: at least Rare in the first 3 paid rolls.
		if (state.buys or 0) <= 3 and tierIndex < 2 then tierIndex = 2 end
		-- Guarantee: one secret car within the first 10 paid rolls.
		local secretTypes = { "tung", "67", "aura" }
		if (state.buys or 0) <= 10 and state.secretGuaranteed ~= true then
			if (state.buys or 0) == 10 then
				tierIndex = #Shared.TIERS
			end
		end
		if tierIndex >= 4 then state.pityEpic = 0; state.pityLegendary = 0 elseif tierIndex == 3 then state.pityEpic = 0 end
		local tier = Shared.TIER_BY_INDEX[tierIndex]
		local secretType = nil
		if tierIndex == #Shared.TIERS then
			secretType = secretTypes[math.random(1, #secretTypes)]
			state.secretGuaranteed = true
		end
		local newId = "c" .. tostring(state.nextCarId or 2); state.nextCarId = (state.nextCarId or 2) + 1
		state.spinSequence = (state.spinSequence or 0) + 1
		local created = createCarRuntime(state, { id = newId, tier = tierIndex, level = 1, speed = tier.speed, income = tier.income, laps = 0, totalEarned = 0, upgradeSpent = 0, secretType = secretType }, 0)
		if not created then
			state.cash = cashBefore; state.pityEpic = epicBefore; state.pityLegendary = legendaryBefore; state.spinSequence = seqBefore; state.nextCarId = nextBefore; state.buys = buysBefore
			rejectRequest(state, "Claim a lot and garage first!")
			return
		end
		state.padBusy = created
		state.questProgress.buys = (state.questProgress.buys or 0) + 1
		state.discovered[tierIndex] = true
		if state.tutorialStep == 1 then state.tutorialStep = 2 end
		local revealName = (Shared.secretCarName(secretType) or tier.name)
		state.lastSpin = { sequence = state.spinSequence, tier = tierIndex, tierName = tier.name, secretType = secretType, secretName = revealName, speed = tier.speed, income = tier.income, cost = cost }
		state.notice = string.format("Dealership draw: %s! Car %s is launching from your garage. Next price %s.", revealName, newId, Shared.money(Shared.carPrice(state.buys)))
		publishState(state, state.notice); syncSoon(state, 0.9)
		print(string.format("[Racing Tycoon] %s bought dealership tier %d %s (%s) for %s; cash %.2f; buys %d; pity E%d L%d", player.Name, tierIndex, tier.name, newId, Shared.money(cost), state.cash, state.buys, state.pityEpic, state.pityLegendary))
		return
	end
	if action == "buy_slot" then
		if not state.inLot then rejectRequest(state, "Claim a lot and garage first!"); return end
		local cost = Shared.slotPrice(state.garageSlots or 0)
		if state.cash + 0.0001 < cost then rejectRequest(state, string.format("You need %s more cash for another garage slot.", Shared.money(cost - state.cash))); return end
		state.cash = Shared.round2(state.cash - cost)
		state.garageSlots = (state.garageSlots or 0) + 1
		state.notice = string.format("Garage slot bought. New capacity %d cars. Next slot %s.", maxCarsFor(state), Shared.money(Shared.slotPrice(state.garageSlots)))
		publishState(state, state.notice)
		print(string.format("[Racing Tycoon] %s bought garage slot #%d for %s; capacity now %d", player.Name, state.garageSlots, Shared.money(cost), maxCarsFor(state)))
		return
	end
	local car = findCar(state, id); if not car then rejectRequest(state, "That car is not in your garage.") return end
	if action == "upgrade_speed" or action == "upgrade_income" then
		local kind = action == "upgrade_speed" and "speed" or "income"
		local want = math.floor(tonumber(count) or 1)
		if want < 1 then want = 1 end
		if want > Shared.BULK_BUY_MAX then want = Shared.BULK_BUY_MAX end
		if car.recallQueued then rejectRequest(state, "That car is already heading to the garage."); return end
		if car.status == "upgrading" or car.status == "recalling" or car.status == "launching" then rejectRequest(state, "Wait for that car to finish its current move."); return end
		if car.status ~= "active" and car.status ~= "parked" then rejectRequest(state, "That car is busy right now."); return end
		if state.padBusy and state.padBusy ~= car then rejectRequest(state, "The garage upgrade pad is busy. Try again in a second."); return end
		if type(car.upgradeQueue) ~= "table" then car.upgradeQueue = {} end
		local room = Shared.UPGRADE_QUEUE_MAX - #car.upgradeQueue
		if room <= 0 then rejectRequest(state, string.format("Upgrade queue is full (%d).", Shared.UPGRADE_QUEUE_MAX)); return end
		if want > room then want = room end
		local total, actual = Shared.planUpgrades(car, kind, want)
		if actual <= 0 then rejectRequest(state, "Speed is already at the maximum."); return end
		if not Shared.isFinite(total) or not Shared.isFinite(state.cash) or state.cash + 0.0001 < total then rejectRequest(state, string.format("Not enough cash for %d %s upgrade(s) (%s).", actual, kind, Shared.money(total))); return end
		state.cash = Shared.round2(Shared.safeNumber(state.cash - total, 0, 0, Shared.MAX_CASH))
		for _ = 1, actual do table.insert(car.upgradeQueue, kind) end
		car.pendingUpgradeCost = (car.pendingUpgradeCost or 0) + total
		if car.status == "active" then
			queueRecall(state, car, car.upgradeQueue[1])
			state.notice = string.format("%s will pull into the garage for %d upgrade(s).", carDisplayName(car), actual)
			publishState(state, state.notice)
			print(string.format("[Racing Tycoon] %s queued %d %s upgrade(s) on %s for %s until next garage checkpoint (cash left %.2f)", player.Name, actual, kind, car.id, Shared.money(total), state.cash))
		elseif car.status == "parked" then
			state.padBusy = car; beginUpgrade(state, car, kind)
			print(string.format("[Racing Tycoon] %s queued %d %s upgrade(s) on parked %s for %s (cash left %.2f)", player.Name, actual, kind, car.id, Shared.money(total), state.cash))
		else rejectRequest(state, "That car is busy right now.") end
		return
	end
	if action == "sell" then
		if #state.cars <= 1 then rejectRequest(state, "You cannot sell your last car."); return end
		if car.recallQueued or (car.upgradeQueue and #car.upgradeQueue > 0) or (car.pendingUpgradeCost or 0) > 0 then rejectRequest(state, "That car has upgrades pending. Wait for them to finish."); return end
		if car.status ~= "parked" then rejectRequest(state, "Only a parked car can be sold. Recall it to the garage first."); return end
		if state.padBusy == car then rejectRequest(state, "That car is busy at the garage pad."); return end
		local value = Shared.sellValue(car)
		if not Shared.isFinite(value) or value <= 0 then rejectRequest(state, "That car cannot be sold."); return end
		for i, other in ipairs(state.cars) do if other == car then table.remove(state.cars, i) break end end
		if state.padBusy == car then state.padBusy = nil end
		if car.model then car.model:Destroy() end
		addCash(state, value)
		state.notice = string.format("Sold %s for %s.", carDisplayName(car), Shared.money(value))
		publishState(state, state.notice)
		print(string.format("[Racing Tycoon] %s sold %s for %s (cash %.2f, cars left %d)", player.Name, car.id, Shared.money(value), state.cash, #state.cars))
		return
	end
	if action == "recall" then
		if car.recallQueued then rejectRequest(state, "That car is already heading to the garage."); return end
		if car.status == "active" then
			if state.padBusy and state.padBusy ~= car then rejectRequest(state, "The garage upgrade pad is busy. Try again in a second."); return end
			queueRecall(state, car, nil)
			state.notice = string.format("%s will pull into the garage at the next garage checkpoint.", carDisplayName(car))
			publishState(state, state.notice)
		else rejectRequest(state, "Only a car on the track can be recalled.") end
		return
	end
	if action == "launch" then
		if car.status ~= "parked" then rejectRequest(state, "That car is not parked in the garage.") return end
		if state.padBusy and state.padBusy ~= car then rejectRequest(state, "The garage exit is busy. Try again in a second.") return end
		state.padBusy = car; playLaunchTransition(state, car, 0); state.notice = string.format("Launching %s onto the shared track!", carDisplayName(car)); publishState(state, state.notice); syncSoon(state, 0.9); return
	end
	rejectRequest(state, "Unknown request.")
end)
local function autoUpgradeTick(state)
	if not hasPass(state, "auto") or not state.inLot or not state.lot then return end
	if state.padBusy then return end
	for _, car in ipairs(state.cars) do
		if car.status == "active" or car.status == "parked" then
			if type(car.upgradeQueue) ~= "table" then car.upgradeQueue = {} end
			if not car.recallQueued and #car.upgradeQueue == 0 and (car.pendingUpgradeCost or 0) <= 0 then
				local cost = Shared.upgradeCostFor(car, Shared.AUTO_UPGRADE_KIND)
				if Shared.isFinite(cost) and state.cash + 0.0001 >= cost then
					state.cash = Shared.round2(Shared.safeNumber(state.cash - cost, 0, 0, Shared.MAX_CASH))
					table.insert(car.upgradeQueue, Shared.AUTO_UPGRADE_KIND)
					car.pendingUpgradeCost = cost
					if car.status == "parked" then
						state.padBusy = car; beginUpgrade(state, car, Shared.AUTO_UPGRADE_KIND)
					else
						queueRecall(state, car, Shared.AUTO_UPGRADE_KIND)
					end
					print(string.format("[Racing Tycoon] Auto-upgrade: %s queued %s upgrade on %s for %s", state.player.Name, Shared.AUTO_UPGRADE_KIND, tostring(car.id), Shared.money(cost)))
					return
				end
			end
		end
	end
end

local function distancePointToSegment(point, a, b)
	local ab = b - a
	local t = 0
	if ab.Magnitude > 0.0001 then
		t = math.clamp((point - a):Dot(ab) / ab:Dot(ab), 0, 1)
	end
	local closest = a + ab * t
	return (point - closest).Magnitude
end
RunService.Heartbeat:Connect(function(dt)
	local step = math.min(dt, 0.05)
	for player, state in pairs(states) do
		if state.inLot and state.lot then
			state.incomeMult = incomeMultOf(state)
			local mult = state.incomeMult
			ensureQuestDay(state)
			if state.padBusy then
				local busy = state.padBusy; local found = false
				for _, other in ipairs(state.cars) do if other == busy then found = true; break end end
				if not found or (busy.status == "active" and not busy.recallQueued) then state.padBusy = nil end
			end
			local prevProgress = {}
			for _, c in ipairs(state.cars) do prevProgress[c] = (trackCumulative[c.waypointIndex] or 0) + (c.offset or 0) end
			for _, car in ipairs(state.cars) do
				local previousPosition = car.root.Position; local wasActive = car.status == "active"
				local lapsCompleted = advanceCar(car, step, state) or 0
				local currentPosition = car.root.Position
				-- sound effects: whoosh on pass-by, collision on hit (owner's lot, rate-limited)
				if state.inLot and state.lot and (car.status == "active" or car.status == "recalling") then
					local now = os.clock()
					car._whooshCd = car._whooshCd or 0; car._hitCd = car._hitCd or 0
					local ownerHrp = (player.Character) and player.Character:FindFirstChild("HumanoidRootPart")
					if ownerHrp then
						local dist = (ownerHrp.Position - currentPosition).Magnitude
						if dist >= 5 and dist <= 14 and now >= car._whooshCd then
							car._whooshCd = now + 1.5
							pcall(function() fxEvent:FireClient(player, { type = "whoosh" }) end)
						end
					end
						-- Segment-based hit check (no Touched): test car path this frame vs player parts.
						local travelDir = currentPosition - previousPosition
						local horiz = Vector3.new(travelDir.X, 0, travelDir.Z)
						if horiz.Magnitude < 0.001 then horiz = Vector3.new(1, 0, 0) end
						horiz = horiz.Unit
						local speedScale = math.clamp(tonumber(car.speed) or 60, 20, 90)
						local immunity = state._hitImmunity or {}
						state._hitImmunity = immunity
						for _, pl in ipairs(Players:GetPlayers()) do
							local char = pl.Character
							if char and char.Parent then
								local hrp = char:FindFirstChild("HumanoidRootPart")
								local hum = char:FindFirstChildOfClass("Humanoid")
								if hrp and hum and hum.Health > 0 then
									local untilTime = immunity[pl] or 0
									if now >= untilTime then
										local closest = math.huge
										for _, part in ipairs(char:GetDescendants()) do
											if part:IsA("BasePart") then
												local d = distancePointToSegment(part.Position, previousPosition, currentPosition)
												if d < closest then closest = d end
											end
										end
										if closest < 5.0 then
											local onTrack = true
											for _, lot in ipairs((world and world:FindFirstChild("Lots") and world:FindFirstChild("Lots"):GetChildren()) or {}) do
												local interior = lot:FindFirstChild("Interior")
												if interior and hrp.Position.X >= (lot:GetAttribute("CenterX") or 0) - 40 and hrp.Position.X <= (lot:GetAttribute("CenterX") or 0) + 40 and hrp.Position.Z >= (lot:GetAttribute("CenterZ") or 0) - 40 and hrp.Position.Z <= (lot:GetAttribute("CenterZ") or 0) + 40 then
													onTrack = false
												end
											end
											if onTrack then
												immunity[pl] = now + 2.0
												local airTime = 1.2
												local vel = horiz * speedScale + Vector3.new(0, math.clamp(speedScale * 0.5, 18, 45), 0)
												pcall(function() fxEvent:FireClient(pl, { type = "collision" }) end)
												pcall(function() fxEvent:FireClient(pl, { type = "fling", velocity = vel, airTime = airTime }) end)
											end
										end
									end
								end
							end
						end
					end
				if finishS == nil and wasActive and (car.status == "active" or car.status == "recalling") and crossedFinish(previousPosition, currentPosition, state.lot) then lapsCompleted = 1 end
				if lapsCompleted > 0 then
					local baseGained = Shared.round2(car.income * lapsCompleted * mult)
					local secretBonus = 0
					if car.secretType == "tung" then
						car.tungMult = math.min(5, (car.tungMult or 1) * 1.1)
						secretBonus = Shared.round2(car.income * (car.tungMult - 1) * lapsCompleted * mult)
					elseif car.secretType == "67" then
						secretBonus = 0
					elseif car.secretType == "aura" then
						local others = math.max(0, #state.cars - 1)
						secretBonus = Shared.round2(5 * others * lapsCompleted)
					end
					local gained = Shared.round2(baseGained + secretBonus)
					state.cash = Shared.round2(Shared.safeNumber(state.cash + gained, 0, 0, Shared.MAX_CASH))
					-- secret car sounds/effects on finish
					if car.secretType == "tung" then
						pcall(function() fxEvent:FireClient(player, { type = "secret_finish", secretType = "tung" }) end)
					elseif car.secretType == "67" then
						-- pass effects are fired per real pass below
					elseif car.secretType == "aura" then
						pcall(function() fxEvent:FireClient(player, { type = "secret_aura_finish", secretType = "aura", count = math.max(0, #state.cars - 1) }) end)
					end
					car.laps = (car.laps or 0) + lapsCompleted; car.totalEarned = (car.totalEarned or 0) + gained
					state.lifeEarned = Shared.round2(Shared.safeNumber((state.lifeEarned or 0) + gained, 0, 0, Shared.MAX_CASH))
					applyGarageTheme(state)
					state.questProgress.laps = (state.questProgress.laps or 0) + lapsCompleted
					state.questProgress.earn = (state.questProgress.earn or 0) + gained
					if state.tutorialStep == 2 then state.tutorialStep = 3 end
					state.notice = string.format("Lap complete! +%s", Shared.money(gained)); updatePlayerAttributes(state); player:SetAttribute("LastNotice", state.notice)
					local reward = { amount = gained, position = currentPosition + Vector3.new(0, 3.8, 0), carId = car.id, tier = car.tier }
					stateRemote:FireClient(player, makeSnapshot(state, state.notice, reward))
				end
			end
			-- True per-pass detection for 67 cars.
			for _, car in ipairs(state.cars) do
				if car.secretType == "67" and (car.status == "active" or car.status == "recalling") then
					car._passedIds = car._passedIds or {}
					local cur = (trackCumulative[car.waypointIndex] or 0) + (car.offset or 0)
					local prevSix = prevProgress[car] or cur
					local wrapped = cur < prevSix
					if wrapped then cur = cur + TRACK_TOTAL; car._passedIds = {}; car.lapPassCount = 0 end
					for _, other in ipairs(state.cars) do
						if other ~= car and (other.status == "active" or other.status == "recalling") then
							local curOther = (trackCumulative[other.waypointIndex] or 0) + (other.offset or 0)
							local prevOther = prevProgress[other] or curOther
							if curOther < prevOther then curOther = curOther + TRACK_TOTAL end
							if prevOther > prevSix and cur > curOther and not car._passedIds[other.id] then
								car._passedIds[other.id] = true
								car.lapPassCount = (car.lapPassCount or 0) + 1
								local passGain = Shared.round2(6.70)
								state.cash = Shared.round2(Shared.safeNumber(state.cash + passGain, 0, 0, Shared.MAX_CASH))
								state.lifeEarned = Shared.round2(Shared.safeNumber((state.lifeEarned or 0) + passGain, 0, 0, Shared.MAX_CASH))
								state.questProgress.earn = (state.questProgress.earn or 0) + passGain
								pcall(function() fxEvent:FireClient(player, { type = "secret_pass", secretType = "67", count = car.lapPassCount }) end)
							end
						end
					end
				end
			end
			if hasPass(state, "auto") then
				state.autoClock = (state.autoClock or 0) + step
				if state.autoClock >= Shared.AUTO_UPGRADE_PERIOD then state.autoClock = 0; autoUpgradeTick(state) end
			end
			state.monitorClock = (state.monitorClock or 0) + step
			if state.monitorClock >= 0.25 then state.monitorClock = 0; updatePlayerAttributes(state) end
		end
	end
end)
Players.PlayerAdded:Connect(startPlayer)
for _, player in ipairs(Players:GetPlayers()) do startPlayer(player) end
for _, lot in ipairs(lots) do
	local currentLot = lot; local kiosk = currentLot:FindFirstChild("ClaimKiosk")
	if kiosk and currentLot:GetAttribute("Claimed") ~= true then wireKiosk(currentLot, kiosk) end
end
local gachaPrompt = world:FindFirstChild("GachaPrompt", true)
if gachaPrompt then gachaPrompt.Triggered:Connect(function(player) if states[player] then panelOpened:FireClient(player, "gacha") end end) end
Players.PlayerRemoving:Connect(function(player)
	local state = states[player]; if not state then return end
	state.removing = true
	saveState(state, true)
	if state.lot then releaseLot(state) end
	states[player] = nil
end)
game:BindToClose(function()
	for _, state in pairs(states) do saveState(state, true) end
end)
task.spawn(function()
	while true do
		task.wait(Shared.AUTOSAVE_INTERVAL)
		for _, state in pairs(states) do
			if not state.removing then task.spawn(function() saveState(state) end) end
		end
	end
end)
local saveHook = Instance.new("BindableFunction"); saveHook.Name = "RacingTycoonSaveNow"; saveHook.Parent = ServerStorage; saveHook.OnInvoke = function() local saved = 0; for _, state in pairs(states) do if saveState(state) then saved = saved + 1 end end; return saved end
-- ===== Phase 3: one ProcessReceipt handler for all developer products =====
local PRODUCT_BY_ID = {}
for _, product in ipairs(Shared.PRODUCTS) do
	if Shared.isRealId(product.productId) then PRODUCT_BY_ID[product.productId] = product end
end

local function performRebirth(state)
	if not state.inLot then return false, "Claim a lot and garage first!" end
	local cost = Shared.rebirthCost(state.rebirths or 0)
	if (state.cash or 0) + 0.0001 < cost then return false, string.format("You need %s more cash to rebirth.", Shared.money(cost - (state.cash or 0))) end
	if state.padBusy then return false, "Wait for the garage pad to finish first." end
	for _, c in ipairs(state.cars) do
		if c.recallQueued or (c.upgradeQueue and #c.upgradeQueue > 0) or c.status == "upgrading" or c.status == "recalling" or c.status == "launching" then return false, "Wait for all cars to settle before rebirth." end
	end
	local keptSecrets = {}
	for _, c in ipairs(state.cars) do if c.tier == #Shared.TIERS then table.insert(keptSecrets, c) end end
	for _, c in ipairs(state.cars) do if c.model then c.model:Destroy() end end
	state.cars = {}; state.padBusy = nil
	state.rebirths = (state.rebirths or 0) + 1
	state.incomeMult = incomeMultOf(state)
	state.cash = Shared.STARTING_CASH; state.buys = 0; state.pityEpic = 0; state.pityLegendary = 0; state.nextCarId = 2; state.spinSequence = (state.spinSequence or 0) + 1; applyGarageTheme(state)
	local starter = Shared.TIERS[1]
	local created = createCarRuntime(state, { id = "c1", tier = 1, level = 1, speed = starter.speed, income = starter.income, laps = 0, totalEarned = 0, upgradeSpent = 0 }, 0)
	if created then state.padBusy = created end
	for _, sc in ipairs(keptSecrets) do
		local tdef = Shared.TIERS[sc.tier] or Shared.TIERS[1]
		local c2 = createCarRuntime(state, { id = sc.id, tier = sc.tier, level = sc.level or 1, speed = sc.speed or tdef.speed, income = sc.income or tdef.income, laps = 0, totalEarned = 0, upgradeSpent = sc.upgradeSpent or 0, secretType = sc.secretType }, 0)
		if c2 then c2.status = "parked" end
	end
	pcall(function() updateLeaderboardEntry(state.player, state) end)
	return true, string.format("Rebirth %d complete! Income multiplier is now x%.2f. Fresh start with $%s.", state.rebirths, state.incomeMult, Shared.formatNumber(Shared.STARTING_CASH))
end


local function grantProduct(state, product)
	if product.kind == "cash" then
		local amount = Shared.safeNumber(product.amount, 0, 0, Shared.MAX_CASH)
		if amount <= 0 then return false, "Bad cash product amount." end
		addCash(state, amount)
		return true, string.format("Thanks! %s cash added.", Shared.money(amount))
	elseif product.kind == "boost" then
		local now = os.time()
		local base = state.boostEnd or 0
		if base < now then base = now end
		state.boostEnd = base + Shared.safeNumber(product.seconds, Shared.BOOST_SECONDS, 1, 86400)
		state.incomeMult = incomeMultOf(state)
		return true, string.format("Income boost x%d active for %d minutes.", Shared.BOOST_MULT, math.floor((state.boostEnd - now) / 60))
	elseif product.kind == "car" then
		if not state.inLot or not hasValidGarage(state) then return false, "No garage yet." end
		if #state.cars >= maxCarsFor(state) then return false, "Garage full." end
		local tierIndex = math.clamp(math.floor(Shared.safeNumber(product.tier, 3, 1, #Shared.TIERS)), 1, #Shared.TIERS)
		local tier = Shared.TIER_BY_INDEX[tierIndex]
		local newId = "c" .. tostring(state.nextCarId or 2); state.nextCarId = (state.nextCarId or 2) + 1
		local created = createCarRuntime(state, { id = newId, tier = tierIndex, level = 1, speed = tier.speed, income = tier.income, laps = 0, totalEarned = 0, upgradeSpent = 0 }, 0)
		if not created then return false, "Car could not be created." end
		if state.padBusy == nil then state.padBusy = created end
		state.discovered[tierIndex] = true
		return true, string.format("Direct purchase: %s car %s is launching from your garage.", tier.name, newId)
	elseif product.kind == "rebirth" then
		local ok, msg = performRebirth(state)
		if not ok then return false, msg end
		state.notice = msg
		publishState(state, state.notice)
		return true, msg
	elseif product.kind == "roll" then
		local count = math.clamp(math.floor(Shared.safeNumber(product.count, 1, 1, 10)), 1, 10)
		local rolled = 0
		for i = 1, count do
			if not state.playerHasLot or not hasValidGarage(state) then break end
			if #state.cars >= maxCarsFor(state) then break end
			if state.padBusy then break end
			local cashBefore, epicBefore, legendaryBefore, seqBefore, nextBefore, buysBefore = state.cash, state.pityEpic, state.pityLegendary, state.spinSequence, state.nextCarId, state.buys
			state.buys = (state.buys or 0) + 1
			state.pityEpic = (state.pityEpic or 0) + 1
			state.pityLegendary = (state.pityLegendary or 0) + 1
			local tierIndex = Shared.rollTier(math.random(), state.pityEpic, state.pityLegendary)
			if (state.buys or 0) <= 3 and tierIndex < 2 then tierIndex = 2 end
			local secretTypes = { "tung", "67", "aura" }
			if (state.buys or 0) <= 10 and state.secretGuaranteed ~= true then
				if (state.buys or 0) == 10 then tierIndex = #Shared.TIERS end
			end
			if tierIndex >= 4 then state.pityEpic = 0; state.pityLegendary = 0 elseif tierIndex == 3 then state.pityEpic = 0 end
			local tier = Shared.TIER_BY_INDEX[tierIndex]
			local secretType = nil
			if tierIndex == #Shared.TIERS then secretType = secretTypes[math.random(1, #secretTypes)]; state.secretGuaranteed = true end
			local newId = "c" .. tostring(state.nextCarId or 2); state.nextCarId = (state.nextCarId or 2) + 1
			state.spinSequence = (state.spinSequence or 0) + 1
			local created = createCarRuntime(state, { id = newId, tier = tierIndex, level = 1, speed = tier.speed, income = tier.income, laps = 0, totalEarned = 0, upgradeSpent = 0, secretType = secretType }, 0)
			if not created then
				state.cash = cashBefore; state.pityEpic = epicBefore; state.pityLegendary = legendaryBefore; state.spinSequence = seqBefore; state.nextCarId = nextBefore; state.buys = buysBefore
				return false, "Car could not be created."
			end
			state.padBusy = created
			state.questProgress.buys = (state.questProgress.buys or 0) + 1
			state.discovered[tierIndex] = true
			rolled = rolled + 1
		end
		if rolled <= 0 then return false, "No roll could be granted." end
		state.notice = string.format("Robux rolls complete. %d car(s) launched.", rolled)
		publishState(state, state.notice)
		return true, state.notice
	end
	return false, "Unknown product kind."
end

MarketplaceService.ProcessReceipt = function(receiptInfo)
	local later = Enum.ProductPurchaseDecision.NotProcessedYet
	local granted = Enum.ProductPurchaseDecision.PurchaseGranted
	if type(receiptInfo) ~= "table" then return later end
	local purchaseId = tostring(receiptInfo.PurchaseId or "")
	if purchaseId == "" or #purchaseId > 64 then return later end
	local product = PRODUCT_BY_ID[receiptInfo.ProductId]
	if not product then
		warn(string.format("[Racing Tycoon] Receipt for unknown product %s not processed", tostring(receiptInfo.ProductId)))
		return later
	end
	local player = Players:GetPlayerByUserId(receiptInfo.PlayerId)
	if not player then return later end
	local state = states[player]
	if not state or state.removing then return later end
	state.receipts = state.receipts or {}
	state.savedReceipts = state.savedReceipts or {}
	if state.savedReceipts[purchaseId] then
		-- Already granted and saved before: a repeat is treated as done.
		return granted
	end
	if table.find(state.receipts, purchaseId) then
		-- Granted in this session, but the save is not confirmed yet: save again, do not grant twice.
		local saved = saveState(state)
		if saved then state.savedReceipts[purchaseId] = true; return granted end
		return later
	end
	if product.kind == "car" then
		if not state.inLot or not hasValidGarage(state) then
			state.notice = "Your Direct Epic Car is waiting. Claim a lot and garage, then rejoin to get it."
			publishState(state, state.notice)
			return later
		end
		if #state.cars >= maxCarsFor(state) then
			state.notice = "Your Direct Epic Car is waiting. Sell a car to free a garage slot, then rejoin to get it."
			publishState(state, state.notice)
			return later
		end
	end
	local ok, didGrant, message = pcall(grantProduct, state, product)
	if not ok then
		warn("[Racing Tycoon] Product grant failed: " .. tostring(didGrant))
		return later
	end
	if not didGrant then
		state.notice = tostring(message or "Purchase could not be granted yet.")
		publishState(state, state.notice)
		return later
	end
	table.insert(state.receipts, purchaseId)
	while #state.receipts > Shared.PRODUCT_RECEIPT_LIMIT do table.remove(state.receipts, 1) end
	if state.pendingData then
		state.pendingData.receipts = state.receipts
		state.pendingData.boostEnd = state.boostEnd
		state.pendingData.cash = state.cash
	end
	state.notice = message
	publishState(state, state.notice)
	local saved = saveState(state)
	if saved then
		state.savedReceipts[purchaseId] = true
		print(string.format("[Racing Tycoon] Receipt %s for %s granted and saved (%s)", purchaseId, player.Name, product.key))
		return granted
	end
	state.notice = "Purchase granted. Saving it now; if it fails, it will retry."
	publishState(state, state.notice)
	warn(string.format("[Racing Tycoon] Receipt %s granted but not saved yet; Roblox will retry", purchaseId))
	return later
end

MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, wasPurchased)
	if not wasPurchased then return end
	local state = states[player]; if not state then return end
	local pass = Shared.passById(passId)
	if pass then
		state.passes[pass.grant] = true
		state.incomeMult = incomeMultOf(state)
		state.notice = string.format("%s activated!", pass.name)
		publishState(state, state.notice)
	end
	task.spawn(function()
		refreshPassesAndPolicy(player, state)
		if states[player] == state then saveState(state) end
	end)
end)

print(string.format("[Racing Tycoon v4c] Server ready: %d lots, %d waypoints, track %.1f studs", #lots, TRACK_POINT_COUNT, TRACK_LENGTH))

-- ===== Sky leaderboard (Phase 6) =====
local DataStoreService = game:GetService("DataStoreService")
local moneyStore, rebirthStore
pcall(function() moneyStore = DataStoreService:GetOrderedDataStore("RT_LifetimeMoney_v1") end)
pcall(function() rebirthStore = DataStoreService:GetOrderedDataStore("RT_Rebirths_v1") end)

local function updateLeaderboardEntry(player, state)
	if not state then return end
	pcall(function()
		if moneyStore then moneyStore:SetAsync("u_" .. tostring(player.UserId), math.floor((state.lifeEarned or 0) * 100)) end
		if rebirthStore then rebirthStore:SetAsync("u_" .. tostring(player.UserId), state.rebirths or 0) end
	end)
end

-- board parts
local skyBoard = Instance.new("Model"); skyBoard.Name = "SkyLeaderboard"; skyBoard.Parent = workspace
local boardPart = Instance.new("Part"); boardPart.Name = "SkyLeaderboardBoard"; boardPart.Size = Vector3.new(120, 60, 2); boardPart.Anchored = true; boardPart.CanCollide = false; boardPart.CFrame = CFrame.new(0, 220, 0); boardPart.Parent = skyBoard
local gui = Instance.new("SurfaceGui"); gui.Name = "SkyLeaderboardGui"; gui.Face = Enum.NormalId.Front; gui.SizingMode = Enum.SurfaceSizingMode.PixelsPerStud; gui.PixelsPerStud = 2; gui.Parent = boardPart
local label = Instance.new("TextLabel"); label.Name = "SkyLeaderboardText"; label.Size = UDim2.new(1,0,1,0); label.BackgroundTransparency = 1; label.TextColor3 = Color3.fromRGB(255,255,255); label.TextScaled = false; label.TextSize = 14; label.Font = Enum.Font.GothamBold; label.TextXAlignment = Enum.TextXAlignment.Left; label.TextYAlignment = Enum.TextYAlignment.Top; label.Text = "SKY LEADERBOARD (offline)\nLoading..."; label.Parent = gui

local function refreshSkyLeaderboard()
	local lines = { "SKY LEADERBOARD - ALL TIME", "Rank  Name  Money  Rebirths", "--------------------------------" }
	local offline = (moneyStore == nil or rebirthStore == nil)
	if offline then
		lines[1] = "SKY LEADERBOARD (offline)"
		for i = 1, 5 do lines[#lines+1] = string.format("%2d. ---  $0  0", i) end
		label.Text = table.concat(lines, "\n")
		return
	end
	-- update entries for online players
	for _, pl in ipairs(Players:GetPlayers()) do
		local st = states[pl]
		if st then updateLeaderboardEntry(pl, st) end
	end
	local ok, pages = pcall(function() return moneyStore:GetSortedAsync(false, 25) end)
	if not ok or not pages then
		label.Text = "SKY LEADERBOARD (offline)\nDataStore unavailable."
		return
	end
	local page = pages:GetCurrentPage()
	for rank, entry in ipairs(page) do
		local uid = tonumber(string.match(entry.key, "u_(%d+)"))
		local name = "Player"
		if uid then pcall(function() name = Players:GetNameFromUserIdAsync(uid) end) end
		local money = (entry.value or 0) / 100
		local rebirths = 0
		if rebirthStore then
			local rok, rval = pcall(function() return rebirthStore:GetAsync(entry.key) end)
			if rok and type(rval) == "number" then rebirths = rval end
		end
		lines[#lines+1] = string.format("%2d. %s  %s  %d", rank, name, Shared.money(money), rebirths)
	end
	-- local player rank if outside top 25
	for _, pl in ipairs(Players:GetPlayers()) do
		local st = states[pl]
		if st then
			local found = false
			for _, entry in ipairs(page) do if entry.key == "u_" .. tostring(pl.UserId) then found = true; break end end
			if not found then
				local myMoney = st.lifeEarned or 0
				lines[#lines+1] = string.format("You: %s  %s  %d rebirths (outside top 25)", pl.Name, Shared.money(myMoney), st.rebirths or 0)
			end
		end
	end
	label.Text = table.concat(lines, "\n")
end

task.spawn(function()
	while true do
		pcall(refreshSkyLeaderboard)
		task.wait(60)
	end
end)
pcall(refreshSkyLeaderboard)

-- ================= TURBO ARCADE UPGRADE STATIONS (one per garage) =================
-- Phase 4b: builds the Turbo Upgrade Station from the approved Lot 1 preview design
-- into both garage templates (LotTemplateLeft and LotTemplateRight), replacing the old
-- UpgradeStation model. UpgradePad, GarageFloor and ActiveCars are kept.
-- Every part is anchored with CanCollide=false, so nothing blocks the player, the
-- spinning car, the doors or the driveway.
-- Runtime: the station follows the real server upgrade state of the lot's owner:
--   green light  = idle
--   blue light   = busy (car pulling in, lifting, upgrading, launching)
--   red light    = error (a request for this garage was rejected; flashes 1.6 s)
-- Animation (1.15 s, real beginUpgrade timing): lift raises the car, arms swing in
-- with sparks, two spins while the ring brightens, flash + LEVEL UP popup, arms
-- retract, car lowers and launches. Speed uses blue effects, income yellow.
local TurboStations = {}
attachLotStation = function(state, lot, interior)
	if not lot or not interior then return end
	local old = interior:FindFirstChild("UpgradeStation")
	if old then old:Destroy() end
	local model = interior:FindFirstChild("TurboUpgradeStation", true)
	if not model then return end
	local refs = { model = model, lot = lot, rails = {}, arms = {}, ring = {}, station = model }
	local function findByName(root, name) return root:FindFirstChild(name, true) end
	refs.light = findByName(model, "StatusLight")
	refs.lightLight = refs.light and refs.light:FindFirstChildOfClass("PointLight") or nil
	refs.screen = findByName(model, "ConsoleScreen")
	local sGui = refs.screen and refs.screen:FindFirstChild("ScreenGui")
	refs.screenLabel = sGui and sGui:FindFirstChildOfClass("TextLabel") or nil
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			if d.Name == "LightRing" then refs.ring[#refs.ring + 1] = d
			elseif d.Name == "LiftRail" then refs.rails[#refs.rails + 1] = { part = d, base = d.CFrame } end
		end
	end
	local console = findByName(model, "ControlConsole")
	-- pair the robot arm parts (both arms start stacked on their own pivot)
	local pad = interior:FindFirstChild("UpgradePad", true) or lot:FindFirstChild("UpgradePad", true)
	local center = pad and pad.Position or lot:GetAttribute("CenterX") and Vector3.new(lot:GetAttribute("CenterX"), 0.85, lot:GetAttribute("CenterZ")) or Vector3.new(0, 0, 0)
	local exitPoint = lot:FindFirstChild("TrackExitPoint", true)
	local openDir = Vector3.new(lot:GetAttribute("SideSign") or 1, 0, 0)
	if exitPoint then
		local d = Vector3.new(exitPoint.Position.X - center.X, 0, exitPoint.Position.Z - center.Z)
		if d.Magnitude > 0.1 then openDir = d.Unit end
	end
	local sideVec = Vector3.new(-openDir.Z, 0, openDir.X)
	local elbows, uppers, fores, tips = {}, {}, {}, {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			if d.Name == "ArmElbow" then elbows[#elbows + 1] = d
			elseif d.Name == "ArmUpper" then uppers[#uppers + 1] = d
			elseif d.Name == "ArmFore" then fores[#fores + 1] = d
			elseif d.Name == "ArmTip" then tips[#tips + 1] = d end
		end
	end
	local function nearest(list, pos)
		local best, bestD = nil, math.huge
		for _, item in ipairs(list) do local dd = (item.Position - pos).Magnitude; if dd < bestD then bestD = dd; best = item end end
		return best
	end
	for _, elbow in ipairs(elbows) do
		local pivot = elbow.Position
		local upper = nearest(uppers, pivot); local fore = nearest(fores, pivot); local tip = nearest(tips, pivot)
		if upper and fore and tip then
			local s = ((pivot - center):Dot(sideVec) >= 0) and 1 or -1
			local spark = tip:FindFirstChild("ArmSparks")
			if not spark then
				spark = Instance.new("ParticleEmitter")
				spark.Name = "ArmSparks"; spark.Enabled = false; spark.Rate = 12; spark.Lifetime = NumberRange.new(0.2, 0.45)
				spark.Speed = NumberRange.new(4, 9); spark.SpreadAngle = Vector2.new(70, 70)
				spark.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.22), NumberSequenceKeypoint.new(1, 0) })
				spark.Color = ColorSequence.new(Color3.fromRGB(255, 236, 120), Color3.fromRGB(255, 160, 50)); spark.LightEmission = 1; spark.Parent = tip
			end
			refs.arms[#refs.arms + 1] = { s = s, side = sideVec, pivot = pivot, upper = upper, fore = fore, elbow = elbow, tip = tip, spark = spark, L1 = 1.9, L2 = 1.6 }
		end
	end
	local prompt = console and console:FindFirstChild("TurboUpgradePrompt")
	if prompt then
		prompt.Triggered:Connect(function(who)
			if who and who.UserId == lot:GetAttribute("OwnerUserId") and states[who] and states[who].lot == lot then
				panelOpened:FireClient(who, "upgrade")
			end
		end)
	end
	refs.prompt = prompt
	TurboStations[lot] = refs
	return refs
end
do
	local C = {
		red = Color3.fromRGB(255, 71, 87), white = Color3.fromRGB(255, 255, 255), yellow = Color3.fromRGB(255, 212, 59),
		navy = Color3.fromRGB(24, 34, 65), blue = Color3.fromRGB(36, 168, 255), green = Color3.fromRGB(53, 212, 90), cyan = Color3.fromRGB(39, 232, 242),
		gray = Color3.fromRGB(124, 132, 156), dark = Color3.fromRGB(26, 26, 26), metal = Color3.fromRGB(52, 56, 66), rubber = Color3.fromRGB(24, 26, 32),
	}
	local function mk(parent, name, size, cf, color, material, opts)
		opts = opts or {}
		local p = Instance.new("Part")
		p.Name = name; p.Anchored = true; p.Size = size; p.CFrame = cf; p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		p.CanCollide = false; p.CanTouch = false; p.CanQuery = false; p.CastShadow = false
		p.TopSurface = Enum.SurfaceType.Smooth; p.BottomSurface = Enum.SurfaceType.Smooth
		if opts.shape then p.Shape = opts.shape end
		p.Parent = parent
		return p
	end
	local function ball(parent, name, diameter, pos, color, opts)
		opts = opts or {}; opts.shape = Enum.PartType.Ball
		return mk(parent, name, Vector3.new(diameter, diameter, diameter), CFrame.new(pos), color, opts.material or Enum.Material.SmoothPlastic, opts)
	end
	local function cyl(parent, name, thickness, diameter, cf, color, opts)
		opts = opts or {}; opts.shape = Enum.PartType.Cylinder
		return mk(parent, name, Vector3.new(thickness, diameter, diameter), cf, color, opts.material or Enum.Material.SmoothPlastic, opts)
	end

	local function updateArm(arm, a1, a2)
		local inward = arm.side * (-arm.s)
		local dir1 = inward * math.sin(a1) + UP * math.cos(a1)
		local elbow = arm.pivot + dir1 * arm.L1
		local dir2 = inward * math.sin(a2) + UP * math.cos(a2)
		local tip = elbow + dir2 * arm.L2
		arm.upper.CFrame = CFrame.lookAt(arm.pivot + dir1 * (arm.L1 / 2), elbow)
		arm.fore.CFrame = CFrame.lookAt(elbow + dir2 * (arm.L2 / 2), tip)
		arm.elbow.CFrame = CFrame.new(elbow)
		arm.tip.CFrame = CFrame.new(tip)
	end

	-- Builds the station inside a garage template (ServerStorage).
	local function buildStationInTemplate(template, sideSign)
		if not template then return end
		local existing = template:FindFirstChild("TurboUpgradeStation", true)
		if existing then existing:Destroy() end
		local old = template:FindFirstChild("UpgradeStation", true)
		if old then old:Destroy() end
		local tPad = template:FindFirstChild("UpgradePad", true)
		local tFloor = template:FindFirstChild("GarageFloor", true)
		if not tPad then warn("[Racing Tycoon] station: no UpgradePad in template " .. tostring(template.Name)); return end
		local center = tPad.Position
		local padTop = center.Y + tPad.Size.Y / 2
		local half = math.max(tPad.Size.X, tPad.Size.Z) / 2
		local floorTop = tFloor and (tFloor.Position.Y + tFloor.Size.Y / 2) or (padTop - 0.16)
		local exitPoint = template:FindFirstChild("TrackExitPoint", true)
		local openDir
		if exitPoint then
			local d = Vector3.new(exitPoint.Position.X - center.X, 0, exitPoint.Position.Z - center.Z)
			if d.Magnitude > 0.1 then openDir = d.Unit end
		end
		if not openDir then openDir = Vector3.new(sideSign or 1, 0, 0) end
		local side = Vector3.new(-openDir.Z, 0, openDir.X)
		local function P(alongOpen, alongSide, y)
			return Vector3.new(center.X + openDir.X * alongOpen + side.X * alongSide, y, center.Z + openDir.Z * alongOpen + side.Z * alongSide)
		end
		local model = Instance.new("Model"); model.Name = "TurboUpgradeStation"; model.Parent = template

		-- turntable disc on the existing 6.4 x 6.4 pad
		local turnDia = math.min(tPad.Size.X, tPad.Size.Z) - 0.2
		local turnR = turnDia / 2
		cyl(model, "Turntable", 0.18, turnDia, CFrame.new(P(0, 0, padTop + 0.09)) * CFrame.Angles(0, 0, math.rad(90)), C.metal, { material = Enum.Material.Metal })

		-- hazard rim (yellow and black blocks) on the pad edge
		local rimR = turnR + 0.18
		local rimCount = 20
		for i = 0, rimCount - 1 do
			local a = (i / rimCount) * math.pi * 2
			local pos = P(math.sin(a) * rimR, math.cos(a) * rimR, padTop + 0.06)
			local tangent = Vector3.new(openDir.X * math.cos(a) - side.X * math.sin(a), 0, openDir.Z * math.cos(a) - side.Z * math.sin(a))
			local blockLen = (2 * math.pi * rimR) / rimCount - 0.05
			mk(model, "HazardRim", Vector3.new(0.34, 0.12, blockLen), CFrame.lookAt(pos, pos + tangent), ((i % 2) == 0) and C.yellow or C.dark, nil, {})
		end

		-- thin cyan light ring on the turntable
		local ringR = turnR - 0.55
		local ringCount = 24
		for i = 0, ringCount - 1 do
			local a = (i / ringCount) * math.pi * 2
			local pos = P(math.sin(a) * ringR, math.cos(a) * ringR, padTop + 0.19)
			local tangent = Vector3.new(openDir.X * math.cos(a) - side.X * math.sin(a), 0, openDir.Z * math.cos(a) - side.Z * math.sin(a))
			local segLen = (2 * math.pi * ringR) / ringCount - 0.04
			mk(model, "LightRing", Vector3.new(0.14, 0.03, segLen), CFrame.lookAt(pos, pos + tangent), C.cyan, Enum.Material.Neon, {})
		end

		-- lift rails under the wheels
		for _, railSide in ipairs({ -1, 1 }) do
			local cf = CFrame.lookAt(P(0, railSide * 1.15, padTop + 0.27), P(0, railSide * 1.15, padTop + 0.27) + openDir)
			mk(model, "LiftRail", Vector3.new(0.55, 0.14, 3.4), cf, C.yellow, nil, {})
			mk(model, "LiftRailTrim", Vector3.new(0.57, 0.05, 3.42), CFrame.lookAt(P(0, railSide * 1.15, padTop + 0.35), P(0, railSide * 1.15, padTop + 0.35) + openDir), C.dark, nil, {})
		end

		-- arch: two navy posts with red trim, top beam about 7 above the floor
		local postSide = half + 1.55
		local archTop = floorTop + 7.0
		for _, s in ipairs({ -1, 1 }) do
			local basePos = P(0, s * postSide, floorTop + 3.5)
			mk(model, "ArchPost", Vector3.new(0.85, 7.0, 0.85), CFrame.new(basePos), C.navy, nil, {})
			mk(model, "ArchPostBase", Vector3.new(1.1, 0.22, 1.1), CFrame.new(basePos.X, floorTop + 0.11, basePos.Z), C.metal, nil, {})
			for _, trimY in ipairs({ 1.3, 3.5, 5.7 }) do
				mk(model, "ArchPostTrim", Vector3.new(0.93, 0.28, 0.93), CFrame.new(basePos.X, floorTop + trimY, basePos.Z), C.red, nil, {})
			end
		end
		local beamPos = P(0, 0, archTop - 0.36)
		mk(model, "ArchBeam", Vector3.new(postSide * 2 + 0.85, 0.72, 0.85), CFrame.lookAt(beamPos, beamPos + openDir), C.navy, nil, {})
		mk(model, "ArchBeamTrimTop", Vector3.new(postSide * 2 + 0.93, 0.12, 0.93), CFrame.lookAt(beamPos + Vector3.new(0, 0.3, 0), beamPos + Vector3.new(0, 0.3, 0) + openDir), C.red, nil, {})
		mk(model, "ArchBeamTrimBottom", Vector3.new(postSide * 2 + 0.93, 0.12, 0.93), CFrame.lookAt(beamPos - Vector3.new(0, 0.3, 0), beamPos - Vector3.new(0, 0.3, 0) + openDir), C.red, nil, {})

		-- sign on the beam facing the open side
		local signPos = P(0.5, 0, archTop - 0.36)
		local sign = mk(model, "UpgradeStationSign", Vector3.new(6.6, 1.05, 0.14), CFrame.lookAt(signPos, signPos + openDir), Color3.fromRGB(17, 22, 42), nil, {})
		local signGui = Instance.new("SurfaceGui"); signGui.Name = "SignGui"; signGui.Face = Enum.NormalId.Front; signGui.LightInfluence = 0; signGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud; signGui.PixelsPerStud = 60; signGui.Parent = sign
		local signLabel = Instance.new("TextLabel"); signLabel.BackgroundTransparency = 1; signLabel.Size = UDim2.fromScale(1, 1); signLabel.Text = "UPGRADE STATION"; signLabel.Font = Enum.Font.LuckiestGuy; signLabel.TextColor3 = C.yellow; signLabel.TextScaled = true; signLabel.Parent = signGui
		local signStroke = Instance.new("UIStroke"); signStroke.Color = Color3.fromRGB(12, 16, 30); signStroke.Thickness = 2.5; signStroke.Parent = signLabel

		-- status light on top of the arch
		mk(model, "StatusLightBase", Vector3.new(0.6, 0.26, 0.6), CFrame.new(P(0, 0, archTop + 0.13)), C.navy, nil, {})
		local beacon = ball(model, "StatusLight", 0.72, P(0, 0, archTop + 0.62), C.green, { material = Enum.Material.Neon })
		local beaconLight = Instance.new("PointLight"); beaconLight.Range = 8; beaconLight.Brightness = 0.7; beaconLight.Color = C.green; beaconLight.Parent = beacon

		-- robot arms on the posts
		for _, s in ipairs({ -1, 1 }) do
			local pivot = P(0, s * (half + 0.15), floorTop + 4.2)
			mk(model, "ArmMount", Vector3.new(0.4, 0.72, 0.72), CFrame.lookAt(P(0, s * (half + 0.35), floorTop + 4.2), P(0, s * (half + 0.35), floorTop + 4.2) + openDir), C.navy, nil, {})
			mk(model, "ArmUpper", Vector3.new(0.26, 0.26, 1.9), CFrame.new(pivot), C.yellow, nil, {})
			mk(model, "ArmFore", Vector3.new(0.22, 0.22, 1.6), CFrame.new(pivot), C.yellow, nil, {})
			ball(model, "ArmElbow", 0.52, pivot, C.yellow, { material = Enum.Material.SmoothPlastic })
			local tip = ball(model, "ArmTip", 0.34, pivot, C.blue, { material = Enum.Material.Neon })
			local spark = Instance.new("ParticleEmitter")
			spark.Name = "ArmSparks"; spark.Enabled = false; spark.Rate = 12; spark.Lifetime = NumberRange.new(0.2, 0.45)
			spark.Speed = NumberRange.new(4, 9); spark.SpreadAngle = Vector2.new(70, 70)
			spark.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.22), NumberSequenceKeypoint.new(1, 0) })
			spark.Color = ColorSequence.new(Color3.fromRGB(255, 236, 120), Color3.fromRGB(255, 160, 50)); spark.LightEmission = 1; spark.Parent = tip
		end

		-- red tool chest
		local chestPos = P(-3.95, 3.2, floorTop + 0.72)
		mk(model, "ToolChest", Vector3.new(1.9, 1.25, 0.95), CFrame.lookAt(chestPos, chestPos + openDir), Color3.fromRGB(229, 32, 43), nil, {})
		mk(model, "ToolChestTop", Vector3.new(2.0, 0.08, 1.02), CFrame.lookAt(chestPos + Vector3.new(0, 0.66, 0), chestPos + Vector3.new(0, 0.66, 0) + openDir), C.dark, nil, {})
		for drawer = 0, 2 do
			local dy = chestPos.Y - 0.36 + drawer * 0.36
			local handlePos = P(-3.95 + 0.5, 3.2, dy)
			mk(model, "ToolChestDrawer", Vector3.new(1.6, 0.06, 0.05), CFrame.lookAt(handlePos, handlePos + openDir), C.dark, nil, {})
			local pullPos = P(-3.95 + 0.54, 3.2, dy)
			mk(model, "ToolChestHandle", Vector3.new(0.62, 0.07, 0.05), CFrame.lookAt(pullPos, pullPos + openDir), C.gray, nil, {})
		end

		-- tire stack
		for stack = 0, 2 do
			local off = (stack == 1) and 0.12 or 0
			local ty = floorTop + 0.2 + stack * 0.37
			cyl(model, "StationTire", 0.36, 1.15, CFrame.new(P(-3.9 + off, -3.1, ty)) * CFrame.Angles(0, 0, math.rad(90)), C.rubber, { material = Enum.Material.Rubber })
		end

		-- control console with a lit screen and the owner-only prompt
		local consolePos = P(4.0, 3.4, floorTop + 0.53)
		local console = mk(model, "ControlConsole", Vector3.new(0.95, 1.05, 0.62), CFrame.lookAt(consolePos, consolePos + openDir), C.navy, nil, {})
		mk(model, "ConsoleBase", Vector3.new(1.05, 0.12, 0.72), CFrame.lookAt(P(4.0, 3.4, floorTop + 0.06), P(4.0, 3.4, floorTop + 0.06) + openDir), C.metal, nil, {})
		local screenPos = P(4.0, 3.4, floorTop + 1.25)
		local screen = mk(model, "ConsoleScreen", Vector3.new(0.78, 0.5, 0.07), CFrame.lookAt(screenPos, screenPos + (openDir + UP * 0.45).Unit), Color3.fromRGB(10, 20, 38), nil, {})
		local sGui = Instance.new("SurfaceGui"); sGui.Name = "ScreenGui"; sGui.Face = Enum.NormalId.Front; sGui.LightInfluence = 0; sGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud; sGui.PixelsPerStud = 80; sGui.Parent = screen
		local sLabel = Instance.new("TextLabel"); sLabel.BackgroundTransparency = 1; sLabel.Size = UDim2.fromScale(1, 1); sLabel.Text = "READY"; sLabel.Font = Enum.Font.GothamBold; sLabel.TextColor3 = Color3.fromRGB(140, 255, 170); sLabel.TextScaled = true; sLabel.Parent = sGui
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "TurboUpgradePrompt"; prompt.ActionText = "Open"; prompt.ObjectText = "Upgrade Cars"; prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 9; prompt.RequiresLineOfSight = false; prompt.KeyboardKeyCode = Enum.KeyCode.E; prompt.Parent = console
		print(string.format("[Racing Tycoon] Turbo Upgrade Station built into %s (pad at %.1f, %.1f, %.1f; open dir %.1f, %.1f)", template.Name, center.X, center.Y, center.Z, openDir.X, openDir.Z))
	end

	-- Full garage rebuild (Phase 5c): read the lot pad, fill ~80% of it, dark charcoal walls.
	local function rebuildGarageTemplate(template, sideSign)
		if not template then return end
		local tPad = template:FindFirstChild("UpgradePad", true)
		local tFloor = template:FindFirstChild("GarageFloor", true)
		local exitPoint = template:FindFirstChild("TrackExitPoint", true)
		if not tPad or not tFloor then return end

		-- read a representative lot pad for its actual size
		local lotPad = nil
		if lots then
			for _, lot in ipairs(lots) do
				if (lot:GetAttribute("SideSign") or 1) == (sideSign or 1) then
					for _, d in ipairs(lot:GetDescendants()) do
						if d:IsA("BasePart") and d.Name == "Pad" then lotPad = d; break end
					end
					if lotPad then break end
				end
			end
		end
		local padSize = lotPad and lotPad.Size or Vector3.new(92, 0.4, 60)

		local openDir = Vector3.new(sideSign or 1, 0, 0)
		local side = Vector3.new(-openDir.Z, 0, openDir.X)
		local yaw = math.atan2(openDir.X, openDir.Z)
		local width = padSize.X * 0.8
		local depth = padSize.Z * 0.8
		local height = 16
		local halfW = width / 2
		local halfD = depth / 2
		local floorTop = tFloor.Position.Y + tFloor.Size.Y / 2
		-- offset toward the back so the track-side driveway stays clear
		local center = openDir * 6

		-- move the upgrade pad to a back-left spot inside the new footprint
		local padPos = center + openDir * (-halfD + 8) + side * (-halfW + 8) + Vector3.new(0, floorTop + tPad.Size.Y / 2, 0)
		tPad.CFrame = CFrame.new(padPos) * CFrame.Angles(0, yaw, 0)

		-- move the track exit point to just outside the new door
		if exitPoint then
			local exitPos = center + openDir * (halfD + 6) + Vector3.new(0, exitPoint.Position.Y, 0)
			exitPoint.CFrame = CFrame.new(exitPos) * CFrame.Angles(0, yaw, 0)
		end

		local station = template:FindFirstChild("TurboUpgradeStation", true)
		-- delete old geometry (keep floor, pad, active cars, exit point, station)
		for _, d in ipairs(template:GetDescendants()) do
			if d:IsA("BasePart") then
				if d == tFloor or d == tPad or d == exitPoint then
					-- keep
				elseif station and d:IsDescendantOf(station) then
					-- keep station
				else
					pcall(function() d:Destroy() end)
				end
			end
		end

		local function mk(name, size, pos, color, material, transparency)
			local p = Instance.new("Part")
			p.Name = name; p.Anchored = true; p.Size = size; p.CFrame = CFrame.new(pos) * CFrame.Angles(0, yaw, 0)
			p.Color = color; p.Material = material or Enum.Material.SmoothPlastic
			p.CanCollide = true; p.CanTouch = false; p.CanQuery = false; p.CastShadow = false
			p.TopSurface = Enum.SurfaceType.Smooth; p.BottomSurface = Enum.SurfaceType.Smooth
			if transparency then p.Transparency = transparency end
			p.Parent = template
			return p
		end
		local function rotPos(openAlong, sideAlong, y)
			return center + openDir * openAlong + side * sideAlong + Vector3.new(0, y, 0)
		end

		local wallColor = Color3.fromRGB(45, 48, 55)
		local trimColor = Color3.fromRGB(150, 150, 155)
		local glassColor = Color3.fromRGB(180, 210, 240)
		-- corner pillars
		for _, sx in ipairs({ -halfW, halfW }) do
			for _, sz in ipairs({ -halfD, halfD }) do
				mk("CornerPillar", Vector3.new(1.2, height, 1.2), rotPos(sz, sx, floorTop + height/2), trimColor)
			end
		end
		-- back wall
		mk("BackWall", Vector3.new(width, height, 1), rotPos(-halfD, 0, floorTop + height/2), wallColor)
		-- side walls
		mk("LeftWall", Vector3.new(1, height, depth), rotPos(0, -halfW, floorTop + height/2), wallColor)
		mk("RightWall", Vector3.new(1, height, depth), rotPos(0, halfW, floorTop + height/2), wallColor)
		-- front wall segments around door (door 12 wide x 11 high)
		local doorW = 12
		local doorH = 11
		local sideSeg = (width - doorW) / 2
		mk("FrontWallLeft", Vector3.new(sideSeg, height, 1), rotPos(halfD, -halfW + sideSeg/2, floorTop + height/2), wallColor)
		mk("FrontWallRight", Vector3.new(sideSeg, height, 1), rotPos(halfD, halfW - sideSeg/2, floorTop + height/2), wallColor)
		mk("FrontLintel", Vector3.new(doorW, height - doorH, 1), rotPos(halfD, 0, floorTop + doorH + (height - doorH)/2), wallColor)
		-- door frames (accent)
		mk("DoorFrameLeft", Vector3.new(0.4, doorH, 0.4), rotPos(halfD, -doorW/2 - 0.2, floorTop + doorH/2), trimColor)
		mk("DoorFrameRight", Vector3.new(0.4, doorH, 0.4), rotPos(halfD, doorW/2 + 0.2, floorTop + doorH/2), trimColor)
		mk("DoorFrameTop", Vector3.new(doorW + 0.8, 0.4, 0.4), rotPos(halfD, 0, floorTop + doorH + 0.2), trimColor)
		-- roof
		mk("Roof", Vector3.new(width + 2, 1, depth + 2), rotPos(0, 0, floorTop + height + 0.5), Color3.fromRGB(40, 40, 45))
		-- trim along roof edges
		mk("TrimFront", Vector3.new(width + 2.2, 0.4, 0.4), rotPos(halfD + 0.1, 0, floorTop + height + 0.2), trimColor)
		mk("TrimBack", Vector3.new(width + 2.2, 0.4, 0.4), rotPos(-halfD - 0.1, 0, floorTop + height + 0.2), trimColor)
		mk("TrimLeft", Vector3.new(0.4, 0.4, depth + 2.2), rotPos(0, -halfW - 0.1, floorTop + height + 0.2), trimColor)
		mk("TrimRight", Vector3.new(0.4, 0.4, depth + 2.2), rotPos(0, halfW + 0.1, floorTop + height + 0.2), trimColor)
		-- large windows in side walls
		for _, sx in ipairs({ -halfW, halfW }) do
			for _, wz in ipairs({ -depth/4, depth/4 }) do
				mk("Window", Vector3.new(0.15, 6, 7), rotPos(wz, sx, floorTop + 8), glassColor, Enum.Material.Glass, 0.35)
			end
		end
		-- ceiling lights
		for _, wz in ipairs({ -depth/3, 0, depth/3 }) do
			local lightPart = mk("CeilingLight", Vector3.new(2, 0.3, 2), rotPos(wz, 0, floorTop + height - 0.2), Color3.fromRGB(255, 245, 210), Enum.Material.Neon)
			local pl = Instance.new("PointLight"); pl.Range = 18; pl.Brightness = 0.9; pl.Color = Color3.fromRGB(255, 240, 200); pl.Parent = lightPart
		end
		-- tool wall on back-right
		mk("ToolWall", Vector3.new(width/4, 5, 0.5), rotPos(-halfD + 0.6, halfW - 6, floorTop + 3), Color3.fromRGB(70, 50, 40))
		-- tire stacks
		for _, sx in ipairs({ -halfW + 1.5, halfW - 1.5 }) do
			for stack = 0, 2 do
				local tire = mk("TireStack", Vector3.new(1.2, 0.4, 1.2), rotPos(-halfD + 1.5, sx, floorTop + 0.2 + stack * 0.4), Color3.fromRGB(24, 26, 32), Enum.Material.Rubber)
				tire.Shape = Enum.PartType.Cylinder
			end
		end
		-- single painted threshold stripe at the door (lot colour applied at claim time)
		mk("ThresholdStripe", Vector3.new(doorW + 2, 0.05, 0.6), rotPos(halfD - 0.3, 0, floorTop + 0.03), trimColor)
		-- driveway slab on the track side
		mk("Driveway", Vector3.new(12, 0.2, width * 0.6), rotPos(halfD + 6, 0, floorTop - 0.1), Color3.fromRGB(90, 95, 105))
		-- sign on front
		local sign = mk("GarageSign", Vector3.new(10, 2, 0.5), rotPos(halfD + 0.6, 0, floorTop + height - 1), Color3.fromRGB(17, 22, 42))
		local gui = Instance.new("SurfaceGui"); gui.Name = "SignGui"; gui.Face = Enum.NormalId.Front; gui.LightInfluence = 0; gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud; gui.PixelsPerStud = 50; gui.Parent = sign
		local label = Instance.new("TextLabel"); label.Name = "LotLabel"; label.BackgroundTransparency = 1; label.Size = UDim2.fromScale(1,1); label.Text = "GARAGE - LOT"; label.Font = Enum.Font.LuckiestGuy; label.TextColor3 = Color3.fromRGB(255, 212, 59); label.TextScaled = true; label.Parent = gui
		local st = Instance.new("UIStroke"); st.Color = Color3.fromRGB(12,16,30); st.Thickness = 2.5; st.Parent = label
		print(string.format("[Racing Tycoon] Garage rebuilt: %s interior %.0fx%.0fx%.0f, door %.0fx%.0f, roofY %.1f, station top %.1f, pad %.0fx%.0f", template.Name, width, depth, height, doorW, doorH, floorTop + height + 0.5, floorTop + 7, padSize.X, padSize.Z))
	end
	rebuildGarageTemplate(lotTemplateLeft, -1)
	rebuildGarageTemplate(lotTemplateRight, 1)

	buildStationInTemplate(lotTemplateLeft, -1)
	buildStationInTemplate(lotTemplateRight, 1)



	-- one animation per batch, and the animation theme per upgrade kind
	local IDLE1, IDLE2 = math.rad(8), math.rad(185)
	local WORK1, WORK2 = math.rad(58), math.rad(104)
	local BLUE_LIGHT = Color3.fromRGB(96, 196, 255)
	local YELLOW_LIGHT = Color3.fromRGB(255, 226, 120)
	local GREEN_LIGHT = Color3.fromRGB(60, 220, 100)
	local RED_LIGHT = Color3.fromRGB(255, 71, 87)
	local function lerp(a, b, t) return a + (b - a) * t end
	local function smooth01(v) v = math.clamp(v, 0, 1); return v * v * (3 - 2 * v) end

	local SPARK_BLUE = ColorSequence.new(Color3.fromRGB(200, 240, 255), Color3.fromRGB(36, 168, 255))
	local SPARK_YELLOW = ColorSequence.new(Color3.fromRGB(255, 246, 190), Color3.fromRGB(255, 190, 50))

	RunService.Heartbeat:Connect(function()
		local t = os.clock()
		local pulse = 0.5 + 0.5 * math.sin(t * 6)
		for player, state in pairs(states) do
			local lot = state.lot
			local refs = lot and TurboStations[lot]
			if refs and refs.model and refs.model.Parent and player:IsDescendantOf(Players) then
				local busyCar = state.padBusy
				local mode = "idle"
				local phase = 0
				local kind = nil
				if busyCar and busyCar.status == "upgrading" and busyCar.transition then
					mode = "upgrading"; phase = math.clamp(busyCar.transition.t or 0, 0, 1); kind = busyCar.upgradeKind
				elseif busyCar then
					mode = "busy"
				elseif (state.stationErrorUntil or 0) > t then
					mode = "error"
				end
				local theme = (kind == "speed") and BLUE_LIGHT or YELLOW_LIGHT
				-- lift rails rise while upgrading
				local railLift = 0
				if mode == "upgrading" then
					if phase < 0.13 then railLift = smooth01(phase / 0.13)
					elseif phase <= 0.86 then railLift = 1
					else railLift = 1 - smooth01((phase - 0.86) / 0.14) end
				end
				for _, item in ipairs(refs.rails) do
					item.part.CFrame = item.base + Vector3.new(0, 0.5 * railLift, 0)
				end
				-- robot arms swing in, wiggle with sparks, retract at the end
				local armK = 0
				if mode == "upgrading" then
					armK = smooth01(phase / 0.28) * (1 - smooth01((phase - 0.80) / 0.20))
				end
				local wiggle = (mode == "upgrading") and math.sin(t * 22) * math.rad(10) * armK or 0
				local a1 = lerp(IDLE1, WORK1, armK) + wiggle
				local a2 = lerp(IDLE2, WORK2, armK) + wiggle * 0.7
				local sparksOn = (mode == "upgrading") and phase > 0.06 and phase < 0.84
				for _, arm in ipairs(refs.arms) do
					updateArm(arm, a1, a2)
					arm.spark.Enabled = sparksOn
					arm.spark.Color = (kind == "speed") and SPARK_BLUE or SPARK_YELLOW
				end
				-- ring colour: base cyan, brightens with the theme, flashes near the end
				local ringColor, ringTransp = C.cyan, 0.05
				if mode == "upgrading" then
					local bright = smooth01((phase - 0.25) / 0.5)
					ringColor = C.cyan:Lerp(theme, bright); ringTransp = lerp(0.05, 0.0, bright)
					if phase >= 0.78 then
						ringColor = Color3.fromRGB(255, 255, 255); ringTransp = ((math.floor(t * 18) % 2) == 0) and 0 or 0.15
					end
				elseif mode == "error" then
					ringColor = RED_LIGHT; ringTransp = 0.25
				end
				for _, ring in ipairs(refs.ring) do ring.Color = ringColor; ring.Transparency = ringTransp end
				-- status light: green idle, blue busy, red error
				local lightColor = GREEN_LIGHT
				local text = "READY"
				local textColor = Color3.fromRGB(140, 255, 170)
				local screenColor = Color3.fromRGB(10, 30, 22)
				local brightness = 0.7
				if mode == "upgrading" then
					lightColor = BLUE_LIGHT; brightness = 1.1 + pulse * 0.7
					text = (phase >= 0.78) and "LEVEL UP!" or "UPGRADING"
					textColor = (phase >= 0.78) and Color3.fromRGB(255, 235, 120) or Color3.fromRGB(120, 205, 255)
					screenColor = Color3.fromRGB(10, 26, 54)
				elseif mode == "busy" then
					lightColor = BLUE_LIGHT; brightness = 0.9 + pulse * 0.5
					text = "BUSY"; textColor = Color3.fromRGB(120, 205, 255); screenColor = Color3.fromRGB(10, 26, 54)
				elseif mode == "error" then
					lightColor = RED_LIGHT; brightness = 0.6 + pulse * 1.4
					text = "ERROR"; textColor = Color3.fromRGB(255, 130, 140); screenColor = Color3.fromRGB(44, 12, 18)
				end
				if refs.light then refs.light.Color = lightColor end
				if refs.lightLight then refs.lightLight.Color = lightColor; refs.lightLight.Brightness = brightness end
				if refs.screenLabel then refs.screenLabel.Text = text; refs.screenLabel.TextColor3 = textColor end
				if refs.screen then refs.screen.Color = screenColor end
			end
		end
	end)
end

-- ================= TURBO ARCADE TRACK DECORATION (WHOLE LOOP) =================
-- Phase 4b: decorates the full lap route on the real track. Recolours every road
-- segment and corner pad to the Turbo Arcade asphalt, hides the old flat kerbs /
-- corner squares / dashes, then builds new red-white kerbs (mitered through the
-- bends), white edge lines, yellow centre dashes, lane arrows, grass verges,
-- flags, banners, grandstands, tyre barriers and trees along all waypoint
-- segments. New parts are anchored, CanCollide=false, CanTouch=false,
-- CanQuery=false. Route, waypoint and lap code is not touched.
local TurboDecor = { built = false, parts = 0 }
do
	local C = {
		asphalt = Color3.fromRGB(58, 63, 75), red = Color3.fromRGB(255, 71, 87), white = Color3.fromRGB(255, 255, 255),
		yellow = Color3.fromRGB(255, 212, 59), grass = Color3.fromRGB(92, 203, 95), grass2 = Color3.fromRGB(78, 184, 86),
		navy = Color3.fromRGB(24, 34, 65), blue = Color3.fromRGB(36, 168, 255), green = Color3.fromRGB(53, 212, 90), cyan = Color3.fromRGB(39, 232, 242),
		gray = Color3.fromRGB(124, 132, 156), dark = Color3.fromRGB(26, 26, 26), metal = Color3.fromRGB(52, 56, 66),
		rubber = Color3.fromRGB(24, 26, 32), brown = Color3.fromRGB(110, 74, 46),
	}
	local function mk(parent, name, size, cf, color, material, opts)
		opts = opts or {}
		local p = Instance.new("Part")
		p.Name = name; p.Anchored = true; p.Size = size; p.CFrame = cf; p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		p.CanCollide = opts.collide == true; p.CanTouch = false; p.CanQuery = opts.query == true
		p.CastShadow = opts.shadow == true
		p.TopSurface = Enum.SurfaceType.Smooth; p.BottomSurface = Enum.SurfaceType.Smooth
		if opts.shape then p.Shape = opts.shape end
		if opts.transparency then p.Transparency = opts.transparency end
		p.Parent = parent
		return p
	end
	local function ball(parent, name, diameter, pos, color, opts)
		opts = opts or {}; opts.shape = Enum.PartType.Ball
		return mk(parent, name, Vector3.new(diameter, diameter, diameter), CFrame.new(pos), color, opts.material or Enum.Material.SmoothPlastic, opts)
	end
	local function cyl(parent, name, thickness, diameter, cf, color, opts)
		opts = opts or {}; opts.shape = Enum.PartType.Cylinder
		return mk(parent, name, Vector3.new(thickness, diameter, diameter), cf, color, opts.material or Enum.Material.SmoothPlastic, opts)
	end

	local function buildTrackDecor()
		if world:GetAttribute("TurboTrackDecorBuilt") then return end
		world:SetAttribute("TurboTrackDecorBuilt", true)
		local n = TRACK_POINT_COUNT
		if n < 8 then return end
		local function wp(i) return trackPoints[((i - 1) % n) + 1] end
		local roadTop, groundTop, half = nil, nil, 0
		local asphaltParts, hideParts, blockers = {}, {}, {}
		for _, d in ipairs(world:GetChildren()) do
			if d:IsA("BasePart") and (d.Name == "WestWalkway" or d.Name == "EastWalkway" or d.Name == "HubWalkNorth" or d.Name == "HubWalkSouth" or d.Name == "Forecourt") then
				blockers[#blockers + 1] = d
			end
		end
		for _, d in ipairs(world:GetDescendants()) do
			if d:IsA("BasePart") then
				local nm = d.Name
				if nm == "RoadSegment" or nm == "CornerPad" then
					asphaltParts[#asphaltParts + 1] = d
				elseif nm == "Curb" or nm == "CurbCorner" or nm == "Dash" then
					hideParts[#hideParts + 1] = d
				elseif nm == "Ground" then
					local topY = d.Position.Y + d.Size.Y / 2
					if not groundTop or topY > groundTop then groundTop = topY end
				end
				if nm == "RoadSegment" then
					local topY = d.Position.Y + d.Size.Y / 2
					if not roadTop or topY > roadTop then roadTop = topY end
					half = math.max(half, math.min(d.Size.X, d.Size.Z) / 2)
				end
			end
		end
		if not roadTop then roadTop = 0.3 end
		if not groundTop then groundTop = 0 end
		if half < 4 then half = 7 end
		if half > 12 then half = 12 end

		for _, d in ipairs(asphaltParts) do pcall(function() d.Color = C.asphalt end) end
		for _, d in ipairs(hideParts) do pcall(function() d.Transparency = 1; d.CanCollide = false; d.CanTouch = false; d.CanQuery = false; d.CastShadow = false end) end

		local deco = Instance.new("Model"); deco.Name = "TurboArcadeTrack"; deco.Parent = world

		local function insideRect(part, p, margin)
			local rel = part.CFrame:PointToObjectSpace(p)
			return math.abs(rel.X) <= part.Size.X / 2 + margin and math.abs(rel.Z) <= part.Size.Z / 2 + margin
		end
		local function blockedAt(p, margin)
			for _, b in ipairs(blockers) do
				if insideRect(b, p, margin or 0.6) then return true end
			end
			return false
		end
		local lotCenters, mergePoints = {}, {}
		for _, lot in ipairs(lots) do
			local cx, cz = lot:GetAttribute("CenterX") or 0, lot:GetAttribute("CenterZ") or 0
			local mx, mz = lot:GetAttribute("MergeX") or cx, lot:GetAttribute("MergeZ") or cz
			lotCenters[#lotCenters + 1] = Vector3.new(cx, 0, cz)
			mergePoints[#mergePoints + 1] = Vector3.new(mx, 0, mz)
		end
		local finishPos = finishPlane and finishPlane.Position or Vector3.new(0, 0, 0)
		local finishFlat = Vector3.new(finishPos.X, 0, finishPos.Z)
		local finishList = { finishFlat }
		local function nearPoint(list, p, radius)
			for _, q in ipairs(list) do
				local dx, dz = p.X - q.X, p.Z - q.Z
				if dx * dx + dz * dz < radius * radius then return true end
			end
			return false
		end

		-- loop centroid, flat segments and waypoint turn angles
		local cx0, cz0 = 0, 0
		for i = 1, n do local p = wp(i); cx0 = cx0 + p.X; cz0 = cz0 + p.Z end
		cx0 = cx0 / n; cz0 = cz0 / n
		local turnAngle = {}
		for i = 1, n do
			local prev, cur, nxt = wp(i - 1), wp(i), wp(i + 1)
			local d1 = Vector3.new(cur.X - prev.X, 0, cur.Z - prev.Z)
			local d2 = Vector3.new(nxt.X - cur.X, 0, nxt.Z - cur.Z)
			local ang = 0
			if d1.Magnitude > 0.5 and d2.Magnitude > 0.5 then ang = math.acos(math.clamp(d1.Unit:Dot(d2.Unit), -1, 1)) end
			turnAngle[i] = ang
		end
		-- smooth waypoint tangent and its right normal (for mitered kerbs through bends)
		local wpTan, wpNorm = {}, {}
		for i = 1, n do
			local prev, cur, nxt = wp(i - 1), wp(i), wp(i + 1)
			local d1 = Vector3.new(cur.X - prev.X, 0, cur.Z - prev.Z)
			local d2 = Vector3.new(nxt.X - cur.X, 0, nxt.Z - cur.Z)
			local sum = Vector3.new(0, 0, 0)
			if d1.Magnitude > 0.1 then sum = sum + d1.Unit end
			if d2.Magnitude > 0.1 then sum = sum + d2.Unit end
			local t = (sum.Magnitude > 0.05) and sum.Unit or ((d2.Magnitude > 0.1) and d2.Unit or Vector3.new(1, 0, 0))
			wpTan[i] = t
			wpNorm[i] = Vector3.new(-t.Z, 0, t.X)
		end
		local segs = {}
		for i = 1, n do
			local a, b = wp(i), wp(i + 1)
			local flat = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
			local len = flat.Magnitude
			if len > 0.5 then
				local t = flat.Unit
				local r = Vector3.new(-t.Z, 0, t.X)
				local mid = Vector3.new((a.X + b.X) / 2, 0, (a.Z + b.Z) / 2)
				local outSign = ((mid.X - cx0) * r.X + (mid.Z - cz0) * r.Z) >= 0 and 1 or -1
				segs[i] = { i = i, a = a, b = b, len = len, t = t, r = r, mid = mid, outSign = outSign }
			end
		end

		local counts = { curb = 0, edge = 0, dash = 0, arrow = 0, grass = 0, flag = 0, banner = 0, stand = 0, tire = 0, tree = 0 }

		-- 1) road paint and verges on every segment
		local curbToggle = { [-1] = 0, [1] = 0 }
		for i = 1, n do
			local sg = segs[i]
			if sg then
				local n1 = ((i - 1) % n) + 1
				local n2 = (i % n) + 1
				local function at(along, lat, y) return Vector3.new(sg.a.X + sg.t.X * along + sg.r.X * lat, y, sg.a.Z + sg.t.Z * along + sg.r.Z * lat) end
				local function cf(along, lat, y) local p = at(along, lat, y); return CFrame.lookAt(p, p + sg.t) end
				local bendy = (turnAngle[i] > math.rad(6)) or (turnAngle[n2] > math.rad(6))
				-- kerbs: mitered at both waypoints, two red/white blocks per segment side
				for _, s in ipairs({ -1, 1 }) do
					-- corner points at both ends use the waypoint normal, so bends stay continuous
					local sign1 = (wpNorm[n1]:Dot(sg.r) >= 0) and 1 or -1
					local sign2 = (wpNorm[n2]:Dot(sg.r) >= 0) and 1 or -1
					local lat = s * (half + 0.5)
					local A = Vector3.new(sg.a.X + wpNorm[n1].X * sign1 * lat, roadTop + 0.1, sg.a.Z + wpNorm[n1].Z * sign1 * lat)
					local Cc = Vector3.new(sg.b.X + wpNorm[n2].X * sign2 * lat, roadTop + 0.1, sg.b.Z + wpNorm[n2].Z * sign2 * lat)
					local B = at(sg.len / 2, lat, roadTop + 0.1)
					for blk = 1, 2 do
						local p0 = (blk == 1) and A or B
						local p1 = (blk == 1) and B or Cc
						local mid = (p0 + p1) / 2
						local flatLen = Vector3.new(p1.X - p0.X, 0, p1.Z - p0.Z).Magnitude
						if flatLen > 0.4 and not blockedAt(mid, 0.7) and not nearPoint(mergePoints, mid, 8.5) then
							local dir = Vector3.new(p1.X - p0.X, 0, p1.Z - p0.Z)
							if dir.Magnitude > 0.05 then dir = dir.Unit else dir = sg.t end
							curbToggle[s] = curbToggle[s] + 1
							local col = ((curbToggle[s] % 2) == 0) and C.red or C.white
							mk(deco, "TurboCurb", Vector3.new(1.0, 0.22, math.max(0.5, flatLen - 0.06)), CFrame.lookAt(mid, mid + dir), col, nil, {})
							counts.curb = counts.curb + 1
						end
					end
				end
				-- white edge lines
				for _, s in ipairs({ -1, 1 }) do
					local p = at(sg.len / 2, s * (half - 0.45), roadTop + 0.03)
					if not blockedAt(p, 0.3) and not nearPoint(mergePoints, p, 8.5) then
						mk(deco, "TurboEdgeLine", Vector3.new(0.22, 0.02, sg.len + 0.05), cf(sg.len / 2, s * (half - 0.45), roadTop + 0.03), C.white, nil, {})
						counts.edge = counts.edge + 1
					end
				end
				-- yellow centre dashes
				local dp = at(sg.len / 2, 0, roadTop + 0.034)
				if not nearPoint(mergePoints, dp, 8) and not nearPoint(finishList, dp, 9) then
					mk(deco, "TurboDash", Vector3.new(0.32, 0.02, 2.1), cf(sg.len / 2, 0, roadTop + 0.034), C.yellow, nil, {})
					counts.dash = counts.dash + 1
				end
				-- grass verges (textured grass material, two tones so they do not look flat)
				local grassCol = ((i % 2) == 0) and C.grass or C.grass2
				local outerP = at(sg.len / 2, sg.outSign * (half + 5.4), groundTop + 0.06)
				if not blockedAt(outerP, 0.5) then
					local glen = sg.len + (bendy and 0.95 or 0.25)
					mk(deco, "TurboGrass", Vector3.new(8.0, 0.2, glen), cf(sg.len / 2, sg.outSign * (half + 5.4), groundTop + 0.07), grassCol, Enum.Material.Grass, {})
					counts.grass = counts.grass + 1
				end
				local straightZ = math.abs(sg.t.Z) > 0.9
				local inLat = straightZ and (half + 4.0) or (half + 5.4)
				local inWide = straightZ and 7.2 or 8.0
				local innerP = at(sg.len / 2, -sg.outSign * inLat, groundTop + 0.06)
				if not blockedAt(innerP, 0.4) and not nearPoint(lotCenters, innerP, 44) and not nearPoint(mergePoints, innerP, 9) then
					local glen = sg.len + (bendy and 0.95 or 0.25)
					mk(deco, "TurboGrass", Vector3.new(inWide, 0.2, glen), cf(sg.len / 2, -sg.outSign * inLat, groundTop + 0.07), grassCol, Enum.Material.Grass, {})
					counts.grass = counts.grass + 1
				end
			end
			if i % 24 == 0 then task.wait() end
		end

		-- 2) lane arrows on straights (two lanes, every 10th segment)
		for i = 1, n do
			local sg = segs[i]
			if sg and (i % 10 == 4) and turnAngle[i] < math.rad(3) and turnAngle[(i % n) + 1] < math.rad(3) then
				for _, lat in ipairs({ 3.6, -3.6 }) do
					local along = sg.len / 2
					local p0 = Vector3.new(sg.a.X + sg.t.X * along + sg.r.X * lat, 0, sg.a.Z + sg.t.Z * along + sg.r.Z * lat)
					if not nearPoint(mergePoints, p0, 14) and not nearPoint(finishList, p0, 14) and not blockedAt(p0, 0.5) then
						local function piece(dAlong, dLat, len, rot)
							local q = Vector3.new(sg.a.X + sg.t.X * (along + dAlong) + sg.r.X * (lat + dLat), roadTop + 0.036, sg.a.Z + sg.t.Z * (along + dAlong) + sg.r.Z * (lat + dLat))
							mk(deco, "TurboArrow", Vector3.new(0.26, 0.02, len), CFrame.lookAt(q, q + sg.t) * CFrame.Angles(0, rot, 0), C.white, nil, {})
							counts.arrow = counts.arrow + 1
						end
						piece(0, 0, 1.7, 0)
						piece(1.15, 0.55, 1.25, math.rad(38))
						piece(1.15, -0.55, 1.25, math.rad(-38))
					end
				end
			end
		end

		-- 3) grandstands on the outside of the loop
		local taken = {}
		local function freeSpot(p, radius)
			for _, q in ipairs(taken) do
				local dx, dz = p.X - q.X, p.Z - q.Z
				if dx * dx + dz * dz < radius * radius then return false end
			end
			if blockedAt(p, 1.0) then return false end
			if nearPoint(mergePoints, p, 12) then return false end
			if nearPoint(lotCenters, p, 40) then return false end
			if nearPoint(finishList, p, 16) then return false end
			return true
		end
		local function buildStand(sg, along)
			local baseLat = half + 9.0
			local ax = sg.a.X + sg.t.X * along + sg.r.X * sg.outSign * baseLat
			local az = sg.a.Z + sg.t.Z * along + sg.r.Z * sg.outSign * baseLat
			local function gcf(dLat, y, dAlong)
				local p = Vector3.new(ax + sg.r.X * dLat + sg.t.X * dAlong, y, az + sg.r.Z * dLat + sg.t.Z * dAlong)
				return CFrame.lookAt(p, p + sg.t)
			end
			local stand = Instance.new("Model"); stand.Name = "TurboGrandstand"; stand.Parent = deco
			local baseY = groundTop
			local seatColors = { C.yellow, C.blue, C.red }
			for step = 0, 2 do
				local hgt = 0.55 * (step + 1)
				local dLat = sg.outSign * step * 1.5
				mk(stand, "TurboStandStep", Vector3.new(1.5, hgt, 9.0), gcf(dLat, baseY + hgt / 2, 0), C.navy, nil, {})
				mk(stand, "TurboStandSeat", Vector3.new(1.3, 0.12, 8.8), gcf(dLat - sg.outSign * 0.05, baseY + hgt + 0.06, 0), seatColors[step + 1], nil, {})
				counts.stand = counts.stand + 2
			end
			mk(stand, "TurboStandRoof", Vector3.new(5.4, 0.22, 9.8), gcf(sg.outSign * 1.6, baseY + 5.5, 0), C.navy, nil, {})
			mk(stand, "TurboStandRoofStripe", Vector3.new(1.0, 0.24, 9.82), gcf(sg.outSign * 1.6, baseY + 5.52, 0), C.yellow, nil, {})
			for _, aSign in ipairs({ -1, 1 }) do
				mk(stand, "TurboStandPost", Vector3.new(0.3, 5.5, 0.3), gcf(sg.outSign * 3.7, baseY + 2.75, aSign * 4.3), C.navy, nil, {})
			end
			counts.stand = counts.stand + 4
			taken[#taken + 1] = Vector3.new(ax, 0, az)
			taken[#taken + 1] = Vector3.new(ax + sg.t.X * 5.2, 0, az + sg.t.Z * 5.2)
			taken[#taken + 1] = Vector3.new(ax - sg.t.X * 5.2, 0, az - sg.t.Z * 5.2)
		end
		local standTargets = {
			{ x = -72, z = 128 }, { x = 72, z = 128 },
			{ x = -72, z = -128 }, { x = 72, z = -128 },
			{ x = 197, z = 45 }, { x = -197, z = -45 },
		}
		for _, target in ipairs(standTargets) do
			local bestSg, bestAlong, bestD = nil, 0, math.huge
			local tv = Vector3.new(target.x, 0, target.z)
			for i = 1, n do
				local sg = segs[i]
				if sg then
					local rel = Vector3.new(tv.X - sg.a.X, 0, tv.Z - sg.a.Z)
					local along = math.clamp(rel:Dot(sg.t), 0, sg.len)
					local closest = Vector3.new(sg.a.X + sg.t.X * along, 0, sg.a.Z + sg.t.Z * along)
					local d = (tv - closest).Magnitude
					if d < bestD then bestD = d; bestSg = sg; bestAlong = along end
				end
			end
			if bestSg and bestD < 10 then buildStand(bestSg, bestAlong) end
		end

		-- 4) tyre barriers on the outside of every bend
		local bendPoints = {}
		for i = 1, n do
			local cur, nxt = wp(i), wp(i + 1)
			if turnAngle[i] > math.rad(8) then
				local t = wpTan[i]; local r = wpNorm[i]
				local outSign = ((cur.X - cx0) * r.X + (cur.Z - cz0) * r.Z) >= 0 and 1 or -1
				bendPoints[#bendPoints + 1] = { pos = Vector3.new(cur.X, 0, cur.Z), t = t, r = r, outSign = outSign }
			end
		end
		for _, bp in ipairs(bendPoints) do
			local px = bp.pos.X + bp.r.X * bp.outSign * (half + 2.0)
			local pz = bp.pos.Z + bp.r.Z * bp.outSign * (half + 2.0)
			if not blockedAt(Vector3.new(px, 0, pz), 0.5) and not nearPoint(mergePoints, Vector3.new(px, 0, pz), 8) then
				for stack = 0, 1 do
					local yy = groundTop + 0.69 + stack * 0.78
					local off = stack * 0.15
					local cxT = px + bp.t.X * off; local czT = pz + bp.t.Z * off
					local cfT = CFrame.lookAt(Vector3.new(cxT, yy, czT), Vector3.new(cxT, yy, czT) + bp.t) * CFrame.Angles(0, math.rad(90), 0)
					cyl(deco, "TurboTire", 0.72, 1.02, cfT, C.rubber, { material = Enum.Material.Rubber })
					counts.tire = counts.tire + 1
				end
				taken[#taken + 1] = Vector3.new(px, 0, pz)
			end
		end

		-- 5) flags around the outside of the loop
		local flagColors = { C.yellow, C.red, C.blue }
		local flagIndex = 0
		for i = 1, n do
			local sg = segs[i]
			if sg and (i % 3 == 0) then
				local along = sg.len * 0.55
				local lat = sg.outSign * (half + 2.6)
				local p = Vector3.new(sg.a.X + sg.t.X * along + sg.r.X * lat, 0, sg.a.Z + sg.t.Z * along + sg.r.Z * lat)
				if freeSpot(p, 6.5) then
					flagIndex = flagIndex + 1
					local col = flagColors[((flagIndex - 1) % #flagColors) + 1]
					mk(deco, "TurboFlagPole", Vector3.new(0.14, 4.8, 0.14), CFrame.new(p.X, groundTop + 2.4, p.Z), C.gray, nil, {})
					local pTop = Vector3.new(p.X + sg.t.X * 0.72, groundTop + 4.35, p.Z + sg.t.Z * 0.72)
					mk(deco, "TurboFlagCloth", Vector3.new(0.06, 0.7, 1.3), CFrame.lookAt(pTop, pTop + sg.t), col, nil, {})
					counts.flag = counts.flag + 2
					taken[#taken + 1] = p
				end
			end
		end

		-- 6) vertical banners around the outside of the loop
		local bannerColors = { C.yellow, C.blue, C.red }
		local bannerIndex = 0
		for i = 1, n do
			local sg = segs[i]
			if sg and (i % 8 == 5) then
				local along = sg.len * 0.55
				local lat = sg.outSign * (half + 3.4)
				local p = Vector3.new(sg.a.X + sg.t.X * along + sg.r.X * lat, 0, sg.a.Z + sg.t.Z * along + sg.r.Z * lat)
				if freeSpot(p, 6.5) then
					bannerIndex = bannerIndex + 1
					local col = bannerColors[((bannerIndex - 1) % #bannerColors) + 1]
					mk(deco, "TurboBannerPole", Vector3.new(0.18, 5.6, 0.18), CFrame.new(p.X, groundTop + 2.8, p.Z), C.gray, nil, {})
					local c1 = Vector3.new(p.X + sg.t.X * 0.52, groundTop + 4.25, p.Z + sg.t.Z * 0.52)
					mk(deco, "TurboBannerCloth", Vector3.new(0.08, 2.0, 0.95), CFrame.lookAt(c1, c1 + sg.t), C.navy, nil, {})
					mk(deco, "TurboBannerStripe", Vector3.new(0.10, 0.34, 0.97), CFrame.lookAt(c1, c1 + sg.t), col, nil, {})
					mk(deco, "TurboBannerTop", Vector3.new(0.10, 0.16, 0.97), CFrame.lookAt(c1 + Vector3.new(0, 0.92, 0), c1 + Vector3.new(0, 0.92, 0) + sg.t), C.white, nil, {})
					counts.banner = counts.banner + 4
					taken[#taken + 1] = p
				end
			end
		end

		-- 7) trees around the outside of the loop
		local function buildTree(px, pz)
			mk(deco, "TurboTreeTrunk", Vector3.new(0.7, 3.4, 0.7), CFrame.new(px, groundTop + 1.7, pz), C.brown, Enum.Material.Wood, {})
			ball(deco, "TurboTreeLeaf", 3.4, Vector3.new(px, groundTop + 4.3, pz), Color3.fromRGB(76, 186, 82), { material = Enum.Material.Grass })
			ball(deco, "TurboTreeLeaf", 2.6, Vector3.new(px + 0.9, groundTop + 5.0, pz + 0.4), Color3.fromRGB(92, 203, 95), { material = Enum.Material.Grass })
			ball(deco, "TurboTreeLeaf", 2.4, Vector3.new(px - 0.9, groundTop + 4.6, pz - 0.5), Color3.fromRGB(60, 170, 70), { material = Enum.Material.Grass })
			counts.tree = counts.tree + 4
		end
		for bi = 1, #bendPoints, 3 do
			local bp = bendPoints[bi]
			local px = bp.pos.X + bp.r.X * bp.outSign * (half + 8.4)
			local pz = bp.pos.Z + bp.r.Z * bp.outSign * (half + 8.4)
			local p = Vector3.new(px, 0, pz)
			if freeSpot(p, 5.5) then buildTree(px, pz); taken[#taken + 1] = p end
		end
		for i = 1, n do
			local sg = segs[i]
			if sg and (i % 13 == 7) then
				local along = sg.len * 0.5
				local lat = sg.outSign * (half + 7.0)
				local p = Vector3.new(sg.a.X + sg.t.X * along + sg.r.X * lat, 0, sg.a.Z + sg.t.Z * along + sg.r.Z * lat)
				if freeSpot(p, 5.5) then buildTree(p.X, p.Z); taken[#taken + 1] = p end
			end
		end

		-- 8) optional camera views (used by test tools; the real HUD does not use them)
		workspace:SetAttribute("TurboLoopCam", Vector3.new(-96, 112, -136))
		workspace:SetAttribute("TurboLoopLook", Vector3.new(0, 0, 0))
		workspace:SetAttribute("TurboLotsCam", Vector3.new(158, 20, -112))
		workspace:SetAttribute("TurboLotsLook", Vector3.new(197, 1.5, -80))
		workspace:SetAttribute("TurboStartCam", Vector3.new(46, 15, 98))
		workspace:SetAttribute("TurboStartLook", Vector3.new(0, 3.5, 128))
		workspace:SetAttribute("TurboStraightCam", Vector3.new(-58, 17, -169))
		workspace:SetAttribute("TurboStraightLook", Vector3.new(-72, 2.5, -128))
		local bend = bendPoints[math.max(1, math.floor(#bendPoints / 2) + 1)]
		if bend then
			workspace:SetAttribute("TurboCornerCam", Vector3.new(bend.pos.X + bend.r.X * bend.outSign * (half + 15), roadTop + 11.0, bend.pos.Z + bend.r.Z * bend.outSign * (half + 15)))
			workspace:SetAttribute("TurboCornerLook", Vector3.new(bend.pos.X, roadTop + 1.0, bend.pos.Z))
		end

		local total = 0
		for _, v in pairs(counts) do total = total + v end
		TurboDecor.parts = total; TurboDecor.built = true
		print(string.format("[Racing Tycoon] Turbo Arcade track decoration built: %d new parts (curbs %d, edge %d, dash %d, arrow %d, grass %d, flag %d, banner %d, stand %d, tire %d, tree %d); recoloured %d road/corner pads; hid %d old curbs/corners/dashes; waypoints %d", total, counts.curb, counts.edge, counts.dash, counts.arrow, counts.grass, counts.flag, counts.banner, counts.stand, counts.tire, counts.tree, #asphaltParts, #hideParts, n))
	end

	task.spawn(function()
		task.wait(0.6)
		local ok, err = pcall(buildTrackDecor)
		if not ok then warn("[Racing Tycoon] track decoration build failed: " .. tostring(err)) end
	end)
end

-- Phase 4f: fix DEALERSHIP sign readability (move up, scale, recolor).
task.spawn(function()
	task.wait(2)
	local world = Workspace:FindFirstChild("RacingTycoonWorld")
	if not world then return end
	local signParts = {}
	for _, desc in ipairs(world:GetDescendants()) do
		if desc:IsA("TextLabel") then
			local txt = tostring(desc.Text or "")
			if txt:upper():find("DEALERSHIP") then
				desc.TextScaled = true
				local gui = desc.Parent
				if gui and gui:IsA("SurfaceGui") then
					local part = gui.Parent
					if part and part:IsA("BasePart") then
						part.CFrame = part.CFrame + Vector3.new(0, 6, 0)
						part.Size = Vector3.new(math.max(part.Size.X, 12), math.max(part.Size.Y, 2), part.Size.Z)
						signParts[#signParts+1] = part
					end
				end
			end
		end
	end
	-- keep only the first sign; delete others and their supports
	for i = 2, #signParts do
		local p = signParts[i]
		if p and p.Parent then
			-- delete nearby support parts
			for _, d in ipairs(world:GetDescendants()) do
				if d:IsA("BasePart") and d ~= p and (d.Position - p.Position).Magnitude < 6 and (d.Name:lower():find("support") or d.Name:lower():find("column") or d.Name:lower():find("post")) then
					pcall(function() d:Destroy() end)
				end
			end
			pcall(function() p:Destroy() end)
		end
	end
end)
