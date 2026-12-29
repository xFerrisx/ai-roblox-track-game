p="v6/new/server.luau"
s=open(p).read()

helper='''local function performRebirth(state)
\tif not state.inLot then return false, "Claim a lot and garage first!" end
\tlocal cost = Shared.rebirthCost(state.rebirths or 0)
\tif (state.cash or 0) + 0.0001 < cost then return false, string.format("You need %s more cash to rebirth.", Shared.money(cost - (state.cash or 0))) end
\tif state.padBusy then return false, "Wait for the garage pad to finish first." end
\tfor _, c in ipairs(state.cars) do
\t\tif c.recallQueued or (c.upgradeQueue and #c.upgradeQueue > 0) or c.status == "upgrading" or c.status == "recalling" or c.status == "launching" then return false, "Wait for all cars to settle before rebirth." end
\tend
\tlocal keptSecrets = {}
\tfor _, c in ipairs(state.cars) do if c.tier == #Shared.TIERS then table.insert(keptSecrets, c) end end
\tfor _, c in ipairs(state.cars) do if c.model then c.model:Destroy() end end
\tstate.cars = {}; state.padBusy = nil
\tstate.rebirths = (state.rebirths or 0) + 1
\tstate.incomeMult = incomeMultOf(state)
\tstate.cash = Shared.STARTING_CASH; state.buys = 0; state.pityEpic = 0; state.pityLegendary = 0; state.nextCarId = 2; state.spinSequence = (state.spinSequence or 0) + 1; applyGarageTheme(state)
\tlocal starter = Shared.TIERS[1]
\tlocal created = createCarRuntime(state, { id = "c1", tier = 1, level = 1, speed = starter.speed, income = starter.income, laps = 0, totalEarned = 0, upgradeSpent = 0 }, 0)
\tif created then state.padBusy = created end
\tfor _, sc in ipairs(keptSecrets) do
\t\tlocal tdef = Shared.TIERS[sc.tier] or Shared.TIERS[1]
\t\tlocal c2 = createCarRuntime(state, { id = sc.id, tier = sc.tier, level = sc.level or 1, speed = sc.speed or tdef.speed, income = sc.income or tdef.income, laps = 0, totalEarned = 0, upgradeSpent = sc.upgradeSpent or 0, secretType = sc.secretType }, 0)
\t\tif c2 then c2.status = "parked" end
\tend
\treturn true, string.format("Rebirth %d complete! Income multiplier is now x%.2f. Fresh start with $%s.", state.rebirths, state.incomeMult, Shared.formatNumber(Shared.STARTING_CASH))
end

'''
marker="\nlocal function grantProduct(state, product)\n"
assert marker in s, "marker not found"
s=s.replace(marker, "\n"+helper+marker, 1)

old_action='''\tif action == "rebirth" then
\t\tif not state.inLot then rejectRequest(state, "Claim a lot and garage first!"); return end
\t\tlocal cost = Shared.rebirthCost(state.rebirths or 0)
\t\tif (state.cash or 0) + 0.0001 < cost then rejectRequest(state, string.format("You need %s more cash to rebirth.", Shared.money(cost - (state.cash or 0)))); return end
\t\tif state.padBusy then rejectRequest(state, "Wait for the garage pad to finish first."); return end
\t\tfor _, c in ipairs(state.cars) do
\t\t\tif c.recallQueued or (c.upgradeQueue and #c.upgradeQueue > 0) or c.status == "upgrading" or c.status == "recalling" or c.status == "launching" then rejectRequest(state, "Wait for all cars to settle before rebirth."); return end
\t\tend
\t\tlocal keptSecrets = {}
\t\tfor _, c in ipairs(state.cars) do if c.tier == #Shared.TIERS then table.insert(keptSecrets, c) end end
\t\tfor _, c in ipairs(state.cars) do if c.model then c.model:Destroy() end end
\t\tstate.cars = {}; state.padBusy = nil
\t\tstate.rebirths = (state.rebirths or 0) + 1
\t\tstate.incomeMult = incomeMultOf(state)
\t\tstate.cash = Shared.STARTING_CASH; state.buys = 0; state.pityEpic = 0; state.pityLegendary = 0; state.nextCarId = 2; state.spinSequence = (state.spinSequence or 0) + 1; applyGarageTheme(state)
\t\tlocal starter = Shared.TIERS[1]
\t\tlocal created = createCarRuntime(state, { id = "c1", tier = 1, level = 1, speed = starter.speed, income = starter.income, laps = 0, totalEarned = 0, upgradeSpent = 0 }, 0)
\t\tif created then state.padBusy = created end
\t\tfor _, sc in ipairs(keptSecrets) do
\t\t\tlocal tdef = Shared.TIERS[sc.tier] or Shared.TIERS[1]
\t\t\tlocal c2 = createCarRuntime(state, { id = sc.id, tier = sc.tier, level = sc.level or 1, speed = sc.speed or tdef.speed, income = sc.income or tdef.income, laps = 0, totalEarned = 0, upgradeSpent = sc.upgradeSpent or 0, secretType = sc.secretType }, 0)
\t\t\tif c2 then c2.status = "parked" end
\t\tend
\t\tstate.notice = string.format("Rebirth %d complete! Income multiplier is now x%.2f. Fresh start with $%s.", state.rebirths, state.incomeMult, Shared.formatNumber(Shared.STARTING_CASH))
\t\tpublishState(state, state.notice); syncSoon(state, 0.9)
\t\tprint(string.format("[Racing Tycoon] %s rebirthed to %d (multiplier %.2f, cost %s)", player.Name, state.rebirths, state.incomeMult, Shared.money(cost)))
\t\treturn
\tend'''
new_action='''\tif action == "rebirth" then
\t\tlocal ok, msg = performRebirth(state)
\t\tif not ok then rejectRequest(state, msg); return end
\t\tstate.notice = msg
\t\tpublishState(state, state.notice); syncSoon(state, 0.9)
\t\tprint(string.format("[Racing Tycoon] %s rebirthed to %d", player.Name, state.rebirths))
\t\treturn
\tend'''
assert old_action in s, "action block not found"
s=s.replace(old_action,new_action)

open(p,"w").write(s)
print("part1 done")
PY