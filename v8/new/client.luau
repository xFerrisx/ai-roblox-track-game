-- Racing Tycoon v3 client — Turbo Arcade HUD (Phase 4b).
-- Builds one themed HUD ScreenGui in PlayerGui (old HUD ScreenGui is hidden), and wires
-- every button to the real server actions (spin, upgrade_income / upgrade_speed, sell,
-- recall, launch, prompt_pass / prompt_product, claim_daily, claim_quest, rebirth,
-- tutorial_skip). No gameplay value is decided here; the server owns all state.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local SoundService = game:GetService("SoundService")
local Debris = game:GetService("Debris")
local UserInputService = game:GetService("UserInputService")
local Shared = require(ReplicatedStorage:WaitForChild("RacingTycoonShared"))
local screen = script.Parent
if screen then screen.Enabled = false end
local remotes = ReplicatedStorage:WaitForChild("RacingTycoonRemotes")
local stateUpdated = remotes:WaitForChild("StateUpdated")
local actionRequest = remotes:WaitForChild("ActionRequest")
local panelOpened = remotes:WaitForChild("PanelOpened")
local fxEvent = remotes:WaitForChild("FxEvent")
local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local current = { claimed=false, cash=0, incomePerSec=0, activeCarCount=0, cars={}, padBusy=nil, storage="session", pityEpic=0, pityLegendary=0, spinCost=Shared.SPIN_COST, lastSpin=nil, hasGarage=false, playerHasLot=false, notice="", buys=0, rebirths=0, rebirthMultiplier=1, incomeMultiplier=1, rebirthCost=0, canRebirth=false, dailyStreak=0, dailyAvailable=false, dailyReward=0, quests={}, leaderboard={}, tutorialStep=99, tutorialText="", collection={}, maxCars=Shared.MAX_CARS, garageSlots=0, slotCost=Shared.GARAGE_SLOT_BASE_COST, passes={cash2x=false, slots=false, auto=false, vip=false, rebirth2x=false}, shop={items={}, oddsText="", paidRandomRestricted=false}, boostSeconds=0 }
local lastSpinSequence, stateReceived, spinPending, revealActive = 0, false, false, false
local dailyShownOnce = false
local buyQty = 1
local lastNotice = ""
local settings = { sound = true, music = true, quality = "HIGH", sfxVolume = 1 }
local activeSfxSounds = {}
local P_DARK = Color3.fromRGB(12, 16, 30)
local openTab, refreshTab, openPanel, closePanel

local function carLabel(car)
	local tier = Shared.TIER_BY_INDEX[car.tier] or Shared.TIERS[1]
	local number = tostring(car.id):gsub("^%a+", "")
	return tier.shortName .. " #" .. (number ~= "" and number or "1")
end

-- ===== world popups and bursts =====
local function spawnFloatText(position, text, fillColor, strokeColor, hostName, guiName)
	local host = Instance.new("Part"); host.Name = hostName; host.Anchored = true; host.CanCollide = false; host.CanTouch = false; host.CanQuery = false; host.Transparency = 1; host.Size = Vector3.new(0.2, 0.2, 0.2); host.CFrame = CFrame.new(position); host.Parent = workspace
	local billboard = Instance.new("BillboardGui"); billboard.Name = guiName; billboard.Adornee = host; billboard.AlwaysOnTop = false; billboard.LightInfluence = 1; billboard.MaxDistance = 400; billboard.Size = UDim2.fromScale(0.7, 0.25); billboard.StudsOffset = Vector3.new(0, 0.4, 0); billboard.Parent = host
	local label = Instance.new("TextLabel"); label.Name = "TextLabel"; label.Size = UDim2.fromScale(1, 1); label.BackgroundTransparency = 1; label.Text = text; label.Font = Enum.Font.LuckiestGuy; label.TextScaled = true; label.TextColor3 = fillColor; label.TextStrokeColor3 = strokeColor; label.TextStrokeTransparency = 0; label.Parent = billboard
	local stroke = Instance.new("UIStroke"); stroke.Color = P_DARK; stroke.Thickness = 3; stroke.Transparency = 0; stroke.Parent = label
	TweenService:Create(billboard, TweenInfo.new(0.3, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.fromScale(6.0, 1.9) }):Play()
	TweenService:Create(billboard, TweenInfo.new(0.72, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, 0.32), { StudsOffset = Vector3.new(0, 2.6, 0) }):Play()
	TweenService:Create(label, TweenInfo.new(0.52, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.58), { TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
	TweenService:Create(stroke, TweenInfo.new(0.52, Enum.EasingStyle.Quad, Enum.EasingDirection.In, 0, false, 0.58), { Transparency = 1 }):Play()
	task.delay(1.25, function() if host.Parent then host:Destroy() end end)
end

local function spawnBurst(position, colorA, colorB, rate, speed)
	local host = Instance.new("Part"); host.Name = "TurboBurstHost"; host.Anchored = true; host.CanCollide = false; host.CanTouch = false; host.CanQuery = false; host.Transparency = 1; host.Size = Vector3.new(0.2, 0.2, 0.2); host.CFrame = CFrame.new(position); host.Parent = workspace
	local emitter = Instance.new("ParticleEmitter"); emitter.Color = ColorSequence.new(colorA, colorB); emitter.LightEmission = 1
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 0) }); emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }); emitter.Lifetime = NumberRange.new(0.45, 0.9); emitter.Speed = NumberRange.new(speed or 9, (speed or 9) + 10); emitter.SpreadAngle = Vector2.new(180, 180); emitter.Rate = rate or 140; emitter.Enabled = true; emitter.Parent = host
	task.delay(0.35, function() emitter.Enabled = false end); task.delay(1.4, function() if host.Parent then host:Destroy() end end)
end

-- ===== Turbo Arcade palette and sounds =====
local P = {
	panel = Color3.fromRGB(24, 34, 65), card = Color3.fromRGB(39, 54, 95), text = Color3.fromRGB(255, 255, 255),
	green = Color3.fromRGB(53, 212, 90), blue = Color3.fromRGB(36, 168, 255), yellow = Color3.fromRGB(255, 212, 59),
	red = Color3.fromRGB(255, 71, 87), gray = Color3.fromRGB(124, 132, 156), dark = Color3.fromRGB(12, 16, 30),
	cardHi = Color3.fromRGB(49, 68, 120), panelHi = Color3.fromRGB(32, 46, 86),
}
local F_TITLE = Enum.Font.LuckiestGuy
local F_BODY = Enum.Font.GothamBold
local SOUND_IDS = {
	click = "rbxassetid://9119227893",
	toggle = "rbxasset://sounds/switch3.wav",
	cash = "rbxassetid://9119227893",
	whoosh = "rbxassetid://9119227893",
	collision = "rbxassetid://138307089384990",
	buy = "rbxassetid://127645268874265",
	levelup = "rbxasset://sounds/bass.wav",
	error = "rbxasset://sounds/switch.wav",
	spark = "rbxasset://sounds/snap.wav",
	secret_finish = "rbxassetid://132377870366381",
	secret_pass = "rbxassetid://108306323478967",
	secret_aura = "rbxassetid://137538699028808",
	secret_aura_finish = "rbxassetid://123582256549202",
}
local function playSound(name, volume, pitch)
	if not settings.sound then return end
	local id = SOUND_IDS[name]; if not id then return end
	local baseVol = volume or 0.4
	local vol = baseVol * (settings.sfxVolume or 1)
	local s = Instance.new("Sound"); s.SoundId = id; s.Volume = vol
	if pitch then s.PlaybackSpeed = pitch end
	s:SetAttribute("SfxBaseVolume", baseVol); table.insert(activeSfxSounds, s)
	s.Parent = SoundService
	pcall(function() SoundService:PlayLocalSound(s) end)
	Debris:AddItem(s, 3)
end

-- ===== Turbo Arcade HUD build =====
local oldGui = playerGui:FindFirstChild("TurboArcadeHUD")
if oldGui then oldGui:Destroy() end
local rootGui = Instance.new("ScreenGui"); rootGui.Name = "TurboArcadeHUD"; rootGui.ResetOnSpawn = false; rootGui.IgnoreGuiInset = false; rootGui.DisplayOrder = 50; rootGui.Parent = playerGui
local root = Instance.new("Frame"); root.Name = "Root"; root.BackgroundTransparency = 1; root.BorderSizePixel = 0; root.Parent = rootGui
local uiScale = Instance.new("UIScale"); uiScale.Parent = root
local virtualW, virtualH = 1280, 720
local function layoutRoot()
	local cam = workspace.CurrentCamera
	local vp = (cam and cam.ViewportSize) or Vector2.new(1280, 720)
	if vp.X < 10 or vp.Y < 10 then vp = Vector2.new(1280, 720) end
	local s = math.min(vp.X / 1280, vp.Y / 720)
	if s < 0.45 then s = 0.45 end
	if s > 1.4 then s = 1.4 end
	uiScale.Scale = s
	virtualW = vp.X / s; virtualH = vp.Y / s
	root.Size = UDim2.fromOffset(virtualW, virtualH)
end
layoutRoot()
pcall(function()
	workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(layoutRoot)
end)

local function corner(obj, radius)
	local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(radius or 0.16, 0); c.Parent = obj; return c
end
local function stroke(obj, color, thickness)
	local s = Instance.new("UIStroke"); s.Color = color or P.dark; s.Thickness = thickness or 3; s.ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual; s.Parent = obj; return s
end
local function gradient(obj, color)
	local g = Instance.new("UIGradient"); g.Rotation = 90
	local top = color:Lerp(Color3.fromRGB(255, 255, 255), 0.22)
	g.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, top), ColorSequenceKeypoint.new(1, color) }); g.Parent = obj; return g
end
local function addText(parent, text, pos, size, color, font, minSize, maxSize, alignLeft)
	local l = Instance.new("TextLabel"); l.BackgroundTransparency = 1; l.Text = text; l.Position = pos; l.Size = size
	l.Font = font or F_BODY; l.TextColor3 = color or P.text; l.TextScaled = true
	l.TextXAlignment = alignLeft and Enum.TextXAlignment.Left or Enum.TextXAlignment.Center
	l.TextYAlignment = Enum.TextYAlignment.Center
	l.TextWrapped = true
	local con = Instance.new("UITextSizeConstraint"); con.MinTextSize = minSize or 10; con.MaxTextSize = maxSize or 22; con.Parent = l
	l.Parent = parent
	return l
end
local function bounce(button)
	button.Activated:Connect(function()
		local base = button.Position
		button.Position = base + UDim2.fromOffset(3, 3)
		task.delay(0.08, function() if button.Parent then button.Position = base end end)
	end)
end
local function addBtn(parent, name, pos, size, color, textStr, opts)
	opts = opts or {}
	local b = Instance.new("TextButton"); b.Name = name; b.Position = pos; b.Size = size
	if opts.anchor then b.AnchorPoint = opts.anchor end
	b.BackgroundColor3 = color or P.green; b.BorderSizePixel = 0; b.Text = ""; b.AutoButtonColor = false; b.Parent = parent
	corner(b, opts.radius or 0.28); stroke(b, P.dark, 3); gradient(b, color or P.green)
	local lbl = addText(b, textStr or "", UDim2.new(0, 0, 0, 0), UDim2.new(1, 0, 1, 0), P.text, opts.font or F_BODY, opts.minSize or 9, opts.maxSize or 15)
	stroke(lbl, P.dark, 2)
	bounce(b)
	b.Activated:Connect(function() playSound("click") end)
	return b, lbl
end
local function styleBtn(b, lbl, enabled, text, color)
	b.Active = enabled; b.Selectable = enabled
	local base = enabled and (color or P.green) or P.gray
	b.BackgroundColor3 = base
	if lbl and text then lbl.Text = text end
	local g = b:FindFirstChildOfClass("UIGradient")
	if g then
		g.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, base:Lerp(Color3.fromRGB(255, 255, 255), 0.22)), ColorSequenceKeypoint.new(1, base) })
	end
