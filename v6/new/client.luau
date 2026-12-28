-- Racing Tycoon v3 client — compact HUD, Garage/Upgrades panel, Monitor Drivers panel, FX.
-- Phase 2: sell UI, queued bulk upgrades, progression panels.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Shared = require(ReplicatedStorage:WaitForChild("RacingTycoonShared"))
local screen = script.Parent
local hud = screen:WaitForChild("HUD")
local cashLabel = hud:WaitForChild("CashBubble"):WaitForChild("CashLabel")
local incomeLabel = hud:WaitForChild("IncomeBubble"):WaitForChild("IncomeLabel")
local activeLabel = hud:WaitForChild("ActiveBubble"):WaitForChild("ActiveLabel")
local openButton = hud:WaitForChild("OpenGarageButton")
local openDriversButton = hud:WaitForChild("OpenDriversButton")
local garagePanel = screen:WaitForChild("GaragePanel")
local monitorPanel = screen:WaitForChild("MonitorPanel")
local garageList = garagePanel:WaitForChild("CarList")
local monitorList = monitorPanel:WaitForChild("CarList")
local garageTemplate = screen:WaitForChild("GarageRowTemplate")
local monitorTemplate = screen:WaitForChild("MonitorRowTemplate")
local gachaPanel = screen:WaitForChild("GachaPanel")
local spinButton = gachaPanel:WaitForChild("SpinButton")
local revealStage = gachaPanel:WaitForChild("RevealStage")
local chest = revealStage:WaitForChild("Chest")
local revealTitle = revealStage:WaitForChild("RevealTitleLabel")
local revealSub = revealStage:WaitForChild("RevealSubLabel")
local flashOverlay = revealStage:WaitForChild("FlashOverlay")
local oddsLabel = gachaPanel:WaitForChild("OddsLabel")
local pityEpicLabel = gachaPanel:WaitForChild("PityEpicLabel")
local pityLegendaryLabel = gachaPanel:WaitForChild("PityLegendaryLabel")
local statusLabel = gachaPanel:WaitForChild("StatusLabel")
local garageCountLabel = gachaPanel:WaitForChild("GarageCountLabel")
local welcomePopup = screen:WaitForChild("WelcomeBackPopup")
local welcomeMessage = welcomePopup:WaitForChild("MessageLabel")
local welcomeShown = false
local welcomeHideToken = 0
garageTemplate.Visible = false; monitorTemplate.Visible = false; garagePanel.Visible = false; monitorPanel.Visible = false; gachaPanel.Visible = false
local remotes = ReplicatedStorage:WaitForChild("RacingTycoonRemotes")
local stateUpdated = remotes:WaitForChild("StateUpdated")
local actionRequest = remotes:WaitForChild("ActionRequest")
local panelOpened = remotes:WaitForChild("PanelOpened")
local fxEvent = remotes:WaitForChild("FxEvent")
local ORANGE_LIGHT = Color3.fromRGB(255,208,63); local INK = Color3.fromRGB(18,20,25); local WHITE = Color3.fromRGB(244,246,250)
local DISABLED = Color3.fromRGB(82,88,99); local GREEN = Color3.fromRGB(111,226,163); local ORANGE = Color3.fromRGB(255,140,50); local CYAN = Color3.fromRGB(97,210,245)
local BUTTON_OFF = Color3.fromRGB(54,59,68); local TEXT_OFF = Color3.fromRGB(155,162,174)
local STATUS_COLORS = { active=Color3.fromRGB(111,226,163), launching=Color3.fromRGB(134,196,255), parked=Color3.fromRGB(255,208,63), upgrading=Color3.fromRGB(255,208,63), recalling=Color3.fromRGB(255,208,63), queued=Color3.fromRGB(255,208,63) }
local STATUS_TEXT = { active="ON TRACK", launching="LAUNCHING", parked="IN GARAGE", upgrading="UPGRADING", recalling="RETURNING", queued="QUEUED" }
local current = { claimed=false, cash=0, incomePerSec=0, activeCarCount=0, cars={}, padBusy=nil, storage="session", pityEpic=0, pityLegendary=0, spinCost=Shared.SPIN_COST, lastSpin=nil, hasGarage=false, playerHasLot=false, notice="", buys=0, rebirths=0, rebirthMultiplier=1, rebirthCost=0, canRebirth=false, dailyStreak=0, dailyAvailable=false, dailyReward=0, quests={}, leaderboard={}, tutorialStep=99, tutorialText="", collection={}, maxCars=Shared.MAX_CARS, passes={cash2x=false, slots=false, auto=false, vip=false}, shop={items={}, oddsText="", paidRandomRestricted=false}, boostSeconds=0, incomeMultiplier=1 }
local lastSpinSequence = 0
local stateReceived = false
local spinPending = false
local revealActive = false
local buyQty = 1

local function carLabel(car)
	local tier = Shared.TIER_BY_INDEX[car.tier] or Shared.TIERS[1]
	local number = tostring(car.id):gsub("^%a+", "")
	return tier.shortName .. " #" .. (number ~= "" and number or "1")
end

