# Builds v5/new/server.luau from the v4 server by replacing marked line ranges.
import io, os

BASE = os.path.dirname(os.path.abspath(__file__))
SRC = os.path.join(BASE, "scripts", "chunk1173_RacingTycoonShared.luau")
OUT = os.path.join(BASE, "new", "server.luau")

def find_line(lines, prefix, start=0):
    for i in range(start, len(lines)):
        if lines[i].startswith(prefix):
            return i
    raise SystemExit("marker not found: " + prefix)

NEW_DEFAULTS = r'''
local function todayNumber() return math.floor(os.time() / 86400) end
local function newDefaultData()
	return { version = Shared.VERSION, cash = Shared.STARTING_CASH, cars = { { id = "c1", tier = 1, level = 1, speed = Shared.TIERS[1].speed, income = Shared.TIERS[1].income, laps = 0, totalEarned = 0, upgradeSpent = 0 } }, lotClaim = 0, pityEpic = 0, pityLegendary = 0, lastLogout = 0, nextCarId = 2, buys = 0, rebirths = 0, lastDailyDay = 0, dailyStreak = 0, questDay = todayNumber(), questProgress = { laps = 0, buys = 0, earn = 0 }, questClaimed = {}, discovered = { [1] = true }, tutorialStep = 0 }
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
				table.insert(data.cars, { id = id, tier = tier, level = level, speed = Shared.safeNumber(rec.speed, def.speed, 1, 1e9), income = Shared.safeNumber(rec.income, def.income, 1, 1e9), laps = math.max(0, math.floor(Shared.safeNumber(rec.laps, 0, 0, 1e15))), totalEarned = Shared.round2(Shared.safeNumber(rec.totalEarned, 0, 0, Shared.MAX_CASH)), upgradeSpent = spent })
				data.discovered[tier] = true
			end
		end
	end
	if #data.cars == 0 then
		local starter = Shared.TIERS[1]
		table.insert(data.cars, { id = "c1", tier = 1, level = 1, speed = starter.speed, income = starter.income, laps = 0, totalEarned = 0, upgradeSpent = 0 })
	end
	while #data.cars > Shared.MAX_CARS do table.remove(data.cars) end
	local maxId = 1
	for _, rec in ipairs(data.cars) do local n = tonumber(tostring(rec.id):match("%d+")) or 0; if n > maxId then maxId = n end end
	if data.nextCarId <= maxId then data.nextCarId = maxId + 1 end
	return data
end
'''

NEW_SERIALIZE = r'''
local function serializeState(state)
	local data
	local function safeCash(value)
		return Shared.round2(Shared.safeNumber(value, 0, 0, Shared.MAX_CASH))
	end
	local function carList(list)
		local cars = {}
		for _, car in ipairs(list or {}) do
			table.insert(cars, { id = car.id, tier = car.tier, level = car.level, speed = car.speed, income = car.income, laps = car.laps or 0, totalEarned = car.totalEarned or 0, upgradeSpent = Shared.round2(car.upgradeSpent or 0) })
		end
		return cars
	end
	local function common(source)
		local discovered = {}
		for i = 1, #Shared.TIERS do if state.discovered and state.discovered[i] then discovered[i] = true end end
		local claimed = {}
		for id, value in pairs(state.questClaimed or {}) do if value then claimed[id] = true end end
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
'''

NEW_MONITOR = r'''
local function updateMonitorBoard(state)
	local lot = state.lot
	local interior = lot and lot:FindFirstChild("Interior")
	local gui = interior and interior:FindFirstChild("MonitorBoardGui", true)
	local label = gui and gui:FindFirstChild("TextLabel")
	if not label then return end
	local mult = state.incomeMult or 1
	local active, speedSum, laps, totalEarned, incomePerSec = 0, 0, 0, 0, 0
	for _, car in ipairs(state.cars) do
		laps = laps + (car.laps or 0); totalEarned = totalEarned + (car.totalEarned or 0)
		if car.status == "active" or car.status == "launching" then
			active = active + 1; speedSum = speedSum + car.speed; incomePerSec = incomePerSec + Shared.carIncomePerSec(car, TRACK_LENGTH, mult)
		end
	end
	label.Text = string.format("DRIVERS - LOT %d\nActive: %d / %d cars\nSpeed: %.0f studs/s\nLaps: %d\nIncome: %s/sec\nEarned: %s\nRebirth x%.2f  |  Hold E to manage", state.lotIndex or 0, active, #state.cars, speedSum, laps, Shared.money(Shared.round2(incomePerSec)), Shared.money(Shared.round2(totalEarned)), mult)
end
'''