end

-- 1) cash top left + income and car chips
local cash = Instance.new("Frame"); cash.Name = "TurboCash"; cash.Position = UDim2.new(0, 20, 0, 48); cash.Size = UDim2.new(0, 190, 0, 48)
cash.BackgroundColor3 = P.panel; cash.BorderSizePixel = 0; cash.ClipsDescendants = true; cash.Parent = root
corner(cash, 0.3); stroke(cash, P.dark, 3); gradient(cash, P.panel)
local coin = Instance.new("Frame"); coin.Position = UDim2.new(0, 8, 0, 6); coin.Size = UDim2.new(0, 36, 0, 36); coin.BackgroundColor3 = P.yellow; coin.BorderSizePixel = 0; coin.Parent = cash
corner(coin, 0.5); stroke(coin, P.dark, 2.5)
addText(coin, "$", UDim2.new(0, 0, 0, 0), UDim2.new(1, 0, 1, 0), P.panel, F_TITLE, 14, 24)
local cashLabel = addText(cash, "0", UDim2.new(0, 48, 0, 0), UDim2.new(1, -56, 1, 0), P.yellow, F_TITLE, 20, 40, true)
cashLabel.TextWrapped = false
cashLabel.TextXAlignment = Enum.TextXAlignment.Center
stroke(cashLabel, P.dark, 2.5)
local incomeChip = Instance.new("Frame"); incomeChip.Position = UDim2.new(0, 20, 0, 100); incomeChip.Size = UDim2.new(0, 95, 0, 28); incomeChip.BackgroundColor3 = P.card; incomeChip.BorderSizePixel = 0; incomeChip.Parent = root
corner(incomeChip, 0.3); stroke(incomeChip, P.dark, 2.5)
local incomeLabel = addText(incomeChip, "$0/sec", UDim2.new(0, 4, 0, 0), UDim2.new(1, -8, 1, 0), P.green, F_BODY, 9, 14)
local activeChip = Instance.new("Frame"); activeChip.Position = UDim2.new(0, 115, 0, 100); activeChip.Size = UDim2.new(0, 95, 0, 28); activeChip.BackgroundColor3 = P.card; activeChip.BorderSizePixel = 0; activeChip.Parent = root
corner(activeChip, 0.3); stroke(activeChip, P.dark, 2.5)
local activeLabel = addText(activeChip, "0", UDim2.new(0, 4, 0, 0), UDim2.new(1, -8, 1, 0), P.text, F_BODY, 9, 14)

-- 2) toast, notice, tutorial banner
local toast = Instance.new("Frame"); toast.Name = "TurboToast"; toast.AnchorPoint = Vector2.new(0.5, 0); toast.Position = UDim2.new(0.5, 0, 0, 10); toast.Size = UDim2.new(0, 500, 0, 36)
toast.BackgroundColor3 = P.dark; toast.BorderSizePixel = 0; toast.Visible = false; toast.ZIndex = 20; toast.Parent = root
corner(toast, 0.45); local toastStroke = stroke(toast, P.yellow, 2.5)
local toastLabel = addText(toast, "", UDim2.new(0, 10, 0, 0), UDim2.new(1, -20, 1, 0), P.text, F_BODY, 10, 15)
toastLabel.ZIndex = 21
local toastToken = 0
local function showToast(text, color)
	toastToken = toastToken + 1
	local token = toastToken
	toastStroke.Color = color or P.yellow
	toastLabel.Text = text
	toast.Visible = true
	task.delay(2.8, function() if token == toastToken and toast.Parent then toast.Visible = false end end)
end
local noticeLabel = addText(root, "", UDim2.new(0.5, 0, 0, 50), UDim2.new(0, 620, 0, 20), P.text, F_BODY, 9, 14)
stroke(noticeLabel, P.dark, 2)
local tutorialFrame = Instance.new("Frame"); tutorialFrame.Name = "TurboTutorial"; tutorialFrame.AnchorPoint = Vector2.new(0.5, 0); tutorialFrame.Position = UDim2.new(0.5, 0, 0, 74); tutorialFrame.Size = UDim2.new(0, 640, 0, 40)
tutorialFrame.BackgroundColor3 = P.panel; tutorialFrame.BorderSizePixel = 0; tutorialFrame.Visible = false; tutorialFrame.Parent = root
corner(tutorialFrame, 0.35); stroke(tutorialFrame, P.yellow, 2.5)
local tutorialLabel = addText(tutorialFrame, "", UDim2.new(0, 12, 0, 4), UDim2.new(1, -92, 1, -8), P.text, F_BODY, 9, 14, true)
local tutorialSkip, tutorialSkipLabel = addBtn(tutorialFrame, "TurboTutorialSkip", UDim2.new(1, -80, 0, 5), UDim2.new(0, 72, 0, 30), P.red, "SKIP", { radius = 0.3, maxSize = 13 })
tutorialSkip.Activated:Connect(function() actionRequest:FireServer("tutorial_skip", "") end)

-- 3) left 2-column grid of compact icon buttons (Garage, Dealership, Shop, Rewards, Rebirth, Settings)
local tabStrokes = {}
local gridItems = {
	{ tab = "GARAGE", icon = Shared.HUD_ICONS.garage, color = P.blue },
	{ tab = "DEALERSHIP", icon = Shared.HUD_ICONS.dealership, color = P.green },
	{ tab = "SHOP", icon = Shared.HUD_ICONS.shop, color = P.green },
	{ tab = "REWARDS", icon = Shared.HUD_ICONS.rewards, color = P.red },
	{ tab = "REBIRTH", icon = Shared.HUD_ICONS.rebirth, color = P.yellow },
	{ tab = "SETTINGS", icon = Shared.HUD_ICONS.settings, color = P.gray },
}
for i, item in ipairs(gridItems) do
	local col = (i - 1) % 2
	local row = math.floor((i - 1) / 2)
	local b = Instance.new("TextButton"); b.Name = "TurboBtn_" .. item.tab
	b.Position = UDim2.new(0, 18 + col * 86, 0, 166 + row * 74)
	b.Size = UDim2.new(0, 78, 0, 68)
	b.BackgroundColor3 = P.card; b.BorderSizePixel = 0; b.AutoButtonColor = false; b.Text = ""; b.Parent = root
	corner(b, 0.24); tabStrokes[item.tab] = stroke(b, P.dark, 3); gradient(b, P.card)
	local chip = Instance.new("ImageLabel"); chip.Name = "Icon"; chip.Position = UDim2.new(0.5, -18, 0, 6); chip.Size = UDim2.new(0, 36, 0, 36)
	chip.BackgroundTransparency = 1; chip.Image = item.icon or ""; chip.ScaleType = Enum.ScaleType.Fit; chip.Parent = b
	local lbl = addText(b, item.tab, UDim2.new(0, 4, 1, -20), UDim2.new(1, -8, 0, 18), P.text, F_BODY, 8, 11)
	stroke(lbl, P.dark, 2)
	bounce(b)
	local tabName = item.tab
	b.Activated:Connect(function() playSound("toggle"); openPanel(tabName) end)
end

-- 4) main panel with title, big X, scroll content and a bottom action bar
local panel = Instance.new("Frame"); panel.Name = "TurboPanel"; panel.AnchorPoint = Vector2.new(0.5, 0.5)
panel.Position = UDim2.new(0.5, 70, 0.5, 14); panel.Size = UDim2.new(0, 470, 0, 430)
panel.BackgroundColor3 = P.panel; panel.BorderSizePixel = 0; panel.Visible = false; panel.Parent = root
corner(panel, 0.06); stroke(panel, P.dark, 3); gradient(panel, P.panel)
local title = addText(panel, "GARAGE", UDim2.new(0, 20, 0, 10), UDim2.new(0.5, 0, 0, 42), P.yellow, F_TITLE, 22, 34, true)
stroke(title, P.dark, 2.5)
local close = Instance.new("TextButton"); close.Name = "TurboClose"; close.AnchorPoint = Vector2.new(1, 0); close.Position = UDim2.new(1, -12, 0, 10); close.Size = UDim2.new(0, 56, 0, 56)
close.BackgroundColor3 = P.red; close.BorderSizePixel = 0; close.Text = ""; close.AutoButtonColor = false; close.Parent = panel
corner(close, 0.3); stroke(close, P.dark, 3); gradient(close, P.red)
local closeX = addText(close, "X", UDim2.new(0, 0, 0, 0), UDim2.new(1, 0, 1, 0), P.text, F_TITLE, 20, 34)
stroke(closeX, P.dark, 2.5)
bounce(close)
close.Activated:Connect(function() playSound("click"); closePanel() end)
local content = Instance.new("ScrollingFrame"); content.Name = "TurboPanelContent"; content.BackgroundTransparency = 1; content.BorderSizePixel = 0
content.Position = UDim2.new(0, 12, 0, 62); content.Size = UDim2.new(1, -24, 0, 296)
content.CanvasSize = UDim2.new(0, 0, 0, 0); content.ScrollBarThickness = 6; content.ScrollBarImageColor3 = P.gray
content.ClipsDescendants = true; content.Active = true; content.Parent = panel
local subBar = Instance.new("Frame"); subBar.Name = "TurboSubBar"; subBar.BackgroundTransparency = 1; subBar.Position = UDim2.new(0, 12, 0, 50); subBar.Size = UDim2.new(1, -80, 0, 30); subBar.Visible = false; subBar.Parent = panel
local subTabs = { "GARAGE", "DRIVERS", "SELL", "INDEX" }
for i, name in ipairs(subTabs) do
	local sb, sl = addBtn(subBar, "TurboSub_" .. name, UDim2.new((i-1)/4, 2, 0, 0), UDim2.new(0.25, -4, 1, 0), P.card, name, { radius = 0.25, minSize = 8, maxSize = 11 })
	sb.Activated:Connect(function() playSound("toggle"); openPanel(name) end)
end
local bottomBar = Instance.new("Frame"); bottomBar.Name = "TurboBottomBar"; bottomBar.BackgroundTransparency = 1; bottomBar.Position = UDim2.new(0, 16, 1, -64); bottomBar.Size = UDim2.new(1, -32, 0, 52); bottomBar.Parent = panel
local qtyBtn, qtyLabel = addBtn(bottomBar, "TurboQty", UDim2.new(0, 0, 0, 4), UDim2.new(0, 104, 0, 44), P.blue, "x1", { radius = 0.3, maxSize = 16 })
local mainBtn, mainLabel = addBtn(bottomBar, "TurboMain", UDim2.new(0, 112, 0, 0), UDim2.new(1, -112, 0, 52), P.green, "BUY RANDOM CAR", { radius = 0.3, maxSize = 22 })
qtyBtn.Activated:Connect(function()
	buyQty = (buyQty == 1) and 5 or 1
	playSound("toggle")
	refreshTab(true)
end)