local function spawnFloatText(position, text, fillColor, strokeColor, hostName, guiName)
	local host = Instance.new("Part"); host.Name = hostName; host.Anchored = true; host.CanCollide = false; host.CanTouch = false; host.CanQuery = false; host.Transparency = 1; host.Size = Vector3.new(0.2,0.2,0.2); host.CFrame = CFrame.new(position); host.Parent = workspace
	local billboard = Instance.new("BillboardGui"); billboard.Name = guiName; billboard.Adornee = host; billboard.AlwaysOnTop = false; billboard.LightInfluence = 1; billboard.MaxDistance = 400; billboard.Size = UDim2.fromScale(0.7,0.25); billboard.StudsOffset = Vector3.new(0,0.4,0); billboard.Parent = host
	local label = Instance.new("TextLabel"); label.Name = "TextLabel"; label.Size = UDim2.fromScale(1,1); label.BackgroundTransparency = 1; label.Text = text; label.Font = Enum.Font.FredokaOne; label.TextScaled = true; label.TextColor3 = fillColor; label.TextStrokeColor3 = strokeColor; label.TextStrokeTransparency = 0; label.Parent = billboard
	local stroke = Instance.new("UIStroke"); stroke.Color = Color3.fromRGB(26,20,68); stroke.Thickness = 3; stroke.Transparency = 0; stroke.Parent = label
	TweenService:Create(billboard, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.fromScale(6.0,1.9) }):Play()
	TweenService:Create(billboard, TweenInfo.new(0.72, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, 0.32), { StudsOffset = Vector3.new(0,2.6,0) }):Play()
	TweenService:Create(label, TweenInfo.new(0.52, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.58), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	TweenService:Create(stroke, TweenInfo.new(0.52, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.58), { Transparency = 1 }):Play()
	task.delay(1.25, function() if host.Parent then host:Destroy() end end)
end

local function spawnUpgradeBurst(position)
	local host = Instance.new("Part"); host.Name = "UpgradeBurstHost"; host.Anchored = true; host.CanCollide = false; host.CanTouch = false; host.CanQuery = false; host.Transparency = 1; host.Size = Vector3.new(0.2,0.2,0.2); host.CFrame = CFrame.new(position); host.Parent = workspace
	local emitter = Instance.new("ParticleEmitter"); emitter.Color = ColorSequence.new(Color3.fromRGB(255,235,100), Color3.fromRGB(155,100,255)); emitter.LightEmission = 1
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0,0.55), NumberSequenceKeypoint.new(1,0) }); emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0,0), NumberSequenceKeypoint.new(1,1) }); emitter.Lifetime = NumberRange.new(0.45,0.9); emitter.Speed = NumberRange.new(9,19); emitter.SpreadAngle = Vector2.new(180,180); emitter.Rate = 140; emitter.Enabled = true; emitter.Parent = host
	task.delay(0.35, function() emitter.Enabled = false end); task.delay(1.4, function() if host.Parent then host:Destroy() end end)
end

local function clearRows(list)
	for _, child in ipairs(list:GetChildren()) do if child:IsA("Frame") then child:Destroy() end end
end
local function styleRowStroke(row, car)
	local tier = Shared.TIER_BY_INDEX[car.tier] or Shared.TIERS[1]; local stroke = row:FindFirstChild("RowStroke"); if stroke then stroke.Color = tier.color end
end
local function styleActionButton(button, enabled, text, enabledColor)
	button.Active = enabled; button.AutoButtonColor = enabled; button.Selectable = enabled; button:SetAttribute("Enabled", enabled); button.Text = text; button.BackgroundColor3 = enabled and enabledColor or BUTTON_OFF; button.TextColor3 = enabled and INK or TEXT_OFF
end

local function rebuildGarage()
	local oldScroll = garageList.CanvasPosition.Y; clearRows(garageList)
	if #current.cars == 0 then return end
	for i, car in ipairs(current.cars) do
		local row = garageTemplate:Clone(); row.Name = "GarageRow_" .. tostring(car.id); row.Visible = true; row.LayoutOrder = i; styleRowStroke(row, car)
		local queueCount = tonumber(car.queueCount) or 0
		row:FindFirstChild("NameLabel").Text = string.format("%s  Lv %d", carLabel(car), car.level or 1)
		local status = row:FindFirstChild("StatusLabel"); status.Text = STATUS_TEXT[car.status] or tostring(car.status or ""); status.TextColor3 = STATUS_COLORS[car.status] or WHITE
		row:FindFirstChild("StatsLabel").Text = string.format("Speed %.1f  |  %s/lap  |  %s/sec", tonumber(car.speed) or 0, Shared.money(car.income or 0), Shared.money(car.incomePerSec or 0))
		local detailText = string.format("Laps %d  |  Earned %s", car.laps or 0, Shared.money(car.totalEarned or 0))
		if queueCount > 0 then detailText = detailText .. string.format("  |  Queued %d", queueCount) end
		detailText = detailText .. string.format("  |  Sell %s", Shared.money(car.sellValue or 0))
		row:FindFirstChild("DetailLabel").Text = detailText
		local speedButton = row:FindFirstChild("SpeedButton"); local incomeButton = row:FindFirstChild("IncomeButton")
		local qty = buyQty
		local incomeCost = tonumber(car.incomeCost) or Shared.upgradeCostFor(car, "income")
		local speedCost = tonumber(car.speedCost) or Shared.upgradeCostFor(car, "speed")
		local incomeLevels = 1
		local speedLevels = 1
		if qty >= 5 then
			incomeCost = tonumber(car.incomeCost5) or incomeCost * 5
			speedCost = tonumber(car.speedCost5) or speedCost
			incomeLevels = tonumber(car.incomeCost5Count) or 5
			speedLevels = tonumber(car.speedCost5Count) or 1
		end
		local busy = car.status == "launching" or car.status == "recalling" or car.status == "upgrading"
		local padOther = current.padBusy ~= nil and current.padBusy ~= car.id
		local baseOk = current.claimed and not busy and not padOther
		local canAffordIncome = current.cash + 0.0001 >= incomeCost
		local canAffordSpeed = current.cash + 0.0001 >= speedCost
		local speedMaxed = speedCost <= 0
		speedButton:SetAttribute("CarId", car.id); speedButton:SetAttribute("Action", "upgrade_speed"); speedButton:SetAttribute("Count", qty)
		incomeButton:SetAttribute("CarId", car.id); incomeButton:SetAttribute("Action", "upgrade_income"); incomeButton:SetAttribute("Count", qty)
		local speedText = speedMaxed and "SPEED MAX" or ((qty >= 5 and string.format("SPEED x%d  %s", speedLevels, Shared.money(speedCost))) or ("SPEED  " .. Shared.money(speedCost)))
		local incomeText = (qty >= 5 and string.format("INCOME x%d  %s", incomeLevels, Shared.money(incomeCost))) or ("INCOME  " .. Shared.money(incomeCost))
		if busy then speedText = "BUSY..."; incomeText = "BUSY..." end
		styleActionButton(speedButton, baseOk and not speedMaxed and canAffordSpeed, speedText, GREEN)
		styleActionButton(incomeButton, baseOk and canAffordIncome, incomeText, ORANGE)
		speedButton.Activated:Connect(function() if not speedButton.Active then return end; actionRequest:FireServer("upgrade_speed", car.id, tonumber(speedButton:GetAttribute("Count")) or 1) end)
		incomeButton.Activated:Connect(function() if not incomeButton.Active then return end; actionRequest:FireServer("upgrade_income", car.id, tonumber(incomeButton:GetAttribute("Count")) or 1) end)
		row.Parent = garageList
	end
	task.defer(function() if garageList.Parent then garageList.CanvasPosition = Vector2.new(0, oldScroll) end end)
