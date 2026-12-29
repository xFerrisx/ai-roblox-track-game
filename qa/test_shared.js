const f=require('fengari');
const fs=require('fs');
const L=f.lauxlib.luaL_newstate();
f.lualib.luaL_openlibs(L);
let code=fs.readFileSync('../v6/new/shared.luau','utf8');
code=code.replace('local Shared = {}','Shared = {}');
const b=f.lauxlib.luaL_loadstring(L, f.to_luastring(code));
console.log('load', b);
if (b===0) {
  const r=f.lua.lua_pcall(L,0,0,0);
  console.log('pcall', r);
  f.lua.lua_getglobal(L, f.to_luastring('Shared'));
  console.log('type', f.lua.lua_type(L,-1));
  // get VERSION
  f.lua.lua_getfield(L,-1,f.to_luastring('VERSION'));
  console.log('VERSION', f.lua.lua_tonumber(L,-1));
}
