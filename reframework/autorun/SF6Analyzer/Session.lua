local Session = {}
Session.__index = Session
local function totals()
    return {lost=0, dealt=0, hits=0, blocks=0, rises=0, antiAir=0, aaChances=0, jumpBlocks=0, jumpHits=0, airToAir=0, trades=0, attacks=0, landed=0, blocked=0, whiffs=0, punishes=0,
        punished=0, blockPunishes=0, punishTaken=0, punishFlags=0, counterHits=0,
        counterTaken=0, antiDamage=0, whiffDamage=0, blockDamage=0,
        detailedAttempts=0, interrupted=0, unresolved=0, unclear=0, cutShort=0,
        recoveryWhiffs=0, exitWhiffs=0, throwPairs=0, throwHits=0,
        measuredHits=0, landedDamage=0, measuredCombos=0, comboDamage=0,
        combos=0, bestCombo=0, longest=0}
end

function Session.new()
    return setmetatable({totals={totals(), totals()}, samples=0, ring={}, events={},
        clips={}, chains={}, moves={}, eligible={}, first=1}, Session)
end

local function unresolved(t,move)
    if move and not move.result then
        t.unresolved=t.unresolved+1
        if move.unclear then t.unclear=t.unclear+1 end
    end
end

function Session:boundary()
    for i,move in pairs(self.moves) do
        if not move.result then self.totals[i].cutShort=self.totals[i].cutShort+1 end
        unresolved(self.totals[i],move)
    end
    self.last=nil
    self.moves={}
    self.chains={}
    self.eligible={}
    self.first=self.samples+1
end

local function starts(a,b)
    return a and b and a <= 0 and b > 0
end

local function index(n) return (n-1)%300+1 end

