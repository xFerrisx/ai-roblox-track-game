Color3 = { fromRGB = function(...) return {r=0,g=0,b=0} end, new = function(...) return {r=0,g=0,b=0} end }
local V3mt = {}
V3mt.__add = function(a,b) return setmetatable({X=(a.X or 0)+(b.X or 0),Y=(a.Y or 0)+(b.Y or 0),Z=(a.Z or 0)+(b.Z or 0)}, V3mt) end
V3mt.__sub = function(a,b) return setmetatable({X=(a.X or 0)-(b.X or 0),Y=(a.Y or 0)-(b.Y or 0),Z=(a.Z or 0)-(b.Z or 0)}, V3mt) end
V3mt.__mul = function(a,b) local s=type(b)=='number' and b or 1; return setmetatable({X=(a.X or 0)*s,Y=(a.Y or 0)*s,Z=(a.Z or 0)*s}, V3mt) end
V3mt.__index = function(t,k) if k=='Magnitude' then return math.sqrt((t.X or 0)^2+(t.Y or 0)^2+(t.Z or 0)^2) end; if k=='Unit' then local m=math.sqrt((t.X or 0)^2+(t.Y or 0)^2+(t.Z or 0)^2); if m==0 then return setmetatable({X=0,Y=0,Z=0},V3mt) end; return setmetatable({X=(t.X or 0)/m,Y=(t.Y or 0)/m,Z=(t.Z or 0)/m},V3mt) end; if k=='Dot' then return function(a,b) return (a.X or 0)*(b.X or 0)+(a.Y or 0)*(b.Y or 0)+(a.Z or 0)*(b.Z or 0) end end end
Vector3 = { new = function(x,y,z) return setmetatable({X=x or 0,Y=y or 0,Z=z or 0}, V3mt) end, zero = setmetatable({X=0,Y=0,Z=0}, V3mt) }
local CFmt = { __mul = function(a,b) return {} end }
CFrame = { new = function(...) return setmetatable({},CFmt) end, lookAt = function(...) return setmetatable({},CFmt) end, Angles = function(...) return setmetatable({},CFmt) end }
Instance = { new = function(cls) local o={ClassName=cls,Name=cls,Parent=nil,Children={}}; o.FindFirstChild=function(self,n) return nil end; o.GetChildren=function(self) return {} end; o.GetDescendants=function(self) return {} end; o.SetAttribute=function(self,k,v) end; o.GetAttribute=function(self,k) return nil end; o.OnServerEvent={Connect=function(self,fn) _G.actionHandler=fn end}; o.FireClient=function() end; o.FireAllClients=function() end; return o end }
local lotsFolder = { GetChildren = function() return {} end, FindFirstChild = function() return nil end }
local world = { FindFirstChild = function(self,n,recursive) return nil end, GetChildren = function() return {} end }
world.FindFirstChild = function(self,n,recursive) if n=="Lots" then return lotsFolder end; return nil end
world.GetAttribute = function(self,k) return nil end
world.WaitForChild = function(self,n)
  if n=="Lots" then return lotsFolder end
  if n=="Waypoints" then
    local parts={}
    for i=1,4 do
      local p={ClassName="Part",Name="WP"..i,Position=Vector3.new((i-1)*10,0,(i-1)*5)}
      p.IsA=function(self,c) return c=="BasePart" end
      p.GetAttribute=function(self,k) return i end
      table.insert(parts,p)
    end
    return { GetChildren=function() return parts end }
  end
  return lotsFolder
end
game = { GameId = 0, BindToClose = function(self,fn) end, GetService = function(self,name)
  if name=="Players" then return { GetPlayers=function() return {} end, GetPlayerByUserId=function() return nil end, PlayerAdded={Connect=function() end}, PlayerRemoving={Connect=function() end} } end
  if name=="ReplicatedStorage" then return { WaitForChild = function(self,n) return { _name=n, FindFirstChild=function() return nil end } end, FindFirstChild = function(self,n) return nil end } end
  if name=="Workspace" then return { WaitForChild = function(self,n) return world end } end
  if name=="ServerStorage" then return { WaitForChild = function(self,n) local o={GetChildren=function() return {} end,FindFirstChild=function() return nil end}; return o end } end
  if name=="MarketplaceService" then return { UserOwnsGamePassAsync=function() return false end, PromptGamePassPurchase=function() end, PromptProductPurchase=function() end, PromptGamePassPurchaseFinished={Connect=function() end}, ProcessReceipt=nil } end
  if name=="DataStoreService" then return { GetOrderedDataStore=function() return nil end, GetDataStore=function() return nil end } end
  if name=="HttpService" then return { JSONEncode=function(x) return "{}" end, JSONDecode=function(x) return {} end } end
  if name=="Debris" then return { AddItem=function() end } end
  if name=="PolicyService" then return { GetPolicyInfoForPlayerAsync=function() return { AreAdsAllowed=true } end } end
  if name=="RunService" then return { Heartbeat={Connect=function(self,fn) end} } end
  return {}
end }
Players = game:GetService("Players")
ReplicatedStorage = game:GetService("ReplicatedStorage")
Workspace = game:GetService("Workspace")
ServerStorage = game:GetService("ServerStorage")
MarketplaceService = game:GetService("MarketplaceService")
DataStoreService = game:GetService("DataStoreService")
HttpService = game:GetService("HttpService")
Debris = game:GetService("Debris")
PolicyService = game:GetService("PolicyService")
require = function(mod) if type(mod)=="table" then return Shared end; return {} end
task = { spawn = function(f) end, wait = function() end, delay = function() end }
os = os or {}
Enum = setmetatable({}, { __index = function(t,k) local v=setmetatable({},{__index=function() return 0 end}); t[k]=v; return v end })

UDim2 = { new = function(...) return {} end }

math.clamp = function(x,min,max) if x<min then return min end; if x>max then return max end; return x end
