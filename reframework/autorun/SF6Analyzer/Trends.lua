local Combat=require("SF6Analyzer.Combat")
-- Only detailed history provides ordering for consecutive, disjoint windows.
local Career=require("SF6Analyzer.Career")
local Lifetime=require("SF6Analyzer.Lifetime")
local Trends={}
Trends.__index=Trends
local sizes={3,5,10,25}
local pages={"OVERVIEW","OFFENSE","NEUTRAL","DEFENSE","COMBAT"}
-- Label, counter, lower is better, unit, directional comparison disabled.
local rows={
    {{"Win rate","winRate",false,"%"},{"Round win rate","roundRate",false,"%"},
     {"Perfect rate","perfectRate",false,"%"},{"Avg damage taken","avgLost",true},
     {"Attack success","attackRate",false,"%"},{"Whiffs (est.)","whiffs",true}},
    {{"Avg dealt","average"},{"Dmg per round","roundDamage",false,"avg"},
     {"Best combo","bestCombo"},{"Longest combo","longest"},{"Combos","combos",false,nil,true},
     {"Counter hits","counterHits"},{"Punish counters","punishFlags"},{"Attempts","attacks",false,nil,true}},
    {{"Whiff punishes","punishes"},{"Whiff punish rate","conversion",false,"%"},
     {"Avg whiff punish","avgWhiff",false,"avg"},{"Block punishes","blockPunishes"},
     {"Anti-airs","antiAir"},{"AA rate (est.)","aaRate",false,"%"},{"Avg AA dmg","avgAA",false,"avg"}},
    {{"Avg damage taken","avgLost",true},{"Blocks","blocks",false,nil,true},
     {"Whiff rate","whiffRate",true,"%"},{"Whiffs punished","punished",true},
     {"Punished rate","punishedRate",true,"%"},{"Counters taken","counterTaken",true},
     {"Punishes taken","punishTaken",true }},
    Combat.rows
}
function Trends.new()
    return setmetatable({side=1,fighter="",opponent="",size=1},Trends)
