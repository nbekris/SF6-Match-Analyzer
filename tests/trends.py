"""Replay the v1.2.0 history with mocked storage and rendering."""
import json
import sys
from pathlib import Path
from lupa.lua54 import LuaRuntime
data=json.loads(Path(sys.argv[1]).read_text(encoding="utf-8-sig"))
lua=LuaRuntime()
lua.globals().matches=lua.table_from([dict(x["match"],archiveId=x["archiveId"]) for x in data["matches"]],recursive=True)
lua.execute("""
package.path="reframework/autorun/?.lua;"..package.path
local stored={["SF6Analyzer-history-a.json"]={sequence=#matches,schema=1,matches=matches}}
json={load_file=function(p) return stored[p] end,dump_file=function(p,t) stored[p]=t; return true end}
local tr=require("SF6Analyzer.Trends").new()
tr.fighter="MARISA"; tr.opponent="KEN"
local v=assert(tr:build(matches))
local d=v.trend
assert(d.previousIds[1]==12 and d.recentIds[3]==17)
assert(d.previous.avgLost==3953 and d.recent.avgLost==1773)
assert(d.changes.avgLost.delta==-2180 and d.changes.avgLost.direction=="improved")
assert(d.changes.whiffs.direction=="declined" and d.changes.perfectRate.delta==33.3)
assert(d.changes.attackRate.delta==6.4 and d.changes.aaRate.lowSample)
assert(tr:export(matches,"1.2.2"):find("Saved"))
tr.size=2
assert(not tr:build(matches) and tr:export(matches,"1.2.2"):find("Need 10"))
assert(stored["SF6Analyzer-trends-v122.json"].trends.size==3)
tr.side=2;tr.fighter="KEN";tr.opponent="MARISA";tr.size=1
assert(tr:build(matches).trend.recent.average==1773)
local reversed={}
for i=17,12,-1 do reversed[#reversed+1]=matches[i] end
local rev=tr:build(reversed)
assert(rev.trend.changes.average.direction=="improved" and tr:build(matches).trend.changes.average.direction=="declined")
local synthetic={}
for i=1,50 do synthetic[i]=matches[17] end
for i,n in ipairs({3,5,10,25}) do
    tr.size=i
    local x=tr:build(synthetic)
    assert(#x.trend.previousIds==n and #x.trend.recentIds==n)
end
local key=nil
reframework={is_key_down=function(_,k) return k==key end}
local labels={}
draw={filled_rect=function() end,filled_quad=function() end,text=function(str,x,y)
 assert(x>=0 and x<1280 and y>=0 and y<720,str)
 labels[str]=true
end}
local ui={}
imgui={load_font=function(_,size) return size end,push_font=function() end,pop_font=function() end,
 text=function(str) ui[#ui+1]=str end, tree_node=function() return true end,tree_pop=function() end,
 button=function(str) return str:find("Compare vs KEN",1,true)~=nil end}
local lifetime=require("SF6Analyzer.Lifetime").new({sequence=#matches,matches=matches})
tr:profile(matches,lifetime,1,"MARISA")
assert(tr.side==1 and tr.fighter=="MARISA" and tr.opponent=="KEN")
assert(ui[1]:find("W W W W W W") and ui[3]:find("2863 avg taken"))
local o=require("SF6Analyzer.Overlay").new()
o.preview=v
for scale=2,4 do
    o.scale=scale
    for _,label in ipairs({"Win rate","Best combo","AA rate","Whiff rate","Coverage"}) do
        labels={};key=nil;o:update(v,{fight=7})
        assert(not o.error,o.error)
        assert(labels["SF6 TRENDS"] and labels["PREVIOUS"] and labels["RECENT"])
        if label=="Win rate" then assert(labels["-2180"] and labels["+33.3 pp"]) end
        local found=false
        for s in pairs(labels) do if s:find(label,1,true) then found=true end end
        assert(found,label)
        key=0x78;o:update(v,{fight=7})
    end
end
log={info=function() end,error=print}
re={on_frame=function(f) frame=f end,on_draw_ui=function() end}
dofile("reframework/autorun/SF6Analyzer.lua")
local function press(k,label)
 key=nil;frame();key=k;labels={};frame()
 if label then assert(labels[label],label) else assert(not next(labels)) end
end
press(0x73,"SF6 TRENDS")
press(0x74,"SF6 CAREER")
press(0x73,"SF6 TRENDS")
press(0x77,nil)
press(0x73,"SF6 TRENDS")
press(0x73,nil)
print("15 trend views, all windows, comparison direction, side filters, form, matchup, export and F4/F5 passed")
""")
