-- Racing Tycoon v3 shared rules, tiers, gacha odds and formatting.
-- Phase 2: all balance numbers live here. Phase 3: all Robux IDs and prices live here too. Phase 4b: Turbo Arcade tier colours.

local Shared = {}

Shared.VERSION = 11
Shared.AUTOSAVE_INTERVAL = 60
Shared.SAVE_RETRIES = 3
Shared.LOCK_TTL = 180
Shared.LOCK_RETRIES = 5
Shared.REQUEST_BURST = 12
Shared.REQUEST_WINDOW = 1
Shared.MAX_ID_LENGTH = 32
Shared.MAX_CASH = 1e15

-- Core economy
Shared.STARTING_CASH = 1000
Shared.SPIN_COST = 150
Shared.CAR_PRICE_GROWTH = 1.08
Shared.CAR_PRICE_CAP = 10000
Shared.MAX_CARS = 10
Shared.GARAGE_SLOT_BASE_COST = 5000
Shared.GARAGE_SLOT_GROWTH = 1.12
function Shared.slotPrice(bought)
	return math.ceil(Shared.GARAGE_SLOT_BASE_COST * (Shared.GARAGE_SLOT_GROWTH ^ (bought or 0)))
end
Shared.OFFLINE_CAP_SECONDS = 8 * 60 * 60
Shared.OFFLINE_RATE_MULT = 0.25
Shared.DATASTORE_NAME = "RacingTycoon_v3"

-- Upgrades
Shared.UPGRADE_COST_GROWTH = 1.35
Shared.SPEED_UPGRADE_COST_MULT = 0.60
Shared.SPEED_UPGRADE_MULT = 1.10
Shared.INCOME_UPGRADE_MULT = 1.15
Shared.MAX_CAR_SPEED = 300
Shared.UPGRADE_QUEUE_MAX = 10
Shared.BULK_BUY_MAX = 5
Shared.SELL_UPGRADE_REFUND = 0.25

-- Pity (reachable: 18 buys max after the free starter car, MAX_CARS is 20)
Shared.PITY_EPIC = 7
Shared.PITY_LEGENDARY = 18

-- Rebirth
Shared.REBIRTH_BASE_COST = 25000
Shared.REBIRTH_COST_GROWTH = 4
Shared.REBIRTH_INCOME_BONUS = 0.25

-- Daily rewards (streak 1..7)
Shared.DAILY_REWARDS = { 250, 400, 600, 850, 1150, 1500, 2000 }
Shared.DAILY_STREAK_MAX = 7

-- Daily quests
Shared.QUESTS = {
	{ id = "laps", label = "Complete 10 laps", goal = 10, reward = 300 },
	{ id = "buys", label = "Buy 2 random cars", goal = 2, reward = 400 },
	{ id = "earn", label = "Earn $500 from laps", goal = 500, reward = 300 },
}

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
	{ key = "rebirth2x", name = "2x Rebirth", desc = "Doubles the rebirth income multiplier.", passId = 0, priceRobux = 249, grant = "rebirth2x" },
}
Shared.EXTRA_GARAGE_SLOTS = 10
Shared.CASH2X_MULT = 2

Shared.PRODUCTS = {
	{ key = "cash_small", name = "$10,000 Cash", desc = "Cash pack. Cash can buy random cars.", productId = 0, priceRobux = 25, kind = "cash", amount = 10000, paidRandom = true },
	{ key = "cash_medium", name = "$60,000 Cash", desc = "Cash pack. Cash can buy random cars.", productId = 0, priceRobux = 99, kind = "cash", amount = 60000, paidRandom = true },
	{ key = "cash_large", name = "$250,000 Cash", desc = "Cash pack. Cash can buy random cars.", productId = 0, priceRobux = 249, kind = "cash", amount = 250000, paidRandom = true },
	{ key = "boost_2x", name = "2x Income Boost (15 min)", desc = "Temporary income boost for 15 minutes. Does not apply to selling.", productId = 0, priceRobux = 49, kind = "boost", seconds = 900, paidRandom = false },
	{ key = "car_epic", name = "Direct Epic Car", desc = "One fixed Epic car. No random draw.", productId = 0, priceRobux = 199, kind = "car", tier = 3, paidRandom = false, direct = true },
	{ key = "cash_starter", name = "$2,500 Cash", desc = "Starter cash pack.", productId = 0, priceRobux = 10, kind = "cash", amount = 2500, paidRandom = true },
	{ key = "rebirth_robux", name = "Instant Rebirth", desc = "Performs one rebirth now if you are eligible.", productId = 0, priceRobux = 199, kind = "rebirth", paidRandom = false },
	{ key = "roll_single", name = "1 Random Car Roll", desc = "One roll with the same pity and secret rules.", productId = 0, priceRobux = 49, kind = "roll", count = 1, paidRandom = true },
	{ key = "roll_5", name = "5 Random Car Rolls", desc = "Five rolls with the same pity and secret rules.", productId = 0, priceRobux = 199, kind = "roll", count = 5, paidRandom = true },
	{ key = "roll_10", name = "10 Random Car Rolls", desc = "Ten rolls with the same pity and secret rules.", productId = 0, priceRobux = 349, kind = "roll", count = 10, paidRandom = true },
}
Shared.BOOST_MULT = 2
Shared.BOOST_SECONDS = 900
Shared.PRODUCT_RECEIPT_LIMIT = 60
Shared.AUTO_UPGRADE_PERIOD = 1.0
Shared.AUTO_UPGRADE_KIND = "income"
Shared.ROBUX_PLACEHOLDER_MIN = 100000

