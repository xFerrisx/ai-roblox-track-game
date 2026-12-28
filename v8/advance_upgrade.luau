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