end

local function rebuildMonitor()
	local oldScroll = monitorList.CanvasPosition.Y; clearRows(monitorList)
	if #current.cars == 0 then return end
	for i, car in ipairs(current.cars) do
		local row = monitorTemplate:Clone(); row.Name = "MonitorRow_" .. tostring(car.id); row.Visible = true; row.LayoutOrder = i; styleRowStroke(row, car)
		row:FindFirstChild("NameLabel").Text = string.format("%s  Lv %d", carLabel(car), car.level or 1)
		local status = row:FindFirstChild("StatusLabel"); status.Text = STATUS_TEXT[car.status] or tostring(car.status or ""); status.TextColor3 = STATUS_COLORS[car.status] or WHITE
		row:FindFirstChild("StatsLabel").Text = string.format("Speed %.1f  |  Laps %d", tonumber(car.speed) or 0, car.laps or 0)
		row:FindFirstChild("EarnLabel").Text = string.format("%s/lap  |  %s/sec  |  Earned %s", Shared.money(car.income or 0), Shared.money(car.incomePerSec or 0), Shared.money(car.totalEarned or 0))
		local manage = row:FindFirstChild("ManageButton"); manage:SetAttribute("CarId", car.id)
		local padAvailable = current.padBusy == nil or current.padBusy == car.id
		if car.status == "active" or car.status == "launching" then manage:SetAttribute("Action", "recall"); styleActionButton(manage, current.claimed and padAvailable, padAvailable and "RECALL TO GARAGE" or "GARAGE BUSY", CYAN)
		elseif car.status == "parked" then manage:SetAttribute("Action", "launch"); styleActionButton(manage, current.claimed and padAvailable, padAvailable and "LAUNCH TO TRACK" or "GARAGE BUSY", GREEN)
		elseif car.status == "upgrading" then manage:SetAttribute("Action", "busy"); styleActionButton(manage, false, "UPGRADING...", CYAN)
		elseif car.status == "queued" then manage:SetAttribute("Action", "busy"); styleActionButton(manage, false, "NEXT GARAGE PASS", CYAN)
		else manage:SetAttribute("Action", "busy"); styleActionButton(manage, false, "RETURNING...", CYAN) end
		manage.Activated:Connect(function() if not manage.Active then return end; local act = manage:GetAttribute("Action"); if act == "recall" or act == "launch" then actionRequest:FireServer(act, car.id) end end)
		row.Parent = monitorList
	end
	task.defer(function() if monitorList.Parent then monitorList.CanvasPosition = Vector2.new(0, oldScroll) end end)
end

local lastRowRefresh = 0
local rowRefreshScheduled = false
local function refreshRows()
	local now = os.clock()
	if now - lastRowRefresh >= 0.25 then
		lastRowRefresh = now; rebuildGarage(); rebuildMonitor()
	elseif not rowRefreshScheduled then
		rowRefreshScheduled = true
		task.delay(0.25, function()
			rowRefreshScheduled = false; lastRowRefresh = os.clock(); rebuildGarage(); rebuildMonitor()
		end)
	end
end

local function hidePanels() garagePanel.Visible = false; monitorPanel.Visible = false; gachaPanel.Visible = false end
local function openGarage()
	if not current.hasGarage then return end
	local wasOpen = garagePanel.Visible; hidePanels(); if not wasOpen then garagePanel.Visible = true; rebuildGarage() end
end
local function openMonitor()
	if not current.hasGarage then return end; hidePanels(); monitorPanel.Visible = true; rebuildMonitor()
end

local function showWelcomeBack(reward)
	if welcomeShown then return end
	welcomeShown = true
	local seconds = math.max(0, tonumber(reward.seconds) or 0); local timeText
	if seconds >= 3600 then timeText = string.format("%dh %dm", math.floor(seconds / 3600), math.floor((seconds % 3600) / 60)) else timeText = string.format("%dm", math.max(1, math.floor(seconds / 60 + 0.5))) end
	welcomeMessage.Text = string.format("You earned %s while away for %s.", Shared.money(tonumber(reward.amount) or 0), timeText)
	welcomePopup.Visible = true; welcomePopup.Position = UDim2.new(0.5,0,0,-130)
	TweenService:Create(welcomePopup, TweenInfo.new(0.45, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Position = UDim2.new(0.5,0,0,18) }):Play()
	welcomeHideToken = welcomeHideToken + 1; local token = welcomeHideToken
	task.delay(12, function()
		if welcomeHideToken == token and welcomePopup.Visible then
			TweenService:Create(welcomePopup, TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Position = UDim2.new(0.5,0,0,-130) }):Play()
			task.wait(0.36); if welcomeHideToken == token then welcomePopup.Visible = false end
		end
	end)
end
local function updateGachaUI()
	local maxCars = current.maxCars or Shared.MAX_CARS
	local cost = current.spinCost or Shared.SPIN_COST
	local owned = #current.cars
	garageCountLabel.Text = string.format("%d / %d CARS IN GARAGE", owned, maxCars)
	pityEpicLabel.Text = string.format("EPIC+ GUARANTEED IN %d BUYS", math.max(0, Shared.PITY_EPIC - (current.pityEpic or 0)))
	pityLegendaryLabel.Text = string.format("LEGENDARY+ GUARANTEED IN %d BUYS", math.max(0, Shared.PITY_LEGENDARY - (current.pityLegendary or 0)))
	local boostText = current.boostSeconds > 0 and string.format(" | BOOST x2 %dm left", math.ceil(current.boostSeconds / 60)) or ""
	oddsLabel.Text = string.format("ODDS: %s\nPity: Epic+ in %d buys, Legendary+ in %d buys | Income x%.2f%s", Shared.oddsLine(), math.max(0, Shared.PITY_EPIC - (current.pityEpic or 0)), math.max(0, Shared.PITY_LEGENDARY - (current.pityLegendary or 0)), current.incomeMultiplier, boostText)
	local busy = spinPending or revealActive
	local canSpin = current.claimed and current.hasGarage and not busy and current.padBusy == nil and owned < maxCars and current.cash + 0.0001 >= cost
	spinButton.Active = canSpin; spinButton.AutoButtonColor = canSpin; spinButton.Selectable = canSpin
	spinButton.Text = busy and "DRAWING..." or string.format("BUY RANDOM CAR  %s", Shared.money(cost))
	spinButton.BackgroundColor3 = canSpin and Color3.fromRGB(255,208,63) or BUTTON_OFF
	spinButton.TextColor3 = canSpin and INK or TEXT_OFF
	if not current.claimed or not current.hasGarage then statusLabel.Text = "Claim a lot and garage first!"
	elseif owned >= maxCars then statusLabel.Text = string.format("Garage full (%d cars). Upgrade, race or sell a car - no more buys.", maxCars)
	elseif busy then statusLabel.Text = "The dealership is drawing your car..."
	elseif current.padBusy ~= nil then statusLabel.Text = "Garage pad is busy - finish the car in your garage first."
	elseif current.cash + 0.0001 < cost then statusLabel.Text = string.format("You need %s more cash to buy a randomized car.", Shared.money(cost - current.cash))
	else statusLabel.Text = string.format("Buy a randomized car for %s. Price rises 8%% per buy. %d/%d cars.", Shared.money(cost), owned, maxCars) end
