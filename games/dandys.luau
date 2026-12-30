--- ============================================================
---  Sincerity Hub | Dandy's World
---  Discord server: https://zCgffKbYah
--- ============================================================

--[[
    Sincerity Hub | Dandy's World
    UI: Sincerity Hub (feath3red/Sincerity-Hub)
    - ESP: Twisteds / Machines / Capsules / Players (Highlight + name + distance)
    - Auto Perfect Skill Check (bar / circle / treadmill)
    - Speed override, Noclip
    - Auto Farm Machines
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")
local VirtualInputManager = game:GetService("VirtualInputManager")

local LP = Players.LocalPlayer
if not LP then error("[Sincerity Hub DW] Run on the client.") end

local env = (type(getgenv) == "function" and getgenv()) or _G
local SESSION = "__SincerityHub_DW_Session_v1"
if env[SESSION] and type(env[SESSION].Stop) == "function" then
    pcall(env[SESSION].Stop)
end

local Sincerity = assert(loadstring(game:HttpGet(
    "https://raw.githubusercontent.com/feath3red/Sincerity-Hub/refs/heads/main/Sincerity.luau"
)))()

-- ============================================================
-- STATE
-- ============================================================
local C = {
    -- ESP
    espTwisteds = true,
    espMachines = true,
    espCapsules = true,
    espPlayers = true,
    espDist = 1000,
    -- Automation
    autoSkill = false,
    autoFarm = false,
    autoElevator = false,
    autoCapsules = false,
    -- Movement
    speed = false,
    speedPct = 130,
    noclip = false,
}

local COLORS = {
    Twisteds = Color3.fromRGB(255, 70, 70),
    Machines = Color3.fromRGB(255, 220, 70),
    Capsules = Color3.fromRGB(90, 160, 255),
    Players = Color3.fromRGB(90, 255, 140),
}

local running = true
local connections = {}
local stop

local Window = Sincerity:CreateWindow({
    Title = "Sincerity Hub | Dandy's World",
    Id = "SincerityHub_DW",
    Theme = "Noir",
    OnClose = function()
        if stop then stop() end
    end,
})

local function connect(signal, callback)
    local con = signal:Connect(callback)
    connections[#connections + 1] = con
    return con
end

local function destroy(object)
    if object then pcall(function() object:Destroy() end) end
end

local function notify(text)
    if running then
        pcall(function() Window:Notify({ Title = "Sincerity Hub | Dandy's World", Content = text, Duration = 4 }) end)
    end
end

local function getHRP()
    local char = LP.Character
    return char and char:FindFirstChild("HumanoidRootPart")
end

local function getHum()
    local char = LP.Character
    return char and char:FindFirstChildOfClass("Humanoid")
end

-- ============================================================
-- ESP: Highlight + name + distance
-- ============================================================
local espFolder = Instance.new("Folder")
espFolder.Name = "SincerityHub_DW_ESP"
espFolder.Parent = workspace

local espOverlay = Instance.new("ScreenGui")
espOverlay.Name = "SincerityHub_DW_Tags"
espOverlay.ResetOnSpawn = false
espOverlay.IgnoreGuiInset = true
espOverlay.DisplayOrder = 90
espOverlay.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
espOverlay.Parent = LP:WaitForChild("PlayerGui", 10)

local espTracked = {}

local function getEspPart(inst)
    if inst:IsA("BasePart") then return inst end
    if inst:IsA("Model") then
        local hrp = inst:FindFirstChild("HumanoidRootPart")
        if hrp then return hrp end
        local head = inst:FindFirstChild("Head")
        if head then return head end
        local primary = inst.PrimaryPart
        if primary then return primary end
        return inst:FindFirstChildWhichIsA("BasePart", true)
    end
    return nil
end

local function isTwistedModel(model)
    local n = model.Name
    if n:find("^BlotHandZone_") then return false end
    if n:find("Monster") then return true end
    if n:find("^Twisted") then return true end
    if n == "BlueBobette" then return true end
    if n:find("^BlotHand") then return true end
    return false
end

local function twistedDisplayName(name)
    if name == "BlueBobette" then return "Blue Bobette" end
    if name:find("^BlotHand") then return "Twisted Blot Hand" end
    local base = string.gsub(name, "Monster$", "")
    if string.sub(base, 1, 7):lower() == "twisted" then return base end
    return "Twisted " .. base
end

local function getMap()
    local current = workspace:FindFirstChild("CurrentRoom")
    if not current then return nil end
    local map = current:FindFirstChildOfClass("Model")
    if map then return map end
    if current:FindFirstChild("Monsters") or current:FindFirstChild("Generators") then
        return current
    end
    return nil
end

local function capsuleDisplayName(name)
    if name == "ResearchCapsule" then return "Research Capsule" end
    if name == "Capsule" then return "Capsule" end
    return name
end

local function espEnsure(inst, displayName, color, origin, seen)
    if seen[inst] then return end
    local part = getEspPart(inst)
    if not part then return end
    seen[inst] = true

    local e = espTracked[inst]
    if not e then
        local hl = Instance.new("Highlight")
        hl.Name = "SincerityHub_DW_HL"
        hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
        hl.FillColor = color
        hl.OutlineColor = color
        hl.FillTransparency = 0.55
        hl.OutlineTransparency = 0.05
        hl.Adornee = inst
        hl.Parent = espFolder

        local bb = Instance.new("BillboardGui")
        bb.Name = "SincerityHub_DW_Tag"
        bb.Size = UDim2.fromOffset(200, 36)
        bb.StudsOffsetWorldSpace = Vector3.new(0, 3, 0)
        bb.AlwaysOnTop = true
        bb.MaxDistance = C.espDist
        bb.Adornee = part
        bb.Parent = espOverlay

        local nameLabel = Instance.new("TextLabel")
        nameLabel.BackgroundTransparency = 1
        nameLabel.Position = UDim2.new(0, 0, 0, 0)
        nameLabel.Size = UDim2.new(1, 0, 0, 20)
        nameLabel.Font = Enum.Font.GothamBold
        nameLabel.TextSize = 13
        nameLabel.TextColor3 = color
        nameLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
        nameLabel.TextStrokeTransparency = 0.35
        nameLabel.Text = displayName
        nameLabel.Parent = bb

        local distLabel = Instance.new("TextLabel")
        distLabel.BackgroundTransparency = 1
        distLabel.Position = UDim2.new(0, 0, 0, 19)
        distLabel.Size = UDim2.new(1, 0, 0, 16)
        distLabel.Font = Enum.Font.GothamMedium
        distLabel.TextSize = 11
        distLabel.TextColor3 = color
        distLabel.TextStrokeColor3 = Color3.fromRGB(0, 0, 0)
        distLabel.TextStrokeTransparency = 0.45
        distLabel.Text = ""
        distLabel.Parent = bb

        e = { hl = hl, bb = bb, nameLabel = nameLabel, distLabel = distLabel, part = part }
        espTracked[inst] = e
    end

    if e.part ~= part then
        e.part = part
        e.bb.Adornee = part
    end
    e.bb.MaxDistance = C.espDist
    e.nameLabel.Text = displayName
    e.nameLabel.TextColor3 = color
    e.distLabel.TextColor3 = color

    local dist = (part.Position - origin).Magnitude
    if dist > C.espDist then
        e.hl.Enabled = false
        e.bb.Enabled = false
    else
        e.hl.Enabled = true
        e.bb.Enabled = true
        e.distLabel.Text = string.format("%d studs", math.floor(dist + 0.5))
    end
end

local function updateEsp()
    local seen = {}
    local hrp = getHRP()
    local cam = workspace.CurrentCamera
    local origin = hrp and hrp.Position or (cam and cam.CFrame.Position) or Vector3.zero
    local room = getMap()

    if room then
        if C.espTwisteds then
            local monsters = room:FindFirstChild("Monsters")
            if monsters then
                for _, m in ipairs(monsters:GetChildren()) do
                    if m:IsA("Model") and isTwistedModel(m) then
                        espEnsure(m, twistedDisplayName(m.Name), COLORS.Twisteds, origin, seen)
                    end
                end
            end
        end

        if C.espMachines then
            local gens = room:FindFirstChild("Generators")
            if gens then
                for _, m in ipairs(gens:GetChildren()) do
                    if m:IsA("Model") then
                        espEnsure(m, "Machine", COLORS.Machines, origin, seen)
                    end
                end
            end
        end

        if C.espCapsules then
            local items = room:FindFirstChild("Items")
            if items then
                for _, it in ipairs(items:GetChildren()) do
                    if (it:IsA("Model") or it:IsA("BasePart")) and it.Name ~= "FakeCapsule" and it.Name:lower():find("capsule") then
                        espEnsure(it, capsuleDisplayName(it.Name), COLORS.Capsules, origin, seen)
                    end
                end
            end
        end
    end

    if C.espPlayers then
        for _, plr in ipairs(Players:GetPlayers()) do
            if plr ~= LP and plr.Character then
                espEnsure(plr.Character, plr.DisplayName, COLORS.Players, origin, seen)
            end
        end
    end

    for inst, e in pairs(espTracked) do
        if not seen[inst] then
            destroy(e.hl)
            destroy(e.bb)
            espTracked[inst] = nil
        end
    end
end

-- ============================================================
-- AUTO SKILL CHECK
-- ============================================================
local SKILL = {
    RANDOM_MIN = 0.35,
    RANDOM_MAX = 0.65,
    CHECK_GAP = 0.35,
    MOTION_GRACE = 0.25,
    BAR_MAX_SPEED = 3000,
    CIRCLE_MAX_RATE = 20000,
    CIRCLE_FALLBACK_BAND = 12,
    FIND_INTERVAL = 0.35,
    PRESS_COOLDOWN = 0.25,
    SPACE_HOLD = 0.05,
    SPACE_MIN_HOLD = 0.015,
    Bar = { Reverses = true, Rate = 0, Aim = 0.5, Pressed = false, Frame = 0.005, Last = nil, LastTime = 0, LastMove = 0, StartValue = 0, StartTime = 0 },
    Circle = { Reverses = false, Rate = 0, Aim = 0.5, Pressed = false, Frame = 0.005, Last = nil, LastTime = 0, LastMove = 0, StartValue = 0, StartTime = 0 },
    parts = nil,
    lastFind = 0,
    lastPress = 0,
    lastTap = 0,
}

local MARKER_NAMES = { Marker = true, Needle = true, Cursor = true, Pointer = true, Line = true, ShrinkingCircle = true }
local GOLD_NAMES = { GoldArea = true, PerfectArea = true, YellowCircle = true }
local GREY_NAMES = { GreyCircle = true, GrayCircle = true }
local HOLE_NAMES = { CenterHole = true, BlackCircle = true, Center = true }
local REQUIRED_NAMES = { RequiredArea = true, SuccessArea = true, SafeArea = true, HitArea = true, GoodArea = true, Goal = true, Zone = true }

local nativeKeypress = (type(keypress) == "function") and keypress or nil
local nativeKeyrelease = (type(keyrelease) == "function") and keyrelease or nil

local function tapKey(vk, keyCode)
    if nativeKeypress and nativeKeyrelease then
        local ok = pcall(nativeKeypress, vk)
        if ok then
            task.delay(0.05, function() pcall(nativeKeyrelease, vk) end)
            return
        end
    end
    pcall(function() VirtualInputManager:SendKeyEvent(true, keyCode, false, game) end)
    task.delay(0.05, function()
        pcall(function() VirtualInputManager:SendKeyEvent(false, keyCode, false, game) end)
    end)
end

local function pressSpace(hold)
    hold = hold or SKILL.SPACE_HOLD
    if nativeKeypress and nativeKeyrelease then
        local ok = pcall(nativeKeypress, 0x20)
        if ok then
            task.delay(hold, function() pcall(nativeKeyrelease, 0x20) end)
            return
        end
    end
    pcall(function() VirtualInputManager:SendKeyEvent(true, Enum.KeyCode.Space, false, game) end)
    task.delay(hold, function()
        pcall(function() VirtualInputManager:SendKeyEvent(false, Enum.KeyCode.Space, false, game) end)
    end)
end

local function skillRollAim()
    return SKILL.RANDOM_MIN + math.random() * (SKILL.RANDOM_MAX - SKILL.RANDOM_MIN)
end

local function skillTrack(S, value)
    local now = os.clock()
    if S.Last == nil then
        S.Last, S.LastTime, S.LastMove = value, now, 0
        return false
    end
    local delta = value - S.Last
    if math.abs(delta) > 0.5 then
        local frame = now - S.LastTime
        if now - S.LastMove > SKILL.CHECK_GAP then
            S.Pressed = false
            S.Rate = 0
            S.Aim = skillRollAim()
            S.StartValue, S.StartTime = value, now
        else
            if S.Reverses and S.Rate ~= 0 and (delta > 0) ~= (S.Rate > 0) then
                S.StartValue, S.StartTime = S.Last, S.LastTime
            end
            local elapsed = now - S.StartTime
            if elapsed >= 0.03 then
                S.Rate = (value - S.StartValue) / elapsed
            elseif frame > 0 then
                S.Rate = delta / frame
            end
            if frame > 0 then
                S.Frame = frame
            end
        end
        S.LastMove = now
        S.Last, S.LastTime = value, now
    end
    return now - S.LastMove <= SKILL.MOTION_GRACE
end

local function hasScreenRect(instance)
    if not instance then return false end
    local ok, has = pcall(function() return instance.AbsolutePosition ~= nil end)
    return ok and has == true
end

local function findNamedScreenObject(root, names)
    if not root then return nil end
    for name in pairs(names) do
        local direct = root:FindFirstChild(name)
        if direct and hasScreenRect(direct) then return direct end
    end
    for _, descendant in ipairs(root:GetDescendants()) do
        if names[descendant.Name] and hasScreenRect(descendant) then return descendant end
    end
    return nil
end

local function findSkillCheckParts(frame)
    if not frame then return nil end
    local marker = findNamedScreenObject(frame, MARKER_NAMES)
    local gold = findNamedScreenObject(frame, GOLD_NAMES)
    local required = findNamedScreenObject(frame, REQUIRED_NAMES)
    if not marker or not (gold or required) then return nil end
    return {
        frame = frame,
        marker = marker,
        gold = gold or required,
        required = required,
        grey = findNamedScreenObject(frame, GREY_NAMES),
        hole = findNamedScreenObject(frame, HOLE_NAMES),
        circle = marker.Name == "ShrinkingCircle" or (gold and gold.Name == "YellowCircle"),
    }
end

local function getSkillCheckFrame()
    local playerGui = LP:FindFirstChild("PlayerGui")
    if not playerGui then
        SKILL.parts = nil
        return nil
    end
    local circleGui = playerGui:FindFirstChild("CircleSkillCheckGui")
    if SKILL.parts and (circleGui ~= nil) ~= (SKILL.parts.circle == true) then
        SKILL.parts = nil
    end
    local parts = SKILL.parts
    if parts and parts.frame.Parent and parts.marker.Parent and parts.gold.Parent
        and hasScreenRect(parts.marker) and hasScreenRect(parts.gold) then
        return parts
    end
    SKILL.parts = nil
    parts = findSkillCheckParts(circleGui)
    if parts then
        SKILL.parts = parts
        return parts
    end
    local now = os.clock()
    if now - SKILL.lastFind < SKILL.FIND_INTERVAL then return nil end
    SKILL.lastFind = now
    local skillchecks = playerGui:FindFirstChild("Skillchecks")
    parts = findSkillCheckParts(skillchecks and skillchecks:FindFirstChild("Horizontal"))
    if parts then
        SKILL.parts = parts
        return parts
    end
    return nil
end

local function sampleBar(marker)
    local pos = marker.AbsolutePosition
    if not pos then return false end
    return skillTrack(SKILL.Bar, pos.X)
end

local function circleDiameter(part)
    local size = part.AbsoluteSize
    if size and size.X > 0 then return size.X end
    local container = part.Parent
    local position = part.AbsolutePosition
    if not (container and position) then return nil end
    local corner = container.AbsolutePosition
    if not corner then return nil end
    local shadow = container.Parent and container.Parent:FindFirstChild("Shadow")
    local shadowPosition = shadow and shadow.AbsolutePosition
    local width = shadowPosition and (corner.X - shadowPosition.X) / 0.1 or 280
    if width <= 0 then width = 280 end
    return 2 * (corner.X + width / 2 - position.X)
end

local function sampleCircle(marker)
    local value = circleDiameter(marker)
    if not value then return false, 0 end
    return skillTrack(SKILL.Circle, value), SKILL.Circle.Frame
end

local function shouldPressCircle(parts, lead)
    local marker, yellow = parts.marker, parts.gold
    local moving, dt = sampleCircle(marker)
    local Circle = SKILL.Circle
    if Circle.Pressed or not moving then return false end

    local markerSize = circleDiameter(marker)
    local yellowOuter = yellow and circleDiameter(yellow)
    if not (markerSize and yellowOuter) then return false end

    local yellowInner = 0
    if parts.hole then
        yellowInner = circleDiameter(parts.hole) or 0
    end
    if yellowInner <= 0 or yellowInner >= yellowOuter then
        yellowInner = math.max(0, yellowOuter - SKILL.CIRCLE_FALLBACK_BAND)
    end

    local rate = math.clamp(Circle.Rate, -SKILL.CIRCLE_MAX_RATE, SKILL.CIRCLE_MAX_RATE)
    local predicted = markerSize + rate * (lead / 1000)
    local aim = yellowOuter - Circle.Aim * (yellowOuter - yellowInner)
    local press = predicted <= aim and predicted >= yellowInner

    if not press and parts.grey and dt > 0 and rate < 0 then
        local greySize = circleDiameter(parts.grey)
        if greySize then
            local inGrey = predicted <= greySize and predicted > yellowOuter
            if inGrey and predicted + rate * dt < yellowInner then
                press = true
            end
        end
    end

    if press then Circle.Pressed = true end
    return press
end

local function shouldPressBar(parts, lead)
    local marker, gold, required = parts.marker, parts.gold, parts.required
    local moving = sampleBar(marker)
    local Bar = SKILL.Bar
    if Bar.Pressed or not moving then return false end

    local markerPos = marker.AbsolutePosition
    local goldPos, goldSize = gold.AbsolutePosition, gold.AbsoluteSize
    if not (markerPos and goldPos and goldSize) then return false end

    local reqPos = required and required.AbsolutePosition
    local goldStart = goldPos.X
    local goldWidth = goldSize.X
    if goldWidth <= 0 and reqPos and required ~= gold then
        goldWidth = goldStart - reqPos.X
    end
    local goldFinish = goldStart + goldWidth
    if goldFinish <= goldStart then return false end

    local velocity = math.clamp(Bar.Rate, -SKILL.BAR_MAX_SPEED, SKILL.BAR_MAX_SPEED)
    local predicted = markerPos.X + velocity * (lead / 1000)
    local forward = velocity >= 0
    local aim
    if forward then
        aim = goldStart + Bar.Aim * (goldFinish - goldStart)
    else
        aim = goldFinish - Bar.Aim * (goldFinish - goldStart)
    end

    local press = false
    if forward then
        press = predicted >= aim and predicted <= goldFinish
    else
        press = predicted <= aim and predicted >= goldStart
    end

    if not press and required then
        local reqSize = required.AbsoluteSize
        local reqWidth = reqSize and reqSize.X or 0
        if reqWidth <= 0 then reqWidth = goldWidth * 3 end
        if reqPos then
            local pastGold
            if forward then
                pastGold = predicted > goldFinish
            else
                pastGold = predicted < goldStart
            end
            if pastGold and predicted >= reqPos.X and predicted <= reqPos.X + reqWidth then
                press = true
            end
        end
    end

    if press then Bar.Pressed = true end
    return press
end

local function shouldPressSkillCheck(parts, lead)
    if parts.circle then
        return shouldPressCircle(parts, lead)
    end
    return shouldPressBar(parts, lead)
end

local function treadmillCheck(now)
    local playerGui = LP:FindFirstChild("PlayerGui")
    local gui = playerGui and playerGui:FindFirstChild("TreadmillTapSkillCheckGui")
    if not gui then return false end
    local frame = gui:FindFirstChild("TapSkillCheckFrame")
    local container = frame and frame:FindFirstChild("Container")
    local counter = container and container:FindFirstChild("TapCounter")
    local text = counter and counter.Text
    local done, needed = nil, nil
    if type(text) == "string" then
        done, needed = text:match("^%s*(%d+)%s*/%s*(%d+)%s*$")
    end
    local complete = done and needed and tonumber(done) >= tonumber(needed)
    if not complete then
        local tapDelay = 1 / 24
        if now - SKILL.lastTap >= tapDelay then
            SKILL.lastTap = now
            pressSpace(math.clamp(tapDelay * 0.4, SKILL.SPACE_MIN_HOLD, SKILL.SPACE_HOLD))
        end
    end
    return true
end

local function doAutoSkillCheck()
    if not running or not C.autoSkill then return end
    local now = os.clock()
    if treadmillCheck(now) then return end
    if now - SKILL.lastPress < SKILL.PRESS_COOLDOWN then return end
    local parts = getSkillCheckFrame()
    if not parts then return end
    local press = shouldPressSkillCheck(parts, 35)
    if press then
        pressSpace()
        SKILL.lastPress = now
    end
end

-- ============================================================
-- SPEED (CFrame) / NOCLIP
-- ============================================================
local function kmMaxSpeed()
    local ok, v = pcall(function() return LP:GetAttribute("KM_MAX_PLAYER_SPEED") end)
    if ok and type(v) == "number" and v > 0 then return v end
    return 25
end

local function speedTarget()
    local pct = math.clamp(C.speedPct or 130, 100, 300)
    return kmMaxSpeed() * pct / 100
end

local noclipSaved = nil
local noclipChar = nil

local function enableNoclip()
    local char = LP.Character
    if not char then return end
    if noclipChar ~= char then
        noclipChar = char
        noclipSaved = {}
    end
    if not noclipSaved then noclipSaved = {} end
    for _, part in ipairs(char:GetDescendants()) do
        if part:IsA("BasePart") then
            if noclipSaved[part] == nil then noclipSaved[part] = part.CanCollide end
            part.CanCollide = false
        end
    end
    local hum = getHum()
    if hum then
        pcall(function()
            hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
        end)
    end
end

local function restoreNoclip()
    if noclipSaved then
        for part, state in pairs(noclipSaved) do
            if part.Parent then pcall(function() part.CanCollide = state end) end
        end
    else
        local char = LP.Character
        if char then
            for _, part in ipairs(char:GetDescendants()) do
                if part:IsA("BasePart") then part.CanCollide = true end
            end
        end
    end
    noclipSaved = nil
    noclipChar = nil
    local hum = getHum()
    if hum then
        pcall(function()
            hum:SetStateEnabled(Enum.HumanoidStateType.Climbing, true)
        end)
    end
end

connect(RunService.Stepped, function()
    if not running then return end
    local char = LP.Character
    if C.noclip and char then
        if noclipChar ~= char then enableNoclip() end
        for _, part in ipairs(char:GetDescendants()) do
            if part:IsA("BasePart") and part.CanCollide then
                part.CanCollide = false
            end
        end
    end
end)

connect(RunService.RenderStepped, function(dt)
    if not running or not C.speed then return end
    local hum = getHum()
    local hrp = getHRP()
    if not hum or not hrp or hum.Health <= 0 then return end
    local dir = hum.MoveDirection
    if dir.Magnitude < 0.01 then return end
    dir = Vector3.new(dir.X, 0, dir.Z)
    if dir.Magnitude < 0.01 then return end
    dir = dir.Unit
    local extra = speedTarget() - hum.WalkSpeed
    if extra <= 0 then return end
    local step = math.min(extra * dt, 6)
    hrp.CFrame = hrp.CFrame + dir * step
end)

-- ============================================================
-- AUTO FARM MACHINES
-- ============================================================
local farmStatusCard, elevatorStatusCard, capsuleStatusCard
local farmState = { target = nil, firedAt = 0, startAmount = nil, status = "", lastHealth = nil, lastChar = nil, avoid = {} }

local function readValue(inst)
    if not inst then return nil end
    local ok, v = pcall(function() return inst.Value end)
    if ok and v ~= nil then return v end
    local ok2, a = pcall(function() return inst:GetAttribute("Value") end)
    if ok2 then return a end
    return nil
end

local function machineDone(model)
    local stats = model:FindFirstChild("Stats")
    if not stats then return true end
    local comp = stats:FindFirstChild("Completed")
    if comp then
        local v = readValue(comp)
        if v == true then return true end
    end
    local a = stats:GetAttribute("Completed")
    if a == true then return true end
    local cur = tonumber(readValue(stats:FindFirstChild("CurrentAmount")))
    local req = tonumber(readValue(stats:FindFirstChild("RequiredAmount")))
    if cur and req and req > 0 then return cur >= req end
    return false
end

local function machineStand(model)
    local folder = model:FindFirstChild("TeleportPositions")
    local stand = folder and folder:FindFirstChild("TeleportPosition")
    if stand and stand:IsA("BasePart") then return stand end
    local promptPart = model:FindFirstChild("Prompt")
    if promptPart and promptPart:IsA("BasePart") then return promptPart end
    return model:FindFirstChildWhichIsA("BasePart", true)
end

local function machinePrompt(model)
    local p = model:FindFirstChild("Prompt")
    if p then
        if p:IsA("ProximityPrompt") then return p end
        local pp = p:FindFirstChildWhichIsA("ProximityPrompt", true)
        if pp then return pp end
    end
    return model:FindFirstChildWhichIsA("ProximityPrompt", true)
end

local function machineEngagedByMe(model)
    local stats = model:FindFirstChild("Stats")
    if not stats then return false end
    for i = 1, 8 do
        local slot = i == 1 and "ActivePlayer" or ("ActivePlayer" .. i)
        local holder = stats:FindFirstChild(slot)
        if holder then
            local val = readValue(holder)
            local nm = nil
            if typeof(val) == "Instance" then
                nm = val.Name
            elseif type(val) == "string" then
                nm = val
            end
            if nm == LP.Name then return true end
        end
    end
    return false
end

local function setFarmStatus(text)
    if farmState.status ~= text then
        farmState.status = text
        if farmStatusCard then
            pcall(function() farmStatusCard:Set(nil, text) end)
        end
    end
end

local function getTwistedPositions()
    local list = {}
    local map = getMap()
    local monsters = map and map:FindFirstChild("Monsters")
    if monsters then
        for _, m in ipairs(monsters:GetChildren()) do
            if m:IsA("Model") and isTwistedModel(m) then
                local ok, pivot = pcall(function() return m:GetPivot().Position end)
                if ok and pivot then list[#list + 1] = pivot end
            end
        end
    end
    return list
end

local function findSafeSpot(fromPos)
    local threats = getTwistedPositions()
    local nearestPos = nil
    local nearestDist = math.huge
    for _, tp in ipairs(threats) do
        local dx = tp.X - fromPos.X
        local dz = tp.Z - fromPos.Z
        local d = math.sqrt(dx * dx + dz * dz)
        if d < nearestDist then
            nearestDist = d
            nearestPos = tp
        end
    end

    local dirs = {}
    if nearestPos then
        local fx = nearestPos.X - fromPos.X
        local fz = nearestPos.Z - fromPos.Z
        local len = math.sqrt(fx * fx + fz * fz)
        if len > 0.01 then
            local ux, uz = -fx / len, -fz / len
            dirs[#dirs + 1] = Vector3.new(ux, 0, uz)
            dirs[#dirs + 1] = Vector3.new(ux - uz, 0, uz + ux).Unit
            dirs[#dirs + 1] = Vector3.new(ux + uz, 0, uz - ux).Unit
        end
    end
    if #dirs == 0 then
        dirs = { Vector3.new(1, 0, 0), Vector3.new(-1, 0, 0), Vector3.new(0, 0, 1), Vector3.new(0, 0, -1) }
    end

    local bestSpot, bestScore = nil, -math.huge
    for _, d in ipairs(dirs) do
        for _, radius in ipairs({ 40, 60, 80 }) do
            local c = fromPos + d * radius
            local ray = workspace:Raycast(Vector3.new(c.X, fromPos.Y + 60, c.Z), Vector3.new(0, -200, 0))
            if ray then
                local spot = ray.Position + Vector3.new(0, 3, 0)
                local minDist = math.huge
                for _, tp in ipairs(threats) do
                    local dx = tp.X - spot.X
                    local dz = tp.Z - spot.Z
                    local dd = math.sqrt(dx * dx + dz * dz)
                    if dd < minDist then minDist = dd end
                end
                if minDist > bestScore then
                    bestScore = minDist
                    bestSpot = spot
                end
                if minDist >= 40 then return spot end
            end
        end
    end
    if bestSpot then return bestSpot end
    return fromPos + (dirs[1] or Vector3.new(1, 0, 0)) * 45
end

-- ============================================================
-- ELEVATOR + CAPSULES
-- ============================================================
local elevatorState = { lastStatus = "" }
local capsuleState = { lastFire = 0, lastStatus = "" }
local capsuleTries = setmetatable({}, { __mode = "k" })

local function setElevatorStatus(text)
    if elevatorState.lastStatus ~= text then
        elevatorState.lastStatus = text
        if elevatorStatusCard then pcall(function() elevatorStatusCard:Set(nil, text) end) end
    end
end

local function setCapsuleStatus(text)
    if capsuleState.lastStatus ~= text then
        capsuleState.lastStatus = text
        if capsuleStatusCard then pcall(function() capsuleStatusCard:Set(nil, text) end) end
    end
end

local function getOpenElevator()
    local folder = workspace:FindFirstChild("Elevators")
    if not folder then return nil end
    for _, elev in ipairs(folder:GetChildren()) do
        if elev:IsA("Model") then
            local opened = elev:FindFirstChild("Opened")
            if opened then
                local ok, v = pcall(function() return opened.Value end)
                if ok and v == true then return elev end
                local ok2, a = pcall(function() return opened:GetAttribute("Value") end)
                if ok2 and a == true then return elev end
            end
        end
    end
    return nil
end

local function elevatorBaseOf(elev)
    local base = elev:FindFirstChild("Base")
    if base and base:IsA("BasePart") then return base end
    local hitbox = elev:FindFirstChild("ElevatorHitBox")
    if hitbox and hitbox:IsA("BasePart") then return hitbox end
    local zones = elev:FindFirstChild("SpawnZones")
    if zones and zones:IsA("BasePart") then return zones end
    return elev:FindFirstChildWhichIsA("BasePart", true)
end

local function elevatorStep()
    local elev = getOpenElevator()
    if not elev then
        setElevatorStatus("Elevator: closed")
        return false
    end
    local hrp = getHRP()
    local hum = getHum()
    if not hrp or not hum or hum.Health <= 0 then return false end
    local base = elevatorBaseOf(elev)
    if not base then
        setElevatorStatus("Elevator: base not found")
        return false
    end
    local target = base.Position + Vector3.new(0, 3, 0)
    if (hrp.Position - target).Magnitude > 4 then
        pcall(function() hrp.CFrame = CFrame.new(target) end)
    end
    setElevatorStatus("Elevator open — going in")
    return true
end

local function getCapsuleList()
    local list = {}
    local map = getMap()
    local items = map and map:FindFirstChild("Items")
    if items then
        for _, it in ipairs(items:GetChildren()) do
            if (it:IsA("Model") or it:IsA("BasePart"))
                and it.Name ~= "FakeCapsule"
                and it.Name:lower():find("capsule")
                and (capsuleTries[it] or 0) < 6 then
                list[#list + 1] = it
            end
        end
    end
    return list
end

local function capsulePart(it)
    if it:IsA("BasePart") then return it end
    local p = it.PrimaryPart
    if p then return p end
    return it:FindFirstChildWhichIsA("BasePart", true)
end

local function capsuleStep()
    local hrp = getHRP()
    local hum = getHum()
    if not hrp or not hum or hum.Health <= 0 then return false end
    local list = getCapsuleList()
    if #list == 0 then
        setCapsuleStatus("Capsules: none")
        return false
    end
    local best, bestDist = nil, math.huge
    for _, it in ipairs(list) do
        local part = capsulePart(it)
        if part then
            local d = (part.Position - hrp.Position).Magnitude
            if d < bestDist then best, bestDist = it, d end
        end
    end
    if not best then return false end
    local part = capsulePart(best)
    if not part then return false end

    if bestDist > 4 then
        pcall(function() hrp.CFrame = CFrame.new(part.Position + Vector3.new(0, 3, 0)) end)
    end

    local now = os.clock()
    if now - capsuleState.lastFire >= 0.35 then
        capsuleState.lastFire = now
        capsuleTries[best] = (capsuleTries[best] or 0) + 1
        local prompt = best:FindFirstChildWhichIsA("ProximityPrompt", true)
        if prompt and type(fireproximityprompt) == "function" then
            pcall(fireproximityprompt, prompt)
        end
        tapKey(0x45, Enum.KeyCode.E)
        if type(firetouchinterest) == "function" then
            pcall(firetouchinterest, hrp, part, 0)
            pcall(firetouchinterest, hrp, part, 1)
        end
    end
    setCapsuleStatus("Capsules: " .. #list)
    return true
end

local function farmStep()
    local room = getMap()
    local hrp = getHRP()
    local hum = getHum()
    if not room or not hrp or not hum or hum.Health <= 0 then
        farmState.target = nil
        setFarmStatus("Waiting for round...")
        return
    end

    local now = os.clock()
    if farmState.lastChar ~= LP.Character then
        farmState.lastChar = LP.Character
        farmState.lastHealth = hum.Health
    end

    local threats = getTwistedPositions()
    local nearestThreat = math.huge
    for _, tp in ipairs(threats) do
        local dx = tp.X - hrp.Position.X
        local dz = tp.Z - hrp.Position.Z
        local dd = math.sqrt(dx * dx + dz * dz)
        if dd < nearestThreat then nearestThreat = dd end
    end

    if hum.Health < (farmState.lastHealth or hum.Health) - 0.01 then
        if farmState.target then
            farmState.avoid[farmState.target] = now + 25
        end
        farmState.target = nil
        farmState.startAmount = nil
        farmState.firedAt = 0
        setFarmStatus("Hit! Switching machine")
    elseif nearestThreat < 25 and farmState.target then
        farmState.avoid[farmState.target] = now + 30
        farmState.target = nil
        farmState.startAmount = nil
        farmState.firedAt = 0
        setFarmStatus("Twisted close! Switching")
    end
    farmState.lastHealth = hum.Health

    local gens = room:FindFirstChild("Generators")
    if not gens then
        farmState.target = nil
        setFarmStatus("Waiting for machines...")
        return
    end

    local function tooCloseToTwisted(pos)
        for _, tp in ipairs(threats) do
            local dx = tp.X - pos.X
            local dz = tp.Z - pos.Z
            if dx * dx + dz * dz < 30 * 30 then return true end
        end
        return false
    end

    local best, bestDist = nil, math.huge
    local incomplete, avoidedCount, dangerCount = 0, 0, 0
    for _, model in ipairs(gens:GetChildren()) do
        if model:IsA("Model") and not machineDone(model) then
            local stand = machineStand(model)
            if stand then
                incomplete = incomplete + 1
                local expiry = farmState.avoid[model]
                if expiry and now < expiry then
                    avoidedCount = avoidedCount + 1
                elseif tooCloseToTwisted(stand.Position) then
                    dangerCount = dangerCount + 1
                else
                    local d = (stand.Position - hrp.Position).Magnitude
                    if d < bestDist then
                        best, bestDist = model, d
                    end
                end
            end
        end
    end

    if not best then
        farmState.target = nil
        if incomplete == 0 then
            setFarmStatus("All machines done")
        else
            setFarmStatus(string.format("Waiting: %d avoided, %d near Twisted", avoidedCount, dangerCount))
            if tooCloseToTwisted(hrp.Position) then
                local spot = findSafeSpot(hrp.Position)
                if spot then pcall(function() hrp.CFrame = CFrame.new(spot) end) end
            end
        end
        return
    end

    if farmState.target ~= best then
        farmState.target = best
        farmState.firedAt = 0
        farmState.startAmount = nil
    end

    local stand = machineStand(best)
    if bestDist > 5 then
        pcall(function() hrp.CFrame = CFrame.new(stand.Position + Vector3.new(0, 3, 0)) end)
        setFarmStatus("Going to machine")
        return
    end

    local stats = best:FindFirstChild("Stats")
    local cur = tonumber(readValue(stats and stats:FindFirstChild("CurrentAmount"))) or 0
    local req = tonumber(readValue(stats and stats:FindFirstChild("RequiredAmount"))) or 0
    local engaged = machineEngagedByMe(best)

    if farmState.startAmount == nil then
        farmState.startAmount = cur
    end

    if engaged or cur > farmState.startAmount then
        setFarmStatus(string.format("Working: %d/%d", math.floor(cur), math.floor(req)))
    else
        if now - farmState.firedAt >= 1.2 then
            farmState.firedAt = now
            local prompt = machinePrompt(best)
            local promptPart = best:FindFirstChild("Prompt")
            if promptPart and promptPart:IsA("BasePart") then
                if (promptPart.Position - hrp.Position).Magnitude > 10 then
                    pcall(function() hrp.CFrame = CFrame.new(promptPart.Position + Vector3.new(0, 3, 0)) end)
                end
                local cam = workspace.CurrentCamera
                if cam then
                    pcall(function() cam.CFrame = CFrame.lookAt(cam.CFrame.Position, promptPart.Position) end)
                end
            end
            if prompt and type(fireproximityprompt) == "function" then
                pcall(fireproximityprompt, prompt)
            end
            tapKey(0x45, Enum.KeyCode.E)
            setFarmStatus("Starting machine...")
        end
    end
end

-- ============================================================
-- UI (Sincerity Hub)
-- ============================================================
local VisualsTab = Window:CreateTab({ Name = "Visuals", Icon = "eye", Order = 1, Description = "ESP" })
local AutomationTab = Window:CreateTab({ Name = "Automation", Icon = "star", Order = 2, Description = "Skill check & farm" })
local MovementTab = Window:CreateTab({ Name = "Movement", Icon = "moon", Order = 3, Description = "Speed & noclip" })
local ExtrasTab = Window:CreateTab({ Name = "Extras", Icon = "gear", Order = 4, Description = "About" })

-- Visuals
local espSec = VisualsTab:CreateSection({ Name = "Visuals ESP" })
espSec:CreateToggle({ Name = "Twisteds ESP", Id = "dw_esp_twisteds", Default = C.espTwisteds, Callback = function(v) C.espTwisteds = v end })
espSec:CreateToggle({ Name = "Machine ESP", Id = "dw_esp_machines", Default = C.espMachines, Callback = function(v) C.espMachines = v end })
espSec:CreateToggle({ Name = "Capsule ESP", Id = "dw_esp_capsules", Default = C.espCapsules, Callback = function(v) C.espCapsules = v end })
espSec:CreateToggle({ Name = "Players ESP", Id = "dw_esp_players", Default = C.espPlayers, Callback = function(v) C.espPlayers = v end })
espSec:CreateSlider({ Name = "ESP distance (studs)", Id = "dw_esp_dist", Min = 100, Max = 3000, Default = C.espDist, Callback = function(v) C.espDist = v end })

-- Automation
local skillSec = AutomationTab:CreateSection({ Name = "Skill Check" })
skillSec:CreateToggle({ Name = "Auto Perfect Skill Check", Id = "dw_skillcheck", Default = C.autoSkill, Callback = function(v) C.autoSkill = v end })
skillSec:CreateParagraph({ Name = "Info", Text = "Presses Space when the marker is in the golden zone (bar, circle, treadmill)." })

local farmSec = AutomationTab:CreateSection({ Name = "Auto Farm" })
farmSec:CreateToggle({ Name = "Auto Farm Machines", Id = "dw_autofarm", Default = C.autoFarm, Callback = function(v)
    C.autoFarm = v
    if not v then
        farmState.target = nil
        farmState.startAmount = nil
        farmState.firedAt = 0
        setFarmStatus("Idle")
    else
        farmState.lastChar = nil
        farmState.lastHealth = nil
        farmState.avoid = {}
        farmState.target = nil
        farmState.startAmount = nil
        farmState.firedAt = 0
        setFarmStatus("Auto farm: ON")
    end
end })
farmStatusCard = farmSec:CreateParagraph({ Name = "Farm status", Text = "Idle" })

local elevSec = AutomationTab:CreateSection({ Name = "Auto Elevator" })
elevSec:CreateToggle({ Name = "Auto Elevator", Id = "dw_autoelevator", Default = C.autoElevator, Callback = function(v)
    C.autoElevator = v
    if not v then setElevatorStatus("Elevator: OFF") end
end })
elevatorStatusCard = elevSec:CreateParagraph({ Name = "Elevator status", Text = "Elevator: OFF" })

local capSec = AutomationTab:CreateSection({ Name = "Capsules" })
capSec:CreateToggle({ Name = "Auto Collect Capsules", Id = "dw_autocapsules", Default = C.autoCapsules, Callback = function(v)
    C.autoCapsules = v
    if not v then setCapsuleStatus("Capsules: OFF") end
end })
capsuleStatusCard = capSec:CreateParagraph({ Name = "Capsules status", Text = "Capsules: OFF" })

-- Movement
local moveSec = MovementTab:CreateSection({ Name = "Movement" })
moveSec:CreateToggle({ Name = "WalkSpeed", Id = "dw_speed", Default = C.speed, Callback = function(v) C.speed = v end })
moveSec:CreateSlider({ Name = "WalkSpeed value", Id = "dw_speed_value", Min = 100, Max = 300, Default = C.speedPct, Callback = function(v) C.speedPct = v end })
moveSec:CreateToggle({ Name = "Noclip", Id = "dw_noclip", Default = C.noclip, Callback = function(v)
    C.noclip = v
    if v then enableNoclip() else restoreNoclip() end
end })

-- Extras
local aboutSec = ExtrasTab:CreateSection({ Name = "About" })
aboutSec:CreateParagraph({ Name = "Sincerity Hub | Dandy's World", Text = "ESP · Auto Perfect Skill Check · Auto Farm Machines · Speed · Noclip" })
local extraSec = ExtrasTab:CreateSection({ Name = "Other" })
extraSec:CreateButton({ Name = "Unload script", Callback = function() stop() end })
extraSec:CreateButton({ Name = "Debug: print map info", Callback = function()
    local cur = workspace:FindFirstChild("CurrentRoom")
    local map = getMap()
    print("[Sincerity Hub DW] CurrentRoom:", tostring(cur), "| map:", map and map.Name or "nil")
    if map then
        for _, c in ipairs(map:GetChildren()) do
            print("  child:", c.Name, c.ClassName)
        end
        local monsters = map:FindFirstChild("Monsters")
        if monsters then
            local count = 0
            for _, c in ipairs(monsters:GetChildren()) do
                if c:IsA("Model") and isTwistedModel(c) then count = count + 1 end
            end
            print("  Monsters children:", #monsters:GetChildren(), "| twisted matched:", count)
            for _, c in ipairs(monsters:GetChildren()) do
                if c:IsA("Model") then print("    ", c.Name) end
            end
        end
    end
    notify("Map info printed to console")
end })

-- ============================================================
-- LOOPS & CLEANUP
-- ============================================================
local espElapsed = 0
connect(RunService.Heartbeat, function(dt)
    if not running then return end
    espElapsed = espElapsed + dt
    if espElapsed < 0.2 then return end
    espElapsed = 0
    local ok, err = pcall(updateEsp)
    if not ok then warn("[Sincerity Hub DW] ESP: " .. tostring(err)) end
end)

connect(RunService.RenderStepped, function()
    if not running then return end
    local ok, err = pcall(doAutoSkillCheck)
    if not ok then warn("[Sincerity Hub DW] SkillCheck: " .. tostring(err)) end
end)

task.spawn(function()
    while running do
        local handled = false
        if C.autoElevator then
            local ok, res = pcall(elevatorStep)
            if ok and res then handled = true end
        end
        if not handled and C.autoCapsules then
            local ok, res = pcall(capsuleStep)
            if ok and res then handled = true end
        end
        if not handled and C.autoFarm then
            local ok, err = pcall(farmStep)
            if not ok then warn("[Sincerity Hub DW] Farm: " .. tostring(err)) end
        end
        task.wait(0.1)
    end
end)

stop = function()
    if not running then return end
    running = false
    for _, con in ipairs(connections) do pcall(function() con:Disconnect() end) end
    connections = {}
    restoreNoclip()
    for inst, e in pairs(espTracked) do
        destroy(e.hl)
        destroy(e.bb)
    end
    espTracked = {}
    destroy(espFolder)
    destroy(espOverlay)
    pcall(function() Window:Destroy() end)
    if env[SESSION] and env[SESSION].Stop == stop then env[SESSION] = nil end
end
env[SESSION] = { Stop = stop }

VisualsTab:Select()
Window:Notify({ Title = "Sincerity Hub | Dandy's World", Content = "Loaded", Duration = 4 })