NEW_ATTRS = r'''
local function updatePlayerAttributes(state)
	local player = state.player
	local mult = state.incomeMult or 1
	local active, laps, totalEarned, incomePerSec = 0, 0, 0, 0
	for _, car in ipairs(state.cars) do
		laps = laps + (car.laps or 0); totalEarned = totalEarned + (car.totalEarned or 0)
		if car.status == "active" or car.status == "launching" then
			active = active + 1; incomePerSec = incomePerSec + Shared.carIncomePerSec(car, TRACK_LENGTH, mult)
		end
	end
	state.activeCarCount = active; state.incomePerSec = Shared.round2(incomePerSec); state.lapsTotal = laps; state.totalEarned = totalEarned
	player:SetAttribute("Cash", Shared.round2(state.cash)); player:SetAttribute("IncomePerSec", state.incomePerSec); player:SetAttribute("ActiveCars", active); player:SetAttribute("OwnedCars", #state.cars); player:SetAttribute("Laps", laps); player:SetAttribute("Claimed", state.inLot); player:SetAttribute("LotIndex", state.lotIndex or 0); player:SetAttribute("LastNotice", tostring(state.notice or "")); player:SetAttribute("StorageMode", state.storage or "session")
	player:SetAttribute("Rebirths", state.rebirths or 0); player:SetAttribute("IncomeMultiplier", mult); player:SetAttribute("CarPrice", Shared.carPrice(state.buys or 0))
	player:SetAttribute("PlayerHasLot", state.playerHasLot == true); player:SetAttribute("HasGarage", hasValidGarage(state))
	updateMonitorBoard(state)
end
'''

NEW_SNAPSHOT = r'''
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
	local mult = state.incomeMult or 1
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
		buys = state.buys or 0, maxCars = Shared.MAX_CARS, rebirths = rebirths, rebirthMultiplier = Shared.incomeMultiplier(rebirths), rebirthCost = Shared.rebirthCost(rebirths), canRebirth = state.inLot == true and canRebirthNow(state) or false,
		dailyStreak = state.dailyStreak or 0, dailyAvailable = canClaimDaily, dailyReward = dailyReward, quests = questSnapshot(state), leaderboard = buildLeaderboard(), collection = collectionSnapshot(state),
		tutorialStep = state.tutorialStep or 99, tutorialText = Shared.tutorialText(state.tutorialStep or 99), offlineReward = state.offlineReward, storage = state.storage or "session",
	}
end
'''

NEW_RUNTIME = r'''
local function createCarRuntime(state, record, delay)
	if not hasValidGarage(state) then return nil end
	local tierDef = Shared.TIERS[record.tier or 1] or Shared.TIERS[1]
	local car = { id = record.id, tier = record.tier or 1, level = record.level or 1, speed = record.speed or tierDef.speed, income = record.income or tierDef.income, laps = record.laps or 0, totalEarned = record.totalEarned or 0, upgradeSpent = record.upgradeSpent or 0, upgradeQueue = {}, pendingUpgradeCost = 0, recallQueued = false, status = "launching", waypointIndex = 1, offset = 0, laneOffset = 0, pendingUpgrade = nil }
	buildCarModel(state, car); playLaunchTransition(state, car, delay or 0); table.insert(state.cars, car); return car
end
'''

