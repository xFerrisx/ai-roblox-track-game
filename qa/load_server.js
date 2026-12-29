const f=require('fengari');const fs=require('fs');
const L=f.lauxlib.luaL_newstate();f.lualib.luaL_openlibs(L);
function run(code,label){
  const r=f.lauxlib.luaL_loadstring(L,f.to_luastring(code));
  console.log(label,'load',r);
  if(r!==0){ console.log(f.to_jsstring(f.lua.lua_tostring(L,-1))); return false; }
  const p=f.lua.lua_pcall(L,0,0,0);
  console.log(label,'pcall',p);
  if(p!==0){ console.log('ERR', f.to_jsstring(f.lua.lua_tostring(L,-1))); return false; }
  return true;
}
run(fs.readFileSync('shim.lua','utf8'),'shim');
let shared=fs.readFileSync('../v6/new/shared.luau','utf8').replace('local Shared = {}','Shared = {}');
run(shared,'shared');
let server=fs.readFileSync('../v6/new/server.luau','utf8');
server=server.replace('local states = {}','states = {}');
server=server.replace('local function startPlayer(player)','function startPlayer(player)');
run(server,'server');
