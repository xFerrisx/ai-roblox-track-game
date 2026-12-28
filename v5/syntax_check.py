# Syntax check all v5 scripts with luaparser. Also prints a few v5 markers.
import sys, os
BASE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, BASE)
from luaparser import ast

ok = True
for name in ["shared.luau", "client.luau", "server.luau"]:
    path = os.path.join(BASE, "new", name)
    src = open(path, "r", encoding="utf-8").read()
    try:
        ast.parse(src)
        print("OK  ", name, len(src), "bytes", src.count("\n"), "lines")
    except Exception as exc:
        ok = False
        print("FAIL", name, type(exc).__name__, exc)
sys.exit(0 if ok else 1)
