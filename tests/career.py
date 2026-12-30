"""Run against an exported history. Never modify the source data."""
import sys, json
from pathlib import Path
from lupa.lua54 import LuaRuntime
data=json.loads(Path(sys.argv[1]).read_text(encoding="utf-8-sig"))
matches=[entry["match"] for entry in data["matches"]]
lua=LuaRuntime()
lua.globals().matches=lua.table_from(matches,recursive=True)
lua.execute("""
package.path="reframework/autorun/?.lua;"..package.path
local career=require("SF6Analyzer.Career").new()
local v=career:build(matches)
assert(v.career.count==#matches)
for j,limit in ipairs({50,5,10,25,50}) do
    career.period=j
    local selected=career:build(matches)
    assert(selected.career.count==math.min(limit,#matches))
    local sum=0
    for k=math.max(1,#matches-limit+1),#matches do sum=sum+matches[k].overall[2].lost end
    assert(selected.session.totals[2].lost==sum)
end
career.period=1
local session=require("SF6Analyzer.Career").new(10)
session.period=6
assert(session:build({})==nil)
local recent={}
for k=1,3 do
    local copy={}
    for key,val in pairs(matches[1]) do copy[key]=val end
    copy.archiveId=k+9
    recent[k]=copy
end
assert(session:build(recent).career.count==2)
recent[3].characters={p1={name="TEST"},p2=matches[1].characters.p2}
assert(session:build(recent).career.labels[1]=="P1")

local function fighter(i) return matches[1].characters["p"..i].name end
career.filters={fighter(1),fighter(2)}
local filtered=career:build(matches)
assert(filtered.career.count>=1)
career.filters[1]="Not a fighter"
assert(not career:build(matches))
assert(not career:build({}))
local key=nil
reframework={is_key_down=function(_,k) return key==k end}
imgui={load_font=function(_,size) return size end,push_font=function() end,pop_font=function() end}
local labels={}
draw={filled_rect=function() end,filled_quad=function() end,text=function(label,x,y)
 assert(x>=0 and x<1280 and y>=0 and y<720)
 labels[label]=true
end}
local o=require("SF6Analyzer.Overlay").new()
o.preview=v
o.view=3
for scale=2,4 do
    o.scale=scale
    for i,expected in ipairs({"Win rate","Avg per match","Whiff punish rate","Avg damage taken","Round win rate","Coverage"}) do
        key=nil; labels={}; o:update(v,{fight=7})
        assert(not o.error,o.error)
        assert(labels[expected] and labels["SF6 CAREER"])
        key=i%2==0 and 0x78 or 0x76; o:update(v,{fight=7})
    end
end
key=0x75; o:update(v,{fight=7}); assert(v.career.view==6)
key=0x77; o:update(v,{fight=7}); assert(not o.preview and o.view==3)
stats=v.session.totals
""")
for i in range(2):
    stat=lua.globals().stats[i+1]
    for k in ["dealt","lost","combos","punishes","antiAir","aaChances","whiffs"]:
        assert stat[k]==sum(m["overall"][i][k] for m in matches)
    assert stat.bestCombo==max(m["overall"][i]["bestCombo"] for m in matches)
    assert abs(stat.perfectRate-100*stat.perfect/sum(len(m["rounds"]) for m in matches))<1e-8
    names={m["characters"]["p"+str(i+1)]["name"] for m in matches}
    if len(names)==1 and matches[0]["characters"]["p1"]["name"]!=matches[0]["characters"]["p2"]["name"]:
        assert lua.eval("require('SF6Analyzer.Career').new():build(matches).career.labels")[i+1]==next(iter(names))
    assert stat.wins==sum(m.get("winner")==i+1 for m in matches)
    assert stat.perfect==sum(r.get("perfect",False) and r.get("winner")==i+1 for m in matches for r in m["rounds"])
    print(i+1,stat.wins,stat.dealt,stat.lost,stat.perfect,stat.bestStreak)
print("18 career views, filters, navigation and aggregates passed")
