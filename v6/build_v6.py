# Builds v6/new/{shared,server,client}.luau from the v5 sources (v5/new) by exact replacements.
import os, io

BASE = os.path.dirname(os.path.abspath(__file__))
V5 = os.path.join(BASE, "..", "v5", "new")
OUT = os.path.join(BASE, "new")
os.makedirs(OUT, exist_ok=True)


def patch(name, text, replacements):
    for old, new in replacements:
        count = text.count(old)
        if count != 1:
            raise SystemExit("%s: expected 1 match, found %d for: %r" % (name, count, old[:90]))
        text = text.replace(old, new)
    return text


# ------------------------------------------------------------------ SHARED
shared = io.open(os.path.join(V5, "shared.luau"), "r", encoding="utf-8").read()

SHOP_CONFIG = r'''
-- ===== Robux shop (Phase 3) =====
-- Every ID below is a placeholder: 0 means "not set yet". IDs of 0, or below ROBUX_PLACEHOLDER_MIN,
-- are treated as placeholders, so the game skips those prompts and the Shop panel shows SOON.
-- Replace each 0 with the real ID from Creator Hub. Keep priceRobux equal to the price on the
-- Roblox page (game passes: price lives on the pass page; products: price lives on the product page).
Shared.PASSES = {
	{ key = "cash2x", name = "2x Cash", desc = "All lap income x2. Does not apply to selling.", passId = 0, priceRobux = 99, grant = "cash2x" },
	{ key = "slots", name = "+10 Garage Slots", desc = "Hold 10 more cars in your garage.", passId = 0, priceRobux = 149, grant = "slots" },
	{ key = "auto", name = "Auto-Upgrade", desc = "Auto-buys the next Income upgrade on one car when you can afford it.", passId = 0, priceRobux = 199, grant = "auto" },
	{ key = "vip", name = "VIP Cosmetics", desc = "Gold VIP badge and gold car glow. Cosmetic only.", passId = 0, priceRobux = 79, grant = "vip" },
}
Shared.EXTRA_GARAGE_SLOTS = 10
Shared.CASH2X_MULT = 2

Shared.PRODUCTS = {
	{ key = "cash_small", name = "$10,000 Cash", desc = "Cash pack. Cash can buy random cars.", productId = 0, priceRobux = 25, kind = "cash", amount = 10000, paidRandom = true },
	{ key = "cash_medium", name = "$60,000 Cash", desc = "Cash pack. Cash can buy random cars.", productId = 0, priceRobux = 99, kind = "cash", amount = 60000, paidRandom = true },
	{ key = "cash_large", name = "$250,000 Cash", desc = "Cash pack. Cash can buy random cars.", productId = 0, priceRobux = 249, kind = "cash", amount = 250000, paidRandom = true },
	{ key = "boost_2x", name = "2x Income Boost (15 min)", desc = "Temporary income boost for 15 minutes. Does not apply to selling.", productId = 0, priceRobux = 49, kind = "boost", seconds = 900, paidRandom = false },
	{ key = "car_epic", name = "Direct Epic Car", desc = "One fixed Epic car. No random draw.", productId = 0, priceRobux = 199, kind = "car", tier = 3, paidRandom = false, direct = true },
}
Shared.BOOST_MULT = 2
Shared.BOOST_SECONDS = 900
Shared.PRODUCT_RECEIPT_LIMIT = 60
Shared.AUTO_UPGRADE_PERIOD = 1.0
Shared.AUTO_UPGRADE_KIND = "income"
Shared.ROBUX_PLACEHOLDER_MIN = 100000

'''

