local Combat=require("SF6Analyzer.Combat")
local version = "1.2.2"
local loaded, reader = pcall(require, "SF6Analyzer.BattleReader")
local Session = require("SF6Analyzer.Session")
local Versus=require("SF6Analyzer.Versus")
local overlay=require("SF6Analyzer.Overlay").new()
local monitor=require("SF6Analyzer.Monitor").new()
local archive=require("SF6Analyzer.History").new()
local lifetime=require("SF6Analyzer.Lifetime").new(archive)
local career=require("SF6Analyzer.Career").new(archive.sequence,lifetime)
local trends=require("SF6Analyzer.Trends").new()
local trendsHeld,careerHeld=false,false
local manual=Session.new()
local target=2
local generalFile="SF6Analyzer-general.json"
local hasPrefs,prefs=pcall(function() return json.load_file(generalFile) end)
if hasPrefs and type(prefs)=="table" and (prefs.target==1 or prefs.target==2 or prefs.target==3) then target=prefs.target end
local versus=Versus.new(target)
local auto=false
local session=manual
local timedRounds,started
local active, note = false, ""
local data, status
local held,queue={},{}
local keyboard={polls=0,duplicates=0}
local function gameF10()
    local name="via.hid.Keyboard"
    local kb=sdk.get_native_singleton(name)
    if not kb then return end
    local device=sdk.call_native_func(kb,sdk.find_type_definition(name),"get_Device")
    if device then return device:call("isDown",0x79) end