-- 5) confirm box
local confirmFrame = Instance.new("Frame"); confirmFrame.Name = "TurboConfirm"; confirmFrame.AnchorPoint = Vector2.new(0.5, 0.5); confirmFrame.Position = UDim2.new(0.5, 0, 0.5, 0); confirmFrame.Size = UDim2.new(0, 430, 0, 200)
confirmFrame.BackgroundColor3 = P.panel; confirmFrame.BorderSizePixel = 0; confirmFrame.Visible = false; confirmFrame.ZIndex = 40; confirmFrame.Parent = root
corner(confirmFrame, 0.08); stroke(confirmFrame, P.yellow, 3)
local confirmLabel = addText(confirmFrame, "", UDim2.new(0, 18, 0, 14), UDim2.new(1, -36, 0, 104), P.text, F_BODY, 12, 18)
confirmLabel.ZIndex = 41
local confirmYes, confirmYesLabel = addBtn(confirmFrame, "TurboConfirmYes", UDim2.new(0, 24, 1, -62), UDim2.new(0, 172, 0, 44), P.green, "CONFIRM", { radius = 0.3, maxSize = 18 })
local confirmNo, confirmNoLabel = addBtn(confirmFrame, "TurboConfirmNo", UDim2.new(1, -196, 1, -62), UDim2.new(0, 172, 0, 44), P.red, "CANCEL", { radius = 0.3, maxSize = 18 })
confirmYes.ZIndex = 41; confirmNo.ZIndex = 41
local confirmAction = nil
confirmYes.Activated:Connect(function()
	local fn = confirmAction; confirmAction = nil; confirmFrame.Visible = false
	if fn then fn() end
end)
confirmNo.Activated:Connect(function() confirmAction = nil; confirmFrame.Visible = false end)
local function showConfirm(text, onYes)
	confirmLabel.Text = text; confirmAction = onYes; confirmFrame.Visible = true
end

-- 6) full screen flash, reveal overlay, LEVEL UP popup, welcome card
local flash = Instance.new("Frame"); flash.Name = "TurboFlash"; flash.Size = UDim2.fromScale(1, 1); flash.BackgroundColor3 = Color3.fromRGB(255, 255, 255); flash.BackgroundTransparency = 1; flash.BorderSizePixel = 0; flash.ZIndex = 60; flash.Active = false; flash.Parent = root
local revealOverlay = Instance.new("TextButton"); revealOverlay.Name = "TurboReveal"; revealOverlay.Size = UDim2.fromScale(1, 1); revealOverlay.BackgroundColor3 = P.dark; revealOverlay.BackgroundTransparency = 0.4; revealOverlay.BorderSizePixel = 0; revealOverlay.Text = ""; revealOverlay.AutoButtonColor = false; revealOverlay.Visible = false; revealOverlay.ZIndex = 45; revealOverlay.AutoButtonColor = false; revealOverlay.Parent = root
local revealCard = Instance.new("Frame"); revealCard.AnchorPoint = Vector2.new(0.5, 0.5); revealCard.Position = UDim2.new(0.5, 0, 0.5, 0); revealCard.Size = UDim2.new(0, 470, 0, 290); revealCard.BackgroundColor3 = P.panel; revealCard.BorderSizePixel = 0; revealCard.ZIndex = 46; revealCard.Parent = revealOverlay
corner(revealCard, 0.08); stroke(revealCard, P.dark, 3); local revealGrad = gradient(revealCard, P.panel)
local revealTitle = addText(revealCard, "???", UDim2.new(0, 20, 0, 26), UDim2.new(1, -40, 0, 90), P.yellow, F_TITLE, 30, 54); revealTitle.ZIndex = 47
stroke(revealTitle, P.dark, 3)
local revealSub = addText(revealCard, "The chest is opening...", UDim2.new(0, 24, 0, 130), UDim2.new(1, -48, 0, 70), P.text, F_BODY, 12, 18); revealSub.ZIndex = 47
local revealHint = addText(revealCard, "CLICK TO CLOSE", UDim2.new(0, 24, 1, -46), UDim2.new(1, -48, 0, 26), Color3.fromRGB(185, 195, 220), F_BODY, 9, 13); revealHint.ZIndex = 47
local revealToken = 0
revealOverlay.Activated:Connect(function() revealToken = revealToken + 1; revealOverlay.Visible = false; revealActive = false end)

local levelPopup = Instance.new("Frame"); levelPopup.Name = "TurboLevelUp"; levelPopup.AnchorPoint = Vector2.new(0.5, 0.5); levelPopup.Position = UDim2.new(0.5, 70, 0, 170); levelPopup.Size = UDim2.new(0, 520, 0, 108)
levelPopup.BackgroundColor3 = P.panel; levelPopup.BorderSizePixel = 0; levelPopup.Visible = false; levelPopup.ZIndex = 55; levelPopup.Parent = root
corner(levelPopup, 0.25); local levelStroke = stroke(levelPopup, P.blue, 4)
local levelTitle = addText(levelPopup, "LEVEL UP!", UDim2.new(0, 12, 0, 6), UDim2.new(1, -24, 0, 52), P.text, F_TITLE, 26, 46); levelTitle.ZIndex = 56
stroke(levelTitle, P.dark, 3)
local levelSub = addText(levelPopup, "", UDim2.new(0, 12, 0, 58), UDim2.new(1, -24, 0, 40), P.yellow, F_BODY, 12, 20); levelSub.ZIndex = 56
local levelToken = 0

local welcomeCard = Instance.new("Frame"); welcomeCard.Name = "TurboWelcome"; welcomeCard.AnchorPoint = Vector2.new(0.5, 0); welcomeCard.Position = UDim2.new(0.5, 0, 0, 130); welcomeCard.Size = UDim2.new(0, 500, 0, 96)
welcomeCard.BackgroundColor3 = P.panel; welcomeCard.BorderSizePixel = 0; welcomeCard.Visible = false; welcomeCard.ZIndex = 50; welcomeCard.Parent = root
corner(welcomeCard, 0.2); stroke(welcomeCard, P.green, 3)
local welcomeLabel = addText(welcomeCard, "", UDim2.new(0, 14, 0, 8), UDim2.new(1, -106, 1, -16), P.text, F_BODY, 11, 16, true); welcomeLabel.ZIndex = 51
local welcomeClose, welcomeCloseLabel = addBtn(welcomeCard, "TurboWelcomeClose", UDim2.new(1, -88, 0.5, -18), UDim2.new(0, 78, 0, 36), P.green, "OK", { radius = 0.3, maxSize = 15 })
welcomeClose.ZIndex = 51
local welcomeToken = 0
welcomeClose.Activated:Connect(function() welcomeToken = welcomeToken + 1; welcomeCard.Visible = false end)

-- ===== panel builders (all data comes from the real server snapshot) =====
local openTab = nil
local STATUS_TEXT = { active = "ON TRACK", launching = "LAUNCHING", parked = "IN GARAGE", upgrading = "UPGRADING", recalling = "RETURNING", queued = "QUEUED" }
local STATUS_COLORS = { active = P.green, launching = P.blue, parked = P.yellow, upgrading = P.blue, recalling = P.blue, queued = P.yellow }

local function flashScreen(color)
	flash.BackgroundColor3 = color or Color3.fromRGB(255, 255, 255)
	flash.BackgroundTransparency = 0.1
	TweenService:Create(flash, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { BackgroundTransparency = 1 }):Play()
end
local function showLevelUp(payload)
	local kind = payload.kind or "income"
	local before = payload.before or {}; local after = payload.after or {}
	local count = tonumber(payload.count) or 1
	local theme = (kind == "speed") and P.blue or P.yellow
	local changeText
	if kind == "speed" then
		changeText = string.format("SPEED  %.1f  ->  %.1f", tonumber(before.speed) or 0, tonumber(after.speed) or 0)
	else
		changeText = string.format("INCOME  %s/lap  ->  %s/lap", Shared.money(tonumber(before.income) or 0), Shared.money(tonumber(after.income) or 0))
	end
	if count > 1 then changeText = string.format("+%d LEVELS   ", count) .. changeText end
	levelPopup.Visible = true
	levelPopup.Size = UDim2.new(0, 300, 0, 70)
	levelStroke.Color = theme
	levelSub.Text = changeText; levelSub.TextColor3 = theme
	TweenService:Create(levelPopup, TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Size = UDim2.new(0, 540, 0, 108) }):Play()
	flashScreen(theme:Lerp(Color3.fromRGB(255, 255, 255), 0.5))
	playSound("levelup", 0.5, kind == "speed" and 1.15 or 0.95)
	levelToken = levelToken + 1
	local token = levelToken
	task.delay(1.8, function()
		if token ~= levelToken then return end
		TweenService:Create(levelPopup, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Size = UDim2.new(0, 300, 0, 60) }):Play()
		task.wait(0.26)
		if token == levelToken then levelPopup.Visible = false end
	end)
	if typeof(payload.position) == "Vector3" then
		spawnBurst(payload.position, Color3.fromRGB(255, 255, 255), theme, 150, 10)
		spawnFloatText(payload.position, "LEVEL UP!", Color3.fromRGB(255, 255, 255), theme, "TurboLevelHost", "TurboLevelPopup")
	end
end

local function requestUpgrade(car, kind, count, cost)
	if (tonumber(current.cash) or 0) + 0.0001 < (tonumber(cost) or 0) then
		showToast(string.format("You need %s more cash.", Shared.money(cost - current.cash)), P.red)
		playSound("error", 0.4, 0.8)
		return
	end
	actionRequest:FireServer(kind == "speed" and "upgrade_speed" or "upgrade_income", car.id, count)
end
local function confirmSell(car)
	local nameText = carLabel(car)
	local value = Shared.money(tonumber(car.sellValue) or 0)
	playSound("toggle")
	showConfirm(string.format("Sell %s for %s? You cannot undo this.", nameText, value), function() actionRequest:FireServer("sell", car.id) end)
end

