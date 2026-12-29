const fengari = require('fengari');
const fs = require('fs');
const L = fengari.luaL.newstate();
fengari.luaL.openlibs(L);
const code = fs.readFileSync('../v6/new/shared.luau','utf8');
const status = fengari.luaL.loadstring(L, fengari.to_luastring(code));
console.log('load status', status);
if (status === 0) {
  const rc = fengari.lua.pcall(L, 0);
  console.log('pcall rc', rc);
}
// try get Shared global? It's local, not global. So not accessible.
