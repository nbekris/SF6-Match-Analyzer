local Combat=require("SF6Analyzer.Combat")
local Lifetime=require("SF6Analyzer.Lifetime")
local Career={}
Career.__index=Career
local pages={"OVERVIEW","OFFENSE","NEUTRAL","DEFENSE","RATES","COMBAT"}
local rows={
    {{"Win rate","winRate"},{"Wins","wins"},{"Losses","losses",true},
     {"Rounds won","rounds"},{"Perfect KOs","perfect"},{"Perfect rate","perfectRate"},{"Win streak","streak"},{"Best streak","bestStreak"}},
    {{"Damage dealt","dealt"},{"Avg per match","average"},{"Combos","combos"},
     {"Best combo","bestCombo"},{"Longest combo","longest"},{"Counter hits","counterHits"},{"Punish counters","punishFlags"}},
    {{"Whiff punishes","punishes"},{"Whiff punish rate","conversion"},{"Whiff punish dmg","whiffDamage"},
     {"Block punishes","blockPunishes"},{"Anti-airs","antiAir"},{"AA rate (est.)","aaRate"},
     {"Anti-air damage","antiDamage"},{"Air-to-airs","airToAir"}},
    {{"Blocks","blocks"},{"Damage taken","lost",true},{"Avg damage taken","avgLost",true},{"Whiffs (est.)","whiffs",true},
     {"Whiffs punished","punished",true},{"Counter hits taken","counterTaken",true},{"Punishes taken","punishTaken",true}},
    {{"Round win rate","roundRate",false,"%"},{"Attack success","attackRate",false,"%"},
     {"Whiff rate","whiffRate",true,"%"},{"Whiffs punished %","punishedRate",true,"%"},
     {"Dmg per round","roundDamage",false,"avg"},{"Avg AA dmg","avgAA",false,"avg"},
     {"Avg whiff punish","avgWhiff",false,"avg"},{"Avg block punish","avgBlock",false,"avg" }},
    Combat.rows
}
local name=Lifetime.name
local function avg(n,d)
    if d and d>0 then return math.floor((n or 0)/d+0.5) end
end
local function pct(n,d)
    if d and d>0 then return 100*(n or 0)/d end
end
local periods={"ALL SAVED MATCHES","LAST 5","LAST 10","LAST 25","LAST 50","THIS SESSION","LIFETIME"}
local limits={50,5,10,25,50,50}
function Career.new(sessionStart,lifetime)
    return setmetatable({filters={"",""},period=lifetime and 7 or 1,lifetime=lifetime,sessionStart=sessionStart or 0},Career)
