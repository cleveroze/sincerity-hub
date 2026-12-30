--- ============================================================
---  Sincerity Hub | MM2
---  Discord server: https://zCgffKbYah
--- ============================================================

--[[
    Sincerity Hub | Murder Mystery 2
    UI: Sincerity Hub (feath3red/Sincerity-Hub)
    - Role ESP + dropped gun ESP
    - Aimbot (camera lock)
    - AutoFarm: coins / event tokens / Coin Farm
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local VirtualUser = game:GetService("VirtualUser")
local VirtualInputManager = game:GetService("VirtualInputManager")

local LP = Players.LocalPlayer
if not LP then error("[Sincerity Hub] Run on the client.") end

local env = (type(getgenv) == "function" and getgenv()) or _G
local SESSION = "__SincerityHub_MM2_Session_v1"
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
    espMurderer = true, espSheriff = true, espInnocents = false,
    espNames = true, espDistance = true, espTracers = false,
    espGun = true, espFill = 45, espMaxDist = 2000,
    -- Aimbot
    aim = false, aimFov = 150, aimSmooth = 45, aimPredict = 40,
    aimVisible = true, aimPart = "Head", aimOnlyGun = true,
    aimAutoShoot = false, aimCircle = false,
    -- Farm
    farmCoins = false, farmEvent = false, farmMode = "Teleport",
    farmSpeed = 95, farmDwell = 200,
    coinFarm = false, coinSpeed = 23, coinMaxDist = 1000, coinResetDelay = 5,
    -- Extras
    alerts = true, fullbright = false, fovOn = false, fov = 80,
    antiAfk = false, autoGun = false,
}

local COLORS = {
    Murderer = Color3.fromRGB(255, 60, 76),
    Sheriff = Color3.fromRGB(66, 139, 255),
    Hero = Color3.fromRGB(66, 139, 255),
    Innocent = Color3.fromRGB(255, 214, 70),
    Unknown = Color3.fromRGB(255, 214, 70),
    Gun = Color3.fromRGB(126, 233, 255),
}

local function hexColor(hex)
    local ok, c = pcall(Color3.fromHex, tostring(hex):sub(2))
    return ok and c or Color3.new(1, 1, 1)
end

local running = true
local connections = {}
local stop

local Window = Sincerity:CreateWindow({
    Title = "Sincerity Hub",
    Id = "SincerityHub_MM2",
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
        pcall(function() Window:Notify({ Title = "Sincerity Hub", Content = text, Duration = 4 }) end)
    end
end

-- ============================================================
-- VISUALS CONTAINERS
-- ============================================================
local visualFolder = Instance.new("Folder")
visualFolder.Name = "SincerityHub_LocalVisuals"
visualFolder.Parent = workspace

local hud = Instance.new("ScreenGui")
hud.Name = "SincerityHub_MM2_Overlay"
hud.ResetOnSpawn = false
hud.IgnoreGuiInset = true
hud.DisplayOrder = 80
hud.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
hud.Parent = LP:WaitForChild("PlayerGui", 10)
if not hud.Parent then
    pcall(function() Window:Destroy() end)
    error("[Sincerity Hub] PlayerGui unavailable")
end

-- FOV circle
local ring = Instance.new("Frame")
ring.Name = "AimFOV"
ring.AnchorPoint = Vector2.new(0.5, 0.5)
ring.Position = UDim2.fromScale(0.5, 0.5)
ring.BackgroundTransparency = 1
ring.BorderSizePixel = 0
ring.Visible = false
ring.Parent = hud

local ringCorner = Instance.new("UICorner")
ringCorner.CornerRadius = UDim.new(1, 0)
ringCorner.Parent = ring

local ringStroke = Instance.new("UIStroke")
ringStroke.Thickness = 1.5
ringStroke.Transparency = 0.15
ringStroke.Color = Color3.fromRGB(255, 200, 90)
ringStroke.Parent = ring

local function camera()
    return workspace.CurrentCamera
end

local function getHRP()
    local char = LP.Character
    return char and char:FindFirstChild("HumanoidRootPart")
end

local function getHum()
    local char = LP.Character
    return char and char:FindFirstChildOfClass("Humanoid")
end

local function aimRadius()
    local cam = camera()
    if not cam then return C.aimFov end
    return math.min(C.aimFov, math.max(10, math.min(cam.ViewportSize.X, cam.ViewportSize.Y) / 2 - 8))
end

-- ============================================================
-- ROLE / PLAYER HELPERS
-- ============================================================
local roleData, roleStamp, roleRemote = {}, 0, nil

local function record(plr)
    if os.clock() - roleStamp > 4 then return nil end
    local data = roleData[plr.Name] or roleData[tostring(plr.UserId)]
    return type(data) == "table" and data or nil
end

local function toolIn(plr, name)
    local char, bp = plr.Character, plr:FindFirstChildOfClass("Backpack")
    local t = char and char:FindFirstChild(name)
    if not t and bp then t = bp:FindFirstChild(name) end
    return t and t:IsA("Tool") and t or nil
end

local function roleOf(plr)
    if toolIn(plr, "Knife") then return "Murderer" end
    if toolIn(plr, "Gun") then
        local data = record(plr)
        return data and data.Role == "Hero" and "Hero" or "Sheriff"
    end
    local data = record(plr)
    if data and type(data.Role) == "string" and COLORS[data.Role] then return data.Role end
    return "Unknown"
end

local function alive(plr)
    local char = plr.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 or not char:FindFirstChild("HumanoidRootPart") then return false end
    local data = record(plr)
    return not (data and (data.Dead == true or data.Killed == true))
end

local function enabledRole(role)
    if role == "Murderer" then return C.espMurderer end
    if role == "Sheriff" or role == "Hero" then return C.espSheriff end
    return C.espInnocents
end

-- ============================================================
-- ESP: improved card-style tags
-- ============================================================
local function makeHighlight(adornee)
    local h = Instance.new("Highlight")
    h.Name = "SincerityHub_Highlight"
    h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    h.Adornee = adornee
    h.FillTransparency = 0.55
    h.OutlineTransparency = 0.08
    h.Enabled = false
    h.Parent = visualFolder
    return h
end

local function makeTag(adornee, color)
    local bb = Instance.new("BillboardGui")
    bb.Name = "SincerityHub_Tag"
    bb.Size = UDim2.fromOffset(200, 42)
    bb.StudsOffsetWorldSpace = Vector3.new(0, 3, 0)
    bb.AlwaysOnTop = true
    bb.MaxDistance = C.espMaxDist
    bb.Adornee = adornee
    bb.Parent = hud

    local text = Instance.new("TextLabel")
    text.Name = "Label"
    text.Size = UDim2.fromScale(1, 1)
    text.BackgroundTransparency = 1
    text.Font = Enum.Font.GothamSemibold
    text.TextSize = 12
    text.TextStrokeTransparency = 0.35
    text.TextColor3 = color
    text.Parent = bb

    return { bb = bb, text = text }
end

local hasDrawing = type(Drawing) == "table"
local function makeTracer(color)
    if not hasDrawing then return nil end
    local ok, line = pcall(function() return Drawing.new("Line") end)
    if not ok or not line then return nil end
    line.Color = color
    line.Thickness = 1.5
    line.Transparency = 0.8
    line.Visible = false
    return line
end

local tracked = {}
local drops = {}

local function removePlayer(plr)
    local entry = tracked[plr]
    if entry then
        destroy(entry.hl)
        if entry.tag then destroy(entry.tag.bb) end
        if entry.line then pcall(function() entry.line:Remove() end) end
        tracked[plr] = nil
    end
end

local function updatePlayers()
    local cam = camera()
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LP then
            local char = plr.Character
            local entry = tracked[plr]
            if entry and (entry.char ~= char or not char) then
                removePlayer(plr)
                entry = nil
            end

            local role = roleOf(plr)
            local show = char ~= nil and alive(plr) and enabledRole(role)

            if show and not entry then
                local head = char:FindFirstChild("Head") or char:FindFirstChild("HumanoidRootPart")
                if head then
                    local color = COLORS[role] or COLORS.Unknown
                    entry = {
                        char = char,
                        head = head,
                        role = role,
                        hl = makeHighlight(char),
                        tag = makeTag(head, color),
                        line = makeTracer(color),
                    }
                    tracked[plr] = entry
                end
            end

            if entry then
                local color = COLORS[role] or COLORS.Unknown
                entry.role = role
                entry.tag.text.TextColor3 = color
                if entry.line then entry.line.Color = color end

                local root = char:FindFirstChild("HumanoidRootPart")
                local head = char:FindFirstChild("Head") or root
                entry.head = head

                local dist = 0
                if cam and root then
                    dist = (root.Position - cam.CFrame.Position).Magnitude
                end
                local finalShow = show and dist <= C.espMaxDist

                entry.hl.Enabled = finalShow
                entry.hl.FillColor = color
                entry.hl.OutlineColor = color
                entry.hl.FillTransparency = 1 - C.espFill / 100

                local tag = entry.tag
                tag.bb.MaxDistance = C.espMaxDist
                local label = ""
                if C.espNames then
                    label = plr.DisplayName .. " | " .. role
                    if C.espDistance then
                        label = label .. " | " .. string.format("%d m", math.floor(dist + 0.5))
                    end
                elseif C.espDistance then
                    label = string.format("%d m", math.floor(dist + 0.5))
                end
                tag.bb.Enabled = finalShow and label ~= ""
                tag.text.Text = label

                if entry.line then
                    if finalShow and C.espTracers and cam and head then
                        local screen, onScreen = cam:WorldToViewportPoint(head.Position)
                        if onScreen and screen.Z > 0 then
                            local vp = cam.ViewportSize
                            entry.line.From = Vector2.new(vp.X / 2, vp.Y)
                            entry.line.To = Vector2.new(screen.X, screen.Y)
                            entry.line.Visible = true
                        else
                            entry.line.Visible = false
                        end
                    else
                        entry.line.Visible = false
                    end
                end
            end
        end
    end

    for plr in pairs(tracked) do
        if not plr.Parent then removePlayer(plr) end
    end
end

-- ===================== DROPPED GUN ESP =====================
local function isDrop(obj)
    return obj.Name == "GunDrop" and (obj:IsA("Model") or obj:IsA("BasePart"))
end

local function addDrop(obj)
    if drops[obj] or not isDrop(obj) then return end
    local base = obj:IsA("BasePart") and obj or obj:FindFirstChildWhichIsA("BasePart", true)
    if not base then return end

    local tag = makeTag(base, COLORS.Gun)
    tag.text.Text = "Dropped gun"

    local hl = makeHighlight(obj)
    hl.FillColor = COLORS.Gun
    hl.OutlineColor = COLORS.Gun

    drops[obj] = { hl = hl, tag = tag, base = base }
    if C.alerts then notify("Gun dropped — check the cyan ESP.") end
end

local function removeDrop(obj)
    local e = drops[obj]
    if not e then return end
    destroy(e.hl)
    destroy(e.tag.bb)
    drops[obj] = nil
end

local function updateDrops()
    local cam = camera()
    for obj, e in pairs(drops) do
        if not obj:IsDescendantOf(workspace) then
            removeDrop(obj)
        else
            e.hl.Enabled = C.espGun
            e.tag.bb.Enabled = C.espGun
            e.hl.FillTransparency = 1 - C.espFill / 100
            e.hl.FillColor = COLORS.Gun
            e.hl.OutlineColor = COLORS.Gun
            e.tag.text.TextColor3 = COLORS.Gun
            if cam then
                local d = (e.base.Position - cam.CFrame.Position).Magnitude
                e.tag.text.Text = string.format("Dropped gun | %d m", math.floor(d + 0.5))
            else
                e.tag.text.Text = "Dropped gun"
            end
        end
    end
end

-- ============================================================
-- AIMBOT (camera lock)
-- ============================================================
local function equippedGun()
    local char = LP.Character
    local gun = char and char:FindFirstChild("Gun")
    return gun and gun:IsA("Tool") and gun or nil
end

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true

local function visible(part, origin)
    if not C.aimVisible then return true end
    local cam = camera()
    local filter = { visualFolder }
    if LP.Character then filter[#filter + 1] = LP.Character end
    if cam then filter[#filter + 1] = cam end
    rayParams.FilterDescendantsInstances = filter
    local delta = part.Position - origin
    if delta.Magnitude < 0.001 then return true end
    local hit = workspace:Raycast(origin, delta, rayParams)
    return not hit or hit.Instance:IsDescendantOf(part.Parent)
end

local targetPart, targetPlayer = nil, nil
local lastAimScan = 0
local lastShot = 0

local function chooseTarget()
    targetPart, targetPlayer = nil, nil
    if not running or not C.aim or not alive(LP) then return end
    local cam = camera()
    if not cam then return end
    local center = cam.ViewportSize / 2
    local origin = cam.CFrame.Position
    local best = aimRadius()

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LP and alive(plr) and roleOf(plr) == "Murderer" then
            local char = plr.Character
            local part = char:FindFirstChild(C.aimPart)
                or char:FindFirstChild("UpperTorso")
                or char:FindFirstChild("Torso")
                or char:FindFirstChild("HumanoidRootPart")
            if part and part:IsA("BasePart") then
                local screen, onScreen = cam:WorldToViewportPoint(part.Position)
                if onScreen and screen.Z > 0 then
                    local d = (Vector2.new(screen.X, screen.Y) - center).Magnitude
                    if d < best and visible(part, origin) then
                        targetPart, targetPlayer, best = part, plr, d
                    end
                end
            end
        end
    end
end

local function aimStep()
    if not running then return end
    local cam = camera()
    if not cam then return end

    local r = aimRadius()
    ring.Size = UDim2.fromOffset(r * 2, r * 2)
    ring.Visible = C.aimCircle
    ringStroke.Color = targetPart and COLORS.Murderer or Color3.fromRGB(255, 200, 90)

    if C.aim then
        if os.clock() - lastAimScan > 0.03 then
            lastAimScan = os.clock()
            chooseTarget()
        end
        if targetPart and targetPart.Parent then
            local hasGun = equippedGun() ~= nil
            if (not C.aimOnlyGun) or hasGun then
                local pos = targetPart.Position
                local vel = targetPart.AssemblyLinearVelocity
                if vel.Magnitude > 160 then vel = Vector3.zero end
                local goalPos = pos + vel * (C.aimPredict / 1000)

                if (goalPos - cam.CFrame.Position).Magnitude > 0.01 then
                    local goal = CFrame.lookAt(cam.CFrame.Position, goalPos)
                    local alpha = math.clamp(C.aimSmooth / 100, 0.01, 1)
                    if alpha >= 1 then
                        cam.CFrame = goal
                    else
                        cam.CFrame = cam.CFrame:Lerp(goal, alpha)
                    end
                end

                if C.aimAutoShoot and hasGun then
                    local now = os.clock()
                    if now - lastShot >= 0.12 then
                        lastShot = now
                        if type(mouse1click) == "function" then
                            pcall(mouse1click)
                        else
                            pcall(function()
                                VirtualInputManager:SendMouseButtonEvent(0, 0, 0, true, game, 1)
                                VirtualInputManager:SendMouseButtonEvent(0, 0, 0, false, game, 1)
                            end)
                        end
                    end
                end
            end
        end
    else
        targetPart, targetPlayer = nil, nil
    end
end

RunService:BindToRenderStep("SincerityHub_MM2_Aim", Enum.RenderPriority.Camera.Value + 1, aimStep)

-- ============================================================
-- FULLBRIGHT
-- ============================================================
local brightnessOld, brightnessWriting = nil, false
local brightValues = {
    Brightness = 2.5, ClockTime = 14, GlobalShadows = false,
    Ambient = Color3.fromRGB(170, 170, 170), OutdoorAmbient = Color3.fromRGB(170, 170, 170),
}
local function applyBright()
    if not brightnessOld then return end
    brightnessWriting = true
    for key, value in pairs(brightValues) do Lighting[key] = value end
    brightnessWriting = false
end
local function setBright(enabled)
    if enabled and not brightnessOld then
        brightnessOld = {}
        for key in pairs(brightValues) do brightnessOld[key] = Lighting[key] end
        applyBright()
    elseif not enabled and brightnessOld then
        local restore = brightnessOld
        brightnessOld = nil
        for key, value in pairs(restore) do Lighting[key] = value end
    end
end
for key in pairs(brightValues) do
    connect(Lighting:GetPropertyChangedSignal(key), function()
        if C.fullbright and brightnessOld and not brightnessWriting then
            local current = Lighting[key]
            if current ~= brightValues[key] then brightnessOld[key] = current end
        end
    end)
end

-- ============================================================
-- CAMERA FOV
-- ============================================================
local fovCamera, originalFov
local function resetFov()
    if fovCamera and originalFov then pcall(function() fovCamera.FieldOfView = originalFov end) end
    fovCamera, originalFov = nil, nil
end
local function applyFov()
    if not C.fovOn then resetFov(); return end
    local cam = camera()
    if cam ~= fovCamera then
        resetFov()
        if cam then fovCamera, originalFov = cam, cam.FieldOfView end
    end
    if cam then cam.FieldOfView = C.fov end
end

-- ============================================================
-- AUTOFARM (coins / event tokens)
-- ============================================================
local farm = { items = {}, lastScan = 0, busy = false, collected = 0 }
local farmTries = setmetatable({}, { __mode = "k" })

local EVENT_WORDS = {
    "candy", "candies", "snowtoken", "snowtokens", "snow token",
    "snowflake", "snowflaketoken", "snowflake token",
    "gift", "present", "ornament", "bauble", "gingerbread",
}

local function pickupKind(obj)
    if not (obj:IsA("BasePart") or obj:IsA("Model")) then return nil end
    local n = obj.Name:lower()
    if n:find("coin", 1, true) then return "coin" end
    for _, w in ipairs(EVENT_WORDS) do
        if n:find(w, 1, true) then return "event" end
    end
    return nil
end

local function scanPickups()
    local out = {}
    for _, obj in ipairs(workspace:GetDescendants()) do
        if not running then break end
        local kind = pickupKind(obj)
        if kind then
            local part
            if obj:IsA("BasePart") then part = obj
            else part = obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart", true) end
            if part and part.Parent and part.Transparency < 1 then
                local s = part.Size
                if s.X <= 20 and s.Y <= 20 and s.Z <= 20 then
                    out[#out + 1] = { obj = obj, part = part, kind = kind }
                end
            end
        end
    end
    return out
end

local function wantsKind(kind)
    if kind == "coin" then return C.farmCoins end
    if kind == "event" then return C.farmEvent end
    return false
end

local function nearestPickup(anyKind)
    local hrp = getHRP()
    if not hrp then return nil end
    local best, bestDist = nil, math.huge
    for _, item in ipairs(farm.items) do
        local part = item.part
        if part and part.Parent and part.Transparency < 1 and (anyKind or wantsKind(item.kind)) then
            if (farmTries[part] or 0) < 3 then
                local d = (part.Position - hrp.Position).Magnitude
                if d < bestDist then best, bestDist = item, d end
            end
        end
    end
    return best
end

local function touchPart(part)
    local hrp = getHRP()
    if not hrp or not part or not part.Parent then return end
    if type(firetouchinterest) == "function" then
        pcall(firetouchinterest, hrp, part, 0)
        pcall(firetouchinterest, hrp, part, 1)
    end
end

local function collectPickup(item)
    local hrp = getHRP()
    local part = item.part
    if not hrp or not part or not part.Parent then return end
    local target = part.Position
    local mode = C.farmMode

    if mode == "Tween" then
        local dist = (target - hrp.Position).Magnitude
        local dur = math.clamp(dist / math.max(C.farmSpeed, 1), 0.05, 2.5)
        local tw = TweenService:Create(hrp, TweenInfo.new(dur, Enum.EasingStyle.Linear), {
            CFrame = CFrame.new(target + Vector3.new(0, 2.5, 0)),
        })
        tw:Play()
        tw.Completed:Wait()
    elseif mode == "Ghost (under map)" then
        hrp.CFrame = CFrame.new(target.X, target.Y - 25, target.Z)
        task.wait(0.05)
    else
        hrp.CFrame = CFrame.new(target + Vector3.new(0, 2.5, 0))
        task.wait(0.05)
    end

    touchPart(part)
    task.wait(C.farmDwell / 1000)
    farmTries[part] = (farmTries[part] or 0) + 1
    farm.collected = farm.collected + 1
end

local function farmTick()
    if not running then return end
    if not (C.farmCoins or C.farmEvent) then return end
    if farm.busy then return end
    local now = os.clock()
    if now - farm.lastScan > 0.4 then
        farm.lastScan = now
        farm.items = scanPickups()
    end
    local item = nearestPickup(false)
    if not item then return end
    farm.busy = true
    task.spawn(function()
        collectPickup(item)
        farm.busy = false
    end)
end

local function teleportNearest()
    local hrp = getHRP()
    if not hrp then notify("Character not found."); return end
    farm.items = scanPickups()
    local item = nearestPickup(true)
    if not item then notify("No pickups found."); return end
    hrp.CFrame = CFrame.new(item.part.Position + Vector3.new(0, 2.5, 0))
    touchPart(item.part)
    notify("Teleported to " .. item.obj.Name)
end

local function scanReport()
    local items = scanPickups()
    local counts, order = {}, {}
    for _, it in ipairs(items) do
        local key = it.obj.Name
        if not counts[key] then counts[key] = 0; order[#order + 1] = key end
        counts[key] = counts[key] + 1
    end
    local parts = {}
    for i = 1, math.min(#order, 12) do
        local k = order[i]
        parts[#parts + 1] = k .. " x" .. counts[k]
    end
    local summary = #parts > 0 and table.concat(parts, ", ") or "(none)"
    print("[Sincerity Hub] Pickups: " .. #items .. " | " .. summary)
    for _, it in ipairs(items) do
        print("  ", it.obj:GetFullName(), it.kind)
    end
    notify("Pickups: " .. #items .. " — " .. summary)
end

-- ============================================================
-- COIN FARM (logic from god6767's auto coin farm)
-- ============================================================
local cfEnabled = false
local cfLoaded = false
local cfBagIsFull = false
local cfWaitingForCoins = false
local cfActiveCoins = {}
local cfBlacklistedCoins = {}
local cfCurrentTarget = nil
local cfNoCoinsStartTime = nil
local cfHasCollectedThisLife = false
local cfLinearVelocity = nil
local cfVelocityAttachment = nil
local cfConnections = {}
local cfCharacterParts = {}
local cfTargetFinderThread = nil
local cfCharacterAddedConnection = nil
local cfCharacter = nil
local cfRootPart = nil
local cfHumanoid = nil
local cfGameplay = nil

local function cfConnect(signal, callback)
    local con = signal:Connect(callback)
    cfConnections[#cfConnections + 1] = con
    return con
end

local function cfUpdateCharacterParts()
    cfCharacterParts = {}
    if not cfCharacter then return end
    for _, part in ipairs(cfCharacter:GetChildren()) do
        if part:IsA("BasePart") then
            cfCharacterParts[#cfCharacterParts + 1] = part
        end
    end
end

local function cfRestoreCollision()
    for _, part in ipairs(cfCharacterParts) do
        if part and part.Parent then
            part.CanCollide = true
        end
    end
end

local function cfCleanupConnections()
    for _, con in ipairs(cfConnections) do
        pcall(function() con:Disconnect() end)
    end
    cfConnections = {}
end

local function cfStopMovement()
    if cfLinearVelocity then
        cfLinearVelocity.VectorVelocity = Vector3.zero
        cfLinearVelocity.Enabled = false
    end
    if cfRootPart then
        cfRootPart.AssemblyLinearVelocity = Vector3.zero
        cfRootPart.AssemblyAngularVelocity = Vector3.zero
    end
end

local function cfSetupVelocity()
    if not cfRootPart then return end
    cfVelocityAttachment = cfRootPart:FindFirstChild("FarmAttachment")
    if not cfVelocityAttachment then
        cfVelocityAttachment = Instance.new("Attachment")
        cfVelocityAttachment.Name = "FarmAttachment"
        cfVelocityAttachment.Parent = cfRootPart
    end
    cfLinearVelocity = cfRootPart:FindFirstChild("FarmLinearVelocity")
    if not cfLinearVelocity then
        cfLinearVelocity = Instance.new("LinearVelocity")
        cfLinearVelocity.Name = "FarmLinearVelocity"
        cfLinearVelocity.Attachment0 = cfVelocityAttachment
        cfLinearVelocity.VelocityConstraintMode = Enum.VelocityConstraintMode.Vector
        cfLinearVelocity.RelativeTo = Enum.ActuatorRelativeTo.World
        cfLinearVelocity.VectorVelocity = Vector3.zero
        cfLinearVelocity.Enabled = false
        cfLinearVelocity.ForceLimitMode = Enum.ForceLimitMode.PerAxis
        cfLinearVelocity.MaxAxesForce = Vector3.new(100000, 100000, 100000)
        cfLinearVelocity.Parent = cfRootPart
    end
end

local function cfRemoveVelocity()
    if cfLinearVelocity then cfLinearVelocity:Destroy(); cfLinearVelocity = nil end
    if cfVelocityAttachment then cfVelocityAttachment:Destroy(); cfVelocityAttachment = nil end
end

local function cfStartNoclip()
    cfUpdateCharacterParts()
    cfConnect(RunService.Stepped, function()
        if cfCharacter and cfEnabled and cfHumanoid and cfHumanoid.Health > 0 and not cfBagIsFull and not cfWaitingForCoins then
            for i = 1, #cfCharacterParts do
                local part = cfCharacterParts[i]
                if part and part.Parent and part.CanCollide then
                    part.CanCollide = false
                end
            end
        end
    end)
    if cfHumanoid then
        cfHumanoid:SetStateEnabled(Enum.HumanoidStateType.Climbing, false)
        cfHumanoid:SetStateEnabled(Enum.HumanoidStateType.FallingDown, false)
        cfHumanoid:SetStateEnabled(Enum.HumanoidStateType.Ragdoll, false)
        cfHumanoid:SetStateEnabled(Enum.HumanoidStateType.Physics, false)
    end
end

local function cfIsCoin(part)
    if not part:IsA("BasePart") or cfBlacklistedCoins[part] then return false end
    local name = part.Name:lower()
    return name:find("coin") or name:find("cash") or name:find("money") or name:find("collect")
end

local function cfCheckGuiBagFull()
    local playerGui = LP:FindFirstChild("PlayerGui")
    if not playerGui then return false end
    for _, gui in ipairs(playerGui:GetChildren()) do
        if gui:IsA("ScreenGui") and gui.Name ~= "AutoFarmUI" then
            local container = gui:FindFirstChild("Container", true)
            if container then
                for _, frame in ipairs(container:GetChildren()) do
                    if frame:IsA("Frame") and frame.Visible then
                        local fullIcon = frame:FindFirstChild("FullBagIcon", true)
                        local fullText = frame:FindFirstChild("Full", true)
                        if (fullIcon and fullIcon.Visible) or (fullText and fullText.Visible) then
                            return true
                        end
                    end
                end
            end
        end
    end
    return false
end

local function cfTrackCoin(part)
    if cfIsCoin(part) then
        cfActiveCoins[part] = true
    end
end

local function cfUntrackCoin(part)
    cfActiveCoins[part] = nil
    if cfCurrentTarget == part then
        cfCurrentTarget = nil
    end
end

local function cfTriggerBagFullReset()
    if cfBagIsFull then return end
    cfBagIsFull = true
    cfStopMovement()
    cfCleanupConnections()
    cfRestoreCollision()
    task.wait(0.2)
    if cfHumanoid and cfHumanoid.Health > 0 then
        cfHumanoid.Health = 0
    end
end

local function cfGetGameplay()
    if cfGameplay and cfGameplay.Parent then return cfGameplay end
    local remotes = ReplicatedStorage:WaitForChild("Remotes", 5)
    local gameplay = remotes and remotes:WaitForChild("Gameplay", 5)
    cfGameplay = gameplay
    return gameplay
end

local function cfInitCoinListeners()
    cfActiveCoins = {}
    for _, v in ipairs(workspace:GetDescendants()) do
        if cfIsCoin(v) then
            cfActiveCoins[v] = true
        end
    end
    cfConnect(workspace.DescendantAdded, cfTrackCoin)
    cfConnect(workspace.DescendantRemoving, cfUntrackCoin)

    local gameplayRemotes = cfGetGameplay()
    if gameplayRemotes then
        local coinsStartedRemote = gameplayRemotes:WaitForChild("CoinsStarted", 5)
        local coinCollectedRemote = gameplayRemotes:WaitForChild("CoinCollected", 5)

        if coinsStartedRemote then
            cfConnect(coinsStartedRemote.OnClientEvent, function()
                cfWaitingForCoins = true
                cfStopMovement()
                cfCurrentTarget = nil
                cfActiveCoins = {}
                cfBlacklistedCoins = {}
                cfNoCoinsStartTime = nil
                cfBagIsFull = false

                task.wait(1.5)

                for _, v in ipairs(workspace:GetDescendants()) do
                    if cfIsCoin(v) then
                        cfActiveCoins[v] = true
                    end
                end
                cfWaitingForCoins = false
            end)
        end

        if coinCollectedRemote then
            cfConnect(coinCollectedRemote.OnClientEvent, function(coinType, currentAmount, maxAmount)
                local current = tonumber(currentAmount)
                local max = tonumber(maxAmount)
                if current and max and current >= max then
                    cfTriggerBagFullReset()
                end
            end)
        end
    end
end

local function cfStartTargetFinder()
    if cfTargetFinderThread then task.cancel(cfTargetFinderThread) end
    cfTargetFinderThread = task.spawn(function()
        while cfLoaded do
            task.wait(0.1)
            if cfEnabled and not cfBagIsFull and cfCheckGuiBagFull() then
                cfTriggerBagFullReset()
            end
            if cfEnabled and not cfBagIsFull and not cfWaitingForCoins and cfRootPart then
                local rootPos = cfRootPart.Position
                local nearest = nil
                local nearestDist = C.coinMaxDist + 1
                for coin, _ in pairs(cfActiveCoins) do
                    if coin and coin.Parent and not cfBlacklistedCoins[coin] then
                        local dist = (coin.Position - rootPos).Magnitude
                        if dist < nearestDist then
                            nearestDist = dist
                            nearest = coin
                        end
                    else
                        cfActiveCoins[coin] = nil
                    end
                end
                if nearest and not nearest:FindFirstChild("CoinVisual") then
                    cfActiveCoins[nearest] = nil
                    nearest = nil
                end
                cfCurrentTarget = nearest
            end
        end
    end)
end

local function cfStartMovementEngine()
    cfCleanupConnections()
    cfSetupVelocity()
    cfInitCoinListeners()
    cfNoCoinsStartTime = nil
    if cfEnabled and not cfBagIsFull then cfStartNoclip() end

    cfConnect(RunService.Heartbeat, function()
        if not cfEnabled or cfBagIsFull or cfWaitingForCoins or not cfRootPart or not cfRootPart.Parent or not cfHumanoid or cfHumanoid.Health <= 0 then
            cfStopMovement()
            return
        end
        if cfCurrentTarget and cfCurrentTarget.Parent and not cfBlacklistedCoins[cfCurrentTarget] then
            cfNoCoinsStartTime = nil
            local targetPos = cfCurrentTarget.Position
            local rootPos = cfRootPart.Position
            local dist = (targetPos - rootPos).Magnitude
            if dist <= 1.2 then
                cfRootPart.CFrame = CFrame.new(targetPos)
                cfStopMovement()
                cfHasCollectedThisLife = true
                cfBlacklistedCoins[cfCurrentTarget] = true
                cfActiveCoins[cfCurrentTarget] = nil
                cfCurrentTarget = nil
            else
                if cfLinearVelocity then
                    cfLinearVelocity.Enabled = true
                    cfLinearVelocity.VectorVelocity = (targetPos - rootPos).Unit * C.coinSpeed
                end
            end
        else
            cfStopMovement()
            if cfHasCollectedThisLife then
                if not cfNoCoinsStartTime then
                    cfNoCoinsStartTime = os.clock()
                elseif os.clock() - cfNoCoinsStartTime >= C.coinResetDelay then
                    cfNoCoinsStartTime = nil
                    cfCleanupConnections()
                    cfHumanoid.Health = 0
                end
            else
                cfNoCoinsStartTime = nil
            end
        end
    end)
end

local function cfUnload()
    cfLoaded = false
    cfEnabled = false
    cfBagIsFull = false
    cfWaitingForCoins = false
    cfCleanupConnections()
    cfRestoreCollision()
    cfRemoveVelocity()
    if cfTargetFinderThread then
        pcall(task.cancel, cfTargetFinderThread)
        cfTargetFinderThread = nil
    end
    if cfCharacterAddedConnection then
        cfCharacterAddedConnection:Disconnect()
        cfCharacterAddedConnection = nil
    end
    cfActiveCoins = {}
    cfBlacklistedCoins = {}
    cfCurrentTarget = nil
end

local function cfLoad()
    if cfLoaded then cfUnload() end
    cfLoaded = true
    cfBagIsFull = false
    cfWaitingForCoins = false

    cfCharacter = LP.Character or LP.CharacterAdded:Wait()
    cfRootPart = cfCharacter:WaitForChild("HumanoidRootPart")
    cfHumanoid = cfCharacter:WaitForChild("Humanoid")

    cfBlacklistedCoins = {}
    cfNoCoinsStartTime = nil
    cfHasCollectedThisLife = false

    cfStartTargetFinder()
    cfStartMovementEngine()

    if cfCharacterAddedConnection then cfCharacterAddedConnection:Disconnect() end
    cfCharacterAddedConnection = LP.CharacterAdded:Connect(function(newChar)
        cfCleanupConnections()
        cfRemoveVelocity()

        cfCharacter = newChar
        cfRootPart = cfCharacter:WaitForChild("HumanoidRootPart")
        cfHumanoid = cfCharacter:WaitForChild("Humanoid")

        cfBlacklistedCoins = {}
        cfNoCoinsStartTime = nil
        cfHasCollectedThisLife = false
        cfBagIsFull = false
        cfWaitingForCoins = false

        task.wait(1.5)
        if cfLoaded and cfEnabled then
            cfStartMovementEngine()
        end
    end)
end

-- ===================== AUTO GUN =====================
local lastGunTry = 0

local function findGunDrop()
    for _, obj in ipairs(workspace:GetDescendants()) do
        if isDrop(obj) then return obj end
    end
    return nil
end

local function tryGrabGun(force)
    if not running then return end
    if not C.autoGun and not force then return end
    local now = os.clock()
    if now - lastGunTry < 0.8 then return end
    if equippedGun() and not force then return end
    local drop = findGunDrop()
    if not drop then
        if force then notify("No dropped gun.") end
        return
    end
    local hrp = getHRP()
    if not hrp then return end
    local part = drop:IsA("BasePart") and drop or drop:FindFirstChildWhichIsA("BasePart", true)
    if not part then return end
    lastGunTry = now
    hrp.CFrame = CFrame.new(part.Position + Vector3.new(0, 2.5, 0))
    if type(firetouchinterest) == "function" then
        pcall(firetouchinterest, hrp, part, 0)
        pcall(firetouchinterest, hrp, part, 1)
    end
    if force then notify("Tried to grab the gun.") end
end

-- ============================================================
-- STATUS LABELS
-- ============================================================
local rolesCard, aimCard, farmCard, cfStatusCard
local lastRoleText, lastAimStatus, lastFarmStatus, lastCfStatus = "", "", "", ""

local function refreshRoles()
    local m, sh = "unknown", "unknown"
    for _, plr in ipairs(Players:GetPlayers()) do
        if alive(plr) then
            local role = roleOf(plr)
            if role == "Murderer" then m = plr.DisplayName end
            if role == "Sheriff" or role == "Hero" then sh = plr.DisplayName end
        end
    end
    local text = "Murderer: " .. m .. " | Gun holder: " .. sh
    if text ~= lastRoleText then
        lastRoleText = text
        if rolesCard then pcall(function() rolesCard:Set(text) end) end
    end
end

local function refreshAimStatus()
    local s
    if not C.aim then
        s = "Aimbot: OFF"
    elseif C.aimOnlyGun and not equippedGun() then
        s = "Aimbot: ON — equip a gun"
    elseif targetPlayer then
        s = "Aimbot: ON — target: " .. targetPlayer.DisplayName
    else
        s = "Aimbot: ON — no Murderer in FOV"
    end
    if s ~= lastAimStatus then
        lastAimStatus = s
        if aimCard then pcall(function() aimCard:Set(s) end) end
    end
end

local function refreshFarmStatus()
    local s = string.format("Pickups: %d | Collected: %d | Mode: %s", #farm.items, farm.collected, C.farmMode)
    if s ~= lastFarmStatus then
        lastFarmStatus = s
        if farmCard then pcall(function() farmCard:Set(s) end) end
    end
end

local function refreshCfStatus()
    local s
    if not cfEnabled then
        s = "Coin farm: OFF"
    elseif cfBagIsFull then
        s = "Coin farm: bag full → resetting"
    elseif cfWaitingForCoins then
        s = "Coin farm: waiting for coins..."
    else
        local n = 0
        for coin in pairs(cfActiveCoins) do
            if coin and coin.Parent then n = n + 1 end
        end
        s = string.format("Coin farm: ON | coins: %d | target: %s", n, cfCurrentTarget and "yes" or "no")
    end
    if s ~= lastCfStatus then
        lastCfStatus = s
        if cfStatusCard then pcall(function() cfStatusCard:Set(s) end) end
    end
end

-- ============================================================
-- UI (Sincerity Hub)
-- ============================================================
local ESPTab = Window:CreateTab({ Name = "ESP", Icon = "eye", Order = 1, Description = "Role ESP · dropped gun" })
local AimTab = Window:CreateTab({ Name = "Aim", Icon = "aim", Order = 2, Description = "Camera aimbot" })
local FarmTab = Window:CreateTab({ Name = "Farm", Icon = "star", Order = 3, Description = "Coins & event tokens" })
local ExtrasTab = Window:CreateTab({ Name = "Extras", Icon = "gear", Order = 4, Description = "Visuals & utilities" })

-- ESP tab
local espSec = ESPTab:CreateSection({ Name = "Player ESP" })
espSec:CreateToggle({ Name = "Murderer ESP", Id = "esp_murderer", Default = C.espMurderer, Callback = function(v) C.espMurderer = v end })
espSec:CreateToggle({ Name = "Sheriff + Hero ESP", Id = "esp_sheriff", Default = C.espSheriff, Callback = function(v) C.espSheriff = v end })
espSec:CreateToggle({ Name = "Innocents ESP", Id = "esp_innocents", Default = C.espInnocents, Callback = function(v) C.espInnocents = v end })
espSec:CreateToggle({ Name = "Names + roles", Id = "esp_names", Default = C.espNames, Callback = function(v) C.espNames = v end })
espSec:CreateToggle({ Name = "Distance", Id = "esp_distance", Default = C.espDistance, Callback = function(v) C.espDistance = v end })
espSec:CreateToggle({ Name = "Tracers", Id = "esp_tracers", Default = C.espTracers, Callback = function(v) C.espTracers = v end })
espSec:CreateSlider({ Name = "ESP distance (studs)", Id = "esp_maxdist", Min = 200, Max = 3000, Default = C.espMaxDist, Callback = function(v) C.espMaxDist = v end })
espSec:CreateSlider({ Name = "Fill opacity (%)", Id = "esp_fill", Min = 10, Max = 90, Default = C.espFill, Callback = function(v) C.espFill = v end })

local gunSec = ESPTab:CreateSection({ Name = "Dropped gun" })
gunSec:CreateToggle({ Name = "Dropped gun ESP", Id = "esp_gun", Default = C.espGun, Callback = function(v) C.espGun = v end })
gunSec:CreateToggle({ Name = "Gun drop alerts", Id = "esp_alerts", Default = C.alerts, Callback = function(v) C.alerts = v end })

local colorSec = ESPTab:CreateSection({ Name = "Colors" })
colorSec:CreateColorPicker({ Name = "Murderer color", Id = "col_murderer", Default = "#FF3C4C", Callback = function(hex) COLORS.Murderer = hexColor(hex) end })
colorSec:CreateColorPicker({ Name = "Sheriff color", Id = "col_sheriff", Default = "#428BFF", Callback = function(hex) COLORS.Sheriff = hexColor(hex); COLORS.Hero = COLORS.Sheriff end })
colorSec:CreateColorPicker({ Name = "Innocent color", Id = "col_innocent", Default = "#FFD646", Callback = function(hex) COLORS.Innocent = hexColor(hex); COLORS.Unknown = COLORS.Innocent end })
colorSec:CreateColorPicker({ Name = "Gun color", Id = "col_gun", Default = "#7EE9FF", Callback = function(hex) COLORS.Gun = hexColor(hex) end })

local roleSec = ESPTab:CreateSection({ Name = "Roles" })
rolesCard = roleSec:CreateParagraph({ Name = "Roles", Text = "Murderer: unknown | Gun holder: unknown" })

-- Aim tab
local aimSec = AimTab:CreateSection({ Name = "Aimbot (camera lock)" })
local aimToggle
aimToggle = aimSec:CreateToggle({
    Name = "Aimbot",
    Id = "aim_enabled",
    Default = C.aim,
    Callback = function(v)
        C.aim = v
        if not v then targetPart, targetPlayer = nil, nil end
    end,
})
aimSec:CreateSlider({ Name = "Aim FOV (px)", Id = "aim_fov", Min = 30, Max = 500, Default = C.aimFov, Callback = function(v) C.aimFov = v end })
aimSec:CreateSlider({ Name = "Aim speed (%)", Id = "aim_smooth", Min = 5, Max = 100, Default = C.aimSmooth, Callback = function(v) C.aimSmooth = v end })
aimSec:CreateSlider({ Name = "Prediction (ms)", Id = "aim_predict", Min = 0, Max = 150, Default = C.aimPredict, Callback = function(v) C.aimPredict = v end })
aimSec:CreateToggle({ Name = "Visible check", Id = "aim_visible", Default = C.aimVisible, Callback = function(v) C.aimVisible = v end })
aimSec:CreateDropdown({ Name = "Target part", Id = "aim_part", Options = { "Head", "UpperTorso", "HumanoidRootPart" }, Default = C.aimPart, Callback = function(v) C.aimPart = v end })
aimSec:CreateToggle({ Name = "Only with gun equipped", Id = "aim_onlygun", Default = C.aimOnlyGun, Callback = function(v) C.aimOnlyGun = v end })
aimSec:CreateToggle({ Name = "Auto shoot when locked", Id = "aim_autoshoot", Default = C.aimAutoShoot, Callback = function(v) C.aimAutoShoot = v end })
aimSec:CreateToggle({ Name = "Show FOV circle", Id = "aim_circle", Default = C.aimCircle, Callback = function(v) C.aimCircle = v end })
aimSec:CreateKeybind({
    Name = "Aimbot toggle key",
    Id = "aim_key",
    Default = "F",
    Callback = function()
        if aimToggle then
            aimToggle:Set(not aimToggle:Get())
        end
    end,
})
aimSec:CreateButton({ Name = "Turn aimbot OFF", Callback = function() if aimToggle then aimToggle:Set(false) end end })

local aimStatusSec = AimTab:CreateSection({ Name = "Status" })
aimCard = aimStatusSec:CreateParagraph({ Name = "Aim status", Text = "Aimbot: OFF" })

-- Farm tab
local farmSec = FarmTab:CreateSection({ Name = "AutoFarm — Coins & Event" })
farmSec:CreateToggle({ Name = "Auto farm coins", Id = "farm_coins", Default = C.farmCoins, Callback = function(v) C.farmCoins = v end })
farmSec:CreateToggle({ Name = "Auto farm event tokens (Snow Tokens / Candies)", Id = "farm_event", Default = C.farmEvent, Callback = function(v) C.farmEvent = v end })
farmSec:CreateDropdown({ Name = "Farm mode", Id = "farm_mode", Options = { "Teleport", "Tween", "Ghost (under map)" }, Default = C.farmMode, Callback = function(v) C.farmMode = v end })
farmSec:CreateSlider({ Name = "Tween speed (studs/s)", Id = "farm_speed", Min = 20, Max = 250, Default = C.farmSpeed, Callback = function(v) C.farmSpeed = v end })
farmSec:CreateSlider({ Name = "Delay after pickup (ms)", Id = "farm_dwell", Min = 50, Max = 1000, Default = C.farmDwell, Callback = function(v) C.farmDwell = v end })
farmSec:CreateButton({ Name = "Teleport to nearest pickup", Callback = teleportNearest })
farmSec:CreateButton({ Name = "Scan pickups (print names)", Callback = scanReport })
farmSec:CreateButton({ Name = "Under the map", Callback = function()
    local hrp = getHRP()
    if hrp then hrp.CFrame = hrp.CFrame - Vector3.new(0, 40, 0) end
end })
farmSec:CreateButton({ Name = "Back up", Callback = function()
    local hrp = getHRP()
    if hrp then hrp.CFrame = hrp.CFrame + Vector3.new(0, 45, 0) end
end })

local farmStatusSec = FarmTab:CreateSection({ Name = "Status" })
farmCard = farmStatusSec:CreateParagraph({ Name = "Farm status", Text = "Pickups: 0 | Collected: 0" })

local coinFarmSec = FarmTab:CreateSection({ Name = "Coin Farm (auto coins)" })
coinFarmSec:CreateToggle({ Name = "Coin Farm (auto)", Id = "farm_coin_farm", Default = C.coinFarm, Callback = function(v)
    C.coinFarm = v
    cfEnabled = v
    if v then
        cfLoad()
    else
        cfUnload()
    end
end })
coinFarmSec:CreateSlider({ Name = "Coin farm speed (studs/s)", Id = "farm_coin_speed", Min = 5, Max = 60, Default = C.coinSpeed, Callback = function(v) C.coinSpeed = v end })
coinFarmSec:CreateSlider({ Name = "Coin farm distance (studs)", Id = "farm_coin_dist", Min = 50, Max = 3000, Default = C.coinMaxDist, Callback = function(v) C.coinMaxDist = v end })
coinFarmSec:CreateSlider({ Name = "Reset delay (s)", Id = "farm_coin_reset", Min = 1, Max = 15, Default = C.coinResetDelay, Callback = function(v) C.coinResetDelay = v end })
cfStatusCard = coinFarmSec:CreateParagraph({ Name = "Coin farm status", Text = "Coin farm: OFF" })

local gunFarmSec = FarmTab:CreateSection({ Name = "Auto gun" })
gunFarmSec:CreateToggle({ Name = "Auto grab dropped gun", Id = "farm_autogun", Default = C.autoGun, Callback = function(v) C.autoGun = v end })
gunFarmSec:CreateButton({ Name = "Grab dropped gun now", Callback = function() tryGrabGun(true) end })

-- Extras tab
local exSec = ExtrasTab:CreateSection({ Name = "Visuals" })
exSec:CreateToggle({ Name = "Fullbright", Id = "ex_fullbright", Default = C.fullbright, Callback = function(v)
    C.fullbright = v
    setBright(v)
end })
exSec:CreateToggle({ Name = "FOV override", Id = "ex_fovOn", Default = C.fovOn, Callback = function(v)
    C.fovOn = v
    if not v then resetFov() end
    applyFov()
end })
exSec:CreateSlider({ Name = "Camera FOV", Id = "ex_fov", Min = 50, Max = 120, Default = C.fov, Callback = function(v) C.fov = v; applyFov() end })

local utilSec = ExtrasTab:CreateSection({ Name = "Utility" })
utilSec:CreateToggle({ Name = "Anti-AFK", Id = "ex_antiafk", Default = C.antiAfk, Callback = function(v) C.antiAfk = v end })
utilSec:CreateButton({ Name = "Refresh ESP", Callback = function()
    updatePlayers(); updateDrops(); refreshRoles(); notify("ESP refreshed.")
end })
utilSec:CreateButton({ Name = "Unload script", Callback = function() stop() end })

local aboutSec = ExtrasTab:CreateSection({ Name = "About" })
aboutSec:CreateParagraph({ Name = "Sincerity Hub", Text = "Sincerity Hub UI · ESP · Aimbot · AutoFarm" })
aboutSec:CreateParagraph({ Name = "Tip", Text = "Aimbot locks onto the Murderer only. Farm: enable coins / event tokens, pick a mode — Teleport, Tween or Ghost (under map)." })

-- ============================================================
-- CONNECTIONS & LOOPS
-- ============================================================
connect(Players.PlayerRemoving, removePlayer)
connect(workspace.DescendantAdded, function(obj)
    if isDrop(obj) then addDrop(obj) end
end)
connect(ReplicatedStorage.DescendantAdded, function(obj)
    if obj.Name == "GetPlayerData" and obj:IsA("RemoteFunction") then roleRemote = obj end
end)
roleRemote = ReplicatedStorage:FindFirstChild("GetPlayerData", true)
if roleRemote and not roleRemote:IsA("RemoteFunction") then roleRemote = nil end

for _, obj in ipairs(workspace:GetDescendants()) do
    if isDrop(obj) then addDrop(obj) end
end

connect(LP.Idled, function()
    if C.antiAfk and running then
        pcall(function()
            VirtualUser:CaptureController()
            VirtualUser:ClickButton2(Vector2.new())
        end)
    end
end)

task.spawn(function()
    while running do
        if roleRemote and roleRemote.Parent then
            local success, data = pcall(function() return roleRemote:InvokeServer() end)
            if running and success and type(data) == "table" then
                roleData, roleStamp = data, os.clock()
            end
        end
        task.wait(1.5)
    end
end)

local elapsed = 0
connect(RunService.Heartbeat, function(dt)
    if not running then return end
    elapsed = elapsed + dt
    if elapsed < 0.15 then return end
    elapsed = 0
    local ok, err = pcall(function()
        updatePlayers()
        updateDrops()
        refreshRoles()
        refreshAimStatus()
        refreshFarmStatus()
        refreshCfStatus()
        if C.fullbright then applyBright() end
        if C.autoGun then tryGrabGun(false) end
        if C.farmCoins or C.farmEvent then farmTick() end
    end)
    if not ok then warn("[Sincerity Hub] " .. tostring(err)) end
end)

stop = function()
    if not running then return end
    running = false
    pcall(cfUnload)
    C.aim = false
    C.fullbright = false
    C.fovOn = false
    pcall(function() RunService:UnbindFromRenderStep("SincerityHub_MM2_Aim") end)
    for _, con in ipairs(connections) do pcall(function() con:Disconnect() end) end
    connections = {}
    setBright(false)
    resetFov()
    for plr in pairs(tracked) do removePlayer(plr) end
    for obj in pairs(drops) do removeDrop(obj) end
    destroy(visualFolder)
    destroy(hud)
    pcall(function() Window:Destroy() end)
    if env[SESSION] and env[SESSION].Stop == stop then env[SESSION] = nil end
end
env[SESSION] = { Stop = stop }

ESPTab:Select()
Window:Notify({ Title = "Sincerity Hub", Content = "Loaded · Sincerity Hub UI", Duration = 4 })
