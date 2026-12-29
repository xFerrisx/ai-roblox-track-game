const f=require('fengari');const fs=require('fs');
const L=f.lauxlib.luaL_newstate();f.lualib.luaL_openlibs(L);
function run(code,label){
  const r=f.lauxlib.luaL_loadstring(L,f.to_luastring(code));
  if(r!==0){ console.log(label,'LOADERR',f.to_jsstring(f.lua.lua_tostring(L,-1))); return false; }
  const p=f.lua.lua_pcall(L,0,0,0);
  if(p!==0){ console.log(label,'PCALLERR',f.to_jsstring(f.lua.lua_tostring(L,-1))); return false; }
  return true;
}
run(fs.readFileSync('shim.lua','utf8'),'shim');
let shared=fs.readFileSync('../v6/new/shared.luau','utf8').replace('local Shared = {}','Shared = {}');
run(shared,'shared');
let server=fs.readFileSync('../v6/new/server.luau','utf8');
server=server.replace('local states = {}','states = {}');
server=server.replace('local function startPlayer(player)','function startPlayer(player)');
run(server,'server');

function getGlobal(name){ f.lua.lua_getglobal(L,f.to_luastring(name)); const v=f.lua.lua_tonumber? null: null; return L; }
// helper to call startPlayer
const player={UserId=123,Name='Tester',Character=null};
f.lua.lua_getglobal(L,f.to_luastring('startPlayer'));
f.lua.lua_pushjsobject? 
// fengari push user data not simple; use lua_pushlightuserdata? Instead call via lua with a global player var.
f.lua.lua_pop(L,1);
// set global player
// Use fengari helper to push JS object? fengari has lua_pushjsobject? Check.
console.log('type pushjsobject', typeof f.lua.lua_pushjsobject);