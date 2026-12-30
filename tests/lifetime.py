"""Lifetime migration and retention tests using isolated JSON round trips."""
import json
import sys
from pathlib import Path
from lupa.lua54 import LuaRuntime,lua_type

data=json.loads(Path(sys.argv[1]).read_text(encoding="utf-8-sig"))
matches=[item["match"] for item in data["matches"]]
lua=LuaRuntime()
def convert(t):
    if lua_type(t)!="table":
        return t
    if len(t):
        return [convert(t[i]) for i in range(1,len(t)+1)]
    return {key:convert(v) for key,v in t.items()}
files={}
def write(path,t):
    files[path]=json.dumps(convert(t),allow_nan=False)
    return True
def read(path):
    if path in files:
        return lua.table_from(json.loads(files[path]),recursive=True)

lua.globals().json=lua.table(load_file=read,dump_file=write)
lua.globals().matches=lua.table_from(matches,recursive=True)
lua.execute("""
package.path="reframework/autorun/?.lua;"..package.path
local Lifetime=require("SF6Analyzer.Lifetime")
local History=require("SF6Analyzer.History")
local Career=require("SF6Analyzer.Career")
local h=History.new()
h.matches=matches
h.sequence=#matches
h:save()
local l=Lifetime.new(h)
assert(not l.unsaved and l:get("","").count==#matches)
l=Lifetime.new(History.new())
assert(l:get("","").count==#matches)
local c=Career.new(h.sequence,l)
local v=c:build(matches)
local t=v.session.totals[1]
assert(t.roundRate==100 and t.roundDamage==10000 and t.perfect==12)
assert(t.attackRate==100*t.landed/t.attacks and t.whiffRate==100*t.whiffs/t.attacks)
assert(t.punishedRate==100*t.punished/t.whiffs)
assert(l:get("MANON","").count==11 and l:get("","KEN").count==3)
assert(l:get("MARISA","KEN").count==3 and not l:get("MANON","KEN"))
assert(#l:fighters(1)==2 and #l:fighters(2)==2)
assert(not l:get("","").totals[1].attackRate)
assert(l:get("","").totals[1].dealt==280000 and l:get("","").totals[1].lost==23575)
h:export("sync","1.2.2")
local sync=json.load_file("SF6Analyzer-sync-v122.json")
assert(sync.matches[5].classification=="No draw by marker")
assert(sync.matches[12].sync.zeroTo33==3909)
local function record(m)
    h:record({rounds={m.rounds[1]},phase="Match complete",summary=function() return m end},nil,nil,"1.2.2")
    l:sync(h)
    l:sync(h)
end
for i=1,48 do record(matches[1]) end
assert(#h.matches==50 and l:get("","").count==62)
assert(l:get("MANON","RYU").count==59)
local other={characters={p1={name="KEN"},p2={name="MANON"}},wins={0,2},winner=2,
    overall={{dealt=0,lost=20000},{dealt=20000,lost=0}},rounds={{winner=2,totals={{},{}}},{winner=2,totals={{},{}}}},phase="Match complete"}
record(other)
assert(l:get("","MANON").count==1 and l:get("MANON","").count==59)
assert(l:get("","").totals[1].streak==0 and l:get("","").totals[1].bestStreak==62)
c.filters={"KEN","MANON"}
assert(c:build(h.matches).session.totals[1].avgAA==nil)
h:clear()
json.dump_file("SF6Analyzer-lifetime-a.json",{schema=1})
local restored=History.new()
local recovered=Lifetime.new(restored)
assert(#restored.matches==0 and recovered:get("","").count==63)
assert(json.load_file("SF6Analyzer-lifetime-a.json").last==63)
assert(Career.new(63,recovered):build(restored.matches).career.count==63)
record(matches[1])
assert(Lifetime.new(History.new()):get("","").count==64)
print("Migration, repeated reload, profiles, side changes, 50-match rollover, clear, recovery and next match passed")
""")
