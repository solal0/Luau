--[[

EzBuilder by Skira (https://github.com/solal0)
A simple tool that allows you to build using code

Changelog:
v2.0: Much faster (no more fixed waits, calls run in parallel). Old scripts keep working.
      New: builder.build, builder.delete, builder.setProperty, builder.bind, builder.wrap, block.setCFrame
      Fixed: true/false properties are now set to the value you give (they were switched every time),
      "CastShadow", Spring/Bar/Rope, .del(), sizes and colors reported as failed, tools lost after respawning
v1.1: Objects can now be rotated just like blocks if the player owns the trowel

Usage example:
-- some features might not be available or work if you don't own certain tools or if you don't own a certain block/enough of them.

local builder = loadstring(game:HttpGet("https://raw.githubusercontent.com/solal0/Luau/refs/heads/main/Tools/537413528/Builder/builder.lua"))()

-- get a table of available blocks
local available = builder.getAvailable()
for name,amount in pairs(available) do
    print(name,amount)
end

-- a success returns immediately. These two only decide when to give up: cooldown * loopFor seconds (1.2 by default)
_G.EB_cooldown = 0.1
_G.EB_loopFor = 12
-- you can also set them using getgenv().EB_cooldown = ... and getgenv().EB_loopFor = ...

-- create a block at specified CFrame
local success,block = builder.new("WoodBlock",game.Players.LocalPlayer.Character.HumanoidRootPart.CFrame)
if not success then print(block) return end

-- block is a table containing:
print(block.instance:GetFullName()) -- instance is the model, the block, you get it.
local success, result = block.setColor(
    Color3.fromRGB(255,255,0) -- any Color3
)
print(success,result)

block.setProperty(
    "Transparency", -- Any property name as it's called in the Property tool ui
    50, -- what to set the property to, true, false, 1, 100, ...
    true -- optional, false if not specified. If you want it on, consider checking the list below to know each property's max and min.
)

local success, result = block.setSize(
    Vector3.new(10,10,10) -- any Vector3 (will override current size)
)
print(success,result)

local success, result = block.setPosition(
    block.instance.PrimaryPart.Position + Vector3.new(0,10,0) -- any Vector3 (will override current position)
)
print(success,result)

local success, result = block.setRotation(
    Vector3.new(0,math.rad(45),0) -- any Vector3 (will override current rotation)
)
print(success,result)

local success, result = block.delete()
print(success,result)

-- FASTEST: many blocks at once. Only name and cframe are required.
local origin = game.Players.LocalPlayer.Character.HumanoidRootPart.CFrame
local list = {}
for i = 1, 100 do
    list[i] = {
        name = "WoodBlock",
        cframe = origin * CFrame.new(i * 2, 0, 0) * CFrame.Angles(0, math.rad(i), 0),
        size = Vector3.new(2, 4, 2),
        color = Color3.fromHSV(i / 100, 1, 1),
        properties = {Transparency = 50, Collision = false},
    }
end
local created, failed = builder.build(list) -- created[i] is the block of list[i], failed[i] is why something went wrong
for i, reason in pairs(failed) do print(i, reason) end
builder.setProperty(created, "Anchored", false) -- one call for all of them
builder.delete(created)

-- press F in the seat to fire the thruster (works once the boat is launched)
builder.bind(seat, thruster, Enum.KeyCode.F)

-- control a block that already exists
local block = builder.wrap(workspace.Blocks[game.Players.LocalPlayer.Name].WoodBlock)


list of functions (? means optional):
.setCFrame(cframe) -- position and rotation in one call
.setPosition(vector3) -- setPosition
.setPos(vector3) -- setPosition
.setOrientation(vector3) -- setRotation
.setRotation(vector3) -- setRotation
.setOri(vector3) -- setRotation
.setRot(vector3) -- setRotation
.setScale(vector3) -- setSize
.setSize(vector3) -- setSize
.setColor(color3) -- setColor
.setCol(color3) -- setColor
.setProperty(string, value, boolean?) -- setProperty
.setPro(string, value, boolean?) -- setProperty
.delete() -- delete
.del() -- delete

list of properties:
Density, Max: 100, Min: 0.0001
Transparency, Max: 100, Min: 0
Jet speed, Max: 100, Min: 0
Fuse time, Max: 60, Min: 0
Flight distance, Max: 200, Min: 0
Delay time, Max: 10, Min: 0.05
Servo speed, Max: 50, Min: 0
Servo angle, Max: 180, Min: 0
Piston length, Max: 10.5, Min: 0.3
Piston speed, Max: 600, Min: 1
Length, Max: inf, Min: 2
Angle limit, Max: 180, Min: 0
Target length, Max: inf, Min: 2
Max length, Max: inf, Min: 0.1
Min length, Max: inf, Min: 0
Stiffness, Max: 250000, Min: 0
Damping, Max: 250000, Min: 0
Wheel speed, Max: 50, Min: 0
Grow head/height/width/depth scale, Max: 2, Min: 1
Shrink head scale, Max: 1, Min: 0.5
Shrink height scale, Max: 1, Min: 0.5
Shrink width scale, Max: 1, Min: 0.5
Shrink depth scale, Max: 1, Min: 0.5
true or false: Anchored, Collision, Cast shadow, Aim, Crosshairs, Legacy, Additive, And, Or, Xor, Not,
    Reverse rotation, Reverse spin, Show constraint, Invertible, Match rotation
Wheel torque, Servo torque, Jet force, Key: every call goes one step up, then back to the start

]]--

local utils = loadstring(game:HttpGet("https://raw.githubusercontent.com/solal0/Luau/refs/heads/main/Tools/Utils.luau"))()
local builder = {}

if not EB_loaded then
    utils.services.StarterGui:SetCore("SendNotification",{Title = "EzBuilder is loading...",Text = "Made by Skira (github.com/solal0)"})
    local clipboard = utils.clipboard()
    clipboard("https://github.com/solal0/Luau")
end

local R = utils.services.ReplicatedStorage
local W = utils.services.Workspace
local P = utils.services.Players

local lp = P.LocalPlayer
local blocks = W.Blocks:WaitForChild(lp.Name)
local parts = R.BuildingParts

-- the game's own list of properties: type, limits and current state of each one
local gotRules, rules = pcall(require, R.Scripts.BlockProperties)
if not gotRules then rules = nil end

-- blocks that look like a single part but can't be scaled
local known = {
    ["SoccerBall"] = true,
}

local timeout = (EB_cooldown or _G.EB_cooldown or 0.1) * (EB_loopFor or _G.EB_loopFor or 12)
local parallel = 100 -- calls sent at the same time by the list functions

-- utility
local function getTool(name) -- looked up every time: tools are replaced when the player respawns
    local char = lp.Character
    return lp.Backpack:FindFirstChild(name) or char and char:FindFirstChild(name)
end

local function waitFor(check)
    local start = os.clock()
    while not check() do
        if os.clock() - start > timeout then return false end
        task.wait()
    end
    return true
end

-- run fn(1..n), up to `parallel` at once, and wait for all of them
local function each(n, fn)
    local nextI, workers, done = 0, math.min(n, parallel), 0
    for _ = 1, workers do
        task.spawn(function()
            while nextI < n do
                nextI += 1
                local ok, err = pcall(fn, nextI)
                if not ok then warn("EzBuilder: "..tostring(err)) end
            end
            done += 1
        end)
    end
    while done < workers do task.wait() end
end

-- Some tools only work while held, and only one can be held at a time.
-- Calls using the same tool share it, calls using another one wait. It is put away shortly after the last call.
local held, heldTool, users = nil, nil, 0

local function putAway()
    local tool = heldTool
    held, heldTool = nil, nil
    if not tool then return end
    if tool.Parent == lp.Character then lp.Character.Humanoid:UnequipTools() end
    local s = tool:FindFirstChildWhichIsA("LocalScript")
    if s then s.Enabled = true end
end

local function hold(name, fn)
    while users > 0 and held ~= name do task.wait() end

    local tool = getTool(name)
    local hum = lp.Character and lp.Character:FindFirstChildOfClass("Humanoid")
    if not tool then return false, "You don't have the "..name.."." end
    if not hum or hum.Health <= 0 then return false, "Your character is not alive." end

    if held ~= name then putAway() held = name end
    if tool.Parent ~= lp.Character then
        local s = tool:FindFirstChildWhichIsA("LocalScript")
        if s then s.Enabled = false end -- no preview, no clicks
        hum:EquipTool(tool)
        heldTool = tool
    end

    users += 1
    local ok, err = pcall(fn, tool)
    users -= 1
    if users == 0 then
        task.delay(0.3, function()
            if users == 0 and held == name then putAway() end
        end)
    end
    return ok, err
end

local function close(a, b) -- same CFrame?
    return (a.Position - b.Position).Magnitude < 0.01
        and (a.LookVector - b.LookVector).Magnitude < 0.01
        and (a.UpVector - b.UpVector).Magnitude < 0.01
end

local function sameColor(a, b) -- the server rounds colors
    return math.abs(a.R - b.R) + math.abs(a.G - b.G) + math.abs(a.B - b.B) < 0.02
end

local function mainPart(block)
    return block.PrimaryPart or block:FindFirstChild("PPart")
end

local function isSingle(block) -- one part only: the ScalingTool accepts it
    if known[block.Name] then return false end
    local count = 0
    for _, v in block:GetChildren() do
        if v:IsA("BasePart") or v:IsA("Model") then count += 1 end
    end
    return count == 1
end

local function instances(list) -- accepts blocks from this api, instances, or a single one of those
    if typeof(list) == "Instance" or list.instance then list = {list} end
    local out = {}
    for _, v in pairs(list) do
        table.insert(out, typeof(v) == "Instance" and v or v.instance)
    end
    return out
end

local function free(name)
    local data = lp.Data:FindFirstChild(name)
    local used = data and data:FindFirstChild("Used")
    return used and data.Value - used.Value or 0
end

local zone
local function getZone()
    if zone and zone.TeamColor.Value == lp.TeamColor then return zone end
    for _, v in W:GetChildren() do
        if v:IsA("BasePart") and v:FindFirstChild("TeamColor") and v.TeamColor.Value == lp.TeamColor then
            zone = v
            return v
        end
    end
end
-- utility

-- Match new blocks with the calls that asked for them: same name, nearest position.
local pending = {}
blocks.ChildAdded:Connect(function(child)
    if #pending == 0 then return end
    local pp = child.PrimaryPart or child:WaitForChild("PPart", 2)
    if not pp then return end
    local best, bestDistance = nil, 1
    for i, request in pending do
        local distance = (request.position - pp.Position).Magnitude
        if request.name == child.Name and distance < bestDistance then
            best, bestDistance = i, distance
        end
    end
    if best then table.remove(pending, best).block = child end
end)

local function place(name, cf1, invV, tp, tpcf, anchor, cf2, binds)
    local source = parts:FindFirstChild(name)
    if not source then return false, "There is no block called "..tostring(name).."." end

    tp = tp or getZone()
    tpcf = tpcf or tp.CFrame:ToObjectSpace(cf1)
    local second = source:FindFirstChild("SecondaryPart") -- Spring, Bar, Rope
    if second and not cf2 then
        cf2 = cf1 * source.PrimaryPart.CFrame:ToObjectSpace(second.PrimaryPart.CFrame)
    end

    local request = {name = name, position = (tp.CFrame * tpcf).Position}
    local ok, err = hold("BuildingTool", function(tool)
        table.insert(pending, request)
        tool.RF:InvokeServer(name, invV or lp.Data[name].Value, tp, tpcf, anchor ~= false, cf1, cf2, binds or false)
        waitFor(function() return request.block end)
    end)

    local i = table.find(pending, request)
    if i then table.remove(pending, i) end
    if request.block then return true, request.block end
    return false, not ok and err or "The server did not create "..name..". Is it inside your plot?"
end

-- blocks: list, property: string, value: custom, protect: boolean
local function setProperty(list, property, value, protect)
    if property == "CastShadow" then property = "Cast shadow" end
    local targets, state = {}, nil

    for _, block in instances(list) do
        local own = rules and rawget(rules, block.Name)
        local rule = rules and (own and own[property] or rules.All[property])
        if rules and not rule then return false, block.Name.." has no property called "..tostring(property).."." end

        if rule and rule.ValueType == "boolean" and type(value) == "boolean" then
            -- the server only knows "switch it": skip blocks that are already right
            state = rule.GetState
            if state(block) ~= value then table.insert(targets, block) end
        else
            if protect and rule and rule.Max then
                local n = tonumber(value)
                local max = property == "Transparency" and 100 or rule.Max -- sent as a percentage
                if not n or n < rule.Min or n > max then
                    return false, property.." must be between "..rule.Min.." and "..max.."."
                end
            end
            table.insert(targets, block)
        end
    end
    if #targets == 0 then return true, property.." was already set." end

    local ok, err = hold("PropertiesTool", function(tool)
        tool.SetPropertieRF:InvokeServer(property, targets, value)
    end)
    if not ok then return false, err end
    if state and not waitFor(function()
        for _, block in targets do
            if state(block) ~= value then return false end
        end
        return true
    end) then return false, "The server did not change "..property.."." end
    return true, "Requested "..property.." = "..tostring(value).."."
end

local function paint(pairsList) -- {{instance, color3}, ...}
    local tool = getTool("PaintingTool")
    if not tool then return false, "You don't have the PaintingTool." end
    for i = 1, #pairsList, 200 do
        tool.RF:InvokeServer(table.move(pairsList, i, math.min(i + 199, #pairsList), 1, {}))
    end
    return waitFor(function()
        for _, v in pairsList do
            local pp = mainPart(v[1])
            if pp and not sameColor(pp.Color, v[2]) then return false end
        end
        return true
    end), "The server did not change every color."
end

local function deleteBlocks(list)
    list = instances(list)
    local tool = getTool("DeleteTool")
    if not tool then return false, "You don't have the DeleteTool." end
    each(#list, function(i) tool.RF:InvokeServer(list[i]) end)
    local left = 0
    waitFor(function()
        left = 0
        for _, v in list do
            if v.Parent == blocks then left += 1 end
        end
        return left == 0
    end)
    return left == 0, left == 0 and "The server deleted "..#list.." block(s)." or left.." block(s) were not deleted."
end

local trowelBusy = false -- the server ignores a second trowel call while one is running

local function wrap(result)
    local name = result.Name

    local function setSize(size) -- vector3
        local tool, pp = getTool("ScalingTool"), mainPart(result)
        if not tool then return false, "You don't have the ScalingTool." end
        if not pp then return false, name.." no longer exists." end
        if not isSingle(result) then return false, name.." cannot be scaled." end

        local limited = tool.RF:InvokeServer(result, size, pp.CFrame)
        if limited then return false, "The server only allowed the size "..tostring(limited).." for "..name.."." end
        if waitFor(function() return (pp.Size - size).Magnitude < 0.01 end) then
            return true, "The server changed the size of "..name.." to "..tostring(size).."."
        end
        return false, "The server did not change the size of "..name.." to "..tostring(size).."."
    end

    local function setCFrame(cf) -- cframe
        local pp = mainPart(result)
        if not pp then return false, name.." no longer exists." end

        local scaletool = getTool("ScalingTool")
        if scaletool and isSingle(result) then -- faster: works in parallel and doesn't have to be held
            scaletool.RF:InvokeServer(result, pp.Size, cf)
        else
            while trowelBusy do task.wait() end
            trowelBusy = true
            local ok, err = hold("TrowelTool", function(tool)
                tool.OperationRF:InvokeServer({result}, pp.CFrame, cf, "Rotate")
            end)
            trowelBusy = false
            if not ok then return false, err end
        end

        if waitFor(function() return close(pp.CFrame, cf) end) then
            return true, "The server moved "..name.." to "..tostring(cf.Position).."."
        end
        return false, "The server did not move "..name.." to "..tostring(cf.Position).."."
    end

    local function setPosition(position) -- vector3
        local pp = mainPart(result)
        if not pp then return false, name.." no longer exists." end
        return setCFrame(CFrame.new(position) * pp.CFrame.Rotation)
    end

    local function setRotation(rotation) -- vector3, radians
        local pp = mainPart(result)
        if not pp then return false, name.." no longer exists." end
        return setCFrame(CFrame.new(pp.Position) * CFrame.Angles(rotation.X, rotation.Y, rotation.Z))
    end

    local function setColor(color) -- color3
        local ok, err = paint({{result, color}})
        return ok, ok and "The server changed the color of "..name.."." or err
    end

    local function setProp(property, value, protect) -- string, custom, boolean?
        return setProperty(result, property, value, protect)
    end

    local function delete()
        return deleteBlocks(result)
    end

    return {
        instance = result, -- instance
        setCFrame = setCFrame, -- cframe
        setPosition = setPosition, -- vector3
        setPos = setPosition, -- vector3
        setOrientation = setRotation, -- vector3
        setRotation = setRotation, -- vector3
        setOri = setRotation, -- vector3
        setRot = setRotation, -- vector3
        setScale = setSize, -- vector3
        setSize = setSize, -- vector3
        setColor = setColor, -- color3
        setCol = setColor, -- color3
        setProperty = setProp, -- string, value, boolean?
        setPro = setProp, -- string, value, boolean?
        delete = delete, -- nil
        del = delete, -- nil
    }
end

builder.wrap = wrap -- instance: use the functions above on a block that already exists
builder.setProperty = setProperty -- list, string, value, boolean?
builder.delete = deleteBlocks -- list

builder.getAvailable = function()
    local available = {}
    for _, v in lp.Data:GetChildren() do
        if v:FindFirstChild("Used") then available[v.Name] = free(v.Name) end
    end
    return available
end

-- only name and cf1 are required
builder.new = function(name,cf1,invV,tp,tpcf,anchor,cf2,binds) -- string,cframe,value,instance,cframe,boolean,cframe,boolean
    if not name or not cf1 then return false, "Missing name or cframe" end
    if free(name) <= 0 then return false, "You don't have enough "..name..". ("..free(name)..")" end

    local success, result = place(name, cf1, invV, tp, tpcf, anchor, cf2, binds)
    if not success then return false, result end
    return true, wrap(result)
end

-- Many blocks at once. Returns created, failed: both use the index of the list. failed[i] is the reason.
-- A block whose size, color or property failed is in both.
builder.build = function(list) -- {{name=, cframe=, size=?, color=?, properties=?, anchor=?, cframe2=?}, ...}
    local created, failed, left = {}, {}, {}
    local function fail(i, reason) failed[i] = failed[i] and failed[i].." "..reason or reason end

    local todo = {}
    for i, item in list do
        local name = item.name
        left[name] = left[name] or free(name)
        if not item.cframe then
            fail(i, "Missing cframe.")
        elseif left[name] <= 0 then
            fail(i, "You don't have enough "..name..".")
        else
            left[name] -= 1
            table.insert(todo, i)
        end
    end

    each(#todo, function(n)
        local i = todo[n]
        local item = list[i]
        local success, result = place(item.name, item.cframe, nil, nil, nil, item.anchor, item.cframe2)
        if not success then return fail(i, result) end
        created[i] = wrap(result)
        if item.size then
            local sized, reason = created[i].setSize(item.size)
            if not sized then fail(i, reason) end
        end
    end)

    -- one call for all colors, one call for all blocks sharing a property and value
    local colors, groups = {}, {}
    for i, block in pairs(created) do
        local item = list[i]
        if item.color then table.insert(colors, {block.instance, item.color}) end
        for property, value in pairs(item.properties or {}) do
            local key = item.name.."|"..property.."|"..tostring(value)
            groups[key] = groups[key] or {property = property, value = value, blocks = {}, ids = {}}
            table.insert(groups[key].blocks, block)
            table.insert(groups[key].ids, i)
        end
    end
    if #colors > 0 and not paint(colors) then
        for i, block in pairs(created) do
            local pp = mainPart(block.instance)
            if list[i].color and not (pp and sameColor(pp.Color, list[i].color)) then fail(i, "Color not changed.") end
        end
    end
    local order = {}
    for _, group in pairs(groups) do table.insert(order, group) end
    each(#order, function(n)
        local group = order[n]
        local ok, reason = setProperty(group.blocks, group.property, group.value, true)
        if not ok then
            for _, i in group.ids do fail(i, reason) end
        end
    end)

    return created, failed
end

-- Make a seat or a switch control a block. keys: a KeyCode, or {ActionName = KeyCode} for blocks with several actions. Not needed for switches.
builder.bind = function(controller, target, keys)
    controller, target = instances(controller)[1], instances(target)[1]
    local actions, codes = {}, {}
    for _, v in target:GetChildren() do
        local action = v.Name:sub(1, 4) == "Bind" and v:FindFirstChild("ActionName")
        if action then
            actions[action.Value] = {v}
            local key = type(keys) == "table" and keys[action.Value] or typeof(keys) == "EnumItem" and keys
            if key then codes[action.Value] = key.Value end
        end
    end
    if not next(actions) then return false, target.Name.." cannot be controlled." end
    local seat = controller:HasTag("SeatInput")
    if seat then
        for action in pairs(actions) do
            if not codes[action] then return false, "Missing key for "..action.."." end
        end
    end

    local ok, err = hold("BindTool", function(tool)
        tool.RF:InvokeServer(actions, {controller}, codes, false, seat)
    end)
    if not ok then return false, err end
    if waitFor(function()
        for _, v in target:GetChildren() do
            if v.Name == "ControllerRef" and v.Value == controller then return true end
        end
        return false
    end) then return true, target.Name.." is controlled by "..controller.Name.."." end
    return false, "The server did not bind "..target.Name.."."
end

if not getTool("BuildingTool") then print("Couldn't find BuildingTool. Exiting.") return end
for tool, what in pairs({
    DeleteTool = "delete blocks", PaintingTool = "paint blocks", ScalingTool = "scale blocks",
    TrowelTool = "move or rotate blocks made of several parts", PropertiesTool = "change properties", BindTool = "bind blocks",
}) do
    if not getTool(tool) then print("Couldn't find "..tool..". Cannot "..what..".") end
end

if not EB_loaded then utils.services.StarterGui:SetCore("SendNotification",{Title = "EzBuilder loaded!",Text = "Thank you for using EzBuilder, Enjoy!"}) end
pcall(function() getgenv().EB_loaded = true end)

return builder