NEW_ADVANCE = r'''
local function advanceCar(car, dt, state)
	if car.status == "launching" then
		local tr = car.transition; tr.t = tr.t + dt / tr.duration
		if tr.t < 0 then setCarCF(car, tr.startCF); return 0 end
		if tr.t >= 1 then
			car.status = "active"; car.waypointIndex = tr.startIndex; car.offset = 0; car.transition = nil
			if state and state.padBusy == car then state.padBusy = nil end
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
		local tr = car.transition; tr.t = tr.t + dt / tr.duration; local p = math.max(0, math.min(1, tr.t)); local lift = 0.3 * math.sin(math.pi * p); local spin = p * math.pi * 4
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
'''

NEW_BEGIN_UPGRADE = r'''
beginUpgrade = function(state, car, kind)
	if not state or not state.inLot or not car then return end
	if type(car.upgradeQueue) == "table" and #car.upgradeQueue > 0 then
		kind = table.remove(car.upgradeQueue, 1)
	end
	if kind ~= "speed" and kind ~= "income" then return end
	local cost = Shared.upgradeCostFor(car, kind)
	car.pendingUpgradeCost = math.max(0, (car.pendingUpgradeCost or 0) - cost)
	car.upgradeSpent = math.max(0, (car.upgradeSpent or 0) + cost)
	if kind == "speed" then car.speed = Shared.carUpgradeSpeed(car) else car.income = Shared.carUpgradeIncome(car) end
	car.level = (car.level or 1) + 1; car.status = "upgrading"
	car.pendingUpgrade = nil
	if state.tutorialStep == 3 then state.tutorialStep = 99 end
	if car.model then car.model:SetAttribute("Speed", car.speed); car.model:SetAttribute("Income", car.income); car.model:SetAttribute("Level", car.level) end
	local padCF, padPos = getPadCF(state.lot); car.transition = { t = 0, duration = 1.15, padCF = padCF, padPos = padPos }
	if car.upgradeHighlight then car.upgradeHighlight.Enabled = true end
	setCarCF(car, padCF)
	fxEvent:FireClient(state.player, { type = "upgrade", kind = kind, level = car.level, tier = car.tier, carId = car.id, position = padPos + Vector3.new(0, 4.5, 0) })
	state.notice = string.format("%s car upgraded to level %d!", kind == "speed" and "Speed" or "Income", car.level)
	publishState(state, state.notice); syncSoon(state, 2.05)
	print(string.format("[Racing Tycoon] %s upgraded %s (%s) to level %d: speed %.1f, income %d, queued %d", state.player.Name, tostring(car.id), kind, car.level, car.speed, car.income, #car.upgradeQueue))
end
'''

