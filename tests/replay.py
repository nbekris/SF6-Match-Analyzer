"""Replay a v0.4 or later export using Lupa from the repository root."""
import json
import sys
from pathlib import Path
from lupa.lua54 import LuaRuntime

report = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8-sig"))
frames = {f["sample"]: f for clip in report["clips"] for f in clip["frames"]}
frames.update({f["sample"]: f for f in report["history"]})
lua = LuaRuntime()
session = lua.execute(Path("reframework/autorun/SF6Analyzer/Session.lua").read_text()).new()
previous = None
for n, f in sorted(frames.items()):
    if previous != n-1 or f.get("segment")==n:
        session.boundary(session)
    session.push(session, lua.table_from({1:f["p1"], 2:f["p2"], "round":f.get("round")}, recursive=True))
    if session.clips[1] and session.clips[len(session.clips)].sample == session.samples:
        print(n, list(session.clips[len(session.clips)].events.values()))
    previous = n
print(len(frames), "unique samples")
for i in (1, 2):
    print(i, dict(session.totals[i]))