SHOP_HELPERS = r'''
function Shared.isRealId(id)
	return type(id) == "number" and Shared.isFinite(id) and id >= Shared.ROBUX_PLACEHOLDER_MIN
end

function Shared.passByKey(key)
	for _, pass in ipairs(Shared.PASSES) do if pass.key == key then return pass end end
	return nil
end

function Shared.passById(id)
	for _, pass in ipairs(Shared.PASSES) do if pass.passId == id then return pass end end
	return nil
end

function Shared.productByKey(key)
	for _, product in ipairs(Shared.PRODUCTS) do if product.key == key then return product end end
	return nil
end

function Shared.productById(id)
	for _, product in ipairs(Shared.PRODUCTS) do if product.productId == id then return product end end
	return nil
end

-- True odds line for one random car buy, straight from the tier chances.
function Shared.oddsLine()
	local parts = {}
	for _, def in ipairs(Shared.TIERS) do
		local percent = def.chance * 100
		local text
		if math.abs(percent - math.floor(percent + 0.5)) < 0.0001 then text = string.format("%d", math.floor(percent + 0.5)) else text = string.format("%g", percent) end
		table.insert(parts, (def.shortName or def.name) .. " " .. text .. "%")
	end
	return table.concat(parts, ", ")
end

-- True odds text. Show it before any purchase that can lead to a random car.
-- incomeMult = current total income multiplier; boostActive = a Robux boost is running.
function Shared.oddsText(incomeMult, boostActive)
	local mult = tonumber(incomeMult) or 1
	local lines = {
		"Random car draw odds (one buy): " .. Shared.oddsLine() .. ".",
		string.format("Pity: Epic or better guaranteed by buy %d, Legendary or better by buy %d. Pity resets when it triggers.", Shared.PITY_EPIC, Shared.PITY_LEGENDARY),
		string.format("No luck boost exists in this game. Income multiplier now: x%.2f%s.", mult, boostActive and " (boost running)" or ""),
		"Selling pays base value only. Income multipliers do not apply to selling.",
	}
	return table.concat(lines, "\n")
end

'''

shared = patch("shared", shared, [
    ("-- Phase 2: all balance numbers live here.", "-- Phase 2: all balance numbers live here. Phase 3: all Robux IDs and prices live here too."),
    ("Shared.VERSION = 5", "Shared.VERSION = 6"),
    ("Shared.TIERS = {", SHOP_CONFIG.lstrip("\n") + "Shared.TIERS = {"),
    ("\nreturn Shared\n", SHOP_HELPERS + "\nreturn Shared\n"),
])
io.open(os.path.join(OUT, "shared.luau"), "w", encoding="utf-8", newline="\n").write(shared)

# ------------------------------------------------------------------ SERVER
server = io.open(os.path.join(V5, "server.luau"), "r", encoding="utf-8").read()

SERVER_HELPERS = r'''local function incomeMultOf(state)
	local mult = Shared.incomeMultiplier(state.rebirths or 0)
	if state.passes and state.passes.cash2x then mult = mult * Shared.CASH2X_MULT end
	if (state.boostEnd or 0) > os.time() then mult = mult * Shared.BOOST_MULT end
	return mult
end

local function maxCarsFor(state)
	local extra = 0
	if state.passes and state.passes.slots then extra = Shared.EXTRA_GARAGE_SLOTS end
	return Shared.MAX_CARS + extra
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

'''

REFRESH_FN = r'''local function refreshPassesAndPolicy(player, state)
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

'''

SHOP_ACTIONS = r'''	if action == "shop_policy" then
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
'''

AUTO_TICK = r'''local function autoUpgradeTick(state)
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

'''

RECEIPT_CODE = r'''-- ===== Phase 3: one ProcessReceipt handler for all developer products =====
local PRODUCT_BY_ID = {}
for _, product in ipairs(Shared.PRODUCTS) do
	if Shared.isRealId(product.productId) then PRODUCT_BY_ID[product.productId] = product end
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

'''