local function buildGarage()
	if subBar.Visible then content.Position = UDim2.new(0, 12, 0, 84); content.Size = UDim2.new(1, -24, 0, 274) end
	local y = 0
	local cars = current.cars or {}
	if #cars == 0 then
		local empty = addText(content, "No cars yet. Claim a lot, then buy a random car below.", UDim2.new(0, 10, 0, 20), UDim2.new(1, -20, 0, 40), Color3.fromRGB(185, 195, 220), F_BODY, 12, 16); y = 70
	end
	for _, car in ipairs(cars) do
		local tier = Shared.TIER_BY_INDEX[car.tier] or Shared.TIERS[1]
		local card = Instance.new("Frame"); card.Name = "TurboCarCard_" .. tostring(car.id); card.Position = UDim2.new(0, 2, 0, y); card.Size = UDim2.new(1, -12, 0, 116)
		card.BackgroundColor3 = P.card; card.BorderSizePixel = 0; card.Parent = content
		corner(card, 0.14); stroke(card, P.dark, 3); gradient(card, P.card)
		local bar = Instance.new("Frame"); bar.Position = UDim2.new(0, 0, 0, 10); bar.Size = UDim2.new(0, 5, 1, -20); bar.BackgroundColor3 = tier.color; bar.BorderSizePixel = 0; bar.Parent = card; corner(bar, 0.5)
		local chip = Instance.new("Frame"); chip.Position = UDim2.new(0, 10, 0, 10); chip.Size = UDim2.new(0, 74, 0, 50); chip.BackgroundColor3 = tier.color; chip.BorderSizePixel = 0; chip.Parent = card
		corner(chip, 0.25); stroke(chip, P.dark, 2.5)
		local stripe = Instance.new("Frame"); stripe.Position = UDim2.new(0, 6, 0.5, -4); stripe.Size = UDim2.new(1, -12, 0, 8); stripe.BackgroundColor3 = tier.accent; stripe.BorderSizePixel = 0; stripe.Parent = chip; corner(stripe, 0.5)
		local name = addText(card, string.format("%s  Lv %d", carLabel(car), tonumber(car.level) or 1), UDim2.new(0, 92, 0, 4), UDim2.new(1, -112, 0, 24), P.text, F_TITLE, 11, 19, true)
		stroke(name, P.dark, 2)
		addText(card, string.format("Speed %.1f  |  %s/lap  |  %s/sec", tonumber(car.speed) or 0, Shared.money(tonumber(car.income) or 0), Shared.money(tonumber(car.incomePerSec) or 0)), UDim2.new(0, 92, 0, 28), UDim2.new(1, -112, 0, 18), P.text, F_BODY, 7, 11, true)
		addText(card, string.format("Laps %d  |  Earned %s  |  Sell %s", tonumber(car.laps) or 0, Shared.money(tonumber(car.totalEarned) or 0), Shared.money(tonumber(car.sellValue) or 0)), UDim2.new(0, 92, 0, 47), UDim2.new(1, -112, 0, 17), Color3.fromRGB(185, 195, 220), F_BODY, 7, 10, true)
		local queueCount = tonumber(car.queueCount) or 0
		local statusText = STATUS_TEXT[car.status] or tostring(car.status or "")
		if queueCount > 0 then statusText = string.format("QUEUED x%d  |  NEXT: pull in at checkpoint", queueCount) end
		addText(card, statusText, UDim2.new(0, 92, 0, 66), UDim2.new(1, -112, 0, 18), STATUS_COLORS[car.status] or P.yellow, F_BODY, 7, 11, true)
		local qty = buyQty
		local incomeCost = tonumber(car.incomeCost) or tonumber(car.upgradeCost) or 0
		local incomeLevels = 1
		if qty >= 5 then
			incomeCost = tonumber(car.incomeCost5) or (incomeCost * 5)
			incomeLevels = tonumber(car.incomeCost5Count) or 5
			if incomeLevels <= 0 then incomeLevels = 5 end
		end
		local speedCost = tonumber(car.speedCost) or 0
		local speedLevels = 1
		if qty >= 5 then
			speedCost = tonumber(car.speedCost5) or speedCost
			speedLevels = tonumber(car.speedCost5Count) or 0
		end
		local busy = car.status == "launching" or car.status == "recalling" or car.status == "upgrading" or car.status == "queued"
		local padOther = current.padBusy ~= nil and current.padBusy ~= car.id
		local baseOk = current.claimed == true and current.hasGarage == true and not busy and not padOther
		local canQueue = queueCount < Shared.UPGRADE_QUEUE_MAX
		local cashNow = tonumber(current.cash) or 0
		local incBtn, incLabel = addBtn(card, "TurboInc_" .. tostring(car.id), UDim2.new(1, -8, 0, 6), UDim2.new(0, 94, 0, 32), P.blue, "INCOME", { anchor = Vector2.new(1, 0), radius = 0.3, minSize = 7, maxSize = 12 })
		local incText = (qty >= 5 and string.format("INCOME x%d\n%s", incomeLevels, Shared.money(incomeCost))) or ("INCOME\n" .. Shared.money(incomeCost))
		if busy then incText = "BUSY..." elseif not canQueue then incText = "QUEUE FULL" end
		styleBtn(incBtn, incLabel, baseOk and canQueue and incomeCost > 0 and (cashNow + 0.0001 >= incomeCost), incText, P.blue)
		local incId, incCount, incCost = car.id, (qty >= 5 and incomeLevels or 1), incomeCost
		incBtn.Activated:Connect(function() if incBtn.Active then requestUpgrade({ id = incId }, "income", incCount, incCost) end end)
		local spdBtn, spdLabel = addBtn(card, "TurboSpd_" .. tostring(car.id), UDim2.new(1, -8, 0, 42), UDim2.new(0, 94, 0, 32), P.blue, "SPEED", { anchor = Vector2.new(1, 0), radius = 0.3, minSize = 7, maxSize = 12 })
		local spdText = (qty >= 5 and string.format("SPEED x%d\n%s", math.max(1, speedLevels), Shared.money(speedCost))) or ("SPEED\n" .. Shared.money(speedCost))
		local speedMaxed = speedCost <= 0
		if busy then spdText = "BUSY..." elseif speedMaxed then spdText = "SPEED MAX" elseif not canQueue then spdText = "QUEUE FULL" end
		styleBtn(spdBtn, spdLabel, baseOk and canQueue and not speedMaxed and (cashNow + 0.0001 >= speedCost), spdText, P.blue)
		local spdId, spdCount, spdCost = car.id, (qty >= 5 and math.max(1, speedLevels) or 1), speedCost
		spdBtn.Activated:Connect(function() if spdBtn.Active then requestUpgrade({ id = spdId }, "speed", spdCount, spdCost) end end)
		local sellBtn, sellLabel = addBtn(card, "TurboSell_" .. tostring(car.id), UDim2.new(1, -8, 0, 78), UDim2.new(0, 94, 0, 30), P.red, "SELL", { anchor = Vector2.new(1, 0), radius = 0.3, minSize = 7, maxSize = 12 })
		local canSell = #cars > 1 and car.status == "parked" and queueCount == 0
		local sellText = "SELL"
		if #cars <= 1 then sellText = "LAST CAR" elseif car.status ~= "parked" then sellText = "NOT PARKED" elseif queueCount > 0 then sellText = "UPGRADING" end
		styleBtn(sellBtn, sellLabel, canSell, sellText, P.red)
		sellBtn.Activated:Connect(function()
			if not canSell then return end
			local picked = nil
			for _, c in ipairs(current.cars or {}) do if c.id == car.id then picked = c; break end end
			if picked then confirmSell(picked) end
		end)
		y = y + 122
	end
	local slotBtn, slotLabel = addBtn(content, "TurboBuySlot", UDim2.new(0, 2, 0, y), UDim2.new(1, -12, 0, 46), P.blue, "BUY GARAGE SLOT", { radius = 0.28, minSize = 9, maxSize = 14 })
	y = y + 54
	local function refreshSlot()
		local maxCars = tonumber(current.maxCars) or Shared.MAX_CARS
		local can = current.claimed == true and current.hasGarage == true and ((tonumber(current.cash) or 0) + 0.0001 >= (tonumber(current.slotCost) or Shared.GARAGE_SLOT_BASE_COST))
		slotBtn.Visible = current.claimed == true and current.hasGarage == true and maxCars < (Shared.MAX_CARS + Shared.EXTRA_GARAGE_SLOTS)
		styleBtn(slotBtn, slotLabel, can, string.format("BUY GARAGE SLOT  %s  (cap %d)", Shared.money(tonumber(current.slotCost) or Shared.GARAGE_SLOT_BASE_COST), maxCars), P.blue)
	end
	refreshSlot(); slotBtn.Activated:Connect(function() playSound("toggle"); actionRequest:FireServer("buy_slot", "") end)
	content.CanvasSize = UDim2.new(0, 0, 0, y)
end

local function buildDealership()
	local y = 0
	local oddsBox = Instance.new("Frame"); oddsBox.Name = "TurboOdds"; oddsBox.Position = UDim2.new(0, 2, 0, 0); oddsBox.Size = UDim2.new(1, -12, 0, 122)
	oddsBox.BackgroundColor3 = P.card; oddsBox.BorderSizePixel = 0; oddsBox.Parent = content
	corner(oddsBox, 0.12); stroke(oddsBox, P.dark, 3)
	local boostText = ""
	if (tonumber(current.boostSeconds) or 0) > 0 then boostText = string.format("  |  BOOST x2 %dm left", math.ceil(current.boostSeconds / 60)) end
	local oddsLines = addText(oddsBox, tostring((current.shop and current.shop.oddsText) or "") .. string.format("\nIncome multiplier now: x%.2f%s", tonumber(current.incomeMultiplier) or 1, boostText), UDim2.new(0, 10, 0, 6), UDim2.new(1, -20, 1, -12), P.text, F_BODY, 8, 12, true)
	oddsLines.TextYAlignment = Enum.TextYAlignment.Top
	y = 130
	addText(content, "BUY RANDOM CAR in the dealership only. Shows odds, pity and boost above. Use BUY x1 or BUY x5 below.", UDim2.new(0, 2, 0, y), UDim2.new(1, -12, 0, 30), Color3.fromRGB(185, 195, 220), F_BODY, 9, 12, true)
	content.CanvasSize = UDim2.new(0, 0, 0, y + 40)
end

