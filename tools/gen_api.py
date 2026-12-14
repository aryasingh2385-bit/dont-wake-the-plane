#!/usr/bin/env python3
"""Download the Roblox API dump and convert it to build/api/api.luau for the test mock."""
import json, os, urllib.request
URL = "https://raw.githubusercontent.com/MaximumADHD/Roblox-Client-Tracker/roblox/API-Dump.json"
root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
out = os.path.join(root, "build", "api")
os.makedirs(out, exist_ok=True)
src = os.path.join(out, "API-Dump.json")
if not os.path.exists(src):
    urllib.request.urlretrieve(URL, src)
dump = json.load(open(src, encoding="utf-8"))
def tbl(names):
    return "{" + ",".join("[%s]=true" % json.dumps(n) for n in sorted(names)) + "}"
lines = ["return {"]
for c in dump["Classes"]:
    p, f, e = set(), set(), set()
    for m in c.get("Members", []):
        t = m["MemberType"]
        (p if t in ("Property", "Callback") else f if t == "Function" else e if t == "Event" else set()).add(m["Name"])
    lines.append("[%s]={s=%s,p=%s,f=%s,e=%s}," % (json.dumps(c["Name"]), json.dumps(c["Superclass"]), tbl(p), tbl(f), tbl(e)))
lines.append("}")
open(os.path.join(out, "api.luau"), "w", encoding="utf-8").write("\n".join(lines) + "\n")
print("wrote", os.path.join(out, "api.luau"))
