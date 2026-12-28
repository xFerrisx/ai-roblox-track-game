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
