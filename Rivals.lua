-- Rivals | Reconnect Glass UI
-- Self-contained: Rivals-only subset of ReconnectGlassLib; no remote UI loader required.
-- Right Shift toggles the window. Original gameplay callbacks and config paths are preserved.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local CoreGui = game:GetService("CoreGui")
local HttpService = game:GetService("HttpService")

local okVim, VirtualInputManager = pcall(function()
    return game:GetService("VirtualInputManager")
end)
if not okVim then
    VirtualInputManager = nil
end

local CONFIG_FOLDER = "SakuraRivals"
local CONFIG_FILE = CONFIG_FOLDER .. "/config.json"
local SELF_SCRIPT_FILE = CONFIG_FOLDER .. "/rivals_script.lua"
local SELF_SCRIPT_URL = ""

local LocalPlayer = Players.LocalPlayer
local BIND_NAME = "SakuraRivalsAutoAim_Step"

if getgenv().SakuraRivalsScript and getgenv().SakuraRivalsScript.Destroy then
    pcall(getgenv().SakuraRivalsScript.Destroy)
end

local Config = {
    AutoAimEnabled = true,
    AutoShootOnRmb = true,
    RmbZoomEnabled = true,
    RmbZoomFov = 45,
    StickyTarget = true,
    LeadPrediction = false,
    LeadFactor = 0.0,
    ShowFovRing = true,
    ShowEnemyLocations = true,
    CrouchWhileAttacking = true,
    CrouchHipHeightRatio = 0.45,
    FovRadiusPx = 600,
    MaxDistance = 800,
    Smoothness = 1.0,
    TargetPartName = "Head", -- "Head" or "HumanoidRootPart"
    TeamCheck = true,
    WallCheck = false,

    WalkSpeedEnabled = true,
    WalkSpeedMultiplier = 3.0,

    AutoQueue = false,
    AntiOutOfBounds = false,
    AutoClaimRewards = false,
    AutoSaveConfig = true,
    AutoExecute = false,
    Running = true,
}

local SAVE_KEYS = {
    "AutoAimEnabled",
    "AutoShootOnRmb",
    "RmbZoomEnabled",
    "RmbZoomFov",
    "StickyTarget",
    "LeadPrediction",
    "LeadFactor",
    "ShowFovRing",
    "ShowEnemyLocations",
    "CrouchWhileAttacking",
    "CrouchHipHeightRatio",
    "FovRadiusPx",
    "MaxDistance",
    "Smoothness",
    "TargetPartName",
    "TeamCheck",
    "WallCheck",
    "WalkSpeedEnabled",
    "WalkSpeedMultiplier",
    "AutoQueue",
    "AntiOutOfBounds",
    "AutoClaimRewards",
    "AutoSaveConfig",
    "AutoExecute",
}

local function hasFileIO()
    return type(writefile) == "function"
        and type(readfile) == "function"
        and type(isfile) == "function"
end

local function ensureConfigFolder()
    if type(isfolder) == "function" and type(makefolder) == "function" then
        pcall(function()
            if not isfolder(CONFIG_FOLDER) then
                makefolder(CONFIG_FOLDER)
            end
        end)
    end
end

local function saveConfig(force)
    if not force and not Config.AutoSaveConfig then
        return
    end
    if not hasFileIO() then
        return
    end
    ensureConfigFolder()

    local payload = {}
    for _, key in ipairs(SAVE_KEYS) do
        payload[key] = Config[key]
    end

    local ok, encoded = pcall(function()
        return HttpService:JSONEncode(payload)
    end)
    if ok and type(encoded) == "string" then
        pcall(function()
            writefile(CONFIG_FILE, encoded)
        end)
    end
end

local function loadConfig()
    if not hasFileIO() then
        return
    end
    local exists = false
    pcall(function()
        exists = isfile(CONFIG_FILE)
    end)
    if not exists then
        saveConfig(true)
        return
    end

    local okRead, raw = pcall(function()
        return readfile(CONFIG_FILE)
    end)
    if not okRead or type(raw) ~= "string" or raw == "" then
        return
    end

    local okDecode, decoded = pcall(function()
        return HttpService:JSONDecode(raw)
    end)
    if not okDecode or type(decoded) ~= "table" then
        return
    end

    for _, key in ipairs(SAVE_KEYS) do
        if decoded[key] ~= nil and type(decoded[key]) == type(Config[key]) then
            Config[key] = decoded[key]
        end
    end

    Config.AutoAimEnabled = true
    Config.TeamCheck = true
    Config.ShowFovRing = true
    Config.ShowEnemyLocations = true
    Config.LeadPrediction = false
    Config.TargetPartName = "Head"
    Config.WalkSpeedEnabled = true
    Config.WalkSpeedMultiplier = 3.0
    Config.FovRadiusPx = math.clamp(tonumber(Config.FovRadiusPx) or 600, 40, 600)
    Config.RmbZoomFov = math.clamp(tonumber(Config.RmbZoomFov) or 45, 25, 70)
    Config.Smoothness = math.clamp(tonumber(Config.Smoothness) or 1.0, 0.05, 1.0)
    Config.LeadFactor = math.clamp(tonumber(Config.LeadFactor) or 0.0, 0.0, 0.45)
    Config.CrouchHipHeightRatio = math.clamp(tonumber(Config.CrouchHipHeightRatio) or 0.45, 0.20, 0.85)
    saveConfig(true)
end

loadConfig()

local function getQueueOnTeleportFunc()
    if type(queue_on_teleport) == "function" then
        return queue_on_teleport
    end
    if type(queueonteleport) == "function" then
        return queueonteleport
    end
    if type(syn) == "table" and type(syn.queue_on_teleport) == "function" then
        return syn.queue_on_teleport
    end
    return nil
end

local autoExecQueued = false
local function queueAutoExecute()
    if not Config.AutoExecute or autoExecQueued then
        return
    end
    local queueFn = getQueueOnTeleportFunc()
    if not queueFn then
        return
    end

    local payload = nil
    if SELF_SCRIPT_URL ~= "" then
        payload = string.format([[
            if not game:IsLoaded() then
                game.Loaded:Wait()
            end
            task.wait(1.5)
            loadstring(game:HttpGet(%q))()
        ]], SELF_SCRIPT_URL)
    elseif hasFileIO() then
        local okExists, exists = pcall(isfile, SELF_SCRIPT_FILE)
        if okExists and exists then
            payload = string.format([[
                if not game:IsLoaded() then
                    game.Loaded:Wait()
                end
                task.wait(1.5)
                if isfile(%q) then
                    loadstring(readfile(%q))()
                end
            ]], SELF_SCRIPT_FILE, SELF_SCRIPT_FILE)
        end
    end

    if not payload then
        return
    end

    local ok = pcall(function()
        queueFn(payload)
    end)
    if ok then
        autoExecQueued = true
    end
end

local isRmbHeld = false
local isLmbHeld = false
local lockedEnemy = nil
local defaultHipHeight = nil
local crouchApplied = false
local baseWalkSpeed = nil
local lastAppliedWalkSpeed = nil
local lastShotTime = 0
local autoMouseHeld = false
local lastEspUpdate = 0
local normalFov = nil
local zoomApplied = false

local sharedRayParams = RaycastParams.new()
sharedRayParams.FilterType = Enum.RaycastFilterType.Exclude

local function getGuiParent()
    local ok, res = pcall(function()
        return gethui and gethui() or CoreGui
    end)
    if ok and res then
        return res
    end
    local pg = LocalPlayer and LocalPlayer:FindFirstChildOfClass("PlayerGui")
    return pg or CoreGui
end

local overlayGui = Instance.new("ScreenGui")
overlayGui.Name = "SakuraRivalsOverlayGui"
overlayGui.ResetOnSpawn = false
overlayGui.IgnoreGuiInset = true
overlayGui.Enabled = true
overlayGui.DisplayOrder = 9999
overlayGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
pcall(function()
    overlayGui.Parent = getGuiParent()
end)

local fovRing = Instance.new("Frame")
fovRing.Name = "FovRing"
fovRing.AnchorPoint = Vector2.new(0.5, 0.5)
fovRing.Size = UDim2.fromOffset(Config.FovRadiusPx * 2, Config.FovRadiusPx * 2)
fovRing.Position = UDim2.fromScale(0.5, 0.5)
fovRing.BackgroundTransparency = 1
fovRing.ZIndex = 9999
fovRing.Visible = true
fovRing.Parent = overlayGui

local fovCorner = Instance.new("UICorner")
fovCorner.CornerRadius = UDim.new(1, 0)
fovCorner.Parent = fovRing

local fovStroke = Instance.new("UIStroke")
fovStroke.Color = Color3.fromRGB(80, 175, 255)
fovStroke.Thickness = 2
fovStroke.Transparency = 0.15
fovStroke.Parent = fovRing

local espFolder = Instance.new("Folder")
espFolder.Name = "EnemyEspLabels"
espFolder.Parent = overlayGui

local espLabels = {}
local espHighlights = {}

local RED_FILL = Color3.fromRGB(255, 45, 45)
local RED_OUTLINE = Color3.fromRGB(255, 15, 15)
local RED_TEXT = Color3.fromRGB(255, 95, 95)
local RED_BG = Color3.fromRGB(35, 10, 14)

local function getOrCreateEspLabel(key)
    local existing = espLabels[key]
    if existing and existing.Parent then
        return existing
    end
    local lbl = Instance.new("TextLabel")
    lbl.Name = "EnemyTag_" .. key
    lbl.AnchorPoint = Vector2.new(0.5, 0.5)
    lbl.BackgroundColor3 = RED_BG
    lbl.BackgroundTransparency = 0.2
    lbl.BorderSizePixel = 0
    lbl.Size = UDim2.fromOffset(235, 22)
    lbl.Font = Enum.Font.GothamBold
    lbl.TextSize = 12
    lbl.TextColor3 = RED_TEXT
    lbl.ZIndex = 9998
    lbl.Visible = false
    lbl.Parent = espFolder

    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 6)
    corner.Parent = lbl

    espLabels[key] = lbl
    return lbl
end

local function getOrCreateEnemyHighlight(key, char)
    local existing = espHighlights[key]
    if existing then
        if existing.Parent ~= char then
            pcall(function()
                existing.Parent = char
            end)
        end
        if existing.Adornee ~= char then
            existing.Adornee = char
        end
        return existing
    end

    local hl = Instance.new("Highlight")
    hl.Name = "EnemyRedMark_" .. key
    hl.Adornee = char
    hl.FillColor = RED_FILL
    hl.FillTransparency = 0.55
    hl.OutlineColor = RED_OUTLINE
    hl.OutlineTransparency = 0.05
    hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    hl.Enabled = true
    hl.Parent = char

    espHighlights[key] = hl
    return hl
end

local function removeEnemyVisualFor(key)
    local lbl = espLabels[key]
    if lbl then
        pcall(function()
            lbl:Destroy()
        end)
        espLabels[key] = nil
    end
    local hl = espHighlights[key]
    if hl then
        pcall(function()
            hl:Destroy()
        end)
        espHighlights[key] = nil
    end
end

local function hideAllEnemyVisuals()
    for _, lbl in pairs(espLabels) do
        lbl.Visible = false
    end
    for _, hl in pairs(espHighlights) do
        hl.Enabled = false
    end
end

local function clearEspLabels()
    for key in pairs(espLabels) do
        removeEnemyVisualFor(key)
    end
    for key in pairs(espHighlights) do
        removeEnemyVisualFor(key)
    end
end

local function refreshFovVisibility()
    fovRing.Size = UDim2.fromOffset(Config.FovRadiusPx * 2, Config.FovRadiusPx * 2)
    fovRing.Visible = Config.Running and Config.AutoAimEnabled and Config.ShowFovRing
end

local function getHumanoid()
    local char = LocalPlayer and LocalPlayer.Character
    if not char then
        return nil
    end
    return char:FindFirstChildOfClass("Humanoid")
end

local function getHRP()
    local char = LocalPlayer and LocalPlayer.Character
    if not char then
        return nil
    end
    local hrp = char:FindFirstChild("HumanoidRootPart")
    return (hrp and hrp:IsA("BasePart")) and hrp or nil
end

local function updateRmbZoom(camera, active)
    if not camera then
        return
    end

    if active and Config.Running and Config.RmbZoomEnabled then
        if not zoomApplied then
            normalFov = camera.FieldOfView
            zoomApplied = true
        end
        local goalFov = math.clamp(Config.RmbZoomFov, 25, 70)
        camera.FieldOfView = camera.FieldOfView + (goalFov - camera.FieldOfView) * 0.35
    elseif zoomApplied then
        local restoreFov = normalFov or 70
        camera.FieldOfView = camera.FieldOfView + (restoreFov - camera.FieldOfView) * 0.35
        if math.abs(camera.FieldOfView - restoreFov) < 0.25 then
            camera.FieldOfView = restoreFov
            zoomApplied = false
            normalFov = nil
        end
    end
end

local function releaseAutoShot()
    if not autoMouseHeld then
        return
    end
    autoMouseHeld = false
    if type(mouse1release) == "function" then
        pcall(mouse1release)
    elseif VirtualInputManager then
        pcall(function()
            local cam = Workspace.CurrentCamera
            local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
            VirtualInputManager:SendMouseButtonEvent(vp.X * 0.5, vp.Y * 0.5, 0, false, game, 1)
        end)
    end
end

local function triggerShot()
    local now = os.clock()
    if now - lastShotTime < 0.085 then
        return
    end
    lastShotTime = now

    local fired = false
    if type(mouse1press) == "function" and type(mouse1release) == "function" then
        pcall(function()
            autoMouseHeld = true
            mouse1press()
            task.delay(0.03, releaseAutoShot)
            fired = true
        end)
    elseif type(mouse1click) == "function" then
        pcall(function()
            mouse1click()
            fired = true
        end)
    end

    if not fired and VirtualInputManager then
        pcall(function()
            local cam = Workspace.CurrentCamera
            local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
            local x = vp.X * 0.5
            local y = vp.Y * 0.5
            autoMouseHeld = true
            VirtualInputManager:SendMouseButtonEvent(x, y, 0, true, game, 1)
            task.delay(0.03, releaseAutoShot)
        end)
    end

    local char = LocalPlayer and LocalPlayer.Character
    if char then
        local tool = char:FindFirstChildWhichIsA("Tool")
        if tool and type(tool.Activate) == "function" then
            pcall(function()
                tool:Activate()
            end)
        end
    end
end

local function updateWalkSpeed()
    local hum = getHumanoid()
    if not hum then
        baseWalkSpeed = nil
        lastAppliedWalkSpeed = nil
        return
    end

    if not Config.Running or not Config.WalkSpeedEnabled then
        if baseWalkSpeed and lastAppliedWalkSpeed and math.abs(hum.WalkSpeed - lastAppliedWalkSpeed) < 0.05 then
            hum.WalkSpeed = baseWalkSpeed
        end
        lastAppliedWalkSpeed = nil
        return
    end

    if baseWalkSpeed == nil or lastAppliedWalkSpeed == nil or math.abs(hum.WalkSpeed - lastAppliedWalkSpeed) > 0.05 then
        baseWalkSpeed = hum.WalkSpeed
    end

    local targetSpeed = (baseWalkSpeed or 16) * math.clamp(Config.WalkSpeedMultiplier, 1.0, 3.0)
    if math.abs(hum.WalkSpeed - targetSpeed) > 0.01 then
        hum.WalkSpeed = targetSpeed
    end
    lastAppliedWalkSpeed = targetSpeed
end

local function setAttackCrouch(active)
    local hum = getHumanoid()
    if not hum then
        crouchApplied = false
        return
    end

    if defaultHipHeight == nil or hum.HipHeight > 1.2 then
        if hum.RigType == Enum.HumanoidRigType.R6 then
            defaultHipHeight = 0
        else
            defaultHipHeight = math.max(hum.HipHeight, 2)
        end
    end

    if active and Config.CrouchWhileAttacking and Config.Running then
        local ratio = math.clamp(Config.CrouchHipHeightRatio, 0.20, 0.85)
        local baseH = defaultHipHeight or 2
        if hum.RigType == Enum.HumanoidRigType.R6 then
            hum.HipHeight = -0.15 - ((1 - ratio) * 1.15)
        else
            hum.HipHeight = math.max(0.35, baseH * ratio)
        end
        crouchApplied = true
    elseif crouchApplied then
        hum.HipHeight = defaultHipHeight or (hum.RigType == Enum.HumanoidRigType.R6 and 0 or 2)
        crouchApplied = false
    end
end

local function isDummyOrNonEnemyName(name)
    if not name or name == "" then
        return true
    end
    local lower = string.lower(name)
    return string.find(lower, "dummy", 1, true) ~= nil
        or string.find(lower, "target", 1, true) ~= nil
        or string.find(lower, "bot", 1, true) ~= nil
end

local function isEnemyPlayer(player)
    if not player or player == LocalPlayer or player.Parent ~= Players then
        return false
    end
    if isDummyOrNonEnemyName(player.Name) or isDummyOrNonEnemyName(player.DisplayName) then
        return false
    end
    if not Config.TeamCheck then
        return true
    end

    if LocalPlayer.Team and player.Team then
        if player.Team == LocalPlayer.Team then
            return false
        end
    elseif LocalPlayer.TeamColor and player.TeamColor and LocalPlayer.TeamColor == player.TeamColor then
        if tostring(player.TeamColor) ~= "White" and tostring(player.TeamColor) ~= "Medium stone grey" then
            return false
        end
    end

    for _, attrName in ipairs({ "Team", "TeamId", "Squad", "SquadId", "Faction" }) do
        local myVal = LocalPlayer:GetAttribute(attrName)
        local theirVal = player:GetAttribute(attrName)
        if myVal ~= nil and theirVal ~= nil and myVal == theirVal then
            return false
        end
    end

    local myChar = LocalPlayer.Character
    local theirChar = player.Character
    if myChar and theirChar then
        for _, attrName in ipairs({ "Team", "TeamId", "Squad", "SquadId", "Faction" }) do
            local myVal = myChar:GetAttribute(attrName)
            local theirVal = theirChar:GetAttribute(attrName)
            if myVal ~= nil and theirVal ~= nil and myVal == theirVal then
                return false
            end
        end
    end

    return true
end

local function findRemoteByName(name)
    local remotes = ReplicatedStorage:FindFirstChild("Remotes")
    if remotes then
        local r = remotes:FindFirstChild(name)
        if r and r:IsA("RemoteEvent") then
            return r
        end
    end
    for _, desc in ipairs(ReplicatedStorage:GetDescendants()) do
        if desc:IsA("RemoteEvent") and desc.Name == name then
            return desc
        end
    end
    return nil
end

local function triggerInteractable(container)
    if not container then
        return false
    end
    local prompt = container:FindFirstChildWhichIsA("ProximityPrompt", true)
    if prompt and fireproximityprompt then
        if pcall(fireproximityprompt, prompt) then
            return true
        end
    end
    local click = container:FindFirstChildWhichIsA("ClickDetector", true)
    if click and fireclickdetector then
        if pcall(fireclickdetector, click) then
            return true
        end
    end
    return false
end

local function joinQueueAction()
    local remote = findRemoteByName("JoinDuelQueue")
    if remote then
        pcall(function()
            remote:FireServer()
        end)
        return
    end
    local lobby = Workspace:FindFirstChild("LobbyFolder")
    if lobby then
        if not triggerInteractable(lobby:FindFirstChild("DuelsSign")) then
            triggerInteractable(lobby:FindFirstChild("RotatingQueue"))
        end
    end
end

local function claimFreeRewardsAction()
    local remote = findRemoteByName("ClaimFreeRewards")
    if remote then
        pcall(function()
            remote:FireServer()
        end)
        return
    end
    local lobby = Workspace:FindFirstChild("LobbyFolder")
    if lobby then
        triggerInteractable(lobby:FindFirstChild("FreeRewards"))
    end
end

local function returnToLobbySpawn()
    local hrp = getHRP()
    if not hrp then
        return
    end
    local lobby = Workspace:FindFirstChild("LobbyFolder")
    local spawnPart = (lobby and lobby:FindFirstChildWhichIsA("SpawnLocation", true))
        or Workspace:FindFirstChildWhichIsA("SpawnLocation", true)
    if spawnPart and spawnPart:IsA("BasePart") then
        pcall(function()
            hrp.CFrame = spawnPart.CFrame + Vector3.new(0, 3, 0)
        end)
    end
end

local function getEnemyPart(character)
    if not character then
        return nil
    end
    local hum = character:FindFirstChildOfClass("Humanoid")
    if hum and hum.Health <= 0 then
        return nil
    end
    if Config.TargetPartName == "Head" then
        local head = character:FindFirstChild("Head")
        if head and head:IsA("BasePart") then
            return head
        end
    end
    local preferred = character:FindFirstChild(Config.TargetPartName)
    if preferred and preferred:IsA("BasePart") then
        return preferred
    end
    local head = character:FindFirstChild("Head")
    if head and head:IsA("BasePart") then
        return head
    end
    local hrp = character:FindFirstChild("HumanoidRootPart")
    return (hrp and hrp:IsA("BasePart")) and hrp or nil
end

local function getPredictedAimPosition(part, camPos)
    local basePos = part.Position
    if not Config.LeadPrediction or Config.LeadFactor <= 0 then
        return basePos
    end
    local vel = part.AssemblyLinearVelocity
    if vel.Magnitude < 1.5 then
        return basePos
    end
    local dist = (basePos - camPos).Magnitude
    local leadTime = math.clamp((dist / 450) * Config.LeadFactor * 6.5, 0, 0.22)
    return basePos + (vel * leadTime)
end

local function isVisible(origin, targetPos, targetChar)
    if not Config.WallCheck then
        return true
    end
    local ignore = { targetChar }
    if LocalPlayer.Character then
        table.insert(ignore, LocalPlayer.Character)
    end
    local whitelist = Workspace:FindFirstChild("RaycastWhitelist")
    if whitelist then
        table.insert(ignore, whitelist)
    end
    sharedRayParams.FilterDescendantsInstances = ignore
    return Workspace:Raycast(origin, targetPos - origin, sharedRayParams) == nil
end

local function getAimScreenPos(camera)
    if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
        return Vector2.new(camera.ViewportSize.X * 0.5, camera.ViewportSize.Y * 0.5)
    end
    return UserInputService:GetMouseLocation()
end

local function collectEnemyTargets()
    local results = {}

    for _, player in ipairs(Players:GetPlayers()) do
        if isEnemyPlayer(player) and player.Character then
            local char = player.Character
            if not isDummyOrNonEnemyName(char.Name) then
                local hum = char:FindFirstChildOfClass("Humanoid")
                local anchor = char:FindFirstChild("HumanoidRootPart")
                    or char:FindFirstChild("Head")
                    or char:FindFirstChildWhichIsA("BasePart")
                if anchor and anchor:IsA("BasePart") and hum and hum.Health > 0 and hum.MaxHealth > 0 then
                    local hpNow = math.max(0, math.floor(hum.Health + 0.5))
                    local hpMax = math.max(1, math.floor(hum.MaxHealth + 0.5))
                    table.insert(results, {
                        key = "plr_" .. tostring(player.UserId),
                        labelText = string.format("%s [%d/%d HP]", player.DisplayName, hpNow, hpMax),
                        char = char,
                        anchor = anchor,
                    })
                end
            end
        end
    end

    return results
end

local function updateEnemyLocations(camera)
    if not Config.Running or not Config.ShowEnemyLocations then
        hideAllEnemyVisuals()
        return
    end

    local now = os.clock()
    if now - lastEspUpdate < 0.03 then
        return
    end
    lastEspUpdate = now

    overlayGui.Enabled = true
    local camPos = camera.CFrame.Position
    local vp = camera.ViewportSize
    local activeKeys = {}

    for _, entry in ipairs(collectEnemyTargets()) do
        activeKeys[entry.key] = true

        local hl = getOrCreateEnemyHighlight(entry.key, entry.char)
        hl.FillColor = RED_FILL
        hl.OutlineColor = RED_OUTLINE
        hl.Enabled = true

        local lbl = getOrCreateEspLabel(entry.key)
        lbl.BackgroundColor3 = RED_BG
        lbl.TextColor3 = RED_TEXT

        local distStuds = math.floor((entry.anchor.Position - camPos).Magnitude + 0.5)
        local screenPos, onScreen = camera:WorldToViewportPoint(entry.anchor.Position + Vector3.new(0, 2.2, 0))

        if onScreen and screenPos.Z > 0 then
            local x = math.clamp(screenPos.X, 118, math.max(119, vp.X - 118))
            local y = math.clamp(screenPos.Y, 20, math.max(21, vp.Y - 20))
            lbl.Position = UDim2.fromOffset(x, y)
            lbl.Text = string.format("%s [%dm]", entry.labelText, distStuds)
            lbl.Visible = true
        else
            local rel = camera.CFrame:PointToObjectSpace(entry.anchor.Position)
            local angle = math.atan2(rel.Y, rel.X)
            local cx = vp.X * 0.5 + math.cos(angle) * (vp.X * 0.42)
            local cy = vp.Y * 0.5 - math.sin(angle) * (vp.Y * 0.38)
            lbl.Position = UDim2.fromOffset(
                math.clamp(cx, 122, math.max(123, vp.X - 122)),
                math.clamp(cy, 24, math.max(25, vp.Y - 24))
            )
            lbl.Text = string.format("<< %s [%dm] >>", entry.labelText, distStuds)
            lbl.Visible = true
        end
    end

    for key in pairs(espLabels) do
        if not activeKeys[key] then
            removeEnemyVisualFor(key)
        end
    end
    for key in pairs(espHighlights) do
        if not activeKeys[key] then
            removeEnemyVisualFor(key)
        end
    end
end

local function getClosestEnemyOnScreen()
    local camera = Workspace.CurrentCamera
    if not camera then
        return nil, nil
    end

    local aimPos = getAimScreenPos(camera)
    local camPos = camera.CFrame.Position

    local bestPlayer = nil
    local bestPart = nil
    local bestScore = math.huge

    for _, player in ipairs(Players:GetPlayers()) do
        if isEnemyPlayer(player) then
            local char = player.Character
            local hum = char and char:FindFirstChildOfClass("Humanoid")
            local part = getEnemyPart(char)
            if char and (not hum or hum.Health > 0) and part then
                local worldDist = (part.Position - camPos).Magnitude
                if worldDist <= Config.MaxDistance then
                    local screenPos, onScreen = camera:WorldToViewportPoint(part.Position)
                    if onScreen and screenPos.Z > 0 then
                        local distPx = (Vector2.new(screenPos.X, screenPos.Y) - aimPos).Magnitude
                        if distPx <= Config.FovRadiusPx and isVisible(camPos, part.Position, char) then
                            local hpRatio = (hum and hum.MaxHealth and hum.MaxHealth > 0) and math.clamp(hum.Health / hum.MaxHealth, 0.15, 1.0) or 1.0
                            local score = distPx * (0.7 + 0.3 * hpRatio)
                            if score < bestScore then
                                bestScore = score
                                bestPlayer = player
                                bestPart = part
                            end
                        end
                    end
                end
            end
        end
    end

    return bestPlayer, bestPart
end

local function startAutoQueueLoop()
    task.spawn(function()
        while Config.AutoQueue and Config.Running do
            joinQueueAction()
            task.wait(2.0)
        end
    end)
end

local function startAntiOobLoop()
    task.spawn(function()
        while Config.AntiOutOfBounds and Config.Running do
            local oob = Workspace:FindFirstChild("OutOfBoundsPart")
            local hrp = getHRP()
            if oob and oob:IsA("BasePart") and hrp then
                local threshold = (oob.Size.Magnitude * 0.5) + 12
                if (hrp.Position - oob.Position).Magnitude <= threshold then
                    returnToLobbySpawn()
                end
            end
            task.wait(0.2)
        end
    end)
end

local function startAutoClaimLoop()
    task.spawn(function()
        while Config.AutoClaimRewards and Config.Running do
            claimFreeRewardsAction()
            task.wait(5.0)
        end
    end)
end

local function safeCall(fn, ...)
    if type(fn) ~= "function" then
        return nil
    end
    local ok, res = pcall(fn, ...)
    return ok and res or nil
end

local glassUI = nil
local destroy
local destroyed = false

