local Combat=require("SF6Analyzer.Combat")
-- Keep compact match summaries only. Alternate generations to survive a bad write.
local History={}
History.__index=History
local paths={"SF6Analyzer-history-a.json","SF6Analyzer-history-b.json"}
local limit=50
local function read(path)
    local ok,value=pcall(function() return json.load_file(path) end)
    if ok then return value end
end
local function pair(v)
    return type(v)=="table" and type(v[1])=="table" and type(v[2])=="table"
end
local function valid(m)
    if type(m)~="table" or m.phase~="Match complete" or not pair(m.overall)
        or type(m.rounds)~="table" or #m.rounds==0 or type(m.wins)~="table"
        or type(m.wins[1])~="number" or type(m.wins[2])~="number" then return false end
    for _,r in ipairs(m.rounds) do
        if type(r)~="table" or not pair(r.totals) then return false end
    end
    if m.characters then
        if type(m.characters)~="table" then return false end
        for _,p in ipairs({"p1","p2"}) do
            local f=m.characters[p]
            if f and (type(f)~="table" or (f.name and type(f.name)~="string")) then return false end
        end
    end
    return true
end
local function usable(data)
    if type(data)~="table" or data.schema~=1 or type(data.matches)~="table"
        or (#data.matches==0 and data.cleared~=true) or #data.matches>limit or type(data.sequence)~="number"
        or data.sequence<#data.matches or data.sequence%1~=0 then return false end
    for _,m in ipairs(data.matches) do if not valid(m) then return false end end
    return true
end
function History.new()
    local h=setmetatable({matches={},sequence=0,slot=2,generation=0,filter="",result=0},History)
    for i,path in ipairs(paths) do
        local data=read(path)
        if type(data)=="table" and data.cleared==true and data.matches==nil then data.matches={} end
        if usable(data) and (tonumber(data.generation) or data.sequence)>h.generation then
            h.generation=tonumber(data.generation) or data.sequence
            h.sequence,h.matches,h.slot=data.sequence,data.matches,i
        end
    end
    if h.generation==0 then
        local m=read("SF6Analyzer-last-match.json")
        if valid(m) then h.matches[1]=m; h.sequence=1 end
    end
    for i,m in ipairs(h.matches) do m.archiveId=m.archiveId or h.sequence-#h.matches+i end
    return h
end
function History:save()
    local slot=3-self.slot
    local generation=self.generation+1
    local ok,result=pcall(json.dump_file,paths[slot],{schema=1,sequence=self.sequence,
        generation=generation,cleared=#self.matches==0,matches=self.matches})
    local data=ok and result~=false and read(paths[slot])
    if type(data)=="table" and data.cleared==true and data.matches==nil then data.matches={} end
    self.unsaved=not (usable(data) and data.sequence==self.sequence and data.generation==generation)
    if not self.unsaved then self.slot=slot; self.generation=generation end
end
function History:record(v,run,started,version)
    if self.last==v.rounds or v.phase~="Match complete" or #v.rounds==0 then return end
    local m={}
    for k,value in pairs(v:summary()) do m[k]=value end
    if not valid(m) then return end
    self.last=v.rounds
    self.sequence=self.sequence+1
    m.archiveId=self.sequence
    m.analyzerVersion=version
    local ok,date=pcall(function() return os.date("%Y-%m-%d %H:%M:%S") end)
    if ok then m.completedAt=date end
    local first,last=m.rounds[1],m.rounds[#m.rounds]
    if started and os and os.time then
        m.durationSeconds=math.max(0,os.time()-started)
    elseif first.start and last.finish then
        m.durationSeconds=math.floor((last.finish-first.start)/60+0.5)
        m.estimated=true
    end
    self.tracked=run
    self.signature=nil
    local list={}
    for i=math.max(1,#self.matches-limit+2),#self.matches do list[#list+1]=self.matches[i] end
    list[#list+1]=m
    self.matches=list
    if not run then self:save() end
end
local function classify(d)
    if not d then return "Unavailable" end
    if d.firstDraw then
        if d.drawSource=="manual" then return "Manual" end
        if d.drawSource and d.drawSource:find("fallback",1,true) then return "Fallback" end
        if d.first34 and d.drawSource=="ResultMenu_1P Segment 33 -> 34" then return "Native" end
        return "GUI control"
    end
    if d.drawBlocked=="Overlay disabled" or d.drawBlocked=="Review open" then return "Suppressed" end
    if d.finished then return "Failed" end
    local due=d.skipDue or d.normalDue
    for _,mark in ipairs(d.markers or {}) do
        if due and mark.kind=="menu" and mark.tick and mark.tick>due+(d.delaySamples or 0) then
            return "No draw by marker"
        end
    end
    return "Incomplete"
end
local function annotate(d)
    if not d then return end
    d.classification=classify(d)
    local previous
    for _,sample in ipairs(d.segments or {}) do
        if previous==0 and sample.state==33 then d.zeroTo33=sample.tick; break end
        previous=sample.state
    end
    d.nativeComparable=d.first34~=nil and d.firstDraw~=nil
    for _,mark in ipairs(d.markers or {}) do
        if d.firstDraw then
            mark.sinceDraw=mark.tick-d.firstDraw
            mark.relativeToDraw=mark.sinceDraw<0 and "before" or mark.sinceDraw>0 and "after" or "same sample"
        else mark.relativeToDraw="no draw" end
    end
end
-- Keep the exact run attached to its match. Persist transitions, never frame-by-frame.
function History:sync()
    local r=self.tracked
    if not r then return end
    local signature=table.concat({r.first34 or 0,r.firstAuto or 0,r.firstDraw or 0,r.startPress or 0,
        r.finished or 0,r.deadlineReached or 0,r.dismissed or 0,r.blocked or "",r.drawBlocked or "",
        r.duplicates or 0,#(r.startEvents or {}),r.guiState or "",#r.markers,r.markers[#r.markers] and r.markers[#r.markers].tick or 0},",")
    if signature==self.signature then return end
    self.signature=signature
    local d={markers={},startEvents={},segments={}}
    for i,event in ipairs(r.startEvents or {}) do
        d.startEvents[i]={tick=event.tick,sinceResults=event.tick-r.results,
            channel=event.channel,phase=event.phase,segment=event.segment,selected=event.selected,
            scheduled=event.scheduled,afterTrigger=event.afterTrigger}
    end
    for i,item in ipairs(r.segments or {}) do d.segments[i]=item end
    for _,k in ipairs({"start","results","first34","firstAuto","firstSource","firstDraw","drawSource",
        "startPress","startChannel","skipTiming","normalDue","skipDue","testMode","testTimeout",
        "autoMinusNative","delaySamples","earlySamples","lateSamples","finished","autoClockMs",
        "repeatedSamples","repeatDetected","singleDue","fallbackState","deadlineReached","blocked","drawBlocked","dismissed","duplicates","guiState"}) do
        d[k]=r[k]
    end
    if r.firstDraw and r.first34 then
        d.drawMinusNative=r.firstDraw-r.first34
        d.estimatedOffsetMs=d.drawMinusNative*1000/60
    end
    for i,mark in ipairs(r.markers) do
        d.markers[i]={tick=mark.tick,kind=mark.kind,source=mark.source,channel=mark.channel,
            sinceResults=mark.sinceResults,sinceAuto=mark.sinceAuto,sinceSegment34=mark.sinceSegment34}
    end
    annotate(d)
    self.matches[#self.matches].sync=d
    self:save()
    if r.finished then self.tracked=nil end
end

function History:export(kind,version,index)
    if #self.matches==0 then return "No saved matches to export" end
    local report={version=version,kind=kind,matches={}}
    local name="SF6Analyzer-"..kind.."-v122.json"
    local summary={automatic=0,failed=0,missedByMarker=0,nativeComparable=0,eligible=0,byTrigger={}}
    report.activation=summary
    local count=0
    for i,m in ipairs(self.matches) do
        if not index or index==i then
            local id=m.archiveId or self.sequence-#self.matches+i
            annotate(m.sync)
            local kindName=classify(m.sync)
            local bucket=summary.byTrigger
            bucket[kindName]=(bucket[kindName] or 0)+1
            if m.sync and not m.sync.testMode then
                if m.sync.nativeComparable then summary.nativeComparable=summary.nativeComparable+1 end
                if kindName=="No draw by marker" then summary.missedByMarker=summary.missedByMarker+1 end
                if kindName=="Native" or kindName=="Fallback" or kindName=="GUI control" then
                    summary.automatic=summary.automatic+1
                elseif kindName=="Failed" then summary.failed=summary.failed+1 end
            end
            local item={archiveId=id,analyzerVersion=m.analyzerVersion,classification=kindName,completedAt=m.completedAt,durationSeconds=m.durationSeconds,
                estimated=m.estimated,characters=m.characters,wins=m.wins,winner=m.winner,sync=m.sync}
            if m.sync then count=count+1 end
            if kind~="sync" then item.match=m; item.combat=Combat.pair(m.overall) end
            if index then name="SF6Analyzer-match-"..id.."-v122.json" end
            table.insert(report.matches,item)
        end
    end
    if kind=="sync" and count==0 then return "No saved timing data yet. Complete a new Versus match." end
    summary.eligible=summary.automatic+summary.failed+summary.missedByMarker
    if summary.eligible>0 then summary.successPercent=100*summary.automatic/summary.eligible end
    report.withDiagnostics=count
    local ok,result=pcall(json.dump_file,name,report)
    return ok and result~=false and "Saved reframework/data/"..name or "Could not save "..name
end

function History:clear()
    self.matches={}
    self.tracked=nil
    self.confirm=nil
    self:save()
    if not self.unsaved then self:save() end
    local ok,result=pcall(json.dump_file,"SF6Analyzer-last-match.json",{cleared=true})
    if self.unsaved or not ok or result==false then self.note="Could not clear all saved copies"
    else self.note="Saved history cleared" end
end

function History:panel(overlay,version,protect)
    if self.unsaved then
        imgui.text("Match history has unsaved changes")
        if imgui.button("Retry history save") then self:save() end
    end
    if not imgui.tree_node("Match history") then self.confirm=nil; return end
    imgui.text("Latest 50 offline Versus matches. F8 closes review.")
    if imgui.input_text then
        local changed,text=imgui.input_text("Character (either side)",self.filter)
        if changed then self.filter=text end
    end
    local choices={"All results","P1 wins","P2 wins","Unscored"}
    if imgui.button("Filter: "..choices[self.result+1]) then self.result=(self.result+1)%4 end
    local shown=0
    for i=#self.matches,1,-1 do
        local m=self.matches[i]
        local id=m.archiveId or self.sequence-#self.matches+i
        local names=overlay:labels(m,true)
        local query=self.filter:upper()
        local winner=m.winner==1 and 1 or m.winner==2 and 2 or 3
        if (self.result==0 or self.result==winner) and
            (names[1]:upper():find(query,1,true) or names[2]:upper():find(query,1,true)) then
            shown=shown+1
            local duration=m.durationSeconds
            local time=duration and string.format("%s%d:%02d",m.estimated and "~" or "",math.floor(duration/60),duration%60) or "--"
            if imgui.button(string.format("Review #%d  %s  %d - %d  %s",id,names[1],m.wins[1],m.wins[2],names[2])) then
                overlay:review(m,id)
            end
            imgui.text((m.completedAt or "Date unavailable").."  |  "..time.."  |  "..choices[winner+1])
            if imgui.tree_node("Timing and export##"..id) then
                local d=m.sync
                if d then
                    imgui.text("Activation: "..classify(d).." | Version: "..(m.analyzerVersion or "unknown"))
                    imgui.text("First draw: "..(d.drawSource or "Not recorded"))
                    imgui.text(d.drawMinusNative and string.format("Draw minus native: %+d samples (~%+.1f ms)",d.drawMinusNative,d.estimatedOffsetMs)
                        or "No comparable draw and native transition")
                    imgui.text("Start presses: "..#(d.startEvents or {}).." | GUI: "..tostring(d.guiState or "--"))
                    if d.drawBlocked or d.blocked then imgui.text(d.drawBlocked or d.blocked) end
                    imgui.text("Calibration events: "..#(d.markers or {}))
                else imgui.text("No saved timing data") end
                if imgui.button("Export match #"..id) then self.note=self:export("match",version,i) end
                imgui.tree_pop()
            end
        end
    end
    if shown==0 then imgui.text(#self.matches==0 and "No completed matches yet" or "No matches for these filters") end
    if protect then self.confirm=nil end
    if not protect and #self.matches>0 and imgui.button("Clear saved history") then self.confirm=true end
    if self.confirm then
        imgui.text("Clear recent matches and last-match cache? Lifetime totals and exports are kept.")
        if imgui.button("Confirm clear all") then
            if overlay.preview then overlay.preview=nil; overlay:close() end
            self:clear()
        end
        if imgui.button("Cancel clear") then self.confirm=nil end
    end
    if self.note then imgui.text(self.note) end
    imgui.tree_pop()
end
return History