NEW_START = r'''
local function applyDataToState(state, data)
	data = data or newDefaultData()
	state.cash = data.cash or Shared.STARTING_CASH; state.nextCarId = data.nextCarId or 2
	state.pityEpic = data.pityEpic or 0; state.pityLegendary = data.pityLegendary or 0; state.lotClaim = data.lotClaim or 0
	state.buys = data.buys or 0; state.rebirths = data.rebirths or 0
	state.incomeMult = Shared.incomeMultiplier(state.rebirths)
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
	local state = { player = player, inLot = false, claiming = false, removing = false, lot = nil, lotIndex = 0, cars = {}, cash = Shared.STARTING_CASH, nextCarId = 2, pityEpic = 0, pityLegendary = 0, storage = "session", notice = "Walk into a free lot and hold E to claim it!", activeCarCount = 0, incomePerSec = 0, padBusy = nil, lapsTotal = 0, totalEarned = 0, lastSpin = nil, spinSequence = 0, lotClaim = 0, offlineReward = nil, playerHasLot = false, garageCheckpointIndex = 1, garageCheckpointS = 0, buys = 0, rebirths = 0, incomeMult = 1, dailyStreak = 0, lastDailyDay = 0, questDay = 0, questProgress = { laps = 0, buys = 0, earn = 0 }, questClaimed = {}, discovered = { [1] = true }, tutorialStep = 99 }
	local data, mode = loadData(player)
	if not data then data = newDefaultData(); mode = "load-failed"; state.notice = "Save could not load. Progress will not be saved." end
	state.storage = mode; state.pendingData = data
	applyDataToState(state, data)
	local lastLogout = Shared.safeNumber(data.lastLogout, 0, 0, 1e15)
	if lastLogout > 0 then
		local elapsed = math.max(0, math.min(Shared.OFFLINE_CAP_SECONDS, os.time() - lastLogout))
		if elapsed >= 1 then
			local mult = state.incomeMult or 1
			local onlineRate = 0; for _, car in ipairs(data.cars or {}) do onlineRate = onlineRate + Shared.carIncomePerSec(car, TRACK_LENGTH, mult) end
			local rate = Shared.safeNumber(onlineRate * Shared.OFFLINE_RATE_MULT, 0, 0, 1e12)
			local amount = Shared.round2(rate * elapsed)
			if Shared.isFinite(amount) and amount > 0 then
				data.cash = Shared.round2(Shared.safeNumber((tonumber(data.cash) or 0) + amount, Shared.STARTING_CASH, 0, Shared.MAX_CASH)); state.cash = data.cash
				state.offlineReward = { amount = amount, seconds = elapsed, rate = Shared.round2(rate) }
				state.notice = string.format("Welcome back! You earned %s while away (25%% of online income, up to 8 hours).", Shared.money(amount))
				print(string.format("[Racing Tycoon] %s offline reward %s for %.1fs at %s/sec (25%% rate)", player.Name, Shared.money(amount), elapsed, Shared.money(Shared.round2(rate))))
			end
		end
	end
	state.pendingData = data; states[player] = state
	updatePlayerAttributes(state); publishState(state, state.notice); announceStateSoon(player, state)
	if state.offlineReward then
		task.spawn(function() if states[player] == state then saveState(state) end end)
		task.spawn(function() task.wait(4); if states[player] == state then state.offlineReward = nil end end)
	end
	player.CharacterAdded:Connect(function()
		task.wait(0.2)
		if states[player] == state then publishState(state, state.notice) end
	end)
end
'''

NEW_TRYCLAIM = r'''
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
	state.lot = lot; state.lotIndex = index; state.lotClaim = index; state.playerHasLot = true; state.garageCheckpointIndex = trackIndexForPoint(lot:GetAttribute("MergeX") or 0, lot:GetAttribute("MergeZ") or 0); state.garageCheckpointS = trackCumulative[state.garageCheckpointIndex]; setLotLabel(lot, "GARAGE  -  LOT " .. tostring(index))
	local data = state.pendingData or newDefaultData()
	applyDataToState(state, data)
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
'''