end
local function selectMatches(matches,side,fighter,opponent)
    local list={}
    for _,m in ipairs(matches) do
        if (fighter=="" or Lifetime.name(m,side)==fighter)
            and (opponent=="" or Lifetime.name(m,3-side)==opponent) then
            list[#list+1]=m
        end
    end
    return list
end
local function window(list,first,size,side)
    local subset,ids={},{}
    for j=first,first+size-1 do
        subset[#subset+1]=list[j]
        ids[#ids+1]=list[j].archiveId or list[j].id
    end
    local pair=Career.new():build(subset).session.totals
    local t=pair[side]
    t.opponentWhiffs=pair[3-side].whiffs
    t.played=0
    for _,m in ipairs(subset) do t.played=t.played+#m.rounds end
    return t,ids
end
local rates={
    winRate={"wins","decided"},roundRate={"rounds","played"},perfectRate={"perfect","played"},
    attackRate={"landed","attacks"},coverage={"classified","attacks"},
    classifiedRate={"landed","classified"},blockRate={"blocked","classified"},
    interruptRate={"interrupted","detailedAttempts"},whiffRate={"whiffs","attacks"},
    aaRate={"antiAir","aaChances"},conversion={"punishes","opponentWhiffs"},punishedRate={"punished","whiffs"}
}
local function fraction(t,k)
    local r=rates[k]
    if not r then return end
    local d=r[2]=="decided" and t.wins+t.losses or t[r[2]]
    return d and d>0 and string.format("%d/%d",t[r[1]] or 0,d) or "--"
end
local attackStats={attackRate=true,classifiedRate=true,blockRate=true,whiffs=true,whiffRate=true,
    punishedRate=true,avgHit=true,interruptRate=true,punished=true}
local function opportunities(t,k)
    if k=="avgHit" then return t.measuredHits or 0 end
    if k=="avgCombo" then return t.measuredCombos or 0 end
    if k=="avgPunish" then return t.punishCount end
    if k=="interruptRate" then return t.detailedAttempts or 0 end
    if k=="coverage" or k=="attackRate" or k=="whiffRate" then return t.attacks or 0 end
    if k=="classifiedRate" or k=="blockRate" then return t.classified end
    if k=="aaRate" then return t.aaChances end
    if k=="conversion" then return t.opponentWhiffs end
    if k=="punishedRate" then return t.whiffs end
    if k=="avgAA" then return t.antiAir end
    if k=="avgWhiff" then return t.punishes end
end
function Trends:build(matches)
    local list=selectMatches(matches,self.side,self.fighter,self.opponent)
    local n=sizes[self.size]
    if #list<2*n then return nil,string.format("Need %d matching results. Found %d.",2*n,#list) end
    local a,older=window(list,#list-2*n+1,n,self.side)
    local b,newer=window(list,#list-n+1,n,self.side)
    local report={side=self.side,fighter=self.fighter,opponent=self.opponent,size=n,
        previousIds=older,recentIds=newer,previous=a,recent=b,changes={},fractions=self.fractions or false}
    for _,page in ipairs(rows) do
        for _,row in ipairs(page) do
            local k=row[2]
            local x,y=a[k],b[k]
            local na,nb=opportunities(a,k),opportunities(b,k)
            local item={unit=row[4]=="%" and "percentage points" or "value",
                previousOpportunities=na,recentOpportunities=nb,lowSample=na and nb and math.min(na,nb)<5}
            item.previousFraction=fraction(a,k)
            item.recentFraction=fraction(b,k)
            item.lowCoverage=attackStats[k] and math.min(a.coverage or 0,b.coverage or 0)<90 or false
            item.partial=(k=="interruptRate" or k=="avgHit" or k=="avgCombo") and (a.legacyAttempts+b.legacyAttempts>0)
            item.lowConfidence=item.lowSample or item.lowCoverage or item.partial or false
            if x and y then
                local delta=y-x
                if row[4]=="%" then delta=tonumber(string.format("%.1f",delta)) end
                item.delta=delta
                item.direction=delta==0 and "unchanged" or row[5] and "neutral" or
                    ((delta>0)~=(row[3]==true) and "improved" or "declined")
            else item.direction="unavailable" end
            report.changes[k]=item
        end
    end
    local title="P"..self.side.."  "..(self.fighter=="" and "ALL" or self.fighter)
    local scope=self.opponent=="" and "ALL OPPONENTS" or "VS "..self.opponent
    return {id="trends",phase="Match complete",rounds={},wins={a.wins,b.wins},trend=report,
        session={totals={a,b}},career={period=scope,count=n,labels={"PREVIOUS","RECENT"},
        title=title,rows=rows,pages=pages,view=1}}
end
function Trends:open(matches,overlay)
    local v,msg=self:build(matches)
    if not v then return msg end
    overlay:close()
    overlay.preview=v
end
function Trends:export(matches,version)
    local v,msg=self:build(matches)
    if not v then return msg end
    local file="SF6Analyzer-trends-v122.json"
    local ok,result=pcall(json.dump_file,file,{version=version,trends=v.trend})
    return ok and result~=false and "Saved reframework/data/"..file or "Could not export trends"
end
local function choose(label,selected,matches,side)
    local options,seen={},{}
    for _,m in ipairs(matches) do
        local n=Lifetime.name(m,side)
        if not seen[n] then options[#options+1]=n;seen[n]=true end
    end
    table.sort(options)
    if imgui.button(label..": "..(selected=="" and "All" or selected)) then
        if selected=="" then return options[1] or "" end
        for i,n in ipairs(options) do if selected==n then return options[i+1] or "" end end
        return ""
    end
    return selected
end
function Trends:panel(matches,overlay)
    if not imgui.tree_node("Performance trends") then return end
    if imgui.button("Compare P"..self.side.." (change side)") then
        self.side=3-self.side
        self.fighter,self.opponent="",""
    end
    local f=choose("Your fighter",self.fighter,matches,self.side)
    if f~=self.fighter then self.fighter=f; self.opponent="" end
    self.opponent=choose("Opponent",self.opponent,selectMatches(matches,self.side,f,""),3-self.side)
    local n=sizes[self.size]
    if imgui.button("Previous "..n.." vs latest "..n) then self.size=self.size%#sizes+1 end
    if imgui.button(self.fractions and "Show percentages" or "Show rate fractions") then self.fractions=not self.fractions end
    local v,msg=self:build(matches)
    if v then
        imgui.text("* Fewer than 5 samples, coverage below 90%, or partial history. Whiffs estimated.")
        imgui.text(string.format("Legacy attempts: %d -> %d. Interruptions and hit/combo averages use new data only.",v.trend.previous.legacyAttempts,v.trend.recent.legacyAttempts))
        if imgui.button("Open trends dashboard") then self:open(matches,overlay) end
        imgui.text("F4 toggles trends. F6/F7 or F9 changes page. F8 exits.")
        imgui.text("Change = recent minus previous. Green means better. pp = percentage points.")
        if imgui.tree_node("Rate sample sizes") then
            local seen={}
            for _,page in ipairs(rows) do
                for _,r in ipairs(page) do
                    local k=r[2]
                    if rates[k] and not seen[k] then
                        seen[k]=true
                        imgui.text(r[1].."   "..fraction(v.trend.previous,k).."  ->  "..fraction(v.trend.recent,k))
                    end
                end
            end
            imgui.tree_pop()
        end
    else imgui.text(msg) end
    imgui.tree_pop()
end
function Trends:profile(matches,lifetime,i,fighter)
    local list=selectMatches(matches,i,fighter,"")
    local form,wins,decided={},0,0
    for j=math.max(1,#list-9),#list do
        local w=list[j].winner
        form[#form+1]=w==i and "W" or w==3-i and "L" or "?"
        if j>#list-5 and (w==1 or w==2) then
            decided=decided+1
            if w==i then wins=wins+1 end
        end
    end
    imgui.text("Recent (newest right): "..(#form>0 and table.concat(form," ") or "--"))
    local t=lifetime:get(i==1 and fighter or "",i==2 and fighter or "").totals[i]
    imgui.text(string.format("Current streak %d  |  Best %d  |  Last 5 win rate %s",t.streak,t.bestStreak,
        decided>0 and string.format("%.1f%%",100*wins/decided) or "--"))
    if imgui.tree_node("Lifetime matchups##"..i..fighter) then
        for _,opp in ipairs(lifetime:fighters(3-i)) do
            local g=lifetime:get(i==1 and fighter or opp,i==2 and fighter or opp)
            if g then
                local a=g.totals[i]
                local d=a.wins+a.losses
                local pct=d>0 and string.format("%.1f%%",100*a.wins/d) or "--"
                imgui.text(string.format("%s   %d played  |  %d W  %d L  |  %s  |  %.0f avg taken",
                    opp,g.count,a.wins,a.losses,pct,a.lost/g.count))
                if imgui.button("Compare vs "..opp.."##"..i..fighter) then
                    self.side,self.fighter,self.opponent=i,fighter,opp
                    self.notice="Selected "..fighter.." vs "..opp.." in Performance trends"
                end
            end
        end
        imgui.tree_pop()
    end
end
return Trends
