-- Sincerity Hub loader (source).
-- Supported games live in games.json, NOT here. Edit that file to add new games.
-- This file is Lua 5.1 friendly: it can be passed through a Luau obfuscator.

local REPO_USER = "cleveroZe"
local REPO_NAME = "sincerity-hub"
local REPO_BRANCH = "main"
local BASE = "https://raw.githubusercontent.com/" .. REPO_USER .. "/" .. REPO_NAME .. "/" .. REPO_BRANCH .. "/"
local BASE_ALT = "https://cdn.jsdelivr.net/gh/" .. REPO_USER .. "/" .. REPO_NAME .. "@" .. REPO_BRANCH .. "/"

local HttpService = game:GetService("HttpService")
local StarterGui = game:GetService("StarterGui")

local function notify(title, text)
    pcall(function()
        StarterGui:SetCore("SendNotification", { Title = title, Text = text, Duration = 5 })
    end)
end

local function httpGet(url)
    local ok, body = pcall(function()
        return game:HttpGet(url)
    end)
    if ok and type(body) == "string" and #body > 0 then
        return body
    end
    return nil
end

local function download(path)
    local stamp = tostring(os.time())
    local function stamped(url)
        local sep = string.find(url, "?", 1, true) and "&" or "?"
        return url .. sep .. "t=" .. stamp
    end
    if string.find(path, "://", 1, true) then
        local body = httpGet(stamped(path))
        if body then return body end
        return httpGet(path)
    end
    local body = httpGet(stamped(BASE .. path))
    if not body then body = httpGet(BASE_ALT .. path) end
    if not body then body = httpGet(BASE .. path) end
    return body
end

local function readJson(path)
    local body = download(path)
    if not body then return nil end
    local ok, data = pcall(function()
        return HttpService:JSONDecode(body)
    end)
    if ok then return data end
    return nil
end

local data = readJson("games.json")
if type(data) ~= "table" or type(data.games) ~= "table" then
    notify("Sincerity Hub", "Could not load games.json")
    warn("[Sincerity Hub] Could not load games.json")
    return
end

local universeId = tostring(game.GameId or "")
local placeId = tostring(game.PlaceId or "")
local entry = nil

for _, gameInfo in ipairs(data.games) do
    if type(gameInfo) == "table" then
        local match = false
        if type(gameInfo.universes) == "table" then
            for _, id in ipairs(gameInfo.universes) do
                if tostring(id) == universeId then match = true break end
            end
        end
        if not match and type(gameInfo.places) == "table" then
            for _, id in ipairs(gameInfo.places) do
                if tostring(id) == placeId then match = true break end
            end
        end
        if match then
            entry = gameInfo
            break
        end
    end
end

if not entry then
    notify("Sincerity Hub", "This game is not supported yet.")
    return
end

local name = tostring(entry.name or "game")
local module = entry.module
if type(module) ~= "string" or module == "" then
    notify("Sincerity Hub", name .. ": module is not set in games.json")
    return
end

local source = download(module)
if not source then
    notify("Sincerity Hub", name .. ": failed to download module")
    warn("[Sincerity Hub] " .. name .. ": failed to download module")
    return
end

local chunk, compileError = loadstring(source)
if not chunk then
    notify("Sincerity Hub", name .. ": compile error")
    warn("[Sincerity Hub] " .. name .. ": " .. tostring(compileError))
    return
end

local ok, runError = pcall(chunk)
if not ok then
    notify("Sincerity Hub", name .. ": " .. tostring(runError))
    warn("[Sincerity Hub] " .. name .. ": " .. tostring(runError))
    return
end

notify("Sincerity Hub", name .. " loaded")

local queueTeleport = queue_on_teleport or queueonteleport
if type(queueTeleport) == "function" then
    local loaderUrl = BASE .. "loader.luau"
    local code = 'loadstring(game:HttpGet("' .. loaderUrl .. '"))()'
    pcall(function()
        queueTeleport(code)
    end)
end