end

local function spawnRevealBurst(color, strong)
	local offsets = { Vector3.zero }
	if strong then offsets = { Vector3.zero, Vector3.new(-5,0,2), Vector3.new(5,0,2) } end
	for _, offset in ipairs(offsets) do
		local host = Instance.new("Part"); host.Name = "RevealBurstHost"; host.Anchored = true; host.CanCollide = false; host.CanTouch = false; host.CanQuery = false; host.Transparency = 1; host.Size = Vector3.new(0.2,0.2,0.2); host.CFrame = CFrame.new(Vector3.new(0,5.6,-6.5) + offset); host.Parent = workspace
		local emitter = Instance.new("ParticleEmitter"); emitter.Color = ColorSequence.new(color); emitter.LightEmission = 1; emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, strong and 1.0 or 0.7), NumberSequenceKeypoint.new(1, 0) }); emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }); emitter.Lifetime = NumberRange.new(0.6, 1.1); emitter.Speed = NumberRange.new(14, strong and 34 or 24); emitter.SpreadAngle = Vector2.new(180, 180); emitter.Acceleration = Vector3.new(0, -8, 0); emitter.Rate = strong and 220 or 130; emitter.Enabled = true; emitter.Parent = host
		task.delay(0.4, function() emitter.Enabled = false end); task.delay(1.7, function() if host.Parent then host:Destroy() end end)
	end
end