server = patch("server", server, [
    ('local DataStoreService = game:GetService("DataStoreService")',
     'local DataStoreService = game:GetService("DataStoreService")\nlocal MarketplaceService = game:GetService("MarketplaceService")\nlocal PolicyService = game:GetService("PolicyService")'),
    ("tutorialStep = 0 }\nend\nlocal function normalizeData(raw)",
     "tutorialStep = 0, passes = { cash2x = false, slots = false, auto = false, vip = false }, receipts = {}, boostEnd = 0 }\nend\nlocal function normalizeData(raw)"),
    ("\t\tdiscovered = { [1] = true },\n\t\ttutorialStep = legacy and 99 or 0,\n\t}",
     "\t\tdiscovered = { [1] = true },\n\t\ttutorialStep = legacy and 99 or 0,\n\t\tpasses = { cash2x = false, slots = false, auto = false, vip = false },\n\t\treceipts = {},\n\t\tboostEnd = 0,\n\t}"),
    ("\tif not legacy and raw.tutorialStep ~= nil then data.tutorialStep = math.clamp(nonNeg(raw.tutorialStep, 99), 0, 99) end\n",
     "\tif not legacy and raw.tutorialStep ~= nil then data.tutorialStep = math.clamp(nonNeg(raw.tutorialStep, 99), 0, 99) end\n"
     "\tif type(raw.passes) == \"table\" then\n"
     "\t\tfor _, key in ipairs({ \"cash2x\", \"slots\", \"auto\", \"vip\" }) do if raw.passes[key] == true then data.passes[key] = true end end\n"
     "\tend\n"
     "\tif type(raw.receipts) == \"table\" then\n"
     "\t\tfor _, rid in ipairs(raw.receipts) do\n"
     "\t\t\tif type(rid) == \"string\" and rid ~= \"\" and #rid <= 64 then table.insert(data.receipts, rid) end\n"
     "\t\tend\n"
     "\t\twhile #data.receipts > Shared.PRODUCT_RECEIPT_LIMIT do table.remove(data.receipts, 1) end\n"
     "\tend\n"
     "\tdata.boostEnd = nonNeg(raw.boostEnd, 0)\n"),
    ("\twhile #data.cars > Shared.MAX_CARS do table.remove(data.cars) end\n\tlocal maxId = 1",
     "\tlocal maxCars = Shared.MAX_CARS + ((data.passes.slots and Shared.EXTRA_GARAGE_SLOTS) or 0)\n\twhile #data.cars > maxCars do table.remove(data.cars) end\n\tlocal maxId = 1"),
    ("\t\tlocal progress = state.questProgress or {}\n\t\tlocal baseProgress",
     "\t\tlocal receipts = {}\n\t\tif type(state.receipts) == \"table\" then for _, rid in ipairs(state.receipts) do table.insert(receipts, tostring(rid)) end end\n\t\tlocal progress = state.questProgress or {}\n\t\tlocal baseProgress"),
    ("\t\t\tlastLogout = os.time(),\n\t\t\tnextCarId = state.nextCarId or (type(source) == \"table\" and source.nextCarId) or 2,\n\t\t}",
     "\t\t\tpasses = { cash2x = state.passes ~= nil and state.passes.cash2x == true or false, slots = state.passes ~= nil and state.passes.slots == true or false, auto = state.passes ~= nil and state.passes.auto == true or false, vip = state.passes ~= nil and state.passes.vip == true or false },\n"
     "\t\t\treceipts = receipts,\n"
     "\t\t\tboostEnd = state.boostEnd or (type(source) == \"table\" and source.boostEnd) or 0,\n"
     "\t\t\tlastLogout = os.time(),\n\t\t\tnextCarId = state.nextCarId or (type(source) == \"table\" and source.nextCarId) or 2,\n\t\t}"),
    ("local function hasValidGarage(state)", SERVER_HELPERS + "local function hasValidGarage(state)"),
    ("\tlocal mult = state.incomeMult or 1\n\tlocal active, speedSum, laps, totalEarned, incomePerSec = 0, 0, 0, 0, 0",
     "\tlocal mult = incomeMultOf(state)\n\tlocal active, speedSum, laps, totalEarned, incomePerSec = 0, 0, 0, 0, 0"),
    ("\tlocal mult = state.incomeMult or 1\n\tlocal active, laps, totalEarned, incomePerSec = 0, 0, 0, 0",
     "\tlocal mult = incomeMultOf(state)\n\tlocal active, laps, totalEarned, incomePerSec = 0, 0, 0, 0"),
    ('player:SetAttribute("Rebirths", state.rebirths or 0); player:SetAttribute("IncomeMultiplier", mult); player:SetAttribute("CarPrice", Shared.carPrice(state.buys or 0))',
     'player:SetAttribute("Rebirths", state.rebirths or 0); player:SetAttribute("IncomeMultiplier", mult); player:SetAttribute("CarPrice", Shared.carPrice(state.buys or 0)); player:SetAttribute("RobuxRestricted", state.paidRandomRestricted == true)'),
    ("local function snapshotCars(state)\n\tlocal result = {}\n\tlocal mult = state.incomeMult or 1",
     "local function snapshotCars(state)\n\tlocal result = {}\n\tlocal mult = incomeMultOf(state)"),
    ("\t\tbuys = state.buys or 0, maxCars = Shared.MAX_CARS, rebirths = rebirths, rebirthMultiplier = Shared.incomeMultiplier(rebirths), rebirthCost = Shared.rebirthCost(rebirths), canRebirth = state.inLot == true and canRebirthNow(state) or false,",
     "\t\tbuys = state.buys or 0, maxCars = maxCarsFor(state), rebirths = rebirths, rebirthMultiplier = Shared.incomeMultiplier(rebirths), incomeMultiplier = incomeMultOf(state), rebirthCost = Shared.rebirthCost(rebirths), canRebirth = state.inLot == true and canRebirthNow(state) or false,\n"
     "\t\tpasses = { cash2x = hasPass(state, \"cash2x\"), slots = hasPass(state, \"slots\"), auto = hasPass(state, \"auto\"), vip = hasPass(state, \"vip\") }, boostSeconds = boostSecondsLeft(state), shop = shopSnapshot(state), paidRandomRestricted = state.paidRandomRestricted == true,"),
    ("local function applyDataToState(state, data)", REFRESH_FN + "local function applyDataToState(state, data)"),
    ("\tstate.buys = data.buys or 0; state.rebirths = data.rebirths or 0\n\tstate.incomeMult = Shared.incomeMultiplier(state.rebirths)\n",
     "\tstate.buys = data.buys or 0; state.rebirths = data.rebirths or 0\n"
     "\tlocal oldPasses = state.passes\n"
     "\tstate.passes = { cash2x = false, slots = false, auto = false, vip = false }\n"
     "\tif type(oldPasses) == \"table\" then for _, key in ipairs({ \"cash2x\", \"slots\", \"auto\", \"vip\" }) do if oldPasses[key] == true then state.passes[key] = true end end end\n"
     "\tif type(data.passes) == \"table\" then for _, key in ipairs({ \"cash2x\", \"slots\", \"auto\", \"vip\" }) do if data.passes[key] == true then state.passes[key] = true end end end\n"
     "\tstate.receipts = type(state.receipts) == \"table\" and state.receipts or {}\n"
     "\tstate.savedReceipts = type(state.savedReceipts) == \"table\" and state.savedReceipts or {}\n"
     "\tif type(data.receipts) == \"table\" then\n"
     "\t\tfor _, rid in ipairs(data.receipts) do\n"
     "\t\t\tif type(rid) == \"string\" and rid ~= \"\" then\n"
     "\t\t\t\tif not table.find(state.receipts, rid) then table.insert(state.receipts, rid) end\n"
     "\t\t\t\tstate.savedReceipts[rid] = true\n"
     "\t\t\tend\n"
     "\t\tend\n"
     "\tend\n"
     "\tstate.boostEnd = math.max(tonumber(state.boostEnd) or 0, tonumber(data.boostEnd) or 0)\n"
     "\tstate.incomeMult = incomeMultOf(state)\n"),
    ("tutorialStep = 99 }\n\tlocal data, mode = loadData(player)",
     "tutorialStep = 99, passes = { cash2x = false, slots = false, auto = false, vip = false }, receipts = {}, savedReceipts = {}, boostEnd = 0, paidRandomRestricted = true, autoClock = 0, policyClock = 0 }\n\tlocal data, mode = loadData(player)"),
    ("\t\t\tlocal mult = state.incomeMult or 1\n\t\t\tlocal onlineRate = 0;",
     "\t\t\tlocal mult = Shared.incomeMultiplier(state.rebirths or 0)\n\t\t\tif state.passes and state.passes.cash2x then mult = mult * Shared.CASH2X_MULT end\n\t\t\tlocal onlineRate = 0;"),
    ("\tupdatePlayerAttributes(state); publishState(state, state.notice); announceStateSoon(player, state)\n\tif state.offlineReward then",
     "\tupdatePlayerAttributes(state); publishState(state, state.notice); announceStateSoon(player, state)\n\ttask.spawn(function() refreshPassesAndPolicy(player, state) end)\n\tif state.offlineReward then"),
    ("\tlocal data = state.pendingData or newDefaultData()\n\tapplyDataToState(state, data)\n\tif state.tutorialStep == 0 then state.tutorialStep = 1 end\n",
     "\tlocal data = state.pendingData or newDefaultData()\n\tlocal oldTutorial = state.tutorialStep\n\tapplyDataToState(state, data)\n\tif (state.tutorialStep or 0) < (oldTutorial or 0) then state.tutorialStep = oldTutorial end\n\tif state.tutorialStep == 0 then state.tutorialStep = 1 end\n"),
    ('\tif action == "tutorial_skip" then\n\t\tstate.tutorialStep = 99',
     SHOP_ACTIONS + '\tif action == "tutorial_skip" then\n\t\tstate.tutorialStep = 99'),
    ("\t\tstate.rebirths = (state.rebirths or 0) + 1\n\t\tstate.incomeMult = Shared.incomeMultiplier(state.rebirths)\n",
     "\t\tstate.rebirths = (state.rebirths or 0) + 1\n\t\tstate.incomeMult = incomeMultOf(state)\n"),
    ('if #state.cars >= Shared.MAX_CARS then rejectRequest(state, string.format("Your garage is full (%d cars). Sell or upgrade instead!", Shared.MAX_CARS)); return end',
     'if #state.cars >= maxCarsFor(state) then rejectRequest(state, string.format("Your garage is full (%d cars). Sell or upgrade instead!", maxCarsFor(state))); return end'),
    ("RunService.Heartbeat:Connect(function(dt)", AUTO_TICK + "RunService.Heartbeat:Connect(function(dt)"),
    ("\t\tif state.inLot and state.lot then\n\t\t\tlocal mult = state.incomeMult or 1\n\t\t\tensureQuestDay(state)",
     "\t\tif state.inLot and state.lot then\n\t\t\tstate.incomeMult = incomeMultOf(state)\n\t\t\tlocal mult = state.incomeMult\n\t\t\tensureQuestDay(state)"),
    ("\t\t\tstate.monitorClock = (state.monitorClock or 0) + step\n\t\t\tif state.monitorClock >= 0.25 then state.monitorClock = 0; updatePlayerAttributes(state) end",
     "\t\t\tif hasPass(state, \"auto\") then\n\t\t\t\tstate.autoClock = (state.autoClock or 0) + step\n\t\t\t\tif state.autoClock >= Shared.AUTO_UPGRADE_PERIOD then state.autoClock = 0; autoUpgradeTick(state) end\n\t\t\tend\n\t\t\tstate.monitorClock = (state.monitorClock or 0) + step\n\t\t\tif state.monitorClock >= 0.25 then state.monitorClock = 0; updatePlayerAttributes(state) end"),
    ('print(string.format("[Racing Tycoon v5] Server ready',
     RECEIPT_CODE + 'print(string.format("[Racing Tycoon v6] Server ready'),
])
io.open(os.path.join(OUT, "server.luau"), "w", encoding="utf-8", newline="\n").write(server)