function Session:push(data)
    if not data or not data[1].hp or not data[2].hp then
        self:boundary()
        return
    end
    if self.last and self.last.round ~= data.round then self:boundary() end
    local old=self.last
    self.last=data
    local n=self.samples+1
    self.samples=n
    local frame={segment=self.first,sample=n,round=data.round,clock=data.clock,fight=data.fight,ended=data.ended,reset=data.reset,p1=data[1],p2=data[2]}
    self.ring[index(n)]=frame
    if not old then
        -- A retained clip can start partway through a jump.
        for i,b in ipairs(data) do
            self.eligible[i]=b.state==15 and b.pose==2 and b.y and b.y>0
                and b.hit==0 and b.guard==0 and data[3-i].combo==0
        end
        return
    end

    -- Frames are immutable. Share references across overlapping event windows.
    for k=#self.clips,1,-1 do
        local clip=self.clips[k]
        if clip.sample<self.first or n>clip.sample+60 then break end
        if clip.sample>=self.first and n<=clip.sample+60 then
            clip.frames[#clip.frames+1]=frame
        end
    end
    local labels={}
    local function event(i,message)
        local label="P"..i.."  "..message
        labels[#labels+1]=label
        table.insert(self.events,1,"#"..n.."  "..label)
        if #self.events>1200 then table.remove(self.events) end
    end
    local function struck(i)
        local a,b=old[i],data[i]
        local j=3-i
        if b.hp>=a.hp then return false end
        if starts(a.hit,b.hit) then return true end
        return starts(a.stop,b.stop) and old[j].combo==0 and data[j].combo==1
    end
    local trade=struck(1) and struck(2)
    local category={}
    local important=false
    -- One outcome per flight. Count only actual aerial contact on a free grounded defender.
    for i=1,2 do
        local j=3-i
        local a,b,t=old[i],data[i],self.totals[i]
        local air=old[j]
        if self.eligible[j] and air.y and air.y>0 and (air.state==29 or air.state==30)
            and a.y==0 and a.hit==0 and a.guard==0 and (air.combo or 0)==0
            and not trade and not struck(j) then
            local blocked=starts(a.guard,b.guard)
            if blocked or struck(i) then
                t.aaChances=t.aaChances+1
                if blocked then t.jumpBlocks=t.jumpBlocks+1 else t.jumpHits=t.jumpHits+1 end
                self.eligible[j]=nil
                important=true
                event(i,blocked and "Blocked jump-in" or "Hit by jump-in")
            end
        end
    end
    -- One continuous attack state is one attempt. No verified move IDs yet.
    local function attacking(p) return p.state==29 or p.state==30 end
    for i=1,2 do
        local j=3-i
        local a,b,t=old[i],data[i],self.totals[i]
        local before,target=old[j],data[j]
        local move=self.moves[i]
        if attacking(b) and not attacking(a) and a.state~=nil then
            unresolved(t,move)
            move={start=n,ground=a.y==0,state=b.state}
            self.moves[i]=move
            t.attacks=t.attacks+1
            t.detailedAttempts=t.detailedAttempts+1
            event(i,"Attack started")
        end
        if move then
            -- Paired animation observed on captures and some combo follow-ups.
            -- Count it only once and wait for damage plus a hit/chain signal.
            local paired=b.state==37 and target.state==38
            if paired and not move.paired then
                move.paired=true
                t.throwPairs=t.throwPairs+1
                event(i,"Possible throw sequence")
            end
            local blocked=starts(before.guard,target.guard)
            local connected=struck(j) or (b.combo and a.combo
                and b.combo>a.combo and target.hp<before.hp)
            local interrupted=struck(i)
            if not move.result then
                if blocked then
                    move.result="Blocked"
                    t.blocked=t.blocked+1
                elseif connected then
                    move.result="Landed"
                    t.landed=t.landed+1
                    t.measuredHits=t.measuredHits+1
                    if move.paired then
                        t.throwHits=t.throwHits+1
                        event(i,"Damage on paired sequence")
                    end
                elseif (starts(a.stop,b.stop) and not interrupted) or target.hp<before.hp
                    or not target.guard or not b.stop then
                    -- Keep uncertainty provisional until the attempt actually ends.
                    move.unclear=true
                end
                if move.result then event(i,move.result) end
            end
            if connected and move.result=="Landed" then
                t.landedDamage=t.landedDamage+before.hp-target.hp
            end
            if interrupted or (not attacking(b) and not paired) then
                local recovery=interrupted and not trade and b.trade==1 and b.state==32
                    and a.y==0 and before.y==0 and (before.combo or 0)==0
                local attacker=self.totals[j]
                if recovery and move.result=="Blocked" then
                    attacker.blockPunishes=attacker.blockPunishes+1
                    category[j]="blockDamage"
                    event(j,"Possible block punish vs P"..i)
                elseif not move.result then
                    local clean=not move.unclear and not move.paired
                    if recovery and clean and move.ground then
                        attacker.punishes=attacker.punishes+1
                        t.punished=t.punished+1
                        t.whiffs=t.whiffs+1
                        t.recoveryWhiffs=t.recoveryWhiffs+1
                        category[j]="whiffDamage"
                        move.result="Estimated punished whiff"
                        event(j,"Possible whiff punish vs P"..i)
                    elseif interrupted then
                        t.interrupted=t.interrupted+1
                        move.result="Interrupted"
                    elseif clean and (b.state==0 or b.state==1 or b.state==3 or b.state==4
                        or b.state==15 or b.state==16) then
                        t.whiffs=t.whiffs+1
                        t.exitWhiffs=t.exitWhiffs+1
                        move.result="Estimated whiff"
                    else
                        unresolved(t,move)
                        move.result=move.unclear and "Unclear contact" or "Unclassified exit"
                    end
                end
                event(i,"State "..move.state.." / "..(n-move.start).." samples / "..move.result)
                self.moves[i]=nil
            end
        end
    end
    for i=1,2 do
        local a,b,t=old[i],data[i],self.totals[i]
        local j=3-i
        local attacker=self.totals[j]
        local damage=a.hp-b.hp
        if damage>0 then
            t.lost=t.lost+damage
            attacker.dealt=attacker.dealt+damage
            event(i,"HP -"..damage)
        end
        if starts(a.hit,b.hit) then
            t.hits=t.hits+1
            event(i,"Entered hitstun")
        end
        if starts(a.guard,b.guard) then
            t.blocks=t.blocks+1
            event(i,"Entered blockstun")
        end
        -- Candidate flags belong to the victim. Never infer a trade from the flag alone.
        if not trade and struck(i) and (old[j].combo or 0)==0 then
            if b.trade==1 then
                attacker.punishFlags=attacker.punishFlags+1
                t.punishTaken=t.punishTaken+1
                important=true
                event(j,"Possible Punish Counter")
            elseif b.counter==1 then
                attacker.counterHits=attacker.counterHits+1
                t.counterTaken=t.counterTaken+1
                important=true
                event(j,"Possible Counter Hit")
            end
        end
        -- Use pre-impact height so a launcher cannot classify its own victim.
        if trade then
            t.trades=t.trades+1
            event(i,"Possible trade")
        elseif self.eligible[i] and struck(i) and (old[j].combo or 0)==0 and a.y and a.y>0
            and a.guard==0 and b.guard==0 and old[j].y and old[j].hit==0
            and data[j].hp>=old[j].hp then
            important=true
            if old[j].y<=0 then
                category[j]="antiDamage"
                attacker.antiAir=attacker.antiAir+1
                attacker.aaChances=attacker.aaChances+1
                event(j,"Possible anti-air vs P"..i)
            else
                attacker.airToAir=attacker.airToAir+1
                event(j,"Possible air-to-air vs P"..i)
            end
        end
        -- Carry the opener category only across consecutive combo increments.
        local count=data[j].combo or 0
        local chain=self.chains[j]
        if count==0 or count<(old[j].combo or 0) then
            chain=nil
            self.chains[j]=nil
        end
        if damage>0 then
            if chain and count==chain.count+1 then
                chain.count=count
                chain.damage=chain.damage+damage
                if count==2 then
                    attacker.combos=attacker.combos+1
                    attacker.measuredCombos=attacker.measuredCombos+1
                    attacker.comboDamage=attacker.comboDamage+chain.damage
                else
                    attacker.comboDamage=attacker.comboDamage+damage
                end
                attacker.longest=math.max(attacker.longest,count)
                attacker.bestCombo=math.max(attacker.bestCombo,chain.damage)
                if chain.kind then attacker[chain.kind]=attacker[chain.kind]+damage end
            else
                local kind=category[j]
                if kind then attacker[kind]=attacker[kind]+damage end
                self.chains[j]=count==1 and {count=1,damage=damage,kind=kind} or nil
            end
        end
        if starts(a.y,b.y) then
            t.rises=t.rises+1
            event(i,"Left ground")
            self.eligible[i]=a.hit==0 and a.guard==0 and b.state~=32 and a.state~=32
        elseif starts(b.y,a.y) then
            event(i,"Returned to ground")
        end
        if not b.y or b.y<=0 or b.hit~=0 or b.guard~=0 or damage>0 or b.state==32 then
            self.eligible[i]=nil
        end
    end
    if #labels>0 then
        local frames={}
        for k=math.max(self.first,n-60),n do frames[#frames+1]=self.ring[index(k)] end
        table.insert(self.clips,{sample=n,important=important,events=labels,frames=frames})
        if #self.clips>512 then
            -- Reserve up to 128 older windows for airborne and counter interactions.
            local drop=1
            while drop<=128 and self.clips[drop].important do drop=drop+1 end
            if drop>128 then drop=1 end
            table.remove(self.clips,drop)
        end
    end
end

function Session:report()
    local history={}
    for n=math.max(1,self.samples-299),self.samples do
        history[#history+1]=self.ring[index(n)]
    end
    local spans,markers={},{}
    local span,last
    for _,clip in ipairs(self.clips) do
        markers[#markers+1]={sample=clip.sample,events=clip.events,important=clip.important}
        local first=clip.frames[1]
        if not span or first.segment~=span.segment or first.sample>last+1 then
            span={segment=first.segment,frames={}}
            spans[#spans+1]=span
            last=first.sample-1
        end
        for _,f in ipairs(clip.frames) do
            if f.sample>last then
                span.frames[#span.frames+1]=f
                last=f.sample
            end
        end
    end
    local function summary(t)
        local result={}
        for k,v in pairs(t) do result[k]=v end
        if t.whiffs>0 then result.punishedPercent=100*t.punished/t.whiffs end
        if t.aaChances>0 then result.aaPercent=100*t.antiAir/t.aaChances end
        if t.antiAir>0 then result.averageAntiDamage=t.antiDamage/t.antiAir end
        return result
    end
    return {history=history,clips=spans,markers=markers,events=self.events,
        p1=summary(self.totals[1]),p2=summary(self.totals[2])}
end
return Session


