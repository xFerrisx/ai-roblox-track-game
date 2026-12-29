const f=require('fengari');const fs=require('fs');
const L=f.lauxlib.luaL_newstate();f.lualib.luaL_openlibs(L);
function run(code,label){
  const r=f.lauxlib.luaL_loadstring(L,f.to_luastring(code));
  if(r!==0){ console.log(label,'LOADERR',f.to_jsstring(f.lua.lua_tostring(L,-1))); process.exit(1); }
  const p=f.lua.lua_pcall(L,0,0,0);
  if(p!==0){ console.log(label,'PCALLERR',f.to_jsstring(f.lua.lua_tostring(L,-1))); process.exit(1); }
}
run(fs.readFileSync('shim.lua','utf8'),'shim');
let shared=fs.readFileSync('../v6/new/shared.luau','utf8').replace('local Shared = {}','Shared = {}');
run(shared,'shared');
let server=fs.readFileSync('../v6/new/server.luau','utf8');
server=server.replace('local states = {}','states = {}');
server=server.replace('local tryClaim\r\n','tryClaim = nil\r\n');
server=server.replace('local function startPlayer(player)','function startPlayer(player)');
server=server.replace('local function hasValidGarage(state)','function hasValidGarage(state)');
server=server.replace('local function performRebirth(state)','function performRebirth(state)');
server=server.replace('tryClaim = function(player, lot)','function tryClaim(player, lot)');
server=server.replace('local function todayNumber()','function todayNumber()');
server=server.replace('local function incomeMultOf(state)','function incomeMultOf(state)');
server=server.replace('local function maxCarsFor(state)','function maxCarsFor(state)');
server=server.replace('local function createCarRuntime(state, record, delay)','function createCarRuntime(state, record, delay)');
server=server.replace('local function applyDataToState(state, data)','function applyDataToState(state, data)');
server=server.replace('local function updateLeaderboardEntry(player, state)','function updateLeaderboardEntry(player, state)');
server=server.replace('local label = Instance.new("TextLabel")','label = Instance.new("TextLabel")');
server=server.replace('local function refreshSkyLeaderboard()','function refreshSkyLeaderboard()');
server=server.replace('local moneyStore, rebirthStore\r\n','moneyStore, rebirthStore = nil, nil\r\n');
server=server.replace('local function queueRecall(state, car, forUpgrade)','function queueRecall(state, car, forUpgrade)');
server=server.replace('local function performRebirth(state)','function performRebirth(state)');
run(server,'server');
const probe='print("labelText", label.Text:sub(1,20))';
const pr=f.lauxlib.luaL_loadstring(L,f.to_luastring(probe));
if(pr===0){ f.lua.lua_pcall(L,0,0,0); }
const test=fs.readFileSync('test_flow4.lua','utf8');
const r=f.lauxlib.luaL_loadstring(L,f.to_luastring(test));
if(r!==0){ console.log('TEST LOADERR',f.to_jsstring(f.lua.lua_tostring(L,-1))); process.exit(1); }
const p=f.lua.lua_pcall(L,0,0,0);
if(p!==0){ console.log('TEST PCALLERR',f.to_jsstring(f.lua.lua_tostring(L,-1))); process.exit(1); }
console.log('TEST DONE');
