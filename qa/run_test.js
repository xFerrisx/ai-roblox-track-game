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
server=server.replace('local function startPlayer(player)','function startPlayer(player)');
server=server.replace('local function hasValidGarage(state)','function hasValidGarage(state)');
server=server.replace('local function performRebirth(state)','function performRebirth(state)');
run(server,'server');
const test=fs.readFileSync('test_flow.lua','utf8');
const r=f.lauxlib.luaL_loadstring(L,f.to_luastring(test));
if(r!==0){ console.log('TEST LOADERR',f.to_jsstring(f.lua.lua_tostring(L,-1))); process.exit(1); }
const p=f.lua.lua_pcall(L,0,0,0);
if(p!==0){ console.log('TEST PCALLERR',f.to_jsstring(f.lua.lua_tostring(L,-1))); process.exit(1); }
console.log('TEST DONE');