local function buildDrivers()
	local cars = current.cars or {}
	local active, total = 0, 0
	for _, car in ipairs(cars) do if car.status == "active" or car.status == "launching" then active = active + 1 end end
	local head = Instance.new("Frame"); head.Name = "TurboDriversHead"; head.Position = UDim2.new(0, 2, 0, 0); head.Size = UDim2.new(1, -12, 0, 44)
	head.BackgroundColor3 = P.card; head.BorderSizePixel = 0; head.Parent = content
	corner(head, 0.25); stroke(head, P.dark, 3)
	local hl = addText(head, string.format("ON TRACK %d / %d        INCOME %s/sec", active, #cars, Shared.money(tonumber(current.incomePerSec) or 0)), UDim2.new(0, 8, 0, 0), UDim2.new(1, -16, 1, 0), P.yellow, F_BODY, 10, 16); stroke(hl, P.dark, 2)
	total = 52
	for _, car in ipairs(cars) do
		local tier = Shared.TIER_BY_INDEX[car.tier] or Shared.TIERS[1]
		local row = Instance.new("Frame"); row.Name = "TurboDriverRow_" .. tostring(car.id); row.Position = UDim2.new(0, 2, 0, total); row.Size = UDim2.new(1, -12, 0, 88)
		row.BackgroundColor3 = P.card; row.BorderSizePixel = 0; row.Parent = content
		corner(row, 0.16); stroke(row, P.dark, 3); gradient(row, P.card)
		local bar = Instance.new("Frame"); bar.Position = UDim2.new(0, 0, 0, 10); bar.Size = UDim2.new(0, 5, 1, -20); bar.BackgroundColor3 = tier.color; bar.BorderSizePixel = 0; bar.Parent = row; corner(bar, 0.5)
		local chip = Instance.new("Frame"); chip.Position = UDim2.new(0, 10, 0, 18); chip.Size = UDim2.new(0, 64, 0, 44); chip.BackgroundColor3 = tier.color; chip.BorderSizePixel = 0; chip.Parent = row
		corner(chip, 0.28); stroke(chip, P.dark, 2.5)
		local stripe = Instance.new("Frame"); stripe.Position = UDim2.new(0, 5, 0.5, -3); stripe.Size = UDim2.new(1, -10, 0, 6); stripe.BackgroundColor3 = tier.accent; stripe.BorderSizePixel = 0; stripe.Parent = chip; corner(stripe, 0.5)
		local name = addText(row, string.format("%s  Lv %d", carLabel(car), tonumber(car.level) or 1), UDim2.new(0, 84, 0, 6), UDim2.new(1, -196, 0, 24), P.text, F_TITLE, 11, 18, true)
		stroke(name, P.dark, 2)
		addText(row, string.format("%s/sec  |  Speed %.1f  |  %s/lap", Shared.money(tonumber(car.incomePerSec) or 0), tonumber(car.speed) or 0, Shared.money(tonumber(car.income) or 0)), UDim2.new(0, 84, 0, 30), UDim2.new(1, -196, 0, 18), P.text, F_BODY, 7, 11, true)
		local queueCount = tonumber(car.queueCount) or 0
		local stText = STATUS_TEXT[car.status] or tostring(car.status or "")
		if queueCount > 0 then stText = stText .. string.format("  |  QUEUED x%d", queueCount) end
		addText(row, stText, UDim2.new(0, 84, 0, 50), UDim2.new(1, -196, 0, 18), STATUS_COLORS[car.status] or P.text, F_BODY, 8, 12, true)
		local act, actLabel = addBtn(row, "TurboDrive_" .. tostring(car.id), UDim2.new(1, -8, 0.5, 0), UDim2.new(0, 100, 0, 42), P.blue, "RECALL", { anchor = Vector2.new(1, 0.5), radius = 0.28, maxSize = 14 })
		local padAvailable = current.padBusy == nil or current.padBusy == car.id
		local canAct = current.claimed == true and current.hasGarage == true and padAvailable
		local action, text, color = "busy", stText, P.gray
		if car.status == "active" or car.status == "launching" then action = "recall"; text = "RECALL"; color = P.blue; canAct = canAct and car.status == "active" and tonumber(car.queueCount or 0) == 0
		elseif car.status == "parked" then action = "launch"; text = "LAUNCH"; color = P.green
		elseif car.status == "upgrading" then text = "UPGRADING"; canAct = false
		elseif car.status == "queued" then text = "NEXT PASS"; canAct = false
		elseif car.status == "recalling" then text = "RETURNING"; canAct = false
		else canAct = false end
		local actId = car.id
		local actName = action
		styleBtn(act, actLabel, canAct, text, color)
		act.Activated:Connect(function()
			if not canAct then return end
			if actName == "recall" or actName == "launch" then actionRequest:FireServer(actName, actId) end
		end)
		total = total + 96
	end
	content.CanvasSize = UDim2.new(0, 0, 0, total)
end

local function buildShop()
	local y = 0
	local oddsBox = Instance.new("Frame"); oddsBox.Name = "TurboOdds"; oddsBox.Position = UDim2.new(0, 2, 0, 0); oddsBox.Size = UDim2.new(1, -12, 0, 122)
	oddsBox.BackgroundColor3 = P.card; oddsBox.BorderSizePixel = 0; oddsBox.Parent = content
	corner(oddsBox, 0.12); stroke(oddsBox, P.dark, 3)
	local boostText = ""
	if (tonumber(current.boostSeconds) or 0) > 0 then boostText = string.format("  |  BOOST x2 %dm left", math.ceil(current.boostSeconds / 60)) end
	local oddsLines = addText(oddsBox, tostring((current.shop and current.shop.oddsText) or "") .. string.format("\nIncome multiplier now: x%.2f%s", tonumber(current.incomeMultiplier) or 1, boostText), UDim2.new(0, 10, 0, 6), UDim2.new(1, -20, 1, -12), P.text, F_BODY, 8, 12, true)
	oddsLines.TextYAlignment = Enum.TextYAlignment.Top
	y = 130
	for _, item in ipairs((current.shop and current.shop.items) or {}) do
		local row = Instance.new("Frame"); row.Name = "TurboShopRow_" .. tostring(item.key); row.Position = UDim2.new(0, 2, 0, y); row.Size = UDim2.new(1, -12, 0, 82)
		row.BackgroundColor3 = P.card; row.BorderSizePixel = 0; row.Parent = content
		corner(row, 0.14); stroke(row, P.dark, 3); gradient(row, P.card)
		local name = addText(row, tostring(item.name), UDim2.new(0, 10, 0, 4), UDim2.new(1, -136, 0, 24), P.yellow, F_TITLE, 11, 17, true); stroke(name, P.dark, 2)
		local desc = addText(row, tostring(item.desc), UDim2.new(0, 10, 0, 28), UDim2.new(1, -136, 0, 50), P.text, F_BODY, 8, 12, true)
		desc.TextYAlignment = Enum.TextYAlignment.Top
		local buy, buyLabel = addBtn(row, "TurboShopBuy_" .. tostring(item.key), UDim2.new(1, -8, 0.5, 0), UDim2.new(0, 116, 0, 46), P.green, "BUY", { anchor = Vector2.new(1, 0.5), radius = 0.28, minSize = 8, maxSize = 13 })
		local canBuy = item.available == true and item.owned ~= true
		local text = "BUY\n" .. tostring(item.priceRobux) .. " R$"
		local color = P.green
		if item.owned == true then text = "OWNED"; color = P.gray elseif not item.available then text = "SOON"; color = P.gray end
		styleBtn(buy, buyLabel, canBuy, text, color)
		local key = tostring(item.key); local kind = tostring(item.kind)
		buy.Activated:Connect(function()
			if not canBuy then
				if item.owned ~= true then showToast(item.available and "Already owned." or "Not on sale yet. The real pass/product ID is still 0.", P.gray) end
				return
			end
			if kind == "pass" then actionRequest:FireServer("prompt_pass", key) else actionRequest:FireServer("prompt_product", key) end
		end)
		y = y + 88
	end
	content.CanvasSize = UDim2.new(0, 0, 0, y)
end

local function buildRewards()
	local y = 0
	local daily = Instance.new("Frame"); daily.Name = "TurboDaily"; daily.Position = UDim2.new(0, 2, 0, 0); daily.Size = UDim2.new(1, -12, 0, 86)
	daily.BackgroundColor3 = P.card; daily.BorderSizePixel = 0; daily.Parent = content
	corner(daily, 0.14); stroke(daily, P.dark, 3); gradient(daily, P.card)
	local dn = addText(daily, "DAILY REWARD", UDim2.new(0, 10, 0, 5), UDim2.new(1, -136, 0, 24), P.yellow, F_TITLE, 11, 17, true); stroke(dn, P.dark, 2)
	addText(daily, string.format("Streak %d day(s)  |  %s", tonumber(current.dailyStreak) or 0, current.dailyAvailable and ("Reward ready: " .. Shared.money(tonumber(current.dailyReward) or 0)) or "Already claimed today. Come back tomorrow."), UDim2.new(0, 10, 0, 30), UDim2.new(1, -136, 0, 48), P.text, F_BODY, 8, 12, true)
	local dbtn, dlabel = addBtn(daily, "TurboClaimDaily", UDim2.new(1, -8, 0.5, 0), UDim2.new(0, 116, 0, 46), P.green, "CLAIM", { anchor = Vector2.new(1, 0.5), radius = 0.28, minSize = 8, maxSize = 13 })
	local dailyReady = current.dailyAvailable == true
	styleBtn(dbtn, dlabel, dailyReady, dailyReady and ("CLAIM\n" .. Shared.money(tonumber(current.dailyReward) or 0)) or "CLAIMED", P.green)
	dbtn.Activated:Connect(function() if dailyReady then actionRequest:FireServer("claim_daily", "") end end)
	y = 98
	local nextDay = (tonumber(current.dailyStreak) or 0) + 1
	if not current.dailyAvailable then nextDay = tonumber(current.dailyStreak) or 1 end
	if nextDay < 1 then nextDay = 1 end
	if nextDay > 7 then nextDay = 7 end
	for day = 1, 7 do
		local row = Instance.new("Frame"); row.Name = "TurboDailyDay_" .. tostring(day); row.Position = UDim2.new(0, 2, 0, y); row.Size = UDim2.new(1, -12, 0, 28); row.BackgroundColor3 = P.card; row.BorderSizePixel = 0; row.Parent = content
		corner(row, 0.25); stroke(row, (day == nextDay) and P.yellow or P.dark, (day == nextDay) and 3 or 2); gradient(row, P.card)
		local claimed = day <= (tonumber(current.dailyStreak) or 0)
		local amt = Shared.DAILY_REWARDS[day] or 0
		addText(row, string.format("Day %d", day), UDim2.new(0, 10, 0, 0), UDim2.new(0, 70, 1, 0), (day == nextDay) and P.yellow or P.text, F_TITLE, 9, 14, true)
		addText(row, Shared.money(amt), UDim2.new(0, 84, 0, 0), UDim2.new(0, 120, 1, 0), claimed and P.gray or P.green, F_BODY, 9, 13, true)
		addText(row, claimed and "CLAIMED" or (day == nextDay and (current.dailyAvailable and "READY" or "NEXT") or "LOCKED"), UDim2.new(1, -100, 0, 0), UDim2.new(0, 92, 1, 0), claimed and P.gray or ((day == nextDay) and P.green or Color3.fromRGB(185,195,220)), F_BODY, 8, 11, false)
		y = y + 32
	end
	y = y + 6
	local hd = Instance.new("Frame"); hd.Name = "TurboQuestsHead"; hd.Position = UDim2.new(0, 2, 0, y); hd.Size = UDim2.new(1, -12, 0, 30); hd.BackgroundColor3 = P.panel; hd.BorderSizePixel = 0; hd.Parent = content
	corner(hd, 0.3); stroke(hd, P.dark, 2)
	addText(hd, "DAILY QUESTS", UDim2.new(0, 10, 0, 0), UDim2.new(1, -20, 1, 0), P.yellow, F_TITLE, 12, 18, true)
	local questY = y + 38
	for _, quest in ipairs(current.quests or {}) do
		local row = Instance.new("Frame"); row.Name = "TurboQuestRow_" .. tostring(quest.id); row.Position = UDim2.new(0, 2, 0, questY); row.Size = UDim2.new(1, -12, 0, 76)
		row.BackgroundColor3 = P.card; row.BorderSizePixel = 0; row.Parent = content
		corner(row, 0.14); stroke(row, P.dark, 3); gradient(row, P.card)
		local done = quest.claimed == true
		local progress, goal = tonumber(quest.progress) or 0, tonumber(quest.goal) or 0
		local ready = (not done) and progress >= goal
		local qn = addText(row, tostring(quest.label), UDim2.new(0, 10, 0, 5), UDim2.new(1, -136, 0, 24), P.yellow, F_TITLE, 11, 17, true); stroke(qn, P.dark, 2)
		addText(row, string.format("Progress %d / %d   |   Reward %s%s", progress, goal, Shared.money(tonumber(quest.reward) or 0), done and "   [CLAIMED]" or ""), UDim2.new(0, 10, 0, 32), UDim2.new(1, -136, 0, 36), done and P.gray or P.text, F_BODY, 8, 12, true)
		local qbtn, qlabel = addBtn(row, "TurboClaimQuest_" .. tostring(quest.id), UDim2.new(1, -8, 0.5, 0), UDim2.new(0, 116, 0, 46), P.green, "CLAIM", { anchor = Vector2.new(1, 0.5), radius = 0.28, minSize = 8, maxSize = 13 })
		local qtext, qcolor = "LOCKED", P.gray
		if done then qtext = "CLAIMED" elseif ready then qtext = "CLAIM\n" .. Shared.money(tonumber(quest.reward) or 0); qcolor = P.green end
		styleBtn(qbtn, qlabel, ready, qtext, qcolor)
		local qid = tostring(quest.id)
		qbtn.Activated:Connect(function()
			if ready then actionRequest:FireServer("claim_quest", qid) else showToast(done and "Already claimed today." or string.format("Quest not complete yet: %d / %d.", progress, goal), P.gray) end
		end)
		questY = questY + 84
	end
	content.CanvasSize = UDim2.new(0, 0, 0, questY)
end

local function buildSell()
	local y = 0
	local cars = current.cars or {}
	if #cars == 0 then addText(content, "No cars yet.", UDim2.new(0, 10, 0, 20), UDim2.new(1, -20, 0, 30), Color3.fromRGB(185, 195, 220), F_BODY, 12, 16) y = 60 end
	for _, car in ipairs(cars) do
		local tier = Shared.TIER_BY_INDEX[car.tier] or Shared.TIERS[1]
		local row = Instance.new("Frame"); row.Name = "TurboSellRow_" .. tostring(car.id); row.Position = UDim2.new(0, 2, 0, y); row.Size = UDim2.new(1, -12, 0, 64)
		row.BackgroundColor3 = P.card; row.BorderSizePixel = 0; row.Parent = content
		corner(row, 0.16); stroke(row, P.dark, 3); gradient(row, P.card)
		local chip = Instance.new("Frame"); chip.Position = UDim2.new(0, 8, 0, 18); chip.Size = UDim2.new(0, 28, 0, 28); chip.BackgroundColor3 = tier.color; chip.BorderSizePixel = 0; chip.Parent = row; corner(chip, 0.3); stroke(chip, P.dark, 2)
		local n = addText(row, string.format("%s  Lv %d", carLabel(car), tonumber(car.level) or 1), UDim2.new(0, 44, 0, 4), UDim2.new(1, -152, 0, 28), P.text, F_TITLE, 11, 17, true); stroke(n, P.dark, 2)
		addText(row, string.format("%s  |  Sell %s", STATUS_TEXT[car.status] or tostring(car.status or ""), Shared.money(tonumber(car.sellValue) or 0)), UDim2.new(0, 44, 0, 32), UDim2.new(1, -152, 0, 26), P.text, F_BODY, 8, 12, true)
		local sellBtn, sellLabel = addBtn(row, "TurboSellRowBtn_" .. tostring(car.id), UDim2.new(1, -8, 0.5, 0), UDim2.new(0, 104, 0, 44), P.red, "SELL", { anchor = Vector2.new(1, 0.5), radius = 0.28, minSize = 8, maxSize = 13 })
		local canSell = #cars > 1 and car.status == "parked" and (tonumber(car.queueCount) or 0) == 0
		local txt = "SELL"
		if #cars <= 1 then txt = "LAST CAR" elseif car.status ~= "parked" then txt = "NOT PARKED" elseif (tonumber(car.queueCount) or 0) > 0 then txt = "UPGRADING" end
		styleBtn(sellBtn, sellLabel, canSell, txt, P.red)
		sellBtn.Activated:Connect(function() if canSell then confirmSell(car) end end)
		y = y + 70
	end
	content.CanvasSize = UDim2.new(0, 0, 0, y)
end

local function buildIndex()
	local y = 0
	local list = current.collection or {}
	for i, item in ipairs(list) do
		local tier = Shared.TIERS[i] or Shared.TIERS[1]
		local row = Instance.new("Frame"); row.Name = "TurboIndexRow_" .. tostring(i); row.Position = UDim2.new(0, 2, 0, y); row.Size = UDim2.new(1, -12, 0, 46)
		row.BackgroundColor3 = P.card; row.BorderSizePixel = 0; row.Parent = content
		corner(row, 0.2); stroke(row, P.dark, 3)
		local chip = Instance.new("Frame"); chip.Position = UDim2.new(0, 8, 0, 11); chip.Size = UDim2.new(0, 24, 0, 24); chip.BackgroundColor3 = tier.color; chip.BorderSizePixel = 0; chip.Parent = row; corner(chip, 0.3); stroke(chip, P.dark, 2)
		local found = item.discovered == true
		local txt = string.format("%s  -  %s  -  owned %d  -  sell $%s", tostring(item.name), found and "FOUND" or "LOCKED", tonumber(item.owned) or 0, tostring(item.sellBase or 0))
		addText(row, txt, UDim2.new(0, 40, 0, 0), UDim2.new(1, -48, 1, 0), found and P.text or Color3.fromRGB(185, 195, 220), F_BODY, 8, 12, true)
		y = y + 52
	end
	content.CanvasSize = UDim2.new(0, 0, 0, y)
end

local function buildRanks()
	local y = 0
	local list = current.leaderboard or {}
	if #list == 0 then
		addText(content, "No players yet.", UDim2.new(0, 10, 0, 20), UDim2.new(1, -20, 0, 30), Color3.fromRGB(185, 195, 220), F_BODY, 12, 16); y = 60
	end
	for i, entry in ipairs(list) do
		local row = Instance.new("Frame"); row.Name = "TurboRankRow_" .. tostring(i); row.Position = UDim2.new(0, 2, 0, y); row.Size = UDim2.new(1, -12, 0, 46)
		row.BackgroundColor3 = (i == 1) and P.blue or P.card; row.BorderSizePixel = 0; row.Parent = content
		corner(row, 0.2); stroke(row, P.dark, 3)
		local txt = string.format("%d.  %s   -   earned %s   -   rebirths %d", i, tostring(entry.name), Shared.money(tonumber(entry.earned) or 0), tonumber(entry.rebirths) or 0)
		addText(row, txt, UDim2.new(0, 10, 0, 0), UDim2.new(1, -20, 1, 0), P.text, F_BODY, 8, 13, true)
		y = y + 52
	end
	content.CanvasSize = UDim2.new(0, 0, 0, y)
end

local function buildRebirth()
	local body = addText(content, string.format("Rebirths: %d\nIncome multiplier: x%.2f\nNext rebirth cost: %s\n\nRebirth resets cash to %s, your cars, upgrades, pity and car price. You keep your collection, quests and daily streak.", tonumber(current.rebirths) or 0, tonumber(current.rebirthMultiplier) or 1, Shared.money(tonumber(current.rebirthCost) or 0), Shared.money(Shared.STARTING_CASH)), UDim2.new(0, 6, 0, 4), UDim2.new(1, -12, 0, 260), P.text, F_BODY, 10, 15, true)
	body.TextYAlignment = Enum.TextYAlignment.Top
	content.CanvasSize = UDim2.new(0, 0, 0, 270)
	local ready = current.canRebirth == true
	styleBtn(mainBtn, mainLabel, ready, string.format("REBIRTH  %s", Shared.money(tonumber(current.rebirthCost) or 0)), P.yellow)
end

local function buildSettings()
	local y = 0
	local function row(name, labelText)
		local rowF = Instance.new("Frame"); rowF.Name = "TurboSet_" .. name; rowF.Position = UDim2.new(0, 2, 0, y); rowF.Size = UDim2.new(1, -12, 0, 64)
		rowF.BackgroundColor3 = P.card; rowF.BorderSizePixel = 0; rowF.Parent = content
		corner(rowF, 0.16); stroke(rowF, P.dark, 1)
		local l = addText(rowF, labelText, UDim2.new(0, 12, 0, 0), UDim2.new(0.5, -12, 1, 0), P.yellow, F_TITLE, 12, 20, true); stroke(l, P.dark, 2)
		y = y + 72
		return rowF
	end
	local soundRow = row("SOUND", "SOUND")
	local soundBtn, soundLabel = addBtn(soundRow, "TurboSoundBtn", UDim2.new(1, -10, 0.5, 0), UDim2.new(0, 120, 0, 42), P.green, "ON", { anchor = Vector2.new(1, 0.5), radius = 0.3, maxSize = 15 })
	local function refreshSound() styleBtn(soundBtn, soundLabel, true, settings.sound and "ON" or "OFF", settings.sound and P.green or P.gray) end
	refreshSound()
	soundBtn.Activated:Connect(function()
		settings.sound = not settings.sound
		refreshSound()
		if settings.sound then playSound("toggle") end
	end)
	local musicRow = row("MUSIC", "MUSIC")
	local musicBtn, musicLabel = addBtn(musicRow, "TurboMusicBtn", UDim2.new(1, -10, 0.5, 0), UDim2.new(0, 120, 0, 42), P.green, "ON", { anchor = Vector2.new(1, 0.5), radius = 0.3, maxSize = 15 })
	local musicSound = SoundService:FindFirstChild("TurboMusic") or Instance.new("Sound"); musicSound.Name = "TurboMusic"; musicSound.Looped = true; musicSound.Volume = 0.25; musicSound.Parent = SoundService
	local function refreshMusic()
		styleBtn(musicBtn, musicLabel, true, settings.music and "ON" or "OFF", settings.music and P.green or P.gray)
		if settings.sound and settings.music and musicSound.SoundId ~= "" then
			if not musicSound.IsPlaying then musicSound:Play() end
		else
			pcall(function() musicSound:Stop() end)
		end
	end
	refreshMusic()
	musicBtn.Activated:Connect(function() settings.music = not settings.music; refreshMusic() end)
	-- secret sound volume slider
	local secretRow = row("SFX VOLUME", "SFX VOLUME")
	local secretTrack = Instance.new("Frame"); secretTrack.Name = "TurboSecretTrack"; secretTrack.AnchorPoint = Vector2.new(1, 0.5); secretTrack.Position = UDim2.new(1, -10, 0.5, 0); secretTrack.Size = UDim2.new(0, 150, 0, 8); secretTrack.BackgroundColor3 = P.dark; secretTrack.BorderSizePixel = 0; secretTrack.Parent = secretRow; corner(secretTrack, 1)
	local secretFill = Instance.new("Frame"); secretFill.Name = "Fill"; secretFill.Size = UDim2.new(settings.sfxVolume, 0, 1, 0); secretFill.BackgroundColor3 = P.green; secretFill.BorderSizePixel = 0; secretFill.Parent = secretTrack; corner(secretFill, 1)
	local secretKnob = Instance.new("TextButton"); secretKnob.Name = "Knob"; secretKnob.AnchorPoint = Vector2.new(0.5, 0.5); secretKnob.Position = UDim2.new(settings.sfxVolume, 0, 0.5, 0); secretKnob.Size = UDim2.new(0, 18, 0, 18); secretKnob.BackgroundColor3 = P.yellow; secretKnob.Text = ""; secretKnob.Parent = secretTrack; corner(secretKnob, 1)
	local secretPct = addText(secretRow, string.format("%d%%", math.floor((settings.sfxVolume or 1) * 100 + 0.5)), UDim2.new(1, -175, 0, 0), UDim2.new(0, 60, 1, 0), P.text, F_BODY, 10, 14, true); secretPct.TextXAlignment = Enum.TextXAlignment.Right
	local draggingSecret = false
	local function updateSecretVolume(rel)
		rel = math.clamp(rel, 0, 1)
		settings.sfxVolume = rel
		secretFill.Size = UDim2.new(rel, 0, 1, 0)
		secretKnob.Position = UDim2.new(rel, 0, 0.5, 0)
		secretPct.Text = string.format("%d%%", math.floor(rel * 100 + 0.5))
		for _, s in ipairs(activeSfxSounds) do
			if s and s.Parent then
				local base = s:GetAttribute("SfxBaseVolume") or 0.4
				s.Volume = base * rel
			end
		end
		actionRemote:FireServer("set_sfx_volume", tostring(math.floor(rel * 100 + 0.5)))
	end
	local function secretFromInput(input)
		local trackPos = secretTrack.AbsolutePosition.X
		local trackWidth = secretTrack.AbsoluteSize.X
		if trackWidth <= 0 then return end
		updateSecretVolume((input.Position.X - trackPos) / trackWidth)
	end
	secretTrack.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			draggingSecret = true
			secretFromInput(input)
		end
	end)
	secretKnob.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			draggingSecret = true
		end
	end)
	UserInputService.InputChanged:Connect(function(input)
		if draggingSecret and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
			secretFromInput(input)
		end
	end)
	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
			draggingSecret = false
		end
	end)

	local qualityRow = row("QUALITY", "QUALITY")
	local qualityButtons = {}
	local function refreshQuality()
		for name, btn in pairs(qualityButtons) do
			local lbl = btn:FindFirstChildOfClass("TextLabel")
			styleBtn(btn, lbl, true, name, settings.quality == name and P.blue or P.gray)
		end
	end
	for i, name in ipairs({ "LOW", "MED", "HIGH" }) do
		local b, lbl = addBtn(qualityRow, "TurboQuality_" .. name, UDim2.new(1, -10 - (3 - i) * 78, 0.5, 0), UDim2.new(0, 72, 0, 42), P.gray, name, { anchor = Vector2.new(1, 0.5), radius = 0.3, minSize = 8, maxSize = 13 })
		qualityButtons[name] = b
		b.Activated:Connect(function() settings.quality = name; refreshQuality() end)
	end
	refreshQuality()
	addText(content, "Settings apply on this device for this session. HIGH keeps all car effects; LOW turns off trails and particles for speed.", UDim2.new(0, 6, 0, y + 4), UDim2.new(1, -12, 0, 56), Color3.fromRGB(185, 195, 220), F_BODY, 8, 12, true).TextYAlignment = Enum.TextYAlignment.Top
	content.CanvasSize = UDim2.new(0, 0, 0, y + 70)
