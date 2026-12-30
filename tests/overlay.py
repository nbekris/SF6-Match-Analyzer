"""Check all overlay layouts with recorded Versus summaries and mock draw calls."""
import json
import sys
from pathlib import Path
from lupa.lua54 import LuaRuntime

report = json.loads(Path(sys.argv[1]).read_text(encoding="utf-8-sig"))
lua = LuaRuntime()
lua.execute("""
local font
imgui={load_font=function(_,n) return n end,
       push_font=function(n) assert(not font); font=n end,
       pop_font=function() assert(font); font=nil end}
draw={filled_rect=function() end, filled_quad=function() end,
      text=function(str,x,y) assert(font); capture(str,x,y,font) end}
""")
overlay=lua.execute(Path("reframework/autorun/SF6Analyzer/Overlay.lua").read_text()).new()
cases=0
for match in (report["previousMatches"] or [])+[report["match"]]:
    view=lua.table_from(match,recursive=True)
    view.session=lua.table(totals=view.overall)
    for page in range(len(match["rounds"])+1):
        for detail in range(1,5):
            for scale in (1,1.25,1.5):
                labels={}
                def capture(text,x,y,size):
                    assert 14*scale<=x<544*scale and 28*scale<=y<506*scale
                    labels[text]=(x,y,size)
                lua.globals().capture=capture
                overlay.preview=None
                overlay.page,overlay.view=page,detail
                overlay.paint(overlay,view,scale)
                live_labels=labels.copy()
                labels={}
                overlay.review(overlay,view,match["id"])
                overlay.page=page
                overlay.paint(overlay,overlay.preview,scale)
                assert "SF6 HISTORY" in labels
                assert {k:v for k,v in labels.items() if k not in ("SF6 HISTORY","EXIT")}=={k:v for k,v in live_labels.items() if k not in ("SF6 ANALYZER","HIDE")}
                assert ("Whiffs punished" in labels)==(detail==4)
                assert "OVERALL" in labels and ["Anti-airs","Longest combo","Air-to-airs","Whiffs"][detail-1] in labels
                if page and match["rounds"][page-1].get("perfect"):
                    assert "PERFECT KO" in labels
                if report.get("version")=="0.8.0" and match["id"]==2 and page==3 and detail==2:
                    assert {"10,000","3,484","84 SEC LEFT","9"}<=labels.keys()
                cases+=1
print(cases,"live/history pairs passed")


