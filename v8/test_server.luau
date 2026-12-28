-- ===== TEST HARNESS ONLY (test_v8.rbxl; NOT in Place1.rbxl) =====
do
	task.spawn(function()
		local player = Players:GetPlayers()[1]
		if not player then player = Players.PlayerAdded:Wait() end
		while not states[player] do task.wait(0.1) end
		local state = states[player]
		state.storage = "session"
		state.cash = 250000
		if not state.inLot then tryClaim(player, lots[1]) end
		local waited = 0
		while not state.inLot and waited < 10 do task.wait(0.1); waited = waited + 0.1 end
		if not state.inLot then print("[V8Test] lot claim failed"); return end
		for tier = 2, 6 do
			local def = Shared.TIERS[tier]
			local id = "c" .. tostring(10 + tier)
			createCarRuntime(state, { id = id, tier = tier, level = 1, speed = def.speed, income = def.income, laps = 0, totalEarned = 0, upgradeSpent = 0 }, (tier - 2) * 0.05)
			state.discovered[tier] = true
		end
		state.cash = 250000
		state.tutorialStep = 2
		state.notice = "Test harness: all six tiers ready."
		publishState(state, state.notice)
		print(string.format("[V8Test] harness ready: lot %d, cars %d, cash %.0f", state.lotIndex or 0, #state.cars, state.cash))
		task.wait(3)
		local car = findCar(state, "c16")
		if car then
			local padCF = getPadCF(state.lot)
			car.status = "parked"; car.transition = nil; car.recallQueued = false
			setCarCF(car, padCF); state.padBusy = nil
			workspace:SetAttribute("V8TestParkedId", car.id)
			state.notice = "Test harness: tier 6 car parked at the station."
			publishState(state, state.notice)
			print("[V8Test] parked " .. tostring(car.id) .. " at the station pad")
		end
	end)
end