# ------------------------------------------------------------------ CLIENT
client = io.open(os.path.join(V5, "client.luau"), "r", encoding="utf-8").read()

CLIENT_DEFAULTS_OLD = 'tutorialStep=99, tutorialText="", collection={}, maxCars=Shared.MAX_CARS }'
CLIENT_DEFAULTS_NEW = 'tutorialStep=99, tutorialText="", collection={}, maxCars=Shared.MAX_CARS, passes={cash2x=false, slots=false, auto=false, vip=false}, shop={items={}, oddsText="", paidRandomRestricted=false}, boostSeconds=0, incomeMultiplier=1 }'

CLIENT_SHOP_PANEL = r'''local shopPanel, shopScroll = makeScrollPanel("V5Shop", "SHOP", 470)
local shopOdds = makeLabel(shopPanel, "", UDim2.new(0, 14, 0, 48), UDim2.new(1, -28, 0, 96), 14, ORANGE_LIGHT, true)
shopOdds.ZIndex = 7
shopScroll.Position = UDim2.new(0, 12, 0, 150); shopScroll.Size = UDim2.new(1, -30, 1, -162)
local vipBadge = makeLabel(v5Root, "", UDim2.new(0.5, 262, 0, 52), UDim2.new(0, 130, 0, 22), 18, Color3.fromRGB(255, 208, 63), true)
vipBadge.ZIndex = 8
'''

