-- Compute ratios on aggregated counts only. Missing samples stay unavailable.
local Combat={}
Combat.rows={
    {"Coverage","coverage",false,"%",true},
    {"Classified success","classifiedRate",false,"%"},
    {"Blocked rate","blockRate",false,"%",true},
    {"Interrupted rate","interruptRate",true,"%"},
    {"Dmg per landed","avgHit",false,"avg"},
    {"Avg combo dmg","avgCombo",false,"avg"},
    {"Avg punish dmg","avgPunish",false,"avg"}
}
local function ratio(n,d)
    if d and d>0 then return 100*(n or 0)/d end
end
local function avg(n,d)
    if n and d and d>0 then return math.floor(n/d+0.5) end
end
function Combat.metrics(t)
    local total=t.attacks or 0
    local known=(t.landed or 0)+(t.blocked or 0)+(t.whiffs or 0)+(t.interrupted or 0)
    local punishes=(t.punishes or 0)+(t.blockPunishes or 0)
    local damage=t.whiffDamage and t.blockDamage and t.whiffDamage+t.blockDamage
    return {classified=known,legacyAttempts=math.max(0,total-(t.detailedAttempts or 0)),
        unclassified=math.max(0,total-known),estimatedWhiffs=t.whiffs,
        coverage=ratio(known,total),classifiedRate=ratio(t.landed,known),
        blockRate=ratio(t.blocked,known),interruptRate=ratio(t.interrupted,t.detailedAttempts),
        avgHit=avg(t.landedDamage,t.measuredHits),avgCombo=avg(t.comboDamage,t.measuredCombos),
        punishCount=punishes,avgPunish=avg(damage,punishes)}
end
function Combat.pair(t)
    if t and t[1] and t[2] then return {Combat.metrics(t[1]),Combat.metrics(t[2])} end
end
function Combat.groups(groups)
    local out={}
    for k,g in pairs(groups) do out[k]=Combat.pair(g.totals) end
    return out
end
return Combat
