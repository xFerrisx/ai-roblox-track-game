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
		-- single painted threshold stripe at the door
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
