-- replicate shim V3
local V3mt = { __add = function(a,b) return setmetatable({X=(a.X or 0)+(b.X or 0),Y=(a.Y or 0)+(b.Y or 0),Z=(a.Z or 0)+(b.Z or 0)}, V3mt) end, __sub = function(a,b) return setmetatable({X=(a.X or 0)-(b.X or 0),Y=(a.Y or 0)-(b.Y or 0),Z=(a.Z or 0)-(b.Z or 0)}, V3mt) end, __index = function(t,k) if k=='Magnitude' then return math.sqrt((t.X or 0)^2+(t.Y or 0)^2+(t.Z or 0)^2) end end }
Vector3 = { new = function(x,y,z) return setmetatable({X=x or 0,Y=y or 0,Z=z or 0}, V3mt) end }
local trackPoints = {}
for i=1,4 do trackPoints[i]=Vector3.new((i-1)*10,0,(i-1)*5) end
local TRACK_POINT_COUNT = #trackPoints
local trackSegLengths = {}
for i = 1, TRACK_POINT_COUNT do trackSegLengths[i] = (trackPoints[i % TRACK_POINT_COUNT + 1] - trackPoints[i]).Magnitude end
print("seg1", trackSegLengths[1], type(trackSegLengths[1]))
local TRACK_TOTAL = 0
for i = 1, TRACK_POINT_COUNT do TRACK_TOTAL = TRACK_TOTAL + trackSegLengths[i] end
print("total", TRACK_TOTAL)
