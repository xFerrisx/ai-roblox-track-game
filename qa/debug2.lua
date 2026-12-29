local V3mt = { __index = function(t,k) if k=='Magnitude' then return 42 end end }
local v = setmetatable({X=1}, V3mt)
print("mag", v.Magnitude)
