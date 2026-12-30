-- Read-only probe. All engine references are local to one draw callback.
local Probe={}
local function get(obj,key)
    if not obj then return nil end
    local ok,value=pcall(function()
        if obj[key] then return obj[key](obj) end
    end)
    if ok then return value end
end

local function describe(obj,info,kind)
    if not obj or info[kind] then return end
    local methods={}
    info[kind]=methods
    pcall(function()
        local t=obj:get_type_definition()
        methods.type=t:get_full_name()
        local list={}
        for _,m in ipairs(t:get_methods()) do
            local n=m:get_name()
            if n:sub(1,4)=="get_" and #list<160 then list[#list+1]=n end
        end
        methods.getters=list
    end)
end

local function visibility(o,parent)
    if parent==false then return false end
    local flag=get(o,"get_Visible")
    if flag==nil then flag=get(o,"get_IsVisible") end
    if flag==false or flag==0 then return false end
    local alpha=get(o,"get_Alpha")
    if type(alpha)=="number" and alpha<=0 then return false end
    if flag==true or flag==1 or type(alpha)=="number" then return true end
    return parent
end

-- Export scalars only. A missing getter must not look like a false flag.
local function scalar(x)
    if type(x)=="boolean" then return x end
    if type(x)=="string" then return x:sub(1,160) end
    if type(x)=="number" and math.abs(x)<math.huge then return x end
end

local function properties(element,info)
    local values={}
    for _,k in ipairs({"Enabled","Ready","PlaySpeed","Segment","MouseFocusControl","MouseCaptureControl"}) do
        local obj=get(element,"get_"..k)
        local value=scalar(obj)
        if value~=nil then
            values[k]=value
        elseif obj~=nil then
            describe(obj,info,k)
            values[k]=scalar(get(obj,"get_Name")) or "present"
            if k=="Segment" then
                for _,field in ipairs({"ID","Index","Frame","CurrentFrame","Playing","Time"}) do
                    values["Segment"..field]=scalar(get(obj,"get_"..field))
                end
            end
        end
    end
    if not info.asset then info.asset=scalar(get(element,"get_AssetPath")) end
    if not info.parameters then
        local params=get(element,"get_Parameters")
        describe(params,info,"parameters")
        if not params then info.parameters={unavailable=true} end
    end
    return values
end

function Probe.sample(element,info)
    describe(element,info,"component")
    local view=get(element,"get_View")
    describe(view,info,"view")
    local root=get(view,"get_Control") or get(view,"get_RootControl")
        or get(view,"get_Root") or get(element,"get_Control")
    describe(root,info,"control")
    local result={}
    local function add(path,state)
        if state~=nil then result[path]=state end
    end
    local visible=visibility(element,nil)
    add("component",visible)
    local viewVisible=visibility(view,visible)
    add("view",viewVisible)
    local budget=64
    local function walk(node,parent,path,depth)
        local i=0
        while node and budget>0 do
            budget=budget-1
            i=i+1
            local name=get(node,"get_Name")
            local key=path.."/"..i..":"..(type(name)=="string" and name:sub(1,64) or "?")
            local state=visibility(node,parent)
            add(key,state)
            if depth<5 then
                local child=get(node,"get_Child") or get(node,"get_FirstChild")
                if child then walk(child,state,key,depth+1) end
            end
            if depth==0 then break end
            node=get(node,"get_Next") or get(node,"get_NextSibling")
        end
    end
    if root then walk(root,viewVisible,"root",0) end
    return result,properties(element,info)
end
return Probe
