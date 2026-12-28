-- Racing Tycoon v3 client — compact HUD, Garage/Upgrades panel, Monitor Drivers panel, FX.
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
local current = { claimed=false, cash=0, incomePerSec=0, activeCarCount=0, cars={}, padBusy=nil, storage="session", pityEpic=0, pityLegendary=0, spinCost=Shared.SPIN_COST, lastSpin=nil, hasGarage=false, playerHasLot=false, notice="" }
local lastSpinSequence = 0
local stateReceived = false
local spinPending = false
local revealActive = false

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
		row:FindFirstChild("NameLabel").Text = string.format("%s  Lv %d", carLabel(car), car.level or 1)
		local status = row:FindFirstChild("StatusLabel"); status.Text = STATUS_TEXT[car.status] or tostring(car.status or ""); status.TextColor3 = STATUS_COLORS[car.status] or WHITE
		row:FindFirstChild("StatsLabel").Text = string.format("Speed %.1f  |  %s/lap  |  %s/sec", tonumber(car.speed) or 0, Shared.money(car.income or 0), Shared.money(car.incomePerSec or 0))
		row:FindFirstChild("DetailLabel").Text = string.format("Laps %d  |  Earned %s", car.laps or 0, Shared.money(car.totalEarned or 0))
		local speedButton = row:FindFirstChild("SpeedButton"); local incomeButton = row:FindFirstChild("IncomeButton")
		local cost = tonumber(car.upgradeCost) or Shared.upgradeCost(car); local busy = car.status == "launching" or car.status == "recalling" or car.status == "upgrading" or car.status == "queued"
		local padOther = current.padBusy ~= nil and current.padBusy ~= car.id; local canAfford = current.cash + 0.0001 >= cost
		local enabled = current.claimed and not busy and not padOther and canAfford
		speedButton:SetAttribute("CarId", car.id); speedButton:SetAttribute("Action", "upgrade_speed"); incomeButton:SetAttribute("CarId", car.id); incomeButton:SetAttribute("Action", "upgrade_income")
		local speedText = busy and "BUSY..." or ("SPEED  " .. Shared.money(cost)); local incomeText = busy and "BUSY..." or ("INCOME  " .. Shared.money(cost))
		styleActionButton(speedButton, enabled, speedText, GREEN); styleActionButton(incomeButton, enabled, incomeText, ORANGE)
		speedButton.Activated:Connect(function() if not speedButton.Active then return end; actionRequest:FireServer("upgrade_speed", car.id) end)
		incomeButton.Activated:Connect(function() if not incomeButton.Active then return end; actionRequest:FireServer("upgrade_income", car.id) end)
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
	local maxCars = Shared.MAX_CARS
	local cost = current.spinCost or Shared.SPIN_COST
	local owned = #current.cars
	garageCountLabel.Text = string.format("%d / %d CARS IN GARAGE", owned, maxCars)
	pityEpicLabel.Text = string.format("EPIC+ GUARANTEED IN %d BUYS", math.max(0, Shared.PITY_EPIC - (current.pityEpic or 0)))
	pityLegendaryLabel.Text = string.format("LEGENDARY+ GUARANTEED IN %d BUYS", math.max(0, Shared.PITY_LEGENDARY - (current.pityLegendary or 0)))
	local busy = spinPending or revealActive
	local canSpin = current.claimed and current.hasGarage and not busy and current.padBusy == nil and owned < maxCars and current.cash + 0.0001 >= cost
	spinButton.Active = canSpin; spinButton.AutoButtonColor = canSpin; spinButton.Selectable = canSpin
	spinButton.Text = busy and "DRAWING..." or string.format("BUY RANDOM CAR  %s", Shared.money(cost))
	spinButton.BackgroundColor3 = canSpin and Color3.fromRGB(255,208,63) or BUTTON_OFF
	spinButton.TextColor3 = canSpin and INK or TEXT_OFF
	if not current.claimed or not current.hasGarage then statusLabel.Text = "Claim a lot and garage first!"
	elseif owned >= maxCars then statusLabel.Text = "Garage full (10 cars). Upgrade or race your cars - no more buys."
	elseif busy then statusLabel.Text = "The dealership is drawing your car..."
	elseif current.padBusy ~= nil then statusLabel.Text = "Garage pad is busy - finish the car in your garage first."
	elseif current.cash + 0.0001 < cost then statusLabel.Text = string.format("You need %s more cash to buy a randomized car.", Shared.money(cost - current.cash))
	else statusLabel.Text = string.format("Buy a randomized car with cash. Every buy launches from your garage - %d/%d.", owned, maxCars) end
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
local function applyState(snapshot)
	if type(snapshot) ~= "table" then return end
	current.claimed = snapshot.claimed == true; current.cash = tonumber(snapshot.cash) or 0; current.incomePerSec = tonumber(snapshot.incomePerSec) or 0; current.activeCarCount = tonumber(snapshot.activeCarCount) or 0; current.cars = snapshot.cars or {}; current.padBusy = snapshot.padBusy; current.storage = tostring(snapshot.storage or "session"); current.pityEpic = tonumber(snapshot.pityEpic) or 0; current.pityLegendary = tonumber(snapshot.pityLegendary) or 0; current.spinCost = tonumber(snapshot.spinCost) or Shared.SPIN_COST; current.lastSpin = snapshot.lastSpin; current.hasGarage = snapshot.hasGarage == true; current.playerHasLot = snapshot.playerHasLot == true; current.notice = tostring(snapshot.notice or "")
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
