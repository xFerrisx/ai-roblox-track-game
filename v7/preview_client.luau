-- ============================================================
-- PHASE 4 PREVIEW ONLY (Turbo Arcade) - appended in TurboArcadePreview.rbxl only.
-- Builds a mock HUD ScreenGui in PlayerGui with sample values and hides the old HUD.
-- Every mock button works in Play: GARAGE / DRIVERS / SHOP / REWARDS open their panel,
-- the X closes the panel, UPGRADE / BUY RANDOM CAR / BUY / CLAIM change the sample
-- values (cash, car levels, cars, passes, rewards) and show a short message.
-- A separate preview control bar sets camera views (UI, LOOP, START, BEND, STRAIGHT,
-- STATION) and Upgrade Station states (IDLE, MID-UPGRADE, BUSY).
-- Nothing here touches real game data; the real hookup comes in the full rollout.
-- ============================================================
do
	local P = {
		panel = Color3.fromRGB(24, 34, 65), card = Color3.fromRGB(39, 54, 95), text = Color3.fromRGB(255, 255, 255),
		green = Color3.fromRGB(53, 212, 90), blue = Color3.fromRGB(36, 168, 255), yellow = Color3.fromRGB(255, 212, 59),
		red = Color3.fromRGB(255, 71, 87), gray = Color3.fromRGB(124, 132, 156), dark = Color3.fromRGB(12, 16, 30),
		bodyBasic = Color3.fromRGB(195, 202, 214), trimBasic = Color3.fromRGB(91, 100, 117),
		bodyEpic = Color3.fromRGB(155, 77, 255), trimEpic = Color3.fromRGB(43, 16, 85),
		bodyLeg = Color3.fromRGB(255, 194, 26), trimLeg = Color3.fromRGB(26, 26, 26),
	}
	local F_TITLE = Enum.Font.LuckiestGuy
	local F_BODY = Enum.Font.GothamBold
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	-- the client script re-runs on respawn, so remove any old mock first
	local oldMock = playerGui:FindFirstChild("TurboArcadeHUD")
	if oldMock then oldMock:Destroy() end
	local oldControls = playerGui:FindFirstChild("TurboArcadePreviewControls")
	if oldControls then oldControls:Destroy() end
	local mock = Instance.new("ScreenGui")
	mock.Name = "TurboArcadeHUD"; mock.ResetOnSpawn = false; mock.IgnoreGuiInset = false; mock.DisplayOrder = 50; mock.Parent = playerGui
	-- preview test controls stay on screen while the mock HUD is hidden for track / station views
	local controls = Instance.new("ScreenGui")
	controls.Name = "TurboArcadePreviewControls"; controls.ResetOnSpawn = false; controls.IgnoreGuiInset = false; controls.DisplayOrder = 51; controls.Parent = playerGui

	local function corner(obj, radius)
		local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(radius or 0.16, 0); c.Parent = obj; return c
	end
	local function stroke(obj, color, thickness)
		local s = Instance.new("UIStroke"); s.Color = color or P.dark; s.Thickness = thickness or 3; s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border; s.Parent = obj; return s
	end
	local function gradient(obj, top, bottom)
		local g = Instance.new("UIGradient"); g.Rotation = 90
		g.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, top), ColorSequenceKeypoint.new(1, bottom) }); g.Parent = obj; return g
	end
	local function addText(parent, text, pos, size, color, font, minSize, maxSize, alignLeft)
		local l = Instance.new("TextLabel"); l.BackgroundTransparency = 1; l.Text = text; l.Position = pos; l.Size = size
		l.Font = font or F_BODY; l.TextColor3 = color or P.text; l.TextScaled = true
		l.TextXAlignment = alignLeft and Enum.TextXAlignment.Left or Enum.TextXAlignment.Center
		l.TextYAlignment = Enum.TextYAlignment.Center
		local con = Instance.new("UITextSizeConstraint"); con.MinTextSize = minSize or 10; con.MaxTextSize = maxSize or 26; con.Parent = l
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
	local function money(n)
		if n >= 1000000 then return string.format("%.2fM", n / 1000000) end
		if n >= 1000 then return string.format("%.1fK", n / 1000) end
		return tostring(math.floor(n + 0.5))
	end

	-- ---------------- sample data (mock only) ----------------
	local TIER = {
		[1] = { name = "BASIC", body = P.bodyBasic, trim = P.trimBasic, speed = 62, lap = 24, per = 1.3, cost = 60 },
		[2] = { name = "EPIC", body = P.bodyEpic, trim = P.trimEpic, speed = 108, lap = 82, per = 7.0, cost = 280 },
		[3] = { name = "LEGENDARY", body = P.bodyLeg, trim = P.trimLeg, speed = 132, lap = 140, per = 14.6, cost = 600 },
	}
	local state = {
		cash = 12500,
		nextId = 4,
		cars = {
			{ id = 1, tier = 1, level = 2, speed = 70, lap = 28, per = 1.5, cost = 81, onTrack = true },
			{ id = 2, tier = 2, level = 1, speed = 108, lap = 82, per = 7.0, cost = 280, onTrack = true },
			{ id = 3, tier = 3, level = 1, speed = 132, lap = 140, per = 14.6, cost = 600, onTrack = false },
		},
		passes = {},
		boost = false,
		claimed = {},
	}
	local shopItems = {
		{ key = "cash2x", name = "CASH x2", desc = "Permanent: double all income", price = "199 R$", kind = "pass" },
		{ key = "slots", name = "+2 GARAGE SLOTS", desc = "Hold 2 more cars", price = "99 R$", kind = "pass" },
		{ key = "cash5000", name = "$5,000 CASH", desc = "Instant sample cash pack", price = "25 R$", kind = "cash", amount = 5000 },
		{ key = "boost", name = "SPEED BOOST 15 MIN", desc = "+25% income for 15 minutes", price = "39 R$", kind = "boost" },
	}
	local rewardItems = {
		{ key = "daily", name = "DAILY REWARD", desc = "Day 3 streak: $500 cash", amount = 500, ready = true },
		{ key = "quest_laps", name = "QUEST: 10 LAPS", desc = "Progress 10 / 10 - complete", amount = 300, ready = true },
		{ key = "quest_buys", name = "QUEST: BUY 5 CARS", desc = "Progress 3 / 5 - not complete yet", amount = 200, ready = false },
	}

	local openTab = nil
	local refreshTab, refreshCash, openPanel, closePanel
	local upgradeCar, buyRandomCar, toggleCar, buyShopItem, claimReward

	-- 1) cash, large, top left, below the Roblox top bar
	local cash = Instance.new("Frame"); cash.Name = "TurboCash"; cash.Position = UDim2.new(0, 20, 0, 48); cash.Size = UDim2.new(0, 250, 0, 66)
	cash.BackgroundColor3 = P.panel; cash.BorderSizePixel = 0; cash.Parent = mock
	corner(cash, 0.3); stroke(cash, P.dark, 3); gradient(cash, Color3.fromRGB(32, 46, 86), P.panel)
	local coin = Instance.new("Frame"); coin.Position = UDim2.new(0, 10, 0, 10); coin.Size = UDim2.new(0, 46, 0, 46); coin.BackgroundColor3 = P.yellow; coin.BorderSizePixel = 0; coin.Parent = cash
	corner(coin, 0.5); stroke(coin, P.dark, 2.5)
	addText(coin, "$", UDim2.new(0, 0, 0, 0), UDim2.new(1, 0, 1, 0), P.panel, F_TITLE, 16, 34)
	local cashLabel = addText(cash, "12.5K", UDim2.new(0, 64, 0, 7), UDim2.new(1, -74, 1, -14), P.yellow, F_TITLE, 20, 40, true)
	stroke(cashLabel, P.dark, 2.5)
	refreshCash = function()
		cashLabel.Text = money(state.cash)
	end

	-- message line at the top centre (feedback for mock button clicks)
	local toast = Instance.new("Frame"); toast.Name = "TurboToast"; toast.AnchorPoint = Vector2.new(0.5, 0); toast.Position = UDim2.new(0.5, 0, 0, 14); toast.Size = UDim2.new(0, 460, 0, 36)
	toast.BackgroundColor3 = P.dark; toast.BorderSizePixel = 0; toast.Visible = false; toast.Parent = mock
	corner(toast, 0.45); local toastStroke = stroke(toast, P.yellow, 2.5)
	local toastLabel = addText(toast, "", UDim2.new(0, 10, 0, 0), UDim2.new(1, -20, 1, 0), P.text, F_BODY, 10, 15)
	local toastToken = 0
	local function showToast(text, color)
		toastToken = toastToken + 1
		local token = toastToken
		toastStroke.Color = color or P.yellow
		toastLabel.Text = text
		toast.Visible = true
		task.delay(2.8, function()
			if token == toastToken and toast.Parent then toast.Visible = false end
		end)
	end

	-- 2) big icon buttons with labels on the left
	local menuItems = {
		{ name = "GARAGE", icon = "G", color = P.blue },
		{ name = "DRIVERS", icon = "D", color = P.yellow },
		{ name = "SHOP", icon = "S", color = P.green },
		{ name = "REWARDS", icon = "R", color = P.red },
	}
	local menuStrokes = {}
	for i, item in ipairs(menuItems) do
		local b = Instance.new("TextButton"); b.Name = "TurboBtn_" .. item.name; b.Position = UDim2.new(0, 18, 0, 128 + (i - 1) * 80); b.Size = UDim2.new(0, 148, 0, 70)
		b.BackgroundColor3 = P.card; b.BorderSizePixel = 0; b.AutoButtonColor = false; b.Text = ""; b.Parent = mock
		corner(b, 0.28); menuStrokes[item.name] = stroke(b, P.dark, 3); gradient(b, Color3.fromRGB(49, 68, 120), P.card)
		local chip = Instance.new("Frame"); chip.Position = UDim2.new(0, 9, 0, 9); chip.Size = UDim2.new(0, 52, 0, 52); chip.BackgroundColor3 = item.color; chip.BorderSizePixel = 0; chip.Parent = b
		corner(chip, 0.32); stroke(chip, P.dark, 2.5)
		local iconLabel = addText(chip, item.icon, UDim2.new(0, 0, 0, 0), UDim2.new(1, 0, 1, 0), P.text, F_TITLE, 18, 32)
		stroke(iconLabel, P.dark, 2)
		local lbl = addText(b, item.name, UDim2.new(0, 68, 0, 8), UDim2.new(1, -72, 1, -16), P.text, F_BODY, 11, 17, true)
		stroke(lbl, P.dark, 2)
		bounce(b)
		local tabName = item.name
		b.Activated:Connect(function() openPanel(tabName) end)
	end

	-- 3) one open panel: title, big close X, scrollable content, bottom BUY button (garage)
	local panel = Instance.new("Frame"); panel.Name = "TurboGaragePanel"; panel.AnchorPoint = Vector2.new(0.5, 0.5)
	panel.Position = UDim2.new(0.5, 96, 0.5, 18); panel.Size = UDim2.new(0, 440, 0, 388)
	panel.BackgroundColor3 = P.panel; panel.BorderSizePixel = 0; panel.Parent = mock
	corner(panel, 0.06); stroke(panel, P.dark, 3); gradient(panel, Color3.fromRGB(32, 46, 86), P.panel)
	local title = addText(panel, "GARAGE", UDim2.new(0, 20, 0, 10), UDim2.new(0.5, 0, 0, 42), P.yellow, F_TITLE, 22, 34, true)
	stroke(title, P.dark, 2.5)
	local close = Instance.new("TextButton"); close.Name = "TurboClose"; close.AnchorPoint = Vector2.new(1, 0); close.Position = UDim2.new(1, -12, 0, 10); close.Size = UDim2.new(0, 56, 0, 56)
	close.BackgroundColor3 = P.red; close.BorderSizePixel = 0; close.Text = ""; close.AutoButtonColor = false; close.Parent = panel
	corner(close, 0.3); stroke(close, P.dark, 3); gradient(close, Color3.fromRGB(255, 110, 124), P.red)
	local closeX = addText(close, "X", UDim2.new(0, 0, 0, 0), UDim2.new(1, 0, 1, 0), P.text, F_TITLE, 20, 34)
	stroke(closeX, P.dark, 2.5)
	bounce(close)
	close.Activated:Connect(function() closePanel() end)
	local content = Instance.new("ScrollingFrame"); content.Name = "TurboPanelContent"; content.BackgroundTransparency = 1; content.BorderSizePixel = 0
	content.Position = UDim2.new(0, 12, 0, 60); content.Size = UDim2.new(1, -24, 0, 254)
	content.CanvasSize = UDim2.new(0, 0, 0, 0); content.ScrollBarThickness = 6; content.ScrollBarImageColor3 = P.gray
	content.ClipsDescendants = true; content.Active = true; content.Parent = panel
	local buy = Instance.new("TextButton"); buy.Name = "TurboBuy"; buy.Position = UDim2.new(0, 16, 1, -66); buy.Size = UDim2.new(1, -32, 0, 52)
	buy.BackgroundColor3 = P.green; buy.BorderSizePixel = 0; buy.Text = ""; buy.AutoButtonColor = false; buy.Parent = panel
	corner(buy, 0.3); stroke(buy, P.dark, 3); gradient(buy, Color3.fromRGB(110, 232, 140), P.green)
	local buyTxt = addText(buy, "BUY RANDOM CAR   $150", UDim2.new(0, 0, 0, 0), UDim2.new(1, 0, 1, 0), P.text, F_TITLE, 18, 28)
	stroke(buyTxt, P.dark, 2.5)
	bounce(buy)
	buy.Activated:Connect(function() buyRandomCar() end)

	-- ---------------- panel content builders ----------------
	local function buildGarage()
		local y = 0
		for _, car in ipairs(state.cars) do
			local def = TIER[car.tier]
			local card = Instance.new("Frame"); card.Name = "TurboCarCard_" .. car.id; card.Position = UDim2.new(0, 2, 0, y); card.Size = UDim2.new(1, -12, 0, 70)
			card.BackgroundColor3 = P.card; card.BorderSizePixel = 0; card.Parent = content
			corner(card, 0.18); stroke(card, P.dark, 3); gradient(card, Color3.fromRGB(49, 68, 120), P.card)
			local chip = Instance.new("Frame"); chip.Position = UDim2.new(0, 9, 0, 11); chip.Size = UDim2.new(0, 78, 0, 48); chip.BackgroundColor3 = def.body; chip.BorderSizePixel = 0; chip.Parent = card
			corner(chip, 0.25); stroke(chip, P.dark, 2.5)
			local stripe = Instance.new("Frame"); stripe.Position = UDim2.new(0, 6, 0.5, -4); stripe.Size = UDim2.new(1, -12, 0, 8); stripe.BackgroundColor3 = def.trim; stripe.BorderSizePixel = 0; stripe.Parent = chip
			corner(stripe, 0.5)
			local name = addText(card, def.name .. "  Lv " .. car.level, UDim2.new(0, 96, 0, 6), UDim2.new(1, -200, 0, 26), P.text, F_TITLE, 13, 21, true)
			stroke(name, P.dark, 2)
			addText(card, string.format("Speed %.0f  |  $%.0f/lap  |  $%.1f/sec", car.speed, car.lap, car.per), UDim2.new(0, 96, 0, 36), UDim2.new(1, -200, 0, 26), car.onTrack and P.text or P.gray, F_BODY, 8, 13, true)
			local upBtn = Instance.new("TextButton"); upBtn.Name = "TurboUpgrade_" .. car.id
			upBtn.AnchorPoint = Vector2.new(1, 0.5); upBtn.Position = UDim2.new(1, -10, 0.5, 0); upBtn.Size = UDim2.new(0, 98, 0, 48)
			upBtn.BackgroundColor3 = P.blue; upBtn.BorderSizePixel = 0; upBtn.Text = ""; upBtn.AutoButtonColor = false; upBtn.Parent = card
			corner(upBtn, 0.28); stroke(upBtn, P.dark, 3); gradient(upBtn, Color3.fromRGB(92, 192, 255), P.blue)
			local upTxt = addText(upBtn, "UPGRADE\n$" .. money(car.cost), UDim2.new(0, 0, 0, 0), UDim2.new(1, 0, 1, 0), P.text, F_BODY, 9, 15)
			stroke(upTxt, P.dark, 2)
			bounce(upBtn)
			upBtn.Activated:Connect(function() upgradeCar(car) end)
			y = y + 78
		end
		content.CanvasSize = UDim2.new(0, 0, 0, y)
	end

	local function incomeMult()
		local m = 1
		if state.passes.cash2x then m = m * 2 end
		if state.boost then m = m * 1.25 end
		return m
	end

	local function buildDrivers()
		local active, income = 0, 0
		for _, car in ipairs(state.cars) do
			if car.onTrack then active = active + 1; income = income + car.per end
		end
		income = income * incomeMult()
		local y = 0
		local head = Instance.new("Frame"); head.Name = "TurboDriversHead"; head.Position = UDim2.new(0, 2, 0, 0); head.Size = UDim2.new(1, -12, 0, 44)
		head.BackgroundColor3 = P.card; head.BorderSizePixel = 0; head.Parent = content
		corner(head, 0.25); stroke(head, P.dark, 3)
		local hl = addText(head, string.format("ON TRACK %d / %d     INCOME $%.1f/sec", active, #state.cars, income), UDim2.new(0, 8, 0, 0), UDim2.new(1, -16, 1, 0), P.yellow, F_BODY, 11, 17)
		stroke(hl, P.dark, 2)
		y = 52
		for _, car in ipairs(state.cars) do
			local def = TIER[car.tier]
			local row = Instance.new("Frame"); row.Name = "TurboDriverRow_" .. car.id; row.Position = UDim2.new(0, 2, 0, y); row.Size = UDim2.new(1, -12, 0, 62)
			row.BackgroundColor3 = P.card; row.BorderSizePixel = 0; row.Parent = content
			corner(row, 0.2); stroke(row, P.dark, 3); gradient(row, Color3.fromRGB(49, 68, 120), P.card)
			local chip = Instance.new("Frame"); chip.Position = UDim2.new(0, 9, 0, 13); chip.Size = UDim2.new(0, 62, 0, 36); chip.BackgroundColor3 = def.body; chip.BorderSizePixel = 0; chip.Parent = row
			corner(chip, 0.3); stroke(chip, P.dark, 2.5)
			local name = addText(row, def.name .. "  Lv " .. car.level, UDim2.new(0, 80, 0, 5), UDim2.new(1, -190, 0, 26), P.text, F_TITLE, 12, 19, true)
			stroke(name, P.dark, 2)
			addText(row, string.format("$%.1f/sec  |  Speed %.0f", car.per * incomeMult(), car.speed) .. (car.onTrack and "  -  ON TRACK" or "  -  IN GARAGE"), UDim2.new(0, 80, 0, 31), UDim2.new(1, -190, 0, 24), car.onTrack and P.green or P.gray, F_BODY, 8, 13, true)
			local act = Instance.new("TextButton"); act.Name = "TurboDriveToggle_" .. car.id
			act.AnchorPoint = Vector2.new(1, 0.5); act.Position = UDim2.new(1, -10, 0.5, 0); act.Size = UDim2.new(0, 96, 0, 42)
			act.BackgroundColor3 = car.onTrack and P.blue or P.green; act.BorderSizePixel = 0; act.Text = ""; act.AutoButtonColor = false; act.Parent = row
			corner(act, 0.28); stroke(act, P.dark, 3)
			local at2 = addText(act, car.onTrack and "RECALL" or "LAUNCH", UDim2.new(0, 0, 0, 0), UDim2.new(1, 0, 1, 0), P.text, F_BODY, 10, 16)
			stroke(at2, P.dark, 2)
			bounce(act)
			act.Activated:Connect(function() toggleCar(car) end)
			y = y + 70
		end
		content.CanvasSize = UDim2.new(0, 0, 0, y)
	end

	local function buildShop()
		local y = 0
		for _, item in ipairs(shopItems) do
			local owned = state.passes[item.key] == true
			local row = Instance.new("Frame"); row.Name = "TurboShopRow_" .. item.key; row.Position = UDim2.new(0, 2, 0, y); row.Size = UDim2.new(1, -12, 0, 68)
			row.BackgroundColor3 = P.card; row.BorderSizePixel = 0; row.Parent = content
			corner(row, 0.2); stroke(row, P.dark, 3); gradient(row, Color3.fromRGB(49, 68, 120), P.card)
			local name = addText(row, item.name, UDim2.new(0, 12, 0, 6), UDim2.new(1, -142, 0, 25), P.yellow, F_TITLE, 13, 20, true)
			stroke(name, P.dark, 2)
			addText(row, item.desc, UDim2.new(0, 12, 0, 32), UDim2.new(1, -142, 0, 26), P.text, F_BODY, 9, 14, true)
			local b = Instance.new("TextButton"); b.Name = "TurboShopBuy_" .. item.key
			b.AnchorPoint = Vector2.new(1, 0.5); b.Position = UDim2.new(1, -10, 0.5, 0); b.Size = UDim2.new(0, 116, 0, 44)
			b.BackgroundColor3 = owned and P.gray or P.green; b.BorderSizePixel = 0; b.Text = ""; b.AutoButtonColor = false; b.Parent = row
			corner(b, 0.28); stroke(b, P.dark, 3)
			local bt = addText(b, owned and "OWNED" or ("BUY\n" .. item.price), UDim2.new(0, 0, 0, 0), UDim2.new(1, 0, 1, 0), P.text, F_BODY, 9, 14)
			stroke(bt, P.dark, 2)
			bounce(b)
			b.Activated:Connect(function() buyShopItem(item) end)
			y = y + 74
		end
		content.CanvasSize = UDim2.new(0, 0, 0, y)
	end

	local function buildRewards()
		local y = 0
		for _, item in ipairs(rewardItems) do
			local claimed = state.claimed[item.key] == true
			local row = Instance.new("Frame"); row.Name = "TurboRewardRow_" .. item.key; row.Position = UDim2.new(0, 2, 0, y); row.Size = UDim2.new(1, -12, 0, 68)
			row.BackgroundColor3 = P.card; row.BorderSizePixel = 0; row.Parent = content
			corner(row, 0.2); stroke(row, P.dark, 3); gradient(row, Color3.fromRGB(49, 68, 120), P.card)
			local name = addText(row, item.name, UDim2.new(0, 12, 0, 6), UDim2.new(1, -142, 0, 25), P.yellow, F_TITLE, 13, 20, true)
			stroke(name, P.dark, 2)
			addText(row, item.desc, UDim2.new(0, 12, 0, 32), UDim2.new(1, -142, 0, 26), claimed and P.gray or P.text, F_BODY, 9, 14, true)
			local b = Instance.new("TextButton"); b.Name = "TurboClaim_" .. item.key
			b.AnchorPoint = Vector2.new(1, 0.5); b.Position = UDim2.new(1, -10, 0.5, 0); b.Size = UDim2.new(0, 116, 0, 44)
			local col = P.gray
			if not claimed then col = item.ready and P.green or P.gray end
			b.BackgroundColor3 = col; b.BorderSizePixel = 0; b.Text = ""; b.AutoButtonColor = false; b.Parent = row
			corner(b, 0.28); stroke(b, P.dark, 3)
			local label = "CLAIMED"
			if not claimed then label = item.ready and ("CLAIM\n$" .. item.amount) or "LOCKED" end
			local bt = addText(b, label, UDim2.new(0, 0, 0, 0), UDim2.new(1, 0, 1, 0), P.text, F_BODY, 9, 14)
			stroke(bt, P.dark, 2)
			bounce(b)
			b.Activated:Connect(function() claimReward(item) end)
			y = y + 74
		end
		content.CanvasSize = UDim2.new(0, 0, 0, y)
	end

	-- ---------------- mock actions ----------------
	upgradeCar = function(car)
		local cost = math.floor(car.cost + 0.5)
		if state.cash < cost then
			showToast(string.format("Not enough cash. Need $%d.", cost), P.red)
			return
		end
		state.cash = state.cash - cost
		car.level = car.level + 1
		car.speed = math.floor(car.speed * 1.12 + 0.5)
		car.lap = math.floor(car.lap * 1.12 + 0.5)
		car.per = math.floor(car.per * 1.15 * 10 + 0.5) / 10
		car.cost = math.floor(car.cost * 1.55 + 0.5)
		showToast(string.format("%s upgraded to Lv %d!  -$%d", TIER[car.tier].name, car.level, cost), P.green)
		refreshCash(); refreshTab(true)
	end

	buyRandomCar = function()
		local cost = 150
		if state.cash < cost then
			showToast("Not enough cash. Need $150.", P.red)
			return
		end
		state.cash = state.cash - cost
		local roll = math.random(1, 100)
		local tier = 1
		if roll > 88 then tier = 3 elseif roll > 60 then tier = 2 end
		local def = TIER[tier]
		state.nextId = state.nextId + 1
		table.insert(state.cars, { id = state.nextId, tier = tier, level = 1, speed = def.speed, lap = def.lap, per = def.per, cost = def.cost, onTrack = false })
		local col = P.green
		if tier == 2 then col = P.bodyEpic elseif tier == 3 then col = P.yellow end
		showToast(string.format("You got a new %s car!  -$%d", def.name, cost), col)
		refreshCash(); refreshTab(true)
		task.defer(function()
			local maxPos = content.CanvasSize.Y.Offset - content.AbsoluteSize.Y
			if maxPos > 0 then content.CanvasPosition = Vector2.new(0, maxPos) end
		end)
	end

	toggleCar = function(car)
		car.onTrack = not car.onTrack
		if car.onTrack then
			showToast(TIER[car.tier].name .. " launched on track.", P.green)
		else
			showToast(TIER[car.tier].name .. " recalled to garage.", P.blue)
		end
		refreshTab(true)
	end

	buyShopItem = function(item)
		if state.passes[item.key] then
			showToast("Already owned in this mock.", P.gray)
			return
		end
		state.passes[item.key] = true
		if item.kind == "cash" then
			state.cash = state.cash + item.amount
			showToast(string.format("Mock purchase: +$%s sample cash. (No real Robux used.)", money(item.amount)), P.green)
		elseif item.key == "cash2x" then
			showToast("Mock purchase: Cash x2 owned. Income is doubled. (No real Robux used.)", P.green)
		elseif item.key == "boost" then
			state.boost = true
			showToast("Mock purchase: Speed Boost active, income +25%. (No real Robux used.)", P.yellow)
		else
			showToast("Mock purchase: +2 Garage Slots owned. (No real Robux used.)", P.green)
		end
		refreshCash(); refreshTab(true)
	end

	claimReward = function(item)
		if state.claimed[item.key] then
			showToast("Already claimed in this mock.", P.gray)
			return
		end
		if not item.ready then
			showToast("Quest not complete yet: 3 / 5 cars bought.", P.red)
			return
		end
		state.claimed[item.key] = true
		state.cash = state.cash + item.amount
		showToast(string.format("Claimed %s: +$%d (sample).", item.name, item.amount), P.green)
		refreshCash(); refreshTab(true)
	end

	refreshTab = function(keepScroll)
		local prevY = content.CanvasPosition.Y
		for _, c in ipairs(content:GetChildren()) do c:Destroy() end
		if openTab == "GARAGE" then buildGarage()
		elseif openTab == "DRIVERS" then buildDrivers()
		elseif openTab == "SHOP" then buildShop()
		elseif openTab == "REWARDS" then buildRewards() end
		local maxY = math.max(0, content.CanvasSize.Y.Offset - content.AbsoluteSize.Y)
		if keepScroll then content.CanvasPosition = Vector2.new(0, math.min(prevY, maxY)) else content.CanvasPosition = Vector2.new(0, 0) end
	end

	openPanel = function(tabName)
		openTab = tabName
		panel.Visible = true
		title.Text = tabName
		local isGarage = (tabName == "GARAGE")
		buy.Visible = isGarage
		content.Size = isGarage and UDim2.new(1, -24, 0, 254) or UDim2.new(1, -24, 0, 316)
		for n2, s2 in pairs(menuStrokes) do
			if n2 == tabName then s2.Color = P.yellow; s2.Thickness = 4.5 else s2.Color = P.dark; s2.Thickness = 3 end
		end
		refreshTab()
	end

	closePanel = function()
		openTab = nil
		panel.Visible = false
		for _, s2 in pairs(menuStrokes) do s2.Color = P.dark; s2.Thickness = 3 end
		showToast("Panel closed. Press a left button to open a panel.", P.blue)
	end

	-- 4) mock note
	local note = addText(mock, "MOCK PREVIEW - Turbo Arcade UI (sample values, buttons work in this preview)", UDim2.new(1, -436, 1, -40), UDim2.new(0, 416, 0, 24), P.text, F_BODY, 9, 13)
	stroke(note, P.dark, 2)

	-- 5) station state test buttons
	local bar = Instance.new("Frame"); bar.Name = "TurboPreviewBar"; bar.AnchorPoint = Vector2.new(0, 1); bar.Position = UDim2.new(0, 18, 1, -16); bar.Size = UDim2.new(0, 420, 0, 46)
	bar.BackgroundColor3 = P.panel; bar.BorderSizePixel = 0; bar.Parent = controls
	corner(bar, 0.3); stroke(bar, P.dark, 3)
	local barLabel = addText(bar, "STATION", UDim2.new(0, 10, 0, 4), UDim2.new(0, 76, 1, -8), P.yellow, F_BODY, 10, 13, true)
	stroke(barLabel, P.dark, 2)
	local states = { { key = "idle", label = "IDLE", color = P.green }, { key = "upgrading", label = "MID-UPGRADE", color = P.blue }, { key = "busy", label = "BUSY", color = P.red } }
	for i, st in ipairs(states) do
		local b = Instance.new("TextButton"); b.Name = "TurboState_" .. st.key; b.Position = UDim2.new(0, 94 + (i - 1) * 106, 0, 8); b.Size = UDim2.new(0, 100, 0, 30)
		b.BackgroundColor3 = st.color; b.BorderSizePixel = 0; b.Text = ""; b.AutoButtonColor = false; b.Parent = bar
		corner(b, 0.3); stroke(b, P.dark, 2.5)
		local t = addText(b, st.label, UDim2.new(0, 0, 0, 0), UDim2.new(1, 0, 1, 0), P.text, F_BODY, 9, 13)
		stroke(t, P.dark, 2)
		local key = st.key
		b.Activated:Connect(function() actionRequest:FireServer("preview_state", key); bounce(b) end)
	end

	-- 6) camera view buttons: UI (normal HUD), LOOP, START, BEND, STRAIGHT, STATION
	local viewBar = Instance.new("Frame"); viewBar.Name = "TurboViewBar"; viewBar.AnchorPoint = Vector2.new(0, 1); viewBar.Position = UDim2.new(0, 18, 1, -68); viewBar.Size = UDim2.new(0, 524, 0, 44)
	viewBar.BackgroundColor3 = P.panel; viewBar.BorderSizePixel = 0; viewBar.Parent = controls
	corner(viewBar, 0.3); stroke(viewBar, P.dark, 3)
	local viewLabel = addText(viewBar, "VIEW", UDim2.new(0, 6, 0, 4), UDim2.new(0, 44, 1, -8), P.yellow, F_BODY, 10, 13, true)
	stroke(viewLabel, P.dark, 2)
	local function resetCamera()
		local cam = workspace.CurrentCamera
		if cam then cam.CameraType = Enum.CameraType.Custom end
	end
	local function showView(camKey, lookKey)
		local cam = workspace.CurrentCamera
		local camPos = workspace:GetAttribute(camKey); local lookPos = workspace:GetAttribute(lookKey)
		if cam and typeof(camPos) == "Vector3" and typeof(lookPos) == "Vector3" then
			cam.CameraType = Enum.CameraType.Scriptable
			cam.CFrame = CFrame.lookAt(camPos, lookPos)
		end
	end
	local views = {
		{ label = "UI", color = P.gray, fn = function() resetCamera(); mock.Enabled = true end },
		{ label = "LOOP", color = P.yellow, fn = function() mock.Enabled = false; showView("TurboLoopCam", "TurboLoopLook") end },
		{ label = "START", color = P.green, fn = function() mock.Enabled = false; showView("TurboStartCam", "TurboStartLook") end },
		{ label = "BEND", color = P.blue, fn = function() mock.Enabled = false; showView("TurboCornerCam", "TurboCornerLook") end },
		{ label = "STRAIGHT", color = P.red, fn = function() mock.Enabled = false; showView("TurboStraightCam", "TurboStraightLook") end },
		{ label = "LOTS", color = P.green, fn = function() mock.Enabled = false; showView("TurboLotsCam", "TurboLotsLook") end },
		{ label = "STATION", color = P.blue, fn = function() mock.Enabled = false; showView("TurboStationCam", "TurboStationLook") end },
	}
	for i, v in ipairs(views) do
		local b = Instance.new("TextButton"); b.Name = "TurboView_" .. v.label; b.Position = UDim2.new(0, 54 + (i - 1) * 67, 0, 7); b.Size = UDim2.new(0, 64, 0, 30)
		b.BackgroundColor3 = v.color; b.BorderSizePixel = 0; b.Text = ""; b.AutoButtonColor = false; b.Parent = viewBar
		corner(b, 0.3); stroke(b, P.dark, 2.5)
		local vt = addText(b, v.label, UDim2.new(0, 0, 0, 0), UDim2.new(1, 0, 1, 0), P.text, F_BODY, 7, 11)
		stroke(vt, P.dark, 2)
		local fn = v.fn
		b.Activated:Connect(function() fn(); bounce(b) end)
	end

	-- start: cash shown, GARAGE panel open, old HUD hidden
	refreshCash()
	openPanel("GARAGE")
	screen.Enabled = false
end
