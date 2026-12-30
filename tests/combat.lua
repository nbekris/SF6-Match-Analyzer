package.path="reframework/autorun/?.lua;"..package.path
local Session=require("SF6Analyzer.Session")
local Combat=require("SF6Analyzer.Combat")
local s=Session.new()
local function p(state,hp,combo,hit,stop,guard)
    return {state=state,hp=hp or 10000,combo=combo or 0,hit=hit or 0,stop=stop or 0,guard=guard or 0,y=0}
end
local function push(a,b) s:push({a,b or p(0)}) end
local function begin()
    s:boundary()
    push(p(0))
    push(p(30))
end
begin()
for i=1,85 do push(p(37),p(38)) end
push(p(37,nil,1),p(38,7700))
push(p(0,nil,1),p(0,7700))
local t=s.totals[1]
assert(t.throwHits==1 and t.throwPairs==1 and t.landedDamage==2300)
begin()
push(p(32,9700,0,1))
begin()
push(p(0,nil,nil,nil,1))
begin()
begin()
push(p(0))
begin()
push(p(0),p(0,nil,nil,nil,nil,1))
begin()
push(p(30,nil,1),p(32,9700,0,1))
push(p(30,nil,2),p(32,9500,0,1))
push(p(30,nil,3),p(32,9300,0,1))
s:boundary()
local m=Combat.metrics(t)
assert(t.attacks==7 and t.interrupted==1 and t.unresolved==2 and t.cutShort==1 and t.unclear==1)
assert(m.classified==5 and t.blocked==1 and t.exitWhiffs==1 and t.landed==2)
assert(m.avgHit==1500 and m.avgCombo==700 and m.classifiedRate==40 and m.blockRate==20)
local old={attacks=10,landed=3,blocked=2,whiffs=2,combos=6}
assert(not Combat.metrics(old).avgHit and not Combat.metrics(old).interruptRate)
local function match(a) return {overall={a,{}},rounds={},wins={0,0}} end
local v=require("SF6Analyzer.Career").new():build({match(old),match(t)})
local a=v.session.totals[1]
assert(a.legacyAttempts==10 and a.avgHit==1500 and a.avgCombo==700 and a.classified==12)
assert(a.interruptRate==100/7 and not old.interrupted and not t.avgHit)
local tr=require("SF6Analyzer.Trends").new()
tr.fractions=true
local x=tr:build({match(old),match(old),match(old),match(t),match(t),match(t)}).trend
assert(x.changes.avgHit.direction=="unavailable" and x.changes.avgHit.partial)
assert(x.changes.coverage.previousFraction=="21/30" and x.changes.attackRate.lowConfidence)
assert(Combat.metrics({punishes=2,blockPunishes=1,whiffDamage=2400,blockDamage=600}).avgPunish==1000)
print("Delayed hit, outcomes, chain damage, mixed history and confidence checks passed")
