-- ===== TEST HARNESS ONLY (test_v8.rbxl; NOT in Place1.rbxl) =====
do
	local controls = Instance.new("ScreenGui"); controls.Name = "V8TestControls"; controls.ResetOnSpawn = false; controls.IgnoreGuiInset = false; controls.DisplayOrder = 60; controls.Parent = playerGui
	local hudGui = rootGui
	local function testBtn(parent, name, text, pos, size, color, fn)
		local b = Instance.new("TextButton"); b.Name = name; b.Position = pos; b.Size = size; b.BackgroundColor3 = color; b.BorderSizePixel = 0; b.Text = ""; b.AutoButtonColor = false; b.Parent = parent
		corner(b, 0.3); stroke(b, P.dark, 2.5)
		local t = addText(b, text, UDim2.new(0, 0, 0, 0), UDim2.new(1, 0, 1, 0), P.text, F_BODY, 8, 12)
		stroke(t, P.dark, 2)
		b.Activated:Connect(fn)
		return b
	end
	local parked = function() return workspace:GetAttribute("V8TestParkedId") or "c16" end
	local testBar = Instance.new("Frame"); testBar.Name = "V8TestBar"; testBar.AnchorPoint = Vector2.new(0, 1); testBar.Position = UDim2.new(0, 18, 1, -16); testBar.Size = UDim2.new(0, 420, 0, 46)
	testBar.BackgroundColor3 = P.panel; testBar.BorderSizePixel = 0; testBar.Parent = controls
	corner(testBar, 0.3); stroke(testBar, P.dark, 3)
	local tl = addText(testBar, "TEST", UDim2.new(0, 8, 0, 4), UDim2.new(0, 78, 1, -8), P.yellow, F_BODY, 10, 13, true); stroke(tl, P.dark, 2)
	testBtn(testBar, "V8TestUpg1", "UPG1", UDim2.new(0, 92, 0, 8), UDim2.new(0, 76, 0, 30), P.blue, function() actionRequest:FireServer("upgrade_income", parked(), 1) end)
	testBtn(testBar, "V8TestUpg5", "UPG5", UDim2.new(0, 172, 0, 8), UDim2.new(0, 76, 0, 30), P.blue, function() actionRequest:FireServer("upgrade_income", parked(), 5) end)
	testBtn(testBar, "V8TestSpeed", "SPEED", UDim2.new(0, 252, 0, 8), UDim2.new(0, 76, 0, 30), P.green, function() actionRequest:FireServer("upgrade_speed", parked(), 1) end)
	testBtn(testBar, "V8TestErr", "ERR", UDim2.new(0, 332, 0, 8), UDim2.new(0, 76, 0, 30), P.red, function() actionRequest:FireServer("launch", "c1") end)

	local viewBar = Instance.new("Frame"); viewBar.Name = "V8ViewBar"; viewBar.AnchorPoint = Vector2.new(0, 1); viewBar.Position = UDim2.new(0, 18, 1, -68); viewBar.Size = UDim2.new(0, 524, 0, 44)
	viewBar.BackgroundColor3 = P.panel; viewBar.BorderSizePixel = 0; viewBar.Parent = controls
	corner(viewBar, 0.3); stroke(viewBar, P.dark, 3)
	local vl = addText(viewBar, "VIEW", UDim2.new(0, 6, 0, 4), UDim2.new(0, 44, 1, -8), P.yellow, F_BODY, 10, 13, true); stroke(vl, P.dark, 2)
	local function resetCamera() local cam = workspace.CurrentCamera; if cam then cam.CameraType = Enum.CameraType.Custom end; hudGui.Enabled = true end
	local function showView(camKey, lookKey)
		local cam = workspace.CurrentCamera
		local camPos = workspace:GetAttribute(camKey); local lookPos = workspace:GetAttribute(lookKey)
		if cam and typeof(camPos) == "Vector3" and typeof(lookPos) == "Vector3" then
			hudGui.Enabled = false
			cam.CameraType = Enum.CameraType.Scriptable
			cam.CFrame = CFrame.lookAt(camPos, lookPos)
		end
	end
	local views = {
		{ label = "UI", color = P.gray, fn = function() resetCamera() end },
		{ label = "LOOP", color = P.yellow, fn = function() showView("TurboLoopCam", "TurboLoopLook") end },
		{ label = "START", color = P.green, fn = function() showView("TurboStartCam", "TurboStartLook") end },
		{ label = "BEND", color = P.blue, fn = function() showView("TurboCornerCam", "TurboCornerLook") end },
		{ label = "STRAIGHT", color = P.red, fn = function() showView("TurboStraightCam", "TurboStraightLook") end },
		{ label = "LOTS", color = P.green, fn = function() showView("TurboLotsCam", "TurboLotsLook") end },
	}
	for i, v in ipairs(views) do
		testBtn(viewBar, "V8View_" .. v.label, v.label, UDim2.new(0, 54 + (i - 1) * 67, 0, 7), UDim2.new(0, 64, 0, 30), v.color, v.fn)
	end
end
