-- ================= TURBO ARCADE UPGRADE STATIONS (one per garage) =================
-- Phase 4b: builds the Turbo Upgrade Station from the approved Lot 1 preview design
-- into both garage templates (LotTemplateLeft and LotTemplateRight), replacing the old
-- UpgradeStation model. UpgradePad, GarageFloor and ActiveCars are kept.
-- Every part is anchored with CanCollide=false, so nothing blocks the player, the
-- spinning car, the doors or the driveway.
-- Runtime: the station follows the real server upgrade state of the lot's owner:
--   green light  = idle
--   blue light   = busy (car pulling in, lifting, upgrading, launching)
--   red light    = error (a request for this garage was rejected; flashes 1.6 s)
-- Animation (1.15 s, real beginUpgrade timing): lift raises the car, arms swing in
-- with sparks, two spins while the ring brightens, flash + LEVEL UP popup, arms
-- retract, car lowers and launches. Speed uses blue effects, income yellow.
local TurboStations = {}
attachLotStation = function(state, lot, interior)
	if not lot or not interior then return end
	local old = interior:FindFirstChild("UpgradeStation")
	if old then old:Destroy() end
	local model = interior:FindFirstChild("TurboUpgradeStation", true)
	if not model then return end
	local refs = { model = model, lot = lot, rails = {}, arms = {}, ring = {}, station = model }
	local function findByName(root, name) return root:FindFirstChild(name, true) end
	refs.light = findByName(model, "StatusLight")
	refs.lightLight = refs.light and refs.light:FindFirstChildOfClass("PointLight") or nil
	refs.screen = findByName(model, "ConsoleScreen")
	local sGui = refs.screen and refs.screen:FindFirstChild("ScreenGui")
	refs.screenLabel = sGui and sGui:FindFirstChildOfClass("TextLabel") or nil
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			if d.Name == "LightRing" then refs.ring[#refs.ring + 1] = d
			elseif d.Name == "LiftRail" then refs.rails[#refs.rails + 1] = { part = d, base = d.CFrame } end
		end
	end
	local console = findByName(model, "ControlConsole")
	-- pair the robot arm parts (both arms start stacked on their own pivot)
	local pad = interior:FindFirstChild("UpgradePad", true) or lot:FindFirstChild("UpgradePad", true)
	local center = pad and pad.Position or lot:GetAttribute("CenterX") and Vector3.new(lot:GetAttribute("CenterX"), 0.85, lot:GetAttribute("CenterZ")) or Vector3.new(0, 0, 0)
	local exitPoint = lot:FindFirstChild("TrackExitPoint", true)
	local openDir = Vector3.new(lot:GetAttribute("SideSign") or 1, 0, 0)
	if exitPoint then
		local d = Vector3.new(exitPoint.Position.X - center.X, 0, exitPoint.Position.Z - center.Z)
		if d.Magnitude > 0.1 then openDir = d.Unit end
	end
	local sideVec = Vector3.new(-openDir.Z, 0, openDir.X)
	local elbows, uppers, fores, tips = {}, {}, {}, {}
	for _, d in ipairs(model:GetDescendants()) do
		if d:IsA("BasePart") then
			if d.Name == "ArmElbow" then elbows[#elbows + 1] = d
			elseif d.Name == "ArmUpper" then uppers[#uppers + 1] = d
			elseif d.Name == "ArmFore" then fores[#fores + 1] = d
			elseif d.Name == "ArmTip" then tips[#tips + 1] = d end
		end
	end
	local function nearest(list, pos)
		local best, bestD = nil, math.huge
		for _, item in ipairs(list) do local dd = (item.Position - pos).Magnitude; if dd < bestD then bestD = dd; best = item end end
		return best
	end
	for _, elbow in ipairs(elbows) do
		local pivot = elbow.Position
		local upper = nearest(uppers, pivot); local fore = nearest(fores, pivot); local tip = nearest(tips, pivot)
		if upper and fore and tip then
			local s = ((pivot - center):Dot(sideVec) >= 0) and 1 or -1
			local spark = tip:FindFirstChild("ArmSparks")
			if not spark then
				spark = Instance.new("ParticleEmitter")
				spark.Name = "ArmSparks"; spark.Enabled = false; spark.Rate = 12; spark.Lifetime = NumberRange.new(0.2, 0.45)
				spark.Speed = NumberRange.new(4, 9); spark.SpreadAngle = Vector2.new(70, 70)
				spark.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.22), NumberSequenceKeypoint.new(1, 0) })
				spark.Color = ColorSequence.new(Color3.fromRGB(255, 236, 120), Color3.fromRGB(255, 160, 50)); spark.LightEmission = 1; spark.Parent = tip
			end
			refs.arms[#refs.arms + 1] = { s = s, side = sideVec, pivot = pivot, upper = upper, fore = fore, elbow = elbow, tip = tip, spark = spark, L1 = 1.9, L2 = 1.6 }
		end
	end
	local prompt = console and console:FindFirstChild("TurboUpgradePrompt")
	if prompt then
		prompt.Triggered:Connect(function(who)
			if who and who.UserId == lot:GetAttribute("OwnerUserId") and states[who] and states[who].lot == lot then
				panelOpened:FireClient(who, "upgrade")
			end
		end)
	end
	refs.prompt = prompt
	TurboStations[lot] = refs
	return refs
end
do
	local C = {
		red = Color3.fromRGB(255, 71, 87), white = Color3.fromRGB(255, 255, 255), yellow = Color3.fromRGB(255, 212, 59),
		navy = Color3.fromRGB(24, 34, 65), blue = Color3.fromRGB(36, 168, 255), green = Color3.fromRGB(53, 212, 90), cyan = Color3.fromRGB(39, 232, 242),
		gray = Color3.fromRGB(124, 132, 156), dark = Color3.fromRGB(26, 26, 26), metal = Color3.fromRGB(52, 56, 66), rubber = Color3.fromRGB(24, 26, 32),
	}
	local function mk(parent, name, size, cf, color, material, opts)
		opts = opts or {}
		local p = Instance.new("Part")
		p.Name = name; p.Anchored = true; p.Size = size; p.CFrame = cf; p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		p.CanCollide = false; p.CanTouch = false; p.CanQuery = false; p.CastShadow = false
		p.TopSurface = Enum.SurfaceType.Smooth; p.BottomSurface = Enum.SurfaceType.Smooth
		if opts.shape then p.Shape = opts.shape end
		p.Parent = parent
		return p
	end
	local function ball(parent, name, diameter, pos, color, opts)
		opts = opts or {}; opts.shape = Enum.PartType.Ball
		return mk(parent, name, Vector3.new(diameter, diameter, diameter), CFrame.new(pos), color, opts.material or Enum.Material.SmoothPlastic, opts)
	end
	local function cyl(parent, name, thickness, diameter, cf, color, opts)
		opts = opts or {}; opts.shape = Enum.PartType.Cylinder
		return mk(parent, name, Vector3.new(thickness, diameter, diameter), cf, color, opts.material or Enum.Material.SmoothPlastic, opts)
	end

	local function updateArm(arm, a1, a2)
		local inward = arm.side * (-arm.s)
		local dir1 = inward * math.sin(a1) + UP * math.cos(a1)
		local elbow = arm.pivot + dir1 * arm.L1
		local dir2 = inward * math.sin(a2) + UP * math.cos(a2)
		local tip = elbow + dir2 * arm.L2
		arm.upper.CFrame = CFrame.lookAt(arm.pivot + dir1 * (arm.L1 / 2), elbow)
		arm.fore.CFrame = CFrame.lookAt(elbow + dir2 * (arm.L2 / 2), tip)
		arm.elbow.CFrame = CFrame.new(elbow)
		arm.tip.CFrame = CFrame.new(tip)
	end

	-- Builds the station inside a garage template (ServerStorage).
	local function buildStationInTemplate(template, sideSign)
		if not template then return end
		local existing = template:FindFirstChild("TurboUpgradeStation", true)
		if existing then existing:Destroy() end
		local old = template:FindFirstChild("UpgradeStation", true)
		if old then old:Destroy() end
		local tPad = template:FindFirstChild("UpgradePad", true)
		local tFloor = template:FindFirstChild("GarageFloor", true)
		if not tPad then warn("[Racing Tycoon] station: no UpgradePad in template " .. tostring(template.Name)); return end
		local center = tPad.Position
		local padTop = center.Y + tPad.Size.Y / 2
		local half = math.max(tPad.Size.X, tPad.Size.Z) / 2
		local floorTop = tFloor and (tFloor.Position.Y + tFloor.Size.Y / 2) or (padTop - 0.16)
		local exitPoint = template:FindFirstChild("TrackExitPoint", true)
		local openDir
		if exitPoint then
			local d = Vector3.new(exitPoint.Position.X - center.X, 0, exitPoint.Position.Z - center.Z)
			if d.Magnitude > 0.1 then openDir = d.Unit end
		end
		if not openDir then openDir = Vector3.new(sideSign or 1, 0, 0) end
		local side = Vector3.new(-openDir.Z, 0, openDir.X)
		local function P(alongOpen, alongSide, y)
			return Vector3.new(center.X + openDir.X * alongOpen + side.X * alongSide, y, center.Z + openDir.Z * alongOpen + side.Z * alongSide)
		end
		local model = Instance.new("Model"); model.Name = "TurboUpgradeStation"; model.Parent = template

		-- turntable disc on the existing 6.4 x 6.4 pad
		local turnDia = math.min(tPad.Size.X, tPad.Size.Z) - 0.2
		local turnR = turnDia / 2
		cyl(model, "Turntable", 0.18, turnDia, CFrame.new(P(0, 0, padTop + 0.09)) * CFrame.Angles(0, 0, math.rad(90)), C.metal, { material = Enum.Material.Metal })

		-- hazard rim (yellow and black blocks) on the pad edge
		local rimR = turnR + 0.18
		local rimCount = 20
		for i = 0, rimCount - 1 do
			local a = (i / rimCount) * math.pi * 2
			local pos = P(math.sin(a) * rimR, math.cos(a) * rimR, padTop + 0.06)
			local tangent = Vector3.new(openDir.X * math.cos(a) - side.X * math.sin(a), 0, openDir.Z * math.cos(a) - side.Z * math.sin(a))
			local blockLen = (2 * math.pi * rimR) / rimCount - 0.05
			mk(model, "HazardRim", Vector3.new(0.34, 0.12, blockLen), CFrame.lookAt(pos, pos + tangent), ((i % 2) == 0) and C.yellow or C.dark, nil, {})
		end

		-- thin cyan light ring on the turntable
		local ringR = turnR - 0.55
		local ringCount = 24
		for i = 0, ringCount - 1 do
			local a = (i / ringCount) * math.pi * 2
			local pos = P(math.sin(a) * ringR, math.cos(a) * ringR, padTop + 0.19)
			local tangent = Vector3.new(openDir.X * math.cos(a) - side.X * math.sin(a), 0, openDir.Z * math.cos(a) - side.Z * math.sin(a))
			local segLen = (2 * math.pi * ringR) / ringCount - 0.04
			mk(model, "LightRing", Vector3.new(0.14, 0.03, segLen), CFrame.lookAt(pos, pos + tangent), C.cyan, Enum.Material.Neon, {})
		end

		-- lift rails under the wheels
		for _, railSide in ipairs({ -1, 1 }) do
			local cf = CFrame.lookAt(P(0, railSide * 1.15, padTop + 0.27), P(0, railSide * 1.15, padTop + 0.27) + openDir)
			mk(model, "LiftRail", Vector3.new(0.55, 0.14, 3.4), cf, C.yellow, nil, {})
			mk(model, "LiftRailTrim", Vector3.new(0.57, 0.05, 3.42), CFrame.lookAt(P(0, railSide * 1.15, padTop + 0.35), P(0, railSide * 1.15, padTop + 0.35) + openDir), C.dark, nil, {})
		end

		-- arch: two navy posts with red trim, top beam about 7 above the floor
		local postSide = half + 1.55
		local archTop = floorTop + 7.0
		for _, s in ipairs({ -1, 1 }) do
			local basePos = P(0, s * postSide, floorTop + 3.5)
			mk(model, "ArchPost", Vector3.new(0.85, 7.0, 0.85), CFrame.new(basePos), C.navy, nil, {})
			mk(model, "ArchPostBase", Vector3.new(1.1, 0.22, 1.1), CFrame.new(basePos.X, floorTop + 0.11, basePos.Z), C.metal, nil, {})
			for _, trimY in ipairs({ 1.3, 3.5, 5.7 }) do
				mk(model, "ArchPostTrim", Vector3.new(0.93, 0.28, 0.93), CFrame.new(basePos.X, floorTop + trimY, basePos.Z), C.red, nil, {})
			end
		end
		local beamPos = P(0, 0, archTop - 0.36)
		mk(model, "ArchBeam", Vector3.new(postSide * 2 + 0.85, 0.72, 0.85), CFrame.lookAt(beamPos, beamPos + openDir), C.navy, nil, {})
		mk(model, "ArchBeamTrimTop", Vector3.new(postSide * 2 + 0.93, 0.12, 0.93), CFrame.lookAt(beamPos + Vector3.new(0, 0.3, 0), beamPos + Vector3.new(0, 0.3, 0) + openDir), C.red, nil, {})
		mk(model, "ArchBeamTrimBottom", Vector3.new(postSide * 2 + 0.93, 0.12, 0.93), CFrame.lookAt(beamPos - Vector3.new(0, 0.3, 0), beamPos - Vector3.new(0, 0.3, 0) + openDir), C.red, nil, {})

		-- sign on the beam facing the open side
		local signPos = P(0.5, 0, archTop - 0.36)
		local sign = mk(model, "UpgradeStationSign", Vector3.new(6.6, 1.05, 0.14), CFrame.lookAt(signPos, signPos + openDir), Color3.fromRGB(17, 22, 42), nil, {})
		local signGui = Instance.new("SurfaceGui"); signGui.Name = "SignGui"; signGui.Face = Enum.NormalId.Front; signGui.LightInfluence = 0; signGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud; signGui.PixelsPerStud = 60; signGui.Parent = sign
		local signLabel = Instance.new("TextLabel"); signLabel.BackgroundTransparency = 1; signLabel.Size = UDim2.fromScale(1, 1); signLabel.Text = "UPGRADE STATION"; signLabel.Font = Enum.Font.LuckiestGuy; signLabel.TextColor3 = C.yellow; signLabel.TextScaled = true; signLabel.Parent = signGui
		local signStroke = Instance.new("UIStroke"); signStroke.Color = Color3.fromRGB(12, 16, 30); signStroke.Thickness = 2.5; signStroke.Parent = signLabel

		-- status light on top of the arch
		mk(model, "StatusLightBase", Vector3.new(0.6, 0.26, 0.6), CFrame.new(P(0, 0, archTop + 0.13)), C.navy, nil, {})
		local beacon = ball(model, "StatusLight", 0.72, P(0, 0, archTop + 0.62), C.green, { material = Enum.Material.Neon })
		local beaconLight = Instance.new("PointLight"); beaconLight.Range = 8; beaconLight.Brightness = 0.7; beaconLight.Color = C.green; beaconLight.Parent = beacon

		-- robot arms on the posts
		for _, s in ipairs({ -1, 1 }) do
			local pivot = P(0, s * (half + 0.15), floorTop + 4.2)
			mk(model, "ArmMount", Vector3.new(0.4, 0.72, 0.72), CFrame.lookAt(P(0, s * (half + 0.35), floorTop + 4.2), P(0, s * (half + 0.35), floorTop + 4.2) + openDir), C.navy, nil, {})
			mk(model, "ArmUpper", Vector3.new(0.26, 0.26, 1.9), CFrame.new(pivot), C.yellow, nil, {})
			mk(model, "ArmFore", Vector3.new(0.22, 0.22, 1.6), CFrame.new(pivot), C.yellow, nil, {})
			ball(model, "ArmElbow", 0.52, pivot, C.yellow, { material = Enum.Material.SmoothPlastic })
			local tip = ball(model, "ArmTip", 0.34, pivot, C.blue, { material = Enum.Material.Neon })
			local spark = Instance.new("ParticleEmitter")
			spark.Name = "ArmSparks"; spark.Enabled = false; spark.Rate = 12; spark.Lifetime = NumberRange.new(0.2, 0.45)
			spark.Speed = NumberRange.new(4, 9); spark.SpreadAngle = Vector2.new(70, 70)
			spark.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.22), NumberSequenceKeypoint.new(1, 0) })
			spark.Color = ColorSequence.new(Color3.fromRGB(255, 236, 120), Color3.fromRGB(255, 160, 50)); spark.LightEmission = 1; spark.Parent = tip
		end

		-- red tool chest
		local chestPos = P(-3.95, 3.2, floorTop + 0.72)
		mk(model, "ToolChest", Vector3.new(1.9, 1.25, 0.95), CFrame.lookAt(chestPos, chestPos + openDir), Color3.fromRGB(229, 32, 43), nil, {})
		mk(model, "ToolChestTop", Vector3.new(2.0, 0.08, 1.02), CFrame.lookAt(chestPos + Vector3.new(0, 0.66, 0), chestPos + Vector3.new(0, 0.66, 0) + openDir), C.dark, nil, {})
		for drawer = 0, 2 do
			local dy = chestPos.Y - 0.36 + drawer * 0.36
			local handlePos = P(-3.95 + 0.5, 3.2, dy)
			mk(model, "ToolChestDrawer", Vector3.new(1.6, 0.06, 0.05), CFrame.lookAt(handlePos, handlePos + openDir), C.dark, nil, {})
			local pullPos = P(-3.95 + 0.54, 3.2, dy)
			mk(model, "ToolChestHandle", Vector3.new(0.62, 0.07, 0.05), CFrame.lookAt(pullPos, pullPos + openDir), C.gray, nil, {})
		end

		-- tire stack
		for stack = 0, 2 do
			local off = (stack == 1) and 0.12 or 0
			local ty = floorTop + 0.2 + stack * 0.37
			cyl(model, "StationTire", 0.36, 1.15, CFrame.new(P(-3.9 + off, -3.1, ty)) * CFrame.Angles(0, 0, math.rad(90)), C.rubber, { material = Enum.Material.Rubber })
		end

		-- control console with a lit screen and the owner-only prompt
		local consolePos = P(4.0, 3.4, floorTop + 0.53)
		local console = mk(model, "ControlConsole", Vector3.new(0.95, 1.05, 0.62), CFrame.lookAt(consolePos, consolePos + openDir), C.navy, nil, {})
		mk(model, "ConsoleBase", Vector3.new(1.05, 0.12, 0.72), CFrame.lookAt(P(4.0, 3.4, floorTop + 0.06), P(4.0, 3.4, floorTop + 0.06) + openDir), C.metal, nil, {})
		local screenPos = P(4.0, 3.4, floorTop + 1.25)
		local screen = mk(model, "ConsoleScreen", Vector3.new(0.78, 0.5, 0.07), CFrame.lookAt(screenPos, screenPos + (openDir + UP * 0.45).Unit), Color3.fromRGB(10, 20, 38), nil, {})
		local sGui = Instance.new("SurfaceGui"); sGui.Name = "ScreenGui"; sGui.Face = Enum.NormalId.Front; sGui.LightInfluence = 0; sGui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud; sGui.PixelsPerStud = 80; sGui.Parent = screen
		local sLabel = Instance.new("TextLabel"); sLabel.BackgroundTransparency = 1; sLabel.Size = UDim2.fromScale(1, 1); sLabel.Text = "READY"; sLabel.Font = Enum.Font.GothamBold; sLabel.TextColor3 = Color3.fromRGB(140, 255, 170); sLabel.TextScaled = true; sLabel.Parent = sGui
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "TurboUpgradePrompt"; prompt.ActionText = "Open"; prompt.ObjectText = "Upgrade Cars"; prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 9; prompt.RequiresLineOfSight = false; prompt.KeyboardKeyCode = Enum.KeyCode.E; prompt.Parent = console
		print(string.format("[Racing Tycoon] Turbo Upgrade Station built into %s (pad at %.1f, %.1f, %.1f; open dir %.1f, %.1f)", template.Name, center.X, center.Y, center.Z, openDir.X, openDir.Z))
	end

	-- Full garage rebuild (Phase 5c): read the lot pad, fill ~80% of it, dark charcoal walls.
	local function rebuildGarageTemplate(template, sideSign)
		if not template then return end
		local tPad = template:FindFirstChild("UpgradePad", true)
		local tFloor = template:FindFirstChild("GarageFloor", true)
		local exitPoint = template:FindFirstChild("TrackExitPoint", true)
		if not tPad or not tFloor then return end

		-- read a representative lot pad for its actual size
		local lotPad = nil
		if lots then
			for _, lot in ipairs(lots) do
				if (lot:GetAttribute("SideSign") or 1) == (sideSign or 1) then
					for _, d in ipairs(lot:GetDescendants()) do
						if d:IsA("BasePart") and d.Name == "Pad" then lotPad = d; break end
					end
					if lotPad then break end
				end
			end
		end
		local padSize = lotPad and lotPad.Size or Vector3.new(92, 0.4, 60)

		local openDir = Vector3.new(sideSign or 1, 0, 0)
		local side = Vector3.new(-openDir.Z, 0, openDir.X)
		local yaw = math.atan2(openDir.X, openDir.Z)
		local width = padSize.X * 0.8
		local depth = padSize.Z * 0.8
		local height = 16
		local halfW = width / 2
		local halfD = depth / 2
		local floorTop = tFloor.Position.Y + tFloor.Size.Y / 2
		-- offset toward the back so the track-side driveway stays clear
		local center = openDir * 6

		-- move the upgrade pad to a back-left spot inside the new footprint
		local padPos = center + openDir * (-halfD + 8) + side * (-halfW + 8) + Vector3.new(0, floorTop + tPad.Size.Y / 2, 0)
		tPad.CFrame = CFrame.new(padPos) * CFrame.Angles(0, yaw, 0)

		-- move the track exit point to just outside the new door
		if exitPoint then
			local exitPos = center + openDir * (halfD + 6) + Vector3.new(0, exitPoint.Position.Y, 0)
			exitPoint.CFrame = CFrame.new(exitPos) * CFrame.Angles(0, yaw, 0)
		end

		local station = template:FindFirstChild("TurboUpgradeStation", true)
		-- delete old geometry (keep floor, pad, active cars, exit point, station)
		for _, d in ipairs(template:GetDescendants()) do
			if d:IsA("BasePart") then
				if d == tFloor or d == tPad or d == exitPoint then
					-- keep
				elseif station and d:IsDescendantOf(station) then
					-- keep station
				else
					pcall(function() d:Destroy() end)
				end
			end
		end

		local function mk(name, size, pos, color, material, transparency)
			local p = Instance.new("Part")
			p.Name = name; p.Anchored = true; p.Size = size; p.CFrame = CFrame.new(pos) * CFrame.Angles(0, yaw, 0)
			p.Color = color; p.Material = material or Enum.Material.SmoothPlastic
			p.CanCollide = true; p.CanTouch = false; p.CanQuery = false; p.CastShadow = false
			p.TopSurface = Enum.SurfaceType.Smooth; p.BottomSurface = Enum.SurfaceType.Smooth
			if transparency then p.Transparency = transparency end
			p.Parent = template
			return p
		end
		local function rotPos(openAlong, sideAlong, y)
			return center + openDir * openAlong + side * sideAlong + Vector3.new(0, y, 0)
		end

		local wallColor = Color3.fromRGB(45, 48, 55)
		local trimColor = Color3.fromRGB(150, 150, 155)
		local glassColor = Color3.fromRGB(180, 210, 240)
		-- corner pillars
		for _, sx in ipairs({ -halfW, halfW }) do
			for _, sz in ipairs({ -halfD, halfD }) do
				mk("CornerPillar", Vector3.new(1.2, height, 1.2), rotPos(sz, sx, floorTop + height/2), trimColor)
			end
		end
		-- back wall
		mk("BackWall", Vector3.new(width, height, 1), rotPos(-halfD, 0, floorTop + height/2), wallColor)
		-- side walls
		mk("LeftWall", Vector3.new(1, height, depth), rotPos(0, -halfW, floorTop + height/2), wallColor)
		mk("RightWall", Vector3.new(1, height, depth), rotPos(0, halfW, floorTop + height/2), wallColor)
		-- front wall segments around door (door 12 wide x 11 high)
		local doorW = 12
		local doorH = 11
		local sideSeg = (width - doorW) / 2
		mk("FrontWallLeft", Vector3.new(sideSeg, height, 1), rotPos(halfD, -halfW + sideSeg/2, floorTop + height/2), wallColor)
		mk("FrontWallRight", Vector3.new(sideSeg, height, 1), rotPos(halfD, halfW - sideSeg/2, floorTop + height/2), wallColor)
		mk("FrontLintel", Vector3.new(doorW, height - doorH, 1), rotPos(halfD, 0, floorTop + doorH + (height - doorH)/2), wallColor)
		-- door frames (accent)
		mk("DoorFrameLeft", Vector3.new(0.4, doorH, 0.4), rotPos(halfD, -doorW/2 - 0.2, floorTop + doorH/2), trimColor)
		mk("DoorFrameRight", Vector3.new(0.4, doorH, 0.4), rotPos(halfD, doorW/2 + 0.2, floorTop + doorH/2), trimColor)
		mk("DoorFrameTop", Vector3.new(doorW + 0.8, 0.4, 0.4), rotPos(halfD, 0, floorTop + doorH + 0.2), trimColor)
		-- roof
		mk("Roof", Vector3.new(width + 2, 1, depth + 2), rotPos(0, 0, floorTop + height + 0.5), Color3.fromRGB(40, 40, 45))
		-- trim along roof edges
		mk("TrimFront", Vector3.new(width + 2.2, 0.4, 0.4), rotPos(halfD + 0.1, 0, floorTop + height + 0.2), trimColor)
		mk("TrimBack", Vector3.new(width + 2.2, 0.4, 0.4), rotPos(-halfD - 0.1, 0, floorTop + height + 0.2), trimColor)
		mk("TrimLeft", Vector3.new(0.4, 0.4, depth + 2.2), rotPos(0, -halfW - 0.1, floorTop + height + 0.2), trimColor)
		mk("TrimRight", Vector3.new(0.4, 0.4, depth + 2.2), rotPos(0, halfW + 0.1, floorTop + height + 0.2), trimColor)
		-- large windows in side walls
		for _, sx in ipairs({ -halfW, halfW }) do
			for _, wz in ipairs({ -depth/4, depth/4 }) do
				mk("Window", Vector3.new(0.15, 6, 7), rotPos(wz, sx, floorTop + 8), glassColor, Enum.Material.Glass, 0.35)
			end
		end
		-- ceiling lights
		for _, wz in ipairs({ -depth/3, 0, depth/3 }) do
			local lightPart = mk("CeilingLight", Vector3.new(2, 0.3, 2), rotPos(wz, 0, floorTop + height - 0.2), Color3.fromRGB(255, 245, 210), Enum.Material.Neon)
			local pl = Instance.new("PointLight"); pl.Range = 18; pl.Brightness = 0.9; pl.Color = Color3.fromRGB(255, 240, 200); pl.Parent = lightPart
		end
		-- tool wall on back-right
		mk("ToolWall", Vector3.new(width/4, 5, 0.5), rotPos(-halfD + 0.6, halfW - 6, floorTop + 3), Color3.fromRGB(70, 50, 40))
		-- tire stacks
		for _, sx in ipairs({ -halfW + 1.5, halfW - 1.5 }) do
			for stack = 0, 2 do
				local tire = mk("TireStack", Vector3.new(1.2, 0.4, 1.2), rotPos(-halfD + 1.5, sx, floorTop + 0.2 + stack * 0.4), Color3.fromRGB(24, 26, 32), Enum.Material.Rubber)
				tire.Shape = Enum.PartType.Cylinder
			end
		end
		-- single painted threshold stripe at the door (lot colour applied at claim time)
		mk("ThresholdStripe", Vector3.new(doorW + 2, 0.05, 0.6), rotPos(halfD - 0.3, 0, floorTop + 0.03), trimColor)
		-- driveway slab on the track side
		mk("Driveway", Vector3.new(12, 0.2, width * 0.6), rotPos(halfD + 6, 0, floorTop - 0.1), Color3.fromRGB(90, 95, 105))
		-- sign on front
		local sign = mk("GarageSign", Vector3.new(10, 2, 0.5), rotPos(halfD + 0.6, 0, floorTop + height - 1), Color3.fromRGB(17, 22, 42))
		local gui = Instance.new("SurfaceGui"); gui.Name = "SignGui"; gui.Face = Enum.NormalId.Front; gui.LightInfluence = 0; gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud; gui.PixelsPerStud = 50; gui.Parent = sign
		local label = Instance.new("TextLabel"); label.Name = "LotLabel"; label.BackgroundTransparency = 1; label.Size = UDim2.fromScale(1,1); label.Text = "GARAGE - LOT"; label.Font = Enum.Font.LuckiestGuy; label.TextColor3 = Color3.fromRGB(255, 212, 59); label.TextScaled = true; label.Parent = gui
		local st = Instance.new("UIStroke"); st.Color = Color3.fromRGB(12,16,30); st.Thickness = 2.5; st.Parent = label
		print(string.format("[Racing Tycoon] Garage rebuilt: %s interior %.0fx%.0fx%.0f, door %.0fx%.0f, roofY %.1f, station top %.1f, pad %.0fx%.0f", template.Name, width, depth, height, doorW, doorH, floorTop + height + 0.5, floorTop + 7, padSize.X, padSize.Z))
	end
	rebuildGarageTemplate(lotTemplateLeft, -1)
	rebuildGarageTemplate(lotTemplateRight, 1)

	buildStationInTemplate(lotTemplateLeft, -1)
	buildStationInTemplate(lotTemplateRight, 1)



	-- one animation per batch, and the animation theme per upgrade kind
	local IDLE1, IDLE2 = math.rad(8), math.rad(185)
	local WORK1, WORK2 = math.rad(58), math.rad(104)
	local BLUE_LIGHT = Color3.fromRGB(96, 196, 255)
	local YELLOW_LIGHT = Color3.fromRGB(255, 226, 120)
	local GREEN_LIGHT = Color3.fromRGB(60, 220, 100)
	local RED_LIGHT = Color3.fromRGB(255, 71, 87)
	local function lerp(a, b, t) return a + (b - a) * t end
	local function smooth01(v) v = math.clamp(v, 0, 1); return v * v * (3 - 2 * v) end

	local SPARK_BLUE = ColorSequence.new(Color3.fromRGB(200, 240, 255), Color3.fromRGB(36, 168, 255))
	local SPARK_YELLOW = ColorSequence.new(Color3.fromRGB(255, 246, 190), Color3.fromRGB(255, 190, 50))

	RunService.Heartbeat:Connect(function()
		local t = os.clock()
		local pulse = 0.5 + 0.5 * math.sin(t * 6)
		for player, state in pairs(states) do
			local lot = state.lot
			local refs = lot and TurboStations[lot]
			if refs and refs.model and refs.model.Parent and player:IsDescendantOf(Players) then
				local busyCar = state.padBusy
				local mode = "idle"
				local phase = 0
				local kind = nil
				if busyCar and busyCar.status == "upgrading" and busyCar.transition then
					mode = "upgrading"; phase = math.clamp(busyCar.transition.t or 0, 0, 1); kind = busyCar.upgradeKind
				elseif busyCar then
					mode = "busy"
				elseif (state.stationErrorUntil or 0) > t then
					mode = "error"
				end
				local theme = (kind == "speed") and BLUE_LIGHT or YELLOW_LIGHT
				-- lift rails rise while upgrading
				local railLift = 0
				if mode == "upgrading" then
					if phase < 0.13 then railLift = smooth01(phase / 0.13)
					elseif phase <= 0.86 then railLift = 1
					else railLift = 1 - smooth01((phase - 0.86) / 0.14) end
				end
				for _, item in ipairs(refs.rails) do
					item.part.CFrame = item.base + Vector3.new(0, 0.5 * railLift, 0)
				end
				-- robot arms swing in, wiggle with sparks, retract at the end
				local armK = 0
				if mode == "upgrading" then
					armK = smooth01(phase / 0.28) * (1 - smooth01((phase - 0.80) / 0.20))
				end
				local wiggle = (mode == "upgrading") and math.sin(t * 22) * math.rad(10) * armK or 0
				local a1 = lerp(IDLE1, WORK1, armK) + wiggle
				local a2 = lerp(IDLE2, WORK2, armK) + wiggle * 0.7
				local sparksOn = (mode == "upgrading") and phase > 0.06 and phase < 0.84
				for _, arm in ipairs(refs.arms) do
					updateArm(arm, a1, a2)
					arm.spark.Enabled = sparksOn
					arm.spark.Color = (kind == "speed") and SPARK_BLUE or SPARK_YELLOW
				end
				-- ring colour: base cyan, brightens with the theme, flashes near the end
				local ringColor, ringTransp = C.cyan, 0.05
				if mode == "upgrading" then
					local bright = smooth01((phase - 0.25) / 0.5)
					ringColor = C.cyan:Lerp(theme, bright); ringTransp = lerp(0.05, 0.0, bright)
					if phase >= 0.78 then
						ringColor = Color3.fromRGB(255, 255, 255); ringTransp = ((math.floor(t * 18) % 2) == 0) and 0 or 0.15
					end
				elseif mode == "error" then
					ringColor = RED_LIGHT; ringTransp = 0.25
				end
				for _, ring in ipairs(refs.ring) do ring.Color = ringColor; ring.Transparency = ringTransp end
				-- status light: green idle, blue busy, red error
				local lightColor = GREEN_LIGHT
				local text = "READY"
				local textColor = Color3.fromRGB(140, 255, 170)
				local screenColor = Color3.fromRGB(10, 30, 22)
				local brightness = 0.7
				if mode == "upgrading" then
					lightColor = BLUE_LIGHT; brightness = 1.1 + pulse * 0.7
					text = (phase >= 0.78) and "LEVEL UP!" or "UPGRADING"
					textColor = (phase >= 0.78) and Color3.fromRGB(255, 235, 120) or Color3.fromRGB(120, 205, 255)
					screenColor = Color3.fromRGB(10, 26, 54)
				elseif mode == "busy" then
					lightColor = BLUE_LIGHT; brightness = 0.9 + pulse * 0.5
					text = "BUSY"; textColor = Color3.fromRGB(120, 205, 255); screenColor = Color3.fromRGB(10, 26, 54)
				elseif mode == "error" then
					lightColor = RED_LIGHT; brightness = 0.6 + pulse * 1.4
					text = "ERROR"; textColor = Color3.fromRGB(255, 130, 140); screenColor = Color3.fromRGB(44, 12, 18)
				end
				if refs.light then refs.light.Color = lightColor end
				if refs.lightLight then refs.lightLight.Color = lightColor; refs.lightLight.Brightness = brightness end
				if refs.screenLabel then refs.screenLabel.Text = text; refs.screenLabel.TextColor3 = textColor end
				if refs.screen then refs.screen.Color = screenColor end
			end
		end
	end)
end