end

-- ===== panel control =====
local SMALL_TABS = { SELL = true, DAILY = true, QUESTS = true, INDEX = true, RANKS = true, REBIRTH = true, SETTINGS = true }
local function updateTabOutlines()
	for tabName, st in pairs(tabStrokes) do
		local active = false
		if openTab then
			if tabName == openTab then active = true
			elseif openTab == "REWARDS" and (tabName == "DAILY" or tabName == "QUESTS") then active = true end
		end
		st.Color = active and P.yellow or P.dark
		if active then st.Thickness = 4.5 elseif SMALL_TABS[tabName] then st.Thickness = 2.5 else st.Thickness = 3 end
	end
end
local function updateBottomBar()
	mainBtn.Visible = true
	if openTab == "GARAGE" then
		bottomBar.Visible = true
		qtyBtn.Visible = true
		qtyLabel.Text = buyQty == 1 and "x1" or "x5"
		styleBtn(qtyBtn, qtyLabel, true, buyQty == 1 and "BUY x1" or "BUY x5", P.blue)
		mainBtn.Position = UDim2.new(0, 112, 0, 0); mainBtn.Size = UDim2.new(1, -112, 0, 52)
		local cost = tonumber(current.spinCost) or Shared.SPIN_COST
		local owned = #(current.cars or {})
		local maxCars = tonumber(current.maxCars) or Shared.MAX_CARS
		local busy = spinPending or revealActive
		local canSpin = current.claimed == true and current.hasGarage == true and not busy and current.padBusy == nil and owned < maxCars and (tonumber(current.cash) or 0) + 0.0001 >= cost
		styleBtn(mainBtn, mainLabel, false, "", P.gray)
		mainBtn.Visible = false
		content.Size = UDim2.new(1, -24, 0, 296)
	elseif openTab == "DEALERSHIP" then
		bottomBar.Visible = true
		qtyBtn.Visible = true
		qtyLabel.Text = buyQty == 1 and "x1" or "x5"
		styleBtn(qtyBtn, qtyLabel, true, buyQty == 1 and "BUY x1" or "BUY x5", P.blue)
		mainBtn.Position = UDim2.new(0, 112, 0, 0); mainBtn.Size = UDim2.new(1, -112, 0, 52)
		mainBtn.Visible = true
		local cost = tonumber(current.spinCost) or Shared.SPIN_COST
		local owned = #(current.cars or {})
		local maxCars = tonumber(current.maxCars) or Shared.MAX_CARS
		local busy = spinPending or revealActive
		local canSpin = current.claimed == true and current.hasGarage == true and not busy and current.padBusy == nil and owned < maxCars and (tonumber(current.cash) or 0) + 0.0001 >= cost
		styleBtn(mainBtn, mainLabel, canSpin, busy and "DRAWING..." or string.format("BUY RANDOM CAR  %s", Shared.money(cost)), P.green)
		content.Size = UDim2.new(1, -24, 0, 296)
	elseif openTab == "REBIRTH" then
		bottomBar.Visible = true
		mainBtn.Visible = true
		qtyBtn.Visible = false
		mainBtn.Position = UDim2.new(0, 0, 0, 0); mainBtn.Size = UDim2.new(1, 0, 0, 52)
		content.Size = UDim2.new(1, -24, 0, 296)
	else
		bottomBar.Visible = false
		content.Size = UDim2.new(1, -24, 0, 356)
	end