NEW_ACTIONS = r'''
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
		if not state.inLot then rejectRequest(state, "Claim a lot and garage first!"); return end
		local cost = Shared.rebirthCost(state.rebirths or 0)
		if (state.cash or 0) + 0.0001 < cost then rejectRequest(state, string.format("You need %s more cash to rebirth.", Shared.money(cost - (state.cash or 0)))); return end
		if state.padBusy then rejectRequest(state, "Wait for the garage pad to finish first."); return end
		for _, c in ipairs(state.cars) do
			if c.recallQueued or (c.upgradeQueue and #c.upgradeQueue > 0) or c.status == "upgrading" or c.status == "recalling" or c.status == "launching" then rejectRequest(state, "Wait for all cars to settle before rebirth."); return end
		end
		for _, c in ipairs(state.cars) do if c.model then c.model:Destroy() end end
		state.cars = {}; state.padBusy = nil
		state.rebirths = (state.rebirths or 0) + 1
		state.incomeMult = Shared.incomeMultiplier(state.rebirths)
		state.cash = Shared.STARTING_CASH; state.buys = 0; state.pityEpic = 0; state.pityLegendary = 0; state.nextCarId = 2; state.spinSequence = (state.spinSequence or 0) + 1
		local starter = Shared.TIERS[1]
		local created = createCarRuntime(state, { id = "c1", tier = 1, level = 1, speed = starter.speed, income = starter.income, laps = 0, totalEarned = 0, upgradeSpent = 0 }, 0)
		if created then state.padBusy = created end
		state.notice = string.format("Rebirth %d complete! Income multiplier is now x%.2f. Fresh start with $%s.", state.rebirths, state.incomeMult, Shared.formatNumber(Shared.STARTING_CASH))
		publishState(state, state.notice); syncSoon(state, 0.9)
		print(string.format("[Racing Tycoon] %s rebirthed to %d (multiplier %.2f, cost %s)", player.Name, state.rebirths, state.incomeMult, Shared.money(cost)))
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
		if #state.cars >= Shared.MAX_CARS then rejectRequest(state, string.format("Your garage is full (%d cars). Sell or upgrade instead!", Shared.MAX_CARS)); return end
		if state.padBusy then rejectRequest(state, "Garage pad is busy - finish the car in the garage first!"); return end
		local cost = Shared.carPrice(state.buys or 0)
		if state.cash + 0.0001 < cost then rejectRequest(state, string.format("You need %s more cash to buy a randomized car.", Shared.money(cost - state.cash))); return end
		local cashBefore, epicBefore, legendaryBefore, seqBefore, nextBefore, buysBefore = state.cash, state.pityEpic, state.pityLegendary, state.spinSequence, state.nextCarId, state.buys
		state.cash = Shared.round2(state.cash - cost)
		state.buys = (state.buys or 0) + 1
		state.pityEpic = (state.pityEpic or 0) + 1
		state.pityLegendary = (state.pityLegendary or 0) + 1
		local tierIndex = Shared.rollTier(math.random(), state.pityEpic, state.pityLegendary)
		if tierIndex >= 4 then state.pityEpic = 0; state.pityLegendary = 0 elseif tierIndex == 3 then state.pityEpic = 0 end
		local tier = Shared.TIER_BY_INDEX[tierIndex]
		local newId = "c" .. tostring(state.nextCarId or 2); state.nextCarId = (state.nextCarId or 2) + 1
		state.spinSequence = (state.spinSequence or 0) + 1
		local created = createCarRuntime(state, { id = newId, tier = tierIndex, level = 1, speed = tier.speed, income = tier.income, laps = 0, totalEarned = 0, upgradeSpent = 0 }, 0)
		if not created then
			state.cash = cashBefore; state.pityEpic = epicBefore; state.pityLegendary = legendaryBefore; state.spinSequence = seqBefore; state.nextCarId = nextBefore; state.buys = buysBefore
			rejectRequest(state, "Claim a lot and garage first!")
			return
		end
		state.padBusy = created
		state.questProgress.buys = (state.questProgress.buys or 0) + 1
		state.discovered[tierIndex] = true
		if state.tutorialStep == 1 then state.tutorialStep = 2 end
		state.lastSpin = { sequence = state.spinSequence, tier = tierIndex, tierName = tier.name, speed = tier.speed, income = tier.income, cost = cost }
		state.notice = string.format("Dealership draw: %s! Car %s is launching from your garage. Next price %s.", tier.name, newId, Shared.money(Shared.carPrice(state.buys)))
		publishState(state, state.notice); syncSoon(state, 0.9)
		print(string.format("[Racing Tycoon] %s bought dealership tier %d %s (%s) for %s; cash %.2f; buys %d; pity E%d L%d", player.Name, tierIndex, tier.name, newId, Shared.money(cost), state.cash, state.buys, state.pityEpic, state.pityLegendary))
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
'''

