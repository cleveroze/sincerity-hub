--- ============================================================
---  Sincerity Hub | RoChess!
---  Discord server: https://zCgffKbYah
--- ============================================================

--[[
    Sincerity Hub | RoChess! (place 130878180532794)
    Engine: RoChess-AI (mahirushinna)  -- loaded once, hidden, used for position/engine/playMove
    UI: Sincerity Hub
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local TeleportService = game:GetService("TeleportService")
local HttpService = game:GetService("HttpService")
local StarterGui = game:GetService("StarterGui")
local TextChatService = game:GetService("TextChatService")

local LP = Players.LocalPlayer
local PlayerGui = LP:WaitForChild("PlayerGui")

local env = (type(getgenv) == "function" and getgenv()) or _G
local SESSION = "__SincerityHub_RoChess_Session_v1"
if env[SESSION] and type(env[SESSION].Stop) == "function" then
    pcall(env[SESSION].Stop)
end

-- Sincerity's source has unicode glyphs (e.g. the dropdown arrow) that show up as boxes
-- on Windows. Replace them with ASCII before compiling the library.
local sinceritySource = game:HttpGet("https://raw.githubusercontent.com/feath3red/Sincerity-Hub/refs/heads/main/Sincerity.luau")
do
    local glyphs = {
        { "\226\150\190", "v" },
        { "\226\150\182", ">" },
        { "\226\128\162\226\128\162\226\128\162", "..." },
        { "\226\128\162", "-" },
        { "\226\128\148", "-" },
        { "\226\128\166", "..." },
        { "\226\128\147", "-" },
        { "\195\151", "x" },
        { "\226\136\146", "-" },
        { "\226\128\186", ">" },
        { "\226\154\148", "X" },
        { "\226\140\130", "H" },
        { "\226\152\134", "*" },
        { "\226\154\153", "G" },
        { "\226\152\190", "M" },
        { "\226\151\137", "E" },
        { "\226\138\153", "A" },
        { "\226\151\142", "U" },
    }
    for _, g in ipairs(glyphs) do
        sinceritySource = sinceritySource:gsub(g[1], g[2])
    end
    sinceritySource = sinceritySource:gsub("[\128-\255]", "?")
end
local Sincerity = assert(loadstring(sinceritySource))()

-- ============================================================
-- STATE
-- ============================================================
local C = {
    showBest = false,
    movesShown = 1,
    arrowStyle = "Curved Arrow",
    arrowColour = "Yellow",
    thinkTime = 20,            -- tenths (2.0 s default - deeper root search)
    winBar = false,
    threats = false,

    autoFarm = false,
    opponents = "Real players",
    timeControl = "3+2",
    botPick = "Random",
    legit = 50,

    autoGG = false,
    autoRematch = false,
    autoClaim = false,
    streamer = false,
    hotkeyHud = true,
}

local running = true
local connections = {}
local stop

local Window = Sincerity:CreateWindow({
    Title = "Sincerity Hub | RoChess",
    Id = "SincerityHub_RoChess",
    Theme = "Noir",
    OnClose = function()
        if stop then stop() end
    end,
})

local function connect(signal, callback)
    local c = signal:Connect(callback)
    connections[#connections + 1] = c
    return c
end

local function notify(text, title)
    if not running then return end
    pcall(function() Window:Notify({ Title = title or "Sincerity Hub | RoChess", Content = tostring(text), Duration = 4 }) end)
end

local function destroy(o)
    if o then pcall(function() o:Destroy() end) end
end

-- ============================================================
-- RoChess-AI engine (hidden dependency)
-- ============================================================
local AI, E
local aiError
do
    if _G.RoChessAIStop then pcall(_G.RoChessAIStop) end
    local ok, err = pcall(function()
        local src = game:HttpGet("https://raw.githubusercontent.com/mahirushinna/RoChess-AI/master/RoChess.lua")
        local fn = loadstring(src)
        if not fn then error("loadstring failed") end
        fn()
    end)
    AI = _G.RoChessAI
    E = AI and AI.Engine
    if ok and AI then
        pcall(function()
            AI.Config.Hint = false
            AI.Config.Arrow = false
            AI.Config.Predict = false
            AI.Config.AutoPlay = false
            AI.Config.ToggleKey = Enum.KeyCode.Unknown
            AI.State.gen = (AI.State.gen or 0) + 1
            AI.State.thinking = false
        end)
        local g = PlayerGui:FindFirstChild("RoChessAI")
        if g then g.Enabled = false end
    else
        aiError = tostring(err)
    end
end

-- ============================================================
-- GAME MODULES / HELPERS
-- ============================================================
local Chess = ReplicatedStorage:FindFirstChild("Chess")
local ChessClient = ReplicatedStorage:FindFirstChild("ChessClient")
local App
local function refreshApp()
    if App then return App end
    if not ChessClient then return nil end
    local m = ChessClient:FindFirstChild("App")
    if m then
        local ok, t = pcall(require, m)
        if ok and type(t) == "table" then App = t end
    end
    return App
end
refreshApp()

local function sideOfMe()
    local a = App or refreshApp()
    local s = a and a.session
    if s and type(s.myColor) == "number" then
        if s.myColor == 1 then return E.WHITE end
        if s.myColor == -1 then return E.BLACK end
    end
    if AI and AI.State and AI.State.mySideKnown and AI.State.side then return AI.State.side end
    return nil
end

local function myTurn()
    local a = App or refreshApp()
    local s = a and a.session
    if s then
        local ok, t = pcall(function() return s:isMyTurn() end)
        if ok and type(t) == "boolean" then return t end
    end
    local pos = AI and AI.State and AI.State.pos
    local me = sideOfMe()
    return pos ~= nil and me ~= nil and pos.side == me
end

local function posKey(pos)
    if not pos then return nil end
    local ok, f = pcall(function() return E.Pos.toFEN(pos) end)
    if ok and f then return f end
    return tostring(pos.hash)
end

local function pcallField(obj, key, ...)
    if type(obj) ~= "table" or type(obj[key]) ~= "function" then return false end
    return pcall(obj[key], obj, ...)
end

-- BuildId-encoded remotes (same scheme the game uses for 'request')
local Net = {}
local function bindNet()
    if Net.Action and Net.Action.Parent then return true end
    if not Chess then return false end
    local id = Chess:GetAttribute("BuildId")
    if type(id) ~= "string" then return false end
    local p = string.split(id, ":")
    local folder = Chess:FindFirstChild(p[1] or "")
    if not folder then return false end
    Net.Action = folder:FindFirstChild(p[2] or "")
    Net.Event = folder:FindFirstChild(p[3] or "")
    Net.Request = folder:FindFirstChild(p[4] or "")
    return Net.Action ~= nil
end
bindNet()

local function sendNet(t)
    if type(t) ~= "table" or t.type == "admin" then return end
    local a = App or refreshApp()
    if a and type(a.send) == "function" then pcall(a.send, t) return end
    if bindNet() and Net.Action then pcall(Net.Action.FireServer, Net.Action, t) end
end

local function requestNet(t)
    if type(t) ~= "table" or t.type == "admin" then return nil end
    local a = App or refreshApp()
    if a and type(a.request) == "function" then
        local ok, r = pcall(a.request, t)
        return ok and r or nil
    end
    if bindNet() and Net.Request then
        local ok, r = pcall(Net.Request.InvokeServer, Net.Request, t)
        return ok and r or nil
    end
    return nil
end

-- ============================================================
-- BOARD SQUARES + OVERLAY
-- ============================================================
local COLORS = {
    White = Color3.fromRGB(245, 247, 255),
    Blue = Color3.fromRGB(91, 155, 255),
    Green = Color3.fromRGB(124, 227, 139),
    Yellow = Color3.fromRGB(255, 206, 96),
    Orange = Color3.fromRGB(255, 159, 67),
    Red = Color3.fromRGB(255, 107, 107),
}

local overlay = Instance.new("ScreenGui")
overlay.Name = "SincerityHub_RoC_Overlay"
overlay.ResetOnSpawn = false
overlay.IgnoreGuiInset = true
overlay.DisplayOrder = 60
overlay.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
overlay.Parent = PlayerGui

local arrowLayer = Instance.new("Frame")
arrowLayer.Name = "Arrows"
arrowLayer.BackgroundTransparency = 1
arrowLayer.Size = UDim2.fromScale(1, 1)
arrowLayer.Position = UDim2.fromOffset(0, 0)
arrowLayer.ZIndex = 15
arrowLayer.Parent = overlay

local threatLayer = Instance.new("Frame")
threatLayer.Name = "Threats"
threatLayer.BackgroundTransparency = 1
threatLayer.Size = UDim2.fromScale(1, 1)
threatLayer.ZIndex = 14
threatLayer.Parent = overlay

local squares, boardFrame

local function squareNumber(name)
    local s = name:match("^[Ss](%d%d?)$")
    if s then
        local i = tonumber(s)
        if i and i >= 1 and i <= 64 then return i end
        return nil
    end
    local f, r = name:match("^([a-h])([1-8])$")
    if f and r then return (tonumber(r) - 1) * 8 + (f:byte() - 96) end
    return nil
end

local function findBoard()
    local counts = {}
    local first
    for _, d in ipairs(PlayerGui:GetDescendants()) do
        if d:IsA("GuiObject") and squareNumber(d.Name) then
            if not first then first = d end
            local a = d.Parent
            local steps = 0
            while a and a ~= PlayerGui and steps < 12 do
                counts[a] = (counts[a] or 0) + 1
                a = a.Parent
                steps = steps + 1
            end
        end
    end
    if not first then return nil end
    local a = first.Parent
    local steps = 0
    while a and a ~= PlayerGui and steps < 12 do
        if (counts[a] or 0) >= 40 then return a end
        a = a.Parent
        steps = steps + 1
    end
    return nil
end

local function rebuildSquares()
    if not boardFrame or not boardFrame.Parent then
        boardFrame = findBoard()
    end
    if not boardFrame then squares = nil; return false end

    local list = {}
    for _, c in ipairs(boardFrame:GetDescendants()) do
        if c:IsA("GuiObject") and squareNumber(c.Name) then
            local sz = c.AbsoluteSize
            if sz.X > 4 and sz.Y > 4 then list[#list + 1] = c end
        end
    end
    if #list < 64 then squares = nil; return false end

    table.sort(list, function(a, b)
        local ay, by = a.AbsolutePosition.Y, b.AbsolutePosition.Y
        if math.abs(ay - by) > 3 then return ay < by end
        return a.AbsolutePosition.X < b.AbsolutePosition.X
    end)

    local whiteBottom = true
    local ab = App or refreshApp()
    local boardObj = ab and ab.board
    if boardObj and boardObj.flipped ~= nil then
        whiteBottom = (boardObj.flipped ~= true)
    else
        local me = sideOfMe()
        if me == E.BLACK then whiteBottom = false end
    end

    local out = {}
    for i = 1, 64 do
        local f = list[i]
        local row = math.floor((i - 1) / 8)
        local col = (i - 1) % 8
        local g
        if whiteBottom then g = (7 - row) * 8 + col + 1 else g = row * 8 + (7 - col) + 1 end
        local pos, sz = f.AbsolutePosition, f.AbsoluteSize
        out[g] = { frame = f, centre = pos + sz / 2, size = math.min(sz.X, sz.Y) }
    end
    squares = out
    return true
end

local function clearLayer(layer)
    for _, c in ipairs(layer:GetChildren()) do c:Destroy() end
end

local function makeCorner(obj, radius)
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, radius)
    c.Parent = obj
    return c
end

local function addStroke(obj, colour, thickness, transparency)
    local s = Instance.new("UIStroke")
    s.Color = colour
    s.Thickness = thickness or 2
    s.Transparency = transparency or 0
    s.Parent = obj
    return s
end

-- number badge for top-3 moves
local function addBadge(centre, num, colour, offset)
    local b = Instance.new("TextLabel")
    b.Name = "BestMoveBadge"
    b.AnchorPoint = Vector2.new(0.5, 0.5)
    b.Position = UDim2.fromOffset(centre.X + (offset or 0), centre.Y)
    b.Size = UDim2.fromOffset(18, 18)
    b.BackgroundColor3 = colour
    b.TextColor3 = Color3.fromRGB(8, 12, 18)
    b.Text = tostring(num)
    b.Font = Enum.Font.GothamBold
    b.TextSize = 12
    b.ZIndex = 30
    b.TextScaled = false
    b.Parent = arrowLayer
    makeCorner(b, 9)
    return b
end

local function drawArrowShape(mv, colour, weight, num)
    if not E or not squares then return end
    local a, b = E.mvFrom(mv), E.mvTo(mv)
    if not a or not b then return end
    local g1 = math.floor(a / 16) * 8 + (a % 16) + 1
    local g2 = math.floor(b / 16) * 8 + (b % 16) + 1
    local s1, s2 = squares[g1], squares[g2]
    if not s1 or not s2 then return end

    local origin = arrowLayer.AbsolutePosition
    local c1, c2 = s1.centre - origin, s2.centre - origin
    local size = s1.size
    local thick = math.max(4, size * 0.085 * weight)
    local d = c2 - c1
    local len = d.Magnitude
    if len < 2 then return end

    local ring1 = Instance.new("Frame")
    ring1.Name = "From"
    ring1.BackgroundTransparency = 1
    ring1.AnchorPoint = Vector2.new(0.5, 0.5)
    ring1.Position = UDim2.fromOffset(c1.X, c1.Y)
    ring1.Size = UDim2.fromOffset(size * 0.92, size * 0.92)
    ring1.ZIndex = 16
    ring1.Parent = arrowLayer
    makeCorner(ring1, size * 0.46)
    addStroke(ring1, colour, weight >= 1 and 3 or 2, 0.15)

    local shaft = Instance.new("Frame")
    shaft.Name = "Shaft"
    shaft.BackgroundColor3 = colour
    shaft.BackgroundTransparency = weight >= 1 and 0.3 or 0.5
    shaft.BorderSizePixel = 0
    shaft.AnchorPoint = Vector2.new(0, 0.5)
    shaft.Position = UDim2.fromOffset(c1.X, c1.Y)
    shaft.Size = UDim2.fromOffset(math.max(2, len - size * 0.40), thick)
    shaft.Rotation = math.deg(math.atan2(d.Y, d.X))
    shaft.ZIndex = 17
    shaft.Parent = arrowLayer
    makeCorner(shaft, thick / 2)

    local head = Instance.new("Frame")
    head.Name = "Head"
    head.BackgroundColor3 = colour
    head.BackgroundTransparency = weight >= 1 and 0.3 or 0.5
    head.BorderSizePixel = 0
    head.AnchorPoint = Vector2.new(0.5, 0.5)
    head.Position = UDim2.fromOffset(c2.X, c2.Y)
    head.Size = UDim2.fromOffset(thick * 2.4, thick * 2.4)
    head.Rotation = 45
    head.ZIndex = 18
    head.Parent = arrowLayer
    makeCorner(head, thick * 0.5)

    local ring2 = Instance.new("Frame")
    ring2.Name = "To"
    ring2.BackgroundTransparency = 1
    ring2.AnchorPoint = Vector2.new(0.5, 0.5)
    ring2.Position = UDim2.fromOffset(c2.X, c2.Y)
    local rs = size * (weight >= 1 and 0.98 or 0.8)
    ring2.Size = UDim2.fromOffset(rs, rs)
    ring2.ZIndex = 19
    ring2.Parent = arrowLayer
    makeCorner(ring2, rs / 2)
    addStroke(ring2, weight >= 1 and Color3.fromRGB(255, 208, 74) or colour, weight >= 1 and 3 or 2, 0.12)

    addBadge(Vector2.new(c1.X - size * 0.30 + (num - 1) * size * 0.24, c1.Y - size * 0.30), num, colour, 0)
end

local function drawBrackets(sq, colour, weight)
    if not sq then return end
    local origin = arrowLayer.AbsolutePosition
    local p = sq.frame.AbsolutePosition - origin
    local sz = sq.size
    local thick = math.max(2, sz * 0.035 * weight)
    local len = sz * 0.28
    local tr = weight >= 1 and 0 or (weight > 0.6 and 0.25 or 0.45)

    local function bar(x, y, w, h)
        local f = Instance.new("Frame")
        f.BackgroundColor3 = colour
        f.BackgroundTransparency = tr
        f.BorderSizePixel = 0
        f.Position = UDim2.fromOffset(x, y)
        f.Size = UDim2.fromOffset(w, h)
        f.ZIndex = 17
        f.Parent = arrowLayer
        return f
    end
    -- top-left
    bar(p.X, p.Y, len, thick); bar(p.X, p.Y, thick, len)
    -- top-right
    bar(p.X + sz - len, p.Y, len, thick); bar(p.X + sz - thick, p.Y, thick, len)
    -- bottom-left
    bar(p.X, p.Y + sz - thick, len, thick); bar(p.X, p.Y + sz - len, thick, len)
    -- bottom-right
    bar(p.X + sz - len, p.Y + sz - thick, len, thick); bar(p.X + sz - thick, p.Y + sz - len, thick, len)
end

-- ============================================================
-- ANALYSIS / VISUALS
-- ============================================================
local analysis
local analysisKey
local analysisBusy = false

local function winPercent(cp)
    cp = math.max(-2000, math.min(2000, tonumber(cp) or 0))
    local p = 50 + 50 * (2 / (1 + math.exp(-0.00368208 * cp)) - 1)
    return math.floor(math.max(0, math.min(100, p)) + 0.5)
end

local function computeThreats(pos)
    local out = {}
    local me = sideOfMe()
    if not me then return out end
    local opp = (me == E.WHITE) and E.BLACK or E.WHITE
    for rank = 0, 7 do
        for file = 0, 7 do
            local sq = rank * 16 + file
            local ch = E.pieceChar(pos, sq)
            if ch ~= "" then
                local whitePiece = string.find(ch, "%u") ~= nil
                if (whitePiece and me == E.WHITE) or ((not whitePiece) and me == E.BLACK) then
                    local ok, attacked = pcall(E.isAttacked, pos, sq, opp)
                    if ok and attacked then
                        out[#out + 1] = math.floor(sq / 16) * 8 + (sq % 16) + 1
                    end
                end
            end
        end
    end
    return out
end

local function analysePosition(pos, key)
    if not E then return nil end
    local legal = E.legalMoves(pos)
    if not legal or #legal == 0 then return nil end

    -- The engine's own root search: full iterative deepening + TT on the real position.
    -- (Doing one tiny separate search per legal move gave depth-0 / -INF results and
    --  sorted random "best" moves. This is the proper single best move.)
    local budget = math.max(0.25, C.thinkTime / 10)
    local best, score, depth = E.search(pos, { depth = 14, time = budget })
    if type(best) ~= "number" or best == 0 or type(depth) ~= "number" or depth < 1 then
        best, score, depth = E.search(pos, { depth = 14, time = math.max(0.8, budget * 2) })
    end
    if type(best) ~= "number" or best == 0 or (type(depth) == "number" and depth < 1) then
        return nil
    end
    if type(score) ~= "number" then score = 0 end
    if type(depth) ~= "number" then depth = 0 end
    local res = { { mv = best, score = score, depth = depth } }

    -- Cheap alternatives for Legit Level (so auto farm sometimes picks the 2nd/3rd move).
    local alts = {}
    if C.autoFarm and C.legit > 0 and #legal > 1 then
        for _, mv in ipairs(legal) do
            if mv ~= best then
                local probe = E.Pos.copy(pos)
                E.makeMove(probe, mv)
                local ok, ev = pcall(E.evalSide, probe)
                if ok and type(ev) == "number" then
                    alts[#alts + 1] = { mv = mv, score = -ev }
                end
            end
        end
        table.sort(alts, function(a, b) return a.score > b.score end)
        while #alts > 2 do table.remove(alts) end
    end

    local me = sideOfMe()
    local threats = {}
    if C.threats then threats = computeThreats(pos) end

    return {
        key = key,
        moves = res,
        alts = alts,
        score = score,
        depth = depth,
        side = pos.side,
        me = me,
        threats = threats,
    }
end

local winRoot, winPctLabel, winFill
do
    winRoot = Instance.new("Frame")
    winRoot.Name = "WinBar"
    winRoot.Size = UDim2.fromOffset(46, 170)
    winRoot.BackgroundColor3 = Color3.fromRGB(12, 14, 19)
    winRoot.BackgroundTransparency = 0.05
    winRoot.BorderSizePixel = 0
    winRoot.Visible = false
    winRoot.ZIndex = 25
    winRoot.Parent = overlay
    makeCorner(winRoot, 9)
    addStroke(winRoot, Color3.fromRGB(59, 68, 84), 1, 0.15)

    local wt = Instance.new("TextLabel")
    wt.BackgroundTransparency = 1
    wt.Position = UDim2.fromOffset(0, 7)
    wt.Size = UDim2.new(1, 0, 0, 14)
    wt.Font = Enum.Font.GothamBold
    wt.TextSize = 10
    wt.TextColor3 = Color3.fromRGB(152, 164, 183)
    wt.Text = "WIN"
    wt.Parent = winRoot

    winPctLabel = Instance.new("TextLabel")
    winPctLabel.BackgroundTransparency = 1
    winPctLabel.Position = UDim2.fromOffset(0, 22)
    winPctLabel.Size = UDim2.new(1, 0, 0, 20)
    winPctLabel.Font = Enum.Font.GothamBold
    winPctLabel.TextSize = 16
    winPctLabel.TextColor3 = Color3.fromRGB(231, 236, 243)
    winPctLabel.Text = "50%"
    winPctLabel.Parent = winRoot

    local track = Instance.new("Frame")
    track.BackgroundColor3 = Color3.fromRGB(30, 36, 46)
    track.BorderSizePixel = 0
    track.Position = UDim2.fromOffset(15, 52)
    track.Size = UDim2.fromOffset(16, 98)
    track.ZIndex = 26
    track.Parent = winRoot
    makeCorner(track, 8)

    winFill = Instance.new("Frame")
    winFill.BackgroundColor3 = Color3.fromRGB(124, 227, 139)
    winFill.BorderSizePixel = 0
    winFill.AnchorPoint = Vector2.new(0, 1)
    winFill.Position = UDim2.new(0, 0, 1, 0)
    winFill.Size = UDim2.new(1, 0, 0.5, 0)
    winFill.ZIndex = 27
    winFill.Parent = track
    makeCorner(winFill, 8)
    addStroke(track, Color3.fromRGB(52, 63, 78), 1, 0.2)
end

-- Native game arrow (same API the game uses for its own arrows).
-- Names with the "u" prefix stay out of the engine's arrow-use counters.
local NATIVE_ARROW = "uSincerityBest"
local nativeArrowShown = false
local nativeArrowSig = nil

local function clearNativeArrow()
    if not nativeArrowShown then return end
    local a = App or refreshApp()
    local b = a and a.board
    if b and type(b.setArrow) == "function" then
        pcall(function() b:setArrow(NATIVE_ARROW, nil) end)
    end
    nativeArrowShown = false
    nativeArrowSig = nil
end

local function tryNativeArrow(mv, colour)
    local a = App or refreshApp()
    local b = a and a.board
    if not (b and type(b.setArrow) == "function") then return false end
    local ok, uci = pcall(E.moveToUCI, mv)
    if not ok or type(uci) ~= "string" then return false end
    local a0, b0 = E.mvFrom(mv), E.mvTo(mv)
    local fi = math.floor(a0 / 16) * 8 + (a0 % 16) + 1
    local ti = math.floor(b0 / 16) * 8 + (b0 % 16) + 1
    local sig = uci .. "|" .. tostring(colour)
    if nativeArrowShown and nativeArrowSig == sig then return true end
    local ok2 = pcall(function() b:setArrow(NATIVE_ARROW, fi, ti, colour, 0.18) end)
    if ok2 then
        nativeArrowShown = true
        nativeArrowSig = sig
        return true
    end
    if nativeArrowShown then clearNativeArrow() end
    return false
end

local function refreshVisuals()
    clearLayer(arrowLayer)
    clearLayer(threatLayer)

    local pos = AI and AI.State and AI.State.pos
    local nativeUsed = false
    if pos and analysis and analysis.key == analysisKey and analysis.key == posKey(pos) then
        if C.showBest and myTurn() and squares and analysis.side == sideOfMe() then
            local col = COLORS[C.arrowColour] or COLORS.Blue
            local m = analysis.moves[1]
            if m then
                if C.arrowStyle == "Corner Brackets" then
                    local a0, b0 = E.mvFrom(m.mv), E.mvTo(m.mv)
                    local g1 = math.floor(a0 / 16) * 8 + (a0 % 16) + 1
                    local g2 = math.floor(b0 / 16) * 8 + (b0 % 16) + 1
                    drawBrackets(squares[g1], col, 1)
                    drawBrackets(squares[g2], col, 1)
                else
                    if tryNativeArrow(m.mv, col) then
                        nativeUsed = true
                    else
                        drawArrowShape(m.mv, col, 1, 1)
                    end
                end
            end
        end

        if C.threats and analysis.threats and squares then
            local origin = arrowLayer.AbsolutePosition
            for _, g in ipairs(analysis.threats) do
                local sq = squares[g]
                if sq then
                    local ring = Instance.new("Frame")
                    ring.Name = "Threat"
                    ring.BackgroundTransparency = 1
                    ring.Position = UDim2.fromOffset(sq.frame.AbsolutePosition.X - origin.X, sq.frame.AbsolutePosition.Y - origin.Y)
                    ring.Size = UDim2.fromOffset(sq.size, sq.size)
                    ring.ZIndex = 14
                    ring.Parent = threatLayer
                    makeCorner(ring, math.max(4, sq.size * 0.12))
                    addStroke(ring, Color3.fromRGB(255, 100, 90), 2.5, 0.05)
                end
            end
        end
    end
    if not nativeUsed then clearNativeArrow() end

    -- win bar
    if winRoot then
        if C.winBar and analysis and analysis.key == analysisKey and analysis.key == posKey(pos) then
            local cp = analysis.score or 0
            if analysis.me and analysis.side and analysis.me ~= analysis.side then cp = -cp end
            local pct = winPercent(cp)
            winRoot.Visible = true
            winPctLabel.Text = tostring(pct) .. "%"
            winFill.Size = UDim2.new(1, 0, math.max(0.01, pct / 100), 0)
            winFill.BackgroundColor3 = pct >= 50 and Color3.fromRGB(124, 227, 139) or Color3.fromRGB(255, 120, 110)
            if boardFrame and boardFrame.Parent then
                local bp, bs = boardFrame.AbsolutePosition, boardFrame.AbsoluteSize
                local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1920, 1080)
                local x = bp.X + bs.X + 14
                if x + 46 > vp.X - 4 then x = bp.X - 60 end
                winRoot.Position = UDim2.fromOffset(x, bp.Y + 36)
            end
        else
            winRoot.Visible = false
        end
    end
end

-- ============================================================
-- AFTER-GAME / FARM
-- ============================================================
local BOTS = {
    { "pebble", "Pebble 250" }, { "milo", "Milo 400" }, { "poppy", "Poppy 500" }, { "clara", "Clara 600" },
    { "benny", "Benny 700" }, { "jasper", "Jasper 800" }, { "ivy", "Ivy 900" }, { "nova", "Nova 1000" },
    { "felix", "Felix 1100" }, { "atlas", "Atlas 1200" }, { "vega", "Vega 1400" }, { "marco", "Marco 1500" },
    { "orion", "Orion 1600" }, { "sable", "Sable 1700" }, { "titan", "Titan 1800" }, { "hector", "Hector 1900" },
    { "maximus", "Maximus 2000" }, { "zenith", "Zenith 2100" }, { "apex", "Apex 2200" }, { "vortex", "Vortex 2800" },
}
local BOT_IDS = {}
local BOT_LABELS = {}
for _, b in ipairs(BOTS) do
    BOT_IDS[#BOT_IDS + 1] = b[1]
    BOT_LABELS[#BOT_LABELS + 1] = b[2]
end
local TCS = { "1+0", "1+1", "2+1", "3+0", "3+2", "5+0", "10+0", "15+10", "30+0" }
local CODES = { "15000LIKES", "SOYSLOPGAMES", "CORDCODE", "1000LIKES", "CHESSGROUP",
    "20000LIKES", "5000LIKES", "10MILLIONVISITS", "2500LIKES", "5MILLIONVISITS" }

local flow = { overRef = nil, overAt = 0, rematched = false, lastQueue = 0, lastBot = 0, ggRef = nil, rematchRef = nil }

local function botIdFromPick()
    if C.botPick == "Random" then
        local i = math.random(1, #BOT_IDS)
        return BOT_IDS[i], BOT_LABELS[i]
    end
    for i, lab in ipairs(BOT_LABELS) do
        if lab == C.botPick then return BOT_IDS[i], lab end
    end
    return "pebble", "Pebble 250"
end

local function sendChat(text)
    local ok = false
    pcall(function()
        local chans = TextChatService:FindFirstChild("TextChannels")
        local chan = chans and (chans:FindFirstChild("RBXGeneral") or chans:FindFirstChildWhichIsA("TextChannel", true))
        if chan and type(chan.SendAsync) == "function" then
            chan:SendAsync(text)
            ok = true
        end
    end)
    if not ok then
        pcall(function()
            local e = ReplicatedStorage:FindFirstChild("DefaultChatSystemChatEvents")
            local say = e and e:FindFirstChild("SayMessageRequest")
            if say then say:FireServer(text, "All"); ok = true end
        end)
    end
    return ok
end

local function startBotGame()
    local a = App or refreshApp()
    if not a or type(a.startBotGame) ~= "function" then return false end
    local id = botIdFromPick()
    return (pcall(a.startBotGame, id, "random"))
end

local function queueGame()
    local a = App or refreshApp()
    if not a or type(a.startSearch) ~= "function" then return false end
    pcall(function()
        if a.modals and type(a.modals.closeAll) == "function" then a.modals.closeAll(a.modals) end
    end)
    return (pcall(a.startSearch, C.timeControl))
end

local function afterGameTick()
    local a = App or refreshApp()
    if not a then return end
    local s = a.session
    local now = os.clock()
    local isOnline = s and s.kind == "online"
    local isBot = s and s.kind == "bot"
    local over = s and s.over and (isOnline or isBot)

    if over then
        if flow.overRef ~= s then flow.overRef = s; flow.overAt = now; flow.rematched = false end

        if C.autoGG and flow.ggRef ~= s then
            flow.ggRef = s
            task.delay(1, function()
                if running and C.autoGG then sendChat("gg") end
            end)
        end

        if C.autoRematch and isOnline and flow.rematchRef ~= s then
            flow.rematchRef = s
            task.delay(1.5, function()
                if running and C.autoRematch and App and App.session == s and s.over then
                    pcall(function() App.rematch() end)
                end
            end)
        end

        if C.autoFarm and not a.searching and not a.joining then
            if C.opponents == "Bots" then
                if isBot and now - flow.overAt > 3 then
                    flow.lastBot = now
                    startBotGame()
                    flow.overAt = now + 2
                end
            else
                local gap = C.autoRematch and 8 or 4
                if now - flow.overAt > gap and now - flow.lastQueue > 5 then
                    flow.lastQueue = now
                    queueGame()
                end
            end
        end
        return
    end

    if flow.overRef and not over then flow.overRef = nil; flow.rematchRef = nil; flow.ggRef = nil end

    if not C.autoFarm then return end
    if a.searching or a.joining then return end
    local live = s and (s.kind == "online" or s.kind == "bot") and not s.over
    if live then return end

    if C.opponents == "Bots" then
        if now - flow.lastBot < 4 then return end
        flow.lastBot = now
        startBotGame()
    elseif now - flow.lastQueue >= 5 then
        flow.lastQueue = now
        queueGame()
    end
end

-- ============================================================
-- CLAIMS
-- ============================================================
local RoConfig
pcall(function()
    local cfg = Chess and Chess:FindFirstChild("Config")
    if cfg then RoConfig = require(cfg) end
end)

local lastAutoClaim = 0
local clickedClaim = setmetatable({}, { __mode = "k" })
local codesTried = false

local function isVisible(g)
    local ok, v = pcall(function()
        return g.Visible and g.AbsoluteSize.X > 4 and g.AbsoluteSize.Y > 4 and g.AbsoluteTransparency < 0.9
    end)
    return ok and v
end

local function clickClaimButtons()
    local pg = LP:FindFirstChild("PlayerGui")
    local ui = pg and (pg:FindFirstChild("ChessUI") or pg)
    if not ui then return 0 end
    local n = 0
    local now = os.clock()
    for _, d in ipairs(ui:GetDescendants()) do
        if d:IsA("TextButton") and isVisible(d) then
            local txt = string.lower(tostring(d.Text or ""))
            if (string.find(txt, "claim", 1, true) or string.find(txt, "collect", 1, true) or string.find(txt, "free", 1, true))
                and (not clickedClaim[d] or now - clickedClaim[d] > 20) and type(firesignal) == "function" then
                clickedClaim[d] = now
                pcall(firesignal, d.MouseButton1Click)
                n = n + 1
            end
        end
    end
    return n
end

local function claimTasks()
    local a = App or refreshApp()
    if not a then return 0 end
    local n = 0
    local pages = a.pages
    local tp = pages and pages.tasks
    local t = a.tasks or (a.profile and a.profile.tasks)
    if type(tp) == "table" and type(tp.claim) == "function" and type(t) == "table" then
        local pMap, cMap, gMap = t.p or {}, t.c or {}, t.g or {}
        local defs = (RoConfig and RoConfig.DAILY_TASKS) or {}
        for _, def in ipairs(defs) do
            local id = def.id
            local goal = tonumber(gMap[id]) or tonumber(def.goal) or 1
            if (tonumber(pMap[id]) or 0) >= goal and not cMap[id] then
                if pcall(tp.claim, id) then n = n + 1 end
            end
        end
        local w = t.w
        if type(w) == "table" and not w.c and (tonumber(w.p) or 0) >= (tonumber(w.goal) or 1e9) then
            if pcall(tp.claim, w.id) then n = n + 1 end
        end
    end
    return n
end

local function redeemCodes()
    if codesTried then return 0 end
    codesTried = true
    local a = App or refreshApp()
    if not a then codesTried = false; return 0 end
    local n = 0
    for _, code in ipairs(CODES) do
        local r = requestNet({ type = "redeemCode", code = code })
        if type(r) == "table" and (r.ok == true or r.success == true) then n = n + 1 end
        task.wait(0.25)
    end
    return n
end

local function claimNow(showNotify)
    local a = App or refreshApp()
    if not a then if showNotify then notify("RoChess App not loaded") end; return 0, 0, 0 end
    -- refresh tasks data periodically
    local r = requestNet({ type = "tasks" })
    if type(r) == "table" then a.tasks = r end
    local tasks = claimTasks()
    local btns = clickClaimButtons()
    local codes = 0
    if C.autoClaim or showNotify then codes = redeemCodes() end
    local total = tasks + btns + codes
    if showNotify then
        notify(string.format("Claim Now: tasks %d, UI %d, codes %d", tasks, btns, codes))
    end
    return tasks, btns, codes
end

-- ============================================================
-- STREAMER MODE / HOTKEY HUD
-- ============================================================
local hotkeyGui = Instance.new("ScreenGui")
hotkeyGui.Name = "SincerityHub_RoC_Hotkeys"
hotkeyGui.ResetOnSpawn = false
hotkeyGui.IgnoreGuiInset = true
hotkeyGui.DisplayOrder = 40
hotkeyGui.Parent = PlayerGui

local hotkeyFrame = Instance.new("Frame")
hotkeyFrame.BackgroundColor3 = Color3.fromRGB(18, 16, 12)
hotkeyFrame.BackgroundTransparency = 0.08
hotkeyFrame.BorderSizePixel = 0
hotkeyFrame.Position = UDim2.new(0, 8, 0, 120)
hotkeyFrame.Size = UDim2.fromOffset(188, 132)
hotkeyFrame.Parent = hotkeyGui
makeCorner(hotkeyFrame, 8)
addStroke(hotkeyFrame, Color3.fromRGB(255, 206, 96), 1, 0.5)

local hotkeyStripe = Instance.new("Frame")
hotkeyStripe.BackgroundColor3 = Color3.fromRGB(255, 206, 96)
hotkeyStripe.BorderSizePixel = 0
hotkeyStripe.Position = UDim2.fromOffset(10, 0)
hotkeyStripe.Size = UDim2.new(1, -20, 0, 2)
hotkeyStripe.Parent = hotkeyFrame
makeCorner(hotkeyStripe, 1)

local hotkeyTitle = Instance.new("TextLabel")
hotkeyTitle.BackgroundTransparency = 1
hotkeyTitle.Position = UDim2.fromOffset(10, 6)
hotkeyTitle.Size = UDim2.new(1, -20, 0, 16)
hotkeyTitle.Font = Enum.Font.GothamBold
hotkeyTitle.TextSize = 11
hotkeyTitle.TextColor3 = Color3.fromRGB(255, 206, 96)
hotkeyTitle.TextXAlignment = Enum.TextXAlignment.Left
hotkeyTitle.Text = "SINCERITY KEYS"
hotkeyTitle.Parent = hotkeyFrame

local hotkeyText = Instance.new("TextLabel")
hotkeyText.BackgroundTransparency = 1
hotkeyText.Position = UDim2.fromOffset(10, 25)
hotkeyText.Size = UDim2.new(1, -20, 1, -30)
hotkeyText.Font = Enum.Font.Code
hotkeyText.TextSize = 12
hotkeyText.TextColor3 = Color3.fromRGB(244, 232, 205)
hotkeyText.TextXAlignment = Enum.TextXAlignment.Left
hotkeyText.TextYAlignment = Enum.TextYAlignment.Top
hotkeyText.Text = ""
hotkeyText.Parent = hotkeyFrame

local function updateHotkeyHud()
    hotkeyGui.Enabled = C.hotkeyHud
    if not C.hotkeyHud then return end
    local function state(b) return b and "ON" or "OFF" end
    hotkeyText.Text = table.concat({
        "B  Best Move     " .. state(C.showBest),
        "V  Win Bar       " .. state(C.winBar),
        "T  Threats       " .. state(C.threats),
        "F  Auto Farm     " .. state(C.autoFarm),
        "G  Auto GG       " .. state(C.autoGG),
        "H  Hide this HUD",
        "RightShift  Menu",
    }, "\n")
end

local function applyStreamer(v)
    pcall(function()
        StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, not v)
    end)
    pcall(function()
        local cw = TextChatService:FindFirstChild("ChatWindowConfiguration")
        if cw then cw.Enabled = not v end
    end)
end

-- ============================================================
-- UI
-- ============================================================
local AnalysisTab = Window:CreateTab({ Name = "Best Move", Icon = "eye", Order = 1 })
local FarmTab = Window:CreateTab({ Name = "Auto Farm", Icon = "star", Order = 2 })
local MiscTab = Window:CreateTab({ Name = "Misc", Icon = "gear", Order = 3 })

-- BEST MOVE
local bestSec = AnalysisTab:CreateSection({ Name = "Best Move" })
bestSec:CreateToggle({ Name = "Show Best Move (online and bot games)", Id = "rb_best", Default = C.showBest, Callback = function(v)
    C.showBest = v; analysisKey = nil; refreshVisuals()
end })
bestSec:CreateParagraph({ Name = "Best move", Text = "One best move from the engine's root search. If it is your turn, the arrow goes from the piece to the target square." })
bestSec:CreateDropdown({ Name = "Style", Id = "rb_style", Options = { "Curved Arrow", "Corner Brackets" }, Default = C.arrowStyle, Callback = function(v) C.arrowStyle = v; refreshVisuals() end })
bestSec:CreateDropdown({ Name = "Colour", Id = "rb_colour", Options = { "White", "Blue", "Green", "Yellow", "Orange", "Red" }, Default = C.arrowColour, Callback = function(v) C.arrowColour = v; refreshVisuals() end })
bestSec:CreateSlider({ Name = "Think Time (0.1s)", Id = "rb_think", Min = 1, Max = 30, Default = C.thinkTime, Callback = function(v) C.thinkTime = v; analysisKey = nil end })

local readSec = AnalysisTab:CreateSection({ Name = "Reading the Game" })
readSec:CreateToggle({ Name = "Win Bar", Id = "rb_winbar", Default = C.winBar, Callback = function(v) C.winBar = v; refreshVisuals() end })
readSec:CreateToggle({ Name = "Show Threats", Id = "rb_threats", Default = C.threats, Callback = function(v) C.threats = v; analysisKey = nil; refreshVisuals() end })

-- AUTO FARM
local farmSec = FarmTab:CreateSection({ Name = "Auto Farm" })
farmSec:CreateToggle({ Name = "Auto Farm", Id = "rb_farm", Default = C.autoFarm, Callback = function(v) C.autoFarm = v; updateHotkeyHud() end })
farmSec:CreateDropdown({ Name = "Opponents", Id = "rb_opp", Options = { "Real players", "Bots" }, Default = C.opponents, Callback = function(v) C.opponents = v end })
farmSec:CreateDropdown({ Name = "Time Control", Id = "rb_tc", Options = TCS, Default = C.timeControl, Callback = function(v) C.timeControl = v end })
farmSec:CreateDropdown({ Name = "Bot Picker", Id = "rb_bot", Options = (function()
    local t = { "Random" }
    for _, l in ipairs(BOT_LABELS) do t[#t + 1] = l end
    return t
end)(), Default = C.botPick, Callback = function(v) C.botPick = v end })
farmSec:CreateSlider({ Name = "Legit Level", Id = "rb_legit", Min = 0, Max = 100, Default = C.legit, Callback = function(v) C.legit = v end })

local afterSec = FarmTab:CreateSection({ Name = "After Each Game" })
afterSec:CreateToggle({ Name = "Auto GG", Id = "rb_gg", Default = C.autoGG, Callback = function(v) C.autoGG = v; updateHotkeyHud() end })
afterSec:CreateToggle({ Name = "Auto Rematch", Id = "rb_rematch", Default = C.autoRematch, Callback = function(v) C.autoRematch = v end })

local rewardSec = FarmTab:CreateSection({ Name = "Rewards" })
rewardSec:CreateToggle({ Name = "Auto Claim (tasks, codes, free tokens)", Id = "rb_autoclaim", Default = C.autoClaim, Callback = function(v) C.autoClaim = v end })
rewardSec:CreateButton({ Name = "Claim Now", Callback = function()
    local tasks, btns, codes = claimNow(true)
    notify(string.format("Claimed: tasks %d, UI %d, codes %d", tasks or 0, btns or 0, codes or 0))
end })

-- MISC
local miscSec = MiscTab:CreateSection({ Name = "Misc" })
miscSec:CreateInput({ Name = "Search (type + Enter)", Id = "rb_search", Default = "", Placeholder = "auto farm, win bar, claim...", Callback = function(v)
    local q = string.lower(tostring(v or ""))
    if q == "" then return end
    local names = {
        { "show best move", "Best Move" }, { "style", "Best Move" },
        { "colour", "Best Move" }, { "think time", "Best Move" }, { "win bar", "Best Move" },
        { "threats", "Best Move" }, { "auto farm", "Auto Farm" }, { "opponents", "Auto Farm" },
        { "time control", "Auto Farm" }, { "bot picker", "Auto Farm" }, { "legit level", "Auto Farm" },
        { "auto gg", "Auto Farm" }, { "auto rematch", "Auto Farm" }, { "auto claim", "Auto Farm" },
        { "claim now", "Auto Farm" }, { "streamer", "Misc" }, { "hotkey", "Misc" },
        { "rejoin", "Misc" }, { "server hop", "Misc" }, { "configs", "Misc" },
    }
    local hits, tabs = {}, {}
    for _, it in ipairs(names) do
        if string.find(it[1], q, 1, true) then
            hits[#hits + 1] = it[1]
            tabs[it[2]] = true
        end
    end
    if #hits == 0 then notify("Search: nothing found for '" .. v .. "'") return end
    local list = {}
    for name in pairs(tabs) do list[#list + 1] = name end
    if tabs["Best Move"] then AnalysisTab:Select() elseif tabs["Auto Farm"] then FarmTab:Select() elseif tabs["Misc"] then MiscTab:Select() end
    notify("Found: " .. table.concat(hits, ", "), "Search")
end })

miscSec:CreateToggle({ Name = "Streamer Mode", Id = "rb_stream", Default = C.streamer, Callback = function(v)
    C.streamer = v; applyStreamer(v)
end })
miscSec:CreateToggle({ Name = "On-screen Hotkey List", Id = "rb_hud", Default = C.hotkeyHud, Callback = function(v)
    C.hotkeyHud = v; updateHotkeyHud()
end })
miscSec:CreateButton({ Name = "Rejoin", Callback = function()
    pcall(function() TeleportService:Teleport(game.PlaceId, LP) end)
end })
miscSec:CreateButton({ Name = "Server Hop", Callback = function()
    local ok, body = pcall(function()
        return game:HttpGet("https://games.roblox.com/v1/games/" .. tostring(game.PlaceId) .. "/servers/Public?sortOrder=Asc&limit=100")
    end)
    if not ok then notify("Server list failed") return end
    local ok2, data = pcall(function() return HttpService:JSONDecode(body) end)
    if not ok2 or type(data) ~= "table" or type(data.data) ~= "table" then notify("Server list empty") return end
    local list = {}
    for _, s in ipairs(data.data) do
        if s.id ~= game.JobId and (tonumber(s.playing) or 0) < (tonumber(s.maxPlayers) or 0) then list[#list + 1] = s.id end
    end
    if #list == 0 then notify("No free servers") return end
    pcall(function() TeleportService:TeleportToPlaceInstance(game.PlaceId, list[math.random(1, #list)], LP) end)
end })
miscSec:CreateParagraph({ Name = "Configs", Text = "Save / Load / Autoload - built-in Sincerity 'Configs' tab (all toggles and sliders are saved)." })

-- Keybinds
local miscKeys = MiscTab:CreateSection({ Name = "Keybinds" })
local keyBest = miscKeys:CreateKeybind({ Name = "Show Best Move", Id = "rb_key_best", Default = "B", Callback = function()
    local c = Window:GetControl("rb_best"); if c then c:Set(not c:Get()) end
end })
local keyWin = miscKeys:CreateKeybind({ Name = "Win Bar", Id = "rb_key_winbar", Default = "V", Callback = function()
    local c = Window:GetControl("rb_winbar"); if c then c:Set(not c:Get()) end
end })
local keyThreats = miscKeys:CreateKeybind({ Name = "Show Threats", Id = "rb_key_threats", Default = "T", Callback = function()
    local c = Window:GetControl("rb_threats"); if c then c:Set(not c:Get()) end
end })
local keyFarm = miscKeys:CreateKeybind({ Name = "Auto Farm", Id = "rb_key_farm", Default = "F", Callback = function()
    local c = Window:GetControl("rb_farm"); if c then c:Set(not c:Get()) end
end })
local keyGG = miscKeys:CreateKeybind({ Name = "Auto GG", Id = "rb_key_gg", Default = "G", Callback = function()
    local c = Window:GetControl("rb_gg"); if c then c:Set(not c:Get()) end
end })
local keyHud = miscKeys:CreateKeybind({ Name = "Hide Hotkey HUD", Id = "rb_key_hud", Default = "H", Callback = function()
    local c = Window:GetControl("rb_hud"); if c then c:Set(not c:Get()) end
end })

updateHotkeyHud()

-- ============================================================
-- MOVING (auto play)
-- ============================================================
local playedFor
local moving = false

local function chosenMoveFor(pos, res)
    local best = res.moves[1] and res.moves[1].mv
    if not best then return nil end
    local lvl = math.clamp(C.legit / 100, 0, 1)
    if lvl > 0 and res.alts and #res.alts > 0 and math.random() < 0.24 * lvl then
        return res.alts[math.random(1, #res.alts)].mv
    end
    return best
end

local function autoPlayStep()
    if moving then return end
    local a = App or refreshApp()
    local s = a and a.session
    if not C.autoFarm or not (s and (s.kind == "online" or s.kind == "bot") and not s.over) then return end
    if not (analysis and analysis.key == analysisKey and squares) then return end
    local pos = AI and AI.State and AI.State.pos
    if not pos or analysis.key ~= posKey(pos) then return end
    if not myTurn() then return end
    if analysis.side ~= sideOfMe() then return end
    local k = posKey(pos)
    if playedFor == k then return end
    playedFor = k

    local mv = chosenMoveFor(pos, analysis)
    if not mv then return end
    local lvl = math.clamp(C.legit / 100, 0, 1)
    local lo = 0.10 + lvl * 0.8
    local hi = lo + 0.25 + lvl * 2.2
    local delay = lo + math.random() * (hi - lo)
    if lvl <= 0.01 then delay = 0.05 end

    task.delay(delay, function()
        if not running or not C.autoFarm then return end
        local p2 = AI and AI.State and AI.State.pos
        if not p2 or posKey(p2) ~= k then return end
        if not myTurn() then return end
        if moving then return end
        moving = true
        pcall(function() AI.Play(mv) end)
        task.wait(0.25)
        moving = false
    end)
end

-- ============================================================
-- LOOPS
-- ============================================================
task.spawn(function()
    while running do
        task.wait(0.3)
        local ok, err = pcall(function()
            local pos = AI and AI.State and AI.State.pos
            local key = posKey(pos)

            if not pos then
                if analysis then analysis = nil; analysisKey = nil; refreshVisuals() end
            elseif C.showBest or C.winBar or C.threats or C.autoFarm then
                if key ~= analysisKey and not analysisBusy then
                    analysisKey = key
                    analysisBusy = true
                    task.spawn(function()
                        local ok2, res = pcall(analysePosition, pos, key)
                        analysisBusy = false
                        if ok2 and res then analysis = res end
                        if C.showBest or C.winBar or C.threats or C.autoFarm then
                            pcall(refreshVisuals)
                            if C.autoFarm and ok2 and res then autoPlayStep() end
                        end
                    end)
                end
            else
                if analysis then analysis = nil; analysisKey = nil; refreshVisuals() end
            end

            afterGameTick()
            if C.autoFarm then autoPlayStep() end
        end)
        if not ok then warn("[Sincerity Hub RoChess] " .. tostring(err)) end
    end
end)

task.spawn(function()
    while running do
        task.wait(0.55)
        local ok, err = pcall(function()
            if squares == nil or not boardFrame or not boardFrame.Parent then
                if not rebuildSquares() then return end
            elseif (C.showBest or C.winBar or C.threats or C.autoFarm) then
                -- refresh positions (board can move/resize)
                rebuildSquares()
                refreshVisuals()
            end
        end)
        if not ok then warn("[Sincerity Hub RoChess] board: " .. tostring(err)) end
    end
end)

task.spawn(function()
    while running do
        task.wait(1)
        local ok, err = pcall(function()
            if not App then refreshApp() end
            updateHotkeyHud()
            if C.autoClaim and os.clock() - lastAutoClaim > 8 then
                lastAutoClaim = os.clock()
                claimNow(false)
            end
        end)
        if not ok then warn("[Sincerity Hub RoChess] claim: " .. tostring(err)) end
    end
end)

-- ============================================================
-- CLEANUP
-- ============================================================
stop = function()
    if not running then return end
    running = false
    for _, c in ipairs(connections) do pcall(function() c:Disconnect() end) end
    connections = {}
    if C.streamer then pcall(function() StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.All, true) end) end
    clearNativeArrow()
    destroy(overlay)
    destroy(hotkeyGui)
    if _G.RoChessAIStop then pcall(_G.RoChessAIStop) end
    _G.RoChessAI = nil
    pcall(function() Window:Destroy() end)
    if env[SESSION] and env[SESSION].Stop == stop then env[SESSION] = nil end
end
env[SESSION] = { Stop = stop }

AnalysisTab:Select()
Window:Notify({ Title = "Sincerity Hub | RoChess", Content = "Loaded - engine " .. (AI and "ready" or "FAILED"), Duration = 4 })
if not AI then
    warn("[Sincerity Hub RoChess] engine load failed: " .. tostring(aiError))
end