end
refreshTab = function(keepScroll)
	local prevY = content.CanvasPosition.Y
	for _, c in ipairs(content:GetChildren()) do c:Destroy() end
	if openTab == "DEALERSHIP" then buildDealership()
	elseif openTab == "GARAGE" then buildGarage()
	elseif openTab == "DRIVERS" then buildDrivers()
	elseif openTab == "SHOP" then buildShop()
	elseif openTab == "REWARDS" then buildRewards()
	elseif openTab == "SELL" then buildSell()
	elseif openTab == "INDEX" then buildIndex()
	elseif openTab == "RANKS" then buildRanks()
	elseif openTab == "REBIRTH" then buildRebirth()
	elseif openTab == "SETTINGS" then buildSettings() end
	updateBottomBar()
	local maxY = math.max(0, content.CanvasSize.Y.Offset - content.AbsoluteSize.Y)
	if keepScroll then content.CanvasPosition = Vector2.new(0, math.min(prevY, maxY)) else content.CanvasPosition = Vector2.new(0, 0) end
end
openPanel = function(tabName, section)
	openTab = tabName
	panel.Visible = true
	subBar.Visible = (tabName == "GARAGE" or tabName == "DRIVERS" or tabName == "SELL" or tabName == "INDEX")
	title.Text = tabName
	updateTabOutlines()
	refreshTab(false)
	if section == "QUESTS" then content.CanvasPosition = Vector2.new(0, 100) elseif section == "DAILY" then content.CanvasPosition = Vector2.new(0, 0) end
	if tabName == "SHOP" then actionRequest:FireServer("shop_policy", "") end
end
closePanel = function()
	openTab = nil
	panel.Visible = false
	subBar.Visible = false
	updateTabOutlines()
end
mainBtn.Activated:Connect(function()
	if openTab == "GARAGE" or openTab == "DEALERSHIP" then
		if mainBtn.Active then
			spinPending = true
			updateBottomBar()
			actionRequest:FireServer("spin", "")
			task.delay(3, function() if spinPending then spinPending = false; if openTab == "GARAGE" then updateBottomBar() end end end)
		end
	elseif openTab == "REBIRTH" then
		if mainBtn.Active then
			playSound("toggle")
			showConfirm(string.format("Rebirth for %s? Cash resets to %s and cars + upgrades reset. Income becomes x%.2f.", Shared.money(tonumber(current.rebirthCost) or 0), Shared.money(Shared.STARTING_CASH), 1 + Shared.REBIRTH_INCOME_BONUS * ((tonumber(current.rebirths) or 0) + 1)), function() actionRequest:FireServer("rebirth", "") end)
		end
	end
end)

local refreshScheduled = false
local function scheduleRefresh()
	if refreshScheduled then return end
	refreshScheduled = true
	task.delay(0.25, function()
		refreshScheduled = false
		if openTab then refreshTab(true) end
	end)
end

-- ===== reveal (real spin result from the server) =====
local function playReveal(spin)
	if type(spin) ~= "table" then spinPending = false; revealActive = false; return end
	local tier = Shared.TIER_BY_INDEX[spin.tier] or Shared.TIERS[1]
	local secretName = (type(spin.secretName) == "string" and spin.secretName) or (type(spin.secretType) == "string" and Shared.secretCarName(spin.secretType)) or nil
	local displayName = secretName or tier.name
	revealActive = true; spinPending = false
	revealToken = revealToken + 1
	local token = revealToken
	revealOverlay.Visible = true
	revealTitle.Text = "???"; revealTitle.TextColor3 = P.yellow
	revealSub.Text = "The chest is opening..."; revealSub.TextColor3 = P.text
	revealCard.BackgroundColor3 = P.panel
	revealGrad.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, P.panelHi), ColorSequenceKeypoint.new(1, P.panel) })
	task.spawn(function()
		local started = os.clock()
		while os.clock() - started < 0.85 and token == revealToken do
			local t2 = os.clock() - started
			revealTitle.Text = ((math.floor(t2 * 8) % 2) == 0) and "???" or "? ? ?"
			task.wait(0.04)
		end
		if token ~= revealToken then revealActive = false; return end
		revealCard.BackgroundColor3 = tier.color
		revealGrad.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, tier.color:Lerp(Color3.fromRGB(255, 255, 255), 0.3)), ColorSequenceKeypoint.new(1, tier.color) })
		revealTitle.Text = displayName; revealTitle.TextColor3 = P.text
		revealSub.Text = string.format("Speed %d  |  %s/lap  |  LAUNCHING FROM GARAGE!", spin.speed or 0, Shared.money(spin.income or 0))
		flashScreen(Color3.fromRGB(255, 255, 255))
		playSound("buy", 0.6, 1.0)
		spawnBurst(Vector3.new(0, 5.6, -6.5), tier.color, tier.color:Lerp(Color3.fromRGB(255, 255, 255), 0.4), 160, 14)
		spawnFloatText(Vector3.new(0, 8.6, -8.2), displayName, tier.accent, tier.color, "TurboRevealPopupHost", "TurboRevealPopup")
		if (tonumber(spin.tier) or 1) >= 6 then
			spawnBurst(Vector3.new(0, 5.6, -6.5), Color3.fromRGB(255, 235, 120), tier.color, 220, 18)
			flashScreen(tier.color)
		end
		task.wait(1.3)
		if token == revealToken then revealOverlay.Visible = false; revealActive = false; if openTab == "GARAGE" then updateBottomBar() end end
	end)
end

-- ===== cosmetics and quality =====
local function applyVipCosmetics()
	local vip = current.passes ~= nil and current.passes.vip == true
	local world = workspace:FindFirstChild("RacingTycoonWorld"); if not world then return end
	local lotsFolder = world:FindFirstChild("Lots"); if not lotsFolder then return end
	local localUserId = player.UserId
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
						elseif not vip and glow then glow:Destroy() end
					end
				end
			end
		end
	end
end
local function applyQuality()
	local world = workspace:FindFirstChild("RacingTycoonWorld"); if not world then return end
	local lotsFolder = world:FindFirstChild("Lots"); if not lotsFolder then return end
	for _, lot in ipairs(lotsFolder:GetChildren()) do
		local interior = lot:FindFirstChild("Interior")
		local active = interior and interior:FindFirstChild("ActiveCars")
		if active then
			for _, d in ipairs(active:GetChildren()) do
				if d:IsA("Model") then
					for _, e in ipairs(d:GetDescendants()) do
						if e:IsA("Trail") then
							e.Enabled = settings.quality ~= "LOW"
						elseif e:IsA("ParticleEmitter") and (e.Name == "TierSparkles" or e.Name == "TireFire" or e.Name == "TierFire" or e.Name == "TierLightning") then
							e.Enabled = settings.quality ~= "LOW"
							if e.Name == "TierSparkles" then e.Rate = settings.quality == "MED" and 8 or 18 end
						end
					end
				end
			end
		end
	end
end
local slowClock = 0
local function slowTick()
	if os.clock() - slowClock < 1 then return end
	slowClock = os.clock()
	applyVipCosmetics()
	applyQuality()
end

