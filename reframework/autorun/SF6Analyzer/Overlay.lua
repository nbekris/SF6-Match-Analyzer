-- Passive results panel. Coordinates use a 530 x 454 design grid.
local Overlay={}
Overlay.__index=Overlay
local pink,blue,white,gold=0xff9630ff,0xffffbd12,0xfffcf7ff,0xff38ddff
local pages={"COMPACT","OFFENSE","NEUTRAL","DEFENSE"}
local rowsByView={
    {{"Damage dealt","dealt"},{"Best combo","bestCombo"},{"Punish counters","punishFlags"},
     {"Whiff punishes","punishes"},{"Block punishes","blockPunishes"},{"Anti-airs","antiAir"}},
    {{"Damage dealt","dealt"},{"Combos","combos"},{"Best combo","bestCombo"},
     {"Longest combo","longest"},{"Counter hits","counterHits"},{"Punish counters","punishFlags"}},
    {{"Whiff punishes","punishes"},{"Whiff punish dmg","whiffDamage"},{"Block punishes","blockPunishes"},
     {"Block punish dmg","blockDamage"},{"Anti-airs","antiAir"},{"Anti-air damage","antiDamage"},{"Air-to-airs","airToAir"},{"AA rate (est.)","aaChances"}},
    {{"Blocks","blocks"},{"Whiffs","whiffs",true},{"Whiffs punished","punished",true},
     {"Counter hits taken","counterTaken",true},{"Punishes taken","punishTaken",true},{"Damage taken","lost",true}}
}
local widths={19,28,37,61,44,74,61,18,33,33,35,42,22,33,23,43,44,29,44,43,49,44,44,41,43,43,29,24,42,42,42,45,74,49,46,46,47,43,41,46,47,23,45,49,42,54,51,46,46,45,47,44,47,47,49,69,48,48,41,35,43,35,42,42,23,44,44,43,44,43,30,44,44,22,22,45,21,67,44,44,44,44,33,41,29,44,44,62,45,43,37,36,20,36,49}
local function clamp(n,lo,hi,default)
    return type(n)=="number" and math.max(lo,math.min(hi,math.floor(n))) or default
end
local function number(n)
    local str=tostring(math.floor(n))
    return (str:reverse():gsub("(%d%d%d)","%1,"):reverse():gsub("^,",""))
end
local config="SF6Analyzer-overlay.json"
local function screen()
    local sm=sdk.get_native_singleton("via.SceneManager")
    local view=sdk.call_native_func(sm,sdk.find_type_definition("via.SceneManager"),"get_MainView")
    local size=view:call("get_WindowSize")
    return size.w or size.x or size.width, size.h or size.y or size.height
end


function Overlay.new()
    local o=setmetatable({enabled=true,keys={},fonts={},scale=1,names={"",""},manual=false,view=1,right=false,dx=0,dy=0,opacity=96},Overlay)
    local ok,c=pcall(function() return json.load_file(config) end)
    if ok and type(c)=="table" then
        if type(c.scale)=="number" and c.scale>=1 and c.scale<=4 then o.scale=math.floor(c.scale) end
        o.manual=c.manual==true
        o.enabled=c.enabled~=false
        o.view=clamp(c.view,1,4,c.detail and 2 or 1)
        o.right=c.right==true
        o.dx=clamp(c.dx,-500,500,0)
        o.dy=clamp(c.dy,-500,500,0)
        o.opacity=clamp(c.opacity,60,100,96)
        for i=1,2 do
            if type(c.names)=="table" and type(c.names[i])=="string" then o.names[i]=c.names[i] end
        end
    end
    if imgui.load_font then
        for _,base in ipairs({16,20,24}) do
            for _,pt in ipairs({16,20,24,32,48,54}) do
                local size=math.floor(base*pt/16)
                if not o.fonts[size] then
                    local good,font=pcall(imgui.load_font,"BarlowCondensed-ExtraBoldItalic.ttf",size)
                    if good and font then o.fonts[size]=font end
                end
            end
        end
    end
    return o
end

