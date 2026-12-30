-- Observe completed GUI draws. Never intercept or suppress native controls.
local Probe=require("SF6Analyzer.MenuProbe")
local Monitor={}
Monitor.__index=Monitor
local historyPath="SF6Analyzer-characters.json"
local function append(t,item,limit)
    t[#t+1]=item
    if #t>limit then table.remove(t,1) end
end
local bindingPath="SF6Analyzer-menu.json"
function Monitor.new()
    local self=setmetatable({tick=0,markers={},history={},runs={},pending={},status="Idle"},Monitor)
    local ok,h=pcall(function() return json.load_file(historyPath) end)
    if ok and type(h)=="table" then self.history=h end
    local loaded,binding=pcall(function() return json.load_file(bindingPath) end)
    if loaded and type(binding)=="table" and type(binding.name)=="string" and binding.name~="" then
        self.binding=binding.name
    end
    local delay=loaded and type(binding)=="table" and tonumber(binding.delaySamples)
    self.delay=delay and math.max(0,math.min(120,math.floor(delay))) or 0
    local function setting(key,default,max)
        local x=loaded and type(binding)=="table" and tonumber(binding[key])
        return x and math.max(0,math.min(max,math.floor(x))) or default
    end
    self.normal=setting("normalSamples",306,600)
    self.repeated=setting("repeatedSamples",24,120)
    self.early=setting("earlySamples",32,120)
    self.late=setting("lateSamples",5,120)
    return self
end

local function padStart()
    local pad=sdk.get_native_singleton("via.hid.GamePad")
    if not pad then return end
    local device=sdk.call_native_func(pad,sdk.find_type_definition("via.hid.GamePad"),"get_MergedDevice")
    local buttons=device and tonumber(device:call("get_Button"))
    if buttons then return (buttons & 0x8000)~=0 end
end

function Monitor:pollStart(channel)
    if not self.watching and not self.checkRound then return end
    local ok,down=pcall(padStart)
    self.padStatus=not ok and tostring(down) or down==nil and "Unavailable" or "Readable"
    if ok and down~=nil then
        if down and self.padHeld==false then
            self.presses=self.presses or {}
            self.presses[#self.presses+1]=channel
        end
        self.padHeld=down
    end
end

function Monitor:characters(d)
    if not d or d.fight~=4 then
        self.candidate=nil
        if not d or d.fight==0 or d.fight==7 then self.last=nil end
        return
    end
    local a,b=d[1],d[2]
    if not a.characterId or not b.characterId then return end
    local key=a.characterId.."/"..b.characterId
    if key~=self.candidate then self.candidate=key; self.count=0 end
    self.count=self.count+1
    if self.count~=3 or key==self.last then return end
    self.last=key
    append(self.history,{tick=self.tick,p1=a.characterName or "Unknown",id1=a.characterId,
        p2=b.characterName or "Unknown",id2=b.characterId},64)
    local saved,result=pcall(function() return json.dump_file(historyPath,self.history) end)
    self.unsaved=not saved or result==false
end

local function isMenu(name)
    return name=="ResultMenu_1P" or name=="ResultMenu_2P"
end

-- Ignore permanent containers. Prefer named interactive descendants.
local function interactive(path)
    local n=path:lower()
    return n:find("rematch",1,true) or n:find("retry",1,true)
        or n:find("select",1,true) or n:find("cursor",1,true)
        or n:find("button",1,true) or n:find("list",1,true)
end

function Monitor:probe(name,element)
    local r=self.run
    r.schema[name]=r.schema[name] or {}
    local ok,states,props=pcall(Probe.sample,element,r.schema[name])
    if not ok then r.probeError=tostring(states); return end
    local tick=self.tick+1
    if name=="ResultMenu_1P" then
        local segment=tonumber(props.Segment)
        if segment then
            if segment==34 and r.segment==33 then
                r.edge=tick
                r.first34=r.first34 or tick
            elseif segment~=34 then
                r.edge=nil
            end
            r.segment=segment
            r.segmentTick=tick
        end
    end
    local prior=r.latest[name]
    local changed=not prior
    if prior then
        for k,v in pairs(props) do if prior.values[k]~=v then changed=true end end
        for k in pairs(prior.values) do if props[k]==nil then changed=true end end
    end
    if changed then
        local sample={name=name,tick=tick,values=props}
        append(r.properties,sample,1024)
        r.latest[name]=sample
    end
    for path,visible in pairs(states) do
        local key=name.."/"..path
        local item=r.controls[key]
        if not item and r.controlCount<256 then
            item={first=tick,initial=visible}
            r.controls[key]=item
            r.controlCount=r.controlCount+1
        end
        if item then
            if item.visible~=visible then
                if item.visible==false and visible then item.opened=tick end
                item.visible=visible
                append(r.transitions,{tick=tick,path=key,visible=visible},1024)
            end
            item.last=tick
        end
    end
end

function Monitor:observe(element)
    if not self.watching and not self.sampleRound then return end
    local ok,name=pcall(function()
        local object=element:call("get_GameObject")
        return object and object:call("get_Name")
    end)
    if ok and type(name)=="string" and #name>0 then
        if not self.watching then
            if name=="ResultMenu_1P" then
                self.sampleRound=false
                local success,s=pcall(function() return element:get_Segment() end)
                if success then self.preKO={tick=self.tick+1,segment=tonumber(s)} end
            end
            return
        end
        if isMenu(name) and not self.pending[name] then self:probe(name,element) end
        self.pending[name]=true
    else self.errors=(self.errors or 0)+1 end
end

function Monitor:update(d,id,marked,complete)
    self.tick=self.tick+1
    local phase=d and d.fight
    local n=self.tick
    local presses=self.presses or {}
    self.presses=nil
    if self.startInput then presses[#presses+1]=self.startInput; self.startInput=nil end
    local enteringRound=phase==4 and not self.checkRound
    self.checkRound=phase==4
    self.sampleRound=self.checkRound and (n%30==0 or enteringRound)
    if not self.checkRound and phase~=5 and phase~=7 then self.padHeld=nil; self.preKO=nil end
    local inputs=type(marked)=="table" and marked or (marked and {{source="F10"}} or {})
    local marks={}
    for _,input in ipairs(inputs) do
        local mark={tick=n,phase=phase or -1,match=id,previousGate=self.run and self.run.visible or false,
            source=input.source,channel=input.channel,kind=input.source=="F12" and "snapshot" or "menu"}
        append(self.markers,mark,128)
        marks[#marks+1]=mark
    end
    self.watching=phase==5 or phase==7
    if not self.watching then
        if self.run then
            self.run.finished=n
            if self.run.visible then append(self.run.changes,{tick=n,overlayGate=false,reason="phase exit"},512) end
        end
        self.run=nil
        self.pending={}
        self.status="Waiting for results"
        return false
    end
    if not self.run then
        self.run={match=id,start=self.tick,objects={},changes={},count=0,markers={},controls={},transitions={},schema={},properties={},latest={},controlCount=0}
        append(self.runs,self.run,12)
        self.run.preKO=self.preKO
        self.preKO=nil
        self.run.fromKO=phase==5
    end
    local r=self.run
    r.startEvents=r.startEvents or {}
    r.segments=r.segments or {}
    local current=r.segmentTick==n and r.segment or nil
    local state=current or "missing"
    if state~=r.guiState then
        r.guiState=state
        append(r.segments,{tick=n,state=state},128)
    end
    for _,channel in ipairs(presses) do
        local first=not r.startPress and not r.firstSignal
        append(r.startEvents,{tick=n,channel=channel,phase=phase,segment=state,
            selected=first,scheduled=r.skipDue~=nil,afterTrigger=r.firstAuto~=nil},128)
        if first then
            r.startPress=n
            r.startChannel=channel
            r.startSegment=current
        end
    end
    for _,mark in ipairs(marks) do
        if mark.kind=="menu" then r.marker=n end
        append(r.markers,mark,64)
        mark.sinceKO=n-r.start
        if r.results then mark.sinceResults=n-r.results end
        mark.window={}
        mark.atPress={p1=r.latest.ResultMenu_1P,p2=r.latest.ResultMenu_2P}
        for _,sample in ipairs(r.properties) do
            if sample.tick>=n-30 then append(mark.window,sample,128) end
        end
    end
    if phase==7 and not r.results then
        r.results=n
        if r.fromKO and self.nextTest then
            r.testMode=self.nextTest
            self.nextTest=nil
        end
        r.normalDue=n+self.normal
        r.earlySamples,r.lateSamples,r.repeatedSamples=self.early,self.late,self.repeated
        r.resultsClock=os and os.clock and os.clock()
        for _,m in ipairs(r.markers) do m.sinceResults=m.tick-n end
    end
    for _,mark in ipairs(r.markers) do
        if mark.tick<n and n-mark.tick<=30 then
            for _,sample in pairs(r.latest) do
                if sample.tick==n then append(mark.window,sample,128) end
            end
        end
    end
    local detected
    for name in pairs(self.pending) do
        local obj=r.objects[name]
        if not obj and r.count<256 then
            obj={first=n,frames=0}
            r.objects[name]=obj
            r.count=r.count+1
        end
        if obj then
            if not obj.last or n-obj.last>2 then
                append(r.changes,{tick=n,name=name,drawn=true},512)
            end
            obj.last=n
            obj.frames=obj.frames+1
        end
        if phase==7 and self.binding==name and not isMenu(name) and obj and obj.first>=r.results then detected=name end
    end
    self.pending={}
    for name,obj in pairs(r.objects) do
        if obj.last==n-2 then append(r.changes,{tick=n,name=name,drawn=false},512) end
    end
    if phase~=7 then self.status="KO sequence"; return false end
    local priority=0
    for key,item in pairs(r.controls) do
        if item.last==n and item.visible then
            local score=0
            if self.binding==key then score=4
            elseif not self.binding or isMenu(self.binding) then
                local child=key:find("/root/",1,true)
                local named=child and interactive(key)
                if item.opened and (item.opened>=r.results or named) then
                    -- An unnamed child can be a decorative animation.
                    if named then score=3
                    elseif not child or not key:match("/%d+:[^/]*/%d+:") then score=1 end
                elseif named and item.first>=r.results then score=2 end
            end
            if score>priority then priority=score; detected=key end
        end
    end
    -- First eligible Start fixes the deadline. Later presses are diagnostic only.
    if r.startPress and not r.skipDue and not r.firstSignal and r.testMode~="Normal" then
        local early=r.startPress<r.results
        r.skipTiming=early and "before results" or "during results"
        r.skipDue=early and (r.results+r.earlySamples) or (r.startPress+r.lateSamples)
    end
    -- A second edge can advance an early skip, never postpone or reopen it.
    if r.skipDue and r.startPress<r.results and #r.startEvents>=2
        and not r.firstSignal and not r.repeatDetected then
        r.repeatDetected=n
        r.singleDue=r.skipDue
        r.skipDue=math.min(r.skipDue,math.max(n,r.results+r.repeatedSamples))
        r.skipTiming="repeated early Start"
    end
    local skip=r.skipDue and r.skipDue<r.normalDue
    local due=skip and r.skipDue or r.normalDue
    if n>=due and not r.deadlineReached then r.deadlineReached=n end
    local automatic=not self.binding or isMenu(self.binding)
    if not r.dismissed and current and current~=34 and (r.first34 or r.latched34) then
        r.dismissed=n
        r.latched=nil
        r.seen=nil
        r.manual=false
    end
    if r.testMode or (automatic and r.segment) then detected=nil end
    if complete==false then
        detected=nil
        r.blocked="Match incomplete"
    elseif r.dismissed then
        detected=nil
        r.blocked="Menu dismissed"
    elseif r.latched then
        detected=r.latched
    elseif automatic and not r.testMode and r.edge and current==34 then
        detected="ResultMenu_1P Segment 33 -> 34"
        r.latched=detected
    elseif not detected and r.fromKO and n>=due and not r.firstAuto then
        detected=skip and "Start fallback" or "Normal outro fallback"
        if r.testMode then
            detected=skip and "Test: Start fallback" or "Test: normal fallback"
            if r.testMode=="Start" and not skip then r.testTimeout=true end
        end
        r.fallbackState=state
        r.latched=detected
    elseif not detected and n>=due then
        r.blocked=not r.fromKO and "No observed KO" or "Menu control no longer visible"
    end
    if r.latched and current==34 then r.latched34=true end
    if detected then r.blocked=nil end
    if detected then
        if not r.lastSignal or n-r.lastSignal>2 or detected~=r.source then
            r.delaySamples=self.delay
            r.due=n+self.delay
            r.firstSignal=r.firstSignal or n
            append(r.changes,{tick=n,signal=detected,due=r.due},512)
        end
        r.lastSignal=n
        r.source=detected
        if n>=r.due then
            r.seen=n
            if not r.firstAuto then
                r.firstAuto=n; r.firstSource=detected
                if r.resultsClock then r.autoClockMs=math.floor((os.clock()-r.resultsClock)*1000) end
            end
            r.manual=false
        end
    elseif not r.lastSignal or n-r.lastSignal>=2 or (r.segment and not r.edge and not self.binding) then
        r.lastSignal=nil
        r.due=nil
    end
    if r.firstAuto and r.first34 then r.autoMinusNative=r.firstAuto-r.first34 end
    for _,m in ipairs(r.markers) do
        if r.first34 then m.sinceSegment34=m.tick-r.first34 end
        if r.firstAuto then m.sinceAuto=m.tick-r.firstAuto end
    end
    local visible=r.manual==true or (r.seen~=nil and n-r.seen<2)
    if visible~=r.visible then
        append(r.changes,{tick=n,overlayGate=visible},512)
        r.visible=visible
    end
    self.status=r.manual and "Manual display" or visible and ("Menu: "..r.source) or "Waiting for menu (F10/F11 to mark)"
    return visible
end
function Monitor:bind(name)
    self.binding=name
    if self.run then self.run.manual=false; self.run.seen=nil; self.run.lastSignal=nil; self.run.due=nil end
    self:saveSettings()
end
function Monitor:saveSettings()
    local ok,result=pcall(json.dump_file,bindingPath,{name=self.binding or "",delaySamples=self.delay,
        normalSamples=self.normal,repeatedSamples=self.repeated,earlySamples=self.early,lateSamples=self.late})
    self.bindingError=not ok or result==false
end

function Monitor:settings()
    if not imgui.tree_node("Native menu diagnostics") then return end
    imgui.text("Next match fallback test: "..(self.nextTest or "Off"))
    if imgui.button("Test normal fallback") then self.nextTest="Normal" end
    if imgui.button("Test Start fallback") then self.nextTest="Start" end
    if self.nextTest and imgui.button("Cancel fallback test") then self.nextTest=nil end
    imgui.text("One match only. Test timing can open stats early.")
    if imgui.slider_int then
        local changed,value=imgui.slider_int("Display delay (samples)",self.delay,0,120)
        if changed then self.delay=value; self:saveSettings() end
        changed,value=imgui.slider_int("Normal fallback (samples)",self.normal,0,600)
        if changed then self.normal=value; self:saveSettings() end
        changed,value=imgui.slider_int("Start before results (samples)",self.early,0,120)
        if changed then self.early=value; self:saveSettings() end
        changed,value=imgui.slider_int("Repeated early Start (samples)",self.repeated,0,120)
        if changed then self.repeated=value; self:saveSettings() end
        changed,value=imgui.slider_int("Start during results (samples)",self.late,0,120)
        if changed then self.late=value; self:saveSettings() end
        imgui.text("Applies on the next menu signal. 0 = immediate.")
    end
    imgui.text("Start input: "..(self.padStatus or "Waiting for battle"))
    if self.run and self.run.results and imgui.button("Show stats manually") then self.run.manual=true end
    imgui.text("Draw trigger: "..(self.binding or "Automatic"))
    if self.binding and imgui.button("Restore automatic menu detection") then self:bind(nil) end
    if self.bindingError then imgui.text("Menu settings could not be saved") end
    local r=self.run or self.runs[#self.runs]
    if r and r.results then
        imgui.text("Start presses: "..#(r.startEvents or {}).." | GUI: "..tostring(r.guiState))
        if r.blocked then imgui.text("Blocked: "..r.blocked) end
        imgui.text("Trigger: "..(r.firstSource or "Waiting"))
        if r.testMode then imgui.text("Fallback test: "..r.testMode) end
        if r.testTimeout then imgui.text("Start test timed out. Used normal timer.") end
        if r.autoMinusNative then imgui.text("Trigger minus native (samples): "..r.autoMinusNative) end
        if r.startPress then imgui.text("Start relative to results: "..(r.startPress-r.results)) end
        imgui.text("Last results sequence. Select a name only if verified as the menu.")
        imgui.text("Calibration events: "..#self.markers.." | P1 segment: "..tostring(r.segment))
        if r.first34 then imgui.text("33 -> 34 relative to results: "..(r.first34-r.results)) end
        if r.marker then imgui.text("Latest marker relative to results: "..(r.marker-r.results)) end
        if r.firstDraw then imgui.text("First overlay draw relative to results: "..(r.firstDraw-r.results)) end
        if r.firstAuto then imgui.text("First automatic trigger: +"..(r.firstAuto-r.results)) end
        if imgui.tree_node("Menu control transitions") then
            for path,item in pairs(r.controls) do
                if item.opened then
                    imgui.text(path)
                    if imgui.button("Bind +"..(item.opened-r.results).."##"..path) then self:bind(path) end
                end
            end
            imgui.tree_pop()
        end
        local names={}
        for name,obj in pairs(r.objects) do
            if obj.first>=r.results and not isMenu(name) then names[#names+1]=name end
        end
        table.sort(names)
        for _,name in ipairs(names) do
            local obj=r.objects[name]
            if imgui.button("Use "..name.."##menu") then self:bind(name) end
            imgui.text("First / last draw relative to phase 7: "..(obj.first-r.results).." / "..(obj.last-r.results))
        end
    end
    imgui.tree_pop()
end
return Monitor

