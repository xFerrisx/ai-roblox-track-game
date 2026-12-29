Color3 = { fromRGB = function(...) return {r=0,g=0,b=0} end, new = function(...) return {r=0,g=0,b=0} end }
local V3mt = {}
V3mt.__add = function(a,b) return setmetatable({X=(a.X or 0)+(b.X or 0),Y=(a.Y or 0)+(b.Y or 0),Z=(a.Z or 0)+(b.Z or 0)}, V3mt) end
V3mt.__sub = function(a,b) return setmetatable({X=(a.X or 0)-(b.X or 0),Y=(a.Y or 0)-(b.Y or 0),Z=(a.Z or 0)-(b.Z or 0)}, V3mt) end
V3mt.__mul = function(a,b) local s=type(b)=='number' and b or 1; return setmetatable({X=(a.X or 0)*s,Y=(a.Y or 0)*s,Z=(a.Z or 0)*s}, V3mt) end
V3mt.__index = function(t,k) if k=='Magnitude' then return math.sqrt((t.X or 0)^2+(t.Y or 0)^2+(t.Z or 0)^2) end; if k=='Unit' then local m=math.sqrt((t.X or 0)^2+(t.Y or 0)^2+(t.Z or 0)^2); if m==0 then return setmetatable({X=0,Y=0,Z=0},V3mt) end; return setmetatable({X=(t.X or 0)/m,Y=(t.Y or 0)/m,Z=(t.Z or 0)/m},V3mt) end; if k=='Dot' then return function(a,b) return (a.X or 0)*(b.X or 0)+(a.Y or 0)*(b.Y or 0)+(a.Z or 0)*(b.Z or 0) end end end
Vector3 = { new = function(x,y,z) return setmetatable({X=x or 0,Y=y or 0,Z=z or 0}, V3mt) end, zero = setmetatable({X=0,Y=0,Z=0}, V3mt) }
local CFmt = { __mul = function(a,b) return {} end }
CFrame = { new = function(...) return setmetatable({},CFmt) end, lookAt = function(...) return setmetatable({},CFmt) end, Angles = function(...) return setmetatable({},CFmt) end }
Instance = { new = function(cls) local o={ClassName=cls,Name=cls,Parent=nil,Children={}}; o.FindFirstChild=function(self,n) return nil end; o.GetChildren=function(self) return {} end; o.GetDescendants=function(self) return {} end; o.SetAttribute=function(self,k,v) end; o.GetAttribute=function(self,k) return nil end; o.OnServerEvent={Connect=function(self,fn) _G.actionHandler=fn end}; o.FireClient=function() end; o.FireAllClients=function() end; o.Destroy=function(self) end; return o end }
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
local _services = {}
game = { GameId = 0, BindToClose = function(self,fn) end, GetService = function(self,name)
  if _services[name] then return _services[name] end
  local svc
  if name=="Players" then svc = { GetPlayers=function() return _G.playersList or {} end, GetPlayerByUserId=function(self,uid) for _,p in ipairs(_G.playersList or {}) do if p.UserId==uid then return p end end return nil end, GetNameFromUserIdAsync=function(self,uid) return "Player"..tostring(uid) end, PlayerAdded={Connect=function() end}, PlayerRemoving={Connect=function() end} }
  elseif name=="ReplicatedStorage" then svc = { WaitForChild = function(self,n) return { _name=n, FindFirstChild=function() return nil end } end, FindFirstChild = function(self,n) return nil end }
  elseif name=="Workspace" then svc = { WaitForChild = function(self,n) return world end }
  elseif name=="ServerStorage" then svc = { WaitForChild = function(self,n) local o={GetChildren=function() return {} end,FindFirstChild=function() return nil end}; return o end }
  elseif name=="MarketplaceService" then svc = { UserOwnsGamePassAsync=function() return false end, PromptGamePassPurchase=function() end, PromptProductPurchase=function() end, PromptGamePassPurchaseFinished={Connect=function() end}, ProcessReceipt=nil }
  elseif name=="DataStoreService" then
    local stores={}
    local function makeStore()
      local data={}
      local store={}
      function store:SetAsync(k,v) data[k]=v end
      function store:GetAsync(k) return data[k] end
      function store:GetSortedAsync(ascending, size)
      print('SHIM_ASCENDING', ascending)
        local entries={}
        for k,v in pairs(data) do table.insert(entries,{key=k,value=v}) end
        table.sort(entries,function(a,b) if ascending then return a.value < b.value else return a.value > b.value end end)
        local limited={}
        for i=1,math.min(size or 25, #entries) do limited[i]=entries[i] end
        local page={ _entries=limited, _i=1 }
        function page:GetCurrentPage() return limited end
        function page:AdvanceToNextPage() return false end
        function page:IsFinished() return true end
        return page
      end
      return store
    end
    svc = { GetOrderedDataStore=function(self,n) if not stores[n] then stores[n]=makeStore() end; return stores[n] end, GetDataStore=function(self,n) if not stores[n] then stores[n]=makeStore() end; return stores[n] end }
  elseif name=="HttpService" then svc = { JSONEncode=function(x) return "{}" end, JSONDecode=function(x) return {} end }
  elseif name=="Debris" then svc = { AddItem=function() end }
  elseif name=="PolicyService" then svc = { GetPolicyInfoForPlayerAsync=function() return { AreAdsAllowed=true } end }
  elseif name=="RunService" then svc = { Heartbeat={Connect=function(self,fn) end} }
  else svc = {} end
  _services[name]=svc
  return svc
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

NumberSequence = { new = function(...) return {} end }
NumberSequenceKeypoint = { new = function(...) return {} end }
ColorSequence = { new = function(...) return {} end }
ColorSequenceKeypoint = { new = function(...) return {} end }

typeof = function(x) if type(x)=='table' and x.ClassName then return x.ClassName end; return type(x) end

NumberRange = { new = function(...) return {} end }

Vector2 = { new = function(x,y) return {X=x or 0,Y=y or 0} end }
