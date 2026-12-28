-- ============================================================
-- PHASE 4 PREVIEW ONLY (Turbo Arcade) - appended in TurboArcadePreview.rbxl only.
-- Builds: Turbo Arcade decoration around the whole track loop plus one Upgrade Station
-- around Lot 1's UpgradePad (preview only; Place1.rbxl is not changed).
-- Trigger: Workspace attribute "TurboPreviewState" = "idle" | "upgrading" | "busy".
--   Use the STATION buttons on the preview control bar, or run in the Studio command bar:
--   ServerStorage.TurboPreviewState:Invoke("upgrading")
-- ============================================================
local TurboPreview = {}
do
	local C = {
		asphalt = Color3.fromRGB(58, 63, 75), red = Color3.fromRGB(255, 71, 87), white = Color3.fromRGB(255, 255, 255),
		yellow = Color3.fromRGB(255, 212, 59), grass = Color3.fromRGB(92, 203, 95), navy = Color3.fromRGB(24, 34, 65),
		blue = Color3.fromRGB(36, 168, 255), green = Color3.fromRGB(53, 212, 90), cyan = Color3.fromRGB(39, 232, 242),
		gray = Color3.fromRGB(124, 132, 156), dark = Color3.fromRGB(26, 26, 26), metal = Color3.fromRGB(52, 56, 66),
		rubber = Color3.fromRGB(24, 26, 32), brown = Color3.fromRGB(110, 74, 46),
	}

	local function mk(parent, name, size, cf, color, material, opts)
		opts = opts or {}
		local p = Instance.new("Part")
		p.Name = name; p.Anchored = true; p.Size = size; p.CFrame = cf; p.Color = color
		p.Material = material or Enum.Material.SmoothPlastic
		p.CanCollide = opts.collide == true; p.CanTouch = false; p.CanQuery = opts.query == true
		p.CastShadow = opts.shadow == true
		p.TopSurface = Enum.SurfaceType.Smooth; p.BottomSurface = Enum.SurfaceType.Smooth
		if opts.shape then p.Shape = opts.shape end
		if opts.transparency then p.Transparency = opts.transparency end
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
	local function partCorners(part)
		local c = part.CFrame; local sx, sy, sz = part.Size.X / 2, part.Size.Y / 2, part.Size.Z / 2
		local out = {}
		for _, ax in ipairs({ -1, 1 }) do for _, ay in ipairs({ -1, 1 }) do for _, az in ipairs({ -1, 1 }) do
			out[#out + 1] = (c * CFrame.new(sx * ax, sy * ay, sz * az)).Position
		end end end
		return out
	end
	local function nearLot(p, radius)
		for _, lot in ipairs(lots) do
			local cx = lot:GetAttribute("CenterX") or 0; local cz = lot:GetAttribute("CenterZ") or 0
			local mx = lot:GetAttribute("MergeX") or cx; local mz = lot:GetAttribute("MergeZ") or cz
			if (Vector3.new(p.X - cx, 0, p.Z - cz)).Magnitude < radius then return true end
			if (Vector3.new(p.X - mx, 0, p.Z - mz)).Magnitude < radius then return true end
		end
		return false
	end

	-- ================= TURBO ARCADE TRACK DECORATION (WHOLE LOOP) =================
	-- Decorates the full lap route: recolours every road segment and corner pad to the
	-- Turbo Arcade asphalt, hides the old flat kerbs / corner squares / dashes, then
	-- builds new red-white kerbs, white edge lines, yellow centre dashes, lane arrows,
	-- grass verges, flags, banners, grandstands, tyre barriers and trees along all
	-- waypoint segments. New parts are anchored, CanCollide=false, CanTouch=false,
	-- CanQuery=false. Route, waypoint and lap code is not touched.
	local function buildTrackDecor()
		if world:GetAttribute("TurboTrackDecorBuilt") then return end
		world:SetAttribute("TurboTrackDecorBuilt", true)
		local n = TRACK_POINT_COUNT
		if n < 8 then return end
		local function wp(i) return trackPoints[((i - 1) % n) + 1] end
		local roadTop, groundTop, half = nil, nil, 0
		local asphaltParts, hideParts, blockers = {}, {}, {}
		for _, d in ipairs(world:GetChildren()) do
			if d:IsA("BasePart") and (d.Name == "WestWalkway" or d.Name == "EastWalkway" or d.Name == "HubWalkNorth" or d.Name == "HubWalkSouth" or d.Name == "Forecourt") then
				blockers[#blockers + 1] = d
			end
		end
		for _, d in ipairs(world:GetDescendants()) do
			if d:IsA("BasePart") then
				local nm = d.Name
				if nm == "RoadSegment" or nm == "CornerPad" then
					asphaltParts[#asphaltParts + 1] = d
				elseif nm == "Curb" or nm == "CurbCorner" or nm == "Dash" then
					hideParts[#hideParts + 1] = d
				elseif nm == "Ground" then
					local topY = d.Position.Y + d.Size.Y / 2
					if not groundTop or topY > groundTop then groundTop = topY end
				end
				if nm == "RoadSegment" then
					local topY = d.Position.Y + d.Size.Y / 2
					if not roadTop or topY > roadTop then roadTop = topY end
					half = math.max(half, math.min(d.Size.X, d.Size.Z) / 2)
				end
			end
		end
		if not roadTop then roadTop = 0.3 end
		if not groundTop then groundTop = 0 end
		if half < 4 then half = 7 end
		if half > 12 then half = 12 end

		for _, d in ipairs(asphaltParts) do pcall(function() d.Color = C.asphalt end) end
		for _, d in ipairs(hideParts) do pcall(function() d.Transparency = 1; d.CanCollide = false; d.CanTouch = false; d.CanQuery = false; d.CastShadow = false end) end

		local deco = Instance.new("Model"); deco.Name = "TurboArcadeTrack"; deco.Parent = world

		local function insideRect(part, p, margin)
			local rel = part.CFrame:PointToObjectSpace(p)
			return math.abs(rel.X) <= part.Size.X / 2 + margin and math.abs(rel.Z) <= part.Size.Z / 2 + margin
		end
		local function blockedAt(p, margin)
			for _, b in ipairs(blockers) do
				if insideRect(b, p, margin or 0.6) then return true end
			end
			return false
		end
		local lotCenters, mergePoints = {}, {}
		for _, lot in ipairs(lots) do
			local cx, cz = lot:GetAttribute("CenterX") or 0, lot:GetAttribute("CenterZ") or 0
			local mx, mz = lot:GetAttribute("MergeX") or cx, lot:GetAttribute("MergeZ") or cz
			lotCenters[#lotCenters + 1] = Vector3.new(cx, 0, cz)
			mergePoints[#mergePoints + 1] = Vector3.new(mx, 0, mz)
		end
		local finishPos = finishPlane and finishPlane.Position or Vector3.new(0, 0, 0)
		local finishFlat = Vector3.new(finishPos.X, 0, finishPos.Z)
		local finishList = { finishFlat }
		local function nearPoint(list, p, radius)
			for _, q in ipairs(list) do
				local dx, dz = p.X - q.X, p.Z - q.Z
				if dx * dx + dz * dz < radius * radius then return true end
			end
			return false
		end

		-- loop centroid and flat segments between waypoints
		local cx0, cz0 = 0, 0
		for i = 1, n do local p = wp(i); cx0 = cx0 + p.X; cz0 = cz0 + p.Z end
		cx0 = cx0 / n; cz0 = cz0 / n
		local turnAngle = {}
		for i = 1, n do
			local prev, cur, nxt = wp(i - 1), wp(i), wp(i + 1)
			local d1 = Vector3.new(cur.X - prev.X, 0, cur.Z - prev.Z)
			local d2 = Vector3.new(nxt.X - cur.X, 0, nxt.Z - cur.Z)
			local ang = 0
			if d1.Magnitude > 0.5 and d2.Magnitude > 0.5 then ang = math.acos(math.clamp(d1.Unit:Dot(d2.Unit), -1, 1)) end
			turnAngle[i] = ang
		end
		local segs = {}
		for i = 1, n do
			local a, b = wp(i), wp(i + 1)
			local flat = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
			local len = flat.Magnitude
			if len > 0.5 then
				local t = flat.Unit
				local r = Vector3.new(-t.Z, 0, t.X)
				local mid = Vector3.new((a.X + b.X) / 2, 0, (a.Z + b.Z) / 2)
				local outSign = ((mid.X - cx0) * r.X + (mid.Z - cz0) * r.Z) >= 0 and 1 or -1
				segs[i] = { i = i, a = a, b = b, len = len, t = t, r = r, mid = mid, outSign = outSign, outSign2 = -outSign }
			end
		end

		local counts = { curb = 0, edge = 0, dash = 0, arrow = 0, grass = 0, flag = 0, banner = 0, stand = 0, tire = 0, tree = 0 }

		-- 1) road paint and verges on every segment
		for i = 1, n do
			local sg = segs[i]
			if sg then
				local function at(along, lat, y) return Vector3.new(sg.a.X + sg.t.X * along + sg.r.X * lat, y, sg.a.Z + sg.t.Z * along + sg.r.Z * lat) end
				local function cf(along, lat, y) local p = at(along, lat, y); return CFrame.lookAt(p, p + sg.t) end
				local bendy = (turnAngle[i] > math.rad(6)) or (turnAngle[(i % n) + 1] > math.rad(6))
				-- kerbs: two red/white blocks per segment on both sides
				local blockLen = sg.len / 2 - 0.06
				for _, s in ipairs({ -1, 1 }) do
					for b = 0, 1 do
						local along = (b + 0.5) * (sg.len / 2)
						local p = at(along, s * (half + 0.5), roadTop + 0.1)
						if not blockedAt(p, 0.7) and not nearPoint(mergePoints, p, 8.5) then
							local col = (((i * 2 + b) % 2) == 0) and C.red or C.white
							mk(deco, "TurboCurb", Vector3.new(1.0, 0.22, blockLen), cf(along, s * (half + 0.5), roadTop + 0.1), col, nil, {})
							counts.curb = counts.curb + 1
						end
					end
				end
				-- white edge lines
				for _, s in ipairs({ -1, 1 }) do
					local p = at(sg.len / 2, s * (half - 0.45), roadTop + 0.03)
					if not blockedAt(p, 0.3) and not nearPoint(mergePoints, p, 8.5) then
						mk(deco, "TurboEdgeLine", Vector3.new(0.22, 0.02, sg.len + 0.05), cf(sg.len / 2, s * (half - 0.45), roadTop + 0.03), C.white, nil, {})
						counts.edge = counts.edge + 1
					end
				end
				-- yellow centre dashes
				local dp = at(sg.len / 2, 0, roadTop + 0.034)
				if not nearPoint(mergePoints, dp, 8) and not nearPoint(finishList, dp, 9) then
					mk(deco, "TurboDash", Vector3.new(0.32, 0.02, 2.1), cf(sg.len / 2, 0, roadTop + 0.034), C.yellow, nil, {})
					counts.dash = counts.dash + 1
				end
				-- grass verges: outer side always, inner side where free
				local outerP = at(sg.len / 2, sg.outSign * (half + 5.4), groundTop + 0.06)
				if not blockedAt(outerP, 0.5) then
					local glen = sg.len + (bendy and 0.95 or 0.25)
					mk(deco, "TurboGrass", Vector3.new(8.0, 0.16, glen), cf(sg.len / 2, sg.outSign * (half + 5.4), groundTop + 0.06), C.grass, nil, {})
					counts.grass = counts.grass + 1
				end
				local straightZ = math.abs(sg.t.Z) > 0.9
				local inLat = straightZ and (half + 4.0) or (half + 5.4)
				local inWide = straightZ and 7.2 or 8.0
				local innerP = at(sg.len / 2, -sg.outSign * inLat, groundTop + 0.06)
				if not blockedAt(innerP, 0.4) and not nearPoint(lotCenters, innerP, 44) and not nearPoint(mergePoints, innerP, 9) then
					local glen = sg.len + (bendy and 0.95 or 0.25)
					mk(deco, "TurboGrass", Vector3.new(inWide, 0.16, glen), cf(sg.len / 2, -sg.outSign * inLat, groundTop + 0.06), C.grass, nil, {})
					counts.grass = counts.grass + 1
				end
			end
			if i % 24 == 0 then task.wait() end
		end

		-- 2) lane arrows on straights (two lanes, every 10th segment)
		for i = 1, n do
			local sg = segs[i]
			if sg and (i % 10 == 4) and turnAngle[i] < math.rad(3) and turnAngle[(i % n) + 1] < math.rad(3) then
				for _, lat in ipairs({ 3.6, -3.6 }) do
					local along = sg.len / 2
					local p0 = Vector3.new(sg.a.X + sg.t.X * along + sg.r.X * lat, 0, sg.a.Z + sg.t.Z * along + sg.r.Z * lat)
					if not nearPoint(mergePoints, p0, 14) and not nearPoint(finishList, p0, 14) and not blockedAt(p0, 0.5) then
						local function piece(dAlong, dLat, len, rot)
							local q = Vector3.new(sg.a.X + sg.t.X * (along + dAlong) + sg.r.X * (lat + dLat), roadTop + 0.036, sg.a.Z + sg.t.Z * (along + dAlong) + sg.r.Z * (lat + dLat))
							mk(deco, "TurboArrow", Vector3.new(0.26, 0.02, len), CFrame.lookAt(q, q + sg.t) * CFrame.Angles(0, rot, 0), C.white, nil, {})
							counts.arrow = counts.arrow + 1
						end
						piece(0, 0, 1.7, 0)
						piece(1.15, 0.55, 1.25, math.rad(38))
						piece(1.15, -0.55, 1.25, math.rad(-38))
					end
				end
			end
		end

		-- 3) grandstands on the outside of the loop
		local taken = {}
		local function freeSpot(p, radius)
			for _, q in ipairs(taken) do
				local dx, dz = p.X - q.X, p.Z - q.Z
				if dx * dx + dz * dz < radius * radius then return false end
			end
			if blockedAt(p, 1.0) then return false end
			if nearPoint(mergePoints, p, 12) then return false end
			if nearPoint(lotCenters, p, 40) then return false end
			if nearPoint(finishList, p, 16) then return false end
			return true
		end
		local function buildStand(sg, along)
			local baseLat = half + 9.0
			local ax = sg.a.X + sg.t.X * along + sg.r.X * sg.outSign * baseLat
			local az = sg.a.Z + sg.t.Z * along + sg.r.Z * sg.outSign * baseLat
			local function gcf(dLat, y, dAlong)
				local p = Vector3.new(ax + sg.r.X * dLat + sg.t.X * dAlong, y, az + sg.r.Z * dLat + sg.t.Z * dAlong)
				return CFrame.lookAt(p, p + sg.t)
			end
			local stand = Instance.new("Model"); stand.Name = "TurboGrandstand"; stand.Parent = deco
			local baseY = groundTop
			local seatColors = { C.yellow, C.blue, C.red }
			for step = 0, 2 do
				local hgt = 0.55 * (step + 1)
				local dLat = sg.outSign * step * 1.5
				mk(stand, "TurboStandStep", Vector3.new(1.5, hgt, 9.0), gcf(dLat, baseY + hgt / 2, 0), C.navy, nil, {})
				mk(stand, "TurboStandSeat", Vector3.new(1.3, 0.12, 8.8), gcf(dLat - sg.outSign * 0.05, baseY + hgt + 0.06, 0), seatColors[step + 1], nil, {})
				counts.stand = counts.stand + 2
			end
			mk(stand, "TurboStandRoof", Vector3.new(5.4, 0.22, 9.8), gcf(sg.outSign * 1.6, baseY + 5.5, 0), C.navy, nil, {})
			mk(stand, "TurboStandRoofStripe", Vector3.new(1.0, 0.24, 9.82), gcf(sg.outSign * 1.6, baseY + 5.52, 0), C.yellow, nil, {})
			for _, aSign in ipairs({ -1, 1 }) do
				mk(stand, "TurboStandPost", Vector3.new(0.3, 5.5, 0.3), gcf(sg.outSign * 3.7, baseY + 2.75, aSign * 4.3), C.navy, nil, {})
			end
			counts.stand = counts.stand + 4
			taken[#taken + 1] = Vector3.new(ax, 0, az)
			taken[#taken + 1] = Vector3.new(ax + sg.t.X * 5.2, 0, az + sg.t.Z * 5.2)
			taken[#taken + 1] = Vector3.new(ax - sg.t.X * 5.2, 0, az - sg.t.Z * 5.2)
		end
		local standTargets = {
			{ x = -72, z = 128 }, { x = 72, z = 128 },
			{ x = -72, z = -128 }, { x = 72, z = -128 },
			{ x = 197, z = 45 }, { x = -197, z = -45 },
		}
		for _, target in ipairs(standTargets) do
			local bestSg, bestAlong, bestD = nil, 0, math.huge
			local tv = Vector3.new(target.x, 0, target.z)
			for i = 1, n do
				local sg = segs[i]
				if sg then
					local rel = Vector3.new(tv.X - sg.a.X, 0, tv.Z - sg.a.Z)
					local along = math.clamp(rel:Dot(sg.t), 0, sg.len)
					local closest = Vector3.new(sg.a.X + sg.t.X * along, 0, sg.a.Z + sg.t.Z * along)
					local d = (tv - closest).Magnitude
					if d < bestD then bestD = d; bestSg = sg; bestAlong = along end
				end
			end
			if bestSg and bestD < 10 then buildStand(bestSg, bestAlong) end
		end

		-- 4) tyre barriers on the outside of every bend
		local bendPoints = {}
		for i = 1, n do
			local cur, nxt = wp(i), wp(i + 1)
			if turnAngle[i] > math.rad(8) then
				local prev = wp(i - 1)
				local d1 = Vector3.new(cur.X - prev.X, 0, cur.Z - prev.Z)
				local d2 = Vector3.new(nxt.X - cur.X, 0, nxt.Z - cur.Z)
				local sum = d1.Unit + d2.Unit
				local t = (sum.Magnitude > 0.05) and sum.Unit or d1.Unit
				local r = Vector3.new(-t.Z, 0, t.X)
				local outSign = ((cur.X - cx0) * r.X + (cur.Z - cz0) * r.Z) >= 0 and 1 or -1
				bendPoints[#bendPoints + 1] = { pos = Vector3.new(cur.X, 0, cur.Z), t = t, r = r, outSign = outSign }
			end
		end
		for _, bp in ipairs(bendPoints) do
			local px = bp.pos.X + bp.r.X * bp.outSign * (half + 2.0)
			local pz = bp.pos.Z + bp.r.Z * bp.outSign * (half + 2.0)
			if not blockedAt(Vector3.new(px, 0, pz), 0.5) and not nearPoint(mergePoints, Vector3.new(px, 0, pz), 8) then
				for stack = 0, 1 do
					local yy = groundTop + 0.69 + stack * 0.78
					local off = stack * 0.15
					local cxT = px + bp.t.X * off; local czT = pz + bp.t.Z * off
					local cfT = CFrame.lookAt(Vector3.new(cxT, yy, czT), Vector3.new(cxT, yy, czT) + bp.t) * CFrame.Angles(0, math.rad(90), 0)
					cyl(deco, "TurboTire", 0.72, 1.02, cfT, C.rubber, { material = Enum.Material.Rubber })
					counts.tire = counts.tire + 1
				end
				taken[#taken + 1] = Vector3.new(px, 0, pz)
			end
		end

		-- 5) flags around the outside of the loop
		local flagColors = { C.yellow, C.red, C.blue }
		local flagIndex = 0
		for i = 1, n do
			local sg = segs[i]
			if sg and (i % 3 == 0) then
				local along = sg.len * 0.55
				local lat = sg.outSign * (half + 2.6)
				local p = Vector3.new(sg.a.X + sg.t.X * along + sg.r.X * lat, 0, sg.a.Z + sg.t.Z * along + sg.r.Z * lat)
				if freeSpot(p, 6.5) then
					flagIndex = flagIndex + 1
					local col = flagColors[((flagIndex - 1) % #flagColors) + 1]
					mk(deco, "TurboFlagPole", Vector3.new(0.14, 4.8, 0.14), CFrame.new(p.X, groundTop + 2.4, p.Z), C.gray, nil, {})
					local pTop = Vector3.new(p.X + sg.t.X * 0.72, groundTop + 4.35, p.Z + sg.t.Z * 0.72)
					mk(deco, "TurboFlagCloth", Vector3.new(0.06, 0.7, 1.3), CFrame.lookAt(pTop, pTop + sg.t), col, nil, {})
					counts.flag = counts.flag + 2
					taken[#taken + 1] = p
				end
			end
		end

		-- 6) vertical banners around the outside of the loop
		local bannerColors = { C.yellow, C.blue, C.red }
		local bannerIndex = 0
		for i = 1, n do
			local sg = segs[i]
			if sg and (i % 8 == 5) then
				local along = sg.len * 0.55
				local lat = sg.outSign * (half + 3.4)
				local p = Vector3.new(sg.a.X + sg.t.X * along + sg.r.X * lat, 0, sg.a.Z + sg.t.Z * along + sg.r.Z * lat)
				if freeSpot(p, 6.5) then
					bannerIndex = bannerIndex + 1
					local col = bannerColors[((bannerIndex - 1) % #bannerColors) + 1]
					mk(deco, "TurboBannerPole", Vector3.new(0.18, 5.6, 0.18), CFrame.new(p.X, groundTop + 2.8, p.Z), C.gray, nil, {})
					local c1 = Vector3.new(p.X + sg.t.X * 0.52, groundTop + 4.25, p.Z + sg.t.Z * 0.52)
					mk(deco, "TurboBannerCloth", Vector3.new(0.08, 2.0, 0.95), CFrame.lookAt(c1, c1 + sg.t), C.navy, nil, {})
					mk(deco, "TurboBannerStripe", Vector3.new(0.10, 0.34, 0.97), CFrame.lookAt(c1 + Vector3.new(0, -0.1, 0), c1 + Vector3.new(0, -0.1, 0) + sg.t), col, nil, {})
					mk(deco, "TurboBannerTop", Vector3.new(0.10, 0.16, 0.97), CFrame.lookAt(c1 + Vector3.new(0, 0.98, 0), c1 + Vector3.new(0, 0.98, 0) + sg.t), C.white, nil, {})
					counts.banner = counts.banner + 4
					taken[#taken + 1] = p
				end
			end
		end

		-- 7) trees around the outside of the loop
		local function buildTree(px, pz)
			mk(deco, "TurboTreeTrunk", Vector3.new(0.7, 3.4, 0.7), CFrame.new(px, groundTop + 1.7, pz), C.brown, Enum.Material.Wood, {})
			ball(deco, "TurboTreeLeaf", 3.4, Vector3.new(px, groundTop + 4.3, pz), Color3.fromRGB(76, 186, 82), { material = Enum.Material.Grass })
			ball(deco, "TurboTreeLeaf", 2.6, Vector3.new(px + 0.9, groundTop + 5.0, pz + 0.4), Color3.fromRGB(92, 203, 95), { material = Enum.Material.Grass })
			ball(deco, "TurboTreeLeaf", 2.4, Vector3.new(px - 0.9, groundTop + 4.6, pz - 0.5), Color3.fromRGB(60, 170, 70), { material = Enum.Material.Grass })
			counts.tree = counts.tree + 4
		end
		for bi = 1, #bendPoints, 3 do
			local bp = bendPoints[bi]
			local px = bp.pos.X + bp.r.X * bp.outSign * (half + 8.4)
			local pz = bp.pos.Z + bp.r.Z * bp.outSign * (half + 8.4)
			local p = Vector3.new(px, 0, pz)
			if freeSpot(p, 5.5) then buildTree(px, pz); taken[#taken + 1] = p end
		end
		for i = 1, n do
			local sg = segs[i]
			if sg and (i % 13 == 7) then
				local along = sg.len * 0.5
				local lat = sg.outSign * (half + 7.0)
				local p = Vector3.new(sg.a.X + sg.t.X * along + sg.r.X * lat, 0, sg.a.Z + sg.t.Z * along + sg.r.Z * lat)
				if freeSpot(p, 5.5) then buildTree(p.X, p.Z); taken[#taken + 1] = p end
			end
		end

		-- 8) camera views for the preview VIEW buttons
		workspace:SetAttribute("TurboLoopCam", Vector3.new(-96, 112, -136))
		workspace:SetAttribute("TurboLoopLook", Vector3.new(0, 0, 0))
		workspace:SetAttribute("TurboLotsCam", Vector3.new(158, 20, -112))
		workspace:SetAttribute("TurboLotsLook", Vector3.new(197, 1.5, -80))
		workspace:SetAttribute("TurboStartCam", Vector3.new(46, 15, 98))
		workspace:SetAttribute("TurboStartLook", Vector3.new(0, 3.5, 128))
		workspace:SetAttribute("TurboStraightCam", Vector3.new(-58, 17, -169))
		workspace:SetAttribute("TurboStraightLook", Vector3.new(-72, 2.5, -128))
		local bend = bendPoints[math.max(1, math.floor(#bendPoints / 2) + 1)]
		if bend then
			local camP = Vector3.new(bend.pos.X + bend.r.X * bend.outSign * (half + 15), roadTop + 11.0, bend.pos.Z + bend.r.Z * bend.outSign * (half + 15))
			workspace:SetAttribute("TurboCornerCam", camP)
			workspace:SetAttribute("TurboCornerLook", Vector3.new(bend.pos.X, roadTop + 1.0, bend.pos.Z))
		end

		local total = 0
		for _, v in pairs(counts) do total = total + v end
		print(string.format("[TurboPreview] Full track decoration built: %d new parts (curbs %d, edge %d, dash %d, arrow %d, grass %d, flag %d, banner %d, stand %d, tire %d, tree %d); recoloured %d road/corner pads; hid %d old curbs/corners/dashes; roadTop %.2f, half %.2f, waypoints %d", total, counts.curb, counts.edge, counts.dash, counts.arrow, counts.grass, counts.flag, counts.banner, counts.stand, counts.tire, counts.tree, #asphaltParts, #hideParts, roadTop, half, n))
	end

	-- ================= UPGRADE STATION (Lot 1 only) =================
	local stations = {}
	local updateArm

	-- Built at Lot 1's lot position from the lot template pad, so it is visible before claiming.
	-- When the lot is claimed, only the old interior UpgradeStation model is removed.
	local function buildStationAtLot(lot)
		local lotIndex = lot:GetAttribute("LotIndex") or 0
		if stations[lotIndex] then return end
		local sideSign = lot:GetAttribute("SideSign") or 1
		local template = (sideSign < 0) and lotTemplateLeft or lotTemplateRight
		local tPad = template:FindFirstChild("UpgradePad", true)
		local tFloor = template:FindFirstChild("GarageFloor", true)
		if not tPad then return end
		local cx, cz = lot:GetAttribute("CenterX") or 0, lot:GetAttribute("CenterZ") or 0
		local center = tPad.Position + Vector3.new(cx, 0, cz)
		local padTop = center.Y + tPad.Size.Y / 2
		local half = math.max(tPad.Size.X, tPad.Size.Z) / 2
		local floorTop = tFloor and (tFloor.Position.Y + tFloor.Size.Y / 2) or (padTop - 0.16)
		local exitPoint = lot:FindFirstChild("TrackExitPoint", true)
		local openDir
		if exitPoint then
			local d = Vector3.new(exitPoint.Position.X - center.X, 0, exitPoint.Position.Z - center.Z)
			if d.Magnitude > 0.1 then openDir = d.Unit end
		end
		if not openDir then openDir = Vector3.new(sideSign, 0, 0) end
		local side = Vector3.new(-openDir.Z, 0, openDir.X)
		local function P(alongOpen, alongSide, y)
			return Vector3.new(center.X + openDir.X * alongOpen + side.X * alongSide, y, center.Z + openDir.Z * alongOpen + side.Z * alongSide)
		end
		local model = Instance.new("Model"); model.Name = "TurboUpgradeStation"; model.Parent = lot
		local refs = { model = model, rails = {}, arms = {}, ring = {}, lot = lot }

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
			local p = mk(model, "LightRing", Vector3.new(0.14, 0.03, segLen), CFrame.lookAt(pos, pos + tangent), C.cyan, Enum.Material.Neon, {})
			refs.ring[#refs.ring + 1] = p
		end

		-- lift rails under the wheels
		for _, railSide in ipairs({ -1, 1 }) do
			local cf = CFrame.lookAt(P(0, railSide * 1.15, padTop + 0.27), P(0, railSide * 1.15, padTop + 0.27) + openDir)
			local rail = mk(model, "LiftRail", Vector3.new(0.55, 0.14, 3.4), cf, C.yellow, nil, {})
			mk(model, "LiftRailTrim", Vector3.new(0.57, 0.05, 3.42), CFrame.lookAt(P(0, railSide * 1.15, padTop + 0.35), P(0, railSide * 1.15, padTop + 0.35) + openDir), C.dark, nil, {})
			refs.rails[#refs.rails + 1] = { part = rail, base = cf }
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
		refs.light = beacon; refs.lightLight = beaconLight

		-- robot arms on the posts
		updateArm = updateArm or function(arm, a1, a2)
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
		for _, s in ipairs({ -1, 1 }) do
			local pivot = P(0, s * (half + 0.15), floorTop + 4.2)
			mk(model, "ArmMount", Vector3.new(0.4, 0.72, 0.72), CFrame.lookAt(P(0, s * (half + 0.35), floorTop + 4.2), P(0, s * (half + 0.35), floorTop + 4.2) + openDir), C.navy, nil, {})
			local upper = mk(model, "ArmUpper", Vector3.new(0.26, 0.26, 1.9), CFrame.new(pivot), C.yellow, nil, {})
			local fore = mk(model, "ArmFore", Vector3.new(0.22, 0.22, 1.6), CFrame.new(pivot), C.yellow, nil, {})
			local elbow = ball(model, "ArmElbow", 0.52, pivot, C.yellow, { material = Enum.Material.SmoothPlastic })
			local tip = ball(model, "ArmTip", 0.34, pivot, C.blue, { material = Enum.Material.Neon })
			local spark = Instance.new("ParticleEmitter")
			spark.Name = "ArmSparks"; spark.Enabled = false; spark.Rate = 12; spark.Lifetime = NumberRange.new(0.2, 0.45)
			spark.Speed = NumberRange.new(4, 9); spark.SpreadAngle = Vector2.new(70, 70)
			spark.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.22), NumberSequenceKeypoint.new(1, 0) })
			spark.Color = ColorSequence.new(Color3.fromRGB(255, 236, 120), Color3.fromRGB(255, 160, 50)); spark.LightEmission = 1; spark.Parent = tip
			local arm = { s = s, side = side, pivot = pivot, upper = upper, fore = fore, elbow = elbow, tip = tip, spark = spark, L1 = 1.9, L2 = 1.6 }
			updateArm(arm, math.rad(8), math.rad(185))
			refs.arms[#refs.arms + 1] = arm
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
		refs.screen = screen; refs.screenLabel = sLabel
		local prompt = Instance.new("ProximityPrompt")
		prompt.Name = "TurboUpgradePrompt"; prompt.ActionText = "Open"; prompt.ObjectText = "Upgrade Cars"; prompt.HoldDuration = 0
		prompt.MaxActivationDistance = 9; prompt.RequiresLineOfSight = false; prompt.KeyboardKeyCode = Enum.KeyCode.E; prompt.Parent = console
		prompt.Triggered:Connect(function(who)
			if who and who.UserId == lot:GetAttribute("OwnerUserId") then panelOpened:FireClient(who, "upgrade") end
		end)

		stations[lotIndex] = refs
		workspace:SetAttribute("TurboStationCam", P(11.5, -4.5, floorTop + 5.2))
		workspace:SetAttribute("TurboStationLook", P(0, 0, floorTop + 2.0))
		print("[TurboPreview] Upgrade Station built at Lot " .. tostring(lotIndex))
	end

	-- preview state: "idle" | "upgrading" | "busy"
	if workspace:GetAttribute("TurboPreviewState") == nil then workspace:SetAttribute("TurboPreviewState", "idle") end
	local stateBindable = Instance.new("BindableFunction"); stateBindable.Name = "TurboPreviewState"; stateBindable.Parent = ServerStorage
	stateBindable.OnInvoke = function(value) workspace:SetAttribute("TurboPreviewState", tostring(value)); return true end
	actionRemote.OnServerEvent:Connect(function(_player, action, id)
		if action == "preview_state" and type(id) == "string" then workspace:SetAttribute("TurboPreviewState", id) end
	end)

	RunService.Heartbeat:Connect(function()
		local state = tostring(workspace:GetAttribute("TurboPreviewState") or "idle")
		if state ~= "idle" and state ~= "upgrading" and state ~= "busy" then state = "idle" end
		local upgrading = state == "upgrading"
		local busy = state == "busy"
		local t = os.clock()
		local pulse = 0.5 + 0.5 * math.sin(t * 6)
		local a1, a2
		if upgrading then
			local sweep = math.sin(t * 5) * math.rad(14)
			a1 = math.rad(58) + sweep; a2 = math.rad(104) + sweep * 0.8
		else
			a1 = math.rad(8); a2 = math.rad(185)
		end
		for _, refs in pairs(stations) do
			if refs.model and refs.model.Parent then
				for _, item in ipairs(refs.rails) do
					if upgrading then item.part.CFrame = item.base + Vector3.new(0, 0.45, 0) else item.part.CFrame = item.base end
				end
				for _, arm in ipairs(refs.arms) do
					updateArm(arm, a1, a2)
					arm.spark.Enabled = upgrading
				end
				local lightColor = upgrading and C.blue or (busy and C.red or C.green)
				refs.light.Color = lightColor
				refs.lightLight.Color = lightColor
				refs.lightLight.Brightness = upgrading and (1.2 + pulse * 0.8) or 0.7
				refs.screenLabel.Text = upgrading and "UPGRADING" or (busy and "BUSY" or "READY")
				refs.screenLabel.TextColor3 = upgrading and Color3.fromRGB(120, 205, 255) or (busy and Color3.fromRGB(255, 130, 140) or Color3.fromRGB(140, 255, 170))
				refs.screen.Color = upgrading and Color3.fromRGB(10, 26, 54) or (busy and Color3.fromRGB(44, 12, 18) or Color3.fromRGB(10, 30, 22))
				for _, ring in ipairs(refs.ring) do
					if upgrading then ring.Color = Color3.fromRGB(170, 246, 255); ring.Transparency = 0.15 + 0.25 * pulse else ring.Color = C.cyan; ring.Transparency = 0.05 end
				end
			end
		end
	end)

	task.spawn(function()
		task.wait(0.6)
		local ok, err = pcall(buildTrackDecor)
		if not ok then warn("[TurboPreview] track decoration build failed: " .. tostring(err)) end
		for _, lot in ipairs(lots) do
			if (lot:GetAttribute("LotIndex") or 0) == 1 then
				local ok2, err2 = pcall(buildStationAtLot, lot)
				if not ok2 then warn("[TurboPreview] station build failed: " .. tostring(err2)) end
			end
		end
	end)
	task.spawn(function()
		while true do
			task.wait(0.3)
			for _, lot in ipairs(lots) do
				if (lot:GetAttribute("LotIndex") or 0) == 1 then
					local interior = lot:FindFirstChild("Interior")
					if interior then
						local old = interior:FindFirstChild("UpgradeStation")
						if old then old:Destroy() end
					end
				end
			end
		end
	end)
end
TurboPreview.ready = true
