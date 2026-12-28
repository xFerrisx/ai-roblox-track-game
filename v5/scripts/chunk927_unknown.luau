-- Racing Tycoon v3 shared rules, tiers, gacha odds and formatting.

local Shared = {}

Shared.VERSION = 4
Shared.AUTOSAVE_INTERVAL = 60
Shared.SAVE_RETRIES = 3
Shared.LOCK_TTL = 180
Shared.LOCK_RETRIES = 5
Shared.REQUEST_BURST = 12
Shared.REQUEST_WINDOW = 1
Shared.MAX_ID_LENGTH = 32
Shared.MAX_CASH = 1e15
Shared.STARTING_CASH = 1000
Shared.SPIN_COST = 150
Shared.MAX_CARS = 10
Shared.OFFLINE_CAP_SECONDS = 8 * 60 * 60
Shared.DATASTORE_NAME = "RacingTycoon_v3"
Shared.UPGRADE_COST_GROWTH = 1.55
Shared.SPEED_UPGRADE_MULT = 1.08
Shared.INCOME_UPGRADE_MULT = 1.15
Shared.PITY_EPIC = 10
Shared.PITY_LEGENDARY = 50

Shared.TIERS = {
	{ id = "basic", name = "Basic", shortName = "Basic", chance = 0.60, speed = 70, income = 25, upgradeBase = 120, color = Color3.fromRGB(176, 184, 199), accent = Color3.fromRGB(92, 102, 122), effect = "plain" },
	{ id = "rare", name = "Rare", shortName = "Rare", chance = 0.25, speed = 88, income = 48, upgradeBase = 320, color = Color3.fromRGB(42, 126, 255), accent = Color3.fromRGB(156, 216, 255), effect = "glow" },
	{ id = "epic", name = "Epic", shortName = "Epic", chance = 0.10, speed = 108, income = 82, upgradeBase = 800, color = Color3.fromRGB(151, 86, 255), accent = Color3.fromRGB(231, 197, 255), effect = "trail" },
	{ id = "legendary", name = "Legendary", shortName = "Legendary", chance = 0.04, speed = 132, income = 140, upgradeBase = 1800, color = Color3.fromRGB(255, 187, 38), accent = Color3.fromRGB(255, 247, 182), effect = "sparkle" },
	{ id = "mythic", name = "Mythic", shortName = "Mythic", chance = 0.009, speed = 160, income = 240, upgradeBase = 4200, color = Color3.fromRGB(255, 82, 204), accent = Color3.fromRGB(107, 246, 255), effect = "rainbow" },
	{ id = "sul", name = "Super Ultra Legendary", shortName = "Super Ultra", chance = 0.001, speed = 200, income = 420, upgradeBase = 9500, color = Color3.fromRGB(255, 72, 42), accent = Color3.fromRGB(255, 220, 80), effect = "storm" },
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

function Shared.formatNumber(value)
	local negative = value < 0
	local cents = math.floor(math.abs(value) * 100 + 0.5)
	local whole = math.floor(cents / 100)
	local fraction = cents % 100
	local reversed = string.reverse(tostring(whole))
	local grouped = reversed:gsub("(%d%d%d)", "%1,")
	local wholeText = string.reverse(grouped):gsub("^,", "")
	if fraction > 0 then
		wholeText = wholeText .. "." .. string.format("%02d", fraction)
	end
	if negative then
		wholeText = "-" .. wholeText
	end
	return wholeText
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

function Shared.upgradeCost(car)
	local tier = Shared.TIER_BY_INDEX[car.tier] or Shared.TIERS[1]
	local level = math.max(1, tonumber(car.level) or 1)
	return math.ceil(tier.upgradeBase * (Shared.UPGRADE_COST_GROWTH ^ (level - 1)))
end

function Shared.carIncomePerSec(car, trackLength)
	if not trackLength or trackLength <= 0 then
		return 0
	end
	return ((tonumber(car.income) or 0) * (tonumber(car.speed) or 0)) / trackLength
end

function Shared.carUpgradeSpeed(car)
	return math.max(1, Shared.round2((tonumber(car.speed) or 0) * Shared.SPEED_UPGRADE_MULT))
end

function Shared.carUpgradeIncome(car)
	return math.max(1, math.ceil((tonumber(car.income) or 0) * Shared.INCOME_UPGRADE_MULT - 0.000001))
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

return Shared