CLIENT_SHOP_FUNCS = r'''
local shopRefreshKey = ""
local function shopKey()
	local parts = {}
	for _, item in ipairs((current.shop and current.shop.items) or {}) do
		table.insert(parts, tostring(item.key) .. (item.available and "1" or "0") .. (item.owned and "1" or "0"))
	end
	return table.concat(parts, ",")
end
local function rebuildShop()
	clearScroll(shopScroll)
	local items = (current.shop and current.shop.items) or {}
	for i, item in ipairs(items) do
		local row = Instance.new("Frame"); row.Name = "ShopRow_" .. tostring(item.key); row.Size = UDim2.new(1, -8, 0, 62); row.BackgroundColor3 = Color3.fromRGB(36, 40, 50); row.BorderSizePixel = 0; row.LayoutOrder = i; row.ZIndex = 8; row.Parent = shopScroll
		local label = makeLabel(row, string.format("%s  -  %s  -  %s R$", tostring(item.name), tostring(item.desc), tostring(item.priceRobux)), UDim2.new(0, 10, 0, 4), UDim2.new(1, -110, 1, -8), 14, WHITE, true)
		label.ZIndex = 9
		local buy = makeBtn(row, "BUY", UDim2.new(1, -92, 0, 15), UDim2.new(0, 84, 0, 32), ORANGE_LIGHT)
		buy.ZIndex = 9
		local canBuy = item.available == true and item.owned ~= true
		if item.owned == true then buy.Text = "OWNED" elseif not item.available then buy.Text = "SOON" end
		buy.Active = canBuy; buy.AutoButtonColor = canBuy
		buy.BackgroundColor3 = canBuy and ORANGE_LIGHT or BUTTON_OFF; buy.TextColor3 = canBuy and INK or TEXT_OFF
		local key = tostring(item.key); local kind = tostring(item.kind)
		buy.Activated:Connect(function()
			if not canBuy then return end
			if kind == "pass" then actionRequest:FireServer("prompt_pass", key) else actionRequest:FireServer("prompt_product", key) end
		end)
	end
	shopScroll.CanvasSize = UDim2.new(0, 0, 0, #items * 68)
end
local function updateShopText()
	shopOdds.Text = tostring((current.shop and current.shop.oddsText) or "")
end
'''