-- ===== server state =====
local function applyState(snapshot)
	if type(snapshot) ~= "table" then return end
	current.claimed = snapshot.claimed == true; current.cash = tonumber(snapshot.cash) or 0; current.incomePerSec = tonumber(snapshot.incomePerSec) or 0; current.activeCarCount = tonumber(snapshot.activeCarCount) or 0; current.cars = snapshot.cars or {}; current.padBusy = snapshot.padBusy; current.storage = tostring(snapshot.storage or "session")
	current.pityEpic = tonumber(snapshot.pityEpic) or 0; current.pityLegendary = tonumber(snapshot.pityLegendary) or 0; current.spinCost = tonumber(snapshot.spinCost) or Shared.SPIN_COST; current.lastSpin = snapshot.lastSpin
	current.hasGarage = snapshot.hasGarage == true; current.playerHasLot = snapshot.playerHasLot == true; current.notice = tostring(snapshot.notice or "")
	current.buys = tonumber(snapshot.buys) or 0; current.rebirths = tonumber(snapshot.rebirths) or 0
	current.rebirthMultiplier = tonumber(snapshot.rebirthMultiplier) or 1; current.incomeMultiplier = tonumber(snapshot.incomeMultiplier) or 1; current.rebirthCost = tonumber(snapshot.rebirthCost) or 0; current.canRebirth = snapshot.canRebirth == true
	current.dailyStreak = tonumber(snapshot.dailyStreak) or 0; current.dailyAvailable = snapshot.dailyAvailable == true; current.dailyReward = tonumber(snapshot.dailyReward) or 0
	current.quests = snapshot.quests or {}; current.leaderboard = snapshot.leaderboard or {}; current.tutorialStep = tonumber(snapshot.tutorialStep) or 99; current.tutorialText = tostring(snapshot.tutorialText or "")
	current.collection = snapshot.collection or {}; current.maxCars = tonumber(snapshot.maxCars) or Shared.MAX_CARS; current.garageSlots = tonumber(snapshot.garageSlots) or 0; current.slotCost = tonumber(snapshot.slotCost) or Shared.GARAGE_SLOT_BASE_COST
	current.passes = snapshot.passes or { cash2x = false, slots = false, auto = false, vip = false, rebirth2x = false }
	current.shop = snapshot.shop or { items = {}, oddsText = "", paidRandomRestricted = false }
	current.boostSeconds = tonumber(snapshot.boostSeconds) or 0
	settings.sfxVolume = math.clamp(tonumber(snapshot.sfxVolume) or settings.sfxVolume or 1, 0, 1)
	local incomingSequence = tonumber(snapshot.spinSequence) or 0
	if not stateReceived then stateReceived = true; if incomingSequence > lastSpinSequence then lastSpinSequence = incomingSequence end end
	if current.dailyAvailable and not dailyShownOnce and openTab == nil then
		dailyShownOnce = true
		task.delay(0.8, function() if openTab == nil then openPanel("DAILY") end end)
	end
	cashLabel.Text = Shared.formatNumber(current.cash)
	incomeLabel.Text = Shared.money(current.incomePerSec) .. "/sec"
	activeLabel.Text = string.format("Cars %d/%d", tonumber(current.activeCarCount) or 0, tonumber(current.maxCars) or Shared.MAX_CARS)
	local notice = current.notice
	noticeLabel.Text = notice
	if notice ~= lastNotice then
		lastNotice = notice
		if notice ~= "" then
			if notice:find("You need") or notice:find("Not enough") or notice:find("garage is full") or notice:find("busy") or notice:find("Wait for") or notice:find("cannot") or notice:find("already") then
				showToast(notice, P.red); playSound("error", 0.35, 0.85)
			elseif notice:find("claimed") or notice:find("upgraded") or notice:find("complete") or notice:find("Sold") or notice:find("Thanks") or notice:find("activated") then
				showToast(notice, P.green)
			elseif notice:find("will pull") or notice:find("Launching") or notice:find("Dealership") then
				showToast(notice, P.blue)
			end
		end
	end
	local showTutorial = (tonumber(current.tutorialStep) or 99) < 99 and current.tutorialText ~= ""
	tutorialFrame.Visible = showTutorial
	if showTutorial then tutorialLabel.Text = current.tutorialText end
	slowTick()
	local spin = snapshot.lastSpin
	if type(spin) == "table" and tonumber(spin.sequence) and spin.sequence > lastSpinSequence then
		lastSpinSequence = spin.sequence
		playReveal(spin)
	end
	if type(snapshot.offlineReward) == "table" and (tonumber(snapshot.offlineReward.amount) or 0) > 0 and not welcomeCard.Visible then
		local reward = snapshot.offlineReward
		local seconds = math.max(0, tonumber(reward.seconds) or 0); local timeText
		if seconds >= 3600 then timeText = string.format("%dh %dm", math.floor(seconds / 3600), math.floor((seconds % 3600) / 60)) else timeText = string.format("%dm", math.max(1, math.floor(seconds / 60 + 0.5))) end
		welcomeLabel.Text = string.format("Welcome back! You earned %s while away for %s.", Shared.money(tonumber(reward.amount) or 0), timeText)
		welcomeCard.Visible = true
		welcomeToken = welcomeToken + 1
		local token = welcomeToken
		task.delay(12, function() if token == welcomeToken then welcomeCard.Visible = false end end)
	end
	if type(snapshot.reward) == "table" then
		local reward = snapshot.reward; local amount = tonumber(reward.amount); local position = reward.position
		if amount and amount > 0 and typeof(position) == "Vector3" then
			spawnFloatText(position, "+" .. Shared.money(amount), Color3.fromRGB(255, 226, 88), Color3.fromRGB(255, 103, 26), "LapPopupHost", "LapPopup")
			playSound("cash", 0.25, 1.4)
		end
	end
	scheduleRefresh()
	if type(snapshot.offlineReward) == "table" and (tonumber(snapshot.offlineReward.amount) or 0) > 0 then slowTick() end
end

stateUpdated.OnClientEvent:Connect(applyState)
panelOpened.OnClientEvent:Connect(function(which)
	if which == "upgrade" then openPanel("GARAGE")
	elseif which == "monitor" then openPanel("DRIVERS")
	elseif which == "gacha" then openPanel("DEALERSHIP") end
end)
fxEvent.OnClientEvent:Connect(function(payload)
	if type(payload) ~= "table" then return end
	if payload.type == "upgrade" then
		-- upgrade start: short spark sound, the big popup comes with "levelup"
		playSound("spark", 0.3, 1.4)
	elseif payload.type == "levelup" then
		showLevelUp(payload)
	elseif payload.type == "whoosh" then
		playSound("whoosh", 0.35, 1.0)
	elseif payload.type == "collision" then
		playSound("collision", 0.6, 1.0)
	elseif payload.type == "fling" then
		playSound("collision", 0.6, 1.0)
		playSound("whoosh", 0.4, 1.1)
		local char = player.Character; local hrp = char and char:FindFirstChild("HumanoidRootPart")
		local hum = char and char:FindFirstChildOfClass("Humanoid")
		local vel = payload.velocity
		if typeof(vel) == "Vector3" then
			-- clamp so the player is never thrown out of the map
			if vel.Magnitude > 90 then vel = vel.Unit * 90 end
			if vel.Y > 50 then vel = Vector3.new(vel.X, 50, vel.Z) end
		end
		if hrp then pcall(function() hrp.AssemblyLinearVelocity = vel end) end
		if hum then pcall(function() hum.PlatformStand = true; hum:ChangeState(Enum.HumanoidStateType.Ragdoll) end) end
		task.delay(tonumber(payload.airTime) or 1.2, function()
			if hum and hum.Parent then pcall(function() hum.PlatformStand = false; hum:ChangeState(Enum.HumanoidStateType.GettingUp) end) end
		end)
	elseif payload.type == "secret_finish" then
		playSound("secret_finish", 0.5, 1.0)
	elseif payload.type == "secret_pass" then
		playSound("secret_pass", 0.4, 1.0)
	elseif payload.type == "secret_aura" then
		playSound("secret_aura", 0.35, 1.0)
	elseif payload.type == "secret_aura_finish" then
		playSound("secret_aura_finish", 0.55, 1.0)
	end
end)

-- ===== smooth car movement (client-side interpolation) =====
-- Server moves anchored car parts; replication arrives in steps. Lerp each part toward
-- the latest server CFrame so motion looks smooth. Server stays authoritative.
local RunService = game:GetService("RunService")
local smoothCars = {}
local carModels = {}
local carEngineSounds = {}
local function trackCarModel(model)
	if smoothCars[model] then return end
	local data = { parts = {} }
	for _, desc in ipairs(model:GetDescendants()) do
		if desc:IsA("BasePart") then
			local entry = { target = desc.CFrame, display = desc.CFrame, ignore = false }
			data.parts[desc] = entry
			desc:GetPropertyChangedSignal("CFrame"):Connect(function()
				if entry.ignore then return end
				entry.target = desc.CFrame
			end)
		end
	end
	smoothCars[model] = data
	carModels[model] = { lastPos = nil, lastTime = 0, speed = 0, whooshCd = 0 }
	model.AncestryChanged:Connect(function()
		if not model.Parent then smoothCars[model] = nil end
	end)
end
local function scanActiveCars()
	for _, desc in ipairs(workspace:GetDescendants()) do
		if desc:IsA("Folder") and desc.Name == "ActiveCars" then
			for _, m in ipairs(desc:GetChildren()) do
				if m:IsA("Model") then trackCarModel(m) end
			end
			desc.ChildAdded:Connect(function(child)
				if child:IsA("Model") then trackCarModel(child) end
			end)
		end
	end
end
scanActiveCars()
workspace.DescendantAdded:Connect(function(d)
	if d:IsA("Folder") and d.Name == "ActiveCars" then
		for _, m in ipairs(d:GetChildren()) do if m:IsA("Model") then trackCarModel(m) end end
		d.ChildAdded:Connect(function(child) if child:IsA("Model") then trackCarModel(child) end end)
	end
end)
RunService.RenderStepped:Connect(function(dt)
	local alpha = math.clamp(dt * 12, 0, 1)
	for model, data in pairs(smoothCars) do
		if model.Parent then
			for part, entry in pairs(data.parts) do
				if part.Parent then
					entry.display = entry.display:Lerp(entry.target, alpha)
					entry.ignore = true
					part.CFrame = entry.display
					entry.ignore = false
				end
			end
		else
			smoothCars[model] = nil
		end
	end
end)

layoutRoot()

-- ===== car pass-by engine sounds (client side) =====
local function updateCarSounds(dt)
	if not settings.sound then return end
	local hrp = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	local camPos = (workspace.CurrentCamera and workspace.CurrentCamera.CFrame.Position) or (hrp and hrp.Position) or Vector3.new(0,0,0)
	-- collect active car models
	local list = {}
	for model, info in pairs(carModels) do
		if model.Parent then
			local root = model.PrimaryPart or model:FindFirstChildWhichIsA("BasePart")
			if root then
				local pos = root.Position
				local dist = (pos - camPos).Magnitude
				-- speed estimate
				if info.lastPos then
					local dt2 = math.max(0.001, os.clock() - info.lastTime)
					info.speed = (pos - info.lastPos).Magnitude / dt2
				end
				info.lastPos = pos
				info.lastTime = os.clock()
				list[#list+1] = { model = model, info = info, root = root, pos = pos, dist = dist }
			end
		else
			carModels[model] = nil
			if carEngineSounds[model] then pcall(function() carEngineSounds[model]:Destroy() end); carEngineSounds[model] = nil end
		end
	end
	table.sort(list, function(a,b) return a.dist < b.dist end)
	-- only nearest 6 play
	local playing = {}
	for i = 1, math.min(6, #list) do playing[list[i].model] = true end
	for _, entry in ipairs(list) do
		local model = entry.model; local info = entry.info
		local snd = carEngineSounds[model]
		if not snd then
			snd = Instance.new("Sound")
			snd.Name = "TurboCarEngine"
			snd.SoundId = "rbxassetid://" .. tostring(Shared.CAR_ENGINE_SOUND or 6593564565)
			snd.Looped = true
			snd.RollOffMaxDistance = 120
			snd.RollOffMode = Enum.RollOffMode.InverseTapered
			snd.EmitterSize = 4
			snd.Parent = entry.root
			carEngineSounds[model] = snd
		end
		local vol = (settings.sfxVolume or 1) * 0.25
		if not settings.sound then vol = 0 end
		snd.Volume = vol
		if playing[model] then
			if not snd.IsPlaying then pcall(function() snd:Play() end) end
			-- pitch by speed
			local pitch = 0.8 + math.clamp(info.speed / 80, 0, 1.2)
			snd.PlaybackSpeed = pitch
		else
			if snd.IsPlaying then pcall(function() snd:Stop() end) end
		end
		-- whoosh when passes close to local player
		if hrp then
			local d = (entry.pos - hrp.Position).Magnitude
			if d < 12 and info.speed > 20 then
				local now = os.clock()
				if now >= (info.whooshCd or 0) then
					info.whooshCd = now + 2.0
					-- play short whoosh at player
					local w = Instance.new("Sound")
					w.SoundId = "rbxassetid://" .. tostring(Shared.CAR_WHOOSH_SOUND or 12222095)
					w.Volume = (settings.sfxVolume or 1) * 0.35
					w.Parent = hrp
					pcall(function() hrp.Parent:FindFirstChildOfClass("Humanoid") end)
					pcall(function() SoundService:PlayLocalSound(w) end)
					Debris:AddItem(w, 2)
				end
			end
		end
	end
end
RunService.RenderStepped:Connect(function(dt)
	pcall(updateCarSounds, dt)
end)

