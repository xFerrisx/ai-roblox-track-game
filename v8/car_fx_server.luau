	-- Tier effects (Phase 4b spec):
	-- Basic: none | Rare: soft blue glow | Epic: purple trail | Legendary: gold sparkles
	-- Mythic: pink-to-cyan trail | Super Ultra: orange fire + cyan lightning
	if tier.effect == "glow" then
		local highlight = Instance.new("Highlight"); highlight.Name = "TierGlow"; highlight.Adornee = model
		highlight.FillColor = Color3.fromRGB(30, 144, 255); highlight.OutlineColor = Color3.fromRGB(255, 255, 255)
		highlight.FillTransparency = 0.86; highlight.OutlineTransparency = 0.5
		highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop; highlight.Parent = model
	elseif tier.effect == "trail" then
		local rear0 = Instance.new("Attachment"); rear0.Name = "TrailA"; rear0.Position = Vector3.new(-1.05, 0.86, 2.55); rear0.Parent = root
		local rear1 = Instance.new("Attachment"); rear1.Name = "TrailB"; rear1.Position = Vector3.new(1.05, 0.86, 2.55); rear1.Parent = root
		local trail = Instance.new("Trail"); trail.Name = "TierTrail"; trail.Attachment0 = rear0; trail.Attachment1 = rear1; trail.FaceCamera = true; trail.LightEmission = 1
		trail.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
		if tier.id == "mythic" then
			trail.Lifetime = 0.62; trail.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.8), NumberSequenceKeypoint.new(1, 0) })
			trail.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 62, 165)), ColorSequenceKeypoint.new(1, Color3.fromRGB(39, 232, 242)) })
		else
			trail.Lifetime = 0.46; trail.WidthScale = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.25), NumberSequenceKeypoint.new(1, 0) })
			trail.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(155, 77, 255)), ColorSequenceKeypoint.new(1, Color3.fromRGB(43, 16, 85)) })
		end
		trail.Parent = root
	elseif tier.effect == "sparkle" or tier.effect == "rainbow" then
		local spark = Instance.new("ParticleEmitter"); spark.Name = "TierSparkles"; spark.LightEmission = 1
		if tier.id == "mythic" then
			spark.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 62, 165)), ColorSequenceKeypoint.new(0.5, Color3.fromRGB(190, 140, 255)), ColorSequenceKeypoint.new(1, Color3.fromRGB(39, 232, 242)) })
		else
			spark.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 194, 26)), ColorSequenceKeypoint.new(1, Color3.fromRGB(255, 236, 150)) })
		end
		spark.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.24), NumberSequenceKeypoint.new(1, 0) }); spark.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) })
		spark.Lifetime = NumberRange.new(0.5, 1.1); spark.Speed = NumberRange.new(1.5, 3.5); spark.SpreadAngle = Vector2.new(180, 180); spark.Acceleration = Vector3.new(0, 2, 0); spark.Rate = 18; spark.Parent = root
	elseif tier.effect == "storm" then
		local fire = Instance.new("ParticleEmitter"); fire.Name = "TierFire"; fire.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 245, 150)), ColorSequenceKeypoint.new(0.35, Color3.fromRGB(255, 140, 40)), ColorSequenceKeypoint.new(1, Color3.fromRGB(150, 35, 12)) }); fire.LightEmission = 1; fire.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.95), NumberSequenceKeypoint.new(1, 0) }); fire.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.05), NumberSequenceKeypoint.new(1, 1) }); fire.Lifetime = NumberRange.new(0.4, 0.8); fire.Speed = NumberRange.new(2, 6); fire.SpreadAngle = Vector2.new(22, 22); fire.EmissionDirection = Enum.NormalId.Top; fire.Rate = 34; fire.Parent = root
		local zap = Instance.new("ParticleEmitter"); zap.Name = "TierLightning"; zap.Color = ColorSequence.new({ ColorSequenceKeypoint.new(0, Color3.fromRGB(39, 232, 242)), ColorSequenceKeypoint.new(1, Color3.fromRGB(225, 253, 255)) }); zap.LightEmission = 1; zap.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.55), NumberSequenceKeypoint.new(1, 0) }); zap.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 1) }); zap.Lifetime = NumberRange.new(0.18, 0.4); zap.Speed = NumberRange.new(7, 13); zap.SpreadAngle = Vector2.new(180, 180); zap.Rate = 18; zap.Parent = root
	end
	local upgradeGlow = Instance.new("Highlight"); upgradeGlow.Name = "UpgradeGlow"; upgradeGlow.Adornee = model; upgradeGlow.FillColor = Color3.fromRGB(36, 168, 255); upgradeGlow.OutlineColor = Color3.fromRGB(255, 255, 255); upgradeGlow.FillTransparency = 0.35; upgradeGlow.OutlineTransparency = 0; upgradeGlow.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop; upgradeGlow.Enabled = false; upgradeGlow.Parent = model
	car.upgradeHighlight = upgradeGlow