CLIENT_SHOP_INSIDE = r'''	if shopPanel.Visible then
		updateShopText()
		local k = shopKey()
		if k ~= shopRefreshKey then shopRefreshKey = k; rebuildShop() end
	end
end

local function applyVipCosmetics()
	local vip = current.passes ~= nil and current.passes.vip == true
	vipBadge.Text = vip and "VIP MEMBER" or ""
	local world = workspace:FindFirstChild("RacingTycoonWorld")
	if not world then return end
	local lotsFolder = world:FindFirstChild("Lots")
	if not lotsFolder then return end
	local localUserId = Players.LocalPlayer.UserId
	for _, lot in ipairs(lotsFolder:GetChildren()) do
		if lot:GetAttribute("OwnerUserId") == localUserId then
			local interior = lot:FindFirstChild("Interior")
			local active = interior and interior:FindFirstChild("ActiveCars")
			if active then
				for _, d in ipairs(active:GetChildren()) do
					if d:IsA("Model") then
						local glow = d:FindFirstChild("VipGlow")
						if vip and not glow then
							local h = Instance.new("Highlight"); h.Name = "VipGlow"; h.Adornee = d
							h.FillColor = Color3.fromRGB(255, 208, 63); h.OutlineColor = Color3.fromRGB(255, 236, 150)
							h.FillTransparency = 0.82; h.OutlineTransparency = 0.1; h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop; h.Parent = d
						elseif not vip and glow then
							glow:Destroy()
						end
					end
				end
			end
		end
	end
end
local vipClock = 0
local function refreshV5UI()
	updateV5Text()
	if os.clock() - vipClock >= 1 then vipClock = os.clock(); applyVipCosmetics() end
'''