Shared.TIERS = {
	{ id = "basic", name = "Basic", shortName = "Basic", chance = 0.5915, speed = 70, income = 25, upgradeBase = 60, sellBase = 50, color = Color3.fromRGB(195, 202, 214), accent = Color3.fromRGB(91, 100, 117), effect = "plain" },
	{ id = "rare", name = "Rare", shortName = "Rare", chance = 0.25, speed = 88, income = 48, upgradeBase = 130, sellBase = 90, color = Color3.fromRGB(30, 144, 255), accent = Color3.fromRGB(255, 255, 255), effect = "glow" },
	{ id = "epic", name = "Epic", shortName = "Epic", chance = 0.10, speed = 108, income = 82, upgradeBase = 280, sellBase = 200, color = Color3.fromRGB(155, 77, 255), accent = Color3.fromRGB(43, 16, 85), effect = "trail" },
	{ id = "legendary", name = "Legendary", shortName = "Legendary", chance = 0.04, speed = 132, income = 140, upgradeBase = 600, sellBase = 500, color = Color3.fromRGB(255, 194, 26), accent = Color3.fromRGB(26, 26, 26), effect = "sparkle" },
	{ id = "mythic", name = "Mythic", shortName = "Mythic", chance = 0.008, speed = 160, income = 240, upgradeBase = 1200, sellBase = 1500, color = Color3.fromRGB(255, 62, 165), accent = Color3.fromRGB(39, 232, 242), effect = "rainbow" },
	{ id = "sul", name = "Super Ultra Legendary", shortName = "Super Ultra", chance = 0.0005, speed = 200, income = 420, upgradeBase = 2400, sellBase = 5000, color = Color3.fromRGB(229, 20, 43), accent = Color3.fromRGB(17, 17, 17), effect = "storm" },
	{ id = "secret", name = "Secret", shortName = "Secret", chance = 0.01, speed = 230, income = 600, upgradeBase = 4000, sellBase = 10000, color = Color3.fromRGB(0, 255, 200), accent = Color3.fromRGB(255, 255, 255), effect = "secret" },
}

Shared.TIER_BY_INDEX = {}
Shared.TIER_BY_ID = {}
for i, tier in ipairs(Shared.TIERS) do
	tier.index = i
	Shared.TIER_BY_INDEX[i] = tier
	Shared.TIER_BY_ID[tier.id] = tier
end

function Shared.isFinite(value)
	return type(value) == "number" and value == value and value ~= math.huge and value ~= -math.huge
end

function Shared.safeNumber(value, default, minValue, maxValue)
	local number = tonumber(value)
	if not Shared.isFinite(number) then number = default end
	if minValue and number < minValue then number = minValue end
	if maxValue and number > maxValue then number = maxValue end
	return number
end

function Shared.round2(value)
	return math.floor(value * 100 + 0.5) / 100
end

