package.path = "reframework/autorun/?.lua;" .. package.path
local battle, draw, lines
sdk = {find_type_definition = function(name) assert(name == "gBattle"); return battle end}
log = {info = print, error = error}
local hid,guiDraw,preHid
re = {on_pre_application_entry=function(_,f) preHid=f end,on_application_entry=function(_,f) hid=f end,on_gui_draw_element=function(f) guiDraw=f end,on_frame = function(f) tick=f end, on_draw_ui = function(f) draw = f end}
imgui = {button=function() return false end, tree_node = function() return true end, tree_pop = function() end,
    separator = function() end, text = function(s) table.insert(lines, s) end}
dofile("reframework/autorun/SF6Analyzer.lua")
local function render()
    lines = {}
    draw()
    return table.concat(lines, "\n")
end
assert(render():find("gBattle unavailable"))
local fields = {}
battle = {get_field = function(_, name) return {get_data = function() return fields[name] end} end}
assert(render():find("Waiting for player slots"))
local slots = {[0] = {vital_new=0, pos={x={v=-6553600}}}}
fields.Player = {mcPlayer=slots}
assert(render():find("Waiting for both"))
slots[1] = setmetatable({vital_new=9000}, {__index=function() error("missing") end})
local s = render()
for _, v in ipairs({"P1   HP: 0", "P2   HP: 9000", "X / Y: -1.000 / --", "Drive (raw): --"}) do
    assert(s:find(v, 1, true), s)
end
fields.Player=nil
assert(not render():find("9000"))
battle.get_field=function() error("transition") end
assert(render():find("Battle read failed"))
print("Reader and panel tests passed")

local session = require("SF6Analyzer.Session").new()
local function push(a,b,h,g,y,r)
    session:push({{hp=a,hit=h,guard=g,y=y},{hp=b},round=r or 0})