client = patch("client", client, [
    ('local menu = Instance.new("Frame")\nmenu.Name = "V5Menu"; menu.BackgroundTransparency = 1; menu.Size = UDim2.new(0, 660, 0, 38); menu.Position = UDim2.new(0.5, -330, 0, 10); menu.ZIndex = 7; menu.Parent = v5Root',
     'local menu = Instance.new("Frame")\nmenu.Name = "V5Menu"; menu.BackgroundTransparency = 1; menu.Size = UDim2.new(0, 782, 0, 38); menu.Position = UDim2.new(0.5, -391, 0, 10); menu.ZIndex = 7; menu.Parent = v5Root'),
    (CLIENT_DEFAULTS_OLD, CLIENT_DEFAULTS_NEW),
    ('local questsPanel, questsScroll = makeScrollPanel("V5Quests", "DAILY QUESTS", 300)\n',
     'local questsPanel, questsScroll = makeScrollPanel("V5Quests", "DAILY QUESTS", 300)\n' + CLIENT_SHOP_PANEL),
    ('local function clearScroll(scroll)\n\tfor _, child in ipairs(scroll:GetChildren()) do\n\t\tif child:IsA("Frame") then child:Destroy() end\n\tend\nend\n',
     'local function clearScroll(scroll)\n\tfor _, child in ipairs(scroll:GetChildren()) do\n\t\tif child:IsA("Frame") then child:Destroy() end\n\tend\nend\n' + CLIENT_SHOP_FUNCS),
    ('\t\trebirthButton.BackgroundColor3 = rebirthButton.Active and ORANGE_LIGHT or BUTTON_OFF; rebirthButton.TextColor3 = rebirthButton.Active and INK or TEXT_OFF\n\tend\nend\n\nlocal sellRefreshScheduled = false\nlocal function refreshV5UI()\n\tupdateV5Text()\n',
     '\t\trebirthButton.BackgroundColor3 = rebirthButton.Active and ORANGE_LIGHT or BUTTON_OFF; rebirthButton.TextColor3 = rebirthButton.Active and INK or TEXT_OFF\n\tend\n' + CLIENT_SHOP_INSIDE),
    ('qtyButton.Activated:Connect(function()\n\tbuyQty = buyQty == 1 and 5 or 1\n\tqtyButton.Text = buyQty == 1 and "BUY x1" or "BUY x5"\n\trefreshRows()\nend)\n',
     'qtyButton.Activated:Connect(function()\n\tbuyQty = buyQty == 1 and 5 or 1\n\tqtyButton.Text = buyQty == 1 and "BUY x1" or "BUY x5"\n\trefreshRows()\nend)\n'
     'makeMenuButton("SHOP", 8, ORANGE_LIGHT).Activated:Connect(function()\n\ttogglePanel(shopPanel)\n\tif shopPanel.Visible then\n\t\tupdateShopText()\n\t\tlocal k = shopKey()\n\t\tif k ~= shopRefreshKey then shopRefreshKey = k; rebuildShop() end\n\t\tactionRequest:FireServer("shop_policy", "")\n\tend\nend)\n'),
    ('\tpityLegendaryLabel.Text = string.format("LEGENDARY+ GUARANTEED IN %d BUYS", math.max(0, Shared.PITY_LEGENDARY - (current.pityLegendary or 0)))\n',
     '\tpityLegendaryLabel.Text = string.format("LEGENDARY+ GUARANTEED IN %d BUYS", math.max(0, Shared.PITY_LEGENDARY - (current.pityLegendary or 0)))\n'
     '\tlocal boostText = current.boostSeconds > 0 and string.format(" | BOOST x2 %dm left", math.ceil(current.boostSeconds / 60)) or ""\n'
     '\toddsLabel.Text = string.format("ODDS: %s\\nPity: Epic+ in %d buys, Legendary+ in %d buys | Income x%.2f%s", Shared.oddsLine(), math.max(0, Shared.PITY_EPIC - (current.pityEpic or 0)), math.max(0, Shared.PITY_LEGENDARY - (current.pityLegendary or 0)), current.incomeMultiplier, boostText)\n'),
    ('\tcurrent.maxCars = tonumber(snapshot.maxCars) or Shared.MAX_CARS\n',
     '\tcurrent.maxCars = tonumber(snapshot.maxCars) or Shared.MAX_CARS\n'
     '\tcurrent.passes = snapshot.passes or { cash2x=false, slots=false, auto=false, vip=false }\n'
     '\tcurrent.shop = snapshot.shop or { items={}, oddsText="", paidRandomRestricted=false }\n'
     '\tcurrent.boostSeconds = tonumber(snapshot.boostSeconds) or 0\n'
     '\tcurrent.incomeMultiplier = tonumber(snapshot.incomeMultiplier) or 1\n'),
])
io.open(os.path.join(OUT, "client.luau"), "w", encoding="utf-8", newline="\n").write(client)
print("wrote v6/new/shared.luau", len(shared), "server.luau", len(server), "client.luau", len(client))
