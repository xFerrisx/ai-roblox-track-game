-- ================= TURBO ARCADE TRACK DECORATION (WHOLE LOOP) =================
-- Phase 4b: decorates the full lap route on the real track. Recolours every road
-- segment and corner pad to the Turbo Arcade asphalt, hides the old flat kerbs /
-- corner squares / dashes, then builds new red-white kerbs (mitered through the
-- bends), white edge lines, yellow centre dashes, lane arrows, grass verges,
-- flags, banners, grandstands, tyre barriers and trees along all waypoint
-- segments. New parts are anchored, CanCollide=false, CanTouch=false,
-- CanQuery=false. Route, waypoint and lap code is not touched.
local TurboDecor = { built = false, parts = 0 }
do
	local C = {
		asphalt = Color3.fromRGB(58, 63, 75), red = Color3.fromRGB(255, 71, 87), white = Color3.fromRGB(255, 255, 255),
		yellow = Color3.fromRGB(255, 212, 59), grass = Color3.fromRGB(92, 203, 95), grass2 = Color3.fromRGB(78, 184, 86),
		navy = Color3.fromRGB(24, 34, 65), blue = Color3.fromRGB(36, 168, 255), green = Color3.fromRGB(53, 212, 90), cyan = Color3.fromRGB(39, 232, 242),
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

		-- loop centroid, flat segments and waypoint turn angles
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
		-- smooth waypoint tangent and its right normal (for mitered kerbs through bends)
		local wpTan, wpNorm = {}, {}
		for i = 1, n do
			local prev, cur, nxt = wp(i - 1), wp(i), wp(i + 1)
			local d1 = Vector3.new(cur.X - prev.X, 0, cur.Z - prev.Z)
			local d2 = Vector3.new(nxt.X - cur.X, 0, nxt.Z - cur.Z)
			local sum = Vector3.new(0, 0, 0)
			if d1.Magnitude > 0.1 then sum = sum + d1.Unit end
			if d2.Magnitude > 0.1 then sum = sum + d2.Unit end
			local t = (sum.Magnitude > 0.05) and sum.Unit or ((d2.Magnitude > 0.1) and d2.Unit or Vector3.new(1, 0, 0))
			wpTan[i] = t
			wpNorm[i] = Vector3.new(-t.Z, 0, t.X)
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
				segs[i] = { i = i, a = a, b = b, len = len, t = t, r = r, mid = mid, outSign = outSign }
			end
		end

		local counts = { curb = 0, edge = 0, dash = 0, arrow = 0, grass = 0, flag = 0, banner = 0, stand = 0, tire = 0, tree = 0 }

		-- 1) road paint and verges on every segment
		local curbToggle = { [-1] = 0, [1] = 0 }
		for i = 1, n do
			local sg = segs[i]
			if sg then
				local n1 = ((i - 1) % n) + 1
				local n2 = (i % n) + 1
				local function at(along, lat, y) return Vector3.new(sg.a.X + sg.t.X * along + sg.r.X * lat, y, sg.a.Z + sg.t.Z * along + sg.r.Z * lat) end
				local function cf(along, lat, y) local p = at(along, lat, y); return CFrame.lookAt(p, p + sg.t) end
				local bendy = (turnAngle[i] > math.rad(6)) or (turnAngle[n2] > math.rad(6))
				-- kerbs: mitered at both waypoints, two red/white blocks per segment side
				for _, s in ipairs({ -1, 1 }) do
					-- corner points at both ends use the waypoint normal, so bends stay continuous
					local sign1 = (wpNorm[n1]:Dot(sg.r) >= 0) and 1 or -1
					local sign2 = (wpNorm[n2]:Dot(sg.r) >= 0) and 1 or -1
					local lat = s * (half + 0.5)
					local A = Vector3.new(sg.a.X + wpNorm[n1].X * sign1 * lat, roadTop + 0.1, sg.a.Z + wpNorm[n1].Z * sign1 * lat)
					local Cc = Vector3.new(sg.b.X + wpNorm[n2].X * sign2 * lat, roadTop + 0.1, sg.b.Z + wpNorm[n2].Z * sign2 * lat)
					local B = at(sg.len / 2, lat, roadTop + 0.1)
					for blk = 1, 2 do
						local p0 = (blk == 1) and A or B
						local p1 = (blk == 1) and B or Cc
						local mid = (p0 + p1) / 2
						local flatLen = Vector3.new(p1.X - p0.X, 0, p1.Z - p0.Z).Magnitude
						if flatLen > 0.4 and not blockedAt(mid, 0.7) and not nearPoint(mergePoints, mid, 8.5) then
							local dir = Vector3.new(p1.X - p0.X, 0, p1.Z - p0.Z)
							if dir.Magnitude > 0.05 then dir = dir.Unit else dir = sg.t end
							curbToggle[s] = curbToggle[s] + 1
							local col = ((curbToggle[s] % 2) == 0) and C.red or C.white
							mk(deco, "TurboCurb", Vector3.new(1.0, 0.22, math.max(0.5, flatLen - 0.06)), CFrame.lookAt(mid, mid + dir), col, nil, {})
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
				-- grass verges (textured grass material, two tones so they do not look flat)
				local grassCol = ((i % 2) == 0) and C.grass or C.grass2
				local outerP = at(sg.len / 2, sg.outSign * (half + 5.4), groundTop + 0.06)
				if not blockedAt(outerP, 0.5) then
					local glen = sg.len + (bendy and 0.95 or 0.25)
					mk(deco, "TurboGrass", Vector3.new(8.0, 0.2, glen), cf(sg.len / 2, sg.outSign * (half + 5.4), groundTop + 0.07), grassCol, Enum.Material.Grass, {})
					counts.grass = counts.grass + 1
				end
				local straightZ = math.abs(sg.t.Z) > 0.9
				local inLat = straightZ and (half + 4.0) or (half + 5.4)
				local inWide = straightZ and 7.2 or 8.0
				local innerP = at(sg.len / 2, -sg.outSign * inLat, groundTop + 0.06)
				if not blockedAt(innerP, 0.4) and not nearPoint(lotCenters, innerP, 44) and not nearPoint(mergePoints, innerP, 9) then
					local glen = sg.len + (bendy and 0.95 or 0.25)
					mk(deco, "TurboGrass", Vector3.new(inWide, 0.2, glen), cf(sg.len / 2, -sg.outSign * inLat, groundTop + 0.07), grassCol, Enum.Material.Grass, {})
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
				local t = wpTan[i]; local r = wpNorm[i]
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
					mk(deco, "TurboBannerStripe", Vector3.new(0.10, 0.34, 0.97), CFrame.lookAt(c1, c1 + sg.t), col, nil, {})
					mk(deco, "TurboBannerTop", Vector3.new(0.10, 0.16, 0.97), CFrame.lookAt(c1 + Vector3.new(0, 0.92, 0), c1 + Vector3.new(0, 0.92, 0) + sg.t), C.white, nil, {})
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

		-- 8) optional camera views (used by test tools; the real HUD does not use them)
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
			workspace:SetAttribute("TurboCornerCam", Vector3.new(bend.pos.X + bend.r.X * bend.outSign * (half + 15), roadTop + 11.0, bend.pos.Z + bend.r.Z * bend.outSign * (half + 15)))
			workspace:SetAttribute("TurboCornerLook", Vector3.new(bend.pos.X, roadTop + 1.0, bend.pos.Z))
		end

		local total = 0
		for _, v in pairs(counts) do total = total + v end
		TurboDecor.parts = total; TurboDecor.built = true
		print(string.format("[Racing Tycoon] Turbo Arcade track decoration built: %d new parts (curbs %d, edge %d, dash %d, arrow %d, grass %d, flag %d, banner %d, stand %d, tire %d, tree %d); recoloured %d road/corner pads; hid %d old curbs/corners/dashes; waypoints %d", total, counts.curb, counts.edge, counts.dash, counts.arrow, counts.grass, counts.flag, counts.banner, counts.stand, counts.tire, counts.tree, #asphaltParts, #hideParts, n))
	end

	task.spawn(function()
		task.wait(0.6)
		local ok, err = pcall(buildTrackDecor)
		if not ok then warn("[Racing Tycoon] track decoration build failed: " .. tostring(err)) end
	end)
end

-- Phase 4f: fix DEALERSHIP sign readability (move up, scale, recolor).
task.spawn(function()
	task.wait(2)
	local world = Workspace:FindFirstChild("RacingTycoonWorld")
	if not world then return end
	local signParts = {}
	for _, desc in ipairs(world:GetDescendants()) do
		if desc:IsA("TextLabel") then
			local txt = tostring(desc.Text or "")
			if txt:upper():find("DEALERSHIP") then
				desc.TextScaled = true
				local gui = desc.Parent
				if gui and gui:IsA("SurfaceGui") then
					local part = gui.Parent
					if part and part:IsA("BasePart") then
						part.CFrame = part.CFrame + Vector3.new(0, 6, 0)
						part.Size = Vector3.new(math.max(part.Size.X, 12), math.max(part.Size.Y, 2), part.Size.Z)
						signParts[#signParts+1] = part
					end
				end
			end
		end
	end
	-- keep only the first sign; delete others and their supports
	for i = 2, #signParts do
		local p = signParts[i]
		if p and p.Parent then
			-- delete nearby support parts
			for _, d in ipairs(world:GetDescendants()) do
				if d:IsA("BasePart") and d ~= p and (d.Position - p.Position).Magnitude < 6 and (d.Name:lower():find("support") or d.Name:lower():find("column") or d.Name:lower():find("post")) then
					pcall(function() d:Destroy() end)
				end
			end
			pcall(function() p:Destroy() end)
		end
	end
end)