end
local function markF10(channel)
    local r=monitor.run
    if keyboard.last and (monitor.tick-keyboard.last<=1 or
        (r and keyboard.last>=r.start and monitor.tick-keyboard.last<=8 and keyboard.channel~=channel)) then
        if r then r.duplicates=(r.duplicates or 0)+1 end
        keyboard.duplicates=keyboard.duplicates+1
        return
    end
    keyboard.last=monitor.tick
    keyboard.channel=channel
    queue[#queue+1]={source="F10",channel=channel}
end
local toast
local function captureKeys(channel)
    if not (active and auto and loaded and reframework) then return end
    if (channel=="frame" or channel=="UpdateHID") and (monitor.watching or
        (monitor.checkRound and channel=="frame" and monitor.tick%30==0)) then
        monitor:pollStart(channel)
    end
    if monitor.watching and (channel=="UpdateHID" or channel=="frame") then
        local ok,value=pcall(gameF10)
        keyboard.polls=keyboard.polls+1
        if ok and type(value)=="boolean" then
            keyboard.status="Readable"
            if value and not keyboard.down and not held[0x79] then markF10("Keyboard/"..channel) end
            keyboard.down=value
        else
            keyboard.status="Unavailable"
            keyboard.down=false
        end
    end
    for vk=0x79,0x7b do
        local down=reframework:is_key_down(vk)
        if down and not held[vk] then
            if vk==0x79 then
                if not keyboard.down then markF10(channel) end
            else
                queue[#queue+1]={source="F"..(vk-0x6f),channel=channel}
            end
        end
        held[vk]=down
    end
end
-- Also latch short presses between render polls, without consuming game input.
if re.on_gui_draw_element then
    re.on_gui_draw_element(function(element)
        if monitor.watching and monitor.keyTick~=monitor.tick then
            monitor.keyTick=monitor.tick
            captureKeys("GUI draw")
        end
        monitor:observe(element)
    end)
end
if re.on_pre_application_entry then
    pcall(re.on_pre_application_entry,"UpdateHID",function() captureKeys("Before UpdateHID") end)
end
if re.on_application_entry then
    pcall(re.on_application_entry,"UpdateHID",function() captureKeys("UpdateHID") end)
end
re.on_frame(function()
    if active and loaded then
        data,status = reader.snapshot()
        if auto then
            versus:push(data)
            session=versus.session
            if timedRounds~=versus.rounds and #versus.rounds>0 then
                timedRounds=versus.rounds
                started=os and os.time and os.time()
            end
            if data and data.fight==4 and overlay.preview then overlay.preview=nil; overlay:close() end
        else session:push(data) end
    end
    local watching=active and auto and loaded
    captureKeys("frame")
    local show=monitor:update(watching and data or nil,versus.id,queue,versus.phase=="Match complete" and #versus.rounds>0)
    for _,input in ipairs(queue) do
        local label=input.source=="F12" and "SNAPSHOT RECORDED" or "MENU TIMING RECORDED"
        local msg=string.format("%s  |  Match %d  |  Sample %d",input.source,versus.id,monitor.tick)
        toast={title=label,msg=msg,untilTick=monitor.tick+120}
        log.info("[SF6 Analyzer] "..label.." "..msg.." phase "..tostring(data and data.fight).." via "..input.channel)
    end
    queue={}
    if not watching or not monitor.watching then keyboard.down=false end
    if not watching then held={} end
    monitor:characters(active and data or nil)
    local f4=reframework and reframework:is_key_down(0x73)
    local f5=reframework and reframework:is_key_down(0x74)
    local canReview=not (watching and data and data.fight==4)
    if f4 and not trendsHeld and canReview then
        if overlay.preview and overlay.preview.trend then
            overlay.preview=nil
            overlay:close()
        else
            local msg=trends:open(archive.matches,overlay)
            if msg then toast={title="PERFORMANCE TRENDS",msg=msg,untilTick=monitor.tick+120} end
        end
    elseif f5 and not careerHeld and canReview then
        if overlay.preview and overlay.preview.career and not overlay.preview.trend then
            overlay.preview=nil
            overlay:close()
        else
            local dashboard=career:build(archive.matches)
            if dashboard then
                overlay:close()
                overlay.preview=dashboard
            else
                toast={title="NO MATCHES",msg="Check career filters and period",untilTick=monitor.tick+120}
            end
        end
    end
    trendsHeld,careerHeld=f4,f5
    if overlay.preview then
        overlay:update(overlay.preview,{fight=7})
    elseif watching and show then
        overlay:update(versus,data)
        local r=monitor.run
        if r and overlay.visible and not overlay.error and not r.firstDraw then
            r.firstDraw=monitor.tick
            r.drawSource=r.manual and "manual" or r.source
        end
    else
        overlay:close()
    end
    if watching and data and data.fight==7 and versus.phase=="Match complete" then
        archive:record(versus,monitor.run,started,version)
        overlay:remember(versus)
    end
    local run=monitor.run
    if run and show and not run.firstDraw then
        run.drawBlocked=overlay.preview and "Review open" or not overlay.enabled and "Overlay disabled"
            or overlay.error or "Hidden"
    end
    archive:sync()
    lifetime:sync(archive)
    if toast and monitor.tick<toast.untilTick then
        draw.filled_rect(26,24,420,64,0xf9241124)
        draw.filled_rect(26,24,4,64,0xffffc344)
        draw.text(toast.title,42,32,0xffffc344)
        draw.text(toast.msg,42,57,0xffffffff)
    end
end)

local function export()
    local report = session:report()
    report.combat=Combat.pair(session.totals)
    report.mode=auto and "versus" or "training"
    if auto then
        report.match=versus:summary()
        report.previousMatches=versus.past
        report.signals=versus.trace
    end
    report.characterHistory=monitor.history
    report.menuDiagnostics={keyboard=keyboard,normalSamples=monitor.normal,repeatedSamples=monitor.repeated,earlySamples=monitor.early,lateSamples=monitor.late,padStatus=monitor.padStatus,delaySamples=monitor.delay,runs=monitor.runs,markers=monitor.markers,binding=monitor.binding,readErrors=monitor.errors or 0,callback=re.on_gui_draw_element~=nil}
    report.fields = reader.discover()
    report.version = version
    local result = json.dump_file("SF6Analyzer-v122.json", report)
    if result == false then error("Write failed") end
end

local function value(x) return tostring(x or "--") end
local function matchPanel(m)
    local names=overlay:labels(m)
    imgui.text(names[1].." vs "..names[2])
    imgui.text(string.format("Match %d | %s | %d - %d%s",m.id,m.phase,m.wins[1],m.wins[2],
        m.winner and (" | P"..m.winner.." wins") or ""))
    for n,r in ipairs(m.rounds) do
        local result=r.winner==0 and "Draw" or r.winner and ("P"..r.winner) or "--"
        if imgui.tree_node("Round "..n.." | "..(r.reason or "Live").." | "..result.."##"..m.id) then
            for i,t in ipairs(r.totals) do
                imgui.text(string.format("P%d  Dealt %d  Lost %d  Blocks %d  Whiffs %d",i,t.dealt,t.lost,t.blocks,t.whiffs))
                imgui.text(string.format("AA %d  CH %d  PC %d  Whiff punishes %d  Block punishes %d",t.antiAir,t.counterHits,t.punishFlags,t.punishes,t.blockPunishes))
                imgui.text(string.format("Combos %d  Best %d  Longest %d",t.combos,t.bestCombo,t.longest))
            end
            imgui.tree_pop()
        end
    end
end

local function liveStats()
    imgui.text((active and "Recording" or "Paused") .. " | Samples: " .. session.samples .. " | Markers: " .. #session.clips .. "/512")
    for i,t in ipairs(session.totals) do
        imgui.text(string.format("P%d   Damage dealt (est.): %d   HP lost: %d",i,t.dealt,t.lost))
        imgui.text(string.format("Hitstun entries: %d   Blocks (entries): %d   Left ground: %d",t.hits,t.blocks,t.rises))
        imgui.text(string.format("Est. anti-airs: %d   Air-to-airs: %d   Trades: %d",t.antiAir,t.airToAir,t.trades))
        local metrics=Combat.metrics(t)
        imgui.text(string.format("Classified %d/%d   Interrupted %d   Unresolved %d",metrics.classified,t.attacks,t.interrupted or 0,t.unresolved or 0))
        imgui.text(string.format("Paired hits %d/%d   Estimated whiffs %d",t.throwHits or 0,t.throwPairs or 0,t.whiffs))
        imgui.text(string.format("Attack sequences: %d   Landed: %d   Blocked: %d",t.attacks,t.landed,t.blocked))
        local chance=t.aaChances>0 and string.format("%.0f pct",100*t.antiAir/t.aaChances) or "--"
        imgui.text("Experimental AA: "..t.antiAir.."/"..t.aaChances.." ("..chance..")  Blocked: "..t.jumpBlocks.."  Hit: "..t.jumpHits)
        local rate=t.whiffs>0 and string.format("%.1f pct",100*t.punished/t.whiffs) or "--"
        local avg=t.antiAir>0 and string.format("%.0f",t.antiDamage/t.antiAir) or "--"
        imgui.text(string.format("Est. whiffs: %d   Punished: %d (%s)",t.whiffs,t.punished,rate))
        imgui.text(string.format("Anti-air damage: %d   Average: %s",t.antiDamage,avg))
        if imgui.tree_node("P"..i.." Punish and defense estimates") then
            imgui.text(string.format("Whiff punishes: %d   Damage: %d",t.punishes,t.whiffDamage))
            imgui.text(string.format("Block punishes: %d   Damage: %d",t.blockPunishes,t.blockDamage))
            imgui.text(string.format("Punish Counters: %d   Taken: %d",t.punishFlags,t.punishTaken))
            imgui.text(string.format("Counter Hits: %d   Taken: %d",t.counterHits,t.counterTaken))
            imgui.text(string.format("Combos: %d   Best damage: %d   Most hits: %d",t.combos,t.bestCombo,t.longest))
            imgui.tree_pop()
        end
    end
    if imgui.tree_node("Recent events") then
        for i=1,math.min(12,#session.events) do imgui.text(session.events[i]) end
        imgui.tree_pop()
    end
end
local function panel()
    imgui.text((active and "Recording" or "Paused").." | "..(auto and "Offline Versus" or "Training"))
    if imgui.tree_node("General") then
        if not active and imgui.button(auto and "Switch to training" or "Switch to offline Versus") then
            auto=not auto
            session=auto and versus.session or manual
            note=""
        end
        if auto and not active and #versus.rounds==0 and imgui.button("Rounds to win: "..target.." (change)") then
            target=target%3+1
            versus.target=target
            local ok,result=pcall(json.dump_file,generalFile,{target=target})
            if not ok or result==false then note="Could not save rounds to win" end
        end
        local start=auto and "Start Versus tracking" or "Start training capture"
        if imgui.button(active and "Pause capture" or start) then
            active = not active
            session:boundary()
            if auto then
                versus.prev=nil
                if versus.roundSession then versus.roundSession:boundary() end
            end
        end
        if imgui.button("Reset statistics") then
            if auto then
                versus=Versus.new(target)
                session=versus.session
            else
                manual=Session.new()
                session=manual
            end
            note=""
        end
        imgui.tree_pop()
    end
    overlay:previewButton(versus)
    if active and auto and data and data.fight==4 then
        imgui.text("Pause capture to review history during a round.")
    else
        trends:panel(archive.matches,overlay)
        career:panel(archive.matches,overlay,trends)
        if trends.notice then note=trends.notice; trends.notice=nil end
        if lifetime.unsaved then
            imgui.text("Lifetime save incomplete. Retry before clearing history.")
            if imgui.button("Retry lifetime save") then lifetime:save() end
        end
        archive:panel(overlay,version,lifetime.unsaved)
    end
    if imgui.tree_node("Overlay appearance") then
        overlay:settings()
        imgui.tree_pop()
    end
    if imgui.tree_node("Keyboard shortcuts") then
        imgui.text("F4   Toggle performance trends outside active rounds")
        imgui.text("F5   Toggle career dashboard outside active rounds")
        imgui.text("F6 / F7   Previous / next round")
        imgui.text("F8   Hide or show stats / exit review")
        imgui.text("F9   Cycle statistics view")
        imgui.text("F10 / F11   Mark menu timing     F12   Snapshot")
        imgui.tree_pop()
    end
    if imgui.tree_node("Exports") then
        if imgui.button("Export current session") then
            if session.samples==0 and not (auto and (#monitor.markers>0 or #versus.rounds>0)) then
                note="Empty session. Use a saved export below. No file overwritten."
            else
                local ok,err=pcall(export)
                note=ok and "Saved reframework/data/SF6Analyzer-v122.json" or tostring(err)
            end
        end
        if imgui.button("Export performance trends") then note=trends:export(archive.matches,version) end
        if imgui.button("Export lifetime statistics") then
            local file="SF6Analyzer-lifetime-v122.json"
            if lifetime.data.last==0 then note="No lifetime statistics yet"
            else
                local ok,result=pcall(json.dump_file,file,{version=version,lifetime=lifetime.data,combat=Combat.groups(lifetime.data.groups)})
                note=ok and result~=false and ("Saved reframework/data/"..file) or "Could not export lifetime statistics"
            end
        end
        if imgui.button("Export match history") then note=archive:export("history",version) end
        if imgui.button("Export synchronization diagnostics") then note=archive:export("sync",version) end
        imgui.tree_pop()
    end
    if note ~= "" then imgui.text(note) end
    if imgui.tree_node("Current statistics") then
        if auto then
            matchPanel(versus:summary())
        end
        liveStats()
        imgui.tree_pop()
    end
    if imgui.tree_node("Advanced diagnostics") then
        if auto then
            imgui.text("Overlay: "..monitor.status)
            if active then
                imgui.text("F10 / F11: mark menu   F12: snapshot")
                if imgui.button("Record menu timing") then queue[#queue+1]={source="Button",channel="panel"} end
                imgui.text("Calibration events: "..#monitor.markers)
            end
            monitor:settings()
        end
        if imgui.tree_node("Character history") then
            if monitor.unsaved then imgui.text("History save failed - included in export") end
            for k=#monitor.history,1,-1 do
                local h=monitor.history[k]
                imgui.text(h.p1.." ("..h.id1..") vs "..h.p2.." ("..h.id2..")")
            end
            imgui.tree_pop()
        end
        if auto then
            if imgui.tree_node("Match diagnostics") then
                local d=data or {}
                imgui.text("Round / timer / timer state: "..value(d.round).." / "..value(d.clock).." / "..value(d.timerState))
                imgui.text("Fight / end / reset: "..value(d.fight).." / "..value(d.ended).." / "..value(d.reset))
                for k=#versus.trace,math.max(1,#versus.trace-7),-1 do
                    local x=versus.trace[k]
                    imgui.text("#"..x.tick.." "..x.reason.." | "..x.phase.." | timer "..value(x.clock))
                end
                imgui.tree_pop()
            end
        end
        imgui.tree_pop()
    end
end
log.info("[SF6 Analyzer] Loaded v" .. version)
if not loaded then log.error("[SF6 Analyzer] " .. tostring(reader)) end

local function fmt(value)
    if value == nil then return "--" end
    return string.format("%.3f", value)
end

re.on_draw_ui(function()
    if not imgui.tree_node("SF6 Analyzer") then return end
    imgui.text("v" .. version .. " | Offline battle diagnostics")
    if loaded then
        panel()
        if not active then data,status = reader.snapshot() end
        if imgui.tree_node("Battle reader") then
            imgui.text(status or "Waiting for first sample")
            if data then
                imgui.text("Round (raw): " .. (data.round or "--"))
                for i, p in ipairs(data) do
                    imgui.separator()
                    imgui.text("P"..i.." detected: "..(p.characterName or "Unknown").." | Character ID: "..value(p.characterId))
                    imgui.text("P" .. i .. "   HP: " .. (p.hp or "--") .. "   Drive (raw): " .. (p.drive or "--"))
                    imgui.text("X / Y: " .. fmt(p.x) .. " / " .. fmt(p.y))
                    imgui.text("Velocity X / Y: " .. fmt(p.vx) .. " / " .. fmt(p.vy))
                    imgui.text("Hitstun: " .. (p.hit or "--") .. "   Blockstun: " .. (p.guard or "--") .. "   Hitstop: " .. (p.stop or "--"))
                    imgui.text("Pose / action state (raw): " .. (p.pose or "--") .. " / " .. (p.state or "--"))
                    imgui.text("Raw jump / combo / contact: " .. (p.jump or "--") .. " / " .. (p.combo or "--") .. " / " .. (p.contact or "--"))
                end
            end
            imgui.tree_pop()
        end
    else
        imgui.text("Reader load failed: " .. tostring(reader))
    end
    imgui.tree_pop()
end)