local SUFFIXES = { "", "K", "M", "B", "T", "Qa", "Qi", "Sx", "Sp", "Oc", "No", "Dc" }
function Shared.formatNumber(value)
	local negative = value < 0
	local v = math.abs(value)
	local idx = 1
	while idx < #SUFFIXES and v >= 1000 do
		v = v / 1000
		idx = idx + 1
	end
	local text
	if idx == 1 then
		local cents = math.floor(v * 100 + 0.5)
		local whole = math.floor(cents / 100)
		local fraction = cents % 100
		text = tostring(whole)
		if fraction > 0 then text = text .. "." .. string.format("%02d", fraction) end
	else
		text = string.format("%.2f", v)
		text = text:gsub("0+$", ""):gsub("%.$", "")
		if text == "" then text = "0" end
	end
	if negative then text = "-" .. text end
	return text .. SUFFIXES[idx]
end

function Shared.money(value)
	return "$" .. Shared.formatNumber(value)
end

function Shared.formatPerSec(value)
	return Shared.money(value) .. "/sec"
end

function Shared.tierName(tier)
	return tier.name
end

-- Car price: starts at SPIN_COST and rises by 8 percent per buy, capped.
function Shared.carPrice(buys)
	local count = math.max(0, math.floor(tonumber(buys) or 0))
	local price = Shared.SPIN_COST * (Shared.CAR_PRICE_GROWTH ^ count)
	if price > Shared.CAR_PRICE_CAP then price = Shared.CAR_PRICE_CAP end
	return math.floor(price + 0.5)
end

function Shared.incomeUpgradeCostAtLevel(tier, level)
	local def = tier or Shared.TIERS[1]
	local lv = math.max(1, math.floor(tonumber(level) or 1))
	local cost = def.upgradeBase * (Shared.UPGRADE_COST_GROWTH ^ (lv - 1))
	if not Shared.isFinite(cost) then return Shared.MAX_CASH end
	return math.ceil(cost)
end

function Shared.speedUpgradeCostAtLevel(tier, level)
	return math.ceil(Shared.incomeUpgradeCostAtLevel(tier, level) * Shared.SPEED_UPGRADE_COST_MULT)
end

function Shared.upgradeCostFor(car, kind)
	local tier = Shared.TIER_BY_INDEX[car.tier] or Shared.TIERS[1]
	local level = math.max(1, math.floor(tonumber(car.level) or 1))
	if kind == "speed" then return Shared.speedUpgradeCostAtLevel(tier, level) end
	return Shared.incomeUpgradeCostAtLevel(tier, level)
end

function Shared.upgradeCost(car)
	return Shared.upgradeCostFor(car, "income")
end

-- Plan a bulk upgrade. Accounts for upgrades already queued on the car.
-- Returns totalCost, actualCount (speed stops at MAX_CAR_SPEED).
function Shared.planUpgrades(car, kind, count)
	local tier = Shared.TIER_BY_INDEX[car.tier] or Shared.TIERS[1]
	local level = math.max(1, math.floor(tonumber(car.level) or 1))
	local speed = Shared.safeNumber(car.speed, tier.speed, 1, Shared.MAX_CAR_SPEED)
	local queue = type(car.upgradeQueue) == "table" and car.upgradeQueue or {}
	for _, q in ipairs(queue) do
		level = level + 1
		if q == "speed" then
			speed = math.min(Shared.MAX_CAR_SPEED, Shared.round2(speed * Shared.SPEED_UPGRADE_MULT))
		end
	end
	local want = math.max(1, math.floor(tonumber(count) or 1))
	if want > Shared.BULK_BUY_MAX then want = Shared.BULK_BUY_MAX end
	local total, actual = 0, 0
	for _ = 1, want do
		if kind == "speed" and speed >= Shared.MAX_CAR_SPEED - 0.001 then break end
		local cost = (kind == "speed") and Shared.speedUpgradeCostAtLevel(tier, level) or Shared.incomeUpgradeCostAtLevel(tier, level)
		total = total + cost
		actual = actual + 1
		level = level + 1
		if kind == "speed" then
			speed = math.min(Shared.MAX_CAR_SPEED, Shared.round2(speed * Shared.SPEED_UPGRADE_MULT))
		end
	end
	return total, actual
end

function Shared.incomeMultiplier(rebirths)
	local count = math.max(0, math.floor(tonumber(rebirths) or 0))
	return 1 + Shared.REBIRTH_INCOME_BONUS * count
end

function Shared.rebirthCost(rebirths)
	local count = math.max(0, math.floor(tonumber(rebirths) or 0))
	local cost = Shared.REBIRTH_BASE_COST * (Shared.REBIRTH_COST_GROWTH ^ count)
	if not Shared.isFinite(cost) or cost > Shared.MAX_CASH then return Shared.MAX_CASH end
	return math.ceil(cost)