end
push(100,100,0,0,0)
push(90,80,4,0,1)
push(90,80,4,0,1)
push(100,100,0,3,0)
session:push(nil)
push(50,50,0,0,0)
for i=1,310 do push(20,20,0,0,0,1) end
local report=session:report()
assert(report.p1.lost==10 and report.p2.lost==20 and report.p1.dealt==20 and report.p2.dealt==10)
assert(report.p1.hits==1 and report.p1.blocks==1 and report.p1.rises==1 and report.p2.hits==0)
assert(#report.history==300 and report.history[1].sample==16 and report.history[300].sample==315)
battle.get_field=function(_,name) return {get_data=function() return fields[name] end} end
fields.Player={mcPlayer=slots}
local function click(label)
    imgui.button=function(name) return name==label end
    return render()
end
click("Start training capture")
tick()
slots[1].vital_new=8400
tick()
assert(click("Pause capture"):find("HP lost: 600"))
slots[1].vital_new=8000
tick()
click("Start training capture")
tick()
json={dump_file=function(_,out) assert(out.p2.lost==600 and #out.history==3); saved=true end}
assert(click("Export current session"):find("Saved") and saved)
assert(click("Reset statistics"):find("Samples: 0"))
assert(click("Export current session"):find("Empty session"))
print("Session, pause, export and reset tests passed")
local Session=require("SF6Analyzer.Session")
local function p(y,hp,hit,guard)
    return {y=y or 0,hp=hp or 1000,hit=hit or 0,guard=guard or 0}
end
for i=1,2 do
    local s=Session.new()
    local function step(a,b) s:push({[i]=a,[3-i]=b,round=1}) end
    for k=1,65 do step(p(),p()) end
    step(p(),p(1))
    step(p(),p(2,900,6))
    step(p(),p(2,900))
    step(p(),p(2,800,5))
    for k=1,500 do step(p(),p()) end
    assert(s.totals[i].antiAir==1 and s.totals[3-i].antiAir==0)
    local clip=s.clips[2]
    assert(#clip.frames==121 and clip.frames[61].sample==67 and clip.frames[121].sample==127)
    step(p(),p(1,900,6))
    step(p(),p(2,900))
    step(p(),p(2,800,6))
    assert(s.totals[i].antiAir==1)
    step(p(),p())
    step(p(1),p(1))
    step(p(2),p(2,900,4))
    assert(s.totals[i].airToAir==1)
    step(p(),p())
    step(p(),p(1))
    step(p(0,950,5),p(2,900,4))
    assert(s.totals[i].trades==1 and s.totals[3-i].trades==1)
    step(p(),p())
    step(p(),p(1))
    step(p(),p(1,900,0,5))
    assert(s.totals[i].antiAir==1)
    local last=s.clips[#s.clips]
    local size=#last.frames
    s:boundary()
    for k=1,300 do step(p(),p()); step(p(),p(1)) end
    assert(#last.frames==size and #s.clips==512)
    local out=s:report()
    assert(#out.markers==512 and out.markers[1].important)
    local prev=0
    for _,span in ipairs(out.clips) do
        for _,f in ipairs(span.frames) do
            assert(f.sample>prev and f.segment==span.segment)
            prev=f.sample
        end
    end
end
print("Bidirectional air interactions and event retention passed")
for i=1,2 do
    local function player(state,hp,stop,combo,y,guard)
        return {state=state,hp=hp or 1000,hit=0,stop=stop or 0,combo=combo or 0,
            y=y or 0,guard=guard or 0}
    end
    local s=Session.new()
    local function step(a,b) s:push({[i]=a,[3-i]=b,round=0}) end
    step(player(0),player(0))
    step(player(29),player(0))
    step(player(0),player(0))
    assert(s.totals[i].whiffs==1 and #s.clips==2)
    step(player(29),player(0))
    step(player(29,nil,6),player(1,nil,6,0,0,10))
    step(player(1),player(1))
    assert(s.totals[i].blocked==1 and s.totals[i].whiffs==1)
    step(player(29),player(15,nil,0,0,1))
    step(player(29,nil,8,1),player(32,900,13,0,1))
    step(player(30,nil,0,1),player(32,900,0,0,1))
    step(player(30,nil,6,2),player(32,800,6,0,1))
    step(player(0),player(0))
    assert(s.totals[i].antiAir==1 and s.totals[i].landed==1)
    for _,duration in ipairs({3,20}) do
        for k=1,duration do step(player(29),player(0)) end
        local victim=player(32,900,10)
        victim.trade=duration==3 and 1 or 0
        victim.counter=1-victim.trade
        step(victim,player(29,nil,10,1))
        step(player(0),player(0))
    end
    local attacker,defender=s.totals[3-i],s.totals[i]
    assert(attacker.punishes==1 and defender.whiffs==2 and defender.punished==1)
    assert(attacker.counterHits==1 and defender.counterTaken==1)
    assert(defender.bestCombo==200 and defender.longest==2 and defender.combos==1)
    assert(defender.antiDamage==200 and attacker.whiffDamage==100)
    step(player(30),player(0))
    step(player(30,nil,6),player(1,nil,6,0,0,10))
    step(player(30),player(29))
    local victim=player(32,850,10)
    victim.trade=1
    step(victim,player(29,nil,10,1))
    assert(attacker.blockPunishes==1 and attacker.blockDamage==150 and attacker.punishFlags==2)
    assert(defender.punishTaken==2 and defender.whiffs==2)
    local out=s:report()
    assert(out["p"..i].punishedPercent==50 and out["p"..i].averageAntiDamage==200)
    assert(#out.clips==1 and #out.markers>1)
end
print("Whiff, block, combo, interruption and punish tests passed")


local Versus=require("SF6Analyzer.Versus")
local v=Versus.new()
local function sample(round,clock,a,b)
    local function fighter(hp) return {hp=hp,maxHp=1000,state=0,y=0,hit=0,guard=0} end
    return {fighter(a),fighter(b),round=round,clock=clock}
end
v:push(nil)
v:push(sample(0,99,1000,1000))
v:push(sample(0,99,1000,1000))
assert(not v.current)
v:push(sample(0,98,1000,1000))
v:push(sample(0,97,900,0))
for k=1,20 do v:push(sample(0,97,900,0)) end
assert(v.wins[1]==1 and v.rounds[1].totals[1].dealt==1000)
v:push(nil)
v:push(sample(1,99,1000,1000))
v:push(sample(1,98,1000,1000))
v:push(sample(1,1,500,900))
v:push(sample(1,0,500,900))
assert(v.wins[2]==1 and v.rounds[2].totals[1].dealt==100)
v:push(sample(2,99,1000,1000))
v:push(sample(2,98,1000,1000))
v:push(sample(2,90,600,0))
assert(v.winner==1 and v.session.totals[1].dealt==2100)
v:push(sample(0,99,1000,1000))
v:push(sample(0,98,1000,1000))
assert(v.id==2 and #v.rounds==1 and v.wins[1]==0 and v.past[1].wins[1]==2)
assert(v.session.totals[1].dealt==0 and v.past[1].overall[1].dealt==2100)
v:push(sample(0,80,0,0))
assert(v.rounds[1].winner==0 and v.wins[1]==0)
v=Versus.new(1)
v:push(sample(0,nil,1000,1000))
local move=sample(0,nil,1000,1000)
move[1].state=29
v:push(move)
v:push(sample(0,nil,1000,0))
assert(v.winner==1 and v.session.totals[1].attacks==1)
click("Pause capture")
click("Switch to offline Versus")
fields.Player.mPlayerType={[0]={mValue=5},[1]={mValue=1}}
fields.Round={RoundNo=0,play_timer=99}
fields.Game={fight_st=3,is_fight_end=false}
slots[0].vital_new=9000
click("Start Versus tracking")
tick()
fields.Game.fight_st=4; fields.Round.play_timer=98
tick()
fields.Game.fight_st=5; slots[1].vital_new=0
tick()
local exported
json.dump_file=function(path,out) exported=out; return true end
click("Export current session")
assert(exported.mode=="versus" and exported.match.wins[1]==1 and exported.signals[1].ended==0)
assert(exported.match.rounds[1].totals[1].dealt==8000)
print("Versus rounds, timeout, rematch, double KO, timer fallback and UI export passed")

local overlay=require("SF6Analyzer.Overlay").new()
local key,painted=nil,{}
reframework={is_key_down=function(_,k) return k==key end}
_G.draw={filled_quad=function() end,filled_rect=function() end,text=function(str) painted[str]=true end}
v=Versus.new(2)
local function phase(f,r,a,b,k)
    local d=sample(r,99,a,b)
    d[1].characterId,d[1].characterName=5,"MANON"
    d[2].characterId,d[2].characterName=1,"RYU"
    d.fight=f
    key=k
    painted={}
    v:push(d)
    overlay:update(v,d)
    assert(not overlay.error,overlay.error)
end
phase(3,0,1000,1000)
phase(4,0,1000,1000)
assert(v.current.start==2)
phase(5,0,1000,0)
phase(6,0,1000,0)
assert(not overlay.visible and v.rounds[1].perfect)
phase(3,1,1000,1000)
phase(4,1,1000,1000)
phase(5,1,0,900)
phase(6,1,0,900)
phase(4,2,1000,1000)
phase(5,2,0,800)
assert(not overlay.visible)
phase(7,2,0,800)
assert(overlay.visible and painted.OVERALL and v.winner==2)
assert(not painted["3 ROUNDS"] and painted.COMPACT and painted.VIEW)
for i=1,12 do phase(7,2,0,800) end
assert(overlay.fill==1 and overlay.entry==1)
phase(7,2,0,800,0x76)
assert(overlay.page==1 and painted["PERFECT KO"] and painted["99 SEC LEFT"] and overlay.fill<1)
phase(7,2,0,800,0x76)
assert(overlay.page==1)
phase(7,2,0,800,0x75)
assert(overlay.page==0)
phase(7,2,0,800,0x77)
assert(not overlay.visible and not next(painted))
phase(7,2,0,800)
phase(7,2,0,800,0x77)
assert(overlay.visible)
phase(7,2,0,800,0x78)
assert(overlay.view==2 and painted["Longest combo"] and painted.OFFENSE and painted.VIEW)
phase(7,2,0,800,0x78)
assert(overlay.view==2)
phase(7,2,0,800)
phase(7,2,0,800,0x78)
assert(overlay.view==3 and painted["Whiff punishes"])
phase(7,2,0,800)
phase(7,2,0,800,0x78)
assert(overlay.view==4 and painted["Whiffs punished"])
phase(7,2,0,800)
phase(7,2,0,800,0x78)
assert(overlay.view==1 and painted.COMPACT and painted.VIEW)
phase(1,0,1000,1000)
assert(not overlay.visible)
phase(4,0,1000,1000)
assert(v.id==2 and v.past[1].winner==2)
print("Results visibility, 1-2 score, held keys, round navigation and rematch passed")



-- Preview can open from saved results without starting a new match.
click("Pause capture")
local cached=v.past[1]
json.load_file=function(path) assert(path=="SF6Analyzer-last-match.json"); return cached end
key=nil
painted={}
click("Preview Overlay")
tick()
assert(painted["SF6 PREVIEW"] and painted["RYU WINS"])
key=0x76
tick()
assert(painted["PERFECT KO"])
key=0x77
painted={}
tick()
assert(not next(painted))
key=nil
click("Export current session")
assert(exported.match.characters.p1.name=="MANON" and exported.match.characters.p2.id==1)
assert(exported.match.wins[1]==1 and exported.match.rounds[1].totals[1].dealt==8000)
print("Paused preview, saved round, F8 and capture isolation passed")
local reader=require("SF6Analyzer.BattleReader")
local function pair(left,right)
    fields.Player.mPlayerType={[0]=left,[1]=right}
    local snap=assert(reader.snapshot())
    snap.fight=4
    snap[1].hp,snap[2].hp=9000,9000
    return snap
end
local function check(left,right,a,b)
    local snap=pair(left,right)
    assert(snap[1].characterName==a and snap[2].characterName==b)
end
check({mValue=5},{mValue=1},"MANON","RYU")
check(9,10,"CAMMY","KEN")
check(6,4,"ZANGIEF","CHUN-LI")
check(999,nil,nil,nil)
local auto=Versus.new(1)
auto:push(pair(nil,1))
auto:push(pair(1,1))
local names=overlay:labels(auto)
assert(names[1]=="RYU P1" and names[2]=="RYU P2")
local ko=pair(1,1)
ko.fight=5
ko[2].hp=0
auto:push(ko)
auto:push(pair(9,10))
assert(overlay:labels(auto)[1]=="CAMMY" and overlay:labels(auto)[2]=="KEN")
assert(overlay:labels(auto.past[1])[1]=="RYU P1")
assert(overlay:labels({})[1]=="P1")
overlay.manual=true
overlay.names={"Custom",""}
assert(overlay:labels(auto)[1]=="CUSTOM" and overlay:labels(auto)[2]=="KEN")
assert(auto.characters.p1.name=="CAMMY")
print("ID formats, unknowns, late reads, mirror, rematch history and overrides passed")

local Monitor=require("SF6Analyzer.Monitor")
local stored={}
json={load_file=function(file) return stored[file] end,dump_file=function(file,out) stored[file]=out end}
local monitor=Monitor.new()
local function gui(name)
    monitor:observe({call=function() return {call=function() return name end} end})
end
local function gate(n,key) return monitor:update({fight=n},1,key) end
assert(not gate(5))
gui("GUI_Victory")
assert(not gate(7))
gui("ResultMenu_1P")
assert(not gate(7))
assert(not gate(7) and not gate(7))
assert(not gate(7,true) and monitor.run.marker)
assert(not gate(1))
monitor:bind("GUI_Choices")
assert(Monitor.new().binding=="GUI_Choices")
assert(not gate(7))
gui("GUI_Choices")
assert(gate(7) and not gate(4))
for _,a in ipairs({5,5,9,999}) do
    local d=pair(a,1)
    for k=1,4 do monitor:characters(d) end
end
assert(#monitor.history==3 and monitor.history[3].id1==999)
assert(#Monitor.new().history==3)
for i=1,2 do
    local t=Session.new()
    local function step(y,hp,hit,guard,enemyHp,enemyHit)
        local air=p(y,enemyHp,enemyHit)
        air.state=y>0 and 29 or 0
        t:push({[i]=p(0,hp,hit,guard),[3-i]=air})
    end
    step(0); step(1); step(1,900,6); step(1,800,5); step(0)
    step(1); step(1,nil,nil,6); step(0)
    step(1); step(1,nil,nil,nil,900,6); step(0)
    step(1); step(0)
    local totals=t.totals[i]
    assert(totals.aaChances==3 and totals.jumpBlocks==1 and totals.jumpHits==1 and totals.antiAir==1)
    assert(math.floor(t:report()["p"..i].aaPercent)==33)
end
print("Menu gating, manual marker, binding, saved character history and AA rates passed")

-- Simulate both persistent menu containers during a victory and the actual
-- child appearing at different times. No delay is supplied to the monitor.
local function simulate(delay,slot)
    local m=Monitor.new()
    m.binding=nil
    m.normal=400 -- Isolate native control detection before the fallback deadline.
    local shown=false
    local control={get_Name=function() return "RematchButton" end,get_Visible=function() return shown end}
    local root={get_Name=function() return "Main" end,get_Visible=function() return true end,get_Child=function() return control end}
    local element={call=function() return {call=function() return "ResultMenu_"..slot.."P" end} end,
        get_View=function() return {get_Control=function() return root end} end}
    local function frame(phase,press)
        m:observe(element)
        return m:update({fight=phase},1,press)
    end
    assert(not frame(5))
    assert(not frame(5))
    for i=1,delay do assert(not frame(7)) end
    shown=true
    assert(frame(7) and m.run.firstAuto==m.tick)
    assert(frame(7,true))
    assert(frame(7,true))
    assert(#m.markers==2 and #m.run.markers==2 and m.run.firstSource:find("RematchButton"))
    shown=false
    frame(7)
    assert(not frame(7))
    assert(not frame(1))
    assert(m.runs[1].finished==m.tick)
end
simulate(331,1)
simulate(0,2)
local m=Monitor.new()
assert(not m:update({fight=5},2,true))
assert(not m:update({fight=7},2,false))
assert(m.run.markers[1].sinceResults==-1 and not m.run.firstAuto)
m:update({fight=7},2,true)
assert(#m.run.markers==2 and m.run.markers[2].sinceResults==1)
assert(not m:update({fight=1},2,false))
assert(not m:update(nil,2,true) and #m.markers==3)
print("Normal and skipped outro, early and repeated F10, and native menu dismissal passed")
fields.Game.fight_st=5
click("Start Versus tracking")
key=0x79
tick(); tick()
key=nil
fields.Game.fight_st=7
tick()
key=0x79
tick(); tick()
click("Export current session")
local diag=stored["SF6Analyzer-v122.json"].menuDiagnostics
assert(#diag.markers==2 and diag.markers[1].phase==5 and diag.markers[2].phase==7)
print("F10 key edges and exported markers passed")

assert(painted["MENU TIMING RECORDED"])
key=nil; tick()
key=0x7a; hid(); hid(); key=nil; hid()
tick()
key=0x7b; tick(); tick()
assert(painted["SNAPSHOT RECORDED"])
key=nil; tick()
click("Record menu timing"); tick()
click("Export current session")
diag=stored["SF6Analyzer-v122.json"].menuDiagnostics
assert(#diag.markers==5 and diag.markers[3].source=="F11" and diag.markers[3].channel=="UpdateHID")
assert(diag.markers[4].kind=="snapshot" and diag.markers[5].source=="Button")
local probe=Monitor.new()
local segment="outro"
local ready=false
local guiObj={call=function() return {call=function() return "ResultMenu_1P" end} end,
    get_Enabled=function() return true end,get_Ready=function() return ready end,
    get_Segment=function() return segment end,get_PlaySpeed=function() return 1 end,
    get_AssetPath=function() return "menu" end,
    get_MouseFocusControl=function() if ready then return {get_Name=function() return "Choices" end} end end}
probe:update({fight=5},1)
probe:observe(guiObj)
assert(not probe:update({fight=7},1))
assert(not probe:update({fight=7},1,{{source="F11"}}))
segment="result"; ready=true
probe:observe(guiObj)
assert(not probe:update({fight=7},1))
local mark=probe.markers[1]
assert(mark.atPress.p1.values.Ready==false and mark.atPress.p1.values.Segment=="outro")
assert(#mark.window==2 and mark.window[2].values.MouseFocusControl=="Choices")
assert(probe.run.schema.ResultMenu_1P.asset=="menu")
assert(not probe.run.firstAuto)
print("F11 short press, F12, button, toast, property timeline and isolated calibration passed")

-- v096 exported KO, results, Segment 34, and F10 sample numbers.
local function replayMenu(start,results,edge,marker,delay)
    stored["SF6Analyzer-menu.json"]=nil
    local m=Monitor.new()
    m.delay=delay
    m:saveSettings()
    m=Monitor.new()
    assert(m.delay==delay)
    m.tick=start-1
    for n=start,marker do
        segment=n<edge and 33 or 34
        m:observe(guiObj)
        local shown=m:update({fight=n<results and 5 or 7},1,n==marker)
        assert(shown==(n>=edge+delay),n)
    end
    assert(m.run.firstAuto==edge+delay and m.run.first34==edge)
    assert(m.markers[1].sinceAuto==marker-edge-delay)
    segment=33
    m:observe(guiObj)
    assert(not m:update({fight=7},1))
    assert(not m:update({fight=4},2))
    segment=34
    m:update({fight=7},2)
    m:observe(guiObj)
    assert(not m:update({fight=7},2))
end
for _,delay in ipairs({0,12}) do
    replayMenu(3849,4020,4325,4356,delay)
    replayMenu(7579,7827,7835,7924,delay)
end
local interrupted=Monitor.new()
interrupted:update({fight=5},1)
for i=1,20 do
    segment=(i>=2 and i<=6) and 34 or 33
    interrupted:observe(guiObj)
    assert(not interrupted:update({fight=7},1))
end
assert(not interrupted.run.firstAuto)
print("v096 normal and skipped Segment 34 timing, delay persistence, exit, stale and cancelled menus passed")

local oldSdk=sdk
local mask=0
sdk={get_native_singleton=function() return {} end,find_type_definition=function() return {} end,
    call_native_func=function(_,_,method)
        assert(method=="get_MergedDevice")
        return {call=function(_,name) assert(name=="get_Button"); return mask end}
    end}
local function hybrid(initial,press,edge,expected,source)
    stored["SF6Analyzer-menu.json"]=nil
    local m=Monitor.new()
    segment=initial
    mask=0
    m:update({fight=4},1)
    m:observe(guiObj)
    m:pollStart("frame")
    m:update({fight=5},1)
    for offset=-5,360 do
        mask=press and offset>=press and 0x8000 or 0
        if offset==edge then segment=34 end
        m:observe(guiObj)
        m:pollStart("UpdateHID")
        m:pollStart("frame")
        local shown=m:update({fight=offset<0 and 5 or 7},1)
        assert(shown==(offset>=expected),offset)
    end
    local run=m.run
    assert(run.firstSource==source and run.firstAuto-run.results==expected)
    assert(run.preKO.segment==initial)
    if press then assert(run.startPress-run.results==press) end
    segment=33
    m:observe(guiObj)
    assert(not m:update({fight=7},1))
end
hybrid(34,nil,nil,306,"Normal outro fallback")
hybrid(34,-2,nil,32,"Start fallback")
hybrid(34,25,nil,30,"Start fallback")
hybrid(34,0,nil,5,"Start fallback")
hybrid(34,40,nil,45,"Start fallback")
hybrid(33,-2,32,32,"ResultMenu_1P Segment 33 -> 34")
hybrid(33,nil,305,305,"ResultMenu_1P Segment 33 -> 34")
local stale=Monitor.new()
segment=34
for i=1,400 do
    stale:observe(guiObj)
    assert(not stale:update({fight=7},1))
end
sdk=oldSdk
print("Hybrid persistent 34, held Start, early and late skip, native priority, exit and stale results passed")

local function fallbackTest(mode,press,native,expected)
    local m=Monitor.new()
    m.nextTest=mode
    m:update({fight=5},1)
    m:update({fight=6},1)
    assert(m.nextTest==mode)
    m:update({fight=5},1)
    for n=-1,345 do
        segment=n<native and 33 or 34
        if press and n==-1 then m.startInput="UpdateHID" end
        m:observe(guiObj)
        assert(m:update({fight=n<0 and 5 or 7},1)==(n>=expected))
    end
    assert(m.run.autoMinusNative==expected-native and not m.nextTest)
    assert(m.run.testMode==mode and m.run.firstSource:find("Test:"))
    if mode=="Start" and not press then assert(m.run.testTimeout) end
    m:update({fight=4},2)
    m:update({fight=5},2)
    m:update({fight=7},2)
    assert(not m.run.testMode)
end
fallbackTest("Normal",false,306,306)
fallbackTest("Start",true,35,32)
fallbackTest("Start",false,35,306)
print("One-shot normal, Start, timeout, and native reference timing passed")
local kbDown=false
sdk.get_native_singleton=function(name) if name=="via.hid.Keyboard" then return {} end end
local findOld=sdk.find_type_definition
sdk.find_type_definition=function(name) if name=="via.hid.Keyboard" then return {} end return findOld(name) end
sdk.call_native_func=function(_,_,name)
    assert(name=="get_Device")
    return {call=function(_,method,vk) assert(method=="isDown" and vk==0x79); return kbDown end}
end
tick(); tick(); key=0x79; preHid(); key=nil; for i=1,10 do tick() end
kbDown=true; hid(); tick(); tick(); tick()
kbDown=false; hid(); for i=1,10 do tick() end
key=0x79; kbDown=true; preHid(); hid(); tick(); tick()
key=nil; kbDown=false; hid()
for i=1,4 do tick() end
kbDown=true; hid(); tick()
click("Export current session")
diag=stored["SF6Analyzer-v122.json"].menuDiagnostics
assert(diag.keyboard.duplicates>=1)
assert(#diag.markers==8 and diag.markers[6].channel=="Before UpdateHID" and diag.markers[7].channel=="Keyboard/UpdateHID")
print("Short F10, native keyboard fallback, dual-source held key passed")

stored={}
local History=require("SF6Analyzer.History")
stored["SF6Analyzer-last-match.json"]=cached
local h=History.new()
assert(h.sequence==1 and h.matches[1]==cached)
local replay={phase="Match complete",summary=function() return cached end}
for n=2,55 do
    replay.rounds={n}
    h:record(replay)
    h:record(replay)
    assert(not h.unsaved and h.sequence==n)
end
local restored=History.new()
assert(restored.sequence==55 and #restored.matches==50)
local paths={"SF6Analyzer-history-a.json","SF6Analyzer-history-b.json"}
stored[paths[restored.slot]]={schema=1,sequence=55,matches={{}}}
local recovered=History.new()
assert(recovered.sequence==54 and #recovered.matches==50)
local write=json.dump_file
json.dump_file=function() return false end
replay.rounds={56}
recovered:record(replay)
assert(recovered.unsaved and History.new().sequence==54)
json.dump_file=write
recovered:save()
assert(not recovered.unsaved and History.new().sequence==55)
key=nil
overlay:review(recovered.matches[1],6)
overlay:update(overlay.preview,{fight=7})
assert(not overlay.error and painted["SF6 HISTORY"] and painted["MATCH 06"])
key=0x77
overlay:update(overlay.preview,{fight=7})
assert(not overlay.preview)
print("History import, 50 match limit, duplicate prevention, reload, recovery, retry, review and exit passed")

-- Simulate v1.0.0 files, then add one completed match and late diagnostics.
stored={[paths[1]]={schema=1,sequence=3,matches={cached,cached,cached}}}
local persisted=History.new()
local run={start=100,results=150,markers={},startPress=138,startChannel="UpdateHID",skipTiming="before results"}
replay.rounds={57}
persisted:record(replay,run,os.time()-65,"1.1.1")
persisted:sync()
local gen=persisted.generation
persisted:sync()
assert(persisted.generation==gen and History.new().sequence==4)
run.startEvents={{tick=138,phase=5,channel="UpdateHID",selected=true},{tick=165,phase=7,scheduled=true}}
run.guiState="missing"
run.segments={{tick=136,state=33},{tick=156,state="missing"}}
run.deadlineReached=182
run.firstDraw=182; run.firstAuto=182; run.drawSource="Start fallback"
persisted:sync()
run.first34=185
persisted:sync()
run.markers[1]={tick=200,source="F10",channel="frame",kind="menu",sinceAuto=18}
persisted:sync()
local after=History.new()
local recent=after.matches[4]
assert(recent.sync.startEvents[2].sinceResults==15 and recent.sync.segments[2].state=="missing")
assert(recent.sync.deadlineReached==182)
assert(recent.sync.drawMinusNative==-3 and recent.sync.estimatedOffsetMs==-50)
assert(recent.sync.markers[1].source=="F10" and recent.sync.startPress==138)
assert(recent.durationSeconds>=65 and recent.completedAt and not after.matches[3].sync)
assert(after:export("sync","1.0.1"):find("Saved"))
local output=stored["SF6Analyzer-sync-v122.json"]
assert(output.withDiagnostics==1 and #output.matches==4 and output.matches[4].sync and not output.matches[4].match)
after:export("history","1.0.1")
after:export("match","1.0.1",4)
assert(stored["SF6Analyzer-history-v122.json"].matches[4].match.rounds)
assert(#stored["SF6Analyzer-match-4-v122.json"].matches==1)
local btn=imgui.button
local menu={}
imgui.button=function(label) menu[label]=true; return label=="Clear saved history" end
after:panel(overlay,"1.0.1")
assert(after.confirm and #after.matches==4)
imgui.button=function(label) return label=="Confirm clear all" end
after:panel(overlay,"1.0.1")
assert(#History.new().matches==0 and stored["SF6Analyzer-history-v122.json"].matches[4].match)
imgui.button=btn
print("Legacy archive upgrade, late marker, timing, duration, exports and confirmed clear passed")

-- Match #5 timing with two additional simulated Start presses, never a native edge.
local function replayMissing(state,skip,complete)
    local mon=Monitor.new()
    mon.tick=7340
    local due=skip and 7549 or 7831
    for n=7341,due+25 do
        if skip and (n==7470 or n==7488 or n==7530) then mon.startInput="UpdateHID" end
        segment=state
        if state then mon:observe(guiObj) end
        local visible=mon:update({fight=n<7525 and 5 or 7},2,n==7562,complete)
        assert(visible==(complete and n>=due),n)
    end
    local r=mon.run
    assert(r.deadlineReached==due)
    if complete then
        assert(r.firstAuto==due and r.fallbackState==(state or "missing") and r.visible)
        assert(not r.first34)
    else assert(not r.firstAuto and r.blocked=="Match incomplete") end
    if skip then assert(#r.startEvents==3 and r.startPress==7470 and r.startEvents[3].scheduled) end
    assert(not mon:update({fight=4},3))
end
replayMissing(33,true,true)
replayMissing(nil,true,true)
replayMissing(33,false,true)
replayMissing(nil,false,true)
replayMissing(33,true,false)
print("Match 5 replay, repeated Start, missing/unchanged GUI, normal timer and incomplete match guard passed")

local function repeatTest(presses,due,repeated)
    local m=Monitor.new()
    m.binding=nil
    m.delay=0
    if repeated then m.repeated=repeated end
    m.tick=9499
    segment=33
    for n=9500,9730 do
        if presses[n] then m.startInput="UpdateHID" end
        m:observe(guiObj)
        local visible=m:update({fight=n<9679 and 5 or 7},3,n==9718,true)
        assert(visible==(n>=due),n)
    end
    assert(m.run.firstDraw==nil and m.run.firstAuto==due and m.run.skipDue==due)
    return m.run
end
local nine=repeatTest({[9609]=true,[9623]=true,[9633]=true,[9644]=true,[9655]=true,
    [9666]=true,[9676]=true,[9687]=true,[9698]=true},9703)
assert(#nine.startEvents==9 and nine.singleDue==9711 and nine.markers[1].sinceAuto==15)
repeatTest({[9609]=true},9711)
repeatTest({[9609]=true,[9706]=true},9706)
repeatTest({[9609]=true,[9623]=true},9711,45)
repeatTest({[9699]=true,[9701]=true},9704)
assert(recent.analyzerVersion=="1.1.1" and recent.sync.markers[1].relativeToDraw=="after")
assert(output.activation.successPercent==100 and output.activation.eligible==1)
print("Nine Start replay, single press, late repeat, custom timing and marker classification passed")