function Overlay:close()
    self.match=nil
    self.entry,self.animationKey=nil,nil
    self.visible=false
    self.page=0
end

local lastFile="SF6Analyzer-last-match.json"
function Overlay:remember(v)
    if self.saved==v.rounds or (#v.rounds==0 and not v.career) then return end
    self.saved=v.rounds
    local ok,result=pcall(json.dump_file,lastFile,v:summary())
    if not ok or result==false then self.note="Could not cache last match" end
end

function Overlay:review(m,archiveId)
    self:close()
    self.preview={characters=m.characters,id=archiveId or m.id,archiveId=archiveId,
        wins=m.wins,winner=m.winner,phase="Match complete",rounds=m.rounds,session={totals=m.overall}}
    self.note=nil
end

function Overlay:previewButton(v)
    local reviewing=self.preview and (self.preview.archiveId or self.preview.career)
    if imgui.button(reviewing and "End review" or self.preview and "End preview" or "Preview Overlay") then
        self:close()
        if self.preview then self.preview=nil; return end
        local m
        if v.phase=="Match complete" then m=v:summary()
        elseif #v.past>0 then m=v.past[#v.past] end
        if not m then
            local ok,last=pcall(json.load_file,lastFile)
            if ok then m=last end
        end
        if m and m.overall and m.rounds and #m.rounds>0 then
            self:review(m)
        else self.note="No completed match available" end
    end
    if self.preview then imgui.text(reviewing and "Review open. F8 exits review." or "Preview active. Close menu with Insert. F8 exits preview.") end
    if self.note then imgui.text(self.note) end
end

function Overlay:settings()
    if imgui.button(self.enabled and "Disable results overlay" or "Enable results overlay") then
        self.enabled=not self.enabled
    end
    if imgui.button("Overlay size: "..({"Auto","Small","Medium","Large"})[self.scale]) then
        self.scale=self.scale%4+1
    end
    imgui.text("F6 / F7 rounds    F8 visibility    F9 next view")
    if imgui.tree_node("Overlay preferences") then
        if imgui.button(self.manual and "Labels: manual (switch to automatic)" or "Labels: automatic (enable overrides)") then
            self.manual=not self.manual
        end
        imgui.text("Manual overrides only apply when enabled. Blank uses detected fighter.")
        if imgui.input_text then
            for i=1,2 do
                local changed,name=imgui.input_text("P"..i.." label",self.names[i])
                if changed then self.names[i]=name:gsub("[^ -~]",""):sub(1,12) end
            end
        end
        if imgui.button("View: "..pages[self.view]) then self.view=self.view%4+1 end
        if imgui.button(self.right and "Anchor: right" or "Anchor: left") then self.right=not self.right end
        if imgui.slider_int then
            local changed
            changed,self.dx=imgui.slider_int("Horizontal offset",self.dx,-500,500)
            changed,self.dy=imgui.slider_int("Vertical offset",self.dy,-500,500)
            changed,self.opacity=imgui.slider_int("Opacity (%)",self.opacity,60,100)
        end
        if imgui.button("Save overlay preferences") then
            local ok,result=pcall(json.dump_file,config,{manual=self.manual,names=self.names,scale=self.scale,enabled=self.enabled,view=self.view,right=self.right,dx=self.dx,dy=self.dy,opacity=self.opacity})
            self.note=ok and result~=false and "Preferences saved" or "Could not save preferences"
        end

        imgui.tree_pop()
    end
    if self.error then imgui.text(self.error) end
end

function Overlay:labels(v,archived)
    local out={}
    for i=1,2 do
        local fighter=v.characters and v.characters["p"..i]
        local custom=not archived and not v.archiveId and self.manual and self.names[i]:match("%S") and self.names[i]:upper()
        out[i]=custom or (fighter and fighter.name) or "P"..i
    end
    if out[1]==out[2] then
        for i=1,2 do out[i]=out[i].." P"..i end
    end
    return out
end

function Overlay:paint(v,s)
    local trend=v.trend
    local c=v.career
    local labels=c and c.labels or self:labels(v)
    local view=c and c.view or self.view
    local r=v.rounds[self.page]
    local totals=r and r.totals or v.session.totals
    local winner=v.winner
    if r then winner=r.winner end
    local w,h=self.w or 1280,self.h or 720
    local base=self.right and w-552*s or 22*s
    local left=math.max(0,math.min(w-530*s,base+self.dx))
    local top=math.max(0,math.min(h-454*s,28*s+self.dy))
    local function x(a) return left+a*s end
    local function y(a) return top+(a+6*(1-(self.entry or 1)))*s end
    local function rect(a,b,w,h,c) draw.filled_rect(x(a),y(b),w*s,h*s,c) end
    local function quad(a,b,c,d,e,f,g,h,col)
        draw.filled_quad(x(a),y(b),x(c),y(d),x(e),y(f),x(g),y(h),col)
    end
    local function text(cx,cy,str,pt,col,limit)
        str=tostring(str)
        local units=0
        for i=1,#str do units=units+(widths[str:byte(i)-31] or 55) end
        while limit and units*pt/120>limit and pt>16 do
            pt=pt==54 and 48 or pt==48 and 32 or pt==32 and 24 or pt-4
        end
        local font=self.fonts[math.floor(pt*s)]
        local pushed=font and pcall(imgui.push_font,font)
        local w=pushed and units*pt*s/120 or #str*8
        local ok,err=pcall(draw.text,str,x(cx)-w/2,y(cy)-(pushed and pt*s or 16)/2,col or white)
        if pushed then imgui.pop_font() end
        if not ok then error(err) end
    end
    -- Draw only the rim behind the translucent fill.
    local function fillPanel(col)
        local l=3
        local z=530-l
        local t=3
        local u=454-t
        quad(l+15,t,z-15,t,z,t+15,l,t+15,col)
        rect(l,t+15,z-l,u-t-30,col)
        quad(l,u-15,z,u-15,z-15,u,l+15,u,col)
    end
    -- Soft shadow and narrow edge lights, outside the comparison area.
    rect(18,454,494,4,0x54000000)
    rect(20,458,490,3,0x28000000)
    for k=1,3 do
        local alpha=(4-k)*10*0x1000000
        rect(-k*2,16,2,422,alpha+0x9630ff)
        rect(528+k*2,16,2,422,alpha+0xffbd12)
    end
    fillPanel(math.floor((c and math.min(100,self.opacity+3) or self.opacity)*255/100)*0x1000000+0x180b12)
    rect(0,15,3,424,pink); rect(527,15,3,424,blue)
    for _,a in ipairs({0,451}) do
        rect(15,a,250,3,pink); rect(265,a,250,3,blue)
    end
    quad(0,15,15,0,18,3,3,18,pink)
    quad(512,3,515,0,530,15,527,18,blue)
    quad(0,439,3,436,18,451,15,454,pink)
    quad(512,451,527,436,530,439,515,454,blue)
    for k=0,39 do
        rect(3,18+10*k,524,10,(40-k)*0x1000000+0x721e62)
    end
    local rule=0xff493144
    text(104,22,trend and "SF6 TRENDS" or c and "SF6 CAREER" or v.archiveId and "SF6 HISTORY" or self.preview and "SF6 PREVIEW" or "SF6 ANALYZER",24)
    rect(185,29,159,1,pink)
    text(449,22,trend and c.title or c and (c.count..(c.count==1 and " MATCH" or " MATCHES")) or string.format("MATCH %02d",v.id),24,white,c and 130 or nil)
    rect(18,43,494,1,rule)
    for i,cx in ipairs({100,430}) do
        local name=labels[i]
        text(cx,85,name=="" and "P"..i or name,trend and 32 or 54,i==1 and pink or blue,168)
    end
    if trend then
        text(265,78,trend.size,48)
        text(265,112,"MATCHES EACH",16)
    else
        text(234,78,v.wins[1],48,white,c and 44 or nil)
        quad(255,77,277,77,275,81,253,81,white)
        text(296,78,v.wins[2],48,white,c and 44 or nil)
        text(265,112,c and "W I N S" or "R O U N D S",16)
    end
    local count=c and #c.pages or #v.rounds+1
    local span=482/count
    for n=0,count-1 do
        local a=24+n*span
        local b=a+span-5
        local on=n==(c and view-1 or self.page)
        if on then quad(a+8,131,b+4,131,b-8,170,a-4,170,0x48ff39d8) end
        quad(a+10,134,b,134,b-10,167,a,167,on and 0xfffa9aff or 0xff856a85)
        quad(a+11,136,b-3,136,b-11,165,a+3,165,on and 0xffbd2285 or 0xff31172a)
        text((a+b)/2,150,c and c.pages[n+1] or n==0 and "OVERALL" or "R"..n,20,white,span-16)
    end
    local name=winner and winner>0 and labels[winner] or ""
    local result=winner and winner>0 and ((name~="" and name or "P"..winner).." WINS") or "DRAW"
    if r and r.perfect then result="PERFECT KO" end
    local color=r and r.perfect and gold or winner==1 and pink or winner==2 and blue or white
    if c then result=c.period; color=white end
    text(139,189,result,32,color,228)
    if r and r.timeLeft then text(304,189,r.timeLeft.." SEC LEFT",20,white,94) end
    if trend then text(466,189,"CHANGE",18,0xffedc3f4,86)
    else text(411,189,c and c.pages[view] or pages[view],20,0xffedc3f4,90) end
    for n=1,(trend and 0 or c and #c.pages or 4) do
        local a=454+(c and 10 or 13)*(n-1)
        quad(a+2,186,a+12,186,a+10,192,a,192,n==view and 0xffff88ed or 0xff654261)
    end
    local rows=c and c.rows[view] or rowsByView[view]
    if trend then
        for _,row in ipairs(rows) do
            if trend.changes[row[2]].lowConfidence then
                text(307,189,"* CHECK DATA",16,gold,92)
                break
            end
        end
    end
    if c and not trend and c.pages[view]=="COMBAT" and
        ((totals[1].legacyAttempts or 0)+(totals[2].legacyAttempts or 0)>0) then
        text(307,189,"LEGACY DATA",16,gold,92)
    end
    local pitch=201/#rows
    local function bar(a,mid,n,peak,rightSide,col)
        local function strip(pos,w,c)
            quad(pos+3,mid-4.6,pos+w,mid-4.6,pos+w-3,mid+4.6,pos,mid+4.6,c)
        end
        local span=trend and 48 or 90
        strip(a,span,0xff362536)
        if n<=0 then return end
        local w=math.max(5,span*n/peak*(self.fill or 1))
        local pos=rightSide and a or a+span-w
        strip(pos,w,col)
        rect(pos+3,mid-4.6,w-3,2,0x55ffffff)
    end
    for i,row in ipairs(rows) do
        local mid=211+(i-0.5)*pitch
        local rate=row[4]=="%" or row[2]=="aaChances" or row[2]=="perfectRate" or row[2]=="winRate" or row[2]=="aaRate" or row[2]=="conversion"
        local function metric(t)
            if row[4]=="avg" and t[row[2]]==nil then return 0,"--" end
            if not rate then return t[row[2]] or 0 end
            if c then
                local pct=t[row[2]]
                return pct or 0,pct and (string.format("%.1f",pct):gsub("%.0$","").."%") or "--"
            end
            if not t.aaChances or t.aaChances==0 then return 0,"--" end
            local score=100*t.antiAir/t.aaChances
            return score,string.format("%.0f%%",score)
        end
        local a,la=metric(totals[1])
        local b,lb=metric(totals[2])
        if c then
            local function compact(n,label)
                if label then return label end
                if n>=1000000000 then return string.format("%.2fB",n/1000000000) end
                if n>=1000000 then return string.format("%.2fM",n/1000000) end
                if n>=100000 then return string.format("%.1fk",n/1000) end
            end
            la,lb=compact(a,la),compact(b,lb)
        end
        local peak=math.max(rate and 100 or 1,a,b)
        rect(17,mid-pitch/2,496,0.72,0xb6493144)
        if trend then
            local change=trend.changes[row[2]]
            local delta=change.delta
            local tint=change.direction=="improved" and 0xffa6ea73 or change.direction=="declined" and 0xff817eff or 0xffd1c5d8
            local changeText=not delta and "--" or delta==0 and "=" or
                rate and (string.format("%+.1f",delta):gsub("%.0$","").." pp") or string.format("%+d",delta)
            if change.lowConfidence then tint=gold end
            if rate and trend.fractions then la,lb=change.previousFraction,change.recentFraction end
            text(51,mid,la or number(a),24,pink,67)
            bar(88,mid,a,peak,false,pink)
            text(216,mid,row[1]..(change.lowConfidence and "*" or ""),20,white,146)
            bar(296,mid,b,peak,true,blue)
            text(380,mid,lb or number(b),24,blue,66)
            rect(418,mid-10,1,20,rule)
            text(466,mid,changeText,20,tint,86)
        else
            bar(98,mid,a,peak,false,c and row[3] and 0xff8356b0 or pink)
            bar(342,mid,b,peak,true,c and row[3] and 0xffae8552 or blue)
            local betterLeft=(a>b)~=(row[3]==true)
            local neutral=row[5] or la=="--" or lb=="--"
            text(55,mid,la or number(a),24,(neutral or a==b or betterLeft) and pink or 0xff9c58d5,74)
            text(265,mid,row[1],20,white,143)
            text(475,mid,lb or number(b),24,(neutral or a==b or not betterLeft) and blue or 0xffcf9f49,74)
        end
    end
    rect(17,412,496,1,rule)
    for i,label in ipairs({"PREV","NEXT","HIDE","VIEW"}) do
        if i==3 and self.preview then label="EXIT" end
        local a=36+(i-1)*119
        rect(a,422,28,22,0xffd9c6d6)
        rect(a+1,423,26,20,0xff200d18)
        text(a+14,433,"F"..(5+i),16)
        text(a+65,433,label,16)
    end
end

function Overlay:update(v,d)
    if (not self.enabled and not self.preview) or not d or d.fight~=7 or v.phase~="Match complete" or (#v.rounds==0 and not v.career) then
        self:close()
        return
    end
    if self.match~=v.id then
        self.match,self.page,self.visible,self.error=v.id,0,true,nil
        local ok,w,h=pcall(screen)
        self.autoSize=16; self.w=nil; self.h=nil
        if ok and type(w)=="number" and type(h)=="number" then
            self.w,self.h=w,h
            self.autoSize=(w>=2300 and h>=1200) and 24 or (w>=1700 and h>=950) and 20 or 16
        end
    end
    local function pressed(k)
        local down=reframework:is_key_down(k)
        local edge=down and not self.keys[k]
        self.keys[k]=down
        return edge
    end
    if pressed(0x77) then
        if self.preview then self.preview=nil; self:close(); return end
        self.visible=not self.visible
    end
    local delta=(pressed(0x76) and 1 or 0)-(pressed(0x75) and 1 or 0)
    local nextView=pressed(0x78)
    if v.career then
        v.career.view=(v.career.view-1+delta+(nextView and 1 or 0))%#v.career.pages+1
    elseif nextView and self.visible then self.view=self.view%4+1 end
    if not self.visible or self.error then return end
    self.page=(self.page+delta)%(#v.rounds+1)
    -- Animate geometry only. Always show final values immediately.
    local key=v.career and v.career.view or self.page*4+self.view
    if key~=self.animationKey then self.animationKey,self.progress=key,0 end
    self.progress=math.min(1,self.progress+1/12)
    self.fill=1-(1-self.progress)^3
    self.entry=math.min(1,(self.entry or 0)+1/8)
    local size=({self.autoSize,16,20,24})[self.scale]
    local ok,err=pcall(self.paint,self,v,size/16)

    if not ok then self.error=tostring(err) end
end
return Overlay




