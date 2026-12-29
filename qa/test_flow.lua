local player = { UserId = 123, Name = "Tester", Character = nil, SetAttribute = function(self,k,v) end, GetAttribute = function(self,k) return nil end, IsDescendantOf = function(self,p) return true end, CharacterAdded = { Connect = function(self,fn) end } }
startPlayer(player)
local state = states[player]
assert(state ~= nil, "state missing")
print("NEWPLAYER cash", state.cash, "cars", #state.cars)
-- claim a lot: set playerHasLot manually? startPlayer defaults false; simulate claim by setting
state.playerHasLot = true
state.inLot = true
state.hasGarage = true
hasValidGarage = function(state) return true end
-- For harness, set a fake lot
state.lot = { GetAttribute = function(self,k) return nil end, FindFirstChild = function() return nil end }
state.lotIndex = 1
print("CLAIM OK")
-- buy car (spin)
actionHandler(player, "spin", "", 0)
print("AFTER_SPIN cash", state.cash, "cars", #state.cars)
-- upgrade
if #state.cars > 0 then
  actionHandler(player, "upgrade_income", state.cars[1].id, 1)
  print("UPGRADE cash", state.cash)
end
-- sell
if #state.cars > 1 then
  actionHandler(player, "sell", state.cars[2].id, 0)
  print("SELL cars", #state.cars)
end
-- rebirth not enough cash likely
print("REBIRTH cost", state.rebirthCost or 0)
-- settings volume
actionHandler(player, "set_sfx_volume", "", 0.5)
print("SFX", state.sfxVolume)
print("FLOW OK")
-- Remote abuse tests
local function safe(label, fn)
  local ok, err = pcall(fn)
  print(label, ok and "OK" or ("ERR: "..tostring(err)))
end
safe("nil action", function() actionHandler(player, nil, "", 0) end)
safe("huge count", function() actionHandler(player, "upgrade_income", state.cars[1] and state.cars[1].id or "x", 999999) end)
safe("negative count", function() actionHandler(player, "upgrade_income", state.cars[1] and state.cars[1].id or "x", -5) end)
safe("unknown car", function() actionHandler(player, "sell", "nope", 0) end)
safe("rebirth spam", function() actionHandler(player, "rebirth", "", 0) end)
print("SECURITY TESTS DONE")