local function buildUI()
    if destroyed then return end
    local okUi, UI = pcall(function()
        local Library = (function()
-- ============================================================================
-- Reconnect Script Hub :: Liquid Glass UI Library (Single-File Bundle)
-- Inspired by MasterKPG/rust-glass (Apple Liquid Glass aesthetics & spring UI)
-- CoreGui / gethui() safe • Reconnect Squircle Icons • Idle-zero CPU
-- ============================================================================

local __modules = {}
local __cache = {}
local function __load(name)
    if __cache[name] == nil then
        __cache[name] = __modules[name]()
    end
    return __cache[name]
end

__modules["Services"] = function()
    -- Reconnect Glass Hub :: Core Services & Executor Compatibility Layer
    -- Safely mounts into gethui() / CoreGui with cloneref & protectgui support.

    local Services = {}

    local cloneref = (typeof(cloneref) == "function" and cloneref)
        or (typeof(clonereference) == "function" and clonereference)
        or function(inst) return inst end

    local function safeGetService(name)
        local ok, svc = pcall(function()
            return cloneref(game:GetService(name))
        end)
        if ok then
            return svc
        end
        return game:GetService(name)
    end

    Services.Players = safeGetService("Players")
    Services.RunService = safeGetService("RunService")
    Services.UserInputService = safeGetService("UserInputService")
    Services.TweenService = safeGetService("TweenService")
    Services.HttpService = safeGetService("HttpService")
    Services.Lighting = safeGetService("Lighting")
    Services.Stats = safeGetService("Stats")
    Services.TeleportService = safeGetService("TeleportService")
    Services.GuiService = safeGetService("GuiService")
    Services.TextService = safeGetService("TextService")
    Services.VirtualUser = safeGetService("VirtualUser")
    Services.Workspace = safeGetService("Workspace")

    function Services.GetGlobalEnv()
        if typeof(getgenv) == "function" then
            local ok, env = pcall(getgenv)
            if ok and typeof(env) == "table" then
                return env
            end
        end
        return _G
    end

    function Services.GetExecutorName()
        if typeof(identifyexecutor) == "function" then
            local ok, name, ver = pcall(identifyexecutor)
            if ok and name then
                return ver and (tostring(name) .. " " .. tostring(ver)) or tostring(name)
            end
        end
        if typeof(getexecutorname) == "function" then
            local ok, name = pcall(getexecutorname)
            if ok and name then
                return tostring(name)
            end
        end
        return "Roblox Client"
    end

    function Services.ProtectGui(gui)
        if typeof(protectgui) == "function" then
            pcall(protectgui, gui)
        elseif typeof(syn) == "table" and typeof(syn.protect_gui) == "function" then
            pcall(syn.protect_gui, gui)
        end
    end

    function Services.GetGuiParent()
        if typeof(gethui) == "function" then
            local ok, hui = pcall(gethui)
            if ok and hui then
                return hui
            end
        end

        local okCore, coreGui = pcall(function()
            return cloneref(game:GetService("CoreGui"))
        end)
        if okCore and coreGui then
            -- Verify we can actually parent to CoreGui (Studio local scripts cannot)
            local test = Instance.new("Folder")
            local canParent = pcall(function()
                test.Parent = coreGui
            end)
            test:Destroy()
            if canParent then
                return coreGui
            end
        end

        local lp = Services.Players.LocalPlayer
        if lp then
            return lp:WaitForChild("PlayerGui")
        end
        return nil
    end

    function Services.CreateProtectedScreenGui(title)
        local gui = Instance.new("ScreenGui")
        local guidOk, guid = pcall(function()
            return Services.HttpService:GenerateGUID(false)
        end)
        gui.Name = (title or "ReconnectGlass") .. "_" .. (guidOk and string.sub(guid, 1, 8) or tostring(math.random(10000, 99999)))
        gui.IgnoreGuiInset = true
        gui.ResetOnSpawn = false
        gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
        gui.DisplayOrder = 999999
        Services.ProtectGui(gui)
        gui.Parent = Services.GetGuiParent()
        return gui
    end

    function Services.SetClipboard(text)
        local fn = setclipboard or toclipboard or (Clipboard and Clipboard.set)
        if typeof(fn) == "function" then
            return pcall(fn, tostring(text))
        end
        return false
    end

    function Services.CanFileIO()
        return typeof(writefile) == "function" and typeof(readfile) == "function" and typeof(isfile) == "function"
    end

    function Services.SafeWriteFile(path, content)
        if typeof(writefile) ~= "function" then
            return false
        end
        if typeof(isfolder) == "function" and typeof(makefolder) == "function" then
            local folder = string.match(path, "^(.+)/[^/]+$")
            if folder and not isfolder(folder) then
                pcall(makefolder, folder)
            end
        end
        return pcall(writefile, path, content)
    end

    function Services.SafeReadFile(path)
        if typeof(readfile) ~= "function" or typeof(isfile) ~= "function" then
            return nil
        end
        local existsOk, exists = pcall(isfile, path)
        if not existsOk or not exists then
            return nil
        end
        local ok, data = pcall(readfile, path)
        return ok and data or nil
    end

    function Services.GetViewportSize()
        local cam = Services.Workspace.CurrentCamera
        if cam then
            return cam.ViewportSize
        end
        return Vector2.new(1280, 720)
    end

    function Services.IsMobile()
        local touch = Services.UserInputService.TouchEnabled
        local keyboard = Services.UserInputService.KeyboardEnabled
        local vp = Services.GetViewportSize()
        if touch and not keyboard then
            return true
        end
        return touch and (vp.X < 900 or vp.Y < 500)
    end

    function Services.WaitForGame(bypassCharacter)
        if not game:IsLoaded() then
            game.Loaded:Wait()
        end
        local lp = Services.Players.LocalPlayer
        while not lp do
            task.wait()
            lp = Services.Players.LocalPlayer
        end
        if not bypassCharacter then
            if not lp.Character then
                lp.CharacterAdded:Wait()
            end
        end
        return lp
    end

    return Services
end

__modules["Spring"] = function()
    -- Reconnect Glass Hub :: Interruptible Spring Physics Engine
    -- Inspired by MasterKPG/rust-glass:
    --   "All motion runs on springs, so it can be interrupted at any time
    --    and looks the same at any frame rate."
    --   "An idle window uses no CPU."

    local Spring = {}
    Spring.__index = Spring

    local activeSprings = {}
    local activeCount = 0
    local connection = nil
    local runServiceRef = nil
    local reducedMotion = false
    local lastStepMs = 0

    local EPSILON_POS = 0.0008
    local EPSILON_VEL = 0.001

    local function stepNumber(pos, vel, target, stiffness, damping, dt)
        -- Semi-implicit Euler with sub-stepping for high-stiffness frame-rate independence
        local steps = dt > 0.016 and 2 or 1
        local h = dt / steps
        for _ = 1, steps do
            local force = (target - pos) * stiffness - vel * damping
            vel = vel + force * h
            pos = pos + vel * h
        end
        if math.abs(target - pos) < EPSILON_POS and math.abs(vel) < EPSILON_VEL then
            return target, 0, true
        end
        return pos, vel, false
    end

    local function ensureLoop()
        if connection or not runServiceRef then
            return
        end
        connection = runServiceRef.RenderStepped:Connect(function(rawDt)
            if activeCount <= 0 then
                if connection then
                    connection:Disconnect()
                    connection = nil
                end
                lastStepMs = 0
                return
            end

            local t0 = os.clock()
            local dt = math.clamp(rawDt, 0.001, 0.05)

            local toDeactivate = nil
            for sp in pairs(activeSprings) do
                local done = sp:_step(dt)
                if done then
                    toDeactivate = toDeactivate or {}
                    table.insert(toDeactivate, sp)
                end
            end

            if toDeactivate then
                for i = 1, #toDeactivate do
                    local sp = toDeactivate[i]
                    if activeSprings[sp] then
                        activeSprings[sp] = nil
                        activeCount = math.max(0, activeCount - 1)
                    end
                end
            end

            lastStepMs = (os.clock() - t0) * 1000

            if activeCount <= 0 and connection then
                connection:Disconnect()
                connection = nil
            end
        end)
    end

    function Spring.Init(runService)
        runServiceRef = runService
    end

    function Spring.SetReducedMotion(enabled)
        reducedMotion = enabled and true or false
    end

    function Spring.GetReducedMotion()
        return reducedMotion
    end

    function Spring.GetStats()
        return {
            activeSprings = activeCount,
            lastStepMs = lastStepMs,
        }
    end

    function Spring.CleanupAll()
        table.clear(activeSprings)
        activeCount = 0
        if connection then
            connection:Disconnect()
            connection = nil
        end
    end

    -- Create a numeric or Color3 spring.
    -- Presets:
    --   snappy: stiffness 420, damping 30
    --   liquid: stiffness 260, damping 21  (gentle liquid overshoot)
    --   soft:   stiffness 180, damping 24
    function Spring.new(initial, stiffness, damping, onUpdate)
        local self = setmetatable({}, Spring)
        self.kind = typeof(initial) == "Color3" and "Color3" or "number"
        self.stiffness = stiffness or 300
        self.damping = damping or 24
        self.onUpdate = onUpdate
        self.alive = true

        if self.kind == "Color3" then
            self.r, self.g, self.b = initial.R, initial.G, initial.B
            self.vr, self.vg, self.vb = 0, 0, 0
            self.tr, self.tg, self.tb = initial.R, initial.G, initial.B
            self.value = initial
            self.target = initial
        else
            self.value = initial or 0
            self.velocity = 0
            self.target = self.value
        end

        return self
    end

    function Spring:SetTarget(target, instant)
        if not self.alive then
            return
        end
        self.target = target

        if instant or reducedMotion then
            self:Snap(target)
            return
        end

        if self.kind == "Color3" then
            self.tr, self.tg, self.tb = target.R, target.G, target.B
        end

        if not activeSprings[self] then
            activeSprings[self] = true
            activeCount = activeCount + 1
            ensureLoop()
        end
    end

    function Spring:Impulse(v)
        if not self.alive or reducedMotion then
            return
        end
        if self.kind == "number" then
            self.velocity = self.velocity + v
            if not activeSprings[self] then
                activeSprings[self] = true
                activeCount = activeCount + 1
                ensureLoop()
            end
        end
    end

    function Spring:Snap(val)
        if not self.alive then
            return
        end
        self.target = val
        if self.kind == "Color3" then
            self.r, self.g, self.b = val.R, val.G, val.B
            self.tr, self.tg, self.tb = val.R, val.G, val.B
            self.vr, self.vg, self.vb = 0, 0, 0
            self.value = val
        else
            self.value = val
            self.velocity = 0
        end

        if activeSprings[self] then
            activeSprings[self] = nil
            activeCount = math.max(0, activeCount - 1)
        end

        if self.onUpdate then
            self.onUpdate(self.value, 0)
        end
    end

    function Spring:_step(dt)
        if not self.alive then
            return true
        end

        if self.kind == "Color3" then
            local r, vr, dr = stepNumber(self.r, self.vr, self.tr, self.stiffness, self.damping, dt)
            local g, vg, dg = stepNumber(self.g, self.vg, self.tg, self.stiffness, self.damping, dt)
            local b, vb, db = stepNumber(self.b, self.vb, self.tb, self.stiffness, self.damping, dt)
            self.r, self.g, self.b = r, g, b
            self.vr, self.vg, self.vb = vr, vg, vb
            self.value = Color3.new(math.clamp(r, 0, 1), math.clamp(g, 0, 1), math.clamp(b, 0, 1))
            if self.onUpdate then
                self.onUpdate(self.value, math.abs(vr) + math.abs(vg) + math.abs(vb))
            end
            return dr and dg and db
        else
            local p, v, done = stepNumber(self.value, self.velocity, self.target, self.stiffness, self.damping, dt)
            self.value = p
            self.velocity = v
            if self.onUpdate then
                self.onUpdate(p, v)
            end
            return done
        end
    end

    function Spring:Destroy()
        self.alive = false
        self.onUpdate = nil
        if activeSprings[self] then
            activeSprings[self] = nil
            activeCount = math.max(0, activeCount - 1)
        end
    end

    return Spring
end

__modules["Theme"] = function()
    -- Reconnect Glass Hub :: Liquid Glass Material & Appearance Theme Engine
    -- Tuned directly to MasterKPG/rust-glass screenshots (sliders.jpg, settings.jpg, lab-clear.jpg, buttons.jpg)
    --   Appearance: "Auto" | "Light" | "Dark"
    --   Material Presets: "Regular" | "Clear" | "Thick" | "Lens"

    local Theme = {}

    Theme.Presets = {
        Regular = {
            Name = "Regular",
            GlassTint = 0.44,       -- Rich smoked Liquid Glass window
            RimIntensity = 0.72,    -- Crisp lit top-left -> quiet sides -> soft bottom-right rim
            RimThickness = 1.1,
            SheenIntensity = 0.56,  -- Smooth diagonal liquid sheen
            Dispersion = 0.45,      -- Subtle cyan/violet chromatic prism edge
            NoiseOpacity = 0.035,   -- Ultra-subtle anti-banding micro-grain
            AcrylicBlur = false,    -- OFF by default (3D Brick part has sharp rectangular corners!)
            BlurEnabled = true,     -- Smooth full-viewport GPU Lighting.BlurEffect (works on Mobile + PC!)
            BlurAmount = 14,
            CornerRadius = 22,
            CardRadius = 14,
            ShadowAlpha = 0.54,
            Parallax = 0.55,
        },
        Clear = {
            Name = "Clear",
            GlassTint = 0.16,
            RimIntensity = 0.88,
            RimThickness = 1.2,
            SheenIntensity = 0.76,
            Dispersion = 0.70,
            NoiseOpacity = 0.025,
            AcrylicBlur = false,
            BlurEnabled = true,
            BlurAmount = 10,
            CornerRadius = 24,
            CardRadius = 15,
            ShadowAlpha = 0.40,
            Parallax = 0.80,
        },
        Thick = {
            Name = "Thick",
            GlassTint = 0.76,
            RimIntensity = 0.52,
            RimThickness = 1.0,
            SheenIntensity = 0.36,
            Dispersion = 0.28,
            NoiseOpacity = 0.045,
            AcrylicBlur = false,
            BlurEnabled = true,
            BlurAmount = 20,
            CornerRadius = 20,
            CardRadius = 14,
            ShadowAlpha = 0.66,
            Parallax = 0.35,
        },
        Lens = {
            Name = "Lens",
            GlassTint = 0.06,
            RimIntensity = 1.00,
            RimThickness = 1.3,
            SheenIntensity = 0.90,
            Dispersion = 0.92,
            NoiseOpacity = 0.02,
            AcrylicBlur = false,
            BlurEnabled = true,
            BlurAmount = 8,
            CornerRadius = 26,
            CardRadius = 16,
            ShadowAlpha = 0.34,
            Parallax = 1.00,
        },
    }

    Theme.Accents = {
        Blue   = Color3.fromRGB(10, 132, 255),
        Cyan   = Color3.fromRGB(34, 211, 238),
        Green  = Color3.fromRGB(48, 209, 88),
        Orange = Color3.fromRGB(255, 159, 10),
        Purple = Color3.fromRGB(191, 90, 242),
        Pink   = Color3.fromRGB(255, 55, 95),
        Teal   = Color3.fromRGB(64, 200, 224),
        Red    = Color3.fromRGB(255, 69, 58),
    }

    local DarkPalette = {
        Mode = "Dark",
        -- Deep obsidian smoked glass (matches rust-glass dark mode screenshots)
        SidebarBg         = Color3.fromRGB(18, 20, 26),
        SidebarGradTop    = Color3.fromRGB(40, 44, 56),
        SidebarGradBot    = Color3.fromRGB(14, 16, 22),
        CanvasBg          = Color3.fromRGB(14, 16, 22),
        CardBg            = Color3.fromRGB(20, 22, 28),
        CardGradTop       = Color3.fromRGB(34, 38, 48),
        CardGradBot       = Color3.fromRGB(16, 18, 23),
        PillBg            = Color3.fromRGB(36, 40, 50),
        PillActiveBg      = Color3.fromRGB(165, 174, 192),
        TrackOff          = Color3.fromRGB(115, 120, 132),
        Divider           = Color3.fromRGB(255, 255, 255),
        DividerTrans      = 0.90,
        -- Text
        TextPrimary       = Color3.fromRGB(248, 250, 255),
        TextSecondary     = Color3.fromRGB(186, 194, 208),
        TextMuted         = Color3.fromRGB(134, 142, 158),
        TextOnAccent      = Color3.fromRGB(255, 255, 255),
        -- Specular glass optical colors
        RimLight          = Color3.fromRGB(255, 255, 255),
        RimChromaticA     = Color3.fromRGB(130, 220, 255),
        RimChromaticB     = Color3.fromRGB(204, 165, 255),
        SheenColor        = Color3.fromRGB(255, 255, 255),
        ShadowColor       = Color3.fromRGB(0, 0, 0),
        -- Unified Liquid Glass hierarchy (Window Shell -> Inner Cards -> Recessed Controls)
        SidebarTransClear = 0.64,
        SidebarTransTint  = 0.18,
        CardTransClear    = 0.74,
        CardTransTint     = 0.42,
        ControlTransClear = 0.78,
        ControlTransTint  = 0.54,
        PopoverTrans      = 0.18,
    }

    local LightPalette = {
        Mode = "Light",
        SidebarBg         = Color3.fromRGB(245, 247, 252),
        SidebarGradTop    = Color3.fromRGB(255, 255, 255),
        SidebarGradBot    = Color3.fromRGB(228, 234, 246),
        CanvasBg          = Color3.fromRGB(242, 245, 250),
        CardBg            = Color3.fromRGB(252, 253, 255),
        CardGradTop       = Color3.fromRGB(255, 255, 255),
        CardGradBot       = Color3.fromRGB(238, 242, 250),
        PillBg            = Color3.fromRGB(255, 255, 255),
        PillActiveBg      = Color3.fromRGB(255, 255, 255),
        TrackOff          = Color3.fromRGB(172, 178, 190),
        Divider           = Color3.fromRGB(20, 26, 38),
        DividerTrans      = 0.90,
        TextPrimary       = Color3.fromRGB(16, 20, 28),
        TextSecondary     = Color3.fromRGB(70, 78, 94),
        TextMuted         = Color3.fromRGB(112, 120, 136),
        TextOnAccent      = Color3.fromRGB(255, 255, 255),
        RimLight          = Color3.fromRGB(255, 255, 255),
        RimChromaticA     = Color3.fromRGB(150, 215, 255),
        RimChromaticB     = Color3.fromRGB(235, 198, 255),
        SheenColor        = Color3.fromRGB(255, 255, 255),
        ShadowColor       = Color3.fromRGB(18, 26, 44),
        SidebarTransClear = 0.48,
        SidebarTransTint  = 0.12,
        CardTransClear    = 0.56,
        CardTransTint     = 0.24,
        ControlTransClear = 0.62,
        ControlTransTint  = 0.30,
        PopoverTrans      = 0.10,
    }

    Theme.State = {
        Appearance = "Dark",
        ResolvedMode = "Dark",
        Preset = "Regular",
        Accent = Theme.Accents.Cyan, -- Reconnect Electric Cyan (#22D3EE) matching reconnect_user_dashboard!
        GlassTint = 0.44,
        RimIntensity = 0.72,
        RimThickness = 1.1,
        SheenIntensity = 0.56,
        Dispersion = 0.45,
        NoiseOpacity = 0.035,
        AcrylicBlur = false,      -- OFF by default (avoids sharp 3D Brick rectangle behind rounded corners)
        BlurEnabled = true,       -- Smooth full-viewport GPU Lighting.BlurEffect (works cleanly on Mobile & PC)
        BlurAmount = 14,
        CornerRadius = 22,
        CardRadius = 14,
        ShadowAlpha = 0.54,
        Parallax = 0.55,
        ReducedTransparency = false,
        ReducedMotion = false,
        IncreaseContrast = false,
        UIScale = 1.0,
    }

    local listeners = {}

    local function lerp(a, b, t)
        return a + (b - a) * t
    end

    function Theme.ResolveAutoMode(lighting)
        if not lighting then
            return "Dark"
        end
        local okClock, clockTime = pcall(function() return lighting.ClockTime end)
        local okBright, brightness = pcall(function() return lighting.Brightness end)
        if okClock and okBright then
            if clockTime >= 7.5 and clockTime <= 17.5 and brightness >= 1.6 then
                return "Light"
            end
        end
        return "Dark"
    end

    function Theme.GetPalette()
        if Theme.State.ResolvedMode == "Light" then
            return LightPalette
        end
        return DarkPalette
    end

    function Theme.GetSurfaceTransparency(role)
        local pal = Theme.GetPalette()
        local tint = Theme.State.ReducedTransparency and 0.96 or math.clamp(Theme.State.GlassTint, 0, 1)
        if role == "Sidebar" then
            return lerp(pal.SidebarTransClear, pal.SidebarTransTint, tint)
        elseif role == "Card" then
            return lerp(pal.CardTransClear, pal.CardTransTint, tint)
        elseif role == "Control" or role == "Pill" then
            return lerp(pal.ControlTransClear, pal.ControlTransTint, tint)
        elseif role == "Lens" then
            return Theme.State.ReducedTransparency and 0.28 or lerp(0.88, 0.72, tint)
        elseif role == "Popover" then
            return Theme.State.ReducedTransparency and 0.06 or pal.PopoverTrans
        end
        return lerp(0.62, 0.20, tint)
    end

    -- Exact glassmorphism skill Section 2 specular edge curve:
    -- Lit top-left corner (0.20) -> fades completely along flat sides (0.94 at 40%-60%) -> soft bottom-right bounce (0.58)!
    function Theme.GetRimSequence()
        local pal = Theme.GetPalette()
        local intensity = math.clamp(Theme.State.RimIntensity, 0, 1)
        if Theme.State.IncreaseContrast then
            intensity = math.clamp(intensity + 0.25, 0, 1)
        end

        local litCorner = lerp(0.88, pal.Mode == "Light" and 0.06 or 0.20, intensity)
        local quietSide = lerp(0.98, pal.Mode == "Light" and 0.86 or 0.95, intensity)
        local bounceCorner = lerp(0.94, pal.Mode == "Light" and 0.44 or 0.58, intensity)

        local transSeq = NumberSequence.new({
            NumberSequenceKeypoint.new(0.00, litCorner),
            NumberSequenceKeypoint.new(0.36, quietSide),
            NumberSequenceKeypoint.new(0.64, quietSide),
            NumberSequenceKeypoint.new(1.00, bounceCorner),
        })

        local disp = math.clamp(Theme.State.Dispersion, 0, 1)
        local cStart = pal.RimLight:Lerp(pal.RimChromaticA, disp * 0.48)
        local cMid = pal.RimLight
        local cEnd = pal.RimLight:Lerp(pal.RimChromaticB, disp * 0.42)

        local colorSeq = ColorSequence.new({
            ColorSequenceKeypoint.new(0.00, cStart),
            ColorSequenceKeypoint.new(0.50, cMid),
            ColorSequenceKeypoint.new(1.00, cEnd),
        })

        return colorSeq, transSeq
    end

    function Theme.GetSheenSequence()
        local sheen = math.clamp(Theme.State.SheenIntensity, 0, 1)
        local pal = Theme.GetPalette()
        local topAlpha = lerp(0.99, pal.Mode == "Light" and 0.42 or 0.78, sheen)
        local midAlpha = lerp(1.00, pal.Mode == "Light" and 0.86 or 0.96, sheen)
        local botAlpha = lerp(1.00, pal.Mode == "Light" and 0.78 or 0.92, sheen)

        return NumberSequence.new({
            NumberSequenceKeypoint.new(0.00, topAlpha),
            NumberSequenceKeypoint.new(0.26, midAlpha),
            NumberSequenceKeypoint.new(0.74, 0.99),
            NumberSequenceKeypoint.new(1.00, botAlpha),
        })
    end

    function Theme.Subscribe(fn)
        table.insert(listeners, fn)
        return function()
            for i = #listeners, 1, -1 do
                if listeners[i] == fn then
                    table.remove(listeners, i)
                    break
                end
            end
        end
    end

    function Theme.Emit()
        for i = 1, #listeners do
            local fn = listeners[i]
            if fn then
                pcall(fn, Theme.State, Theme.GetPalette())
            end
        end
    end

    function Theme.ApplyPreset(presetName)
        local p = Theme.Presets[presetName]
        if not p then return end
        Theme.State.Preset = p.Name
        Theme.State.GlassTint = p.GlassTint
        Theme.State.RimIntensity = p.RimIntensity
        Theme.State.RimThickness = p.RimThickness
        Theme.State.SheenIntensity = p.SheenIntensity
        Theme.State.Dispersion = p.Dispersion
        Theme.State.NoiseOpacity = p.NoiseOpacity
        Theme.State.BlurAmount = p.BlurAmount
        Theme.State.CornerRadius = p.CornerRadius
        Theme.State.CardRadius = p.CardRadius
        Theme.State.ShadowAlpha = p.ShadowAlpha
        Theme.State.Parallax = p.Parallax
        Theme.Emit()
    end

    function Theme.SetAppearance(mode, lighting)
        Theme.State.Appearance = mode
        if mode == "Auto" then
            Theme.State.ResolvedMode = Theme.ResolveAutoMode(lighting)
        elseif mode == "Light" or mode == "Dark" then
            Theme.State.ResolvedMode = mode
        end
        Theme.Emit()
    end

    function Theme.Set(key, value)
        if Theme.State[key] ~= value then
            Theme.State[key] = value
            Theme.Emit()
        end
    end

    function Theme.ClearListeners()
        table.clear(listeners)
    end

    return Theme
end

__modules["EmbeddedIcons"] = function()
    -- Auto-generated by icons/generate_icons.py
    -- 77 Reconnect solid-squircle 48x48 pure-white RGBA PNGs (base64) for instant getcustomasset() rendering.
    return {
        
        
        
        
        ["check"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAACeElEQVR42u2ZvW7UQBSFj+0lBR0gim0QFRFUJIJASBSoeAAaSkRNScETIZGCmgdAogMJgRBIgZAlrDbhR7TA2h8Fd8TI8nrttVfriBlp5N3xaOZ8957x+CcCdJRLrCNeAkAACAABIAAEgK6USFJSV1NXABJJSEolZXV0xR2JfCrppKRNScsG4c51GiC2yF+R9ETSU0nPJN2vIl6SBCyq9uy4BXznb/nJv3Lbzsdl48QL9PxY0oakR5JO2P8lbx3csr5Z1yyUmMh1SduS+ia+5wmOJb2ptA4WZJtN4ItZJfVs89uOL4G+9Y3KxqwrILYazSA+seMasG9Cx554BzIALlXxfx2AqGJbGbhM2CAXbV/8R2ClqviqAJEXwZvAXeBMzhJVbLMOHBbYxmXhA7Cay1ZjgMjqcWAbyGyy92aFaZO5c5eBYYlt9r3xjtWxZtXo3/MmzLxJr5ZAuLaLwG6BbRzIJ8/zSd21VbXjQ5t8nIvcoW1EApYKbLMGjEpss2fZmUl8nQw8KEi/+30AXPdEuMW3agIn2WZo6yIP3zpABJwGnpdcPQ68TMiuJLsl/QdNbDPrVagPvCgR9cMycd6AJtnm85S1M5c14GxxFnhVIC71xH0rsc0I2Ghqm1l34qQAws9EViA4D9da5JvcSjiI1xMgsgLbDIFrbYufBcAXcA7YKYh4PvJfgRtt2qYpgA+xDLwr2aRGdufZeuSbAvh2uuBl4pdVJ35rnuKbAvjCVoC3XgZ2JuzQrdeohS80sT1FnZJ0x9oeS9rznr7m90qjpU9Mkb1dmNbWeum1NA6WicT+p9MexruWgfBuNAAEgAAQAAJAAPgvAf4Ap5cGGvzk6CoAAAAASUVORK5CYII=",
        
        
        
        ["close"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAACfklEQVR42u2ZO4sUQRDH/7NzF2hyPgJNNDIRH4H6XQRBMPZUDnfPQF0VH9/AzI9ifJjrgRjIBYKYCGKwKrczPwOrsWhmd28eu+tiFwxTTHdX17+q+lE1GaBVpp5WnBKABCABSAASgP8bwFqLsZkZAEllCwNmbWT0WkyMpMImzhvKKFvKaOSBzCY8IumspG+S3tt3GbBZ42UyzkvakPRR0hfnjYMTUOfp2fscsMMf+g70XXs2ZXzmZDwEfpiMd8Bl+57X0amu8hlwzCn/i7/0fAYIr/wLG1MCP43fAY5G/ToFECxzxSbcNwUKYByBWItAZPZN1gcbU5iMMTACLkSe7twDAk4Dn50SwZKl8Y8qlAj844r+QcYn4NQ8AXgvXHfWK5xSgR+6/mHM0NoKp3zh3jfMU3NbA7E1N50lyykgJilfuv6bdS3fBoCf6JaFQBlZMyh51x4m9BkDN5sq3wZABqwbv1UR156f1rZlMtZnbL+dA5DbbWTnQKz0JAp9+pEMLQOAd/32DGt7ftAmbLoG4MPpXoWlY77fNmz8s4zrdN6ptCWF0Pa/EkJhAQ5qLuJy2YvYx/1gFbfR4Prb7oBqcpAVyzjI8jleJfJ5AwgTXHPKVCn/4ICXudJdKa4uIqERcAL44HKCOK6HU67TTyr6BxlvgeOLyAcuWha1XxH/T2smNGOTMwa+AmfmDSCklG8qUspnLgQmpZR5lFJ6euV2o2xeayBY5hLw2iYeAfdrJPWh/Q6wa5nYS2CjyW6UNfjFFEofh60sMpK0W6Os4mWclHRI0l7j6lrDf2S5FaTiIlVTGXXAdwKgy9JiUJxFeiBVpxOABCABSAASgASgC/oN8QQCfvtE0WAAAAAASUVORK5CYII=",
        
        
        
        
        
        
        
        
        
        ["explore"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADuklEQVR42u2ZPYgUSRTHfzUz7p6Lh4pgcMeBimi4gYEaiGaCJqJ44Me5ICgYCBqZKWYXGogaqJEGBuKaLZjcBQqHxyEqBq6IybmIkajr6k733+QVFH0zXVWzs7cuTsGjZ7rrvVev6338X7WTxGIeDRb5GBgwMOB7N6CVMdeZwa7LcwGlXXuRVxplDZeYRl3mwpSw82UfdCXtQBMogDXAb8BmYLkp8W/vI/AIuAE8DXjq5K0ETgFb7P8EcBmYjRhY2Xepjpxd90l6o/h4L+lkhTekhl3XSnrUgX9C0ooa/v9QyuLXS3prCkpJhaR2BypszmdJ2zosohks/pnNLQLesmKECwzuyQCv8Pdg8bHhjbhtvK2KIT9L+tvmtDvwz9r1pqRh46vdiUYkGAFGzd9TAsvPWxv4sQ/KEYuRTUDbYqFTTLaBg8ClftWBHzMygzMaApaaAT5RnAd2WMC2IomlBI4CY6a3MRcDeoWrnq8NDAO7gh1J3cnDsXX+X5W4UXHL1BfQ/BagRAv4BPxjBpQZVfpezAvmy4VCHl/QzgCTZlBRw9u2df0JXKjIyDLAL+J5xvZ7PPQWmA4C0gGvgb3AK3ONTjvhA/w+cMBkuF5dyBtwN5hbGJVdqGnz7gQALfTnp8Bu4EVFXhHwPwD2A1P2X3OFEk7SuaBIxcY1SUMRKLFB0uMuUGJVZW4tpaBRXwO2A6cN1P1QmTML/AtcAcYTweFyi4udxn8LuJgL5lwPpxItU14GhWvaMk0qJO4bnM4xoBH4rWoqaJkprwxiscjNei1YkDa2YemyrAR79ouYLxdKGUsN4CnAO+/MMOajI9thHVS3IH5tHdV4Fz/29/YAJ4CfgCWVOTNWJy4Af0Q6u6yO7HxGGr1aI+96oozCdEY7s5TFb5U0EzQhRRcKG5Rfg1zu8/n+4HmKnBlJm2NGNBKq9JjB4bDSdqJmkEWOVQIW4Lg9KxLklKYzCqdbCR3ZuoyOzPOtNv/2ATlk91wGGBSwMYbDUtDoSIZiFwT+kmAhQwG2z5E10o9+oB8fEDRffN/F4a7rUbbrs4yeC9mHyjFiSvB9scrsX9Anu6eM0w2Zbuba0DwMIEPqscpkANI8AJzsQc7DaCwkFLJfJE1VjgLrjhanJW2qNETYvekMOVOmu7aQpUKJMTvzjI1ZSWc7KPW/zwbHh3Xjs6QjKVAiBY36CrsOOBQ5Xr8JPOkCwvy9UWvYR4FlgYs4Q6N/mZyXKWDOLfbvxAvxiamvn6rc4Ev9wICBAQMDFnR8BWGiBrTR0UefAAAAAElFTkSuQmCC",
        
        
        
        
        
        
        
        ["gift"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAEE0lEQVR42u2ZS4tdRRDHf33m3hnGV6IjRkHELHwgUcQsAoJKTEAlC5OFuPYLCCLiVvwIbiQICYhuJBsXYhSH4AN1YRSMEI0Iio8EmUAcUe/Mvff83VRjU557ps+5Z+YmMAXFOf2qR3d1VXV3kMSVDAVXOGwrsK3AlNCbYuxcMgECxvbNgWDjg5VLG98YQksvVBhTL1SoqM8ZW1ffqQIpk/uAB4GdwFngbddPyYp45QLwJHAXcAn4FDjTShFJuRjse5Wko5Iu6D8YSvpc0mFJRTKmZxjLhaQj1neUjD8v6VVJi47XhthU+B2STiWMR5LWk3IpaVnSgYrxB21smfRfd4osG49sJZooUEh60xiNDZWUPZyQtN+UOVHR7sfH8hvGqzMFogk8brM3drMY/09K2ivpAUmvuTZZ3V7D9yvay0SRg473VAr07ftysuweViTd5MY9IulLSaclPezabpZ0sYJOpP2S4z0Rm8SBvvMs0f8H4Ffgd/vvmU//ENhn/YbmXQpruwCcB25IaJDQn+8yEsegM0jcYdom4B7gBWDBhC3tP8KC1Y1MuBeBu53wUZ4A/OMCXWs3GhI73C3ppwrbTeGMpKfM1XpaV0t6WtI3E2jE8o+Sbkv2QGhrQnF2R8B+YA/w9wbpwh7gLeAD4BNnGg8BBxz9/82nzf5hC2yn2q5ADEZL5jpXlQel8+seRjWr52FV0uuSrncyZXmhQtKCpOOJYMMJ/n6SoGsOR5ljx8YrwjFJ85MUqMqF5sxT7AM+s/9iBql3aViYLF8kstV6ISXJWpjhuaFIvvc62bIU2FWz2bYKIu9bmiiQLuHlcGWhpoEsav2b/Y9nKPzYZPh5kjXUxYGPgD+AHcCabaCt3sTzwIqLKVlxIEa/I5LOaXbwraRDdXGg7kgZI/GtwO4ObLeNM/ghMWW1ORPPzXgPbChDzqG+AK61jFIN7PfPhPGc0SgauM81o1F2cSvxCvCYEQsbmE2wjfcM8L3V3wkcB5YqUugqGgXwHvBsVxdbt5sQubALWEzKi5apXteAxndd3swNXG5SZzqFpd2lq/8LuKYBjUGXChQuN8nt2zWN1pe7s8iHQpcKDJg+n2maVw26UCAkG6qNEP7it4myZ3NWIleB03XRcBOyz2A8p1Yg+uSP7aDes2sTbZLgQ+OxbDfWRZt0umo2VoHn7QKrb3VDw9EEVIVwVf0inWC0fwGes0w4TKsAyZn4a7sWOQmsG7O+zVjEefsuORfdA250fSJGOmvAO8CjdqVS5ORhvQa5TbDN/ARwCLgfuMPRiCZ3CbiY1K8Ax+wxxKcjI+Ac8BXwbmL35Wa80IScY14Hvl+b9cin5AI32Ox1cR7oJw992opHvhyhNEVftuKZtSljbT90bytwGcK/Vay3dOpY0dIAAAAASUVORK5CYII=",
        
        ["home"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADEklEQVR42u2ZO2sVQRTHf7s3MWITrC1EYhqLqIWK4AMf0ZBWCNoqdrbW+QKCBD+BWNmJVRQJokZUUIl2RrERxUaIIPEm2f3bnIFhvdnn7JXgPbDM7OzsOf/zmDOvSBJbmWK2OA0UGCjQkIZaNEwHSL33xHsPRlELWSjOARqHViKkByIrU2AXMAPssbbPwF3gq9cvjOUkhXgiSbHVL0n6pL/po6SL1ie2fxrLDgW+Y/VZD/Ca96x77bPWtxNCiabgY6+c80Bu9PCA3zbXg0ffFXBW3ybpjgcy1eaUeorctn99Xn1TwFltVNJ9A7Su8rRm5T3jUdsTTSw/LmkxJ2SKKLFyUdJYXU9UBT9s5RFJyw3AZ8fFB+PpywiuwJCVk5K+Z0KhCTke3ySdzcgKpoCLzxlJK5kQCEGO14qkC1XGRJWYv+pZK1V4cjy7kq6UHRNFa6HIpvwzwLwtPdIWV7GOdxeYAh57GGov5nYA74CxlsFnlVgGJoDfdfcD7tsJA9+v/YOTMQ4cK5Ibl1hdTpsL+7n7d/KmM1hqKXDA6mlFAIkHJKlogNRkHmyiAEU/FwjvWOnXq25mhvu9pZQZZRVYAF5Y+1HgNLDd+kQV+PVNAQdsGbgGPMx8nwJuAXsrKtGXUwlnqV/AZQM/bKHTsfq8fVsNuaWMA+buCLgBPANGgHUbvInVR4CnwM2a46E1BWRW3gBeGrikR7/Evj23eieEF0JOTF2z9GZzhmvvFs2u//JkToH6DM5G60xkZVNjVMELUYh5oFvhlG/DBudQjqykwvzTDeGBJW+G3cxKqc2ypwxg10uhSabtnPVNcywcm8ylJh5wefqtBzIqCIvrwH7gS4++AnYDkyXCzRnsdQZLpQ2NAzVquXufl7/bJCfjPXAc+JmXvcpuKQ/bUmCnxyjNyfVFPKOccI6AH+apN4VH8iUPb5E0IWkh8GlEr9OJRyaLMoe/ZS84Ii8uzwMngUPAtoYrS/fvGvAKeAI88MabQt7QxG1cETWVVeeKKc6J4xD74LTtK6Z+eWGwFhooMFDgf1DgDwf2lA6rA0dcAAAAAElFTkSuQmCC",
        ["info"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADvElEQVR42u2Zz2tVRxTHP3deEgxof2ipS1HBUBqzqoI/AtVuhZD/oCtx1Z2UioRCF6V/QSkFoe1KRBDcqF2J0gpC6aKWarNoSUQa07QQI0mae7/dnIHhcu97M/fdmDzIgeG9e+/MnB9zzpkz38kkMcjkGHDaUWCraWgT5sxKv55kbdsq4IAOkANFjbDlPv1bq4Us5MzaefBuF7AbeM0UWQZeAKtBn459K7ZqBZwx9wKMAaeBY8AB4G1gv337C1gA/gQeAveAJxVzpZOkJq0T/D8r6XtJ84qneUm3JZ2pmTO6NRHe2e9RSdcl5YFguaR1SRvWcmv+eb2i/zVJ402VSOmcWUPStKTFkiC5pCLC+kXQ39NzSVMVfFpVwFv+E0lrxnhD/ZOfY1XSxRKv1hTwE14uWT3G2jGrEs51KUWJlICdNittRAhfNFgJHyurxisqJnrtAx1Lb4eAnyyvF5ElSAH8Yf8PVuzMdWMcsAgct7RL1xQb6ULfRvq8t/yCpdcRax8EQZ9HxsSVIKgbuZAL8nwR6fO+z9cVGeWbxNjJJU32igfXoyADmLFnJRRyz8wVRqw5YK6myKt0DBvzaY1MPcvpzPxuAjiayBjghI1fs1bYOxIr0gngXRufpdRCPnjPAHutUOtE1kcCzgJfAjfs3bTNpcgE4IznW8Ap4JHJuh4TxN5vO7bNy0qAWApT6D+S/m2YXj3P70weVxXQrsZ9BLxp6TP15CZgA/gKGDcXvAL8l+g+nucR4I26VNpNsFHL+7H+jy27s5L5AvDUgvc88EvgGim0x2SplKObArtM8yaUBzE2bM+zicbw/V43WZIP9YUtexMaDTKZKk5sqcZQEwVWgL8bpD4qzsRKsHyZFk2WSjlcl1y+AixtIWLig3bJztNJK+DsID7bs5jaPPKG/B14WbcP1a2A7/xgCwEwv5k+KG2SUSvgA+4H88FOg1XI+nQfZ0jGjyWZohTwW/4j4NeGqJoCRVzieM/vN4NfXOpGFjL7IhAiJY0OG1OPwu1LyGgeLPu8LVzoVmItvybpo+BAMyVpOXIO//1mjGy9jpR+6Y4Dd622zxL8e84qyMOJbrcKnAR+7onaJSAS50uAVduUB+DXhzHHyVhUIguU+OwVwCozASKRtY3MIenjQQS2qqDF5y1CiwuSzm02tFiOiXE7sfUL7l6V9M6rAHe7wet3GsLr7/cLr/dzQ1NOb2PAJPBexAXHfeBxGxccA3/F1IYCKRd42/KSL+WalbavWoc28SCinZv6HQUGgP4HR3oaFO8/NDUAAAAASUVORK5CYII=",
        
        
        
        
        
        
        
        
        ["menu"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAABqklEQVR42u3ZsWoVQRQG4G/2XgmCBrTxBSJIsLARTJFC7HwLK7voG/gC+gB2KcQ3sI/Y2IitEB9BFESIopuxmQURyZ1wd4/3JnNg2WZ2Z/7z/2f+2bMp52ydo7Pm0QA0AA1AA9AALBXzU45PQevKYwNI5aWRtp1q5pufIiOXsIWLOJ5Q0kf4iG9jMDBk4T72cSVARhlf8ACvFjGRKg5zHQ6wG1yfB7i3iO15Ja2X8bNkIoKBhM2auWok9AuvcSuYgTfol5XQ8PBVPMR1bEy4GyX8wCGe4/MYNXAmjCyVsX2AFyTMinTzmE58HOjG1T5z5iU0FNAMd3CjOPGURXyED3hbswvJOZ90pXLfy/Hx6K81/POqkdAM77FdtNkF6L/DO+wsqofaxXxf5xro8QK3CxtTxzDHy5L9UZx4ZYv4XDlxF/hFlop8RnXiLvAo0dW68blx4pU9TtdK6An2gpN7DY+XZSCXMXf/wyflbtm++2WLuMcnXAhm4OsYu9Cgv2e4GdxWeTqGE/8ZK9nYqgWQgtuKk7QWo5u7eYrudG7/BxqABqABaAAagFWK35yFNOSG7S+yAAAAAElFTkSuQmCC",
        ["minimize"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAA/0lEQVR42u3YMW7CQBSE4d/GSRFKJG4DR8pt0iFxk1AgcRgElNCAh2aRVlaI18AiLOZJW9rP31uPbbmQRJ+rpOdlgAEGGGCAAQYYYIABBhjwFoAirNzVqU/V4cSK0LkgAuouB1SJExEwAr6BKfAVgR45+T2wAH6AXWNwV8hS2yolfUqa63k1k/QRev97fWVCRmpgDEyAE3AMU8mxjqHHNPSs23L6qk+hU2oW2gCXCayBJTAIuSkyrSr0WAGb6A64HpyEP3PNEE+AYaYQH4DfEOJt1PsuwF+71qvHaDwhuja4cSdI3eFbXmS5S/4WMsAAAwwwwAADDDDAAAMM6EOdAWiW7vw2CDiBAAAAAElFTkSuQmCC",
        
        
        
        
        ["player"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADt0lEQVR42u2Zu2sUURSHv5kdJRokGmNjohIjPgoFC13RymhnJaSwjFYRlaiIj9ZOkej/IIiVDxBRC7VRkHQWRhAlhsSAEmNiEDbJzLE5Fy7D7jwyd5cE9sLh7s7jnvu7533GExFW8vBZ4aMJoAmg4AgKgvcc7UOAqBEAPEtqoePDLOkcKaBsG8rhRv3YKXUquRjjwI8EXoUl4OmCm4FrQBnYBKx3BOAP8BP4ANxWMF4mSYhIEnki4ut8RkQmpf5jQkT6Y7xr7jELAETktMUgFJFFnUMRiQpSGFvTjP7YHqpSkg0YEfYAw0CbXvPq7BlFaUZV9UuSOvkZvMJ5YIMFqt7D8NgADMT2kguA8QJl61SyjijjtTQplNPe9VNc5nagK6fqRNa680q5XKPFbwuwNbZmJgBms9051ccwegP0AbuU+oC3OUAYXu3AjkT+Nay7pPMxEZlTrxCluD9zf8h636ZARO7lXGtO90CNNZ0lc6Ge0Evgsp5yyVKFkj5zEXil1xaXSzYqlngf6LxKN2yMMdRrAA9dZsKuAPjAFDCiYMIEKY0A0znsQRpVD4TAQobnKjkzWa/eAEyU7AB2xlQqzkvUK23U0/eWgwp5lvscBFrVQEsxWtB7gxZob7mUlCUFcRi4A7Somti0FhgCDlleiqI2EOC2vo40f9kP3AJG9V4PcBU4kBRVG10TJ0XjMvCoYD6UyYgDxymwb/2ft8TvAatj9bSTpkDgMJB5wCfgGfBe69zv+sw2TcyOACeAPVWC4JJsoGguZK5Ni8g5EWlNqfAQkTYRuSQifzOsm5oLBQV13Qd+AaeA15ZHqlY/GCnNAHeBb8B9YF2KJOoaiReB67r5NVYaEVkgxGpcGd1vAZ4CN4s0tYoAMKc/BjzX35WMVVukQc0HnmgLpZQAopAXSisl/wG/lUmQo+w06fSE9oQ6l8g/VQKTwGwNXRQtN3tVNSpWCZlGJqE7qmtIDb2fjXXscrUWPc3hh4G9VcK/Mbxx4LGm014O19sBnNTTj0dnYysfgYOqcpJXhUp6WmPAviqbM/+7gAuOczLjsUZ1D0GtCi5JAia36QVexErEuFGGOdsuWKWmX0Pv54HjwLvE4idja/GKFWTstqLL1qJpL5oxmKW1mAVAoPNZjbj1HtMiMqCN3aBIb7Ra1bVb0+Ruba23OkoG5zRCfwVuAJ+zttfzALDdW4sab7sjAFPqzSo1+Dn5QmN/YnL9eSle2dXlE1M1N+c5riekUfXAkpjR/E7cBNAE4Hz8BxEu8aF4JmZLAAAAAElFTkSuQmCC",
        
        
        
        ["reconnect"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAD8ElEQVR42u2ZPYgVVxTHfzPzNq4fmFWxSCBuIyoaRcQPRNIbSGEtIghGqwiJhmAEGxGVED8KbSwsLKwMSZHGJqZLYQgWojaCGjSJazB+LLvuvjlp/heuw9z5eO/N21XegcO8mXdn7jnnnv85554bmRlvM8W85TRQYKBAl9Tq8L3I416QedyoAhGQAKm4196QAO06ikQVw2jkWcrRKuD9TqyW8+3/gDsl83W1Au5D64GvgRXAB8C8HikwDjwG7gLfATerO59ZEUdmlphZy8y+MbNX1jy9MLNDZjakuaMiGasogJkd9SaYFrfNLO0Rt73vOvo2I0MuF2EgFlC3Ab/oPg5Enra4Co4cWIvcNQWmgE+AG3rX6uYB998BYKggbJoEeq+Eh8RlkcbNMwx8VSZnq+AjbWCuok0oRpvG/g5cAyYLcsMwsADYAGzVszQgnJvvY703GVyFgG8lum40szH5ZJoBW1vXP8xstARLPo+Y2R4z+zfwXf/ZEzPbkJHpDS4LoyOyAAG/j4HrwH2NSzP+7pNLfs+AS8A94CqwuGAl5gKLuqmFqsT4aQk8DbwWT+bwlASNhIVfgRNFAK0iQ4vuKfKwgJLb2hxDPQT+9PAVA1eAL4DRglWgaQWyFlou67ZyXO4wcFr3CfBIAWC004we92gFsvctCeg4Vig9CHzorZiLYBTkhqjf+wETDqY8dtiYAyzNjP9nJvYDRS7UUvTIo5vArUysX5HJKX0HcZbGgMuZ1Y2Bv4DzilaJBFsEfFqiAP2IQr6lHgC7K7wzDewEVgvgHWGgiRUITep2cq5Y2wUc84rGWYOB0DO/gIuBfXKhdoXqtK9hNBaIs+x8PJbQXwKvdG81V7ORMOomWgP8DTwVj+n6mSdoovh/zsvMs6YvlKhsdpafp+sZYKGHg1jPbsuV09migOVYNFWJcTyzWmNqEtBpj6mpUiK0QdoLbNdvh4efgR91n86EAq8914lVOoeUHAZOycVS7/n1mhGtsgJRhf9WyYcnJNSmQFh0eWCdXMm52krg8wJ5ukpkz2XR+YF3DdgBXAQuqPF1KmePkO10HACWaH+wXzu/vPETwItOWotuohHgNxVcaUnC6Rb4Uc529S6wRYbMzdghF3LCPlO5WxYh3H63TmPWHx8C/hMJn4QAHldI4We931aAJdewimp2o6PAvCnwfRmQ4xILRcAPargmXjhMvYTUC/ZX0LXwTwI/lYbXis3dITM7bGbjfWjujmuuVpXmbp3zAQM2qwT+yOsZ9aK9PiG8PQCOePvkxg44FgLLFF57ocBLtV2e1z3giGoedPvlMA0VgmkTR0zvzCFfdkIG58QDBQYKzCz9D7B1uLqw91DWAAAAAElFTkSuQmCC",
        
        
        
        
        ["scripts"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADbElEQVR42u2Zu2sUURSHvzuzIoZIMIqCT0RFo40KkRSiEhDRSsRGBA0IFoqgf4CFWKUSQexEm4AgQoSg4gMrCx9YRESLgNHCB0TQ+MDEzBybc+G67szcmZ3NJrAHDsPszr1z3ufc3xgRYTZTwCynlgLNpkqd602BNdJsBUL1XKxc5J0GiAqu/9eCOatQqC8uM4Tj6VDAOK7fBnQDXcCCAiHxAXgNPAJGq/YuEJAiWWz0OldE+kVkTMqhURHp071DDzlqcpYHbJK2AUPALr238Vs0iUOnAl4EThf2hKf1L6jVpkQkLsH6sYhEzl6H9D1BmR6wFukChtViZfcN68WXQA/wO2+pDTzCZ6eWvkY1PQMsBzap4EFZndj+t0M3jlNiOtZrEscJVrVltBPYUmQ68Hl4ZUKCiSaz0X1MCgdO86qmKb0uK9LdK55xmuT6EPimQgQJVja6RxswT58xTOMoYRLC5hdwHngMTKaUQft7B3AQON7sWShWaw8C/TnXPgG2Axs1nMJmjNPijAS+MWtzYRIYa7YHrNL7gQHgrcc+RvNkD7C5SLksUwFr8XXAPeCLpzAxsAJoLzORK3V20cXKeUPQzIQTmW8IRI7ApkzhyzhS3gfuABNVgsXAQuAosLZsq9ergBXmIbDP6aS1aEAHwfaZhErYMvpchQ8TONAK9a4Rh/kyqlC3rk/zwGpgVR0IRkMV6AVuZ+RAn4ZPmpJT9Rzu603i3cr1vMf+194MBZLm/NjBf14BN4BnwHhKUXiv93+mU4Eg5dD+EzgLXMohVOhhnFIVqCW8AN+Bw4pk5KEoBY8q9TyQ5ZWrKvwctX4vsFcPNMbDCGPAdeBNphIpkEVFr0MOpOJDEyKy3gGrTiqEkpe+ikhPFbzzHwceDWvYc/y1z38CRjQcKsApXRs5gLAPdwAnauSGdwhZgV4451qfcBp3QOAKsCRLiIRcEIVbCo8StrzdBZ46VsyiTkf5CPjoW1FqJO/nMhT4ARxRQUJHmKiKY70uApY6Nf2K02kjD44dFPBWBjKSC53eICIPPBPwnIN1tonIYIEkvqyFwNSDTlcjaKF6YyuwBpifgFiMAMecvgBwBjjg0dnHgZvANZ9ekOcLTdGByzRqlC7yiYkqGDEtf6IaY4LJMWPFjVKA1nfilgItBVoKlEZ/Abp5i6piX2QzAAAAAElFTkSuQmCC",
        
        
        ["settings"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAFEUlEQVR42tWa36tVRRTHP3vvc++xH1cisfAhb0ok9suSqKh7TYkILaJeCglfegqC8KHoP+hBKunVh9BAEq/cIAiCCoMsrB4MC6FIUFPLSOqYN673/Pj2siaGaf+YfX5cuQPD3mfPzJq1Zmat9Z21TiKJpVxSlnhpjHhx3AL1rC4ZAdIcptNRCDFsARJAxuhtwF32/XvgZNBnOEXSMGtiz12SfpHUlrQg6YykN4I+Q6nDZD6154sqLjuCvgPXpIYZTaz2Agsm7/f1wFfAeqALZNbm3n8ApoA5j07iKbqjo9hjltZQSgVK6JRUwDJjchuwzr5lntCZfbsD2Gp9l3k0Q7qK5S1mB5zSTQA7gCeAeeAw8AXwI9ABVgEfAvcbEyEDbhe+BZ4GfgPGgNuBaWALcA3wMfAecDlG4asEcNu7CtgPbA7a54BPgZ+MiYdswqTIZljbURN+HfAYcF3Q7zDwgglJmRCxAswCz9hK+2c/K2Cw1PDl9OkGutAADgHPDSKA2741wM8lDHe9M5tF6lTXGE08XQnbAdYCZ8qOUowjW+6tSp6Q/TjDrELYzHZ7YhAr5CQ+CbTqmLZBfavVFnC66gjFmKrLwN7AB4yyuKP1rs09kB9w7XuBv2vgGN9HqAYadQp+CdgXw2MaQTADzgEnIhFlx4PSzpG5350IwVMDf2c9B9gXGk08ZVoBrI4wkzKap4BvgO+s/wbgAeDWChpuhydtzpbR6xYKUoEqkbRZ0mcGxrqqLgclTebQnJR0KGK8m+MTSZsKeCpFo67jRkkzki4ZwV7JpB17HvDoNAx1pvbuaDsh2iX03Fwt42FjkRBFzL/uMaXgvWjFTtsqJx7DBAIlktZKOhuxo+3g/bU8IcIJkDQtad4b2KvY8nD1x0rwu2ubjVgYtxNOkHlJDwe85lqhJ4Em0DYFSiK8KgbQEg8GFEGIBDgSjC0zJA3jpWlw3cdo/wngO6kb+nRYnRp92306uBUBVspFlr/XjCC4fhsKAF+4WwLuC8bGOLgUuBDuXJrDyPvAr7ZlnYoj4ZdpYKWNaRT4nA5wE/BIDdTaAcaB88CB/wleYIWeknQi0gr57ftyzGgWmNH9NWnKeNlWZYVCIZZL2inpuOqVGUmrB3Bkfjku6RVJE0V+oOhC4+vAzcCrVnsREDzxoMQxO6/3AA8aRKiCI26OXcDb3rnP1cuqG9kYsGCW6XNT1CohOiUYq1OBvxztY3bJb9n5b/dzI5OHLMdz4kBlADGM+SjyBihv3LiHYAe60PRs5e8MglUxkekQTsdcNXvA3cC9MWY2jbTxL3sMLUbJgJdifEVMYGulKeW1i5y7mLP7wx/97oBb7VvsPC52aVpAjbKdjwmJnDNFSnLOfy8IyqY14EfROHeHXjDvO1BYJTE7/I7HvIKIdMNqnXxb3jh5c2bAbuBiZSAhImGRSmpKeiu4ZHQlfSBpu6THJe2JuKS4tj02ZrvR6AYQ4k1J4zZ3Mqz8AOZNtwI3AjMWoPWP40Hg2QJz65zYLPB8AL+nLQ56EfjIIthDTTElFZmZpr1vkfSPrWg3WPmupDlJj1rfZkWmJioVldbA436oJQuiyVfs2xHga8+DOmV1Hv0o8KX1vRJ47JCuFjvJ51Zzk6S/cs7/n5KmrmaOrE6adQrYacEsGTLdbfmzoaZZkxH8VyL1ArRrjNlT3rVwqAHiZER/9shyrqJZjevpVRfAT8syytxCYxESFSMt/wLvsimzZYo4kwAAAABJRU5ErkJggg==",
        
        ["shop"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAEgklEQVR42u2aS4scVRTHf1XdHUfRGTHOTB6CBkQRBMX3gzhiRMSNwQeIuNFPoC7yGRINqHtXunGjWYioCyNRI0FciRBGnYCRIBqNMTOKk+6q4+Z/4VDU41Z1t+PAHLjc6apT555z73nfScyMzQwpmxy2BNho6E+RdqIRIN8sAvQ0Z4AV1jI9/98K0HMMzgALevYncK4EZ/xjnpAbTdxu7wP2A9cDNwLbgDPA58AR4HjJN93BzMYdieYZMztoZmtWDefN7FXh+m87j0mcQDDW94HH9Oyidneg3yPN2zR/ADwuw7aNPIFU8wHtcKYRYKhhJe8PFGh0GuMw35MK3C+1ycxsJObOmdnzZnaLxgtSHxNOZmYXzOwe0ehthAADzYfF2LrmVTNbKsF/yNlHwD1UoNV6pGNE8Fwucbf0OOjyW8AxueiBRh84CrwdNFdjl6OV/hepRCqmc/nyFNhZiLifOMMdaowK74Lx79KcuQ1JphXIUpcOXAHMafevcgwBLAI3OEHDt5kCm8edB+5QnDgPrJWsNZFAFgheDbwI3CfmF4DLXZqQiIn1ktPNgUuEH3BHwv8VOA18CbyhqB0nRKS3wcz2mdmyTR9OyuCJ8U5NJxDC/a3AR1KPoXYnKck4vYGWPa/Dz13w+xl4FPimKeWIUaGB8pc7pce9Kaf4I6nkV1LVrKsXCu/uFfMWwXyMQVmEYzHgLuDugtG3EiB89GSEMQUVSBp2LBNOTA6UA0818RkTB25v8AhBt31wq6sXcmdDVsN8CtzW9QTCTg7k9qqIhF0/DixJ2MM1ArwinAeBE+40qk7/SvGQVQrRkGVeY2anXCZZhJC8LRXqgxU9zzXMzH4oyY08DStkrSY6u+uy1rRB/3cCsxUn4I//b6lHX3hnnJ4H+/hRJ94X7lqE/c2KB7qoEMAOJ0BdGXmdYzQHfirQToFv3fsc2BPhlebEQyWvMQIMagw4ca7W47wGfOeYXQbedPgmH19noLnWXqzDa0rmFp37G9S0UJ5TDnNaz74Wg0ti5Bjwh/NCe4BnCzSKGzPSBi90yUZzZwNE+Ot54BDwjEsHfgfeK0T0YBcHlRjG1AE76hpjaY0LTZuOz73LgaeBl/V76Ir4GTE/FN2XFKAsgi6u3ih3pTUudM7MvqhxdR5y9/e7ZrbXzBYKdB8ws3cqvimD0Az4zMxmq1xpnQ1cWuNCq3YrB54AHgZ+UZGyLj2/WYWQj8QxNOfEy4VYGwhubRX4rUWSFlRyJMFnazLNNnBWvJTykVYIkAJ/ASsdOst9FxMyN6wl82HNUy5QWmwcCM8/db+tZbcuNAB6HYp1c2sereO1qqDxAedj4JFxWh8dIBROH6pdmVSpUF1FFlKFm9RZ3u6ONZkS4+Z2+yywV1G8MvVOI47xpBqxK/qdVtS2k2gQB/rfa83lJvWNqYnDhcR2tVT2A9fKJU4SVpWxHgFeV2ul8TKkbV8I4DLVq/Pq80zihuSiVOYE8E+b5lbb+4HepO+4xl2jywVHEhlJuxhw6wuPZOtfDbYE2BJgc8O/W8N49kjfEy8AAAAASUVORK5CYII=",
        
        
        
        
        
        ["sword"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADZUlEQVR42u1aTWsUQRB9M7uJEFQ0YlCioIIxKiiigl+giOBNFL0pXvxC1JPgxaNevASD+As86sEQPfkfjEiMkIiYHPQggreN+zHPg1VQNDOz80VmVrahmJ3uYfq96lfd1T3rkUQvFx89XvoE+gTCiyfWswQoVutVAqsEfKcbxqoRqMv1LIBXAM4ACOLk5FdQ+wAwCuA8gCkhESmnqkooANAGMATgihBj2EhUlUBdjAA2AhgQUpGaq4p8agJ00NR1kgRN2cB9Ab4sdQ3T3gTQqioB1bZ6+SCAYQAnHAKsIgH1+iiAhwCOyO/VErxtwffHPM8qEFCttwFcBjAJYEPEagxDoDIj4An4OwCeOYHqheRBLdMWlE2gbsBPGk/H5TxNZ5ErhYAnfbUA3BXPI2pxSkPAX0ECLQA3AUwI8KALeMW2VHYyVxewtwA8l1W1W99KrgFgxtSFhDqZ1TySNTEvon1Aft8mGfBf6bB7acv1hbzHj+gDecC7dX7E/Q2STSGQBvx7kuu7YckDfpjkA5KPSY5IXd25XhfwNCMQV/TZDyR3xDgrMwH16maSM6bjOZJ7pG3QgG9lkM0nkuPyjlrRI6CafmQ8ph1/JblP2q+RXM4gm1mSYxGSDLV6jg2HXjVX3w7gpdh92dcywUzXknd8BHAJwILJkxJs/9ONgM444yS/OfJwPR2k9PwuJ34SWZYg1qE9SvK7Az4wlhT8XFrZFDGNakfHSP5I4XEtGtyfSe7OCj4PATvbnCK5mIKEjtYCyf1ZZFMUAUviXkIC2j5Pcm8ezxc5AsdJfklAoBMCvpbTgZkJaMeHSC4lAK9tiyR3OmtKLsuSjeqZ5QGZ87fKvReyVjDkfl1sdpn6GDjb7HPYeL4TI5ewdeI3yZNJ8pyiJaTgt0m+YqdDKxWd39/KAhVG4qdJO7yVIqAdTUSAtwBfS5CPmQBvO9fpIgLZT/nRAQA2RexR25LDTMtxSRPAPIBzAGYldpryHACMrHQMqIROk2yItzsiG83jp0iuNc/rAjXupN8ByQtlrAOeSZfd8sbsoGohU+4Wkk9JviN5tYwghtmfguRFyWV+kXxCck0MKFs3VITn1byMX+r1UHZAtL3s1EedgOgpXK3bsXliIDn+amA3HZ4T6EnIo2wC/Q/dfQL/A4G/0VF81xTk888AAAAASUVORK5CYII=",
        ["target"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAEPklEQVR42u2Zy6tXVRTHP+f3+5WkaReblELNxaSISCowEhw4qAh6kD2ggsr8CyobNHAeQQ+QyHxkcyV6TgujSZhggwihUnv4ukLqvefTZB1YbM69P3/3np/dGx7YnHP2Y621917f9di7UlnMT49F/lydwP99Ar1x8+iNmXYdZWx8BmOcQA2sBgR+W0w7UMX7eeAr4Gvg2aKtO2Yd+4E+MA2sAX6If4ApYC1wNPVZkDtQBc2bQtCLUQahTr2FioEGsFPxfz50vxFYYDL6lGP+8x0YJEFWAI8BO9Ju9OJ7B/Bo9GlA3p83d3WupVJ78b1WfU897vDnd/VtdU2M7QWtOckxH+Gb7xfUk4WQU+p0vPN3fk6qz81Ac6wTaBjdoO5pEfrSLKt/qWUyu4LWnCYxqhmtkt7uBp4Ik9gr7Pxp4DhwJupWADcDNyRQZxzsB56O+jq1d46BRue3qXWsaJ1W9IT6mnqPOpHGTaj3qa+rf0Tf6bRjtbq14NG5CjWE71TPBdNGCNVDCZh5TCnQWvX7YhJ10Lxj1EnMBQOfFMxVf1RXRfs1al8dFKUfbair1SMtdPZ2DeIqGDdlpXqqWP2/1Lui/2AIEKvog7o+aOVd+FNdkfgNNbHDHJkB0qZsBCYCmE2Y/AHwXTi06RhTAa8An0XZFnUNvQHwLfBh8sgVcCPwQOI3HNBDTGVfXaduCBB+mkym6tmozys7UHe3mNCPij6Ver86WdA8EDQ3qLclPFSjqFAvhN+uXmwRptHZw+qypGqoW6KtTo6sjrotaWEIdTlS0MzPP+qrSZ0uS4V6KRl5Mbb7QgRqdWHHJyNw6yUfsCnaDRvfT/+biqj1bNAofcNU8FwCvAysmimz63UUDNpBAjQbDkeKRpuZ/gq8H6uxJHai9LjLw7tmsH2eVjjnxFUAmuRxV6botEoyDYLnBeDdSEnbw+8RQXyw8LyTAcQSxHtb9Hlv0Qd1o3o+gbjuCsQzlYeSQA2435rBB2xW90fZ3OILKvWdgpbqg+N0ZMsjlsmO7FQ4pVEd2b3qmcKRnVCvH6cjOwccLIA3AeyMaHMq9LexPoOW/6mwcDtD/6uEgQNhlebtyGYL5m4PB9ZlMNc4xXVFptd5MNcQfimF01mIk0PC6e0zhNNTkdllJze2hKYxibuAJy8joSFM7WwJzT7gmVTnOJP6nFLua0kXLyelvFSY1zmnlF0k9VvDmoya1J9OWdick/r5HC1WSR3WAU8BjwO3DBl3DPgY2AMcLuhc0XMhWkC3VH1E/bLFynyhPqxeN8NYrvQOlDGVaSXvBr5Jh7h9YD1wqLD79UI53K3TWWgPWJrqGyGXpXa7EH5cFxx1mNEKuDbV/93ZeegYj9eb3PYo8CbwC/Az8AbwU1dqM84LDlLyDnBrfB9raVuwE6DFNFYdZG5X9JbSlmtWF9stpeMS+upN/dUJdPj8C75PJM/GuQ7XAAAAAElFTkSuQmCC",
        
        
        
        ["trophy"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADP0lEQVR42u2ZPWgUQRTHf7O70cQYbAQLSwULe5EUIgYj2FkpRMFGVLCxUAtrrbWysIgfhamMpYqCNtqkURQiFtoErPxCoiZ3+7d5C4/lch87e+qRGxj2Zmb3vfefN+9j3gVJDHJLGPA2BDAEsN4BZBVBB+t1NgG5PfsKIB90DewHjgG7Kn7fqjWARWAOeN6b3qROPUhKJKWSrkrK1b/WlHTFeCXGu618oYtInNkOzQB3ba7p1kMNZ79oqY2PA/cc78peKJiwo8AJN85cTyO7p9U0mY4DG20cYgEI2ArssN8ZsABcc+dVETv/zGgtGG0BO42nYgH4Y7TRjeeB88BshGcqvpk1WvNubRTY0M9ANmbqH6/BA40brbE2thENoAmsOHXK5vIajLdpXe7YrnQy3l4B/AK+u/FEDUEtlIBscWvfgJ91ACiM6DPw3s3tAUZsp2I18Nvsa6+bewd8NfkUC6Bwby9txxvAJLDPmMRq4CswZZvSMB4vjGfa0Ra6iMRFRNwu6ZNF4lzSK0nXXQStEnVlNN44uh8lbXMZQFv5ugGAI3TJmK7as1FD+tAoPc+VeNYCwBO8b4xWasp/ckfrTi/C9wqgUOkWSXMthKgiuG83JY13m8RVAYAjnEk6JelDRRD+3UVJR1vw6AuAMoMJSSclLfUAonhnSdKMpE2ObuhVnm7S6bVcYHCBbAp46Nxe0ib/CeYuDwNPnDtXpaSwggbKPbPn5RaeRWvMXSx9W7nXASCU3Oxym+OzLOmCvZtWOTL9AFC2jYOSXrvzXpz5V7ZGHYLH2kCn6+ck8NTdIX4DBywdybrNNPtVleh0Scks+fPXwSbwxdby/6kyVy5wyXY3Lc0Hm2uUPE10gSyrqaJQVOsS2+G0xbvFJT5xFbhobcTEAezeeho44q6EObAZ2O00nANvgR9u7ifwALgBrFYuDkR6nLM1JHNnYjxTEnl0ps1AGy6SrhVRy+sN+/ZQRGkmygaCq07kXRhjaOFAEqMR/gUAgGXnJlXB5SaOxl91o0Xy9djGIxVKiiP27aMOCWBfNFDs9i0rTE0Dmypo7zFwO8YGwqD/T1xHKpFGRFOVSvXrTwPDv1mHAIYABrz9AWk5lOLOGdsGAAAAAElFTkSuQmCC",
        
        ["updown"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAACyklEQVR42u1ZTWsUQRB9M5scVHZzFCMIukejrqJHD979wt8h/gvJbxAMAYmiuSir8SIoiVdjBD0YUA9R493czM48L6+xbCab3ZmeyW4yDcXM9lT31Kuu6nldG5HEOLcYY95qADWAGkANoO/ckaS090yUaHxqfjOjbyQBOI+nAC4BuCnjnwF4JxCUhGkkQ0qs63WSW/zXfpO85ukEkZDGN3S9YozvSRyIy57uyABwXj1H8ocxnt79d+kEW4mQnj9Jct0zOJXYvnXpBlmJUJ4/SnJNBibeNatvTWMKr0QcYKtsAXgCoAOgp10o0fNZSay+SDodAI8BNDVHVPUuFMlzR0i+NCGSGi8vSC/SvVuBlOS2fndJHtJcUZUh5F72wItvZ9iSMSzW/ZKn48bMeXOWDsAl3h3PEOf5FZItE98uxqdIvvV03djbefOhCIAPMuCPhCQ/kpzO2GHc/XHp0IzrkVzV84kqk3gVQAPApOSrqMOmSVrXXFL/BHALwDczriGagVwUo0D8T5F8RHKT5HuSnQHCwD27oBX8pQRv5s2DKGdVIjLeOg1gA8CW17/b2BaAEwA+Zcw5uCEFyyqWIg9jgNUtRLMP7InMfTlThVBTHo2G8H4LwIy3gpUAsAY8BPAKwLLoAXeZ0x1ozgNY0dgFzcVcIAp8B+7z//aF5Kk+O5Hra0vXtnt52WmRHLio/X1b0gbwFMAxhYWdu6G+aem0zbhEx8/Kk3hehsX6IKUAzgJYVEik5oycqG8RwBk9m9TYBoC5vWCjIDm/A5nrZpC556NC5nw6/cKj070+dLqXQacP7wWdth5rknxjvGtB3CU5u4Pxr4tQiH1zpKzyUO88/3mUDvXDllU2SM6MWlllXxS2/JW4kVFavFpGabEonR6kuJsA6JribtAKdWgA6MPxx6K8DkOzY3NoicowvswVqP8jqwHUAGoABwTAXzS2vPuOJ9pDAAAAAElFTkSuQmCC",
        
        
        ["warn"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADxUlEQVR42u2ZO6hdRRSGvz3nBIxGMcZnYyEGowY0KUzQhEiIiiA2cisVH4WFAUEbJZUWWllIqhAlhZCEVGqvhWAhCCEGQQtRxNflYjS23rP3b/MPDJt9trMf58YLZ2DYr5k1a81a619rzS4ksZlbYJO3pQBLAQa26QJpF+4Act80Gpj4Wrmn78bdpZFhNN1xgN2+fpN81//ZhCJzbwArwG1+/h04C7w7ugokjdELSRNJU0nHNb+953GTkdYdTYCpryuSSkkzSeu+L30/c3/KY0cRYgwfiEBwPfApsAcoG5w2vjsPPAJcThz9iqNQBbzQwnxEoRmwF3h2KONjoVBElduBr62FnHYJuB/4ZSgyhZHw/k0zX2Vqawfw1hg8hIEQPAMOGTKrBkgt3dXgDyvAAd9PN1qAqPatwOvANj+H2piJe1FbU8C1jhdX+bnYaAFK4AngsZrjxt1eBd4G3gHWat+mnvO4aZR9BRgSuLZJ+s4BqvK19PWSpP3J+AOSLtfGxDnfSrrGNDvzEnravoBXgbtq6o87/KX71P0LP6djohnuMi318YXQA3VK4G7gaINzRkH+rplEAfxVG5Om2Ue9GWXXrDX09JvXgFtabLeO7fOcNJjGraZZLFIDcbF9wNOGzTFy/IlpPQPs9xphURoojCpbG8xhaA1xtWkXi9BA8C4958Clkau5GBsOJXlSGEuAOOZm4FgNSXJ2NldTkeYx4KZc/kImIxXwCrDT6UPI3NFpArs5c2ZGo5e9ZjE0kAUHmF2S1hx8ypaKa+brxaTIiQXPxdqYplZ6jVVJO712GFKRxckf1qJoW4sR9rSkI5IelXSm9k0Zm3CqxkPniiw67mFXWl1Qp8kJqw6OHwPcYeDzhJfsgqbwpC3AZ8CDHRkA+BP4wbTuALZ3rPCCU5Aj9o2qETzmqCYW3C8lRXpOiyb2mxO4SO+g7TrXDJUcDLzYdgjQ5rg7JF3IcLwmAU6Y1pbEmT/oIYAknTcvjQ4dWvKY3cB9HU0n+shaklkGpwurHf0opi57gHvm5VOhJaDcmzhT0fFk7iHb7Trwj98f7BAE042UBWicO23ZxZ96nBjEAPYwcA445XfPu/7tmoLEE+7v52mvCYUiZN0JfAVcNyD11oCkr0rQ7AHgxyY4DS0Q9jPwke+jJqqMHseVtVOIqiONyN8nwK9J2p0Fo7E+3S7pfcPZRrd1SScl3dAWkXNP5vYCTwI3jlQD/JfZ/QF8DFwYerRYLOrXUI8zqF4/OFRLLTayVTn/1orln/qlAEsBlgJc0fYvxvICaAW3tPYAAAAASUVORK5CYII=",
        
        ["world"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAFfUlEQVR42u1aS2icVRT+/n8mTROTtFaxLbS0Wk3URKvSgtBUqwgiqKVqsAs3VUHpxpVIQYrxVTeuXSgufIAPbCWUSpWK1YKpj40YWuMzMVrt1LRYkyaZmf9z8104HP55JZOmgRz4uTP3nnte95x/zjl3IpKYzxBjnsOCAnMN2VmgGbkxAPVcsArEADIAigCSEsJ6nJlbqw5voVjWLpq5xQBaALRJkbMA/gMwYXAyWkvm6gRiMQ8CdADoBrARwBoAlwFYrrW/AZwEMATgawBfABhMoVU7kJzOkzGfbyf5CckRVg8jJA+SvK0Ezaqf6Qgfa7yO5Acki0awIskpknmSBX0v6nNeax7/fZJd01WiFuRID0huI3nKCVLQUwkKRrkAOZJbU/jUXQGQ3EVy0ghDWTcNEj1pkHc0Jkg+6U65bgoEgk87q1sBEsXChyUUypPcJxy6vfY0dtWiRC0B2yPLW98OcIDkAySXkTxq5g86gftJLhWtA84YwQ0n5KJVxUQ1wsckryB52jBLjNWfIdko/F7NBxfbTPJWN7dbuI0kn3XuFoxyiuTl4h3Xw4XeTHGXf0neb3BWkjxmFPyOZBvJJSQHjIDfk1xu9vWQPGuMEni87mKvZgWC5lsMc2ulHVpvEJMezZ/T+JKh9bJb26o9Wa0/6k438OmuFA/l3jhh02FjmRCce40AwUJvGcZ5kvcZetu1ltf4quETaPSZYA9GOmQUiGpRIAi/nuSoe+39QbJdBEOQNZM8Yfz5N5JrDL127Qvws4mbjGhdTfIvx+sUyc5yp1CqHsho3AzgYiVqIT0+pDxmkeZiAJ3Ke0I+kwMwDKBB+davyodCWr0WwFWmHmkAcBzAZyYVLwK4RDJYmSoWNBGAgjaEzYnJHt/W3KTwEgDrXP4/LNy8cPIARowCkRRIJOiU1t4wwibGiEGmqJpsNNLmZQDanaJjsm6HYVQAcLOjcU57A/0CgHHHYxOAAeGE+iGntLvF8LwSwFIAp9MUSKsHQmq7GsCnIlCUsHkxsJCIYaNTYNwIkQBoBtBkcKZUJ8SuamuTUoHnMQB3APgzLe0uVw8slua2PGxQTFSCJidsGiySj1cqTZdIlpqL+kQWn2tIytXS5U5gDMA/AFaaubyOPaqDC03KHb0LteqkYd5oY2a9ogI0CowaAWIxvdMoEStAdwJ4wuDtA9DrgrgXwHaD84oeG8StepU2GLzRlLireAKxhPwJwC1GqRYAKwB84/CPpsTAoJtrdt/7U3DuBXCRM+SPOs1MWt0clziBjGEC0woBgIdNEGZFY9gd72rtCT9kWQCrnNsNaW9WtABgh8aiEbjfyMpqi/rws92pcs/+vOdIXuvy9VaTcpDkkEsl1pH83ZWQLY5Gl+EVMtITSkNqTiUojQf0Hqbx90sBPG9OKZK7fW66bysArDf0btBc8PXD8uvInPCLol0w+47LzUq2XcopEGCPGEUm4LYBeFBHndXafo2TcgmrwE3CmxJOn6FXBPAQgHvEN2vkeqFefaGPUvL1nOnrRCTXkvxFx5+QPEKySa7ylUm1B0muMunxXXK/xNXHffWoiYPfbVQxUnSdhjGSjxn8PS5erie5QZ+nNPYa/J2qgW0HIyE5TvJGV5dMu6QMlnrcFN6+qH+N5CbVBd+a+b0k95vvX6qC69aetKK+QPKRasrJWhQIVngupa0STuOMOnXvlWhwFUi+I6XOOBrWGLtdoVP3xtZTFRpbSZnGVlJlYys6H63FXB1biydJ3j3brUUf2F1qzM60ufsuyWvOR3O3XHv942m217fMtL0+kxsa/+vYofp1QxUXHEcA/FCPC455f8VUDwVqucC7IC/5arlmRb2vWmfjnnhWBF34q8GCArME/wM93Jgai09zLwAAAABJRU5ErkJggg==",
    }
end

__modules["Icons"] = function()
    -- Reconnect Glass Hub :: 3-Tier Reconnect Icon Pack Engine (60+ Icons • 150+ Aliases)
    -- Visual Language: reconnect_user_dashboard solid soft-squircle negative-space icons
    --
    -- Resolution order (instant display, zero blank frames):
    --   1. Direct "rbxassetid://" or "rbxasset://" URL passed by caller
    --   2. Cached custom PNG from reconnect_user_dashboard via getcustomasset() (64x64 pure white)
    --   3. Built-in verified Roblox rbxassetid:// pack (40+ crisp icons from Reconnect)
    --      + background async fetch from IconBaseUrl -> seamless live swap to custom squircle PNG
    --   4. Minimal geometric vector fallback (only if offline & icon has no rbxassetid fallback)

    local Icons = {}

    local CACHE_DIR = "ReconnectGlassHub/icons_sq_v2"
    local BASE_URL = "https://app.reconnect-tool.top/assets/icons/hub/png"
    local ENABLE_REMOTE_PACK = true
    local EMBEDDED_PNGS = {}

    function Icons.Init(embeddedMap)
        if typeof(embeddedMap) == "table" then
            EMBEDDED_PNGS = embeddedMap
        end
    end

    -- Fast pure-Luau Base64 decoder (uses native executor decoder if present, else bit32 fallback)
    local B64_LOOKUP = {}
    do
        local chars = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
        for i = 1, #chars do
            B64_LOOKUP[string.byte(chars, i)] = i - 1
        end
    end

    local function decodeBase64(str)
        if typeof(crypt) == "table" and typeof(crypt.base64decode) == "function" then
            local ok, out = pcall(crypt.base64decode, str)
            if ok and typeof(out) == "string" and #out > 0 then
                return out
            end
        end
        if typeof(base64_decode) == "function" then
            local ok, out = pcall(base64_decode, str)
            if ok and typeof(out) == "string" and #out > 0 then
                return out
            end
        end

        local out = {}
        local idx = 0
        local len = #str
        local i = 1
        while i <= len do
            local c1 = B64_LOOKUP[string.byte(str, i)]
            local c2 = B64_LOOKUP[string.byte(str, i + 1)]
            local b3 = string.byte(str, i + 2)
            local b4 = string.byte(str, i + 3)
            local c3 = b3 and B64_LOOKUP[b3] or nil
            local c4 = b4 and B64_LOOKUP[b4] or nil
            if c1 and c2 then
                local n = bit32.lshift(c1, 18) + bit32.lshift(c2, 12) + bit32.lshift(c3 or 0, 6) + (c4 or 0)
                idx = idx + 1
                out[idx] = string.char(bit32.band(bit32.rshift(n, 16), 255))
                if c3 then
                    idx = idx + 1
                    out[idx] = string.char(bit32.band(bit32.rshift(n, 8), 255))
                end
                if c4 then
                    idx = idx + 1
                    out[idx] = string.char(bit32.band(n, 255))
                end
            end
            i = i + 4
        end
        return table.concat(out)
    end

    -- Verified crisp white Roblox rbxassetid:// icons (instant display, ImageColor3 tintable!)
    Icons.Assets = {
        -- Brand & Navigation
        reconnect       = "rbxassetid://91982981915215",
        home            = "rbxassetid://98755624629571",
        explore         = "rbxassetid://139929981863901",
        settings        = "rbxassetid://80758916183665",
        scripts         = "rbxassetid://90496405707281",
        docs            = "rbxassetid://90496405707281",
        terminal        = "rbxassetid://72664649203050",
        remote          = "rbxassetid://72664649203050",
        sliders         = "rbxassetid://80758916183665",

        -- Player, Movement & Combat
        player          = "rbxassetid://81589895647169",
        users           = "rbxassetid://81589895647169",
        bolt            = "rbxassetid://130551565616516",
        rocket          = "rbxassetid://87412317685854",
        target          = "rbxassetid://87563802520297",
        sword           = "rbxassetid://87563802520297",
        radar           = "rbxassetid://87563802520297",
        crown           = "rbxassetid://136141469398409",
        trophy          = "rbxassetid://136141469398409",
        star            = "rbxassetid://136141469398409",
        flame           = "rbxassetid://130551565616516",
        ghost           = "rbxassetid://100033680381365",
        teleport        = "rbxassetid://95107167260947",
        compass         = "rbxassetid://95107167260947",
        map             = "rbxassetid://95107167260947",

        -- Visuals, World & Glass
        world           = "rbxassetid://114238209622913",
        eye             = "rbxassetid://100033680381365",
        ["eye-off"]     = "rbxassetid://100033680381365",
        lab             = "rbxassetid://136141469398409",
        drop            = "rbxassetid://114238209622913",
        palette         = "rbxassetid://139929981863901",
        layers          = "rbxassetid://139929981863901",
        sun             = "rbxassetid://130551565616516",
        moon            = "rbxassetid://121808839832144",
        camera          = "rbxassetid://100033680381365",

        -- System, Security & Network
        shield          = "rbxassetid://87354736164608",
        lock            = "rbxassetid://134724289526879",
        unlock          = "rbxassetid://93597915325122",
        key             = "rbxassetid://134724289526879",
        server          = "rbxassetid://92188766517878",
        wifi            = "rbxassetid://104669375183960",
        cpu             = "rbxassetid://77549309870247",
        memory          = "rbxassetid://126791525623846",
        activity        = "rbxassetid://94212016861936",
        clock           = "rbxassetid://121808839832144",
        power           = "rbxassetid://96479131758775",
        logout          = "rbxassetid://96479131758775",

        -- Actions, Controls & Feedback
        play            = "rbxassetid://135609604299893",
        pause           = "rbxassetid://74873705394436",
        stop            = "rbxassetid://74873705394436",
        refresh         = "rbxassetid://138133190015277",
        check           = "rbxassetid://93898873302694",
        close           = "rbxassetid://110786993356448",
        minimize        = "rbxassetid://118026365011536",
        trash           = "rbxassetid://109843431391323",
        save            = "rbxassetid://126116963775616",
        download        = "rbxassetid://126116963775616",
        upload          = "rbxassetid://126116963775616",
        copy            = "rbxassetid://90496405707281",
        edit            = "rbxassetid://90496405707281",
        folder          = "rbxassetid://90496405707281",
        bell            = "rbxassetid://97392696311902",
        info            = "rbxassetid://124560466474914",
        warn            = "rbxassetid://125920361880643",
        ["chevron-down"]  = "rbxassetid://134243273101015",
        ["chevron-up"]    = "rbxassetid://122444883127455",
        ["chevron-right"] = "rbxassetid://92473583511724",
        ["arrow-right"]   = "rbxassetid://113692007244654",
        updown          = "rbxassetid://134243273101015",
    }

    -- 60+ canonical pack icons hosted by reconnect_user_dashboard
    Icons.PackNames = {
        "activity", "bell", "bolt", "camera", "check", "chevron-down", "chevron-right",
        "clock", "close", "compass", "copy", "cpu", "crown", "discord", "docs",
        "download", "drop", "edit", "explore", "eye", "eye-off", "filter", "flame",
        "folder", "gamepad", "ghost", "gift", "heart", "home", "info", "key", "lab",
        "layers", "link", "lock", "logout", "magnet", "map", "menu", "minimize",
        "moon", "palette", "pause", "player", "play", "plus", "power", "radar",
        "reconnect", "refresh", "remote", "rocket", "save", "scripts", "search",
        "server", "settings", "shield", "shop", "skull", "sliders", "star", "stop",
        "sun", "sword", "target", "teleport", "terminal", "trash", "trophy", "unlock",
        "updown", "upload", "users", "warn", "wifi", "world",
    }

    -- Friendly aliases so script hub authors can write natural names
    Icons.Aliases = {
        house = "home", dashboard = "explore", grid = "explore", apps = "explore", hub = "explore",
        monitor = "remote", screen = "remote", display = "remote",
        ["device-slots"] = "server", nodes = "server", hwid = "server", servers = "server",
        accounts = "users", players = "users", team = "users",
        ["file-text"] = "scripts", script = "scripts", lua = "scripts",
        vip = "crown", subscriptions = "crown", premium = "crown", admin = "crown",
        buy = "shop", store = "shop", bag = "shop", inventory = "shop",
        redeem = "gift", reward = "gift", crate = "gift",
        cookie = "shield", protect = "shield", guard = "shield", antiafk = "shield", antikick = "shield",
        cog = "settings", gear = "settings", preferences = "settings",
        notify = "bell", notification = "bell", alert = "bell",
        exit = "logout", leave = "logout", portal = "logout",
        profile = "player", user = "player", character = "player", avatar = "player",
        privacy = "lock", secure = "lock", locked = "lock",
        code = "terminal", console = "terminal", executor = "terminal", cli = "terminal",
        book = "docs", guide = "docs", wiki = "docs",
        zap = "bolt", setup = "bolt", boost = "bolt", movement = "bolt", speed = "bolt", fps = "bolt",
        config = "sliders", tune = "sliders", controls = "sliders",
        spark = "lab", sparkles = "lab", material = "lab", magic = "lab",
        globe = "world", earth = "world", serverhop = "world", region = "world",
        esp = "eye", vision = "eye", visible = "eye", visuals = "eye",
        hide = "eye-off", invisible = "eye-off", stealth = "eye-off",
        fullbright = "sun", day = "sun", light = "sun", brightness = "sun",
        dark = "moon", night = "moon", sleep = "moon",
        droplet = "drop", glass = "drop", blur = "drop", liquid = "drop",
        theme = "palette", color = "palette", paint = "palette",
        fov = "camera", screenshot = "camera", freecam = "camera",
        stack = "layers", ui = "layers", windows = "layers", cube = "layers",
        combat = "sword", attack = "sword", killaura = "sword", weapon = "sword", pvp = "sword",
        crosshair = "target", aim = "target", aimbot = "target", silentaim = "target",
        kill = "skull", danger = "skull", boss = "skull",
        fire = "flame", hot = "flame", rage = "flame",
        scanner = "radar", sonar = "radar", tracker = "radar",
        autofarm = "magnet", collect = "magnet", pull = "magnet", bring = "magnet",
        game = "gamepad", controller = "gamepad",
        noclip = "ghost", phase = "ghost", spectate = "ghost", phantom = "ghost",
        fly = "rocket", launch = "rocket", fast = "rocket",
        ["map-pin"] = "teleport", pin = "teleport", waypoint = "teleport", location = "teleport",
        navigate = "compass", direction = "compass",
        health = "heart", godmode = "heart", heal = "heart", favorite = "heart",
        leaderboard = "trophy", rank = "trophy",
        network = "wifi", ping = "wifi", connection = "wifi", signal = "wifi",
        ram = "cpu", hardware = "cpu", performance = "cpu",
        pulse = "activity", telemetry = "activity", stats = "activity", chart = "activity",
        time = "clock", timer = "clock", schedule = "clock",
        shutdown = "power", unload = "power",
        keybind = "key", license = "key", auth = "key", token = "key",
        run = "play", execute = "play", start = "play",
        reload = "refresh", rejoin = "refresh", sync = "refresh", reset = "refresh",
        find = "search", magnify = "search", lookup = "search",
        clipboard = "copy", duplicate = "copy",
        delete = "trash", clear = "trash", remove = "trash",
        pencil = "edit", rename = "edit", write = "edit",
        url = "link", webhook = "link",
        bookmark = "star", featured = "star", fav = "star",
        success = "check", ok = "check", done = "check",
        x = "close", cancel = "close", dismiss = "close",
        minus = "minimize", collapse = "minimize",
        add = "plus", new = "plus", create = "plus",
        hamburger = "menu", drawer = "menu", bars = "menu",
        select = "updown", sort = "updown", dropdown = "updown",
        warning = "warn", caution = "warn", error = "warn",
        about = "info", help = "info",
        community = "discord", chat = "discord",
        logo = "reconnect", brand = "reconnect",
    }

    local packSet = {}
    for _, n in ipairs(Icons.PackNames) do
        packSet[n] = true
    end

    local customAssetCache = {} -- canonicalName -> customAssetUri
    local inflightFetches = {}  -- canonicalName -> { ImageLabel, ... }
    local failedFetches = {}    -- canonicalName -> true

    local function getCustomAssetFn()
        return (typeof(getcustomasset) == "function" and getcustomasset)
            or (typeof(getsynasset) == "function" and getsynasset)
            or nil
    end

    local function canCacheRemote()
        return ENABLE_REMOTE_PACK
            and getCustomAssetFn() ~= nil
            and typeof(writefile) == "function"
            and typeof(isfile) == "function"
    end

    local function ensureCacheFolder()
        if typeof(isfolder) == "function" and typeof(makefolder) == "function" then
            if not isfolder("ReconnectGlassHub") then
                pcall(makefolder, "ReconnectGlassHub")
            end
            if not isfolder(CACHE_DIR) then
                pcall(makefolder, CACHE_DIR)
            end
        end
    end

    function Icons.ResolveName(name)
        if typeof(name) ~= "string" then
            return "lab"
        end
        if string.sub(name, 1, 13) == "rbxassetid://" or string.sub(name, 1, 11) == "rbxasset://" then
            return name
        end
        local lower = string.lower(name)
        return Icons.Aliases[lower] or lower
    end

    function Icons.SetBaseUrl(url)
        if typeof(url) == "string" and #url > 0 then
            BASE_URL = string.gsub(url, "/+$", "")
            table.clear(failedFetches)
        end
    end

    function Icons.SetRemoteEnabled(enabled)
        ENABLE_REMOTE_PACK = enabled and true or false
    end

    function Icons.Register(name, assetId)
        if typeof(name) == "string" and typeof(assetId) == "string" then
            Icons.Assets[string.lower(name)] = assetId
        end
    end

    function Icons.List()
        local copy = {}
        for i = 1, #Icons.PackNames do
            copy[i] = Icons.PackNames[i]
        end
        return copy
    end

    -- Resolve embedded 48x48 Reconnect squircle PNG immediately via writefile + getcustomasset
    local function getCachedCustomAsset(canonical)
        if customAssetCache[canonical] then
            return customAssetCache[canonical]
        end
        local fn = getCustomAssetFn()
        if not fn or typeof(writefile) ~= "function" or typeof(isfile) ~= "function" then
            return nil
        end

        local path = CACHE_DIR .. "/" .. canonical .. ".png"
        local okExists, exists = pcall(isfile, path)

        -- Materialize embedded squircle PNG instantaneously on first use (zero network!)
        if (not okExists or not exists) and EMBEDDED_PNGS[canonical] then
            ensureCacheFolder()
            local okDec, rawPng = pcall(decodeBase64, EMBEDDED_PNGS[canonical])
            if okDec and typeof(rawPng) == "string" and #rawPng > 32 and string.sub(rawPng, 1, 4) == "\137PNG" then
                local okWrite = pcall(writefile, path, rawPng)
                if okWrite then
                    exists = true
                end
            end
        end

        if exists then
            local okUri, uri = pcall(fn, path)
            if okUri and typeof(uri) == "string" and #uri > 0 then
                customAssetCache[canonical] = uri
                return uri
            end
        end
        return nil
    end

    -- Asynchronously download the 64x64 pure-white squircle PNG from reconnect_user_dashboard
    local function fetchRemoteIconAsync(canonical, imgLabel)
        if not canCacheRemote() or not packSet[canonical] or failedFetches[canonical] then
            return
        end
        if inflightFetches[canonical] then
            table.insert(inflightFetches[canonical], imgLabel)
            return
        end
        inflightFetches[canonical] = { imgLabel }

        task.spawn(function()
            local url = BASE_URL .. "/" .. canonical .. ".png"
            local okHttp, body = pcall(function()
                return game:HttpGet(url)
            end)

            -- Validate PNG magic header (\137PNG) so a 404 HTML page is never cached!
            if okHttp and typeof(body) == "string" and #body > 32 and string.sub(body, 1, 4) == "\137PNG" then
                ensureCacheFolder()
                local path = CACHE_DIR .. "/" .. canonical .. ".png"
                local okWrite = pcall(writefile, path, body)
                if okWrite then
                    local fn = getCustomAssetFn()
                    local okUri, uri = pcall(fn, path)
                    if okUri and typeof(uri) == "string" and #uri > 0 then
                        customAssetCache[canonical] = uri
                        local waiters = inflightFetches[canonical]
                        if waiters then
                            for _, lbl in ipairs(waiters) do
                                if lbl and lbl.Parent then
                                    lbl.Image = uri
                                    lbl.ImageTransparency = 0
                                end
                            end
                        end
                        inflightFetches[canonical] = nil
                        return
                    end
                end
            end

            failedFetches[canonical] = true
            inflightFetches[canonical] = nil
        end)
    end

    -- Minimal crisp vector fallback (only used for icons like "menu", "search", "plus" if remote PNG isn't reachable)
    local function makeBar(parent, w, h, x, y, rot, col)
        local f = Instance.new("Frame")
        f.AnchorPoint = Vector2.new(0.5, 0.5)
        f.Position = UDim2.fromScale(x, y)
        f.Size = UDim2.fromScale(w, h)
        f.Rotation = rot or 0
        f.BackgroundColor3 = col
        f.BorderSizePixel = 0
        f.ZIndex = parent.ZIndex + 1
        f.Parent = parent
        local c = Instance.new("UICorner")
        c.CornerRadius = UDim.new(1, 0)
        c.Parent = f
        return f
    end

    local function makeRing(parent, w, h, x, y, thickness, col)
        local f = Instance.new("Frame")
        f.AnchorPoint = Vector2.new(0.5, 0.5)
        f.Position = UDim2.fromScale(x, y)
        f.Size = UDim2.fromScale(w, h)
        f.BackgroundTransparency = 1
        f.BorderSizePixel = 0
        f.ZIndex = parent.ZIndex + 1
        f.Parent = parent
        local c = Instance.new("UICorner")
        c.CornerRadius = UDim.new(1, 0)
        c.Parent = f
        local s = Instance.new("UIStroke")
        s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        s.Color = col
        s.Thickness = thickness or 1.6
        s.Parent = f
        return f
    end

    local function drawMinimalVector(holder, canonical, col)
        if canonical == "menu" then
            makeBar(holder, 0.78, 0.13, 0.5, 0.25, 0, col)
            makeBar(holder, 0.78, 0.13, 0.5, 0.50, 0, col)
            makeBar(holder, 0.78, 0.13, 0.5, 0.75, 0, col)
        elseif canonical == "search" then
            makeRing(holder, 0.56, 0.56, 0.42, 0.42, 1.7, col)
            makeBar(holder, 0.36, 0.14, 0.75, 0.75, 45, col)
        elseif canonical == "plus" then
            makeBar(holder, 0.72, 0.14, 0.5, 0.5, 0, col)
            makeBar(holder, 0.14, 0.72, 0.5, 0.5, 0, col)
        else
            makeRing(holder, 0.64, 0.64, 0.5, 0.5, 1.6, col)
        end
    end

    function Icons.SetColor(iconObj, color)
        if not iconObj or not iconObj.Parent then return end
        if iconObj:IsA("ImageLabel") then
            iconObj.ImageColor3 = color
        elseif iconObj:IsA("TextLabel") then
            iconObj.TextColor3 = color
        else
            for _, desc in ipairs(iconObj:GetDescendants()) do
                if desc:IsA("ImageLabel") then
                    desc.ImageColor3 = color
                elseif desc:IsA("Frame") and desc.BackgroundTransparency < 1 then
                    desc.BackgroundColor3 = color
                elseif desc:IsA("UIStroke") then
                    desc.Color = color
                elseif desc:IsA("TextLabel") then
                    desc.TextColor3 = color
                end
            end
        end
    end

    function Icons.Create(parent, iconName, sizePx, color)
        sizePx = sizePx or 16
        color = color or Color3.fromRGB(245, 248, 255)
        local canonical = Icons.ResolveName(iconName)

        -- Direct rbxassetid:// / rbxasset:// passthrough
        if string.sub(canonical, 1, 13) == "rbxassetid://" or string.sub(canonical, 1, 11) == "rbxasset://" then
            local img = Instance.new("ImageLabel")
            img.Name = "Icon"
            img.BackgroundTransparency = 1
            img.Size = UDim2.fromOffset(sizePx, sizePx)
            img.Image = canonical
            img.ImageColor3 = color
            img.ScaleType = Enum.ScaleType.Fit
            img.ZIndex = (parent and parent.ZIndex or 4) + 1
            img.Parent = parent
            return img, "Image"
        end

        -- Check instant cached dashboard PNG first, then instant verified rbxassetid://
        local cachedUri = getCachedCustomAsset(canonical)
        local fallbackAsset = Icons.Assets[canonical]

        if cachedUri or fallbackAsset then
            local img = Instance.new("ImageLabel")
            img.Name = "Icon_" .. canonical
            img.BackgroundTransparency = 1
            img.Size = UDim2.fromOffset(sizePx, sizePx)
            img.Image = cachedUri or fallbackAsset
            img.ImageColor3 = color
            img.ScaleType = Enum.ScaleType.Fit
            img.ZIndex = (parent and parent.ZIndex or 4) + 1
            img.Parent = parent

            -- Upgrade seamlessly to the dashboard squircle PNG once downloaded
            if not cachedUri and packSet[canonical] then
                fetchRemoteIconAsync(canonical, img)
            end
            return img, "Image"
        end

        -- Minimal crisp vector fallback + optional background PNG upgrade
        local holder = Instance.new("Frame")
        holder.Name = "Icon_" .. canonical
        holder.BackgroundTransparency = 1
        holder.Size = UDim2.fromOffset(sizePx, sizePx)
        holder.ZIndex = (parent and parent.ZIndex or 4) + 1
        holder.Parent = parent

        drawMinimalVector(holder, canonical, color)

        if canCacheRemote() and packSet[canonical] and not failedFetches[canonical] then
            local overlayImg = Instance.new("ImageLabel")
            overlayImg.Name = "RemoteUpgrade"
            overlayImg.BackgroundTransparency = 1
            overlayImg.Size = UDim2.fromScale(1, 1)
            overlayImg.Image = ""
            overlayImg.ImageTransparency = 1
            overlayImg.ImageColor3 = color
            overlayImg.ScaleType = Enum.ScaleType.Fit
            overlayImg.ZIndex = holder.ZIndex + 2
            overlayImg.Parent = holder

            overlayImg:GetPropertyChangedSignal("Image"):Connect(function()
                if overlayImg.Image ~= "" then
                    for _, child in ipairs(holder:GetChildren()) do
                        if child ~= overlayImg then
                            child:Destroy()
                        end
                    end
                end
            end)
            fetchRemoteIconAsync(canonical, overlayImg)
        end

        return holder, "Vector"
    end

    -- Apple Settings-style rounded colored icon badge
    function Icons.CreateBadge(parent, iconName, bgColor, sizePx)
        sizePx = sizePx or 26
        local badge = Instance.new("Frame")
        badge.Name = "IconBadge"
        badge.Size = UDim2.fromOffset(sizePx, sizePx)
        badge.BackgroundColor3 = bgColor or Color3.fromRGB(10, 132, 255)
        badge.BorderSizePixel = 0
        badge.ZIndex = (parent and parent.ZIndex or 4) + 1
        badge.Parent = parent

        local corner = Instance.new("UICorner")
        corner.CornerRadius = UDim.new(0, math.floor(sizePx * 0.28))
        corner.Parent = badge

        local grad = Instance.new("UIGradient")
        grad.Rotation = 135
        grad.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(210, 216, 230)),
        })
        grad.Parent = badge

        local icon, kind = Icons.Create(badge, iconName, math.floor(sizePx * 0.62), Color3.fromRGB(255, 255, 255))
        icon.AnchorPoint = Vector2.new(0.5, 0.5)
        icon.Position = UDim2.fromScale(0.5, 0.5)

        return badge, icon, kind
    end

    return Icons
end

__modules["Glass"] = function()
    -- Reconnect Glass Hub :: True Roblox Liquid Glass & Per-Panel Acrylic Engine
    -- Combines:
    --   1. Real Per-Panel Acrylic Frosted Blur + Refraction (DepthOfFieldEffect + camera-locked Glass SpecialMesh)
    --      -> Blurs & refracts ONLY behind each glass panel while keeping the 3D world outside razor sharp!
    --   2. Real Feathered 9-Slice Soft Drop Shadow (rbxassetid://8992230677) — ZERO hard rectangle ghost boxes!
    --   3. Frosted Micro-Grain Noise Layer (rbxassetid://9968344227) + Liquid Depth Gradient
    --   4. Delicate 1px Specular Bevel Rim (UIStroke + diagonal chromatic UIGradient + cursor parallax)
    --   5. Optional Global BlurEffect fallback for low-spec mobile devices (Graphics 1-7)

    local Glass = {}

    local Services = nil
    local Spring = nil
    local Theme = nil

    local surfaces = {}
    local surfaceCount = 0
    local acrylicBinders = {} -- active per-panel Glass blur panes

    -- Lighting effects
    local dofEffect = nil
    local savedDofs = {}
    local blurFolder = nil
    local globalBlurEffect = nil
    local globalBlurSpring = nil

    local hubVisible = true
    local parallaxConn = nil
    local camConns = {}
    local themeUnsub = nil
    local pointerNorm = Vector2.new(0, 0)

    local SHADOW_ASSET = "rbxassetid://8992230677"
    local NOISE_ASSET  = "rbxassetid://9968344227"

    local function mapRange(v, inMin, inMax, outMin, outMax)
        return (v - inMin) * (outMax - outMin) / (inMax - inMin) + outMin
    end

    local function screenToWorld(pos2d, distance)
        local cam = Services.Workspace.CurrentCamera
        if not cam then return Vector3.zero end
        local ray = cam:ScreenPointToRay(pos2d.X, pos2d.Y)
        return ray.Origin + ray.Direction * distance
    end

    local function getAcrylicInset()
        local cam = Services.Workspace.CurrentCamera
        local vpY = cam and cam.ViewportSize.Y or 720
        return mapRange(vpY, 0, 2560, 6, 42)
    end

    -- ============================================================
    -- PER-PANEL REAL ACRYLIC BLUR (DepthOfField + Glass SpecialMesh)
    -- ============================================================
    local function ensureDofAndFolder()
        if not blurFolder or not blurFolder.Parent then
            local cam = Services.Workspace.CurrentCamera
            if cam then
                local existing = cam:FindFirstChild("ReconnectGlassAcrylic")
                if existing then existing:Destroy() end
                blurFolder = Instance.new("Folder")
                blurFolder.Name = "ReconnectGlassAcrylic"
                blurFolder.Parent = cam
            end
        end

        if not dofEffect then
            -- Save existing DepthOfFieldEffects so we restore them cleanly on destroy
            table.clear(savedDofs)
            for _, child in ipairs(Services.Lighting:GetChildren()) do
                if child:IsA("DepthOfFieldEffect") and child.Name ~= "ReconnectGlassDOF" then
                    savedDofs[child] = child.Enabled
                end
            end
            dofEffect = Instance.new("DepthOfFieldEffect")
            dofEffect.Name = "ReconnectGlassDOF"
            dofEffect.FarIntensity = 0
            dofEffect.FocusDistance = 0.05
            dofEffect.InFocusRadius = 0.1
            dofEffect.NearIntensity = 1
            dofEffect.Enabled = false
        end
    end

    local function syncAcrylicSystem()
        if not Services then return end
        local wantAcrylic = hubVisible and Theme.State.AcrylicBlur and not Theme.State.ReducedTransparency

        if wantAcrylic then
            ensureDofAndFolder()
            for eff in pairs(savedDofs) do
                if eff and eff.Parent then
                    pcall(function() eff.Enabled = false end)
                end
            end
            if dofEffect then
                dofEffect.Parent = Services.Lighting
                dofEffect.Enabled = true
            end
        else
            if dofEffect then
                dofEffect.Enabled = false
                dofEffect.Parent = nil
            end
            for eff, wasEnabled in pairs(savedDofs) do
                if eff and eff.Parent then
                    pcall(function() eff.Enabled = wasEnabled end)
                end
            end
        end

        for binder in pairs(acrylicBinders) do
            binder:Update()
        end
    end

    local function isActuallyVisible(guiObj)
        local cur = guiObj
        while cur do
            if cur:IsA("GuiObject") and not cur.Visible then
                return false
            elseif cur:IsA("ScreenGui") and not cur.Enabled then
                return false
            end
            cur = cur.Parent
        end
        return true
    end

    -- Attach a real 3D camera-locked Glass mesh behind a specific GuiObject
    function Glass.AttachAcrylicBlur(targetFrame, distance)
        if not Services or not targetFrame then return nil end
        ensureDofAndFolder()

        local part = Instance.new("Part")
        part.Name = "AcrylicPane"
        part.Color = Color3.new(0, 0, 0)
        part.Material = Enum.Material.Glass
        part.Size = Vector3.new(1, 1, 0)
        part.Anchored = true
        part.CanCollide = false
        part.CanTouch = false
        part.CanQuery = false
        part.Locked = true
        part.CastShadow = false
        part.Transparency = 1

        local mesh = Instance.new("SpecialMesh")
        mesh.Name = "Mesh"
        mesh.MeshType = Enum.MeshType.Brick
        mesh.Offset = Vector3.new(0, 0, -0.000001)
        mesh.Parent = part

        part.Parent = blurFolder

        local dist = distance or 0.001
        local binder = {
            frame = targetFrame,
            part = part,
            mesh = mesh,
            conns = {},
            alive = true,
        }

        function binder:Update()
            if not self.alive or not self.part or not self.part.Parent then return end
            local want = hubVisible
                and Theme.State.AcrylicBlur
                and not Theme.State.ReducedTransparency
                and self.frame
                and self.frame.Parent
                and isActuallyVisible(self.frame)

            if not want then
                self.part.Transparency = 1
                return
            end

            local cam = Services.Workspace.CurrentCamera
            if not cam then
                self.part.Transparency = 1
                return
            end

            local absPos = self.frame.AbsolutePosition
            local absSize = self.frame.AbsoluteSize
            if absSize.X < 10 or absSize.Y < 10 then
                self.part.Transparency = 1
                return
            end

            -- Clip check against viewport bounds (prevents off-screen scrolled cards from leaking blur)
            local vp = cam.ViewportSize
            local x1 = math.clamp(absPos.X, 0, vp.X)
            local y1 = math.clamp(absPos.Y, 0, vp.Y)
            local x2 = math.clamp(absPos.X + absSize.X, 0, vp.X)
            local y2 = math.clamp(absPos.Y + absSize.Y, 0, vp.Y)

            -- Also respect ancestor ScrollingFrame clipping bounds if inside one!
            local scroll = self.frame:FindFirstAncestorOfClass("ScrollingFrame")
            if scroll then
                local sp = scroll.AbsolutePosition
                local ss = scroll.AbsoluteSize
                x1 = math.max(x1, sp.X)
                y1 = math.max(y1, sp.Y)
                x2 = math.min(x2, sp.X + ss.X)
                y2 = math.min(y2, sp.Y + ss.Y)
            end

            local inset = getAcrylicInset()
            x1 = x1 + inset * 0.5
            y1 = y1 + inset * 0.5
            x2 = x2 - inset * 0.5
            y2 = y2 - inset * 0.5

            if (x2 - x1) < 8 or (y2 - y1) < 8 then
                self.part.Transparency = 1
                return
            end

            local tl = screenToWorld(Vector2.new(x1, y1), dist)
            local tr = screenToWorld(Vector2.new(x2, y1), dist)
            local br = screenToWorld(Vector2.new(x2, y2), dist)

            local w = (tr - tl).Magnitude
            local h = (tr - br).Magnitude
            local cf = cam.CFrame

            self.part.CFrame = CFrame.fromMatrix((tl + br) * 0.5, cf.XVector, cf.YVector, cf.ZVector)
            self.mesh.Scale = Vector3.new(w, h, 0)
            self.part.Transparency = 0.98
        end

        function binder:Destroy()
            if not self.alive then return end
            self.alive = false
            acrylicBinders[self] = nil
            for _, c in ipairs(self.conns) do
                pcall(function() c:Disconnect() end)
            end
            table.clear(self.conns)
            if self.part then
                pcall(function() self.part:Destroy() end)
                self.part = nil
            end
        end

        table.insert(binder.conns, targetFrame:GetPropertyChangedSignal("AbsolutePosition"):Connect(function()
            binder:Update()
        end))
        table.insert(binder.conns, targetFrame:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
            binder:Update()
        end))
        table.insert(binder.conns, targetFrame:GetPropertyChangedSignal("Visible"):Connect(function()
            binder:Update()
        end))
        targetFrame.Destroying:Connect(function()
            binder:Destroy()
        end)

        acrylicBinders[binder] = true
        binder:Update()
        return binder
    end

    -- ============================================================
    -- OPTIONAL GLOBAL BLUR FALLBACK (for low Graphics 1-7 devices)
    -- ============================================================
    local function ensureGlobalBlur()
        if globalBlurEffect and globalBlurEffect.Parent then
            return globalBlurEffect
        end
        local existing = Services.Lighting:FindFirstChild("ReconnectGlassBlur")
        if existing and existing:IsA("BlurEffect") then
            globalBlurEffect = existing
        else
            globalBlurEffect = Instance.new("BlurEffect")
            globalBlurEffect.Name = "ReconnectGlassBlur"
            globalBlurEffect.Size = 0
            globalBlurEffect.Enabled = false
            globalBlurEffect.Parent = Services.Lighting
        end

        if not globalBlurSpring then
            globalBlurSpring = Spring.new(0, 220, 24, function(val)
                if globalBlurEffect and globalBlurEffect.Parent then
                    local clamped = math.max(0, val)
                    globalBlurEffect.Size = clamped
                    globalBlurEffect.Enabled = clamped > 0.15
                end
            end)
        end
        return globalBlurEffect
    end

    function Glass.UpdateBlurTarget()
        if not Services then return end
        local wantGlobal = hubVisible and Theme.State.BlurEnabled and not Theme.State.ReducedTransparency
        local targetSize = wantGlobal and math.clamp(Theme.State.BlurAmount, 0, 28) or 0
        if targetSize > 0 or globalBlurEffect then
            ensureGlobalBlur()
            if globalBlurSpring then
                globalBlurSpring:SetTarget(targetSize)
            end
        end
    end

    -- ============================================================
    -- INIT & CAMERA HOOKS
    -- ============================================================
    local function hookCamera(cam)
        for _, c in ipairs(camConns) do
            pcall(function() c:Disconnect() end)
        end
        table.clear(camConns)
        if not cam then return end

        local function updateAllAcrylic()
            if not hubVisible or not Theme.State.AcrylicBlur then return end
            for binder in pairs(acrylicBinders) do
                binder:Update()
            end
        end

        table.insert(camConns, cam:GetPropertyChangedSignal("CFrame"):Connect(updateAllAcrylic))
        table.insert(camConns, cam:GetPropertyChangedSignal("ViewportSize"):Connect(updateAllAcrylic))
        table.insert(camConns, cam:GetPropertyChangedSignal("FieldOfView"):Connect(updateAllAcrylic))
    end

    function Glass.Init(deps)
        Services = deps.Services
        Spring = deps.Spring
        Theme = deps.Theme

        hookCamera(Services.Workspace.CurrentCamera)
        table.insert(camConns, Services.Workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(function()
            hookCamera(Services.Workspace.CurrentCamera)
            syncAcrylicSystem()
        end))

        themeUnsub = Theme.Subscribe(function()
            Glass.RefreshAll()
            Glass.UpdateBlurTarget()
            syncAcrylicSystem()
        end)

        parallaxConn = Services.UserInputService.InputChanged:Connect(function(input)
            if not hubVisible or Theme.State.ReducedMotion or Theme.State.Parallax <= 0.01 then
                return
            end
            if input.UserInputType == Enum.UserInputType.MouseMovement then
                local vp = Services.GetViewportSize()
                if vp.X > 0 and vp.Y > 0 then
                    local nx = ((input.Position.X / vp.X) - 0.5) * 2
                    local ny = ((input.Position.Y / vp.Y) - 0.5) * 2
                    pointerNorm = Vector2.new(math.clamp(nx, -1, 1), math.clamp(ny, -1, 1))
                    Glass._updateParallax()
                end
            end
        end)
    end

    function Glass.GetElementCount()
        return surfaceCount
    end

    function Glass.SetHubVisible(visible)
        hubVisible = visible and true or false
        Glass.UpdateBlurTarget()
        syncAcrylicSystem()
    end

    function Glass.RefreshAcrylic()
        for binder in pairs(acrylicBinders) do
            binder:Update()
        end
    end

    -- ============================================================
    -- SURFACE STYLING & CREATION
    -- ============================================================
    function Glass._applySurfaceStyle(record)
        local frame = record.frame
        if not frame or not frame.Parent then
            return false
        end

        local pal = Theme.GetPalette()
        local role = record.role or "Card"

        local fillColor = record.customColor
        if not fillColor then
            if role == "Sidebar" or role == "Popover" then
                fillColor = pal.SidebarBg
            elseif role == "Control" or role == "Pill" then
                fillColor = pal.Mode == "Light" and pal.PillBg or pal.PillBg
            elseif role == "Lens" then
                fillColor = pal.Mode == "Light" and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(220, 232, 252)
            else
                fillColor = pal.CardBg
            end
        end

        frame.BackgroundColor3 = fillColor
        if record.transparencyOverride ~= nil then
            frame.BackgroundTransparency = record.transparencyOverride
        else
            frame.BackgroundTransparency = Theme.GetSurfaceTransparency(role)
        end

        -- Subtle vertical glass depth gradient on main frosted panels
        if record.bodyGrad and not record.customColor then
            if role == "Sidebar" or role == "Popover" then
                record.bodyGrad.Color = ColorSequence.new({
                    ColorSequenceKeypoint.new(0, pal.SidebarGradTop),
                    ColorSequenceKeypoint.new(0.45, pal.SidebarBg),
                    ColorSequenceKeypoint.new(1, pal.SidebarGradBot),
                })
            else
                record.bodyGrad.Color = ColorSequence.new({
                    ColorSequenceKeypoint.new(0, pal.CardGradTop),
                    ColorSequenceKeypoint.new(0.5, pal.CardBg),
                    ColorSequenceKeypoint.new(1, pal.CardGradBot),
                })
            end
        end

        if record.corner and not record.pill and not record.fixedRadius then
            local r = (role == "Sidebar" or role == "Popover") and Theme.State.CornerRadius or Theme.State.CardRadius
            record.corner.CornerRadius = UDim.new(0, r)
        end

        -- Delicate specular bevel rim
        if record.stroke and record.rimGrad then
            local colorSeq, transSeq = Theme.GetRimSequence()
            record.stroke.Thickness = record.strokeThickness or Theme.State.RimThickness
            record.rimGrad.Color = colorSeq
            record.rimGrad.Transparency = transSeq
        end

        -- Inner specular sheen
        if record.sheenGrad then
            record.sheenGrad.Color = ColorSequence.new(pal.SheenColor)
            record.sheenGrad.Transparency = Theme.GetSheenSequence()
        end

        -- Frosted micro-grain noise
        if record.noise then
            local nAlpha = Theme.State.ReducedTransparency and 1 or (1 - math.clamp(Theme.State.NoiseOpacity, 0, 0.25))
            record.noise.ImageTransparency = nAlpha
        end

        -- Top inner caustic light line (inset 0 1px 0 rgba(255,255,255,0.35))
        if record.topEdge then
            local sheen = math.clamp(Theme.State.SheenIntensity, 0, 1)
            record.topEdge.BackgroundColor3 = pal.RimLight
            record.topEdge.BackgroundTransparency = 1 - (sheen * (pal.Mode == "Light" and 0.78 or 0.48))
        end

        -- Bottom inner depth shade (inset 0 -1px 0 rgba(0,0,0,0.22))
        if record.bottomEdge then
            record.bottomEdge.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
            record.bottomEdge.BackgroundTransparency = pal.Mode == "Light" and 0.86 or 0.68
        end

        -- Feathered 9-slice soft shadow (NO ugly rectangle!)
        if record.shadow then
            local tintShadow = pal.ShadowColor:Lerp(Theme.State.Accent, 0.06 * Theme.State.Dispersion)
            record.shadow.ImageColor3 = tintShadow
            record.shadow.ImageTransparency = 1 - math.clamp(Theme.State.ShadowAlpha * 0.68, 0.14, 0.56)
        end

        return true
    end

    function Glass._updateParallax()
        local strength = math.clamp(Theme.State.Parallax, 0, 1)
        local angleShift = pointerNorm.X * 26 * strength
        local offsetShift = Vector2.new(pointerNorm.X * 0.14 * strength, pointerNorm.Y * 0.14 * strength)

        for record in pairs(surfaces) do
            if record.frame and record.frame.Parent then
                if record.rimGrad then
                    record.rimGrad.Rotation = 135 + angleShift
                end
                if record.sheenGrad then
                    record.sheenGrad.Offset = offsetShift
                end
            end
        end
    end

    function Glass.RefreshAll()
        local dead = nil
        for record in pairs(surfaces) do
            if not Glass._applySurfaceStyle(record) then
                dead = dead or {}
                table.insert(dead, record)
            end
        end
        if dead then
            for i = 1, #dead do
                surfaces[dead[i]] = nil
                surfaceCount = math.max(0, surfaceCount - 1)
            end
        end
    end

    -- Bind a glass card's height strictly to its Content child's AbsoluteSize.Y
    -- Prevents _SoftShadow / decorative layers from ever inflating AutomaticSize!
    function Glass.BindAutoHeight(cardFrame, contentFrame, minHeight)
        minHeight = minHeight or 32
        local function sync()
            if not cardFrame or not cardFrame.Parent or not contentFrame or not contentFrame.Parent then return end
            local h = math.max(minHeight, math.ceil(contentFrame.AbsoluteSize.Y))
            if cardFrame.Size.Y.Offset ~= h then
                cardFrame.Size = UDim2.new(cardFrame.Size.X.Scale, cardFrame.Size.X.Offset, 0, h)
            end
        end
        contentFrame:GetPropertyChangedSignal("AbsoluteSize"):Connect(sync)
        task.defer(sync)
    end

    -- Trigger a smooth glassmorphism specular light sweep across a surface
    function Glass.PlaySweep(record)
        if not record or not record.fxLayer or not record.fxLayer.Parent or Theme.State.ReducedMotion then
            return
        end
        if record._sweeping then return end
        record._sweeping = true

        local band = Instance.new("Frame")
        band.Name = "_SpecSweep"
        band.Size = UDim2.new(0.45, 0, 1.8, 0)
        band.Position = UDim2.new(-0.55, 0, -0.4, 0)
        band.Rotation = 18
        band.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
        band.BackgroundTransparency = 0
        band.BorderSizePixel = 0
        band.Active = false
        band.ZIndex = record.fxLayer.ZIndex + 1
        band.Parent = record.fxLayer

        local grad = Instance.new("UIGradient")
        grad.Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0.0, 1.0),
            NumberSequenceKeypoint.new(0.5, Theme.GetPalette().Mode == "Light" and 0.62 or 0.84),
            NumberSequenceKeypoint.new(1.0, 1.0),
        })
        grad.Parent = band

        local tw = Services.TweenService:Create(
            band,
            TweenInfo.new(0.65, Enum.EasingStyle.Sine, Enum.EasingDirection.Out),
            { Position = UDim2.new(1.25, 0, -0.4, 0) }
        )
        tw.Completed:Connect(function()
            if band and band.Parent then band:Destroy() end
            record._sweeping = false
        end)
        tw:Play()
    end

    function Glass.CreateSurface(opts)
        opts = opts or {}
        local role = opts.Role or "Card"
        local isMajorGlass = (role == "Sidebar" or role == "Card" or role == "Popover" or role == "Lens")

        local frame = Instance.new("Frame")
        frame.Name = opts.Name or "GlassSurface"
        frame.BorderSizePixel = 0
        frame.Size = opts.Size or UDim2.fromOffset(200, 120)
        frame.Position = opts.Position or UDim2.fromOffset(0, 0)
        frame.AnchorPoint = opts.AnchorPoint or Vector2.new(0, 0)
        frame.ClipsDescendants = opts.ClipsDescendants == true
        if opts.ZIndex then frame.ZIndex = opts.ZIndex end
        if opts.LayoutOrder then frame.LayoutOrder = opts.LayoutOrder end
        if opts.AutomaticSize then frame.AutomaticSize = opts.AutomaticSize end
        frame.Parent = opts.Parent

        local corner = Instance.new("UICorner")
        if opts.Pill then
            corner.CornerRadius = UDim.new(1, 0)
        elseif opts.Radius then
            corner.CornerRadius = UDim.new(0, opts.Radius)
        else
            corner.CornerRadius = UDim.new(0, (role == "Sidebar" or role == "Popover") and Theme.State.CornerRadius or Theme.State.CardRadius)
        end
        corner.Parent = frame

        -- Subtle vertical glass depth gradient on major panels (avoids nested clutter on recessed controls)
        local bodyGrad = nil
        if not opts.CustomColor and (role == "Sidebar" or role == "Card" or role == "Popover") then
            bodyGrad = Instance.new("UIGradient")
            bodyGrad.Rotation = 115
            bodyGrad.Parent = frame
        end

        -- Specular Edge Highlight (glassmorphism skill Section 2: lit top-left -> quiet sides -> soft bottom-right)
        local stroke = Instance.new("UIStroke")
        stroke.Name = "GlassRim"
        stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        stroke.Color = Color3.fromRGB(255, 255, 255)
        stroke.Thickness = opts.StrokeThickness or (isMajorGlass and Theme.State.RimThickness or 1.0)
        stroke.Parent = frame

        local rimGrad = Instance.new("UIGradient")
        rimGrad.Name = "RimGradient"
        rimGrad.Rotation = 135
        rimGrad.Parent = stroke

        -- Clipped interior optical effects layer (keeps specular sweep, sheen, grain, top/bottom inset edges razor-clean!)
        local fxLayer = nil
        local sheenGrad = nil
        local topEdge = nil
        local bottomEdge = nil
        local noise = nil

        if opts.Sheen ~= false and (isMajorGlass or role == "Pill") then
            fxLayer = Instance.new("Frame")
            fxLayer.Name = "_GlassFX"
            fxLayer.Size = UDim2.fromScale(1, 1)
            fxLayer.BackgroundTransparency = 1
            fxLayer.BorderSizePixel = 0
            fxLayer.ClipsDescendants = true
            fxLayer.Active = false
            fxLayer.ZIndex = frame.ZIndex
            fxLayer.Parent = frame

            local fxCorner = Instance.new("UICorner")
            fxCorner.CornerRadius = corner.CornerRadius
            fxCorner.Parent = fxLayer

            local sheenLayer = Instance.new("Frame")
            sheenLayer.Name = "_GlassSheen"
            sheenLayer.Size = UDim2.fromScale(1, 1)
            sheenLayer.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
            sheenLayer.BackgroundTransparency = 0
            sheenLayer.BorderSizePixel = 0
            sheenLayer.Active = false
            sheenLayer.ZIndex = frame.ZIndex
            sheenLayer.Parent = fxLayer

            local sheenCorner = Instance.new("UICorner")
            sheenCorner.CornerRadius = corner.CornerRadius
            sheenCorner.Parent = sheenLayer

            sheenGrad = Instance.new("UIGradient")
            sheenGrad.Name = "SheenGradient"
            sheenGrad.Rotation = 128
            sheenGrad.Parent = sheenLayer

            -- Anti-banding frosted micro-grain on major panels (opacity <= 0.05)
            if role == "Sidebar" or role == "Card" or role == "Popover" then
                noise = Instance.new("ImageLabel")
                noise.Name = "_FrostedNoise"
                noise.BackgroundTransparency = 1
                noise.Size = UDim2.fromScale(1, 1)
                noise.Image = NOISE_ASSET
                noise.ScaleType = Enum.ScaleType.Tile
                noise.TileSize = UDim2.fromOffset(128, 128)
                noise.ImageTransparency = 0.96
                noise.Active = false
                noise.ZIndex = frame.ZIndex
                noise.Parent = fxLayer

                local nCorner = Instance.new("UICorner")
                nCorner.CornerRadius = corner.CornerRadius
                nCorner.Parent = noise

                corner:GetPropertyChangedSignal("CornerRadius"):Connect(function()
                    fxCorner.CornerRadius = corner.CornerRadius
                    sheenCorner.CornerRadius = corner.CornerRadius
                    nCorner.CornerRadius = corner.CornerRadius
                end)
            else
                corner:GetPropertyChangedSignal("CornerRadius"):Connect(function()
                    fxCorner.CornerRadius = corner.CornerRadius
                    sheenCorner.CornerRadius = corner.CornerRadius
                end)
            end

            if isMajorGlass then
                -- Inset top highlight (inset 0 1px 0 rgba(255,255,255,0.35))
                topEdge = Instance.new("Frame")
                topEdge.Name = "_TopCaustic"
                topEdge.AnchorPoint = Vector2.new(0.5, 0)
                topEdge.Position = UDim2.new(0.5, 0, 0, 1)
                topEdge.Size = UDim2.new(0.84, 0, 0, 1)
                topEdge.BorderSizePixel = 0
                topEdge.Active = false
                topEdge.ZIndex = frame.ZIndex + 1
                topEdge.Parent = fxLayer

                local edgeGrad = Instance.new("UIGradient")
                edgeGrad.Transparency = NumberSequence.new({
                    NumberSequenceKeypoint.new(0, 1),
                    NumberSequenceKeypoint.new(0.18, 0.20),
                    NumberSequenceKeypoint.new(0.5, 0),
                    NumberSequenceKeypoint.new(0.82, 0.20),
                    NumberSequenceKeypoint.new(1, 1),
                })
                edgeGrad.Parent = topEdge

                -- Inset bottom shade (inset 0 -1px 0 rgba(0,0,0,0.22))
                bottomEdge = Instance.new("Frame")
                bottomEdge.Name = "_BottomShade"
                bottomEdge.AnchorPoint = Vector2.new(0.5, 1)
                bottomEdge.Position = UDim2.new(0.5, 0, 1, -1)
                bottomEdge.Size = UDim2.new(0.84, 0, 0, 1)
                bottomEdge.BorderSizePixel = 0
                bottomEdge.Active = false
                bottomEdge.ZIndex = frame.ZIndex + 1
                bottomEdge.Parent = fxLayer

                local botGrad = Instance.new("UIGradient")
                botGrad.Transparency = NumberSequence.new({
                    NumberSequenceKeypoint.new(0, 1),
                    NumberSequenceKeypoint.new(0.2, 0.25),
                    NumberSequenceKeypoint.new(0.5, 0),
                    NumberSequenceKeypoint.new(0.8, 0.25),
                    NumberSequenceKeypoint.new(1, 1),
                })
                botGrad.Parent = bottomEdge
            end
        end

        -- Real Feathered 9-Slice Soft Drop Shadow
        local shadow = nil
        if opts.Shadow then
            shadow = Instance.new("ImageLabel")
            shadow.Name = "_SoftShadow"
            shadow.BackgroundTransparency = 1
            shadow.Image = SHADOW_ASSET
            shadow.ScaleType = Enum.ScaleType.Slice
            shadow.SliceCenter = Rect.new(99, 99, 99, 99)
            shadow.ImageColor3 = Color3.fromRGB(0, 0, 0)
            shadow.ImageTransparency = 0.62
            shadow.Active = false

            if not frame.ClipsDescendants then
                shadow.AnchorPoint = Vector2.new(0.5, 0.5)
                shadow.Position = UDim2.new(0.5, 0, 0.5, 5)
                shadow.Size = UDim2.new(1, 68, 1, 68)
                shadow.ZIndex = math.max(0, frame.ZIndex - 1)
                shadow.Parent = frame
            elseif opts.Parent then
                shadow.AnchorPoint = frame.AnchorPoint
                shadow.Position = UDim2.new(
                    frame.Position.X.Scale, frame.Position.X.Offset,
                    frame.Position.Y.Scale, frame.Position.Y.Offset + 5
                )
                shadow.Size = UDim2.new(
                    frame.Size.X.Scale, frame.Size.X.Offset + 68,
                    frame.Size.Y.Scale, frame.Size.Y.Offset + 68
                )
                shadow.ZIndex = math.max(0, frame.ZIndex - 1)
                shadow.Parent = opts.Parent

                local syncShadow = function()
                    if not shadow or not shadow.Parent then return end
                    shadow.Visible = frame.Visible
                    shadow.AnchorPoint = frame.AnchorPoint
                    shadow.Position = UDim2.new(
                        frame.Position.X.Scale, frame.Position.X.Offset,
                        frame.Position.Y.Scale, frame.Position.Y.Offset + 5
                    )
                    shadow.Size = UDim2.new(
                        frame.Size.X.Scale, frame.Size.X.Offset + 68,
                        frame.Size.Y.Scale, frame.Size.Y.Offset + 68
                    )
                end
                frame:GetPropertyChangedSignal("Position"):Connect(syncShadow)
                frame:GetPropertyChangedSignal("Size"):Connect(syncShadow)
                frame:GetPropertyChangedSignal("Visible"):Connect(syncShadow)
            end
        end

        -- Attach real per-panel Acrylic 3D Glass blur when requested (Sidebar, Cards, Popovers, Lens)
        local acrylicBinder = nil
        if opts.Acrylic then
            acrylicBinder = Glass.AttachAcrylicBlur(frame, opts.AcrylicDistance)
        end

        local record = {
            frame = frame,
            corner = corner,
            bodyGrad = bodyGrad,
            stroke = stroke,
            rimGrad = rimGrad,
            fxLayer = fxLayer,
            sheenGrad = sheenGrad,
            noise = noise,
            topEdge = topEdge,
            bottomEdge = bottomEdge,
            shadow = shadow,
            acrylic = acrylicBinder,
            role = role,
            pill = opts.Pill == true,
            fixedRadius = opts.Radius ~= nil,
            customColor = opts.CustomColor,
            transparencyOverride = opts.TransparencyOverride,
            strokeThickness = opts.StrokeThickness,
        }

        surfaces[record] = true
        surfaceCount = surfaceCount + 1
        Glass._applySurfaceStyle(record)

        frame.Destroying:Connect(function()
            if surfaces[record] then
                surfaces[record] = nil
                surfaceCount = math.max(0, surfaceCount - 1)
            end
            if shadow and shadow.Parent and shadow.Parent ~= frame then
                shadow:Destroy()
            end
        end)

        return frame, record
    end

    function Glass.Cleanup()
        if themeUnsub then
            themeUnsub()
            themeUnsub = nil
        end
        if parallaxConn then
            parallaxConn:Disconnect()
            parallaxConn = nil
        end
        for _, c in ipairs(camConns) do
            pcall(function() c:Disconnect() end)
        end
        table.clear(camConns)

        for binder in pairs(acrylicBinders) do
            binder:Destroy()
        end
        table.clear(acrylicBinders)

        if dofEffect then
            pcall(function() dofEffect:Destroy() end)
            dofEffect = nil
        end
        for eff, wasEnabled in pairs(savedDofs) do
            if eff and eff.Parent then
                pcall(function() eff.Enabled = wasEnabled end)
            end
        end
        table.clear(savedDofs)

        if blurFolder then
            pcall(function() blurFolder:Destroy() end)
            blurFolder = nil
        end
        if globalBlurSpring then
            globalBlurSpring:Destroy()
            globalBlurSpring = nil
        end
        if globalBlurEffect then
            pcall(function() globalBlurEffect:Destroy() end)
            globalBlurEffect = nil
        end
        table.clear(surfaces)
        surfaceCount = 0
    end

    return Glass
end

__modules["Controls"] = function()
    -- Reconnect Glass Hub :: Core Interactive Controls
    -- Buttons, Button Groups, Liquid Switches, Liquid Lens Sliders, Steppers, Segmented Controls, Cards

    local Controls = {}

    local Services, Spring, Theme, Glass, Icons

    function Controls.Init(deps)
        Services = deps.Services
        Spring = deps.Spring
        Theme = deps.Theme
        Glass = deps.Glass
        Icons = deps.Icons
    end

    -- Helper: bind a TextLabel/UI element to Theme palette updates safely
    function Controls.BindTheme(instance, updater)
        updater(Theme.State, Theme.GetPalette())
        local unsub = Theme.Subscribe(function(state, pal)
            if not instance or not instance.Parent then
                return
            end
            updater(state, pal)
        end)
        instance.Destroying:Connect(unsub)
        return unsub
    end

    -- ============================================================
    -- GLASS CARD / SECTION CONTAINER
    -- ============================================================
    function Controls.CreateCard(parent, opts)
        opts = opts or {}
        local card, record = Glass.CreateSurface({
            Name = opts.Name or "GlassCard",
            Parent = parent,
            Role = opts.Role or "Card",
            Acrylic = false,
            Shadow = opts.Shadow == true,
            Size = UDim2.new(1, 0, 0, 64),
            LayoutOrder = opts.LayoutOrder,
            ClipsDescendants = false,
            ZIndex = opts.ZIndex or 10,
        })

        local content = Instance.new("Frame")
        content.Name = "Content"
        content.BackgroundTransparency = 1
        content.Size = UDim2.new(1, 0, 0, 0)
        content.AutomaticSize = Enum.AutomaticSize.Y
        content.ZIndex = (opts.ZIndex or 10) + 1
        content.Parent = card

        Glass.BindAutoHeight(card, content, 44)

        local pad = Instance.new("UIPadding")
        pad.PaddingTop = UDim.new(0, opts.PaddingTop or 14)
        pad.PaddingBottom = UDim.new(0, opts.PaddingBottom or 14)
        pad.PaddingLeft = UDim.new(0, opts.PaddingX or 16)
        pad.PaddingRight = UDim.new(0, opts.PaddingX or 16)
        pad.Parent = content

        local layout = Instance.new("UIListLayout")
        layout.SortOrder = Enum.SortOrder.LayoutOrder
        layout.Padding = UDim.new(0, opts.Spacing or 10)
        layout.Parent = content

        if opts.Title then
            local headerWrap = Instance.new("Frame")
            headerWrap.Name = "Header"
            headerWrap.BackgroundTransparency = 1
            headerWrap.Size = UDim2.new(1, 0, 0, 0)
            headerWrap.AutomaticSize = Enum.AutomaticSize.Y
            headerWrap.LayoutOrder = 0
            headerWrap.ZIndex = content.ZIndex
            headerWrap.Parent = content

            local hLayout = Instance.new("UIListLayout")
            hLayout.SortOrder = Enum.SortOrder.LayoutOrder
            hLayout.Padding = UDim.new(0, 3)
            hLayout.Parent = headerWrap

            local titleLbl = Instance.new("TextLabel")
            titleLbl.Name = "Title"
            titleLbl.BackgroundTransparency = 1
            titleLbl.Size = UDim2.new(1, 0, 0, 18)
            titleLbl.Font = Enum.Font.GothamBold
            titleLbl.Text = opts.Title
            titleLbl.TextSize = 14
            titleLbl.TextXAlignment = Enum.TextXAlignment.Left
            titleLbl.ZIndex = content.ZIndex
            titleLbl.Parent = headerWrap

            Controls.BindTheme(titleLbl, function(_, pal)
                titleLbl.TextColor3 = pal.TextPrimary
            end)

            if opts.Subtitle then
                local subLbl = Instance.new("TextLabel")
                subLbl.Name = "Subtitle"
                subLbl.BackgroundTransparency = 1
                subLbl.Size = UDim2.new(1, 0, 0, 0)
                subLbl.AutomaticSize = Enum.AutomaticSize.Y
                subLbl.Font = Enum.Font.Gotham
                subLbl.Text = opts.Subtitle
                subLbl.TextSize = 12
                subLbl.TextWrapped = true
                subLbl.TextXAlignment = Enum.TextXAlignment.Left
                subLbl.ZIndex = content.ZIndex
                subLbl.Parent = headerWrap

                Controls.BindTheme(subLbl, function(_, pal)
                    subLbl.TextColor3 = pal.TextSecondary
                end)
            end
        end

        return card, content, record
    end

    -- ============================================================
    -- HAIRLINE DIVIDER
    -- ============================================================
    function Controls.CreateDivider(parent, layoutOrder)
        local div = Instance.new("Frame")
        div.Name = "Divider"
        div.Size = UDim2.new(1, 0, 0, 1)
        div.BorderSizePixel = 0
        div.LayoutOrder = layoutOrder or 0
        div.ZIndex = (parent and parent.ZIndex or 5)
        div.Parent = parent

        Controls.BindTheme(div, function(_, pal)
            div.BackgroundColor3 = pal.Divider
            div.BackgroundTransparency = pal.DividerTrans
        end)

        return div
    end

    -- ============================================================
    -- LIQUID GLASS BUTTON (Regular | Prominent | Clear | Tinted | Outline)
    -- Full runtime changeable color API:
    --   btn:SetColor(Color3 | nil)
    --   btn:SetTextColor(Color3 | nil)
    --   btn:SetBorderColor(Color3 | nil)
    --   btn:SetStyle("Regular" | "Prominent" | "Clear" | "Tinted" | "Outline")
    --   btn:SetText(string)
    --   btn:SetIcon(iconName)
    -- ============================================================
    function Controls.CreateButton(parent, opts)
        opts = opts or {}
        local curStyle = opts.Style or "Regular"
        local height = opts.Height or (opts.Size == "Small" and 28 or (opts.Size == "Large" and 40 or 33))
        local customColor = opts.Color           -- nil = follow Theme.State.Accent (for Prominent/Tinted/Outline)
        local customTextColor = opts.TextColor   -- nil = automatic high-contrast foreground
        local customBorderColor = opts.BorderColor
        local iconSize = opts.Size == "Small" and 13 or 15

        local holder = Instance.new("Frame")
        holder.Name = "Btn_" .. tostring(opts.Text or opts.Icon or "Action")
        holder.BackgroundTransparency = 1
        holder.Size = opts.FullWidth and UDim2.new(1, 0, 0, height) or UDim2.new(0, opts.Width or 0, 0, height)
        if not opts.FullWidth and not opts.Width then
            holder.AutomaticSize = Enum.AutomaticSize.X
        end
        holder.LayoutOrder = opts.LayoutOrder or 0
        holder.ZIndex = opts.ZIndex or (parent and parent.ZIndex + 1 or 6)
        holder.Parent = parent

        local btnFrame, record = Glass.CreateSurface({
            Name = "Surface",
            Parent = holder,
            Role = curStyle == "Clear" and "Lens" or "Pill",
            Pill = true,
            Size = opts.FullWidth and UDim2.fromScale(1, 1) or UDim2.new(0, opts.Width or 0, 1, 0),
            AutomaticSize = (not opts.FullWidth and not opts.Width) and Enum.AutomaticSize.X or Enum.AutomaticSize.None,
            ZIndex = holder.ZIndex,
        })

        local uiScale = Instance.new("UIScale")
        uiScale.Scale = 1
        uiScale.Parent = btnFrame

        local inner = Instance.new("Frame")
        inner.Name = "Inner"
        inner.BackgroundTransparency = 1
        inner.Size = opts.FullWidth and UDim2.fromScale(1, 1) or UDim2.new(0, 0, 1, 0)
        inner.AutomaticSize = opts.FullWidth and Enum.AutomaticSize.None or Enum.AutomaticSize.X
        inner.ZIndex = btnFrame.ZIndex + 2
        inner.Parent = btnFrame

        local pad = Instance.new("UIPadding")
        local hPad = opts.IconOnly and 10 or (opts.Size == "Small" and 12 or 16)
        pad.PaddingLeft = UDim.new(0, hPad)
        pad.PaddingRight = UDim.new(0, hPad)
        pad.Parent = inner

        local row = Instance.new("UIListLayout")
        row.FillDirection = Enum.FillDirection.Horizontal
        row.HorizontalAlignment = Enum.HorizontalAlignment.Center
        row.VerticalAlignment = Enum.VerticalAlignment.Center
        row.SortOrder = Enum.SortOrder.LayoutOrder
        row.Padding = UDim.new(0, 7)
        row.Parent = inner

        local iconObj = nil
        local textLbl = nil

        if opts.Icon then
            iconObj = Icons.Create(inner, opts.Icon, iconSize, Color3.new(1, 1, 1))
            iconObj.LayoutOrder = 1
            iconObj.ZIndex = inner.ZIndex
        end

        if opts.Text and opts.Text ~= "" then
            textLbl = Instance.new("TextLabel")
            textLbl.Name = "Label"
            textLbl.BackgroundTransparency = 1
            textLbl.Size = UDim2.new(0, 0, 1, 0)
            textLbl.AutomaticSize = Enum.AutomaticSize.X
            textLbl.Font = Enum.Font.GothamSemibold
            textLbl.Text = opts.Text
            textLbl.TextSize = opts.Size == "Small" and 12 or (opts.Size == "Large" and 14 or 13)
            textLbl.LayoutOrder = 2
            textLbl.ZIndex = inner.ZIndex
            textLbl.Parent = inner
        end

        local hovering = false

        local function syncColors(state, pal)
            state = state or Theme.State
            pal = pal or Theme.GetPalette()
            local accentNow = customColor or state.Accent
            local isFilled = (curStyle == "Prominent" or curStyle == "Tinted")
            local isOutline = (curStyle == "Outline")

            record.role = (curStyle == "Clear") and "Lens" or "Pill"

            if isFilled then
                record.customColor = accentNow
                local baseT = (curStyle == "Prominent") and 0.10 or 0.28
                record.transparencyOverride = hovering and math.max(0.02, baseT - 0.08) or baseT
            elseif isOutline then
                record.customColor = accentNow
                record.transparencyOverride = hovering and 0.78 or 0.88
            elseif customColor then
                -- Regular/Clear button given an explicit custom Color!
                record.customColor = customColor
                local baseT = (curStyle == "Clear") and 0.78 or 0.42
                record.transparencyOverride = hovering and math.max(0.12, baseT - 0.12) or baseT
            else
                record.customColor = nil
                local baseT = Theme.GetSurfaceTransparency(record.role)
                record.transparencyOverride = hovering and math.max(0.08, baseT - 0.12) or nil
            end

            Glass._applySurfaceStyle(record)

            -- Custom or outline border rim tinting
            if record.stroke then
                if customBorderColor then
                    record.stroke.Color = customBorderColor
                    if record.rimGrad then
                        record.rimGrad.Color = ColorSequence.new(customBorderColor)
                    end
                elseif isOutline then
                    record.stroke.Color = accentNow
                    if record.rimGrad then
                        record.rimGrad.Color = ColorSequence.new(accentNow)
                    end
                else
                    record.stroke.Color = Color3.fromRGB(255, 255, 255)
                end
            end

            -- Pick crisp high-contrast foreground color automatically unless overridden
            local fg = customTextColor
            if not fg then
                if isFilled then
                    -- Auto dark text on very bright fills (like bright cyan/yellow) or crisp white on deep accents
                    local lum = 0.299 * accentNow.R + 0.587 * accentNow.G + 0.114 * accentNow.B
                    fg = (lum > 0.72 and curStyle == "Prominent") and Color3.fromRGB(10, 16, 26) or pal.TextOnAccent
                elseif isOutline then
                    fg = accentNow
                else
                    fg = pal.TextPrimary
                end
            end

            if textLbl then textLbl.TextColor3 = fg end
            if iconObj then Icons.SetColor(iconObj, fg) end
        end

        Controls.BindTheme(holder, syncColors)

        -- Hitbox
        local clickBtn = Instance.new("TextButton")
        clickBtn.Name = "Hitbox"
        clickBtn.BackgroundTransparency = 1
        clickBtn.Size = UDim2.fromScale(1, 1)
        clickBtn.Text = ""
        clickBtn.AutoButtonColor = false
        clickBtn.ZIndex = btnFrame.ZIndex + 4
        clickBtn.Parent = btnFrame

        local scaleSpring = Spring.new(1, 460, 26, function(v)
            if uiScale and uiScale.Parent then
                uiScale.Scale = v
            end
        end)

        clickBtn.MouseEnter:Connect(function()
            hovering = true
            scaleSpring:SetTarget(1.035)
            Glass.PlaySweep(record)
            syncColors()
        end)

        clickBtn.MouseLeave:Connect(function()
            hovering = false
            scaleSpring:SetTarget(1.0)
            syncColors()
        end)

        clickBtn.MouseButton1Down:Connect(function()
            scaleSpring:SetTarget(0.955)
        end)

        clickBtn.MouseButton1Up:Connect(function()
            scaleSpring:SetTarget(hovering and 1.035 or 1.0)
        end)

        clickBtn.Activated:Connect(function()
            scaleSpring:Impulse(0.9)
            Glass.PlaySweep(record)
            if opts.Callback then
                task.spawn(opts.Callback)
            end
        end)

        holder.Destroying:Connect(function()
            scaleSpring:Destroy()
        end)

        local btnApi = {
            Instance = holder,
            Surface = btnFrame,
        }

        function btnApi:SetText(txt)
            if textLbl then textLbl.Text = tostring(txt) end
        end

        function btnApi:SetColor(col)
            customColor = col
            syncColors()
        end

        function btnApi:SetTextColor(col)
            customTextColor = col
            syncColors()
        end

        function btnApi:SetBorderColor(col)
            customBorderColor = col
            syncColors()
        end

        function btnApi:SetStyle(newStyle)
            curStyle = newStyle or "Regular"
            syncColors()
        end

        function btnApi:SetIcon(iconName)
            if iconObj and iconObj.Parent then
                iconObj:Destroy()
                iconObj = nil
            end
            if iconName then
                iconObj = Icons.Create(inner, iconName, iconSize, Color3.new(1, 1, 1))
                iconObj.LayoutOrder = 1
                iconObj.ZIndex = inner.ZIndex
            end
            syncColors()
        end

        return btnApi
    end

    -- ============================================================
    -- BUTTON GROUP ("Related actions share one piece of glass")
    -- ============================================================
    

    -- ============================================================
    -- LIQUID GLASS SWITCH / TOGGLE (with stretch spring)
    -- ============================================================
    function Controls.CreateToggle(parent, opts)
        opts = opts or {}
        local stateVal = opts.Default == true
        local onColor = opts.Color or Theme.Accents.Green

        local row = Instance.new("Frame")
        row.Name = "Toggle_" .. tostring(opts.Title or "Switch")
        row.BackgroundTransparency = 1
        row.Size = UDim2.new(1, 0, 0, opts.Description and 44 or 34)
        row.LayoutOrder = opts.LayoutOrder or 0
        row.ZIndex = opts.ZIndex or (parent and parent.ZIndex + 1 or 6)
        row.Parent = parent

        -- Optional Settings-style colored icon badge (as in rust-glass settings.jpg)
        local leftOffset = 0
        if opts.Icon then
            local badge = Icons.CreateBadge(row, opts.Icon, opts.IconColor or Theme.State.Accent, 26)
            badge.AnchorPoint = Vector2.new(0, 0.5)
            badge.Position = UDim2.new(0, 0, 0.5, 0)
            badge.ZIndex = row.ZIndex + 1
            leftOffset = 36
        end

        local textHolder = Instance.new("Frame")
        textHolder.BackgroundTransparency = 1
        textHolder.Position = UDim2.fromOffset(leftOffset, 0)
        textHolder.Size = UDim2.new(1, -(leftOffset + 58), 1, 0)
        textHolder.ZIndex = row.ZIndex + 1
        textHolder.Parent = row

        local titleLbl = Instance.new("TextLabel")
        titleLbl.BackgroundTransparency = 1
        titleLbl.Size = UDim2.new(1, 0, 0, opts.Description and 20 or 34)
        titleLbl.Position = UDim2.fromOffset(0, opts.Description and 3 or 0)
        titleLbl.Font = Enum.Font.GothamMedium
        titleLbl.Text = opts.Title or "Toggle"
        titleLbl.TextSize = 13
        titleLbl.TextXAlignment = Enum.TextXAlignment.Left
        titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
        titleLbl.ZIndex = row.ZIndex + 1
        titleLbl.Parent = textHolder

        local descLbl = nil
        if opts.Description then
            descLbl = Instance.new("TextLabel")
            descLbl.BackgroundTransparency = 1
            descLbl.Position = UDim2.fromOffset(0, 22)
            descLbl.Size = UDim2.new(1, 0, 0, 16)
            descLbl.Font = Enum.Font.Gotham
            descLbl.Text = opts.Description
            descLbl.TextSize = 11
            descLbl.TextXAlignment = Enum.TextXAlignment.Left
            descLbl.TextTruncate = Enum.TextTruncate.AtEnd
            descLbl.ZIndex = row.ZIndex + 1
            descLbl.Parent = textHolder
        end

        -- Capsule Track (generous touch target on mobile)
        local isMob = Services.IsMobile()
        local trackW, trackH = isMob and 50 or 46, isMob and 28 or 26
        local track = Instance.new("TextButton")
        track.Name = "SwitchTrack"
        track.AnchorPoint = Vector2.new(1, 0.5)
        track.Position = UDim2.new(1, 0, 0.5, 0)
        track.Size = UDim2.fromOffset(trackW, trackH)
        track.BorderSizePixel = 0
        track.Text = ""
        track.AutoButtonColor = false
        track.ZIndex = row.ZIndex + 2
        track.Parent = row

        local trackCorner = Instance.new("UICorner")
        trackCorner.CornerRadius = UDim.new(1, 0)
        trackCorner.Parent = track

        local trackStroke = Instance.new("UIStroke")
        trackStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        trackStroke.Thickness = 1
        trackStroke.Color = Color3.fromRGB(255, 255, 255)
        trackStroke.Transparency = 0.72
        trackStroke.Parent = track

        -- Liquid Pill Thumb (stretches slightly when moving!)
        local knobBaseW, knobH = isMob and 24 or 22, isMob and 22 or 20
        local knob = Instance.new("Frame")
        knob.Name = "Thumb"
        knob.AnchorPoint = Vector2.new(0, 0.5)
        knob.Size = UDim2.fromOffset(knobBaseW, knobH)
        knob.Position = UDim2.new(0, 3, 0.5, 0)
        knob.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
        knob.BorderSizePixel = 0
        knob.ZIndex = row.ZIndex + 3
        knob.Parent = track

        local knobCorner = Instance.new("UICorner")
        knobCorner.CornerRadius = UDim.new(1, 0)
        knobCorner.Parent = knob

        local knobStroke = Instance.new("UIStroke")
        knobStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        knobStroke.Thickness = 1
        knobStroke.Color = Color3.fromRGB(255, 255, 255)
        knobStroke.Transparency = 0.65
        knobStroke.Parent = knob

        local function getTrackColor(on)
            if on then
                return onColor
            end
            return Theme.GetPalette().TrackOff
        end

        local posSpring = Spring.new(stateVal and 1 or 0, 360, 24, function(t, vel)
            if not knob or not knob.Parent then return end
            local clampedT = math.clamp(t, -0.08, 1.08)
            -- Subtle liquid stretch proportional to velocity
            local stretch = math.clamp(math.abs(vel) * 0.85, 0, 5)
            local w = knobBaseW + stretch
            local xLeft = 3
            local xRight = trackW - w - 3
            knob.Size = UDim2.fromOffset(w, knobH)
            knob.Position = UDim2.new(0, xLeft + (xRight - xLeft) * math.clamp(clampedT, 0, 1), 0.5, 0)
        end)

        local colorSpring = Spring.new(getTrackColor(stateVal), 280, 26, function(c)
            if track and track.Parent then
                track.BackgroundColor3 = c
            end
        end)

        local function updateTrackVisual(instant)
            track.BackgroundTransparency = stateVal and 0.06 or 0.56
            posSpring:SetTarget(stateVal and 1 or 0, instant)
            colorSpring:SetTarget(getTrackColor(stateVal), instant)
        end

        Controls.BindTheme(row, function(_, pal)
            titleLbl.TextColor3 = pal.TextPrimary
            if descLbl then
                descLbl.TextColor3 = pal.TextSecondary
            end
            if not stateVal then
                colorSpring:SetTarget(pal.TrackOff, true)
            end
        end)

        updateTrackVisual(true)

        local api = {}

        function api:Set(val, silent)
            local nextVal = val and true or false
            if nextVal == stateVal then
                return
            end
            stateVal = nextVal
            updateTrackVisual(false)
            if not silent and opts.Callback then
                task.spawn(opts.Callback, stateVal)
            end
        end

        function api:Get()
            return stateVal
        end

        track.Activated:Connect(function()
            api:Set(not stateVal, false)
        end)

        row.Destroying:Connect(function()
            posSpring:Destroy()
            colorSpring:Destroy()
        end)

        api.Instance = row
        return api
    end

    -- ============================================================
    -- SIGNATURE RUST-GLASS LIQUID LENS SLIDER
    -- While dragging, the white pill lifts into a clear refractive glass lens
    -- and stretches subtly with pointer motion!
    -- ============================================================
    function Controls.CreateSlider(parent, opts)
        opts = opts or {}
        local minVal = opts.Min or 0
        local maxVal = opts.Max or 100
        local step = opts.Step or 1
        local suffix = opts.Suffix or ""
        local compact = opts.Compact == true
        local fillColor = opts.Color

        local function snapValue(v)
            local clamped = math.clamp(v, minVal, maxVal)
            if step > 0 then
                clamped = math.floor((clamped - minVal) / step + 0.5) * step + minVal
            end
            return math.clamp(clamped, minVal, maxVal)
        end

        local function formatVal(v)
            if step < 1 then
                local decimals = step <= 0.01 and 2 or 1
                return string.format("%." .. decimals .. "f%s", v, suffix)
            end
            return string.format("%d%s", math.floor(v + 0.5), suffix)
        end

        local currentVal = snapValue(opts.Default ~= nil and opts.Default or minVal)

        local container = Instance.new("Frame")
        container.Name = "Slider_" .. tostring(opts.Title or "Value")
        container.BackgroundTransparency = 1
        container.Size = UDim2.new(1, 0, 0, compact and 38 or 44)
        container.LayoutOrder = opts.LayoutOrder or 0
        container.ZIndex = opts.ZIndex or (parent and parent.ZIndex + 1 or 6)
        container.Parent = parent

        local leftOffset = 0
        if opts.Icon then
            local badge = Icons.CreateBadge(container, opts.Icon, opts.IconColor or fillColor or Theme.State.Accent, 24)
            badge.Position = UDim2.fromOffset(0, 10)
            badge.ZIndex = container.ZIndex + 1
            leftOffset = 34
        end

        local titleLbl = nil
        local valLbl = nil

        if opts.Title then
            titleLbl = Instance.new("TextLabel")
            titleLbl.BackgroundTransparency = 1
            titleLbl.Position = UDim2.fromOffset(leftOffset, 0)
            titleLbl.Size = UDim2.new(0.7, -leftOffset, 0, 18)
            titleLbl.Font = Enum.Font.GothamMedium
            titleLbl.Text = opts.Title
            titleLbl.TextSize = compact and 11 or 13
            titleLbl.TextXAlignment = Enum.TextXAlignment.Left
            titleLbl.ZIndex = container.ZIndex + 1
            titleLbl.Parent = container
        end

        if opts.ShowValue ~= false then
            valLbl = Instance.new("TextLabel")
            valLbl.BackgroundTransparency = 1
            valLbl.AnchorPoint = Vector2.new(1, 0)
            valLbl.Position = UDim2.new(1, 0, 0, 0)
            valLbl.Size = UDim2.new(0.32, 0, 0, 18)
            valLbl.Font = Enum.Font.GothamSemibold
            valLbl.Text = formatVal(currentVal)
            valLbl.TextSize = compact and 11 or 12
            valLbl.TextXAlignment = Enum.TextXAlignment.Right
            valLbl.ZIndex = container.ZIndex + 1
            valLbl.Parent = container
        end

        -- Interactive track area (tall touch-friendly hitbox + Active for mobile Touch)
        local isMobSlider = Services.IsMobile()
        local hitH = isMobSlider and 30 or 24
        local hitArea = Instance.new("Frame")
        hitArea.Name = "HitArea"
        hitArea.BackgroundTransparency = 1
        hitArea.Active = true
        hitArea.Position = UDim2.fromOffset(leftOffset, compact and 16 or 19)
        hitArea.Size = UDim2.new(1, -leftOffset, 0, hitH)
        hitArea.ZIndex = container.ZIndex + 2
        hitArea.Parent = container

        local track = Instance.new("Frame")
        track.Name = "Track"
        track.AnchorPoint = Vector2.new(0, 0.5)
        track.Position = UDim2.new(0, 0, 0.5, 0)
        track.Size = UDim2.new(1, 0, 0, 5)
        track.BorderSizePixel = 0
        track.ZIndex = hitArea.ZIndex
        track.Parent = hitArea

        local trackCorner = Instance.new("UICorner")
        trackCorner.CornerRadius = UDim.new(1, 0)
        trackCorner.Parent = track

        local fill = Instance.new("Frame")
        fill.Name = "Fill"
        fill.Size = UDim2.fromScale(0, 1)
        fill.BorderSizePixel = 0
        fill.ZIndex = hitArea.ZIndex + 1
        fill.Parent = track

        local fillCorner = Instance.new("UICorner")
        fillCorner.CornerRadius = UDim.new(1, 0)
        fillCorner.Parent = fill

        -- Liquid Glass Pill Thumb (turns into clear stretching lens on drag!)
        local baseW, baseH = compact and 24 or 28, compact and 16 or 18
        local thumb = Instance.new("Frame")
        thumb.Name = "LiquidLensThumb"
        thumb.AnchorPoint = Vector2.new(0.5, 0.5)
        thumb.Position = UDim2.fromScale(0, 0.5)
        thumb.Size = UDim2.fromOffset(baseW, baseH)
        thumb.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
        thumb.BackgroundTransparency = 0.02
        thumb.BorderSizePixel = 0
        thumb.ZIndex = hitArea.ZIndex + 3
        thumb.Parent = track

        local thumbCorner = Instance.new("UICorner")
        thumbCorner.CornerRadius = UDim.new(1, 0)
        thumbCorner.Parent = thumb

        local thumbStroke = Instance.new("UIStroke")
        thumbStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        thumbStroke.Color = Color3.fromRGB(255, 255, 255)
        thumbStroke.Thickness = 1.4
        thumbStroke.Transparency = 0.72
        thumbStroke.Parent = thumb

        local thumbGrad = Instance.new("UIGradient")
        thumbGrad.Rotation = 135
        thumbGrad.Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.05),
            NumberSequenceKeypoint.new(0.5, 0.58),
            NumberSequenceKeypoint.new(1, 0.15),
        })
        thumbGrad.Parent = thumbStroke

        -- Subtle inner glare inside the lens when active
        local lensGlare = Instance.new("Frame")
        lensGlare.Name = "LensGlare"
        lensGlare.AnchorPoint = Vector2.new(0.5, 0)
        lensGlare.Position = UDim2.new(0.5, 0, 0, 2)
        lensGlare.Size = UDim2.new(0.65, 0, 0, 2)
        lensGlare.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
        lensGlare.BackgroundTransparency = 1
        lensGlare.BorderSizePixel = 0
        lensGlare.ZIndex = thumb.ZIndex + 1
        lensGlare.Parent = thumb

        local glareCorner = Instance.new("UICorner")
        glareCorner.CornerRadius = UDim.new(1, 0)
        glareCorner.Parent = lensGlare

        Controls.BindTheme(container, function(state, pal)
            if titleLbl then titleLbl.TextColor3 = pal.TextPrimary end
            if valLbl then valLbl.TextColor3 = pal.TextSecondary end
            track.BackgroundColor3 = pal.TrackOff
            track.BackgroundTransparency = pal.Mode == "Light" and 0.60 or 0.64
            fill.BackgroundColor3 = fillColor or state.Accent
        end)

        local function valueToAlpha(v)
            if maxVal == minVal then return 0 end
            return math.clamp((v - minVal) / (maxVal - minVal), 0, 1)
        end

        local lensActive = 0
        local stretchVel = 0

        local alphaSpring = Spring.new(valueToAlpha(currentVal), 420, 32, function(a, vel)
            if not thumb or not thumb.Parent then return end
            local clamped = math.clamp(a, 0, 1)
            fill.Size = UDim2.fromScale(clamped, 1)
            thumb.Position = UDim2.fromScale(clamped, 0.5)
            stretchVel = math.clamp(math.abs(vel) * 5.5, 0, 9)
            local lift = lensActive
            thumb.Size = UDim2.fromOffset(baseW + lift * 8 + stretchVel, baseH + lift * 5)
        end)

        local lensSpring = Spring.new(0, 340, 24, function(l)
            lensActive = math.clamp(l, 0, 1)
            if not thumb or not thumb.Parent then return end
            thumb.Size = UDim2.fromOffset(baseW + lensActive * 8 + stretchVel, baseH + lensActive * 5)
            -- Morph from crisp white pill (0.02) into clear refractive glass lens (0.78)!
            thumb.BackgroundTransparency = 0.02 + lensActive * 0.76
            thumbStroke.Transparency = 0.72 - lensActive * 0.64
            thumbStroke.Thickness = 1.2 + lensActive * 0.65
            lensGlare.BackgroundTransparency = 1 - lensActive * 0.55
        end)

        -- Sync initial fill & thumb position immediately
        alphaSpring:Snap(valueToAlpha(currentVal))

        local api = {}

        function api:Set(val, silent)
            local snapped = snapValue(val)
            local changed = snapped ~= currentVal
            currentVal = snapped
            if valLbl then
                valLbl.Text = formatVal(currentVal)
            end
            alphaSpring:SetTarget(valueToAlpha(currentVal))
            if changed and not silent and opts.Callback then
                task.spawn(opts.Callback, currentVal)
            end
        end

        function api:Get()
            return currentVal
        end

        -- Pointer / Touch Drag Logic (single-touch tracked + pauses parent ScrollingFrame on mobile!)
        local dragging = false
        local activeTouch = nil
        local lockedScroll = nil

        local function unlockScroll()
            if lockedScroll and lockedScroll.Parent then
                lockedScroll.ScrollingEnabled = true
            end
            lockedScroll = nil
        end

        local function updateFromInput(posX)
            local absPos = track.AbsolutePosition.X
            local absW = track.AbsoluteSize.X
            if absW <= 1 then return end
            local alpha = math.clamp((posX - absPos) / absW, 0, 1)
            local rawVal = minVal + (maxVal - minVal) * alpha
            api:Set(rawVal, false)
        end

        hitArea.InputBegan:Connect(function(input)
            local isTouch = input.UserInputType == Enum.UserInputType.Touch
            if input.UserInputType == Enum.UserInputType.MouseButton1 or isTouch then
                dragging = true
                activeTouch = isTouch and input or nil
                -- Prevent ScrollingFrame from stealing horizontal drag on touch screens
                local ancestorScroll = hitArea:FindFirstAncestorOfClass("ScrollingFrame")
                if ancestorScroll and ancestorScroll.ScrollingEnabled then
                    lockedScroll = ancestorScroll
                    lockedScroll.ScrollingEnabled = false
                end
                lensSpring:SetTarget(1)
                updateFromInput(input.Position.X)
            end
        end)

        local connChanged = Services.UserInputService.InputChanged:Connect(function(input)
            if not dragging then return end
            if activeTouch then
                if input == activeTouch then
                    updateFromInput(input.Position.X)
                end
            elseif input.UserInputType == Enum.UserInputType.MouseMovement then
                updateFromInput(input.Position.X)
            end
        end)

        local connEnded = Services.UserInputService.InputEnded:Connect(function(input)
            if not dragging then return end
            if activeTouch then
                if input == activeTouch then
                    dragging = false
                    activeTouch = nil
                    unlockScroll()
                    lensSpring:SetTarget(0)
                end
            elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
                dragging = false
                unlockScroll()
                lensSpring:SetTarget(0)
            end
        end)

        container.Destroying:Connect(function()
            unlockScroll()
            connChanged:Disconnect()
            connEnded:Disconnect()
            alphaSpring:Destroy()
            lensSpring:Destroy()
        end)

        api.Instance = container
        return api
    end

    -- ============================================================
    -- LIQUID GLASS SEGMENTED CONTROL (sliding glass lens pill)
    -- ============================================================
    function Controls.CreateSegmented(parent, opts)
        opts = opts or {}
        local options = opts.Options or { "One", "Two" }
        local count = math.max(1, #options)
        local selectedIdx = 1

        if opts.Default then
            for i, v in ipairs(options) do
                if v == opts.Default or i == opts.Default then
                    selectedIdx = i
                    break
                end
            end
        end

        local height = opts.Height or 30
        local track, trackRecord = Glass.CreateSurface({
            Name = "Segmented_" .. tostring(opts.Name or "Control"),
            Parent = parent,
            Role = "Control",
            Pill = true,
            Size = opts.FullWidth and UDim2.new(1, 0, 0, height) or UDim2.new(0, opts.Width or (count * 72), 0, height),
            LayoutOrder = opts.LayoutOrder or 0,
            ZIndex = opts.ZIndex or (parent and parent.ZIndex + 1 or 6),
        })

        local inner = Instance.new("Frame")
        inner.Name = "TrackInner"
        inner.BackgroundTransparency = 1
        inner.Position = UDim2.fromOffset(3, 3)
        inner.Size = UDim2.new(1, -6, 1, -6)
        inner.ZIndex = track.ZIndex + 1
        inner.Parent = track

        -- Sliding liquid glass pill thumb
        local pill = Instance.new("Frame")
        pill.Name = "SelectionPill"
        pill.Size = UDim2.new(1 / count, 0, 1, 0)
        pill.Position = UDim2.new((selectedIdx - 1) / count, 0, 0, 0)
        pill.BorderSizePixel = 0
        pill.ZIndex = inner.ZIndex + 1
        pill.Parent = inner

        local pillCorner = Instance.new("UICorner")
        pillCorner.CornerRadius = UDim.new(1, 0)
        pillCorner.Parent = pill

        local pillStroke = Instance.new("UIStroke")
        pillStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        pillStroke.Color = Color3.fromRGB(255, 255, 255)
        pillStroke.Thickness = 1.1
        pillStroke.Transparency = 0.45
        pillStroke.Parent = pill

        local labels = {}

        local function syncVisuals(state, pal)
            if pal.Mode == "Light" then
                pill.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
                pill.BackgroundTransparency = 0.08
            else
                pill.BackgroundColor3 = pal.PillActiveBg
                pill.BackgroundTransparency = 0.42
            end
            for i, lbl in ipairs(labels) do
                lbl.TextColor3 = (i == selectedIdx) and pal.TextPrimary or pal.TextSecondary
            end
        end

        local slideSpring = Spring.new(selectedIdx - 1, 360, 26, function(idxF, vel)
            if not pill or not pill.Parent then return end
            local frac = math.clamp(idxF, 0, count - 1) / count
            pill.Position = UDim2.new(frac, 0, 0, 0)
            -- Lift slightly into clear glass blob while moving
            local speed = math.clamp(math.abs(vel) * 0.14, 0, 0.35)
            local pal = Theme.GetPalette()
            local baseTrans = pal.Mode == "Light" and 0.08 or 0.42
            pill.BackgroundTransparency = math.clamp(baseTrans + speed, 0.05, 0.78)
        end)

        local api = {}

        function api:Set(valueOrIdx, silent)
            local targetIdx = selectedIdx
            for i, v in ipairs(options) do
                if v == valueOrIdx or i == valueOrIdx then
                    targetIdx = i
                    break
                end
            end
            if targetIdx == selectedIdx and not silent then
                return
            end
            selectedIdx = targetIdx
            slideSpring:SetTarget(selectedIdx - 1)
            syncVisuals(Theme.State, Theme.GetPalette())
            if not silent and opts.Callback then
                task.spawn(opts.Callback, options[selectedIdx], selectedIdx)
            end
        end

        function api:Get()
            return options[selectedIdx], selectedIdx
        end

        for i, optText in ipairs(options) do
            local segBtn = Instance.new("TextButton")
            segBtn.Name = "Seg_" .. tostring(optText)
            segBtn.BackgroundTransparency = 1
            segBtn.AutoButtonColor = false
            segBtn.Position = UDim2.new((i - 1) / count, 0, 0, 0)
            segBtn.Size = UDim2.new(1 / count, 0, 1, 0)
            segBtn.Font = Enum.Font.GothamSemibold
            segBtn.Text = tostring(optText)
            segBtn.TextSize = opts.TextSize or 12
            segBtn.ZIndex = inner.ZIndex + 3
            segBtn.Parent = inner
            labels[i] = segBtn

            segBtn.Activated:Connect(function()
                api:Set(i, false)
            end)
        end

        Controls.BindTheme(track, syncVisuals)

        track.Destroying:Connect(function()
            slideSpring:Destroy()
        end)

        api.Instance = track
        api.Record = trackRecord
        return api
    end

    -- ============================================================
    -- GLASS STEPPER (- | +)
    -- ============================================================
    

    return Controls
end

__modules["Inputs"] = function()
    -- Reconnect Glass Hub :: Inputs, Menus, Pickers & Keybinds
    -- Search Bar, Single/Multi-line Glass TextFields, Floating Glass Dropdown Menus, Keybind Picker, Color Picker

    local Inputs = {}

    local Services, Spring, Theme, Glass, Icons, Controls

    function Inputs.Init(deps)
        Services = deps.Services
        Spring = deps.Spring
        Theme = deps.Theme
        Glass = deps.Glass
        Icons = deps.Icons
        Controls = deps.Controls
    end

    -- ============================================================
    -- GLASS SEARCH BAR (pill capsule, clear button, live filter)
    -- ============================================================
    

    -- ============================================================
    -- SINGLE-LINE OR MULTI-LINE GLASS TEXT FIELD
    -- ============================================================
    

    -- ============================================================
    -- FLOATING LIQUID GLASS DROPDOWN MENU (rust-glass menu.jpg style)
    -- Mounts into overlayRoot so it floats cleanly above scrolling cards
    -- ============================================================
    function Inputs.CreateDropdown(parent, overlayRoot, opts)
        opts = opts or {}
        local options = opts.Options or {}
        local selected = opts.Default or options[1] or "Select"
        local compact = opts.Compact == true

        local wrap = Instance.new("Frame")
        wrap.Name = "Dropdown_" .. tostring(opts.Title or "Menu")
        wrap.BackgroundTransparency = 1
        wrap.Size = UDim2.new(1, 0, 0, opts.Title and (compact and 50 or 56) or (compact and 30 or 34))
        wrap.LayoutOrder = opts.LayoutOrder or 0
        wrap.ZIndex = opts.ZIndex or (parent and parent.ZIndex + 1 or 6)
        wrap.Parent = parent

        local titleLbl = nil
        if opts.Title then
            titleLbl = Instance.new("TextLabel")
            titleLbl.BackgroundTransparency = 1
            titleLbl.Size = UDim2.new(1, 0, 0, 18)
            titleLbl.Font = Enum.Font.GothamMedium
            titleLbl.Text = opts.Title
            titleLbl.TextSize = compact and 11 or 12
            titleLbl.TextXAlignment = Enum.TextXAlignment.Left
            titleLbl.ZIndex = wrap.ZIndex + 1
            titleLbl.Parent = wrap
        end

        local triggerH = compact and 30 or 34
        local trigger = Glass.CreateSurface({
            Name = "Trigger",
            Parent = wrap,
            Role = "Control",
            Pill = true,
            Position = UDim2.fromOffset(0, opts.Title and 20 or 0),
            Size = UDim2.new(1, 0, 0, triggerH),
            ZIndex = wrap.ZIndex + 1,
        })

        local valLbl = Instance.new("TextLabel")
        valLbl.BackgroundTransparency = 1
        valLbl.Position = UDim2.fromOffset(14, 0)
        valLbl.Size = UDim2.new(1, -36, 1, 0)
        valLbl.Font = Enum.Font.GothamSemibold
        valLbl.Text = tostring(selected)
        valLbl.TextSize = compact and 12 or 13
        valLbl.TextXAlignment = Enum.TextXAlignment.Left
        valLbl.TextTruncate = Enum.TextTruncate.AtEnd
        valLbl.ZIndex = trigger.ZIndex + 2
        valLbl.Parent = trigger

        local chev = Icons.Create(trigger, "updown", 12, Color3.new(1, 1, 1))
        chev.AnchorPoint = Vector2.new(1, 0.5)
        chev.Position = UDim2.new(1, -10, 0.5, 0)
        chev.ZIndex = trigger.ZIndex + 2

        local hit = Instance.new("TextButton")
        hit.BackgroundTransparency = 1
        hit.Size = UDim2.fromScale(1, 1)
        hit.Text = ""
        hit.AutoButtonColor = false
        hit.ZIndex = trigger.ZIndex + 4
        hit.Parent = trigger

        Controls.BindTheme(wrap, function(_, pal)
            if titleLbl then titleLbl.TextColor3 = pal.TextSecondary end
            valLbl.TextColor3 = pal.TextPrimary
            Icons.SetColor(chev, pal.TextSecondary)
        end)

        local openPopover = nil
        local openBackdrop = nil
        local openScaleSpring = nil

        local function closeMenu()
            if openScaleSpring then
                openScaleSpring:Destroy()
                openScaleSpring = nil
            end
            if openPopover then
                openPopover:Destroy()
                openPopover = nil
            end
            if openBackdrop then
                openBackdrop:Destroy()
                openBackdrop = nil
            end
        end

        local api = {}

        function api:Set(val, silent)
            selected = val
            valLbl.Text = tostring(val)
            if not silent and opts.Callback then
                task.spawn(opts.Callback, val)
            end
        end

        function api:Get()
            return selected
        end

        function api:SetOptions(newOptions, newSelected)
            options = newOptions or {}
            if newSelected ~= nil then
                selected = newSelected
            elseif not table.find(options, selected) then
                selected = options[1] or "None"
            end
            valLbl.Text = tostring(selected)
            if openPopover then
                closeMenu()
            end
        end

        local function openMenu()
            if openPopover then
                closeMenu()
                return
            end
            local root = overlayRoot or wrap:FindFirstAncestorOfClass("ScreenGui")
            if not root then return end

            local backdrop = Instance.new("TextButton")
            backdrop.Name = "DropdownBackdrop"
            backdrop.BackgroundTransparency = 1
            backdrop.Size = UDim2.fromScale(1, 1)
            backdrop.Text = ""
            backdrop.AutoButtonColor = false
            backdrop.ZIndex = 200
            backdrop.Parent = root
            openBackdrop = backdrop

            backdrop.Activated:Connect(closeMenu)

            local absPos = trigger.AbsolutePosition
            local absSize = trigger.AbsoluteSize
            local itemH = Services.IsMobile() and 36 or 30
            local menuH = math.min(#options * itemH + 12, 240)
            local menuW = math.max(absSize.X, 160)

            local cam = Services.Workspace.CurrentCamera
            local vp = cam and cam.ViewportSize or Vector2.new(1280, 720)
            local posY = absPos.Y + absSize.Y + 6
            if posY + menuH > vp.Y - 12 then
                posY = math.max(12, absPos.Y - menuH - 6)
            end
            local posX = math.clamp(absPos.X, 8, math.max(8, vp.X - menuW - 8))

            local pop = Glass.CreateSurface({
                Name = "DropdownPopover",
                Parent = root,
                Role = "Popover",
                Radius = 16,
                Acrylic = false,
                Shadow = true,
                Position = UDim2.fromOffset(posX, posY),
                Size = UDim2.fromOffset(menuW, menuH),
                ClipsDescendants = true,
                ZIndex = 210,
            })
            openPopover = pop

            local popScale = Instance.new("UIScale")
            popScale.Scale = 0.92
            popScale.Parent = pop

            openScaleSpring = Spring.new(0.92, 420, 26, function(s)
                if popScale and popScale.Parent then
                    popScale.Scale = s
                end
            end)
            openScaleSpring:SetTarget(1)

            local scroll = Instance.new("ScrollingFrame")
            scroll.BackgroundTransparency = 1
            scroll.BorderSizePixel = 0
            scroll.Size = UDim2.fromScale(1, 1)
            scroll.ScrollBarThickness = 0
            scroll.ScrollBarImageTransparency = 1
            scroll.CanvasSize = UDim2.fromOffset(0, #options * itemH + 12)
            scroll.ZIndex = 212
            scroll.Parent = pop

            local pad = Instance.new("UIPadding")
            pad.PaddingTop = UDim.new(0, 6)
            pad.PaddingBottom = UDim.new(0, 6)
            pad.PaddingLeft = UDim.new(0, 6)
            pad.PaddingRight = UDim.new(0, 6)
            pad.Parent = scroll

            local list = Instance.new("UIListLayout")
            list.SortOrder = Enum.SortOrder.LayoutOrder
            list.Parent = scroll

            local pal = Theme.GetPalette()
            for idx, optVal in ipairs(options) do
                local itemBtn = Instance.new("TextButton")
                itemBtn.Name = "Opt_" .. idx
                itemBtn.Size = UDim2.new(1, 0, 0, itemH)
                itemBtn.BackgroundColor3 = pal.RimLight
                itemBtn.BackgroundTransparency = 1
                itemBtn.BorderSizePixel = 0
                itemBtn.AutoButtonColor = false
                itemBtn.Text = ""
                itemBtn.LayoutOrder = idx
                itemBtn.ZIndex = 214
                itemBtn.Parent = scroll

                local iCorner = Instance.new("UICorner")
                iCorner.CornerRadius = UDim.new(0, 9)
                iCorner.Parent = itemBtn

                local lbl = Instance.new("TextLabel")
                lbl.BackgroundTransparency = 1
                lbl.Position = UDim2.fromOffset(10, 0)
                lbl.Size = UDim2.new(1, -34, 1, 0)
                lbl.Font = (optVal == selected) and Enum.Font.GothamBold or Enum.Font.GothamMedium
                lbl.Text = tostring(optVal)
                lbl.TextColor3 = pal.TextPrimary
                lbl.TextSize = 12
                lbl.TextXAlignment = Enum.TextXAlignment.Left
                lbl.ZIndex = 215
                lbl.Parent = itemBtn

                if optVal == selected then
                    local chk = Icons.Create(itemBtn, "check", 12, Theme.State.Accent)
                    chk.AnchorPoint = Vector2.new(1, 0.5)
                    chk.Position = UDim2.new(1, -10, 0.5, 0)
                    chk.ZIndex = 215
                end

                itemBtn.MouseEnter:Connect(function()
                    itemBtn.BackgroundTransparency = pal.Mode == "Light" and 0.65 or 0.86
                end)
                itemBtn.MouseLeave:Connect(function()
                    itemBtn.BackgroundTransparency = 1
                end)
                itemBtn.Activated:Connect(function()
                    api:Set(optVal, false)
                    closeMenu()
                end)
            end
        end

        hit.Activated:Connect(openMenu)
        wrap.Destroying:Connect(closeMenu)

        api.Instance = wrap
        return api
    end

    -- ============================================================
    -- KEYBIND PICKER
    -- ============================================================
    

    -- ============================================================
    -- COMPACT GLASS ACCENT / COLOR PICKER (Swatch pills)
    -- ============================================================
    

    return Inputs
end

__modules["Feedback"] = function()
    -- Reconnect Glass Hub :: Feedback, Notifications, Alerts, Gauges, Collapsing Sections & Script Cards

    local Feedback = {}

    local Services, Spring, Theme, Glass, Icons, Controls

    function Feedback.Init(deps)
        Services = deps.Services
        Spring = deps.Spring
        Theme = deps.Theme
        Glass = deps.Glass
        Icons = deps.Icons
        Controls = deps.Controls
    end

    -- ============================================================
    -- FLOATING LIQUID GLASS TOAST MANAGER
    -- ============================================================
    function Feedback.CreateToastManager(overlayRoot)
        local vp = Services.GetViewportSize()
        local toastW = math.min(310, math.max(220, vp.X - 24))
        local stack = Instance.new("Frame")
        stack.Name = "ToastStack"
        stack.BackgroundTransparency = 1
        stack.AnchorPoint = Vector2.new(1, 1)
        stack.Position = UDim2.new(1, -14, 1, -14)
        stack.Size = UDim2.fromOffset(toastW, 420)
        stack.ZIndex = 240
        stack.Parent = overlayRoot

        local layout = Instance.new("UIListLayout")
        layout.SortOrder = Enum.SortOrder.LayoutOrder
        layout.VerticalAlignment = Enum.VerticalAlignment.Bottom
        layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
        layout.Padding = UDim.new(0, 10)
        layout.Parent = stack

        local orderCounter = 0
        local manager = {}

        function manager:Notify(opts)
            opts = opts or {}
            orderCounter = orderCounter + 1
            local duration = opts.Duration or 3.6
            local kind = opts.Type or "Info" -- Info | Success | Warning | Error

            local accentColor = Theme.State.Accent
            local iconName = opts.Icon or "info"
            if kind == "Success" then
                accentColor = Theme.Accents.Green
                iconName = opts.Icon or "check"
            elseif kind == "Warning" then
                accentColor = Theme.Accents.Orange
                iconName = opts.Icon or "warn"
            elseif kind == "Error" then
                accentColor = Theme.Accents.Red
                iconName = opts.Icon or "close"
            end

            local holder = Instance.new("Frame")
            holder.Name = "Toast_" .. orderCounter
            holder.BackgroundTransparency = 1
            holder.Size = UDim2.new(1, 0, 0, 64)
            holder.LayoutOrder = orderCounter
            holder.ZIndex = 242
            holder.Parent = stack

            local toast = Glass.CreateSurface({
                Name = "ToastGlass",
                Parent = holder,
                Role = "Popover",
                Radius = 18,
                Acrylic = false,
                Shadow = true,
                Size = UDim2.fromScale(1, 1),
                Position = UDim2.fromOffset(36, 0),
                ClipsDescendants = true,
                ZIndex = 244,
            })

            local scaleObj = Instance.new("UIScale")
            scaleObj.Scale = 0.92
            scaleObj.Parent = toast

            local badge = Icons.CreateBadge(toast, iconName, accentColor, 28)
            badge.AnchorPoint = Vector2.new(0, 0.5)
            badge.Position = UDim2.new(0, 14, 0.5, -1)
            badge.ZIndex = 247

            local titleLbl = Instance.new("TextLabel")
            titleLbl.BackgroundTransparency = 1
            titleLbl.Position = UDim2.fromOffset(52, 11)
            titleLbl.Size = UDim2.new(1, -64, 0, 18)
            titleLbl.Font = Enum.Font.GothamBold
            titleLbl.Text = tostring(opts.Title or "Notification")
            titleLbl.TextSize = 13
            titleLbl.TextXAlignment = Enum.TextXAlignment.Left
            titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
            titleLbl.ZIndex = 247
            titleLbl.Parent = toast

            local msgLbl = Instance.new("TextLabel")
            msgLbl.BackgroundTransparency = 1
            msgLbl.Position = UDim2.fromOffset(52, 30)
            msgLbl.Size = UDim2.new(1, -64, 0, 22)
            msgLbl.Font = Enum.Font.Gotham
            msgLbl.Text = tostring(opts.Message or "")
            msgLbl.TextSize = 11
            msgLbl.TextWrapped = true
            msgLbl.TextXAlignment = Enum.TextXAlignment.Left
            msgLbl.ZIndex = 247
            msgLbl.Parent = toast

            local bar = Instance.new("Frame")
            bar.AnchorPoint = Vector2.new(0, 1)
            bar.Position = UDim2.new(0, 14, 1, -4)
            bar.Size = UDim2.new(1, -28, 0, 2)
            bar.BackgroundColor3 = accentColor
            bar.BackgroundTransparency = 0.25
            bar.BorderSizePixel = 0
            bar.ZIndex = 247
            bar.Parent = toast

            local barCorner = Instance.new("UICorner")
            barCorner.CornerRadius = UDim.new(1, 0)
            barCorner.Parent = bar

            Controls.BindTheme(holder, function(_, pal)
                titleLbl.TextColor3 = pal.TextPrimary
                msgLbl.TextColor3 = pal.TextSecondary
            end)

            local slideSpring = Spring.new(36, 360, 26, function(x)
                if toast and toast.Parent then
                    toast.Position = UDim2.fromOffset(x, 0)
                end
            end)
            local scaleSpring = Spring.new(0.92, 360, 26, function(s)
                if scaleObj and scaleObj.Parent then
                    scaleObj.Scale = s
                end
            end)

            slideSpring:SetTarget(0)
            scaleSpring:SetTarget(1)

            -- Smooth progress shrink
            local tween = Services.TweenService:Create(
                bar,
                TweenInfo.new(duration, Enum.EasingStyle.Linear),
                { Size = UDim2.new(0, 0, 0, 2) }
            )
            tween:Play()

            task.delay(duration, function()
                if not holder or not holder.Parent then return end
                slideSpring:SetTarget(48)
                scaleSpring:SetTarget(0.88)
                task.wait(0.24)
                slideSpring:Destroy()
                scaleSpring:Destroy()
                if holder and holder.Parent then
                    holder:Destroy()
                end
            end)
        end

        return manager
    end

    -- ============================================================
    -- MODAL LIQUID GLASS ALERT DIALOG
    -- ============================================================
    function Feedback.ShowAlert(overlayRoot, opts)
        opts = opts or {}

        local scrim = Instance.new("TextButton")
        scrim.Name = "AlertScrim"
        scrim.Size = UDim2.fromScale(1, 1)
        scrim.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
        scrim.BackgroundTransparency = 0.52
        scrim.BorderSizePixel = 0
        scrim.Text = ""
        scrim.AutoButtonColor = false
        scrim.ZIndex = 260
        scrim.Parent = overlayRoot

        local modalW = math.min(340, math.max(250, Services.GetViewportSize().X - 28))
        local modal = Glass.CreateSurface({
            Name = "AlertModal",
            Parent = scrim,
            Role = "Popover",
            Radius = 22,
            Acrylic = false,
            Shadow = true,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(modalW, 140),
            ZIndex = 265,
        })

        local uScale = Instance.new("UIScale")
        uScale.Scale = 0.88
        uScale.Parent = modal

        local modalBody = Instance.new("Frame")
        modalBody.Name = "ModalContent"
        modalBody.BackgroundTransparency = 1
        modalBody.Size = UDim2.new(1, 0, 0, 0)
        modalBody.AutomaticSize = Enum.AutomaticSize.Y
        modalBody.ZIndex = 267
        modalBody.Parent = modal

        Glass.BindAutoHeight(modal, modalBody, 110)

        local pad = Instance.new("UIPadding")
        pad.PaddingTop = UDim.new(0, 20)
        pad.PaddingBottom = UDim.new(0, 18)
        pad.PaddingLeft = UDim.new(0, 20)
        pad.PaddingRight = UDim.new(0, 20)
        pad.Parent = modalBody

        local col = Instance.new("UIListLayout")
        col.SortOrder = Enum.SortOrder.LayoutOrder
        col.Padding = UDim.new(0, 12)
        col.Parent = modalBody

        local titleLbl = Instance.new("TextLabel")
        titleLbl.BackgroundTransparency = 1
        titleLbl.Size = UDim2.new(1, 0, 0, 22)
        titleLbl.Font = Enum.Font.GothamBold
        titleLbl.Text = tostring(opts.Title or "Alert")
        titleLbl.TextSize = 16
        titleLbl.TextXAlignment = Enum.TextXAlignment.Left
        titleLbl.LayoutOrder = 1
        titleLbl.ZIndex = 268
        titleLbl.Parent = modalBody

        local bodyLbl = Instance.new("TextLabel")
        bodyLbl.BackgroundTransparency = 1
        bodyLbl.Size = UDim2.new(1, 0, 0, 0)
        bodyLbl.AutomaticSize = Enum.AutomaticSize.Y
        bodyLbl.Font = Enum.Font.Gotham
        bodyLbl.Text = tostring(opts.Message or "")
        bodyLbl.TextSize = 13
        bodyLbl.TextWrapped = true
        bodyLbl.TextXAlignment = Enum.TextXAlignment.Left
        bodyLbl.LayoutOrder = 2
        bodyLbl.ZIndex = 268
        bodyLbl.Parent = modalBody

        local btnRow = Instance.new("Frame")
        btnRow.BackgroundTransparency = 1
        btnRow.Size = UDim2.new(1, 0, 0, 34)
        btnRow.LayoutOrder = 3
        btnRow.ZIndex = 268
        btnRow.Parent = modalBody

        local btnLayout = Instance.new("UIListLayout")
        btnLayout.FillDirection = Enum.FillDirection.Horizontal
        btnLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
        btnLayout.VerticalAlignment = Enum.VerticalAlignment.Center
        btnLayout.Padding = UDim.new(0, 8)
        btnLayout.Parent = btnRow

        local scaleSpring = Spring.new(0.88, 380, 24, function(s)
            if uScale and uScale.Parent then
                uScale.Scale = s
            end
        end)
        scaleSpring:SetTarget(1)

        local function dismiss()
            scaleSpring:Destroy()
            if scrim and scrim.Parent then
                scrim:Destroy()
            end
        end

        if opts.CancelText ~= false then
            Controls.CreateButton(btnRow, {
                Text = opts.CancelText or "Cancel",
                Style = "Regular",
                Height = 32,
                ZIndex = 270,
                Callback = function()
                    dismiss()
                    if opts.OnCancel then task.spawn(opts.OnCancel) end
                end,
            })
        end

        Controls.CreateButton(btnRow, {
            Text = opts.ConfirmText or "Confirm",
            Style = "Prominent",
            Color = opts.Destructive and Theme.Accents.Red or Theme.State.Accent,
            Height = 32,
            ZIndex = 270,
            Callback = function()
                dismiss()
                if opts.OnConfirm then task.spawn(opts.OnConfirm) end
            end,
        })

        Controls.BindTheme(scrim, function(_, pal)
            titleLbl.TextColor3 = pal.TextPrimary
            bodyLbl.TextColor3 = pal.TextSecondary
        end)

        scrim.Activated:Connect(dismiss)
    end

    -- ============================================================
    -- GLASS PROGRESS BAR
    -- ============================================================
    

    -- ============================================================
    -- COLLAPSING GLASS SECTION (rust-glass feedback.jpg style)
    -- ============================================================
    

    -- ============================================================
    -- SCRIPT HUB CARD (Category badge, Execute, Copy, Favorite)
    -- ============================================================
    

    return Feedback
end

__modules["Window"] = function()
    -- Reconnect Glass Hub :: Unified Liquid Glass Window Shell (Mobile + Desktop First)
    -- ONE cohesive, connected Liquid Glass window combining:
    --   - MasterKPG/rust-glass material craft (specular rim bevel, frosted sheen, live material footer)
    --   - WindUI & macOS/iPadOS hierarchy (integrated titlebar, connected sidebar + hairline divider,
    --     mobile slide-out drawer on portrait phones, safe-area floating Open Pill, desktop resize grip)

    local Window = {}

    local Services, Spring, Theme, Glass, Icons, Controls, Inputs, Feedback

    function Window.Init(deps)
        Services = deps.Services
        Spring = deps.Spring
        Theme = deps.Theme
        Glass = deps.Glass
        Icons = deps.Icons
        Controls = deps.Controls
        Inputs = deps.Inputs
        Feedback = deps.Feedback
    end

    -- Single-touch & mouse safe dragging with automatic viewport clamping
    local function makeDraggable(handle, targetFrame, clampToScreen)
        handle.Active = true
        local dragging = false
        local activeTouch = nil
        local dragStart = nil
        local startPos = nil

        handle.InputBegan:Connect(function(input)
            local isTouch = input.UserInputType == Enum.UserInputType.Touch
            if input.UserInputType == Enum.UserInputType.MouseButton1 or isTouch then
                dragging = true
                activeTouch = isTouch and input or nil
                dragStart = input.Position
                startPos = targetFrame.Position
            end
        end)

        local connChanged = Services.UserInputService.InputChanged:Connect(function(input)
            if not dragging or not dragStart or not startPos then return end
            local matched = activeTouch and (input == activeTouch)
                or (not activeTouch and input.UserInputType == Enum.UserInputType.MouseMovement)
            if not matched then return end

            local delta = input.Position - dragStart
            local nx = startPos.X.Offset + delta.X
            local ny = startPos.Y.Offset + delta.Y

            if clampToScreen then
                local vp = Services.GetViewportSize()
                local sz = targetFrame.AbsoluteSize
                local halfX = math.max(40, (vp.X - sz.X) * 0.5 + sz.X * 0.35)
                local halfY = math.max(30, (vp.Y - sz.Y) * 0.5 + sz.Y * 0.30)
                nx = math.clamp(nx, -halfX, halfX)
                ny = math.clamp(ny, -halfY, halfY)
            end

            targetFrame.Position = UDim2.new(startPos.X.Scale, nx, startPos.Y.Scale, ny)
        end)

        local connEnded = Services.UserInputService.InputEnded:Connect(function(input)
            if not dragging then return end
            if activeTouch then
                if input == activeTouch then
                    dragging = false
                    activeTouch = nil
                end
            elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
                dragging = false
            end
        end)

        targetFrame.Destroying:Connect(function()
            connChanged:Disconnect()
            connEnded:Disconnect()
        end)
    end

    -- Section / Page builder API attached to any container frame
    local function attachBuilders(container, overlayRoot)
        local nextOrder = 1
        local function getOrder(opts)
            if opts and opts.LayoutOrder then
                return opts.LayoutOrder
            end
            local o = nextOrder
            nextOrder = nextOrder + 1
            return o
        end

        local api = {}
        api.Container = container

        

        function api:AddLabel(text, opts)
            opts = opts or {}
            local lbl = Instance.new("TextLabel")
            lbl.BackgroundTransparency = 1
            lbl.Size = UDim2.new(1, 0, 0, 0)
            lbl.AutomaticSize = Enum.AutomaticSize.Y
            lbl.Font = opts.Bold and Enum.Font.GothamBold or Enum.Font.Gotham
            lbl.Text = tostring(text or "")
            lbl.TextSize = opts.TextSize or 12
            lbl.TextWrapped = true
            lbl.TextXAlignment = opts.Align or Enum.TextXAlignment.Left
            lbl.LayoutOrder = getOrder(opts)
            lbl.ZIndex = (container.ZIndex or 5) + 1
            lbl.Parent = container

            Controls.BindTheme(lbl, function(_, pal)
                lbl.TextColor3 = opts.Muted and pal.TextMuted or (opts.Primary and pal.TextPrimary or pal.TextSecondary)
            end)

            return {
                Instance = lbl,
                Set = function(_, txt) lbl.Text = tostring(txt) end,
            }
        end

        

        function api:AddButton(opts)
            opts = opts or {}
            opts.LayoutOrder = getOrder(opts)
            return Controls.CreateButton(container, opts)
        end

        

        function api:AddToggle(opts)
            opts = opts or {}
            opts.LayoutOrder = getOrder(opts)
            return Controls.CreateToggle(container, opts)
        end

        function api:AddSlider(opts)
            opts = opts or {}
            opts.LayoutOrder = getOrder(opts)
            return Controls.CreateSlider(container, opts)
        end

        

        

        

        

        function api:AddDropdown(opts)
            opts = opts or {}
            opts.LayoutOrder = getOrder(opts)
            return Inputs.CreateDropdown(container, overlayRoot, opts)
        end

        

        

        

        

        return api
    end

    function Window.Create(opts)
        opts = opts or {}
        local titleText = opts.Title or "Reconnect Hub"
        local subtitleText = opts.Subtitle or "Liquid Glass"
        local toggleKey = opts.ToggleKey or Enum.KeyCode.RightShift
        local desktopW = opts.Width or 640
        local desktopH = opts.Height or 420
        local sidebarW = opts.SidebarWidth or 178
        local headerH = Services.IsMobile() and 42 or 46

        if opts.IconBaseUrl then
            Icons.SetBaseUrl(opts.IconBaseUrl)
        end
        if opts.Preset then
            Theme.ApplyPreset(opts.Preset)
        end
        Theme.SetAppearance(opts.Appearance or "Dark", Services.Lighting)

        local screenGui = Services.CreateProtectedScreenGui("ReconnectGlassHub")

        local overlayRoot = Instance.new("Frame")
        overlayRoot.Name = "OverlayRoot"
        overlayRoot.BackgroundTransparency = 1
        overlayRoot.Size = UDim2.fromScale(1, 1)
        overlayRoot.ZIndex = 180
        overlayRoot.Parent = screenGui

        local toastManager = Feedback.CreateToastManager(overlayRoot)

        -- Outer positioner (holds the single unified Liquid Glass Window + soft shadow)
        local rootFrame = Instance.new("Frame")
        rootFrame.Name = "HubRoot"
        rootFrame.BackgroundTransparency = 1
        rootFrame.AnchorPoint = Vector2.new(0.5, 0.5)
        rootFrame.Position = UDim2.new(0.5, 0, 0.5, 24)
        rootFrame.Size = UDim2.fromOffset(desktopW, desktopH)
        rootFrame.ZIndex = 2
        rootFrame.Parent = screenGui

        local rootScale = Instance.new("UIScale")
        rootScale.Scale = 0.92
        rootScale.Parent = rootFrame

        -- ============================================================
        -- ONE UNIFIED LIQUID GLASS WINDOW SHELL
        -- Soft feathered shadow, crisp 1px specular corner rim, diagonal sheen,
        -- inset top highlight + bottom shade, zero 3D brick rectangle artifacts!
        -- ============================================================
        local shell, shellRec = Glass.CreateSurface({
            Name = "MainGlassWindow",
            Parent = rootFrame,
            Role = "Sidebar",
            Acrylic = true, -- only activates if user explicitly enables experimental Acrylic in Material Lab
            Shadow = true,
            Size = UDim2.fromScale(1, 1),
            ClipsDescendants = false,
            ZIndex = 4,
        })

        -- Inner clipped frame so header, sidebar, and scrolling pages conform smoothly to rounded window corners
        local shellClip = Instance.new("Frame")
        shellClip.Name = "ShellClip"
        shellClip.BackgroundTransparency = 1
        shellClip.Size = UDim2.fromScale(1, 1)
        shellClip.ClipsDescendants = true
        shellClip.ZIndex = 6
        shellClip.Parent = shell

        local shellClipCorner = Instance.new("UICorner")
        shellClipCorner.CornerRadius = UDim.new(0, Theme.State.CornerRadius)
        shellClipCorner.Parent = shellClip

        -- ============================================================
        -- INTEGRATED TOP GLASS TITLEBAR (Connected Header — drag anywhere!)
        -- ============================================================
        local topBar = Instance.new("Frame")
        topBar.Name = "WindowTitlebar"
        topBar.BackgroundTransparency = 1
        topBar.Active = true
        topBar.Size = UDim2.new(1, 0, 0, headerH)
        topBar.ZIndex = 12
        topBar.Parent = shellClip

        makeDraggable(topBar, rootFrame, true)

        -- Subtle horizontal hairline separating titlebar from workspace
        local headerLine = Instance.new("Frame")
        headerLine.Name = "HeaderDivider"
        headerLine.AnchorPoint = Vector2.new(0, 1)
        headerLine.Position = UDim2.new(0, 0, 1, 0)
        headerLine.Size = UDim2.new(1, 0, 0, 1)
        headerLine.BorderSizePixel = 0
        headerLine.ZIndex = 14
        headerLine.Parent = topBar

        -- Left cluster: Mobile menu button + Brand badge + Title + Breadcrumb active tab
        local leftCluster = Instance.new("Frame")
        leftCluster.Name = "LeftCluster"
        leftCluster.BackgroundTransparency = 1
        leftCluster.Position = UDim2.fromOffset(14, 0)
        leftCluster.Size = UDim2.new(1, -110, 1, 0)
        leftCluster.ZIndex = 13
        leftCluster.Parent = topBar

        local leftLayout = Instance.new("UIListLayout")
        leftLayout.FillDirection = Enum.FillDirection.Horizontal
        leftLayout.VerticalAlignment = Enum.VerticalAlignment.Center
        leftLayout.SortOrder = Enum.SortOrder.LayoutOrder
        leftLayout.Padding = UDim.new(0, 9)
        leftLayout.Parent = leftCluster

        -- Mobile Hamburger Drawer Toggle (visible only in narrow drawer mode)
        local menuCircle = Glass.CreateSurface({
            Name = "DrawerMenuBtn",
            Parent = leftCluster,
            Role = "Control",
            Pill = true,
            Size = UDim2.fromOffset(30, 30),
            LayoutOrder = 1,
            ZIndex = 14,
        })
        menuCircle.Visible = false

        local menuIcon = Icons.Create(menuCircle, "menu", 13, Color3.new(1, 1, 1))
        menuIcon.AnchorPoint = Vector2.new(0.5, 0.5)
        menuIcon.Position = UDim2.fromScale(0.5, 0.5)
        menuIcon.ZIndex = 15

        local menuBtn = Instance.new("TextButton")
        menuBtn.BackgroundTransparency = 1
        menuBtn.Size = UDim2.fromScale(1, 1)
        menuBtn.Text = ""
        menuBtn.AutoButtonColor = false
        menuBtn.ZIndex = 16
        menuBtn.Parent = menuCircle

        local brandBadge = Icons.CreateBadge(leftCluster, opts.BrandIcon or "reconnect", Theme.State.Accent, 24)
        brandBadge.LayoutOrder = 2
        brandBadge.ZIndex = 14

        local brandLbl = Instance.new("TextLabel")
        brandLbl.Name = "BrandTitle"
        brandLbl.BackgroundTransparency = 1
        brandLbl.Size = UDim2.new(0, 0, 1, 0)
        brandLbl.AutomaticSize = Enum.AutomaticSize.X
        brandLbl.Font = Enum.Font.GothamBold
        brandLbl.Text = titleText
        brandLbl.TextSize = 14
        brandLbl.TextXAlignment = Enum.TextXAlignment.Left
        brandLbl.LayoutOrder = 3
        brandLbl.ZIndex = 14
        brandLbl.Parent = leftCluster

        local sepSlash = Instance.new("TextLabel")
        sepSlash.Name = "BreadcrumbSep"
        sepSlash.BackgroundTransparency = 1
        sepSlash.Size = UDim2.new(0, 10, 1, 0)
        sepSlash.Font = Enum.Font.Gotham
        sepSlash.Text = "/"
        sepSlash.TextSize = 13
        sepSlash.LayoutOrder = 4
        sepSlash.ZIndex = 14
        sepSlash.Parent = leftCluster

        local pageTitleLbl = Instance.new("TextLabel")
        pageTitleLbl.Name = "ActiveTabTitle"
        pageTitleLbl.BackgroundTransparency = 1
        pageTitleLbl.Size = UDim2.new(0, 0, 1, 0)
        pageTitleLbl.AutomaticSize = Enum.AutomaticSize.X
        pageTitleLbl.Font = Enum.Font.GothamSemibold
        pageTitleLbl.Text = subtitleText
        pageTitleLbl.TextSize = 13
        pageTitleLbl.TextXAlignment = Enum.TextXAlignment.Left
        pageTitleLbl.LayoutOrder = 5
        pageTitleLbl.ZIndex = 14
        pageTitleLbl.Parent = leftCluster

        -- Right cluster: Integrated glass Minimize & Close buttons
        local winBtns = Instance.new("Frame")
        winBtns.Name = "WindowControls"
        winBtns.BackgroundTransparency = 1
        winBtns.AnchorPoint = Vector2.new(1, 0.5)
        winBtns.Position = UDim2.new(1, -12, 0.5, 0)
        winBtns.Size = UDim2.fromOffset(70, 30)
        winBtns.ZIndex = 14
        winBtns.Parent = topBar

        local wbLayout = Instance.new("UIListLayout")
        wbLayout.FillDirection = Enum.FillDirection.Horizontal
        wbLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
        wbLayout.VerticalAlignment = Enum.VerticalAlignment.Center
        wbLayout.SortOrder = Enum.SortOrder.LayoutOrder
        wbLayout.Padding = UDim.new(0, 7)
        wbLayout.Parent = winBtns

        local function makeCircleBtn(iconName, order, onClick)
            local circle, circleRec = Glass.CreateSurface({
                Name = "WinBtn_" .. iconName,
                Parent = winBtns,
                Role = "Control",
                Pill = true,
                Size = UDim2.fromOffset(28, 28),
                LayoutOrder = order,
                ZIndex = 15,
            })
            local ic = Icons.Create(circle, iconName, 12, Color3.new(1, 1, 1))
            ic.AnchorPoint = Vector2.new(0.5, 0.5)
            ic.Position = UDim2.fromScale(0.5, 0.5)
            ic.ZIndex = 16

            local btn = Instance.new("TextButton")
            btn.BackgroundTransparency = 1
            btn.Size = UDim2.fromScale(1, 1)
            btn.Text = ""
            btn.AutoButtonColor = false
            btn.ZIndex = 17
            btn.Parent = circle

            Controls.BindTheme(circle, function(_, pal)
                Icons.SetColor(ic, pal.TextPrimary)
            end)

            btn.MouseEnter:Connect(function()
                Glass.PlaySweep(circleRec)
            end)
            btn.Activated:Connect(onClick)
            return circle
        end

        -- ============================================================
        -- CONNECTED SPLIT BODY (Left Sidebar + 1px Divider + Right Content)
        -- ============================================================
        local bodyArea = Instance.new("Frame")
        bodyArea.Name = "WindowBody"
        bodyArea.BackgroundTransparency = 1
        bodyArea.Position = UDim2.fromOffset(0, headerH)
        bodyArea.Size = UDim2.new(1, 0, 1, -headerH)
        bodyArea.ZIndex = 7
        bodyArea.Parent = shellClip

        local isDrawerMode = false
        local drawerOpen = false
        local openScaleVal = 1.0
        local responsiveFactor = 1.0
        local navRowHeight = Services.IsMobile() and 36 or 33
        local navRowStep = navRowHeight + 4

        -- Drawer scrim inside bodyArea (only used in Mobile Portrait Drawer Mode)
        local drawerScrim = Instance.new("TextButton")
        drawerScrim.Name = "DrawerScrim"
        drawerScrim.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
        drawerScrim.BackgroundTransparency = 0.52
        drawerScrim.BorderSizePixel = 0
        drawerScrim.Size = UDim2.fromScale(1, 1)
        drawerScrim.Text = ""
        drawerScrim.AutoButtonColor = false
        drawerScrim.Visible = false
        drawerScrim.ZIndex = 24
        drawerScrim.Parent = bodyArea

        -- Connected Left Sidebar Pane (concentric inner rounded card: R_inner = R_outer - 6px -> ZERO corner poke-out!)
        local sidebar = Instance.new("Frame")
        sidebar.Name = "SidebarPane"
        sidebar.BorderSizePixel = 0
        sidebar.Position = UDim2.fromOffset(6, 6)
        sidebar.Size = UDim2.new(0, sidebarW - 8, 1, -12)
        sidebar.ClipsDescendants = true
        sidebar.ZIndex = 28
        sidebar.Parent = bodyArea

        local sideCorner = Instance.new("UICorner")
        sideCorner.CornerRadius = UDim.new(0, math.max(8, Theme.State.CornerRadius - 6))
        sideCorner.Parent = sidebar

        local sideStroke = Instance.new("UIStroke")
        sideStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        sideStroke.Thickness = 1
        sideStroke.Parent = sidebar

        -- Scrollable sidebar body (zero visible scrollbar UI; touch swipe & mouse wheel work cleanly!)
        local sideBody = Instance.new("ScrollingFrame")
        sideBody.Name = "SidebarBody"
        sideBody.BackgroundTransparency = 1
        sideBody.BorderSizePixel = 0
        sideBody.Position = UDim2.fromOffset(8, 8)
        sideBody.Size = UDim2.new(1, -16, 1, -16)
        sideBody.ScrollBarThickness = 0
        sideBody.ScrollBarImageTransparency = 1
        sideBody.AutomaticCanvasSize = Enum.AutomaticSize.Y
        sideBody.CanvasSize = UDim2.fromOffset(0, 0)
        sideBody.ZIndex = 29
        sideBody.Parent = sidebar

        local sideBodyLayout = Instance.new("UIListLayout")
        sideBodyLayout.SortOrder = Enum.SortOrder.LayoutOrder
        sideBodyLayout.Padding = UDim.new(0, 10)
        sideBodyLayout.Parent = sideBody

        local navContainer = Instance.new("Frame")
        navContainer.Name = "NavContainer"
        navContainer.BackgroundTransparency = 1
        navContainer.Size = UDim2.new(1, 0, 0, 0)
        navContainer.AutomaticSize = Enum.AutomaticSize.Y
        navContainer.LayoutOrder = 1
        navContainer.ZIndex = 30
        navContainer.Parent = sideBody

        -- Clean silky Liquid Glass active tab highlight (NO boxy outline, NO cramped inner bar!)
        local navPill = Instance.new("Frame")
        navPill.Name = "ActiveNavPill"
        navPill.Position = UDim2.fromOffset(0, 0)
        navPill.Size = UDim2.new(1, 0, 0, navRowHeight)
        navPill.BorderSizePixel = 0
        navPill.Visible = false
        navPill.ZIndex = 30
        navPill.Parent = navContainer

        local navPillCorner = Instance.new("UICorner")
        navPillCorner.CornerRadius = UDim.new(0, 12)
        navPillCorner.Parent = navPill

        local navPillGrad = Instance.new("UIGradient")
        navPillGrad.Rotation = 0
        navPillGrad.Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.0),
            NumberSequenceKeypoint.new(0.60, 0.18),
            NumberSequenceKeypoint.new(1, 0.48),
        })
        navPillGrad.Parent = navPill

        -- Whisper-soft inner top light gleam (catches the light without looking like a heavy box)
        local navTopGleam = Instance.new("Frame")
        navTopGleam.Name = "TopGleam"
        navTopGleam.AnchorPoint = Vector2.new(0.5, 0)
        navTopGleam.Position = UDim2.new(0.5, 0, 0, 1)
        navTopGleam.Size = UDim2.new(0.76, 0, 0, 1)
        navTopGleam.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
        navTopGleam.BackgroundTransparency = 0.78
        navTopGleam.BorderSizePixel = 0
        navTopGleam.ZIndex = 31
        navTopGleam.Parent = navPill

        local navGleamGrad = Instance.new("UIGradient")
        navGleamGrad.Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 1),
            NumberSequenceKeypoint.new(0.3, 0.25),
            NumberSequenceKeypoint.new(0.5, 0),
            NumberSequenceKeypoint.new(0.7, 0.25),
            NumberSequenceKeypoint.new(1, 1),
        })
        navGleamGrad.Parent = navTopGleam

        local navItemsHolder = Instance.new("Frame")
        navItemsHolder.Name = "NavItems"
        navItemsHolder.BackgroundTransparency = 1
        navItemsHolder.Size = UDim2.new(1, 0, 0, 0)
        navItemsHolder.AutomaticSize = Enum.AutomaticSize.Y
        navItemsHolder.ZIndex = 31
        navItemsHolder.Parent = navContainer

        local navLayout = Instance.new("UIListLayout")
        navLayout.SortOrder = Enum.SortOrder.LayoutOrder
        navLayout.Padding = UDim.new(0, 4)
        navLayout.Parent = navItemsHolder

        -- Sidebar Footer (Live rust-glass Material Controls!)
        local footer = Instance.new("Frame")
        footer.Name = "GlassFooter"
        footer.BackgroundTransparency = 1
        footer.Size = UDim2.new(1, 0, 0, 0)
        footer.AutomaticSize = Enum.AutomaticSize.Y
        footer.LayoutOrder = 2
        footer.ZIndex = 31
        footer.Parent = sideBody

        local footerPad = Instance.new("UIPadding")
        footerPad.PaddingTop = UDim.new(0, 4)
        footerPad.PaddingBottom = UDim.new(0, 8)
        footerPad.PaddingLeft = UDim.new(0, 2)
        footerPad.PaddingRight = UDim.new(0, 2)
        footerPad.Parent = footer

        local footerLayout = Instance.new("UIListLayout")
        footerLayout.SortOrder = Enum.SortOrder.LayoutOrder
        footerLayout.Padding = UDim.new(0, 7)
        footerLayout.Parent = footer

        Controls.CreateDivider(footer, 1)

        local footerTintSlider = Controls.CreateSlider(footer, {
            Title = "Glass: clear to tinted",
            Min = 0,
            Max = 100,
            Step = 1,
            Default = math.floor(Theme.State.GlassTint * 100 + 0.5),
            Compact = true,
            ShowValue = false,
            LayoutOrder = 2,
            ZIndex = 32,
            Callback = function(v)
                Theme.Set("GlassTint", v / 100)
            end,
        })

        local appLabel = Instance.new("TextLabel")
        appLabel.BackgroundTransparency = 1
        appLabel.Size = UDim2.new(1, 0, 0, 14)
        appLabel.Font = Enum.Font.GothamMedium
        appLabel.Text = "Appearance"
        appLabel.TextSize = 11
        appLabel.TextXAlignment = Enum.TextXAlignment.Left
        appLabel.LayoutOrder = 3
        appLabel.ZIndex = 32
        appLabel.Parent = footer

        local footerAppearance = Controls.CreateSegmented(footer, {
            Options = { "Auto", "Light", "Dark" },
            Default = Theme.State.Appearance,
            FullWidth = true,
            Height = 28,
            TextSize = 11,
            LayoutOrder = 4,
            ZIndex = 32,
            Callback = function(mode)
                Theme.SetAppearance(mode, Services.Lighting)
            end,
        })

        local footerPreset = Inputs.CreateDropdown(footer, overlayRoot, {
            Title = "Material",
            Options = { "Regular", "Clear", "Thick", "Lens" },
            Default = Theme.State.Preset,
            Compact = true,
            LayoutOrder = 5,
            ZIndex = 32,
            Callback = function(preset)
                Theme.ApplyPreset(preset)
                footerTintSlider:Set(math.floor(Theme.State.GlassTint * 100 + 0.5), true)
            end,
        })

        -- ============================================================
        -- CONNECTED RIGHT CONTENT PANE (Inside the same unified glass shell!)
        -- ============================================================
        local pagesHolder = Instance.new("Frame")
        pagesHolder.Name = "ContentPane"
        pagesHolder.BackgroundTransparency = 1
        pagesHolder.Position = UDim2.fromOffset(sidebarW, 0)
        pagesHolder.Size = UDim2.new(1, -sidebarW, 1, 0)
        pagesHolder.ZIndex = 8
        pagesHolder.Parent = bodyArea

        -- Desktop resize grip in bottom-right corner of the unified window
        local resizeGrip = Instance.new("TextButton")
        resizeGrip.Name = "ResizeGrip"
        resizeGrip.AnchorPoint = Vector2.new(1, 1)
        resizeGrip.Position = UDim2.new(1, -4, 1, -4)
        resizeGrip.Size = UDim2.fromOffset(22, 22)
        resizeGrip.BackgroundTransparency = 1
        resizeGrip.AutoButtonColor = false
        resizeGrip.Font = Enum.Font.GothamBold
        resizeGrip.Text = "//"
        resizeGrip.TextSize = 10
        resizeGrip.TextTransparency = 0.58
        resizeGrip.ZIndex = 20
        resizeGrip.Parent = shellClip

        -- ============================================================
        -- FLOATING LIQUID GLASS OPEN PILL (When minimized — Mobile & PC)
        -- ============================================================
        local miniPill = Glass.CreateSurface({
            Name = "OpenGlassPill",
            Parent = screenGui,
            Role = "Popover",
            Pill = true,
            Shadow = true,
            AnchorPoint = Vector2.new(0.5, 0),
            Position = UDim2.new(0.5, 0, 0, 56),
            Size = UDim2.fromOffset(178, 40),
            ZIndex = 160,
        })
        miniPill.Visible = false
        miniPill.Active = true

        local miniScale = Instance.new("UIScale")
        miniScale.Scale = 0.85
        miniScale.Parent = miniPill

        local miniIcon = Icons.Create(miniPill, opts.BrandIcon or "reconnect", 16, Theme.State.Accent)
        miniIcon.AnchorPoint = Vector2.new(0, 0.5)
        miniIcon.Position = UDim2.new(0, 14, 0.5, 0)
        miniIcon.ZIndex = 164

        local miniLabel = Instance.new("TextLabel")
        miniLabel.BackgroundTransparency = 1
        miniLabel.Position = UDim2.fromOffset(37, 0)
        miniLabel.Size = UDim2.new(1, -48, 1, 0)
        miniLabel.Font = Enum.Font.GothamBold
        miniLabel.Text = titleText
        miniLabel.TextSize = 13
        miniLabel.TextXAlignment = Enum.TextXAlignment.Left
        miniLabel.TextTruncate = Enum.TextTruncate.AtEnd
        miniLabel.ZIndex = 164
        miniLabel.Parent = miniPill

        local miniBtn = Instance.new("TextButton")
        miniBtn.BackgroundTransparency = 1
        miniBtn.Size = UDim2.fromScale(1, 1)
        miniBtn.Text = ""
        miniBtn.AutoButtonColor = false
        miniBtn.ZIndex = 166
        miniBtn.Parent = miniPill

        local pillActiveTouch = nil
        local pillDragStart = nil
        local pillWasDragged = false
        local pillStartPos = nil

        miniBtn.InputBegan:Connect(function(input)
            local isTouch = input.UserInputType == Enum.UserInputType.Touch
            if input.UserInputType == Enum.UserInputType.MouseButton1 or isTouch then
                pillActiveTouch = isTouch and input or nil
                pillDragStart = input.Position
                pillStartPos = miniPill.Position
                pillWasDragged = false
            end
        end)

        local pillMoveConn = Services.UserInputService.InputChanged:Connect(function(input)
            if not pillDragStart or not pillStartPos then return end
            local matched = pillActiveTouch and (input == pillActiveTouch)
                or (not pillActiveTouch and input.UserInputType == Enum.UserInputType.MouseMovement)
            if not matched then return end

            local d = input.Position - pillDragStart
            if d.Magnitude > 8 then
                pillWasDragged = true
                local vp = Services.GetViewportSize()
                local halfW = math.max(20, vp.X * 0.5 - 94)
                local nx = math.clamp(pillStartPos.X.Offset + d.X, -halfW, halfW)
                local ny = math.clamp(pillStartPos.Y.Offset + d.Y, 46, math.max(58, vp.Y - 56))
                miniPill.Position = UDim2.new(0.5, nx, 0, ny)
            end
        end)

        local pillEndConn = Services.UserInputService.InputEnded:Connect(function(input)
            if pillActiveTouch then
                if input == pillActiveTouch then
                    pillActiveTouch = nil
                    pillDragStart = nil
                end
            elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
                pillDragStart = nil
            end
        end)

        -- ============================================================
        -- DRAWER SPRING & RESPONSIVE VIEWPORT LAYOUT
        -- ============================================================
        local isOpen = true
        local destroyed = false
        local tabs = {}
        local activeTab = nil
        local connections = { pillMoveConn, pillEndConn }
        local cleanupHooks = {}

        local drawerSpring = Spring.new(-sidebarW - 10, 380, 28, function(x)
            if isDrawerMode and sidebar and sidebar.Parent then
                sidebar.Position = UDim2.fromOffset(x, 6)
            end
        end)

        local function setDrawerOpen(open)
            if not isDrawerMode then return end
            drawerOpen = open and true or false
            drawerScrim.Visible = drawerOpen
            if drawerOpen then
                sidebar.Visible = true
                drawerSpring:SetTarget(6)
            else
                drawerSpring:SetTarget(-sidebarW - 16)
                task.delay(0.24, function()
                    if isDrawerMode and not drawerOpen and sidebar and sidebar.Parent then
                        sidebar.Visible = false
                    end
                end)
            end
        end

        menuBtn.Activated:Connect(function()
            setDrawerOpen(not drawerOpen)
        end)
        drawerScrim.Activated:Connect(function()
            setDrawerOpen(false)
        end)

        local function applyResponsiveLayout()
            local vp = Services.GetViewportSize()
            local narrow = vp.X < 620
            local isCompact = Services.IsMobile() or vp.Y < 500
            -- Always stay cleanly below Roblox's TopBar & clear of bottom mobile thumbstick/jump buttons
            local topSafe = 58
            local botSafe = isCompact and 22 or 18
            local availH = math.max(230, vp.Y - topSafe - botSafe)
            local centerOffsetY = math.floor((topSafe - botSafe) * 0.5)

            isDrawerMode = narrow

            if narrow then
                local targetW = math.clamp(vp.X - 28, 290, 520)
                local targetH = math.clamp(availH, 260, 480)
                rootFrame.Size = UDim2.fromOffset(targetW, targetH)
                rootFrame.Position = UDim2.new(0.5, 0, 0.5, centerOffsetY)
                responsiveFactor = 1.0

                menuCircle.Visible = true
                resizeGrip.Visible = false
                pagesHolder.Position = UDim2.fromOffset(0, 0)
                pagesHolder.Size = UDim2.fromScale(1, 1)

                sidebar.Size = UDim2.new(0, math.min(200, targetW - 44), 1, -12)
                if not drawerOpen then
                    sidebar.Visible = false
                    sidebar.Position = UDim2.fromOffset(-220, 6)
                    drawerScrim.Visible = false
                else
                    sidebar.Visible = true
                    sidebar.Position = UDim2.fromOffset(6, 6)
                    drawerScrim.Visible = true
                end
            else
                drawerOpen = false
                drawerScrim.Visible = false
                menuCircle.Visible = false
                resizeGrip.Visible = not Services.IsMobile()

                local curSideW = isCompact and 156 or sidebarW
                local maxW = isCompact and math.min(desktopW, math.floor(vp.X * 0.74)) or math.min(desktopW, vp.X - 48)
                local maxH = isCompact and math.min(325, availH) or math.min(desktopH, availH)
                local targetW = math.clamp(maxW, 470, 1060)
                local targetH = math.clamp(maxH, 240, 720)

                rootFrame.Size = UDim2.fromOffset(targetW, targetH)
                rootFrame.Position = UDim2.new(0.5, 0, 0.5, centerOffsetY)
                responsiveFactor = 1.0

                sidebar.Visible = true
                sidebar.Position = UDim2.fromOffset(6, 6)
                sidebar.Size = UDim2.new(0, curSideW - 8, 1, -12)

                pagesHolder.Position = UDim2.fromOffset(curSideW, 0)
                pagesHolder.Size = UDim2.new(1, -curSideW, 1, 0)
            end

            if rootScale and rootScale.Parent then
                rootScale.Scale = responsiveFactor * Theme.State.UIScale * math.max(0.01, openScaleVal)
            end
            task.defer(Glass.RefreshAcrylic)
        end

        -- Desktop resize grip
        do
            local resizing = false
            local rStart, rSize = nil, nil
            resizeGrip.InputBegan:Connect(function(inp)
                if inp.UserInputType == Enum.UserInputType.MouseButton1 then
                    resizing = true
                    rStart = inp.Position
                    rSize = Vector2.new(desktopW, desktopH)
                end
            end)
            table.insert(connections, Services.UserInputService.InputChanged:Connect(function(inp)
                if not resizing or not rStart or not rSize then return end
                if inp.UserInputType == Enum.UserInputType.MouseMovement then
                    local d = inp.Position - rStart
                    desktopW = math.clamp(rSize.X + d.X, 560, 1080)
                    desktopH = math.clamp(rSize.Y + d.Y, 320, 740)
                    applyResponsiveLayout()
                end
            end))
            table.insert(connections, Services.UserInputService.InputEnded:Connect(function(inp)
                if inp.UserInputType == Enum.UserInputType.MouseButton1 then
                    resizing = false
                end
            end))
        end

        -- ============================================================
        -- VISIBILITY & SPRING ANIMATIONS
        -- ============================================================
        local openSpring = Spring.new(0.90, 360, 26, function(s)
            openScaleVal = s
            if rootScale and rootScale.Parent then
                rootScale.Scale = responsiveFactor * Theme.State.UIScale * math.max(0.01, s)
            end
        end)

        local miniSpring = Spring.new(0.85, 380, 25, function(s)
            if miniScale and miniScale.Parent then
                miniScale.Scale = math.max(0.01, s)
            end
        end)

        local navPillSpring = Spring.new(0, 380, 28, function(y)
            if navPill and navPill.Parent then
                navPill.Position = UDim2.fromOffset(0, y)
            end
        end)

        local windowApi = {
            ScreenGui = screenGui,
            Root = rootFrame,
            Overlay = overlayRoot,
            FooterTintSlider = footerTintSlider,
            FooterAppearance = footerAppearance,
            FooterPreset = footerPreset,
        }

        function windowApi:EditOpenButton(bOpts)
            bOpts = bOpts or {}
            if bOpts.Title then miniLabel.Text = tostring(bOpts.Title) end
            if bOpts.Position then miniPill.Position = bOpts.Position end
            if bOpts.Width then miniPill.Size = UDim2.fromOffset(bOpts.Width, 40) end
        end

        function windowApi:SetVisible(vis)
            if destroyed then return end
            isOpen = vis and true or false
            Glass.SetHubVisible(isOpen)
            if isOpen then
                rootFrame.Visible = true
                miniPill.Visible = false
                openSpring:Snap(0.92)
                openSpring:SetTarget(1.0)
                Glass.PlaySweep(shellRec)
            else
                if isDrawerMode then setDrawerOpen(false) end
                openSpring:SetTarget(0.90)
                rootFrame.Visible = false
                miniPill.Visible = true
                miniSpring:Snap(0.86)
                miniSpring:SetTarget(1.0)
            end
        end

        function windowApi:Toggle()
            self:SetVisible(not isOpen)
        end

        function windowApi:SetToggleKey(kc) toggleKey = kc end
        function windowApi:GetToggleKey() return toggleKey end
        function windowApi:Notify(nOpts) toastManager:Notify(nOpts) end
        function windowApi:Alert(aOpts) Feedback.ShowAlert(overlayRoot, aOpts) end
        function windowApi:OnCleanup(fn) table.insert(cleanupHooks, fn) end

        function windowApi:Destroy()
            if destroyed then return end
            destroyed = true
            for _, fn in ipairs(cleanupHooks) do pcall(fn) end
            for _, c in ipairs(connections) do pcall(function() c:Disconnect() end) end
            openSpring:Destroy()
            miniSpring:Destroy()
            navPillSpring:Destroy()
            drawerSpring:Destroy()
            Glass.Cleanup()
            Spring.CleanupAll()
            Theme.ClearListeners()
            if screenGui and screenGui.Parent then
                screenGui:Destroy()
            end
        end

        miniBtn.Activated:Connect(function()
            if not pillWasDragged then
                windowApi:SetVisible(true)
            end
        end)

        makeCircleBtn("minimize", 1, function()
            windowApi:SetVisible(false)
        end)

        makeCircleBtn("close", 2, function()
            windowApi:Alert({
                Title = "Unload " .. titleText .. "?",
                Message = "This will cleanly disconnect all scripts, remove backdrop blur, and unmount the CoreGui interface.",
                ConfirmText = "Unload",
                CancelText = "Minimize",
                Destructive = true,
                OnConfirm = function() windowApi:Destroy() end,
                OnCancel = function() windowApi:SetVisible(false) end,
            })
        end)

        table.insert(connections, Services.UserInputService.InputBegan:Connect(function(input, gp)
            if not gp and input.UserInputType == Enum.UserInputType.Keyboard and input.KeyCode == toggleKey then
                windowApi:Toggle()
            end
        end))

        local cam = Services.Workspace.CurrentCamera
        if cam then
            table.insert(connections, cam:GetPropertyChangedSignal("ViewportSize"):Connect(applyResponsiveLayout))
        end

        table.insert(connections, Services.Lighting:GetPropertyChangedSignal("ClockTime"):Connect(function()
            if Theme.State.Appearance == "Auto" then
                local nextResolved = Theme.ResolveAutoMode(Services.Lighting)
                if nextResolved ~= Theme.State.ResolvedMode then
                    Theme.State.ResolvedMode = nextResolved
                    Theme.Emit()
                end
            end
        end))

        Controls.BindTheme(rootFrame, function(state, pal)
            shellClipCorner.CornerRadius = UDim.new(0, state.CornerRadius)
            sideCorner.CornerRadius = UDim.new(0, math.max(8, state.CornerRadius - 6))
            brandBadge.BackgroundColor3 = state.Accent
            brandLbl.TextColor3 = pal.TextPrimary
            sepSlash.TextColor3 = pal.TextMuted
            pageTitleLbl.TextColor3 = pal.TextSecondary
            headerLine.BackgroundColor3 = pal.Divider
            headerLine.BackgroundTransparency = pal.DividerTrans
            sideStroke.Color = pal.Divider
            sideStroke.Transparency = pal.DividerTrans
            appLabel.TextColor3 = pal.TextSecondary
            Icons.SetColor(menuIcon, pal.TextPrimary)
            resizeGrip.TextColor3 = pal.TextMuted
            miniLabel.TextColor3 = pal.TextPrimary
            Icons.SetColor(miniIcon, state.Accent)

            -- Subtle sidebar glass depth contrast (deeper in drawer mode so text over cards stays crisp)
            sidebar.BackgroundColor3 = pal.Mode == "Light" and Color3.fromRGB(238, 242, 250) or Color3.fromRGB(10, 12, 18)
            sidebar.BackgroundTransparency = isDrawerMode and (pal.Mode == "Light" and 0.08 or 0.12) or (pal.Mode == "Light" and 0.65 or 0.68)

            if pal.Mode == "Light" then
                navPill.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
                navPill.BackgroundTransparency = 0.20
                navTopGleam.BackgroundTransparency = 0.45
            else
                navPill.BackgroundColor3 = state.Accent:Lerp(Color3.fromRGB(255, 255, 255), 0.12)
                navPill.BackgroundTransparency = 0.85
                navTopGleam.BackgroundTransparency = 0.76
            end

            footerTintSlider:Set(math.floor(state.GlassTint * 100 + 0.5), true)
            footerAppearance:Set(state.Appearance, true)
            footerPreset:Set(state.Preset, true)

            if rootScale and rootScale.Parent then
                rootScale.Scale = responsiveFactor * state.UIScale * math.max(0.01, openScaleVal)
            end

            local inactiveIconCol = pal.Mode == "Light" and Color3.fromRGB(96, 108, 128) or Color3.fromRGB(162, 176, 198)
            for _, t in ipairs(tabs) do
                local isAct = (t == activeTab)
                t.Label.TextColor3 = isAct and pal.TextPrimary or pal.TextSecondary
                Icons.SetColor(t.Icon, isAct and state.Accent or inactiveIconCol)
            end
        end)

        -- ============================================================
        -- TAB CREATION API
        -- ============================================================
        function windowApi:SelectTab(tabObj)
            if not tabObj then return end
            if activeTab == tabObj then
                if isDrawerMode and drawerOpen then setDrawerOpen(false) end
                return
            end
            activeTab = tabObj
            pageTitleLbl.Text = tabObj.Title

            local state = Theme.State
            local pal = Theme.GetPalette()

            local inactiveIconCol = pal.Mode == "Light" and Color3.fromRGB(96, 108, 128) or Color3.fromRGB(162, 176, 198)
            for _, t in ipairs(tabs) do
                local isAct = (t == activeTab)
                t.Page.Visible = isAct
                t.Label.TextColor3 = isAct and pal.TextPrimary or pal.TextSecondary
                t.Label.Font = isAct and Enum.Font.GothamBold or Enum.Font.GothamMedium
                Icons.SetColor(t.Icon, isAct and state.Accent or inactiveIconCol)
            end

            local targetY = (tabObj.Index - 1) * navRowStep
            navPill.Visible = true
            navPillSpring:SetTarget(targetY)
            task.defer(Glass.RefreshAcrylic)

            if isDrawerMode and drawerOpen then
                setDrawerOpen(false)
            end
        end

        function windowApi:CreateTab(tabOpts)
            tabOpts = tabOpts or {}
            local idx = #tabs + 1
            local tTitle = tabOpts.Title or ("Tab " .. idx)

            local navBtn = Instance.new("TextButton")
            navBtn.Name = "Nav_" .. tTitle
            navBtn.BackgroundTransparency = 1
            navBtn.AutoButtonColor = false
            navBtn.Size = UDim2.new(1, 0, 0, navRowHeight)
            navBtn.Text = ""
            navBtn.LayoutOrder = idx
            navBtn.ZIndex = 32
            navBtn.Parent = navItemsHolder

            local navHoverCorner = Instance.new("UICorner")
            navHoverCorner.CornerRadius = UDim.new(0, 11)
            navHoverCorner.Parent = navBtn

            local iconObj = Icons.Create(navBtn, tabOpts.Icon or "cube", 16, Color3.fromRGB(162, 176, 198))
            iconObj.AnchorPoint = Vector2.new(0, 0.5)
            iconObj.Position = UDim2.new(0, 12, 0.5, 0)
            iconObj.ZIndex = 33

            local lbl = Instance.new("TextLabel")
            lbl.BackgroundTransparency = 1
            lbl.Position = UDim2.fromOffset(36, 0)
            lbl.Size = UDim2.new(1, -42, 1, 0)
            lbl.Font = Enum.Font.GothamMedium
            lbl.Text = tTitle
            lbl.TextColor3 = Theme.GetPalette().TextSecondary
            lbl.TextSize = 13
            lbl.TextXAlignment = Enum.TextXAlignment.Left
            lbl.TextTruncate = Enum.TextTruncate.AtEnd
            lbl.ZIndex = 33
            lbl.Parent = navBtn

            navBtn.MouseEnter:Connect(function()
                if activeTab and activeTab.NavButton == navBtn then return end
                local pal = Theme.GetPalette()
                navBtn.BackgroundColor3 = pal.Mode == "Light" and Color3.fromRGB(255, 255, 255) or Color3.fromRGB(255, 255, 255)
                navBtn.BackgroundTransparency = pal.Mode == "Light" and 0.65 or 0.93
            end)
            navBtn.MouseLeave:Connect(function()
                navBtn.BackgroundTransparency = 1
            end)

            local page = Instance.new("ScrollingFrame")
            page.Name = "Page_" .. tTitle
            page.BackgroundTransparency = 1
            page.BorderSizePixel = 0
            page.Size = UDim2.fromScale(1, 1)
            page.ScrollBarThickness = 0
            page.ScrollBarImageTransparency = 1
            page.AutomaticCanvasSize = Enum.AutomaticSize.Y
            page.CanvasSize = UDim2.fromOffset(0, 0)
            page.Visible = false
            page.ZIndex = 9
            page.Parent = pagesHolder

            local pagePad = Instance.new("UIPadding")
            pagePad.PaddingTop = UDim.new(0, 12)
            pagePad.PaddingBottom = UDim.new(0, 20)
            pagePad.PaddingLeft = UDim.new(0, 14)
            pagePad.PaddingRight = UDim.new(0, 16)
            pagePad.Parent = page

            local pageLayout = Instance.new("UIListLayout")
            pageLayout.SortOrder = Enum.SortOrder.LayoutOrder
            pageLayout.Padding = UDim.new(0, 10)
            pageLayout.Parent = page

            local tabApi = attachBuilders(page, overlayRoot)
            tabApi.Index = idx
            tabApi.Title = tTitle
            tabApi.Page = page
            tabApi.NavButton = navBtn
            tabApi.Label = lbl
            tabApi.Icon = iconObj

            local cardOrder = 0
            function tabApi:AddCard(cOpts)
                cOpts = cOpts or {}
                cardOrder = cardOrder + 1
                cOpts.LayoutOrder = cOpts.LayoutOrder or cardOrder
                local cardFrame, contentFrame = Controls.CreateCard(page, cOpts)
                local cardApi = attachBuilders(contentFrame, overlayRoot)
                cardApi.Card = cardFrame
                return cardApi
            end

            

            table.insert(tabs, tabApi)

            navBtn.Activated:Connect(function()
                windowApi:SelectTab(tabApi)
            end)

            if idx == 1 then
                navPillSpring:Snap(0)
                windowApi:SelectTab(tabApi)
            end

            return tabApi
        end

        applyResponsiveLayout()
        Glass.SetHubVisible(true)
        openSpring:SetTarget(1.0)

        return windowApi
    end

    return Window
end

__modules["Adapter"] = function()
    -- Reconnect Glass Hub :: Drop-In Legacy UI Compatibility Adapter
    -- Allows migrating scripts that use flat UI calls (CreateTab, CreateSection,
    -- CreateToggle, CreateButton, CreateTextbox, CreateDropdown, IsAlive, Notify)
    -- directly onto Reconnect Liquid Glass cards, toggles, buttons, inputs & toasts.

    local Adapter = {}

    function Adapter.Create(Library, opts)
        opts = opts or {}

        local Theme = Library.Theme
        if opts.Accent then
            Theme.Set("Accent", opts.Accent)
        end

        local win = Library:CreateWindow({
            Title = opts.Title or "Reconnect Hub",
            Subtitle = opts.Subtitle or "Liquid Glass",
            BrandIcon = opts.BrandIcon or "reconnect",
            Appearance = opts.Appearance or "Dark",
            Preset = opts.Preset or "Regular",
            ToggleKey = opts.ToggleKey or Enum.KeyCode.RightShift,
            Width = opts.Width or 640,
            Height = opts.Height or 420,
            SidebarWidth = opts.SidebarWidth or 178,
            IconBaseUrl = opts.IconBaseUrl,
        })

        local alive = true
        win:OnCleanup(function()
            alive = false
        end)

        local tabIcons = opts.TabIcons or {}
        local function guessIcon(name)
            local key = string.lower(tostring(name or ""))
            if tabIcons[name] then return tabIcons[name] end
            if tabIcons[key] then return tabIcons[key] end
            if string.find(key, "home") or string.find(key, "main") then return "home" end
            if string.find(key, "farm") or string.find(key, "combat") then return "sword" end
            if string.find(key, "event") or string.find(key, "gift") then return "gift" end
            if string.find(key, "shop") or string.find(key, "craft") then return "shop" end
            if string.find(key, "quest") or string.find(key, "code") then return "trophy" end
            if string.find(key, "script") then return "scripts" end
            if string.find(key, "player") then return "player" end
            if string.find(key, "world") or string.find(key, "visual") then return "world" end
            if string.find(key, "setting") or string.find(key, "config") then return "settings" end
            return "explore"
        end

        local S = {
            Window = win,
            ScreenGui = win.ScreenGui,
        }

        function S.IsAlive()
            return alive and win.ScreenGui ~= nil and win.ScreenGui.Parent ~= nil
        end

        function S.Notify(text, duration, kind)
            if not S.IsAlive() then return end
            win:Notify({
                Title = opts.Title or "Notification",
                Message = tostring(text or ""),
                Duration = duration or 3,
                Type = kind or "Info",
            })
        end

        function S.Destroy()
            alive = false
            win:Destroy()
        end

        function S.OnCleanup(fn)
            win:OnCleanup(fn)
        end

        local function ensureCard(tabWrap)
            if not tabWrap._card then
                tabWrap._card = tabWrap._tab:AddCard({ Name = "DefaultSection" })
            end
            return tabWrap._card
        end

        function S.CreateTab(name, iconOverride)
            local tab = win:CreateTab({
                Title = tostring(name or "Tab"),
                Icon = iconOverride or guessIcon(name),
            })
            return {
                _tab = tab,
                _card = nil,
                Page = tab.Page,
                Tab = tab,
            }
        end

        function S.CreateSection(tabWrap, title, subtitle)
            local card = tabWrap._tab:AddCard({
                Title = tostring(title or "Section"),
                Subtitle = subtitle,
            })
            tabWrap._card = card
            return card
        end

        function S.CreateToggle(tabWrap, title, desc, def, cb, toggleOpts)
            local card = ensureCard(tabWrap)
            local extra = toggleOpts or {}
            local t = card:AddToggle({
                Title = tostring(title or "Toggle"),
                Description = (desc and desc ~= "") and tostring(desc) or nil,
                Icon = extra.Icon,
                IconColor = extra.IconColor,
                Color = extra.Color,
                Default = def == true,
                Callback = function(val)
                    if S.IsAlive() and cb then
                        cb(val)
                    end
                end,
            })
            local setFn = function(v)
                t:Set(v == true, true)
            end
            return {
                Set = setFn,
                SetState = setFn,
                SetValue = setFn,
                Get = function() return t:Get() end,
                Instance = t.Instance,
            }
        end

        function S.CreateSlider(tabWrap, title, desc, minVal, maxVal, defVal, cb, sliderOpts)
            local card = ensureCard(tabWrap)
            local extra = sliderOpts or {}
            if desc and desc ~= "" then
                card:AddLabel(tostring(desc), { Muted = true, TextSize = 11 })
            end
            local sl = card:AddSlider({
                Title = tostring(title or "Slider"),
                Min = tonumber(minVal) or 0,
                Max = tonumber(maxVal) or 100,
                Step = extra.Step or 1,
                Default = tonumber(defVal) or tonumber(minVal) or 0,
                Suffix = extra.Suffix or "",
                Color = extra.Color,
                Callback = function(val)
                    if S.IsAlive() and cb then
                        cb(val)
                    end
                end,
            })
            return {
                Set = function(v) sl:Set(v, true) end,
                SetValue = function(v) sl:Set(v, true) end,
                Get = function() return sl:Get() end,
                Instance = sl.Instance,
            }
        end

        function S.CreateButton(tabWrap, title, desc, cb, btnOpts)
            local card = ensureCard(tabWrap)
            local extra = btnOpts or {}
            if desc and desc ~= "" then
                card:AddLabel(tostring(desc), { Muted = true, TextSize = 11 })
            end
            return card:AddButton({
                Text = tostring(title or "Button"),
                Icon = extra.Icon,
                Style = extra.Style or "Regular",
                Color = extra.Color,
                TextColor = extra.TextColor,
                BorderColor = extra.BorderColor,
                FullWidth = extra.FullWidth ~= false,
                Callback = function()
                    if S.IsAlive() and cb then
                        cb()
                    end
                end,
            })
        end

        



        function S.CreateDropdown(tabWrap, title, desc, options, defaultOption, cb)
            if type(defaultOption) == "function" then
                cb = defaultOption
                defaultOption = nil
            end
            local card = ensureCard(tabWrap)
            if desc and desc ~= "" then
                card:AddLabel(tostring(desc), { Muted = true, TextSize = 11 })
            end
            local dd = card:AddDropdown({
                Title = tostring(title or "Select"),
                Options = options or {},
                Default = defaultOption,
                Callback = function(selected)
                    if S.IsAlive() and cb then
                        cb(selected)
                    end
                end,
            })
            return {
                Set = function(val) dd:Set(val, true) end,
                Get = function() return dd:Get() end,
                SetOptions = function(newOpts, newSel) dd:SetOptions(newOpts, newSel) end,
                Instance = dd.Instance,
            }
        end

        return S
    end

    return Adapter
end

__modules["Library"] = function()
    -- Reconnect Glass Hub :: Reusable Liquid Glass UI Library Entrypoint
    -- Can be used standalone via dist/ReconnectGlassLib.lua to build any Roblox CoreGui script hub.

    local function createLibrary(modules)
        local Services      = modules.Services
        local Spring        = modules.Spring
        local Theme         = modules.Theme
        local Glass         = modules.Glass
        local Icons         = modules.Icons
        local Controls      = modules.Controls
        local Inputs        = modules.Inputs
        local Feedback      = modules.Feedback
        local Window        = modules.Window

        -- Initialize subsystems in dependency order
        if modules.EmbeddedIcons then
            Icons.Init(modules.EmbeddedIcons)
        end
        Spring.Init(Services.RunService)
        Glass.Init({ Services = Services, Spring = Spring, Theme = Theme })
        Controls.Init({ Services = Services, Spring = Spring, Theme = Theme, Glass = Glass, Icons = Icons })
        Inputs.Init({ Services = Services, Spring = Spring, Theme = Theme, Glass = Glass, Icons = Icons, Controls = Controls })
        Feedback.Init({ Services = Services, Spring = Spring, Theme = Theme, Glass = Glass, Icons = Icons, Controls = Controls })
        Window.Init({
            Services = Services,
            Spring = Spring,
            Theme = Theme,
            Glass = Glass,
            Icons = Icons,
            Controls = Controls,
            Inputs = Inputs,
            Feedback = Feedback,
        })

        local Library = {
            Version = "1.0.0",
            Services = Services,
            Spring = Spring,
            Theme = Theme,
            Glass = Glass,
            Icons = Icons,
        }

        function Library:CreateAdapter(opts)
            if modules.Adapter then
                return modules.Adapter.Create(self, opts)
            end
            return nil
        end

        function Library:CreateWindow(opts)
            -- Singleton protection so re-executing never stacks duplicate CoreGui windows
            local env = Services.GetGlobalEnv()
            if env.__ReconnectGlassActiveWindow then
                pcall(function()
                    env.__ReconnectGlassActiveWindow:Destroy()
                end)
                env.__ReconnectGlassActiveWindow = nil
            end

            local win = Window.Create(opts)
            env.__ReconnectGlassActiveWindow = win
            return win
        end

        function Library:SetAppearance(mode)
            Theme.SetAppearance(mode, Services.Lighting)
        end

        function Library:ApplyMaterialPreset(presetName)
            Theme.ApplyPreset(presetName)
        end

        function Library:SetAccent(color3)
            Theme.Set("Accent", color3)
        end

        return Library
    end

    return createLibrary
end

local __LibraryFactory = __load("Library")
local ReconnectGlass = __LibraryFactory({
    Services      = __load("Services"),
    Spring        = __load("Spring"),
    Theme         = __load("Theme"),
    EmbeddedIcons = __load("EmbeddedIcons"),
    Icons         = __load("Icons"),
    Glass         = __load("Glass"),
    Controls      = __load("Controls"),
    Inputs        = __load("Inputs"),
    Feedback      = __load("Feedback"),
    Window        = __load("Window"),
    Adapter       = __load("Adapter"),
})

return ReconnectGlass
        end)()
        return Library:CreateAdapter({
            Title = "Rivals",
            Subtitle = "Reconnect Glass",
            BrandIcon = "reconnect",
            Appearance = "Dark",
            Preset = "Regular",
            ToggleKey = Enum.KeyCode.RightShift,
            Width = 760,
            Height = 520,
            SidebarWidth = 174,
            Accent = Color3.fromRGB(80, 175, 255),
            TabIcons = {
                Combat = "sword",
                Visuals = "world",
                Movement = "player",
                Lobby = "home",
                Settings = "settings",
            },
        })
    end)
    if not okUi or type(UI) ~= "table" then
        warn("[Rivals] Glass UI failed to initialize: " .. tostring(UI))
        return
    end
    if destroyed then
        UI.Destroy()
        return
    end
    glassUI = UI
    UI.OnCleanup(function()
        if destroy then destroy() end
    end)

    local CombatTab = UI.CreateTab("Combat")
    local VisualsTab = UI.CreateTab("Visuals")
    local MovementTab = UI.CreateTab("Movement")
    local LobbyTab = UI.CreateTab("Lobby")
    local SettingsTab = UI.CreateTab("Settings")

    UI.CreateSection(CombatTab, "Aim & Zoom", "Hold right-click to engage your configured aim controls.")
    safeCall(UI.CreateToggle, CombatTab, "RMB Auto Aim", "Locks onto enemy head even while crouching or jumping when holding Right-Click", Config.AutoAimEnabled, function(on)
        Config.AutoAimEnabled = on
        if not on then
            lockedEnemy = nil
            releaseAutoShot()
        end
        refreshFovVisibility()
        saveConfig()
    end)

    safeCall(UI.CreateToggle, CombatTab, "RMB Zoom", "Zooms camera in while holding Right-Click to aim & hit", Config.RmbZoomEnabled, function(on)
        Config.RmbZoomEnabled = on
        saveConfig()
    end)

    safeCall(UI.CreateSlider, CombatTab, "Zoom FOV", "Camera FOV while zooming on RMB (25 = tight, 70 = wide)", 25, 70, Config.RmbZoomFov, function(val)
        Config.RmbZoomFov = math.clamp(val, 25, 70)
        saveConfig()
    end)

    safeCall(UI.CreateToggle, CombatTab, "Auto Shoot on RMB", "Fires automatically once locked onto enemy with Right-Click", Config.AutoShootOnRmb, function(on)
        Config.AutoShootOnRmb = on
        if not on then
            releaseAutoShot()
        end
        saveConfig()
    end)

    UI.CreateSection(CombatTab, "Targeting", "Prediction, teammate filtering and target selection.")

    safeCall(UI.CreateToggle, CombatTab, "Movement Lead", "Predicts enemy strafe/dash movement to land shots", Config.LeadPrediction, function(on)
        Config.LeadPrediction = on
        saveConfig()
    end)

    safeCall(UI.CreateSlider, CombatTab, "Lead Strength", "Aim lead amount for moving targets (0 - 45)", 0, 45, math.floor(Config.LeadFactor * 100 + 0.5), function(val)
        Config.LeadFactor = math.clamp(val / 100, 0.0, 0.45)
        saveConfig()
    end)

    safeCall(UI.CreateToggle, CombatTab, "Team Check (Enemies Only)", "Ignores teammates so aim only locks onto enemies", Config.TeamCheck, function(on)
        Config.TeamCheck = on
        if lockedEnemy and not isEnemyPlayer(lockedEnemy) then
            lockedEnemy = nil
        end
        saveConfig()
    end)

    UI.CreateSection(MovementTab, "Attack Stance", "Adjust crouching while aiming or firing.")

    safeCall(UI.CreateToggle, MovementTab, "Crouch While Attacking", "Crouches while hitting/aiming so you take fewer hits", Config.CrouchWhileAttacking, function(on)
        Config.CrouchWhileAttacking = on
        if not on then
            setAttackCrouch(false)
        end
        saveConfig()
    end)

    safeCall(UI.CreateSlider, MovementTab, "Crouch Height", "How low crouch goes (20 = lowest, 85 = highest)", 20, 85, math.floor(Config.CrouchHipHeightRatio * 100 + 0.5), function(val)
        Config.CrouchHipHeightRatio = math.clamp(val / 100, 0.20, 0.85)
        if crouchApplied then
            setAttackCrouch(true)
        end
        saveConfig()
    end)

    UI.CreateSection(VisualsTab, "Enemy Overlay", "Enemy highlights, health labels and distance indicators.")

    safeCall(UI.CreateToggle, VisualsTab, "Enemy Locations", "Shows enemy players only with red highlight, HP & distance", Config.ShowEnemyLocations, function(on)
        Config.ShowEnemyLocations = on
        if not on then
            hideAllEnemyVisuals()
        end
        saveConfig()
    end)

    safeCall(UI.CreateToggle, CombatTab, "Sticky Target", "Keeps locked onto current enemy head while crouching or jumping until RMB release", Config.StickyTarget, function(on)
        Config.StickyTarget = on
        if not on then
            lockedEnemy = nil
        end
        saveConfig()
    end)

    UI.CreateSection(VisualsTab, "Aim Radius", "Control the on-screen targeting ring.")

    safeCall(UI.CreateToggle, VisualsTab, "Show FOV Ring", "Displays pointer/reticle lock radius ring", Config.ShowFovRing, function(on)
        Config.ShowFovRing = on
        refreshFovVisibility()
        saveConfig()
    end)

    safeCall(UI.CreateToggle, CombatTab, "Wall Check", "Skips targets behind solid geometry", Config.WallCheck, function(on)
        Config.WallCheck = on
        saveConfig()
    end)

    safeCall(UI.CreateDropdown, CombatTab, "Target Part", "Choose aim bone on enemy", { "Head", "HumanoidRootPart" }, Config.TargetPartName, function(selected)
        Config.TargetPartName = selected
        saveConfig()
    end)

    safeCall(UI.CreateSlider, VisualsTab, "FOV Radius", "Lock zone in screen pixels", 40, 600, Config.FovRadiusPx, function(val)
        Config.FovRadiusPx = val
        refreshFovVisibility()
        saveConfig()
    end)

    safeCall(UI.CreateSlider, CombatTab, "Lock Speed", "Camera smoothing (10 = 0.10, 100 = 1.00)", 10, 100, math.floor(Config.Smoothness * 100 + 0.5), function(val)
        Config.Smoothness = math.clamp(val / 100, 0.05, 1.0)
        saveConfig()
    end)

    UI.CreateSection(MovementTab, "Walk Speed", "Enable and tune your movement multiplier.")

    safeCall(UI.CreateToggle, MovementTab, "Speed Boost (3.0x)", "Boosts movement speed (default 3.0x)", Config.WalkSpeedEnabled, function(on)
        Config.WalkSpeedEnabled = on
        updateWalkSpeed()
        saveConfig()
    end)

    safeCall(UI.CreateSlider, MovementTab, "Speed Multiplier", "Walk speed boost (10 = 1.0x, 20 = 2.0x, 30 = 3.0x)", 10, 30, math.floor(Config.WalkSpeedMultiplier * 10 + 0.5), function(val)
        Config.WalkSpeedMultiplier = math.clamp(val / 10, 1.0, 3.0)
        updateWalkSpeed()
        saveConfig()
    end)

    UI.CreateSection(LobbyTab, "Automation", "Queue, rewards and out-of-bounds controls.")

    safeCall(UI.CreateToggle, LobbyTab, "Auto Duel Queue", "Automatically queues via remote or DuelsSign/RotatingQueue", Config.AutoQueue, function(on)
        Config.AutoQueue = on
        if on then
            startAutoQueueLoop()
        end
        saveConfig()
    end)

    safeCall(UI.CreateToggle, LobbyTab, "Anti Out Of Bounds", "Returns to spawn when near OutOfBoundsPart", Config.AntiOutOfBounds, function(on)
        Config.AntiOutOfBounds = on
        if on then
            startAntiOobLoop()
        end
        saveConfig()
    end)

    safeCall(UI.CreateToggle, LobbyTab, "Auto Claim Rewards", "Automatically claims free rewards", Config.AutoClaimRewards, function(on)
        Config.AutoClaimRewards = on
        if on then
            startAutoClaimLoop()
        end
        saveConfig()
    end)

    UI.CreateSection(SettingsTab, "Persistence", "Existing SakuraRivals configuration files remain compatible.")

    safeCall(UI.CreateToggle, SettingsTab, "Auto Save Config", "Saves setting changes automatically to disk", Config.AutoSaveConfig, function(on)
        Config.AutoSaveConfig = on
        if on then
            saveConfig(true)
        end
    end)

    safeCall(UI.CreateToggle, SettingsTab, "Auto Execute", "Queues full Rivals script on teleport/rejoin", Config.AutoExecute, function(on)
        Config.AutoExecute = on
        autoExecQueued = false
        if on then
            queueAutoExecute()
        end
        saveConfig()
    end)

    safeCall(UI.CreateSection, LobbyTab, "Quick Actions")

    safeCall(UI.CreateButton, LobbyTab, "Claim Rewards Now", "Claims available free rewards once", function()
        claimFreeRewardsAction()
    end)

    safeCall(UI.CreateButton, LobbyTab, "Return To Spawn", "Teleports character to spawn location", function()
        returnToLobbySpawn()
    end)
end

task.spawn(buildUI)

if Config.AutoQueue then
    startAutoQueueLoop()
end
if Config.AntiOutOfBounds then
    startAntiOobLoop()
end
if Config.AutoClaimRewards then
    startAutoClaimLoop()
end
if Config.AutoExecute then
    queueAutoExecute()
end
refreshFovVisibility()

local teleportConn = LocalPlayer.OnTeleport:Connect(function()
    autoExecQueued = false
    releaseAutoShot()
    if Config.AutoExecute then
        queueAutoExecute()
    end
end)

local charAddedConn = LocalPlayer.CharacterAdded:Connect(function()
    defaultHipHeight = nil
    crouchApplied = false
    baseWalkSpeed = nil
    lastAppliedWalkSpeed = nil
    zoomApplied = false
    normalFov = nil
    releaseAutoShot()
end)

local playerRemovingConn = Players.PlayerRemoving:Connect(function(plr)
    removeEnemyVisualFor("plr_" .. tostring(plr.UserId))
    if lockedEnemy == plr then
        lockedEnemy = nil
    end
end)

local beganConn = UserInputService.InputBegan:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton2 then
        isRmbHeld = true
        lockedEnemy = nil
    elseif input.UserInputType == Enum.UserInputType.MouseButton1 and not autoMouseHeld then
        isLmbHeld = true
    end
end)

local endedConn = UserInputService.InputEnded:Connect(function(input)
    if input.UserInputType == Enum.UserInputType.MouseButton2 then
        isRmbHeld = false
        lockedEnemy = nil
        releaseAutoShot()
    elseif input.UserInputType == Enum.UserInputType.MouseButton1 and not autoMouseHeld then
        isLmbHeld = false
    end
end)

local heartbeatConn = RunService.Heartbeat:Connect(function()
    updateWalkSpeed()
end)

pcall(function()
    RunService:BindToRenderStep(BIND_NAME, Enum.RenderPriority.Last.Value, function()
        local camera = Workspace.CurrentCamera
        if camera then
            updateEnemyLocations(camera)
            if fovRing.Visible then
                local aimPos = getAimScreenPos(camera)
                fovRing.Position = UDim2.fromOffset(aimPos.X, aimPos.Y)
            end
        end

        local rmbPressed = UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
        local rmbActive = isRmbHeld or rmbPressed
        local lmbActive = isLmbHeld and (not autoMouseHeld) and UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton1)

        if not rmbPressed then
            isRmbHeld = false
        end
        if not lmbActive then
            isLmbHeld = false
        end

        updateRmbZoom(camera, rmbActive)

        if not Config.Running or not Config.AutoAimEnabled then
            setAttackCrouch(false)
            releaseAutoShot()
            fovStroke.Color = Color3.fromRGB(130, 140, 160)
            return
        end

        if not rmbActive then
            lockedEnemy = nil
            releaseAutoShot()
            setAttackCrouch(lmbActive)
            fovStroke.Color = Color3.fromRGB(80, 175, 255)
            return
        end

        if not camera then
            setAttackCrouch(true)
            return
        end

        local targetPart = nil
        if Config.StickyTarget and isEnemyPlayer(lockedEnemy) then
            targetPart = getEnemyPart(lockedEnemy.Character)
            if not targetPart then
                lockedEnemy = nil
            end
        elseif lockedEnemy and not isEnemyPlayer(lockedEnemy) then
            lockedEnemy = nil
        end

        if not targetPart then
            local enemy, part = getClosestEnemyOnScreen()
            lockedEnemy = enemy
            targetPart = part
        end

        if not targetPart then
            releaseAutoShot()
            setAttackCrouch(lmbActive)
            fovStroke.Color = Color3.fromRGB(235, 175, 65)
            return
        end

        setAttackCrouch(true)
        fovStroke.Color = Color3.fromRGB(70, 220, 120)
        local camPos = camera.CFrame.Position
        local aimPoint = getPredictedAimPosition(targetPart, camPos)
        local goal = CFrame.lookAt(camPos, aimPoint)
        camera.CFrame = camera.CFrame:Lerp(goal, math.clamp(Config.Smoothness, 0.05, 1))

        if Config.AutoShootOnRmb then
            local toTarget = aimPoint - camPos
            if toTarget.Magnitude > 0.1 then
                local alignDot = camera.CFrame.LookVector:Dot(toTarget.Unit)
                if alignDot >= 0.965 then
                    triggerShot()
                end
            end
        end
    end)
end)

destroy = function()
    if destroyed then return end
    destroyed = true
    saveConfig()
    releaseAutoShot()
    local cam = Workspace.CurrentCamera
    if cam and zoomApplied and normalFov then
        pcall(function()
            cam.FieldOfView = normalFov
        end)
    end
    zoomApplied = false
    normalFov = nil
    Config.WalkSpeedEnabled = false
    updateWalkSpeed()
    setAttackCrouch(false)
    clearEspLabels()
    Config.Running = false
    Config.AutoAimEnabled = false
    Config.AutoQueue = false
    Config.AntiOutOfBounds = false
    Config.AutoClaimRewards = false
    isRmbHeld = false
    isLmbHeld = false
    lockedEnemy = nil
    pcall(function()
        RunService:UnbindFromRenderStep(BIND_NAME)
    end)
    pcall(function()
        heartbeatConn:Disconnect()
    end)
    pcall(function()
        teleportConn:Disconnect()
    end)
    pcall(function()
        charAddedConn:Disconnect()
    end)
    pcall(function()
        playerRemovingConn:Disconnect()
    end)
    pcall(function()
        beganConn:Disconnect()
    end)
    pcall(function()
        endedConn:Disconnect()
    end)
    pcall(function()
        overlayGui:Destroy()
    end)
    if glassUI then
        pcall(glassUI.Destroy)
        glassUI = nil
    end
end

getgenv().SakuraRivalsScript = {
    Config = Config,
    SaveConfig = function()
        saveConfig(true)
    end,
    LoadConfig = loadConfig,
    QueueAutoExecute = queueAutoExecute,
    Destroy = destroy,
}				