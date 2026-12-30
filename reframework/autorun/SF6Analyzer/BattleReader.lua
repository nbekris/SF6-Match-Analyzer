-- Copy only scalar values. Never keep engine objects across updates.
local reader = {}
local function number(object, key)
    local ok, value = pcall(function() return object[key] end)
    if ok and type(value) == 'boolean' then return value and 1 or 0 end
    if ok and type(value) == "number" then return value end
    return nil
end

local function axis(player, vector, name)
    local ok, raw = pcall(function() return player[vector][name].v end)
    if ok and type(raw) == "number" then return raw / 6553600 end
end

-- gBattle.Player.mPlayerType is indexed by fighter slot, not screen side.
-- IDs follow MMDK and sf6-tracker. Leave unverified IDs unmapped.
local roster={
    "RYU","LUKE","KIMBERLY","CHUN-LI","MANON","ZANGIEF","JP","DHALSIM",
    "CAMMY","KEN","DEE JAY","LILY","A.K.I.","RASHID","BLANKA","JURI",
    "MARISA","GUILE","ED","E. HONDA","JAMIE","AKUMA",
    [25]="SAGAT",[26]="M. BISON",[27]="TERRY",[28]="MAI",[29]="ELENA",
    [30]="C. VIPER",[31]="ALEX",[32]="INGRID"
}
local function identify(player,index,p)
    local ok,id=pcall(function()
        local entry=player.mPlayerType[index]
        if type(entry)=="number" then return entry end
        return entry.mValue
    end)
    if ok and type(id)=="number" and id%1==0 then
        p.characterId=id
        p.characterName=roster[id]
    end
end

local function fighter(p)
    if not p then return nil end
    return {
        maxHp=number(p,"vital_max"), death=number(p,"death_flag"), hp = number(p, "vital_new"), drive = number(p, "focus_new"),
        x = axis(p, "pos", "x"), y = axis(p, "pos", "y"),
        vx = axis(p, "speed", "x"), vy = axis(p, "speed", "y"),
        hit = number(p, "damage_time"), guard = number(p, "guard_time"),
        stop = number(p, "hit_stop"), pose = number(p, "pose_st"),
        state = number(p, "act_st"),
        jump = number(p, "pl_jump_st"), jumpCount = number(p, "jump_act_cnt"),
        combo = number(p, "combo_cnt"), airCombo = number(p, "combo_air"),
        contact = number(p, "pl_touch_st"), whiffTimer = number(p, "sukari_time"),
        counter = number(p, "counter_dm_flag"), trade = number(p, "trade_dm_flag")
    }
end

local function sample()
    local battle = sdk.find_type_definition("gBattle")
    if not battle then return nil, "gBattle unavailable" end
    local function read(name)
        local field = battle:get_field(name)
        if field then return field:get_data(nil) end
    end
    local player = read("Player")
    local slots = player and player.mcPlayer
    if not slots then return nil, "Waiting for player slots" end
    local a, b = fighter(slots[0]), fighter(slots[1])
    if not a or not b then return nil, "Waiting for both fighters" end
    identify(player,0,a)
    identify(player,1,b)
    local ok, r = pcall(read, "Round")
    local good, g = pcall(read, "Game")
    r=ok and r or nil
    g=good and g or nil
    return {a,b,round=number(r,"RoundNo"),clock=number(r,"play_timer"),
        timerState=number(r,"timer_status"),reset=number(r,"IsReset"),
        afterReset=number(r,"AfterReset"),fight=number(g,"fight_st"),
        ended=number(g,"is_fight_end"),win=number(g,"WinReserve"),
        score=number(g,"RoundScore"),systemTimer=number(g,"pl_sys_timer")},
        (a.hp and b.hp) and "Reading player slots" or "HP unavailable - check field mapping"
end

function reader.snapshot()
    local ok, data, status = pcall(sample)
    if not ok then return nil, "Battle read failed: " .. tostring(data) end
    return data, status
end
-- Enumerate metadata only on request. Do not call unknown gameplay methods.
function reader.discover()
    local battle = sdk.find_type_definition("gBattle")
    local result = {}
    for _,name in ipairs({"Player","Round","Game"}) do
        local ok, fields = pcall(function()
            local obj = battle:get_field(name):get_data(nil)
            if name == "Player" then obj = obj.mcPlayer[0] end
            local list = {}
            for _,field in ipairs(obj:get_type_definition():get_fields()) do
                list[#list+1] = field:get_name()
            end
            table.sort(list)
            return list
        end)
        result[name] = ok and fields or tostring(fields)
    end
    return result
end
return reader



