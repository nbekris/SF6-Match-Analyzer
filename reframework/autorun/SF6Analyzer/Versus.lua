local Session=require("SF6Analyzer.Session")
local Versus={}
Versus.__index=Versus

function Versus.new(target)
    return setmetatable({target=target or 2,session=Session.new(),trace={},past={},
        characters={},tick=0,phase="Waiting for activity",rounds={},wins={0,0},id=1},Versus)
end

function Versus:record(reason,d)
    local x={tick=self.tick,match=self.id,phase=self.phase,reason=reason}
    if d then
        for _,k in ipairs({"round","clock","fight","ended","timerState","reset","afterReset","win","score","systemTimer"}) do
            x[k]=d[k]
        end
        x.hp1,x.hp2=d[1].hp,d[2].hp
        x.death1,x.death2=d[1].death,d[2].death
    end
    table.insert(self.trace,x)
    if #self.trace>1500 then table.remove(self.trace,1) end
end

function Versus:summary()
    return {characters=self.characters,id=self.id,wins=self.wins,winner=self.winner,phase=self.phase,
        rounds=self.rounds,overall=self.session.totals,target=self.target}
end

function Versus:finish(reason,d)
    local r=self.current
    if not r then return end
    r.reason=reason
    r.finish=self.tick
    r.endHp={d[1].hp,d[2].hp}
    r.timeLeft=d.clock
    local a,b=d[1].hp,d[2].hp
    if reason=="Time out" then
        local x,y=d[1].maxHp,d[2].maxHp
        if x and y and x>0 and y>0 then a,b=a*y,b*x
        else a,b=nil,nil end
    end
    if (reason=="KO" or reason=="Time out") and a then
        r.winner=a==b and 0 or (a>b and 1 or 2)
        if r.winner>0 then
            local i=r.winner
            r.perfect=d[i].maxHp and d[i].hp==d[i].maxHp and r.totals[i].lost==0 or false
            self.wins[r.winner]=self.wins[r.winner]+1
            if self.wins[r.winner]>=self.target then self.winner=r.winner end
        end
    end
    self.phase=self.winner and "Match complete" or "Between rounds"
    self:record(reason,d)
    if self.roundSession then self.roundSession:boundary() end
    self.current,self.roundSession=nil,nil
    self.session:boundary()
end

-- Retain scalar identities from live play only. Retry missing slots independently.
local function capture(v,d)
    for i=1,2 do
        local p=d[i]
        local key="p"..i
        local known=v.characters[key]
        if p.characterId and (not known or (not known.name and p.characterName)) then
            v.characters[key]={id=p.characterId,name=p.characterName}
        end
    end
end

function Versus:start(d)
    if self.phase=="Match complete" then
        table.insert(self.past,self:summary())
        if #self.past>8 then table.remove(self.past,1) end
        self.id=self.id+1
        self.winner=nil
        self.wins,self.rounds,self.session={0,0},{},Session.new()
    end
    if #self.rounds==0 then self.characters={} end
    capture(self,d)
    self.roundSession=Session.new()
    self.current={raw=d.round,start=self.tick,totals=self.roundSession.totals}
    table.insert(self.rounds,self.current)
    self.phase="Round active"
    self:record(d.fight==4 and "Fight active" or "Activity",d)
end

local function alive(d)
    return d and d[1].hp>0 and d[2].hp>0
end
local function attacking(p) return p.state==29 or p.state==30 end

function Versus:push(d)
    self.tick=self.tick+1
    local prev=self.prev
    if not d or not d[1].hp or not d[2].hp then
        if prev then
            self:record("Slots unavailable",prev)
            self.session:boundary()
            if self.roundSession then self.roundSession:boundary() end
        end
        self.prev=nil
        return
    end
    self.prev=d
    if self.current and (d.fight==4 or d.fight==nil) then capture(self,d) end
    local changed=prev and d.round~=prev.round
    if not prev or changed or self.tick%120==0 or d.fight~=prev.fight or d.ended~=prev.ended
        or d.timerState~=prev.timerState or d.reset~=prev.reset or d.afterReset~=prev.afterReset
        or d.win~=prev.win or d.score~=prev.score or d[1].death~=prev[1].death or d[2].death~=prev[2].death then
        self:record("Signals",d)
    end
    -- Observed in offline Versus: 4 active, 5 KO, 6 intermission, 7 results.
    -- Let the engine correct a mismatched user rounds-to-win setting.
    if d.fight==6 or d.fight==7 then
        if self.current then self:finish("Round transition",d) end
        if #self.rounds>0 and (not prev or prev.fight~=d.fight) then
            self.winner=nil
            if d.fight==7 then
                if self.wins[1]~=self.wins[2] then
                    self.winner=self.wins[1]>self.wins[2] and 1 or 2
                end
                self.phase="Match complete"
            else
                self.phase="Between rounds"
            end
            self:record(self.phase,d)
        end
        return
    end
    if self.current and (d.round~=self.current.raw or d.reset==1 and prev and prev.reset~=1 and alive(d)) then
        self:finish("Round transition",prev or d)
        return
    end
    if not self.current and d.fight==4 and alive(d) and d.reset~=1 and (not prev or prev.fight~=4 or changed or self.phase=="Waiting for activity") then
        self:start(d)
        self.session:push(d)
        self.roundSession:push(d)
        return
    end
    if not prev then return end
    local countdown=d.clock and prev.clock and prev.clock>d.clock and prev.clock>0
    if not self.current then
        if d.fight and d.fight>=0 and d.fight<=7 then return end
        if changed or not alive(prev) or prev.reset==1 or prev.ended==1 then return end
        local action=(attacking(d[1]) and not attacking(prev[1])) or (attacking(d[2]) and not attacking(prev[2]))
        local damage=d[1].hp<prev[1].hp or d[2].hp<prev[2].hp
        if not (action or (countdown and d.clock>0) or (damage and alive(d))) then return end
        if d.reset==1 or d.ended==1 then return end
        self:start(prev)
        self.session:push(prev)
        self.roundSession:push(prev)
    end
    self.session:push(d)
    self.roundSession:push(d)
    if not alive(d) then self:finish("KO",d)
    elseif countdown and d.clock==0 then self:finish("Time out",d) end
end
return Versus

