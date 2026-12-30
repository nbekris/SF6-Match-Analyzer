-- Chronological aggregates. Keys identify a fixed side or ordered matchup.
local Lifetime={}
Lifetime.__index=Lifetime
local paths={"SF6Analyzer-lifetime-a.json","SF6Analyzer-lifetime-b.json"}

function Lifetime.name(m,i)
    local f=m.characters and m.characters["p"..i]
    return f and f.name or "P"..i
end
local function side()
    return {wins=0,losses=0,perfect=0,rounds=0,streak=0,bestStreak=0}
end
function Lifetime.add(g,m)
    g=g or {count=0,played=0,totals={side(),side()},names={}}
    g.count=g.count+1
    g.played=g.played+#m.rounds
    for i,t in ipairs(g.totals) do
        local name=Lifetime.name(m,i)
        if g.count==1 then g.names[i]=name
        elseif g.names[i]~=name then g.names[i]="P"..i end
        for k,n in pairs(m.overall[i]) do
            if type(n)=="number" then
                if k=="bestCombo" or k=="longest" then t[k]=math.max(t[k] or 0,n)
                else t[k]=(t[k] or 0)+n end
            end
        end
        if m.winner==i then
            t.wins=t.wins+1
            t.streak=t.streak+1
            t.bestStreak=math.max(t.bestStreak,t.streak)
        else
            if m.winner==3-i then t.losses=t.losses+1 end
            t.streak=0
        end
        t.rounds=t.rounds+m.wins[i]
        for _,r in ipairs(m.rounds) do
            if r.winner==i and r.perfect then t.perfect=t.perfect+1 end
        end
    end
    return g
end

local function read(path)
    local ok,d=pcall(function() return json.load_file(path) end)
    if not ok or type(d)~="table" or d.schema~=1 or type(d.last)~="number"
        or type(d.groups)~="table" or not d.groups["*|*"] then return end
    for k,g in pairs(d.groups) do
        if type(k)~="string" or type(g)~="table" or type(g.names)~="table"
            or type(g.totals)~="table" or type(g.count)~="number" or g.count<1
            or type(g.played)~="number" or g.played<g.count then return end
        for i=1,2 do
            local t=g.totals[i]
            if type(t)~="table" or type(g.names[i])~="string" then return end
            for _,field in ipairs({"wins","losses","rounds","perfect","streak","bestStreak"}) do
                if type(t[field])~="number" then return end
            end
        end
    end
    return d
end
function Lifetime:save()
    -- Verify the spare before refreshing the previously good copy.
    self.unsaved=true
    for _,slot in ipairs({3-self.slot,self.slot}) do
        local ok,result=pcall(json.dump_file,paths[slot],self.data)
        local d=ok and result~=false and read(paths[slot])
        if not d or d.last~=self.data.last or d.groups["*|*"].count~=self.data.groups["*|*"].count then return end
        self.slot=slot
    end
    self.unsaved=false
end
function Lifetime:sync(archive)
    local d=self.data
    if archive.sequence<=d.last then return end
    local before=d.last
    for i=math.max(1,#archive.matches-archive.sequence+d.last+1),#archive.matches do
        local m=archive.matches[i]
        local id=archive.sequence-#archive.matches+i
        local a,b=Lifetime.name(m,1),Lifetime.name(m,2)
        for _,key in ipairs({"*|*",a.."|*","*|"..b,a.."|"..b}) do
            d.groups[key]=Lifetime.add(d.groups[key],m)
        end
        d.last=id
    end
    if d.last>before then self:save() end
end
function Lifetime.new(archive)
    local self=setmetatable({slot=2,data={schema=1,last=0,groups={}}},Lifetime)
    local copies=0
    for i,path in ipairs(paths) do
        local d=read(path)
        if d then
            if d.last>self.data.last then self.data=d; self.slot=i; copies=1
            elseif d.last==self.data.last then copies=copies+1 end
        end
    end
    self:sync(archive)
    if self.data.last>0 and copies<2 and self.unsaved==nil then self:save() end
    -- A repaired history copy can be one generation behind the lifetime store.
    if archive.sequence<self.data.last then
        for i,m in ipairs(archive.matches) do
            m.archiveId=m.archiveId or archive.sequence-#archive.matches+i
        end
        archive.sequence=self.data.last
    end
    return self
end
function Lifetime:get(a,b)
    return self.data.groups[(a=="" and "*" or a).."|"..(b=="" and "*" or b)]
end
function Lifetime:fighters(i)
    local out={}
    for k in pairs(self.data.groups) do
        local a,b=k:match("^([^|]+)|([^|]+)$")
        if i==1 and b=="*" and a~="*" then out[#out+1]=a end
        if i==2 and a=="*" and b~="*" then out[#out+1]=b end
    end
    table.sort(out)
    return out
end
return Lifetime