end
function Career:build(matches)
    local g
    if self.period==7 then
        g=self.lifetime:get(self.filters[1],self.filters[2])
    else
        local selected={}
        for j=#matches,1,-1 do
            local m=matches[j]
            if self.period==6 and (m.archiveId or 0)<=self.sessionStart then break end
            if (self.filters[1]=="" or name(m,1)==self.filters[1]) and
               (self.filters[2]=="" or name(m,2)==self.filters[2]) then
                selected[#selected+1]=m
                if #selected>=limits[self.period] then break end
            end
        end
        for j=#selected,1,-1 do g=Lifetime.add(g,selected[j]) end
    end
    if not g then return end
    -- Derived values never enter stored counters.
    local totals,labels={{},{}},{}
    local names,count,played=g.names,g.count,g.played
    for i,t in ipairs(totals) do
        for k,n in pairs(g.totals[i]) do t[k]=n end
    end
    for i,t in ipairs(totals) do
        for k,n in pairs(Combat.metrics(t)) do t[k]=n end
        t.roundRate=pct(t.rounds,played)
        t.attackRate=pct(t.landed,t.attacks)
        t.whiffRate=pct(t.whiffs,t.attacks)
        t.punishedRate=pct(t.punished,t.whiffs)
        t.roundDamage=avg(t.dealt,played)
        t.avgAA=avg(t.antiDamage,t.antiAir)
        t.avgWhiff=avg(t.whiffDamage,t.punishes)
        t.avgBlock=avg(t.blockDamage,t.blockPunishes)
        labels[i]=names[i] or "P"..i
        t.perfectRate=pct(t.perfect,played)
        t.winRate=pct(t.wins,t.wins+t.losses)
        t.aaRate=pct(t.antiAir,t.aaChances)
        t.conversion=pct(t.punishes,totals[3-i].whiffs)
        t.average=math.floor((t.dealt or 0)/count+0.5)
        t.avgLost=math.floor((t.lost or 0)/count+0.5)
    end
    if labels[1]==labels[2] then
        for i=1,2 do labels[i]=labels[i].." P"..i end
    end
    return {id="career",phase="Match complete",rounds={},wins={totals[1].wins,totals[2].wins},
        session={totals=totals},career={period=periods[self.period],count=count,labels=labels,rows=rows,pages=pages,view=1}}
end
function Career:panel(matches,overlay,trends)
    if not imgui.tree_node("Career statistics") then return end
    imgui.text("Combat averages for landed attacks and combos use v1.2.2+ samples only.")
    imgui.text("Whiffs are estimates. Historical attempts may lack outcomes.")
    imgui.text("Lifetime includes imported and new matches. Other periods use recent history.")
    if self.lifetime and imgui.tree_node("Character profiles") then
        self.side=self.side or 1
        if imgui.button("Profile side: P"..self.side.." (change)") then self.side=3-self.side end
        local i=self.side
        imgui.text("Select a fighter to open lifetime stats. Use the opposite filter for matchups.")
        for _,fighter in ipairs(self.lifetime:fighters(i)) do
            local g=self.lifetime:get(i==1 and fighter or "",i==2 and fighter or "")
            local t=g.totals[i]
            local rate=pct(t.wins,t.wins+t.losses)
            local label=string.format("%s  |  %d played  |  %d W  %d L  |  %s wins",
                fighter,g.count,t.wins,t.losses,rate and string.format("%.1f%%",rate) or "--")
            if imgui.button(label) then
                self.period=7
                self.filters[i],self.filters[3-i]=fighter,""
                overlay:close()
                overlay.preview=self:build(matches)
            end
            imgui.text(string.format("%.1f%% perfect rounds  |  %d avg damage taken",pct(t.perfect,g.played),avg(t.lost,g.count)))
            if trends then trends:profile(matches,self.lifetime,i,fighter) end
        end
        imgui.tree_pop()
    end
    if imgui.button("Period: "..periods[self.period]) then self.period=self.period%(self.lifetime and #periods or 6)+1 end
    for i=1,2 do
        local options,seen={},{}
        if self.period==7 then
            options=self.lifetime:fighters(i)
            for _,n in ipairs(options) do seen[n]=true end
        end
        if self.period~=7 then
            for _,m in ipairs(matches) do
                local n=name(m,i)
                if not seen[n] then options[#options+1]=n; seen[n]=true end
            end
        end
        table.sort(options)
        local selected=self.filters[i]
        if not seen[selected] then selected=""; self.filters[i]="" end
        if imgui.button("P"..i.." fighter: "..(selected=="" and "All" or selected)) then
            local idx=0
            for j,n in ipairs(options) do if n==selected then idx=j end end
            self.filters[i]=options[idx+1] or ""
        end
    end
    local v=self:build(matches)
    if v then
        imgui.text("Rates use combined counts. Missing opportunities show --.")
        if imgui.button("Open career dashboard ("..v.career.count.." matches)") then
            overlay:close()
            overlay.preview=v
        end
        imgui.text("F5 opens or closes. F6 / F7 or F9 changes page. F8 exits.")
        imgui.text("Win rate excludes unscored matches. Whiff punish rate uses opponent whiffs.")
    else imgui.text("No saved matches for this matchup.") end
    imgui.tree_pop()
end
return Career