NEW_HEARTBEAT = r'''
RunService.Heartbeat:Connect(function(dt)
	local step = math.min(dt, 0.1)
	for player, state in pairs(states) do
		if state.inLot and state.lot then
			local mult = state.incomeMult or 1
			ensureQuestDay(state)
			if state.padBusy then
				local busy = state.padBusy; local found = false
				for _, other in ipairs(state.cars) do if other == busy then found = true; break end end
				if not found or (busy.status == "active" and not busy.recallQueued) then state.padBusy = nil end
			end
			for _, car in ipairs(state.cars) do
				local previousPosition = car.root.Position; local wasActive = car.status == "active"
				local lapsCompleted = advanceCar(car, step, state) or 0
				local currentPosition = car.root.Position
				if finishS == nil and wasActive and (car.status == "active" or car.status == "recalling") and crossedFinish(previousPosition, currentPosition, state.lot) then lapsCompleted = 1 end
				if lapsCompleted > 0 then
					local gained = Shared.round2(car.income * lapsCompleted * mult)
					state.cash = Shared.round2(Shared.safeNumber(state.cash + gained, 0, 0, Shared.MAX_CASH))
					car.laps = (car.laps or 0) + lapsCompleted; car.totalEarned = (car.totalEarned or 0) + gained
					state.questProgress.laps = (state.questProgress.laps or 0) + lapsCompleted
					state.questProgress.earn = (state.questProgress.earn or 0) + gained
					if state.tutorialStep == 2 then state.tutorialStep = 3 end
					state.notice = string.format("Lap complete! +%s", Shared.money(gained)); updatePlayerAttributes(state); player:SetAttribute("LastNotice", state.notice)
					local reward = { amount = gained, position = currentPosition + Vector3.new(0, 3.8, 0), carId = car.id, tier = car.tier }
					stateRemote:FireClient(player, makeSnapshot(state, state.notice, reward))
				end
			end
			state.monitorClock = (state.monitorClock or 0) + step
			if state.monitorClock >= 0.25 then state.monitorClock = 0; updatePlayerAttributes(state) end
		end
	end
end)
'''

BLOCKS = [
    ("local function newDefaultData()", "local function localSaveAttrName(player)", NEW_DEFAULTS),
    ("local function serializeState(state)", "local function saveState(state, isFinal)", NEW_SERIALIZE),
    ("local function updateMonitorBoard(state)", "local function updatePlayerAttributes(state)", NEW_MONITOR),
    ("local function updatePlayerAttributes(state)", "local function snapshotCars(state)", NEW_ATTRS),
    ("local function snapshotCars(state)", "local function publishState(state, notice)", NEW_SNAPSHOT),
    ("local function createCarRuntime(state, record, delay)", "local function applyBezier(car, t)", NEW_RUNTIME),
    ("local function advanceCar(car, dt, state)", "beginUpgrade = function(state, car, kind)", NEW_ADVANCE),
    ("beginUpgrade = function(state, car, kind)", "local function crossedFinish(", NEW_BEGIN_UPGRADE),
    ("local function startPlayer(player)", "tryClaim = function(player, lot)", NEW_START),
    ("tryClaim = function(player, lot)", "local function rejectRequest(state, message)", NEW_TRYCLAIM),
    ("actionRemote.OnServerEvent:Connect(function(player, action, id)", "RunService.Heartbeat:Connect(function(dt)", NEW_ACTIONS),
    ("RunService.Heartbeat:Connect(function(dt)", "Players.PlayerAdded:Connect(startPlayer)", NEW_HEARTBEAT),
]

text = io.open(SRC, "r", encoding="utf-8").read()
lines = text.splitlines(keepends=True)

ranges = []
for start_prefix, end_prefix, _ in BLOCKS:
    si = find_line(lines, start_prefix)
    ei = find_line(lines, end_prefix, si + 1)
    if ranges and si < ranges[-1][1]:
        raise SystemExit("overlapping block: " + start_prefix)
    ranges.append((si, ei))

out = []
pos = 0
for (si, ei), (_, _, new_text) in zip(ranges, BLOCKS):
    out.extend(lines[pos:si])
    out.append(new_text.lstrip("\n").rstrip("\n") + "\n")
    pos = ei
out.extend(lines[pos:])
result = "".join(out)
old_print = 'print(string.format("[Racing Tycoon v4] Server ready'
if old_print not in result:
    raise SystemExit("v4 print line not found")
result = result.replace(old_print, 'print(string.format("[Racing Tycoon v5] Server ready')
io.open(OUT, "w", encoding="utf-8", newline="\n").write(result)
print("wrote", OUT, len(result), "bytes,", result.count("\n"), "lines")