end

-- Sell value: tier base + 25% of upgrade cash spent on the car. No cash multipliers.
function Shared.sellValue(car)
	local tier = Shared.TIER_BY_INDEX[car.tier] or Shared.TIERS[1]
	local spent = math.max(0, tonumber(car.upgradeSpent) or 0)
	return Shared.round2(tier.sellBase + spent * Shared.SELL_UPGRADE_REFUND)
end

function Shared.carIncomePerSec(car, trackLength, multiplier)
	if not trackLength or trackLength <= 0 then
		return 0
	end
	local mult = tonumber(multiplier) or 1
	return ((tonumber(car.income) or 0) * (tonumber(car.speed) or 0) / trackLength) * mult
end

function Shared.carUpgradeSpeed(car)
	local nextSpeed = Shared.round2((tonumber(car.speed) or 0) * Shared.SPEED_UPGRADE_MULT)
	return math.max(1, math.min(Shared.MAX_CAR_SPEED, nextSpeed))
end

function Shared.carUpgradeIncome(car)
	return math.max(1, math.ceil((tonumber(car.income) or 0) * Shared.INCOME_UPGRADE_MULT - 0.000001))
end

function Shared.questById(id)
	for _, quest in ipairs(Shared.QUESTS) do
		if quest.id == id then return quest end
	end
	return nil
end

function Shared.tutorialText(step)
	local s = tonumber(step) or 99
	if s == 0 then return "Tutorial 1/4: Walk to a free lot kiosk and hold E to claim it." end
	if s == 1 then return "Tutorial 2/4: Open the dealership and buy a random car." end
	if s == 2 then return "Tutorial 3/4: Wait for your car to complete a lap and earn cash." end
	if s == 3 then return "Tutorial 4/4: Open GARAGE and upgrade a car." end
	return ""
end

-- Pure roll helper: rollValue in [0,1); counters are incremented pity counters for this spin.
function Shared.rollTier(rollValue, pityEpic, pityLegendary)
	local tier = #Shared.TIERS
	local cumulative = 0
	for i, def in ipairs(Shared.TIERS) do
		cumulative = cumulative + def.chance
		if rollValue < cumulative then tier = i; break end
	end
	if (tonumber(pityEpic) or 0) >= Shared.PITY_EPIC and tier < 3 then tier = 3 end
	if (tonumber(pityLegendary) or 0) >= Shared.PITY_LEGENDARY and tier < 4 then tier = 4 end
	return tier
end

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

-- Garage theming (Phase 4f): stage by progress since last rebirth.
function Shared.garageThemeStage(lifeEarned)
	local v = tonumber(lifeEarned) or 0
	if v >= 1000000 then return 5 end
	if v >= 100000 then return 4 end
	if v >= 10000 then return 3 end
	if v >= 1000 then return 2 end
	return 1
end

-- HUD icon asset ids (Phase 5)
Shared.HUD_ICONS = {
	garage = "rbxassetid://101953044632807",
	dealership = "rbxassetid://120628031716892",
	shop = "rbxassetid://120628031716892",
	rewards = "rbxassetid://122416766679510",
	rebirth = "rbxassetid://80234316052758",
	settings = "rbxassetid://119570973950437",
}
-- Car pass-by audio options (Phase 5). Current picks are the first entries.
Shared.CAR_ENGINE_OPTIONS = {
	{ id = 6593564565, title = "Engine Sound Loop 1", creator = "Czlopek" },
	{ id = 6667206432, title = "Engine Sound Loop 7", creator = "Czlopek" },
	{ id = 338224404, title = "V8 Engine Sound 2", creator = "Daliaxez" },
}
Shared.CAR_WHOOSH_OPTIONS = {
	{ id = 12222095, title = "Rocket whoosh 01", creator = "Roblox" },
	{ id = 9119227893, title = "Slow Whoosh Beefy Airy Pass By 2", creator = "ProSoundEffects" },
}
Shared.CAR_ENGINE_SOUND = 6593564565
Shared.CAR_WHOOSH_SOUND = 12222095

-- Secret car display names (Phase 4g)
function Shared.secretCarName(secretType)
	if secretType == "tung" then return "Tung Tung Sahur" end
	if secretType == "67" then return "67" end
	if secretType == "aura" then return "Aura" end
	return nil
end

return Shared