local function playReveal(spin)
	if type(spin) ~= "table" or not current.hasGarage then revealActive = false; spinPending = false; updateGachaUI(); return end
	local tier = Shared.TIER_BY_INDEX[spin.tier] or Shared.TIERS[1]
	revealActive = true; updateGachaUI()
	revealTitle.Text = "???"; revealTitle.TextColor3 = WHITE
	revealSub.Text = "The chest is opening..."; revealSub.TextColor3 = WHITE
	revealStage.BackgroundColor3 = Color3.fromRGB(21,23,28)
	task.spawn(function()
		local started = os.clock()
		while os.clock() - started < 0.85 do
			local t = os.clock() - started
			chest.Rotation = math.sin(t * 45) * 10
			local scale = 1 + 0.08 * math.abs(math.sin(t * 18))
			chest.Size = UDim2.fromOffset(math.floor(138 * scale), math.floor(92 * scale))
			task.wait(0.025)
		end
		chest.Rotation = 0; chest.Size = UDim2.fromOffset(138, 92)
		revealStage.BackgroundColor3 = tier.color
		revealTitle.Text = tier.name; revealTitle.TextColor3 = WHITE
		revealSub.Text = string.format("Speed %d  |  %s/lap  |  LAUNCHING FROM GARAGE!", spin.speed, Shared.money(spin.income)); revealSub.TextColor3 = WHITE
		flashOverlay.BackgroundColor3 = WHITE; flashOverlay.BackgroundTransparency = 0.08
		TweenService:Create(flashOverlay, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
		TweenService:Create(revealStage, TweenInfo.new(1.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundColor3 = Color3.fromRGB(21,23,28):Lerp(tier.color, 0.3) }):Play()
		TweenService:Create(chest, TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(160, 106) }):Play()
		task.wait(0.3); TweenService:Create(chest, TweenInfo.new(0.45, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = UDim2.fromOffset(138, 92) }):Play()
		spawnRevealBurst(tier.color, spin.tier >= 6)
		spawnFloatText(Vector3.new(0, 8.6, -8.2), tier.name, tier.accent, tier.color, "RevealPopupHost", "RevealPopup")
		if spin.tier >= 6 then
			spawnRevealBurst(Color3.fromRGB(255,235,120), true)
			flashOverlay.BackgroundColor3 = tier.accent; flashOverlay.BackgroundTransparency = 0.03
			TweenService:Create(flashOverlay, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
		end
		task.wait(0.85)
		revealActive = false; updateGachaUI()
	end)
end

local function openGacha()
	local wasOpen = gachaPanel.Visible; hidePanels(); if not wasOpen then gachaPanel.Visible = true; updateGachaUI() end
end

-- ===== Phase 2 progression UI (simple panels built in code) =====
local v5Root = Instance.new("Frame")
v5Root.Name = "V5Root"; v5Root.BackgroundTransparency = 1; v5Root.Size = UDim2.fromScale(1, 1); v5Root.ZIndex = 5; v5Root.Parent = screen
local v5Panels = {}

local function makeLabel(parent, text, position, size, textSize, color, alignLeft)
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1; label.Text = text; label.Position = position; label.Size = size
	label.Font = Enum.Font.SourceSansBold; label.TextSize = textSize or 18; label.TextColor3 = color or WHITE
	label.TextWrapped = true; label.TextXAlignment = alignLeft and Enum.TextXAlignment.Left or Enum.TextXAlignment.Center
	label.TextYAlignment = Enum.TextYAlignment.Top; label.Parent = parent
	return label
end

local function makeBtn(parent, text, position, size, color)
	local button = Instance.new("TextButton")
	button.Text = text; button.Position = position; button.Size = size
	button.Font = Enum.Font.FredokaOne; button.TextSize = 16; button.TextColor3 = INK
	button.BackgroundColor3 = color or ORANGE_LIGHT; button.BorderSizePixel = 0; button.AutoButtonColor = true
	button.Parent = parent
	return button
end

local menu = Instance.new("Frame")
menu.Name = "V5Menu"; menu.BackgroundTransparency = 1; menu.Size = UDim2.new(0, 782, 0, 38); menu.Position = UDim2.new(0.5, -391, 0, 10); menu.ZIndex = 7; menu.Parent = v5Root
local menuLayout = Instance.new("UIListLayout"); menuLayout.FillDirection = Enum.FillDirection.Horizontal; menuLayout.Padding = UDim.new(0, 6); menuLayout.SortOrder = Enum.SortOrder.LayoutOrder; menuLayout.Parent = menu

local noticeLabel = makeLabel(v5Root, "", UDim2.new(0.5, -330, 0, 50), UDim2.new(0, 660, 0, 22), 16, WHITE, false)
noticeLabel.ZIndex = 7

local tutorialFrame = Instance.new("Frame")
tutorialFrame.Name = "V5Tutorial"; tutorialFrame.BackgroundColor3 = Color3.fromRGB(24, 27, 34); tutorialFrame.BorderSizePixel = 0
tutorialFrame.Size = UDim2.new(0, 660, 0, 36); tutorialFrame.Position = UDim2.new(0.5, -330, 0, 76); tutorialFrame.Visible = false; tutorialFrame.ZIndex = 7; tutorialFrame.Parent = v5Root
local tutorialLabel = makeLabel(tutorialFrame, "", UDim2.new(0, 12, 0, 4), UDim2.new(1, -90, 1, -8), 16, ORANGE_LIGHT, true)
local tutorialSkip = makeBtn(tutorialFrame, "SKIP", UDim2.new(1, -74, 0, 5), UDim2.new(0, 64, 0, 26), DISABLED)
tutorialSkip.TextColor3 = WHITE
tutorialSkip.Activated:Connect(function() actionRequest:FireServer("tutorial_skip", "") end)

local function hideV5Panels(except)
	for _, panel in ipairs(v5Panels) do
		if panel ~= except then panel.Visible = false end
	end
end

local function makePanelBase(name, title, width, height)
	local panel = Instance.new("Frame")
	panel.Name = name
	panel.Size = UDim2.new(0, width or 420, 0, height or 380)
	panel.Position = UDim2.new(0.5, -(width or 420) / 2, 0.5, -(height or 380) / 2)
	panel.BackgroundColor3 = Color3.fromRGB(24, 27, 34); panel.BorderSizePixel = 0; panel.Visible = false; panel.ZIndex = 6; panel.Parent = v5Root
	makeLabel(panel, title, UDim2.new(0, 14, 0, 8), UDim2.new(1, -90, 0, 34), 22, ORANGE_LIGHT, true)
	local close = makeBtn(panel, "X", UDim2.new(1, -62, 0, 8), UDim2.new(0, 50, 0, 28), ORANGE_LIGHT)
	close.Activated:Connect(function() panel.Visible = false end)
	table.insert(v5Panels, panel)
	return panel
end

local function togglePanel(panel)
	local was = panel.Visible
	hideV5Panels(panel)
	panel.Visible = not was
end

-- Confirm popup (needed before selling and rebirth)
local confirmFrame = Instance.new("Frame")
confirmFrame.Name = "V5Confirm"; confirmFrame.Size = UDim2.new(0, 360, 0, 170); confirmFrame.Position = UDim2.new(0.5, -180, 0.5, -85)
confirmFrame.BackgroundColor3 = Color3.fromRGB(24, 27, 34); confirmFrame.BorderSizePixel = 0; confirmFrame.Visible = false; confirmFrame.ZIndex = 40; confirmFrame.Parent = screen
local confirmLabel = makeLabel(confirmFrame, "", UDim2.new(0, 16, 0, 14), UDim2.new(1, -32, 0, 84), 18, WHITE, false)
confirmLabel.ZIndex = 41
local confirmYes = makeBtn(confirmFrame, "CONFIRM", UDim2.new(0, 24, 1, -56), UDim2.new(0, 148, 0, 38), GREEN)
local confirmNo = makeBtn(confirmFrame, "CANCEL", UDim2.new(1, -172, 1, -56), UDim2.new(0, 148, 0, 38), DISABLED)
confirmYes.ZIndex = 41; confirmNo.ZIndex = 41; confirmNo.TextColor3 = WHITE
local confirmAction = nil
confirmYes.Activated:Connect(function()
	local fn = confirmAction; confirmAction = nil; confirmFrame.Visible = false
	if fn then fn() end
end)
confirmNo.Activated:Connect(function() confirmAction = nil; confirmFrame.Visible = false end)
local function showConfirm(text, onYes)
	confirmLabel.Text = text; confirmAction = onYes; confirmFrame.Visible = true
end

-- Simple text panels: daily, index, ranks, rebirth
local dailyPanel = makePanelBase("V5Daily", "DAILY REWARD", 420, 300)
local dailyBody = makeLabel(dailyPanel, "", UDim2.new(0, 16, 0, 50), UDim2.new(1, -32, 1, -110), 18, WHITE, true)
local dailyButton = makeBtn(dailyPanel, "CLAIM", UDim2.new(0.5, -100, 1, -50), UDim2.new(0, 200, 0, 36), GREEN)

local indexPanel = makePanelBase("V5Index", "CAR COLLECTION", 440, 380)
local indexBody = makeLabel(indexPanel, "", UDim2.new(0, 16, 0, 50), UDim2.new(1, -32, 1, -66), 17, WHITE, true)

local ranksPanel = makePanelBase("V5Ranks", "LEADERBOARD", 440, 380)
local ranksBody = makeLabel(ranksPanel, "", UDim2.new(0, 16, 0, 50), UDim2.new(1, -32, 1, -66), 17, WHITE, true)

local rebirthPanel = makePanelBase("V5Rebirth", "REBIRTH", 440, 330)
local rebirthBody = makeLabel(rebirthPanel, "", UDim2.new(0, 16, 0, 50), UDim2.new(1, -32, 1, -110), 17, WHITE, true)
local rebirthButton = makeBtn(rebirthPanel, "REBIRTH", UDim2.new(0.5, -100, 1, -50), UDim2.new(0, 200, 0, 36), ORANGE_LIGHT)

-- Scroll row panels: sell and quests
local function makeScrollPanel(name, title, height)
	local panel = makePanelBase(name, title, 440, height or 380)
	local scroll = Instance.new("ScrollingFrame")
	scroll.Name = "Rows"; scroll.BackgroundTransparency = 1; scroll.BorderSizePixel = 0
	scroll.Position = UDim2.new(0, 12, 0, 48); scroll.Size = UDim2.new(1, -30, 1, -60)
	scroll.CanvasSize = UDim2.new(0, 0, 0, 0); scroll.ScrollBarThickness = 6; scroll.ZIndex = 7; scroll.Parent = panel
	local layout = Instance.new("UIListLayout"); layout.Padding = UDim.new(0, 6); layout.SortOrder = Enum.SortOrder.LayoutOrder; layout.Parent = scroll
	return panel, scroll
end

local sellPanel, sellScroll = makeScrollPanel("V5Sell", "SELL CARS", 400)
local sellEmpty = makeLabel(sellPanel, "No cars yet.", UDim2.new(0.5, -150, 0.5, -10), UDim2.new(0, 300, 0, 30), 18, TEXT_OFF, false)

local questsPanel, questsScroll = makeScrollPanel("V5Quests", "DAILY QUESTS", 300)
local shopPanel, shopScroll = makeScrollPanel("V5Shop", "SHOP", 470)
local shopOdds = makeLabel(shopPanel, "", UDim2.new(0, 14, 0, 48), UDim2.new(1, -28, 0, 96), 14, ORANGE_LIGHT, true)
shopOdds.ZIndex = 7
shopScroll.Position = UDim2.new(0, 12, 0, 150); shopScroll.Size = UDim2.new(1, -30, 1, -162)
local vipBadge = makeLabel(v5Root, "", UDim2.new(0.5, 262, 0, 52), UDim2.new(0, 130, 0, 22), 18, Color3.fromRGB(255, 208, 63), true)
vipBadge.ZIndex = 8

local function clearScroll(scroll)
	for _, child in ipairs(scroll:GetChildren()) do
		if child:IsA("Frame") then child:Destroy() end
	end
end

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

local function rebuildSell()
	clearScroll(sellScroll)
	local cars = current.cars or {}
	sellEmpty.Visible = #cars == 0
	local layoutCount = 0
	for i, car in ipairs(cars) do
		local row = Instance.new("Frame"); row.Name = "SellRow_" .. tostring(car.id); row.Size = UDim2.new(1, -8, 0, 42); row.BackgroundColor3 = Color3.fromRGB(36, 40, 50); row.BorderSizePixel = 0; row.LayoutOrder = i; row.ZIndex = 8; row.Parent = sellScroll
		local tier = Shared.TIER_BY_INDEX[car.tier] or Shared.TIERS[1]
		local label = makeLabel(row, string.format("%s  Lv %d  -  %s  -  Sell %s", carLabel(car), car.level or 1, STATUS_TEXT[car.status] or tostring(car.status or ""), Shared.money(car.sellValue or 0)), UDim2.new(0, 10, 0, 4), UDim2.new(1, -110, 1, -8), 15, WHITE, true)
		label.ZIndex = 9
		local sellBtn = makeBtn(row, "SELL", UDim2.new(1, -88, 0, 6), UDim2.new(0, 80, 0, 30), ORANGE_LIGHT)
		sellBtn.ZIndex = 9
		local canSell = #cars > 1 and car.status == "parked" and (tonumber(car.queueCount) or 0) == 0
		sellBtn.Active = canSell; sellBtn.AutoButtonColor = canSell
		if #cars <= 1 then sellBtn.Text = "LAST" elseif car.status ~= "parked" then sellBtn.Text = "RECALL" end
		sellBtn.BackgroundColor3 = canSell and ORANGE_LIGHT or BUTTON_OFF
		sellBtn.TextColor3 = canSell and INK or TEXT_OFF
		local carId = car.id; local value = Shared.money(car.sellValue or 0); local nameText = carLabel(car)
		sellBtn.Activated:Connect(function()
			if not canSell then return end
			showConfirm(string.format("Sell %s for %s? You cannot undo this.", nameText, value), function() actionRequest:FireServer("sell", carId) end)
		end)
		layoutCount = layoutCount + 1
	end
	sellScroll.CanvasSize = UDim2.new(0, 0, 0, math.max(0, layoutCount * 48))
end

local function rebuildQuests()
	clearScroll(questsScroll)
	local quests = current.quests or {}
	for i, quest in ipairs(quests) do
		local row = Instance.new("Frame"); row.Name = "QuestRow_" .. tostring(quest.id); row.Size = UDim2.new(1, -8, 0, 62); row.BackgroundColor3 = Color3.fromRGB(36, 40, 50); row.BorderSizePixel = 0; row.LayoutOrder = i; row.ZIndex = 8; row.Parent = questsScroll
		local done = quest.claimed == true
		local ready = (not done) and (tonumber(quest.progress) or 0) >= (tonumber(quest.goal) or 0)
		local text = string.format("%s  (%d/%d)  Reward %s%s", tostring(quest.label), tonumber(quest.progress) or 0, tonumber(quest.goal) or 0, Shared.money(tonumber(quest.reward) or 0), done and "  [CLAIMED]" or "")
		local label = makeLabel(row, text, UDim2.new(0, 10, 0, 4), UDim2.new(1, -110, 1, -8), 15, WHITE, true)
		label.ZIndex = 9
		local claimBtn = makeBtn(row, done and "DONE" or (ready and "CLAIM" or "OPEN"), UDim2.new(1, -88, 0, 16), UDim2.new(0, 80, 0, 30), GREEN)
		claimBtn.ZIndex = 9
		claimBtn.Active = ready; claimBtn.AutoButtonColor = ready
		claimBtn.BackgroundColor3 = ready and GREEN or BUTTON_OFF
		claimBtn.TextColor3 = ready and INK or TEXT_OFF
		local questId = tostring(quest.id)
		claimBtn.Activated:Connect(function() if ready then actionRequest:FireServer("claim_quest", questId) end end)
	end
	questsScroll.CanvasSize = UDim2.new(0, 0, 0, #quests * 68)
end

local function updateV5Text()
	noticeLabel.Text = current.notice ~= "" and current.notice or ""
	local showTutorial = (tonumber(current.tutorialStep) or 99) < 99 and current.tutorialText ~= ""
	tutorialFrame.Visible = showTutorial
	if showTutorial then tutorialLabel.Text = current.tutorialText end
	if dailyPanel.Visible then
		dailyBody.Text = string.format("Daily streak: %d day(s)\nReward ready: %s\n\n%s", tonumber(current.dailyStreak) or 0, Shared.money(tonumber(current.dailyReward) or 0), current.dailyAvailable and "Claim it now!" or "You already claimed today. Come back tomorrow.")
		dailyButton.Active = current.dailyAvailable == true; dailyButton.AutoButtonColor = dailyButton.Active
		dailyButton.BackgroundColor3 = dailyButton.Active and GREEN or BUTTON_OFF; dailyButton.TextColor3 = dailyButton.Active and INK or TEXT_OFF
		dailyButton.Text = dailyButton.Active and "CLAIM" or "CLAIMED"
	end
	if indexPanel.Visible then
		local lines = {}
		for _, item in ipairs(current.collection or {}) do
			table.insert(lines, string.format("%s  -  %s  -  owned %d  -  sell $%s", tostring(item.name), item.discovered and "FOUND" or "LOCKED", tonumber(item.owned) or 0, tostring(item.sellBase or 0)))
		end
		indexBody.Text = table.concat(lines, "\n")
	end
	if ranksPanel.Visible then
		local lines = {}
		for i, entry in ipairs(current.leaderboard or {}) do
			table.insert(lines, string.format("%d. %s  -  earned %s  -  rebirths %d", i, tostring(entry.name), Shared.money(tonumber(entry.earned) or 0), tonumber(entry.rebirths) or 0))
		end
		if #lines == 0 then lines = { "No players yet." } end
		ranksBody.Text = table.concat(lines, "\n")
	end
	if rebirthPanel.Visible then
		rebirthBody.Text = string.format("Rebirths: %d\nIncome multiplier: x%.2f\nNext rebirth cost: %s\n\nRebirth resets cash to %s, your cars, upgrades, pity and car price. You keep your collection, quests and daily streak.", tonumber(current.rebirths) or 0, tonumber(current.rebirthMultiplier) or 1, Shared.money(tonumber(current.rebirthCost) or 0), Shared.money(Shared.STARTING_CASH))
		rebirthButton.Active = current.canRebirth == true; rebirthButton.AutoButtonColor = rebirthButton.Active
		rebirthButton.BackgroundColor3 = rebirthButton.Active and ORANGE_LIGHT or BUTTON_OFF; rebirthButton.TextColor3 = rebirthButton.Active and INK or TEXT_OFF
	end
	if shopPanel.Visible then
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
	if sellPanel.Visible and not sellRefreshScheduled then
		sellRefreshScheduled = true
		task.delay(0.2, function()
			sellRefreshScheduled = false
			if sellPanel.Visible then rebuildSell() end
		end)
	end
	if questsPanel.Visible then rebuildQuests() end
end

local function makeMenuButton(text, order, color)
	local button = makeBtn(menu, text, UDim2.new(0, 0, 0, 0), UDim2.new(0, 86, 0, 34), color or ORANGE_LIGHT)
	button.LayoutOrder = order; button.TextSize = 14
	return button
end
makeMenuButton("SELL", 1, ORANGE_LIGHT).Activated:Connect(function() if current.hasGarage then togglePanel(sellPanel); if sellPanel.Visible then rebuildSell() end end end)
makeMenuButton("DAILY", 2, ORANGE_LIGHT).Activated:Connect(function() togglePanel(dailyPanel); updateV5Text() end)
makeMenuButton("QUESTS", 3, ORANGE_LIGHT).Activated:Connect(function() togglePanel(questsPanel); if questsPanel.Visible then rebuildQuests() end end)
makeMenuButton("INDEX", 4, ORANGE_LIGHT).Activated:Connect(function() togglePanel(indexPanel); updateV5Text() end)
makeMenuButton("RANKS", 5, ORANGE_LIGHT).Activated:Connect(function() togglePanel(ranksPanel); updateV5Text() end)
makeMenuButton("REBIRTH", 6, ORANGE_LIGHT).Activated:Connect(function() togglePanel(rebirthPanel); updateV5Text() end)
local qtyButton = makeMenuButton("BUY x1", 7, CYAN)
qtyButton.TextColor3 = INK
qtyButton.Activated:Connect(function()
	buyQty = buyQty == 1 and 5 or 1
	qtyButton.Text = buyQty == 1 and "BUY x1" or "BUY x5"
	refreshRows()
end)
makeMenuButton("SHOP", 8, ORANGE_LIGHT).Activated:Connect(function()
	togglePanel(shopPanel)
	if shopPanel.Visible then
		updateShopText()
		local k = shopKey()
		if k ~= shopRefreshKey then shopRefreshKey = k; rebuildShop() end
		actionRequest:FireServer("shop_policy", "")
	end
end)
dailyButton.Activated:Connect(function() if dailyButton.Active then actionRequest:FireServer("claim_daily", "") end end)
rebirthButton.Activated:Connect(function()
	if not rebirthButton.Active then return end
	showConfirm(string.format("Rebirth for %s? Cash resets to %s and cars+upgrades reset. Income becomes x%.2f.", Shared.money(tonumber(current.rebirthCost) or 0), Shared.money(Shared.STARTING_CASH), 1 + Shared.REBIRTH_INCOME_BONUS * ((tonumber(current.rebirths) or 0) + 1)), function() actionRequest:FireServer("rebirth", "") end)
end)

local function applyState(snapshot)
	if type(snapshot) ~= "table" then return end
	current.claimed = snapshot.claimed == true; current.cash = tonumber(snapshot.cash) or 0; current.incomePerSec = tonumber(snapshot.incomePerSec) or 0; current.activeCarCount = tonumber(snapshot.activeCarCount) or 0; current.cars = snapshot.cars or {}; current.padBusy = snapshot.padBusy; current.storage = tostring(snapshot.storage or "session"); current.pityEpic = tonumber(snapshot.pityEpic) or 0; current.pityLegendary = tonumber(snapshot.pityLegendary) or 0; current.spinCost = tonumber(snapshot.spinCost) or Shared.SPIN_COST; current.lastSpin = snapshot.lastSpin; current.hasGarage = snapshot.hasGarage == true; current.playerHasLot = snapshot.playerHasLot == true; current.notice = tostring(snapshot.notice or "")
	current.buys = tonumber(snapshot.buys) or 0
	current.rebirths = tonumber(snapshot.rebirths) or 0
	current.rebirthMultiplier = tonumber(snapshot.rebirthMultiplier) or 1
	current.rebirthCost = tonumber(snapshot.rebirthCost) or 0
	current.canRebirth = snapshot.canRebirth == true
	current.dailyStreak = tonumber(snapshot.dailyStreak) or 0
	current.dailyAvailable = snapshot.dailyAvailable == true
	current.dailyReward = tonumber(snapshot.dailyReward) or 0
	current.quests = snapshot.quests or {}
	current.leaderboard = snapshot.leaderboard or {}
	current.tutorialStep = tonumber(snapshot.tutorialStep) or 99
	current.tutorialText = tostring(snapshot.tutorialText or "")
	current.collection = snapshot.collection or {}
	current.maxCars = tonumber(snapshot.maxCars) or Shared.MAX_CARS
	current.passes = snapshot.passes or { cash2x=false, slots=false, auto=false, vip=false }
	current.shop = snapshot.shop or { items={}, oddsText="", paidRandomRestricted=false }
	current.boostSeconds = tonumber(snapshot.boostSeconds) or 0
	current.incomeMultiplier = tonumber(snapshot.incomeMultiplier) or 1
	local incomingSequence = tonumber(snapshot.spinSequence) or 0
	if not stateReceived then stateReceived = true; if incomingSequence > lastSpinSequence then lastSpinSequence = incomingSequence end end
	cashLabel.Text = Shared.money(current.cash); incomeLabel.Text = Shared.money(current.incomePerSec); activeLabel.Text = tostring(current.activeCarCount)
	openButton.Active = current.hasGarage; openButton.AutoButtonColor = current.hasGarage; openButton.Selectable = current.hasGarage; openButton.Text = current.hasGarage and "GARAGE" or "CLAIM A LOT"; openButton.TextColor3 = current.hasGarage and INK or WHITE; openButton.BackgroundColor3 = current.hasGarage and ORANGE_LIGHT or DISABLED
	openDriversButton.Active = current.hasGarage; openDriversButton.AutoButtonColor = current.hasGarage; openDriversButton.Selectable = current.hasGarage; openDriversButton.Text = "DRIVERS"; openDriversButton.TextColor3 = current.hasGarage and INK or WHITE; openDriversButton.BackgroundColor3 = current.hasGarage and WHITE or DISABLED
	local storageText = garagePanel:FindFirstChild("StorageLabel")
	if storageText then
		if current.storage == "datastore" then storageText.Text = "CLOUD SAVE ON"; storageText.TextColor3 = GREEN
		elseif current.storage == "local-bridge" then storageText.Text = "LOCAL TEST SAVE ON"; storageText.TextColor3 = Color3.fromRGB(97,210,245)
		elseif current.storage == "load-failed" then storageText.Text = "SAVE LOAD FAILED - NOT SAVING"; storageText.TextColor3 = Color3.fromRGB(255,120,120)
		else storageText.Text = "STUDIO PREVIEW - SESSION ONLY"; storageText.TextColor3 = Color3.fromRGB(189,181,165) end
	end
	local monitorStorage = monitorPanel:FindFirstChild("StorageLabel"); if monitorStorage then monitorStorage.Text = storageText and storageText.Text or "" end
	if not current.claimed then hidePanels() end
	refreshRows()
	local spin = snapshot.lastSpin
	if type(spin) == "table" and tonumber(spin.sequence) and spin.sequence > lastSpinSequence then
		lastSpinSequence = spin.sequence
		spinPending = false
		playReveal(spin)
	end
	spinPending = false
	updateGachaUI()
	refreshV5UI()
	if type(snapshot.offlineReward) == "table" and (tonumber(snapshot.offlineReward.amount) or 0) > 0 then showWelcomeBack(snapshot.offlineReward) end
	if type(snapshot.reward) == "table" then
		local reward = snapshot.reward; local amount = tonumber(reward.amount); local position = reward.position
		if amount and amount > 0 and typeof(position) == "Vector3" then spawnFloatText(position, "+" .. Shared.money(amount), Color3.fromRGB(255,226,88), Color3.fromRGB(255,103,26), "LapPopupHost", "LapPopup") end
	end
end

stateUpdated.OnClientEvent:Connect(applyState)
panelOpened.OnClientEvent:Connect(function(panel) if panel == "upgrade" then openGarage() elseif panel == "monitor" then openMonitor() elseif panel == "gacha" then openGacha() end end)
fxEvent.OnClientEvent:Connect(function(payload)
	if type(payload) ~= "table" or payload.type ~= "upgrade" then return end
	local position = payload.position; if typeof(position) ~= "Vector3" then return end
	spawnFloatText(position, "+LVL", Color3.fromRGB(255,241,112), Color3.fromRGB(255,130,30), "UpgradePopupHost", "UpgradePopup")
	spawnUpgradeBurst(position)
end)
openButton.Activated:Connect(openGarage)
garagePanel:WaitForChild("CloseButton").Activated:Connect(function() garagePanel.Visible = false end)
monitorPanel:WaitForChild("CloseButton").Activated:Connect(function() monitorPanel.Visible = false end)
openDriversButton.Activated:Connect(function() openMonitor() end)
gachaPanel:WaitForChild("CloseButton").Activated:Connect(function() gachaPanel.Visible = false end)
spinButton.Activated:Connect(function()
	if not spinButton.Active then return end
	spinPending = true; updateGachaUI(); actionRequest:FireServer("spin", "")
	task.delay(3, function() if spinPending then spinPending = false; updateGachaUI() end end)
end)
welcomePopup:WaitForChild("CloseButton").Activated:Connect(function() welcomeHideToken = welcomeHideToken + 1; welcomePopup.Visible = false end)
