-- ============================================================================
-- Reconnect Script Hub :: Full Liquid Glass Hub (Single-File Bundle)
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
        SidebarTransClear = 0.56,
        SidebarTransTint  = 0.14,
        CardTransClear    = 0.72,
        CardTransTint     = 0.40,
        ControlTransClear = 0.78,
        ControlTransTint  = 0.52,
        PopoverTrans      = 0.14,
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

    -- Role-aware specular edge curve (eliminates nested wireframe box fatigue):
    -- Outer shell ("Sidebar"/"Popover"/"Lens") catches crisp corner light;
    -- Inner "Card" and recessed "Control"/"Pill" surfaces use whisper-soft subtle edges.
    function Theme.GetRimSequence(role)
        local pal = Theme.GetPalette()
        local intensity = math.clamp(Theme.State.RimIntensity, 0, 1)
        if Theme.State.IncreaseContrast then
            intensity = math.clamp(intensity + 0.25, 0, 1)
        end

        local isOuter = (role == nil or role == "Sidebar" or role == "Popover" or role == "Lens")
        local isCard = (role == "Card")

        local litTarget, sideTarget, bounceTarget
        if isOuter then
            litTarget = pal.Mode == "Light" and 0.12 or 0.28
            sideTarget = pal.Mode == "Light" and 0.86 or 0.94
            bounceTarget = pal.Mode == "Light" and 0.48 or 0.62
        elseif isCard then
            litTarget = pal.Mode == "Light" and 0.42 or 0.60
            sideTarget = pal.Mode == "Light" and 0.92 or 0.96
            bounceTarget = pal.Mode == "Light" and 0.68 or 0.82
        else
            litTarget = pal.Mode == "Light" and 0.48 or 0.66
            sideTarget = pal.Mode == "Light" and 0.93 or 0.97
            bounceTarget = pal.Mode == "Light" and 0.74 or 0.85
        end

        local litCorner = lerp(0.94, litTarget, intensity)
        local quietSide = lerp(0.99, sideTarget, intensity)
        local bounceCorner = lerp(0.96, bounceTarget, intensity)

        local transSeq = NumberSequence.new({
            NumberSequenceKeypoint.new(0.00, litCorner),
            NumberSequenceKeypoint.new(0.36, quietSide),
            NumberSequenceKeypoint.new(0.64, quietSide),
            NumberSequenceKeypoint.new(1.00, bounceCorner),
        })

        local disp = math.clamp(Theme.State.Dispersion, 0, 1)
        local dispScale = isOuter and 1.0 or 0.45
        local cStart = pal.RimLight:Lerp(pal.RimChromaticA, disp * 0.48 * dispScale)
        local cMid = pal.RimLight
        local cEnd = pal.RimLight:Lerp(pal.RimChromaticB, disp * 0.42 * dispScale)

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
        ["activity"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADWUlEQVR42u2ZS2gUQRCGv56NiU9ERVFEERG9iShiQFF8Xr0IYkAQL+JNPHjwJnhQPCtED971JF4kEFBQRNCTGPAJPvAZgojGR3anPPg3FoOzm01m1w1MQ9E9vb079VdX/VXdG8yMqdwSpngrAZQASgCt/e1kKgII6lOJnyu8dbVAeQO6gT3AT2DQASm+mVnRMsvMbtqflprZoJnNNrNgZknR7yvShSrqjwLbon2AHcBhjSudGgNBbjIHOChlU6Cm8XZgGlAtOh6SAq1vwF5grQNVUb8RWKo1HQcgWn8WcEhzNc0nGi8FVreCkYoE0CtXSf/BbgZs1dpapwGIFHk883vmAAZgdytYNEzyPBB5fxNwt4F7/AJWAa/buQOJ3CFPepz1oytFi3wCvrjd6AZ2uthoOYCoULWO/BDr7JKSkWW+AaeANy6oEYA8Jgo50nQpEZwya4D1OUC75Bb7gPkuFgx4CPQD+zPxsA6YCXx37/Hva+SqTdVCfcA5YMk4qc+DvKwdugNscRl4mQxy2+WOFJgrmq04RRNgFHiqvqlaKDGzW6pnaqpp6om58SvVQ5jZVvvbquqP6bNu9QfMbNjMxiRVSXx+Z2Y7tTY0UwtNdxaycUhMXv2KgQDcBz5k6HaDKytWA+eBBY4YKpI4Xgwcy3OjpE7wXte4yx1O8iSuuwdcci43CtzMZOBeKZVKsXkCgzNElCowBizMI5x6MXAWeAxslsUatWfAFeCjYxADBlwwp8oFi/R5n+aSTP2UrXCH3A5bIwBxwRhwVTKR5BaVeiC67XbKbgOWK3jjnMn1htz3f+r5TB6RNMrESZPFV5opIUwUe0MVaVVGe6ECr8fliQpwUjEUXPx9nsyRMi2gzB5RMG904Fa6NTUZ6rnodyQnTtN230p4N7qfec4mrgBcBN4r3jw5WD1DtvraI5YQ91QbVaRMcKV1Ipe66ObSDH3/t4utaPVHUpKMQtHKF+TrSbNu2y4AcReybhSAly5wa514tRgtOpDh8Zi8TgNfJ3rUbAeAqPBt4K3e+V3BOgRcm4we7QIQdLg5ohPZDGAYOKHgDhOl7PAf/mJaobL6A/CkXq3fiQCyLDMp5VtxuTuegB5XgupUABR9U13+Q1MCKAGUAEoAJYAp3X4DCyUmmAAI4WsAAAAASUVORK5CYII=",
        ["bell"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAC2ElEQVR42u2ZO4sUQRDHf927nqwiwgUqp3B4GHiJoReIGPhAMBRRfCCInH4Av4Cmnmhg5BcwulxUDAzMFM5EBNHz8BUYiYGyu1Mm1dCMu3vdM91zrmxBMbM7PV317+p6TLUREcaZLGNOEwAbTe2McxtlAFEeGwBO8aL0eywAGG+19+j104Bn/5wPWGUBWsAt4JnyTe+ZTSpXRFJw27ufEpEr8jdd1meD3qnMJkEis7rXZ4ELwFVgr/4n3taxwAfgAfAQ+Oi9uyEWMN79JRFZlXBaFZHzQ+aK4jrKO6FLnmJdESlGKF7oGHe/NGC+RgBYvd5XZfrKoeSPv1uaMzsAJ2jRU6aQeCo8EItVQcQ6cUudbg54DuyqGY6dA38BDqtjmxjHthWT1DlgRgXZmhFMNOGd9fJElkRmgB6wBTiaMAG6LXAM6KgMmwOAGzsHLHhbqi65ORY0f2QvJXaqFXqJijRn2W3Ajtjiz1Yw9XTGEny6CQtszgigU1qsLABk8kn5HwOQJgCYjAA25QZgNIymBuLmmi2VGMkzsQAnM32OApyK/eS0EeP6wBktIySDBQQ4CFyMqbFCqtGWKn8AeFwlW0Y68De18mtPdmUArlqcAZ4C+xNUoOuV1xZ4o8Xd1/XKaxuwKgJcV+V7mUOvVRnzwLWQjl7IFpoC3noRImcY9bfSewXSrevEAvxuuIQQ4FeITBtY6q545pXM3FVZKyEle4gTF2rKJ8DuhiywBpzQrTuy+RXiAy5GzwOngSPA9todtcGL9UMXahl4F9IMDu1K+KtgR5jVBHxm9kcoJSU5RYpEVs4JuZ3ZxLRWTKJTSpcxDwG3NWr5NY1r9E4BN4AXIVmWBg843Gq9An4Cx4eMewS8jG1eNXE+4HeYt4rIPRH57LUR10Tkjoh06najc5wPDKN9Xpfhu2bW9A6TAcAwJ8wSBNoZaxlbOmYtGKNj1ibC7aStMgGQgv4ArKRkQ8pVTicAAAAASUVORK5CYII=",
        ["bolt"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADaUlEQVR42u2ZO4gUQRCGv+6dO4XzDnxFeiqi+ARTUdHQTBBNFETF4HwEYiCYqIiICKIIgoKgiXccmImmCnKKmfiIBBGfqIhP8Lk7bVIFzTi7O7PbczsL19DMzu5sd/1V1X//XWOcc3Rzs3R5mwDQ6RZ1wFlOetcAMNLjxL3rhhRSQ2NgFjDfi4ApOwD1dAQcBW4Bd4BzQL/3e3vNOVdUr8j1iPu/7ZTfTLvzFLUGKkAN2Aock89GrhZYXmYajcTQdcAFyX8jc1kB96GsACxQBZYB14CBFAoFeBRqfht40cbAdGAYmCn3NjFfDLwvWwSUUSYBl4EVKcbr/TvgSyIiHQVgPM8eBzZIGiUpUo19AXwKBSAKFMUacAA4KJ/TxvUBfC1LCildbgZOi5H1xlQp8Uqe6+l0BCJJlbXAFS+NbB3vV+TzG/lvPQCxB7YwAEqXg8BFYIpEotIkWr+BB/LfagYNVQgAHXwAuAosyWC8Lug/ErHZ8nyceOYXcB94nRlETu1hPP0yLLqm6sK12Dn31Dm3JqGn6nab0/OReOWk6Jy/TTxf1291egwsBPbLXHEzxZoXwF9gD3BIBu9p0XgaMFUNmJGVpaIcizYG1gNn2zyQmCbgKsAN4KfHdG2tASvXpc65l5KrNRe+6VoaSVlvba+BXtH1g5JGoVWsstgYMJQx3TKlkCrMPmCehNPJhI10USvGPxFi+J5nH7AZ5cJn4LYA7pXv0npe42Nv/CGRGVEeiRFlpDuAU3JdCUxOmUQjtUhAZmEjZbbtwD0BU83FCC0UdwdSKE4nXgWMirRoxlSaOnvl6FlpkJpBpITm97cGz/SL8c08r5L7hGd8TMFy2nnVBet1PYlZKVwhaWEajBMBI1Iv0j3GjZecTtY2jaRPDMzJyDh3gd2eQ1ynz8Q1icLcBrutMs4zYJvQpW33UBPqTAwwTTa6NAAqyj4Cm4DnnlgrTVllqmx2aePqAWgH8NC7pyxVCaQe1Oflta6Xqny3D7gZyvMhAWgOL0jcq76PgDPApVa5vmgA6s3Fic1LGWcUOOxxvSvbKyafBrUCrVw/BuySw7wJbXzoNXBdDiG9YvxjYAvwQ7xfyAtpE+hFt3p3NbBRqg/ngbdFeT40gHq1HBuScYreB/yyohkP40NHgIk39RMAurD9Aw+Bw5bEGfkAAAAAAElFTkSuQmCC",
        ["camera"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADm0lEQVR42u2ZS4wOWRTHf7fqa19YNBsRz6BHPMNGPIKwJSEZyczSykbCGhlpEcIKG6+FjQ0SNrOY2UwiQhB6VhaMGYIFIUG8RrSvu47Nv5KbyveoW9XVTXw3uelbXXXvPf9z/ueec8/nzIzvuUV8560LoAugC+AHB+DUx2o+tZLgE+85Dpw/DFiLtSoH4LThFGA7sELjkPYCGADOAi+1ZnhUNbOQ7sws1ni6md2y8u2mmU3TmrH2yC2Ty5lKOFlr2DP1H8AmoFHCkkNAj9baLAtEouNQLovkQBllnnvNbL+098XMkhLaT7SGmVm/1s5avJQFUueaCOwC5gFzxPlxnnXKtFSAQeAO8AR4AJwA3nd08A58x8yWmdkdG/1228yWdLJEKwukqGcAV4E+4Iu0Ham7EY5Jpj1TbfcAD4H1wPNWlohaOCzABOC4hG+IMj1yMFdBUHVau0e9AfwEHAXGt6JrMwvEOm1WATeEulZSm0WtNqR5qxQzUtnaWiBF1Fcw1UiaaDP2gl+RiD83I1vbSJx+NL3gKRMBn6WxvwVgKbASqGt9F0ArA2aGAMBzolDaOOAScAh4CrzTu15gNrAP+KUAiHqV6bTP9x3Ar8BdT3h0nt/Vu53eHAugZaX3gQg4D5zx1nQKfIs9bUfASeBC4N6uSgBOMeI3j7OLgevAFeAvjRd51OnXMenG+kKTUuA+8Mx7PgCsUSCcqnG/N+cJ8G8rxxxNACk3r3uCjANW692wl8Gu8/KnRHPIebRaFTcyn5t1jz6JErMkI8BgJrDVAo5pV+WdGGC5J1wD+F0C+v2y3qVaXzkS2WxthE6hRTrnn0qgg3Lstfo7AByRwkyRdeG3ACBND+rAMWCr/vcG2A1Mkg988Cxu+ramuVFVTmyB4f5nYI9HpTrwFvjoRdIE2AtsCYzGVgSAC/QDE03OiSKDGQfu07vDnkCurKLbUehToBVSDW8DNiguPFAuP0sxYWYB2hjwfwiAlBL/FajVROL8LPXVTYpZcQE/u5dZP9eN7B/gdYGqWewFsSQzjgODZAS80tWyqS9ELUp+MfAIOK1vGgUOh9i7icUFaJPmSqeAx96p1fFK6V/qJwN/KlANjUQxNqfwJoEHgI1tmZCjrLLAzC6OQVnlgpnNL1pWyTo0Km8sVI7fW7Sa3IF275Wl3geuNZGBvBRqV0ZnlH+/aLt3SHE38rLNqoV2ea+crvtDdxdAF0AXQBdAmfYVxZSR9XFmxVsAAAAASUVORK5CYII=",
        ["check"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAACeElEQVR42u2ZvW7UQBSFj+0lBR0gim0QFRFUJIJASBSoeAAaSkRNScETIZGCmgdAogMJgRBIgZAlrDbhR7TA2h8Fd8TI8nrttVfriBlp5N3xaOZ8957x+CcCdJRLrCNeAkAACAABIAAEgK6USFJSV1NXABJJSEolZXV0xR2JfCrppKRNScsG4c51GiC2yF+R9ETSU0nPJN2vIl6SBCyq9uy4BXznb/nJv3Lbzsdl48QL9PxY0oakR5JO2P8lbx3csr5Z1yyUmMh1SduS+ia+5wmOJb2ptA4WZJtN4ItZJfVs89uOL4G+9Y3KxqwrILYazSA+seMasG9Cx554BzIALlXxfx2AqGJbGbhM2CAXbV/8R2ClqviqAJEXwZvAXeBMzhJVbLMOHBbYxmXhA7Cay1ZjgMjqcWAbyGyy92aFaZO5c5eBYYlt9r3xjtWxZtXo3/MmzLxJr5ZAuLaLwG6BbRzIJ8/zSd21VbXjQ5t8nIvcoW1EApYKbLMGjEpss2fZmUl8nQw8KEi/+30AXPdEuMW3agIn2WZo6yIP3zpABJwGnpdcPQ68TMiuJLsl/QdNbDPrVagPvCgR9cMycd6AJtnm85S1M5c14GxxFnhVIC71xH0rsc0I2Ghqm1l34qQAws9EViA4D9da5JvcSjiI1xMgsgLbDIFrbYufBcAXcA7YKYh4PvJfgRtt2qYpgA+xDLwr2aRGdufZeuSbAvh2uuBl4pdVJ35rnuKbAvjCVoC3XgZ2JuzQrdeohS80sT1FnZJ0x9oeS9rznr7m90qjpU9Mkb1dmNbWeum1NA6WicT+p9MexruWgfBuNAAEgAAQAAJAAPgvAf4Ap5cGGvzk6CoAAAAASUVORK5CYII=",
        ["chevron-down"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAACG0lEQVR42u2ZT0rDQBTGvyT1KC7EE7hwYaFV6g08hVDcWIpU6qJX8QSCR1CXHkGE2lq70EVt8rl5A88hxiSdLApvYMgk8+bN+818L39IRBLbXGJseTEAAzAAAzAAAzAAAzCA6iWSGqrU9hdvMIYAkgDBJ+KrVjxxjZXKVPCpul5n1SE+HERW1VdccUIC6AF4lNqvKQFt3wfwBOABQFfmKO+LZJkayfGQ5Bd/l4n0tZTdf74SaU88X58kD7w5C2tZgJYc72WiFck1yUzOx9Iflwje2dzI2Ex8reT8zpuzsJaVkEuyNyWBRGl4AGAkGo7/kEAkfRmAMYBLlUOJGjP15gwqoT2SH2rl3DGV9kjsdjwJRHINJK/FNvV8kOSC5G4TEtIOeyRnMuFaBeCCGObIybVHOfbOx0x8lw6+KgBU8vVktXyI1INoKS0Plb0f/EIFn1SJqSqATq5TkkslB39lB2rMVY5s3Jil+CqduJsCaEmckJx7q6mDPCd5USCbufgocwcLCuDvxHtBThRp/riObEIBaIiuyonUezhpkFRpvltXNiEB9Na3SU4LdsJdm4ptbdmEBtAS6OTcYn3ZdDaVTRMAvpzcw+5bKiVP2iFk0xSAlsQRyRe1A6/yIhhENrpGDfwfcO87+wDOAKwB3AJ4Vn3hPuUa+sGRF2jw4AGg1dC3tnsrpfclF7xE9ovJAAzAAAzAAAzAAAxge8sPU0sSZboFL7oAAAAASUVORK5CYII=",
        ["chevron-right"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAB5UlEQVR42u2Zv0oEMRCHv+ydllY+hGAngpZ2KmqloK1P4ANoI6iFgtj4DIKtlS9gLT6DheB/ERW925/NLIZDVjBZbxcTCMnt3eXm2/xmZzLnJNHkltHwlgASQAJIAAkgqLUjruWAls27wJ9ESBcpErtvDHZ/AZFFNH4SOAGOgTG71qp8CySF9MzGKUlP+mrXkmbsvXbgb5T2kC87A3CSzszwd0kfHsR0D2j0HiIhX9+DQG6SbNt82OQ0ba/bdfSBQv+H3lqyeRcYAo6AeaBTCUSEbXQ27pt0cuuS1LHxVtJsFXKKBdCy8aDHcHkwj5LmYjt2rDvhvJ3Y8yB6d+I+NkTMJ4IPsVsipxtJCz3yqwWALycfwt+JYnyWtGKfa9UJwI8PSNr5xie6Nr5IWgp17KoipA+xVSKna0njIRBVpdOyPgBsAJsWM/BypK4Fu1W7ntf5PFCWlb72O5D9JKHtEgldSRoJkVC/nXixbk78m8dolgLZf08lGp/MFXf+oInpdOGwayWyuZM0X9X5OKSs4qznwAUw6kXZ4nj5CCwDp3Ya69TxSAlwaWvlZmQG3ABLZnxWhfExyyrjkh76UVaJUZkrDvYTwDrwBuwA517SlkqLVRd31fTibvp/IAEkgASQABJAX9onpPfdCugXFdsAAAAASUVORK5CYII=",
        ["clock"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAD10lEQVR42u2az6sWZRTHPzOvyL2iaRnmLopQgpsZqBBeQW2ZIa76C9q0yJVUIi4SCf+FaBMkItKmFqkpROVCJGwRQbYKhEivQvjrXu+d+bY5DxyGd2aeZ2Ze9cI98DDvzJx5zjnPc34/byaJ5Qw5yxxWBHjasGoCc2aVawDZeGYFyIERUABlDbNVnP6rNYAXym21C/dsClgLPGeC3APuA/MOZ2Tvyqe1A7kRDwxsBWaBncDLwCbgJXv3L3AL+Bu4BvwM3BgzVzpI6jJG7vd+ST9Iuql4uCnpgqR9NXNGjy7M53Z9Q9I3kgrHWCHpsaQlG4WNcP94DP45STNdhUhBzmwg6ZCkuQojhaQyYvVLhx/gtqSDY+gMKkBY+U8lLRjhJfWHMMe8pCMVWoMJECY8Vln1NigS8AIcTREixWAP2SotRTKVCsFW5o1WlE20xYGRubdXgF+BDXbflILI4sIicNmu7wBr3Ls6CHPPAbvM7dLoYiNV6KtInS9tPJL0vjPG9+yZIgw90PjSGXUnFcqdny8j1SYQv17R4dyexRp+aXizbfaQtyRkAMftPiXnWLRtH7kou5gSX+3bz2p4ak2nMyP6JrCtaYIIRvrANmDGeEkSYGTXPcDzlqg9ydohN5objQfPU6sAGbBkH+xp9QKTg0Bz1vGUxQog4AVgy4CVW5GoUoHma6YFSi0pp4B1PfS/anzr3eKkCLLOeCF2B7wA6wdgPDD7EfC71SBBJWIFn+pS1Ke6PsZUW5m7XgLeBk4B/5kgZV/VaxLgAXAn0R3mhvsqsNeIZzZyKys/Ad41gWJsa854GctH3uC7HwB3O6rNBuAM8IGrezNX1F8BDgJf2/uiwQvdMcGTdiC3QvxGBzca1GYz8AXwLfBWpVsxBTwETruIrZqF/Mtwo+OAHPLVjm40cwX/AVvxk8CL9mzB8La7NktdJny1op5R2WhInmas3FOPGsB/94dlqdOSDki6WzN3uP9H0pamhK6uHsjcKv5k0bCs28bInKhwbZxHwHSL5xkBPwL7mtoueUQS9rkzwD4xwbvN6RbvFmid7NPcDcS+B867HRmymZzV0M2A78zVNjqRtpIybN1OU6XVTr0mASHNWAB2A7+5zLRTez2sxjXgsPPpk8hOSzc+BK47e+jVWsycBziR2Fbp4qmOu45ENnRnDkkfL8fG1rjW4u0BW4u3LC5MtLU4LsidG6C5e1bS60+iudvUXr/Ysb2+t297vc8JTTU6brUaekfEAccvwJ9DHHAs+yOmIQRIOcB7Jg/5Uo5ZGfqoddWE0gEmcSa88leDFQEmAP8Dq97b8yFAc8MAAAAASUVORK5CYII=",
        ["close"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAACfklEQVR42u2ZO4sUQRDH/7NzF2hyPgJNNDIRH4H6XQRBMPZUDnfPQF0VH9/AzI9ifJjrgRjIBYKYCGKwKrczPwOrsWhmd28eu+tiFwxTTHdX17+q+lE1GaBVpp5WnBKABCABSAASgP8bwFqLsZkZAEllCwNmbWT0WkyMpMImzhvKKFvKaOSBzCY8IumspG+S3tt3GbBZ42UyzkvakPRR0hfnjYMTUOfp2fscsMMf+g70XXs2ZXzmZDwEfpiMd8Bl+57X0amu8hlwzCn/i7/0fAYIr/wLG1MCP43fAY5G/ToFECxzxSbcNwUKYByBWItAZPZN1gcbU5iMMTACLkSe7twDAk4Dn50SwZKl8Y8qlAj844r+QcYn4NQ8AXgvXHfWK5xSgR+6/mHM0NoKp3zh3jfMU3NbA7E1N50lyykgJilfuv6bdS3fBoCf6JaFQBlZMyh51x4m9BkDN5sq3wZABqwbv1UR156f1rZlMtZnbL+dA5DbbWTnQKz0JAp9+pEMLQOAd/32DGt7ftAmbLoG4MPpXoWlY77fNmz8s4zrdN6ptCWF0Pa/EkJhAQ5qLuJy2YvYx/1gFbfR4Prb7oBqcpAVyzjI8jleJfJ5AwgTXHPKVCn/4ICXudJdKa4uIqERcAL44HKCOK6HU67TTyr6BxlvgeOLyAcuWha1XxH/T2smNGOTMwa+AmfmDSCklG8qUspnLgQmpZR5lFJ6euV2o2xeayBY5hLw2iYeAfdrJPWh/Q6wa5nYS2CjyW6UNfjFFEofh60sMpK0W6Os4mWclHRI0l7j6lrDf2S5FaTiIlVTGXXAdwKgy9JiUJxFeiBVpxOABCABSAASgASgC/oN8QQCfvtE0WAAAAAASUVORK5CYII=",
        ["compass"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAEg0lEQVR42u2a34tVVRTHP+fcO2GiKRKZPhQMmEjWS/6A0Boteigr5iF6iyL0vYcIIxPs2X/A6jlSfCl/ZVhaU0g/IASDJIRCikZHiRpnmrnnfH1ZGzabc87d555z04HZsDn3nrv32t+19l4/900ksZBbygJviwzc7tYdAs0keLom63csAynQATIgLwEbjmkurRasUGrSzrx3S4BlwD3GyD/Av8CsN6Zjv+W3awdSW9wBWA9sAzYDDwL3Aavtt7+ASeA34Hvga+BSAa36TdIgveN93inpc0lXFN+uSPpM0o4SmtF9EPCpPR+RdFRS5gHLJM1J6lnPrLvvcwXjj0jaOCgTdQYn1pE0LulaACSTlEdIP/fGu3ZV0osF67TKgJP8Xkn/2cI9NW+OxqykN4O1WmPAEXwnkHpbzaf1dh0m6ijsuEmp1zJ4n4merTEeqxP9/ICz1aPAD8AKM3dNQhBnejsF3trRvg5sMrMb+phasZDzmPsNfNYAvICeze8WgHd4MmAVsC/wM7U9sXMuY8AXBiCtCVgFgvrDnNmYCUUVcdOTwESlo6swmU6Jzta0OLmk+UBPepK+kfSapFFJXUnPSZrx5hQp9RlPoZM6SuzAPyppqobVCX3BJUkfSHqsQCGXSPqqRDiZ5x8errJK3QrlzYEn7Dxm9q7fkUntnB8DTtjzz4JotAesBdaVHCGnC/cC24GLHqa+SpzYAh2bTESgldu8w8BW4CXg/QB8YuMyA/0UcH+FVXNrbvMwJTHRqFtoFfBQhLVykv8EeNl7vwzYYLQuWiideMy+XiL9ULjrgJXAjaKxVcBcTE/FIj7D++z7iM07CHxn/uMgsNSjs8V2KomwbMsNC4MwsDLi6Ag4C1wwevPm+PZ4fmS3vXPHYndEMuPArgDuHsSR5QYmJgf+MJCmD07Bb2uAnX12NXSmGoSBaWDKA0GJ2//ddkAe2MvAITMEHft82ebtsowt1qtfs3S0EEe3RCkdA9f7SCYFjpq16XqWYhp4w3ZGwM/AjB3LFzxz2+94pibE6bo7kFoi/muJGZUp6wxwPJCM24VZU+Af7XNqefPTNibGr2AYbpaNT0smusHnS2IgR/wnS9DTIGJ0NEaC6sNe2wVF6IBzXOc9rIrdAQfmW9vC0Au6eUeAOQMjb+ERozFvz1HgI/MTMUGhOz6ThoHSkDoimDtn8U0Yr/wtaY2Xw6ZBvLNa0vOW+N+smcX1bM0v+2VnMWnks0HE6J4TJfM2Szog6UJF2hgT0UrSM00Y8PvJAhA3rLSCpOWSXpF02oteNWD66cZ/GoOtX0rpEoktwDngrqB4OwWcsqDvAW/evBd51s3aMKv1uBmJ6qpdjYrEnqBglZdIL2uY1M9JetXTxcZVCV+h3yvY6tiCVmxZ5V2vIpG0XZlD0lsLsbBVVFq82mJpcVLSrmGXFkOd2GiF2abF3Y8lbfg/irtV5fXTA5bXx5qW15vc0ITmbb2Z000RFxwTwC9tXHAs+CumNhioc4F3R17y1blmpe2r1mHcEw8F6OJfDRYZGFK7Bf/A9W1Yt0CSAAAAAElFTkSuQmCC",
        ["copy"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADAklEQVR42u2ZPWgVQRDHf3vvEmMkFiIaNSASsbCIFka0UBttU6VR0EJr7bUQQbCwsBFsrAQrURstBBEtJGA60SIBwQ/8NhIQFTW5GwvnYHjEl937ehFvYVneu/d29z/zn//uzDkR4V9uEf94awA0AP53AHFB8E57aBMg1bF2AJEunpZgQFcURJxjwWzjB4G9wDCwXDfi4413wFPgGjBVGISI+Han4xoRuS7F2ycROaLztsz8Qd0FnMQO6AXuA7sNj/Pw3wEt/TwO3DDUrMQDLR3PqfXmS/BAIiKpiLwRkaE2L3v32NPyCTCg1rJWmgKuADNqUfGIn1HgMLBMv18PjAGX8sRD7Kk6CTAE9OvnjD7HgIlAp18GNgL7dd4I2GxAVqZCA6o22UJzwCvDZfFcLwHe6sazg3RDHQD+FpBJB9dHbZvKfnNPPfgT6AMe5pXTGCq7oix02CU6XtXOAs+D1KgqACmwAtgH7AAG26xrPSPAS/XCRKiUlg3A6ZyjwAVgZwCvU+AmcAp45kunuALabFOO9xkLLyavTv8/DozoFeWDD52iEi0vqkindfOJeRZ16JZKcyqpx833rk4AI8CegItd+xwZqDFgtVrf1UGhbJFVQE/OHMHO028oWGtGFpc0Z485IGsFkJSRZXUzJ3bQJPUNgDzS57pBn1AZXehylpZYoajMA5mqvAC+mI33Akc1oxpU3ZalCCDV380A022gzgJ3gVuanX311e9uxcAZAyirrG3VK/MWYL7uWIgC+A8wCZw3wTsP/AB+Ad+7oWpRoOI44CRwAnitR36fxsNKBZSWdKKnZauQDdCLwG2tLmzSzU9qnMyaDMzlyOQywfjsUyyIC2j/c+0PzLOWVirWFajaRcAT4JvOl3TcTIGXfJHJA8TUjw4Ad0z9aLGMzN6hIuCj5tLTZs5Sirs+PdLxkIi8z1FufCwiu0LKjK6C16yZ24f5U4LfDqztEBOitHukpZZZH+qUQaGqXlwsibqQtF30fBUouGTvmjf1DYAGQAOgq+03G3SXw8tiX0EAAAAASUVORK5CYII=",
        ["cpu"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAEPElEQVR42u2ZW2tdRRTHf7PPPs2FNj7UhKhPWltbwVaRKIKIF3ypqPRdEUWhilARX/wWIihKffMLKPqqIigUaa1FwTaKb0YSEaRRUpNz9vLlP7oY9u1cckI0A4vNOXv2rDWzrv81wczYzSNjl4+9Dez0yMd8CCaqG0EURzEK8zCiE4cWAm/rGqNqwIAbgQeADeBTYL1CqPjfHPAQMAt8DqyMJoHZMJTpuWBml+zf8Y6ZTbn36TfTZnbWzf/azObNLFR800jZCGoHOAwcB64BPeBRYEHvukBH1NV/C8AjmnsNuAu4VZoJkzShIMGiE2Zaqy9TKhLn7Ou5IeFzCV24tSa2gSAhADaTKDQL3Af8orULF6l68pfZJIJtug0O7NCDRqGOmC0CrwBPAEcd8wK4qjmhxOE7cuLMCXoZ+BB4A1jVu2I7nDjoedjMLtr4x3kzuyXh1UhNGsiSk5wDPgNOJOZBSTIr00Ao+b9w2rkAPAz8mXxXDFNKRJPoO3reCZ9VfB/cxj1lFY6aSfgCuBt4LuFZ1Dl43pCkFoAjzi6fqTmNYgAHDBWbL4BngfOO5xXg10F8ICaUY2b2je38uGhmRxPZ/qG84uQBHpO5bLg4nSfqjHa9DrwPfOvyAzWaOg48Beyv4N/Tsw/cCZxUtLI2JhRj8ap+zzSYWQDeAl4fMJ/8Abzm/Mnz7yZzV6vyRF4j1Ec61ZOuNDhQUgpnsllcNg41G+7ohM8la/g568CWfn8sCm01EDfwu5z2NjE5AZwFrisJk1niyNZgQpSYWlzzKvACcEnrXnHvrG0U8h9cdqbUmwDI6gHLokbMkLWw767mzQxbcA1Ra82IZ7epPspbAJaipLrc7lG4BGb/665EcCVDNmG5spryo5UJRfVtOTAyiTaelYCiSlNqqoU6go2mmihnMq2eI4KcAfjBAR7aZmKAm4A3gftdRDiQzElje9aAb80Vaf0KvnPAe9J8AXwBvCyUR6qJrIbR48ApYB44qIVDhQ8tuRieRi5P5nLJvRUyBPE6KN6nVJeVHkydScw628/d/FByai9JO22LuTuAp2sAUdzkluTYX3b6VZg4qviYGlWLOxwpV9QIWy7Dy02Q8hBwg/v9rgPx2ZgBTRTse+C0izwrwE/DgPoyYP2qQEZ/G4BLXPNMS1mGAvVTAvX3uLJ5nKD+nDp3m06btaB+mLbKIfU0xz0umNnN426rVDn4InAGeHJMja0P1NhaG7SxNcz9gE/rS8BXUvk+4GfgxYbW4ttKkltKjksO0Q3cWsyHrFVic3ZfwnBDdlzVBpnXHL/WPtc06E2qOx07BpY0wAIwnTSrogb6ehdc06rr1uowwUs+c4XWsgTr6MZlzWXRKGisaNeALzV3GvgO+HGUa6ZR7sgi09uBB4G/5Iy/NVwxXS/nnwI+EWjfkQ38Zy75dvU1695N/d4GdvsG/gZShIM/soLUOAAAAABJRU5ErkJggg==",
        ["crown"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADTElEQVR42u2ZPWsVQRSG3929SREUAxI/iGJhoxARsTGWYimoP0KsLLQRsbMypBPEwsIfEKystEgnSgQ/QGI+SKFB1EBiEKLmJncfm7M4rruzuzF7rxfugWXn7p2Z877nnJk5ZzcA1M0SqsulR6BHoEegy6XRRuPE3UQgzAAc1kGiLgKxpN2STtvvp5JWatEEFF2BXWX6hnYfAV7wW6bsmdtnW/QGnlQiMLe3Um1ff0kakPRc0oikpj3rl/RG0qik9RKhFFkfUu1KuxAGeIfTjgriHkm3DPymAe+39nH7Ly6YJzJdmO5WHvi8EEpc1wfcBCaBB8BoRqgkV8PuZ4HvwCYQOyEU27M14ExqTNaco6ZzErhhWDJDKo+AgHH+lBXgagboEIiAvcC09d3kb0meTVvf0AHtkrkGfE2NHUth8xIQMAhsmNINoOlM9hAYdhRH1r7nAZ8mcdfGRA74AzZ3Ik0HQxPYmYU1z/r7UqCTMGhZexY454y7aM9bFEsSWhec8eeBeWeOODWmCQxleSHPA/3AQkph2orrwG3gMrCa09dHYMXGjjvG2szpu2CYVDaEBEx4rFrG0lXFp2ciD2fo2c9fO9tp3paJp0/hGercydnSkz4vU9i850CYGoTn4AryJi4hQcY8eQRe5eH1HWSLkn5avtSJyh/T/cOwlK4HkmP+i6SZfwiR7SAgw7CUl5KHHvcuS5qtM5cvkdHKMCznhVnocV38nxCYs3ZmKBeVlPM2qK8DBPpM99xWamLXfSvmvrjN1g9MtzcKwoIJZp0F1AlZMg8EVQkkhcQ328Jo806U6HtvGKKtFjSS9MgsQJvBB6bbu40XlZRJVTQl6ahTHQU1gg/M4m+tBF3zkihRWAs4ATyhffIYOFbmJUBQ4fvAgHnhiKQhp9jfLstHtmhnJL2zFKI4oSpJIOzAYVZKZxUPJGtiWNLBmkAvSvpYZdNoVLTGdUmXJA3WsJCRtCrpvqSx7fRAMtEhSc8k7a85dD5JOiXpQxkSjQqFxx7nJVVcw6v5ZM5Q0q6yhVKjQlY4I+mzvbStO31YKJsFl13EyaI6KemKpMM1gV+QdMfK2VILOej278SNLRTiUc2YWlXyrqD3pb5HoEegR6Cj8gs3C+nRHu/PagAAAABJRU5ErkJggg==",
        ["discord"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAEi0lEQVR42u2ZS4gdRRSGv+57J/PwNSIyi5BEohCRxBCREUMC42MRZ6GCoNkYSdaCuhHMwo0bA4ISs1cRF+LCjYIxIjG6UIgvUEyIjgSRGEEZDEFm7r39u/AUHMqu7r6PMQzcA8Xt6TrPqnP+Ol2TSWI9U846p3EA4wDGAaxzao9AR2YDoOhz4WTjigTQMkc6zomsgUNZFOiE/d0baPUGOMjyaLUzYKu9P+fms0hOTu4W+12q0DvyAOLVvQfYC2wH9gCXgbuAP2v03Ah8DkwBnwHfAZ8CJytsjWwHpoD9wBPAncDVbq4AXgRO2ApfD8zZ3G/AMvAjsA94NtqhS8Bp4HXgbWBllDuQm3NzwHFgp5vrmCN5lAIpdCsivsJWesLxfA08AFx0toeC0YAyz5nzPRvBcDvSEyOMR5qYr2065PTuAg7bfDbsDoQVmLcc3dBU8YAks7dq9fWloV1v0B0I23cYmI4wfy0o6J+2OqEOXqt2IKz+3YYWa+182U7MA19VoVJesxrYSuTDnpgDBNACnnKHZl8pFPJup+Xilfpsuw/YAnRTvuY1q/8IcIMFUwWNKnmuSo34ucyvHrAReKhqF/LEuy5wLXBvgyL3qNQEln2rUYXz4f2CQW23rAarmrmbgDtcPqac+Rl4DfgdeBBYNOO+6MNZkAPvA+9ZS3HI7KQaTVmbshn4qbQWJcUjt98D+pc6+i8V9nta0sZI/qWIxz+/EPFulvSNzfVK7ATb+4y/FftbFkAYRysUh/eLxjthynNJk5J+dY4H58/afG68Eyb7WEnAgbr2/nnjzWI/84rU2F6Ty6vAJ+6boGepswKcKvlgOeUKt+eQ5aTJZBUH266oJa9FoTawo0FhTiXQq4xmzIGsD5kwtzVVr3lC4DpDoSqatNa4sOdJc/Aqw28ihFqwgGU91QaTXTTZqgC2JAEnyqmQYzsSxRsX5bdWiEF+RtKxipx+2Wok8N8s6fuoVspoRdJcWR2kYHS6wdYKuN1y+C3L6T3A/SW5GlLnaWAb8IXtwOPApkRqlflU28wFx3Zb0bVqTlWVpGHTDxr/rq5R7NhinYkbu9QO9BreLmArX7jjvlVzCnv+3PizBs1dp59eaNmdhErcLpw3w21XlJmD08LJFw4+c8ffNpnzCZgM8m3g7yYBBAW/AGfd1najXO4BR61fP+JuInJ3X5Q7+Tyaw2SO2E3GMZdKcjsb5M85G7WtRKjyWUmvSrrkjvWeQ5jLkt6RtFvSNZIOSTpuyLQk6Q87Sbv2vGRtwweSDprMXknvmq7CnfABAf8yH2ZTJ3GqjfCMC5JOlMBo157fiGQnDFrnJT1sY17SJkntiPfNqGXw9KHZJuV8XS+UueZpRtJ+SR9LWnVGLkjaFvVD1AzfB90q6aLTtyrpI0mPms3An6X00dCg71Rvs0bvjKQnow42BB4atraN0OhlJV3vM5J+kPSK6c4StktH05u5rORSdtbQKhvik9O3LssRuDS6uR7kcjdzn3yjpFaDT9KRBND3Bexa6sqHvPoY5TXK+H9k4wDGAYwDGAfw/9M/kPhh8GUV45gAAAAASUVORK5CYII=",
        ["docs"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADL0lEQVR42u2Zy2oUQRSGv+puhQjxAopGQ4yXjboQt+pCURF040pQUASfwF3AhXkBHyEICi4VF4JkwIULfQB3XtCoG1FikBAlma7j5jQUTaararp7xsAUND1T3XXq/Odep42IsJFHwgYfIwAjADVH1uc6UwIvgI0UnCnNWaUTx0hkFEr06rYoUBsjjFAApiSd7cBhINVnK8DbAAkWdI4qja7O5cAHYKliz74BuIRuADeBSWCXo5V3wOkAzWT6znPgJLDmSP0H8A14CDwKBiEiVZfR+x4ReSa9x3sR2eShhYhken8t1eOp7unysO4V4sQp8Bg46ziaKWloLdLWu0onV/riBAMDXAG2ARd8/pB4GBdgRpnP9f3UcWazTkQK9SlTWu/SznXPGeUhjQVQONZm4HpkiGxqWN07U15MDIBi/oCqMulFoKVRaGUcmK7i1af6CQWAB4C0AKAI1/vqlBJpoORNRMaNTZzZMGqhpFQetFZzJQ06XOpIzAJjwC1gZ+l57J4yCABjwF9ltAsc12z7AJgHTmkkWdV3zKA0EFrb7Aduq8PdAV46ie8E0AHuAlPAVeBIY6bVI0Wnej8nIsua3q0n/eci8rH0372LiHwSkT8B9Ipny8qDy1N0KRGjzYOOiSTOfHFemC6VDEM70PQyt15mYdSJrVM+8L8BCGEsGZ2JGwYgNcuIuutrm1BhMnmf69Nh+UAhtRXgPvAiouQ2jrNf0ryxpcJ/pC0ACfAEuFdDgG+AQ8A1FUAyaB9YDCi1fea32Gel24gPnNdDz5IT50MFl2u9f2YYPlBo7hjwCljQ46dESH9Va6hJjzVImxoQZWCyJg3Tr5lnAe0P65GkrRHLfR0N62vZZB61LaiTjVdIqo1sXuy1CHyuMqWkAnkCfFEitTNmnxn6J/BVebGx9lWYx1zTFWREYTjnO8H5mrvFwnkNmfk6bcWmJO7+TnXPi94Gb2Bzd6+IdGRwoyMiEyHN3Zj2egLMApeBHcBW57RV11ws8Bv4pc2AWcd0pI0PHFPA7oYBfNeg0fgHjnL5a1uMSMYpM1r5RlZujbcROqXtWmjQOWF0Jh4BGAGoGP8AuQO8Ab1hb6kAAAAASUVORK5CYII=",
        ["download"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADxUlEQVR42u2aT4hNcRTHP/f33huM/zaUUTYUdpQFipBsbKwUFuNPrCgLpcj/jZJiJGmGpWLBSrIgOyV20mwUG5kIMwzm3Xtszq+O23v33Xvf72Hqnfp177tz7vmd8zv/vr/fnUhEmMzkmOTUNaBrQJtULfleZEYIEjM6akAEVIAYSAIvZqT6xEUMiXKW0cislKflwMwyq9ZA9ijwqsV8bXnAC1oNHAGWAAuAaYEMGAfeA8PAReB5/uATyRqRiFREpEdEjovIuHSevovIMZ2zojo01TGPAYjIeTNBXUcsIkmgERu5ns6ldGg4snLAaaJuAB6pq13ByiOpmM77TqLXTcBTo0uhPuD/dlhzpWjZTJrc5y3RVeBQKz1dhpAY6NWELVOjnVHGlewLS4GpqktUxACnAlZotSmihHf/bWAlsAq4U9AT3vgFWq6l2fytlJqtK1AkbBzwATgDvAReAKf1mSsYTtOBue30gbI1/hvwVbs2wBd9VhZiBMdCeTt3HFBWRw1ITGi4nLwuBBquBoTlLkfYSWivuwAwGOAGsBm4b0pwms+XwnvKO5gzz6QMFqrodZOIjGlrT1KYxbf9wRT0uCUiIyKy0Dzv02c3U/MMpWRJaq4x1cHq9MdwJa23zx/r1SPTfcD5VKhUgLPAfsML8KTgXB3xwAMR6VV+Z2T0mPuaufc800XkYQ4PbGzHA1lU0WqyFRgAaqa6RMAvwzthunmivNeALfq7UraMugBFIAH6gevAFHV51EQRUZ7rwG5j8D89lYiAuhoxYIxyDQx1ytOv70T/w7GKh751TeCr+lsMGhWgR1d+n/JW/xcDMGixDhwArhjFvSEDwF7lcQH20sE6caxJaCH3QUWyh/T5ZWBHgznjFglMp8GcqAI/gTGzsgJsA9arAbOAjyakEmCGJvQ/A3M+NO4CQ8CnBjDYy6832JLO03zYnlG52vZA1GLj8h44CrwpuQjDwFpgfkZJbasPjGp4NKMfOorue32z8+9nyR8t4wHvttfAiG7rbMf0dX0hsFPRaK3gnncC2KUy0qvvf4+oDk1DqZoRIhXdCn7M6Kw1BWl7Sp48LDY9o5H8EbM1jYvmgBd6CViTSlwbm1OBZQG3jWKul1omcs6jxYspFBqbo8VYRCZKDisjTqHSC3mOFvMYUFVofEpEfv2Fw91xPUiu5Tnczft9wNM64CTQB8wx6LPd8PkJfAbeASeAZ53+wDEHWKRHjyEM+A681aJR6ANHUQ/4eh/ivCdrkxT8E1MzQ0JSUsabUfdfDboGdA2Y3PQb6TPOSj6rPxEAAAAASUVORK5CYII=",
        ["drop"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAD0klEQVR42u2az4tcRRDHP++9/WGirAnJohJRWDGBHONeFEXjbzAePCjEkGs0uWUDgZy8qUgE/wIPKqgnDxE8LCjiQdSrkaAoWbKKh/y4RMnuzszXy7dJ08zOTs/rSVzYgua97emurur6VnVVv60ksZmpZpPTlgJbCrSkiTHybpK/u5tJgbqPwDXQ2wwKNBb+UeCI+z4Gfoh+K0eSSrbGz8clXdNNuirpiWRMkVYVPMgCRB4GvgH2AKv+bQr4EzgI/FYSTnXhaHYP8JmF71rwKb/vAT4FZkuuXYJJ5dYD3gUOAJ0kCjXuewR4x2PDvNvuAwHTZ4z3Va1Pa34ueE7ddv1Swr9k4XoaTD23FUnPlVCijRPXgIA54GvgAUNjI1iGMb8DTwOXIgjeMh+oovaehe8Mya8G1oCH7A+08ocRTRfM/qah0VU+hTlH20BpFAhVhs4+n64zUX/W3vl5FZgHLka8xwahynMmgLPA3V6wGhGGAnYBb5tvPW4fCEnaa8ALfq9aniFd4BXgkN+bcSkQjv+dwElgckTo9LPCHeZ5V3TIjcUCcj4zP8puDciIu8BTzmCVI1eOAiFOny6w8/0sAbCQW/wMG4WCqeeBn/pYpZQyHWC/M9ahIlKdWR6+bqZKdqpXsMB6NUe2OgM+E8CTybHfRKG1LYXNeL4PtFopEEefmaRvwbA6lnsADfCDWWD70H6QkTbsl/RXlAp8mIxbjLJNtUgtLknaO2x6UWfszGQSNuNTuQI+8rPT0hJTPheKQShA4wpwPeo/5IV6HrMI/GJFV6zIKLC67rUoFYVCmLwM3IgcbjfwshWYAv4GTgDLwHRkmVz6xwpUJRWoLfyFJIyesSId7/y3wDPAW8DntgQZlhDws9dqhpqXmf8f6VPffhCNm07mnRjBmQ/n1AfDKlD5uVPSsiNGN4oc70uaicZvlzQh6f4Nivw0Ci1L2pGsWayoDwyPe8FOVKhL0neurmajOSeHDK2B1xu51VlORVZFYe5L4FnXtpNJZvor8COwzTXDnRuExMBj0UFhNafIzy0pwwk8B3wF7LUDh5S4zow8QfELwIvAUm5ZmZvDhCuRP4DDwHkLHxchvahpAJ+ehT/vJHEpuqq5ZbcS90k6F2F51dGpm+A++MFa4tRfSLq3za1EiVu5RtIpSUvrOGenT/9FO3jV9sq97fV6fE0+Zyg85gx1dwKrKy6Gvgc+8TVK6y83pb4PxF9epoEHnRJvM6ZvAP8a5yt95nC7FQg72TgsDqIQdotUcdUY/tWgWueuU0ke9b/9yFdcyK0v9VsKjJH+A4Ci+tDWTRcvAAAAAElFTkSuQmCC",
        ["edit"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADCUlEQVR42u2ZTWsUQRCGn5ndEMUg6FH0IuLBexQUPAS8e1AJHoy6CSEGPXj2B/gDPESIiB+/wZtXEfxAQfAQRImKJw8SMbrZmfJgFRTDfsz0zOwmsgVDz27T3e9b/U51dXckIuxki9nhNiYwJlDSmiMeP1InRoAAqZb5OxhBFIodSOlRn27XGYgy4GLgOHAA+Aa8AtpuRrYVgSbQAeaBr8B34A5wBNgLbAAfgVvAE6ABJAN7FZFhPE0tL8s/2xSRtnS3VERuunZRv77rBh6JSKzvcyLSUYBmif62Z8vV3dB28SgJTGjZUnBJhkCvGUiV7MwgEsOQzULG43mso+VrEdmjM9lVSnGNsb0DtIAVF+PjAn0IcBSY1vd4WCtxU8G2gLuBY0XOEbvdf7UTaAJbwAKwqqGw5+D9gqOWG8DnPoteZeuAeczi/IobMMRJ1vYDsNZ3da442izqB5gn2vQy+9B/isiJYUQhizZLLgwmJcH/EpGzda8DfpFazMTwUPCpgj+XB3xZAk0HPumyyhYxa9cWkQvabyMPju0mm/NFwIcQ8LJZrkg2iSZ33vNRXQTM89dcvlJWNh0RuRgCvigBm9brFckmVc/PFpVNCIE4k5hVJZtZ139UFwHzzGkR+V3S8570XKhsQrLRGJgDJjVdCEkPLBX4A1wCHrhto9R1LhTrAAeBMzpQowT4tuZKj4qePoQSsCzyMHCoYE7vEzNrswg8VidIGc/nJWAeOhXYvx1UtYErVcmmCAHRWZgJSI2NfAIsAQ+rkk3ekznb1u0D1oGpgrIx+c0D99TzaVWezzMDkZPPVKBsrjrwSdXgBxGwupl+WzpXlypIO/tcBu7XIZu8BGzQ6cxvX9/RxzbgDeCHbuhXq4w2Rc9G7RA2AvY7WaRO37FzwCbwCXgB3AbeuzVkZPcDptt3wLEus7UGvATeAm+A5+r9bqfQQycgDsAysAs4CTwDnirwdeBLl/6SOiVT5oJjUvOYrE0o4KECL0Ige9kQuUgjowA96ium8S3lmMCYwJjAf0TgL9PZZzTTNk07AAAAAElFTkSuQmCC",
        ["explore"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADuklEQVR42u2ZPYgUSRTHfzUz7p6Lh4pgcMeBimi4gYEaiGaCJqJ44Me5ICgYCBqZKWYXGogaqJEGBuKaLZjcBQqHxyEqBq6IybmIkajr6k733+QVFH0zXVWzs7cuTsGjZ7rrvVev6338X7WTxGIeDRb5GBgwMOB7N6CVMdeZwa7LcwGlXXuRVxplDZeYRl3mwpSw82UfdCXtQBMogDXAb8BmYLkp8W/vI/AIuAE8DXjq5K0ETgFb7P8EcBmYjRhY2Xepjpxd90l6o/h4L+lkhTekhl3XSnrUgX9C0ooa/v9QyuLXS3prCkpJhaR2BypszmdJ2zosohks/pnNLQLesmKECwzuyQCv8Pdg8bHhjbhtvK2KIT9L+tvmtDvwz9r1pqRh46vdiUYkGAFGzd9TAsvPWxv4sQ/KEYuRTUDbYqFTTLaBg8ClftWBHzMygzMaApaaAT5RnAd2WMC2IomlBI4CY6a3MRcDeoWrnq8NDAO7gh1J3cnDsXX+X5W4UXHL1BfQ/BagRAv4BPxjBpQZVfpezAvmy4VCHl/QzgCTZlBRw9u2df0JXKjIyDLAL+J5xvZ7PPQWmA4C0gGvgb3AK3ONTjvhA/w+cMBkuF5dyBtwN5hbGJVdqGnz7gQALfTnp8Bu4EVFXhHwPwD2A1P2X3OFEk7SuaBIxcY1SUMRKLFB0uMuUGJVZW4tpaBRXwO2A6cN1P1QmTML/AtcAcYTweFyi4udxn8LuJgL5lwPpxItU14GhWvaMk0qJO4bnM4xoBH4rWoqaJkprwxiscjNei1YkDa2YemyrAR79ouYLxdKGUsN4CnAO+/MMOajI9thHVS3IH5tHdV4Fz/29/YAJ4CfgCWVOTNWJy4Af0Q6u6yO7HxGGr1aI+96oozCdEY7s5TFb5U0EzQhRRcKG5Rfg1zu8/n+4HmKnBlJm2NGNBKq9JjB4bDSdqJmkEWOVQIW4Lg9KxLklKYzCqdbCR3ZuoyOzPOtNv/2ATlk91wGGBSwMYbDUtDoSIZiFwT+kmAhQwG2z5E10o9+oB8fEDRffN/F4a7rUbbrs4yeC9mHyjFiSvB9scrsX9Anu6eM0w2Zbuba0DwMIEPqscpkANI8AJzsQc7DaCwkFLJfJE1VjgLrjhanJW2qNETYvekMOVOmu7aQpUKJMTvzjI1ZSWc7KPW/zwbHh3Xjs6QjKVAiBY36CrsOOBQ5Xr8JPOkCwvy9UWvYR4FlgYs4Q6N/mZyXKWDOLfbvxAvxiamvn6rc4Ev9wICBAQMDFnR8BWGiBrTR0UefAAAAAElFTkSuQmCC",
        ["eye-off"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAFFklEQVR42u2ZXYhVVRTH/+fe68xYokaWEpaEaUQfIkFFpkGg9BAJPUQhhBQU0YP0ARH0IEEUgdVU2FMwRL1UVIZBWPQlZRE4kPMQgWUTUY2ZRJl3Zu45vx5aGxanc/Y5994ZmoHZsDn3nHvO3uu/18f+r7UTQPO5NTTP2wKABQCzDKAhaUBSa64CSCJRKJFE5H5OayAIu0bSI5K2O+GTOYUAyPcGkADrgG/5t00Dz+beUUVPcl2z0Ys0gPXbJa2T1JbUlLRL0l7zh6xAE4lptOV8BtfDf82Z1GIrYj7H7H6RXTNJ95pT3ydp0oTKcsJmbqwldv3bnmclJpzNpBMn1luSXpR0p6Rpu0/tOiLpHklTtqKppPMl3SbpEknrJS2WNGRjTtoYJyQdkLRf0vf2XX9AIvYbfr9kftABMvMHgJeBIXunCawCPqdemwK+AO4G1ru5mt36QB0nbAIjNnFm19SurwPL7L0GcB5wyAk57XrHer4dB54H1ubm7RuAj0gCPi3RxNsGInxzTokmphxwcmMAjAMPdxnpKgEEle4C2jZp5iYNArwHLHXfrQYOAt8BR0143AL4lub+fw1YXmDKXQMIwt+VWzUKBAB4HzjXrdxy4GrgIuB64DEDUzZW6sb6DLigjiZipiPgcmDCJksjThlW9UMzobB6i4ArgJuBlQbw8YoFCWONWmCIaqLMeRtAy9RJTsVlLZjTJ8DZTosDZtsZ8JCBuqPAHPP+EjSx1MlUC0B48Vpg0jltnRa09KUzgWCKD9h/b9j97tw3ZQvyTMyUYj4wUuJ0VS28/5U5s4BBFwwAHrRnR2xxiuYIUeo0sLkMRJnwS4ATFWquA+KwAzFg1/ttzEEzLXLhtEij++v6QHCWG7oUPOaMYxaJZPYv08Bmi06TkTFwi3hlkUM3SsjVVV0mMEXvNo3bXCrpHUkXGx8akLRH0phxo98dGYyNv7Uoh2lEEp06wod3frNJithmagRvn5G8KQNx0gjfYD+ZXh5AEOCDmpw9THxQ0nOOXpPTRGoaeFfSZQ7EuKQfa2gbY7H/ZayRKPRRRZjz7Q+z7+GIU6aO82x082y0zbJornD/VjcbWQhV24z/TFU4dPhvt333QiT8hmfHgA1uzq3AqVzUC9TilO3mXYXRsPk8VWMvCDSjDdxq3w3XCLHjLrIEzhUod+q0+GgsV4jlAg3gDOBADToRVu008KQlOsNOmDJzOg5scqv7hD1v23UfsNiET3pJaAK/H63YcPJx/BfgVeCnGvvEBHCdA/GKPf8YOKsXMlfkDxcav6fCpLrducM4vwJbbK4VwNNuB2/0k9B49MuAvU7ATgWQtCaYYE4njQGU5eY9A8ivwnZnUsGseuFLmfvWg9hm87RmIqUsSvIFnGl8Ziyy+h0XCjsVGsmDuLEgJ+8bQJE2VgE7rETS7mL1J616sdMVAKYdiD8ti6sstSQ9npElRhE6ji6slLRJ0jVWklxhlblE0l+SJiQdkXRY0qjRiFTSait0bXAly8RKmjskvRmlGn0WVxsVUWLI9pKy/4OdrwG+dsHBa2JLTBP9ntD4emco7jZdEbdtdVH/rOGIYsfuf5B0k2kokL+2aXBnTvOzdsQUCrupCZY6c/DP8mw1M6HHJd0i6RsrKIe66qHoActs1e176MFE1hqF+BnYYyZYWm5M5thBd1jllp0OHe3njOz/PPbKcjbPfDpmzVxAqMqV5+zxKXXz5IWT+gUAfbZ/AK7hDxgzKSvuAAAAAElFTkSuQmCC",
        ["eye"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAD6klEQVR42u2ZTahVVRTHf/vcfC/tQWra4JVCVoRBUFSEFVGTZtFE0giCchDUpGmOpHFZoIOEiIIaKQTSoK9HkhmkNa1HRA1CKqgeWj17z3fPv8natNjvfOzjvbd8cBZs7jn77I/1X197rX2DJNYyFaxx6gH0AHoAPYD/l66Y4NohedflDiBYK4DSWqrt+E3jAhRGPImjCZY13zbY82LDmLr5E9VAYdIe2vsA2A48AjwMbAGmgGn7vgQsA78CHwDHgR8d4wPTSPlfaGDgGN8BPATsA+40pnNoGTgNvAGcAH6oWHvsAIJzxm3A88BeYDYZN6yZ4wXg6SzwDvAK8HPNnHqSlNMK9/ycpO/1L12UVKo7lTY30neSnq7Zs7Z1YX5G0psJ48MGBoeSVqy1jfNAjkhab3uGUQFE5rdK+shJbqVBqm3M1mlrxX07LunqHE00+UAwO9wIvAs8aPY9qLNGZ79/Al8Cp+z9PuBu4KqKsekape3xHrDHQnBnHwiSBpI2SHrfpLLcYs+StGgmMJtIrpB0vaTXJV1I5lRR3OuopCnjJXQxobj5C87e1WI2f0nak+FTj9vYJnPyDv6szRvkAojM3ybpfIYTRiZetnnr3Dq3WCuSbwcztBD3/E3SDmcVrQCiqo4452pjft6iVGR0u6STkpasfSzpOgdsRtI3GSDi3i/VRaU6NV8raSEjvscNDiW+M1cxdi6x5cMZAooAf7dIuIrXoia5useiT8g8pc+6KLLTIpYPb6X17XT9P3XIADZZFFtVw4yroFmfbFg0JICRpidRkcVs8AvgXEY+Euff7vrmgTMJs4X1zbu+OzKFKGDB5q9OvRuc+FCmjcZIMevm3iDpU+fEc+bYcf1t5mPK9LFXuzhxdLSbJJ3LSA+io7+VEUan7PftJFQ2hdEFSTd2CaP+LNjnkrKy5SBblLS3IQmLfU/Yadx2kMXz58muB5kPhwNJr3VIJf6QdEDSdMWa05JetDG5qcRhE2ZtKpFT0EwBx6xcHFZEk6pk7mvgK+Bbe78ZuAu4tUMydwx4rLW4yUing6TNluJWpb6pJsoWTZUNJiOXxG20vYtRC5rgTOCAc65hRl3gC5qcOmBZ0n4XCMI4KrK0qHhA0mcZ2mijVACfSNpVIbixACBRZyHpGUlnWqQ/TJ6rgJ6S9FSF2TJuAFWSuUbSbkknJP3doZi/IOlDSY+arcd1Q1d+LvVmLtil2EWXDmwB7gfutaizFZix7+eBXywqfQ6cTFKVdcDKpVw3TvJqEeBKY2qpYf5I96SjAqi63A3uQsBfPQbH7GVzudvlNm/N/T8wUcb7v5h6AD2AHkAPYCz0D04onpNlUGGdAAAAAElFTkSuQmCC",
        ["filter"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAACmElEQVR42u2ZvYvUQBjGf5NNc1rYidgIgo1aiAj+ASdqY6+ViNhoIf4ZgiBoITaChWCjIAiHXG1xKiIHiogfheAhWCh+nrubx8I3MITzMpPM5nYxL4RsdiczzzPzfq+TxCxLxoxLT6An0BP4Dwhk04wvD5igsM+DjsGPbW0fQzSBAtgLnAP2Aa4j8AKeAleBl+sNdP+IxAPbgf3AArB1g1ToA3AYeGEnMY7VsdMGftV2pctrFdgOnLRnF6pCzl4A2OLpodsAAxawKdbK5RnswhqkurKBUmUWm7ipof12G7hsJ1V07IEGwDXgvmEZrU1VCrmu66+MJBWarIztflfSoA6bq6kHMs9WbgLHvd2ZhIxsrcfAEeCzqW8R60arRg0wZyp1zFsopZTO4hVwCHhfF8RCCfgReTNwD5j3FkxltM52/Ciw5MWiJHlOCfa7qdGjdQ0rHryAX8ApA5+FgI8x4vLK7L5N0jPPsJtK4b1/webOJblQTLEEfBK7JL2peI5YKcFf8sBH4WlCAM+97Zb0zkAMG4K/ZTuexex8WwL+SRyUtBJ5EiX4RUlzlfk6I+Af+bykL55e1+m9JD2XtKMN+BQE/MVPmBqFROofkg5U1LHRlSXMHJeAnzWJX/n9V+CJjR1PQ1FfWKQOzVhd5PhOCvZiwuP7vlBPoCfQEwhLjUPT56kk4AKKdQFvrXHQWnK67TSU692xONC6XZNNePdVaQ5/BM4DV1I1ylKewBD4bWWm80iV9fQN4CLwetqMuCzIVyxBy+15YPM/tCbAGQOfJ21TJkin/ZR6j6QHkr5JWpZ01quyXJu8v2ljK9YGZFnmTuCT6Twh/Z3Giyb+p74KNPdcJ7NAoDwJlzJl7joOqMtWfJ8L9QRayh9sypsW+sYUzQAAAABJRU5ErkJggg==",
        ["flame"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAEIklEQVR42u2ZSYhcRRjHf1Wve4iBGPck7iQiSRAPQQMS1Isb4sEFEQmBoCDoIZJADuJBUBADEsgqgvGopyG5CIqgRBIFwUMQvbrEJSYokxiIZPr15yH/gqLo6Vc1/XqcwSkoqt/r6qpv/X9LOzNjIQ/PAh+LDPxfGHBApXXBMeAAA2qtbiExEIi/DNgEXN02E37MxHtgAtgPHAPeA5bqOzffGfAym+3Ac0APuA+4Dei3dbcfo/Rr4CHgDRHcAbrAVfPdB8KZq4CDIjo48TJgXZt3+zFIHhG8E1gj06mkBYCHxVTdhh+4lnMhL0LXA8eBy6P34aJp4F7g62j/vNFAIPJ54IrEWQOkTgBvC1pHhtRRNNARASZCA4HLgR+AK2f4XWDqHeAlnVNHzM+JBrxsu45MIGD700OIjxHqRWBb5CNurhgIdvsEsAdYG+U6BjwZoc6wAGcypZ1iYnbBzcxKZkfrZjObtktjn955M7vJzH7W+9qaR1/rbp3hCukp0kAwmweVEnghyo3AEmnlbmBlgXNaFK1368xOiSZ8Ab73geuB9yOCu8BdwHXac2chxvvInLYDr0Xm1CoDYd8uSTykBn09vywiViVwmiucIKBXgcciVMuCwpw9PaXDjyfSDdLbofe3toBuB4ATwC9ZgS7DUSo56LtyuIs2vhGA4c3o7pGc2EeSDfBYDQlQ1lIB9JTAoG7SZq6qNwLXNBzoB9itFTJV6Y7bBQ40+UITA8H+7p9F3mKRg9osgus9WutRNeCVXboCjQUUOQ58FaFMyVjXFoz6girKIjObBB4BHgU+ivzJMmuKG4b4W7EPTBcwUAGfA1uA88AUsBn4MsqX2oL4LAZq4PeMABVs/ozqgQuR2Z0FXhBDLuMcgFNN9p/LgAF/FNj9XtUDVVQreOA7Za85/mDAb21oIHx/rEEDpr3/AEcGoFVAo0ntcQ1nOeBoDo25PvAF8NcQ6YVLf5LNp/gfns8AJ5MaeZAWTwvBRtZAkOyPwCcZuUk3A2G6Gfcd1p2+yel9ZjDqAW8B55IWSVql3RIldFWULgc4XA3cPENnLrz7W75iWUEws/LxWl9XstWLqilLKrBPo/1pNXd0hmqtrzPNzF5J7hw6S8o3r5Lv0BAmwvOkmd1hZivMbKU+f5jsGUT8oRLiSxlwmhNmdjAhoI4IC+sFMzthZt/qsyV76oSZA2a2NBJU6wykRfezZvZrIs2LyumnB+T6Pc20njhpZltnuKNxzqaxFfc/r1V/5xklX25AChKcs5tE9++BD9QAPhchjs1FZ84lMWE58ACwQXM1sELvw5gS0d8AnwEfK6ilQpnz5m6V5CxLuPRX0jI1dydE2J/Kb6aG/PY/6067COt7GQy7Ufqh42yvk7QI3YB0otULO7Q/Widy8Z/6RQbGOP4FtHfJbWZv92IAAAAASUVORK5CYII=",
        ["folder"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAACEklEQVR42u2ZMWsUQRTHfzO7CIImsfQbSFLZCelEsDD4IfwAVn4RO4sEUeuQKl1iChurgIgWVoKFhYoIgni53X+KvCHLcrs3t+fusTgPHrN7N7P7fnPvvZl55yQxZvGMXBJAAkgA/wmAi+zrh54UF7EOOGs1B6aoXGe1+94kjzA+GP4AuAdsAjeAstJPwAfgGDgCvhlk2TuBpDZ1ktYlvVK8nEq6a+P9nOcvrW1fZtY+M8OmpoWkcoYWkibW97ekHRuf9wnQFAM5MAUeAvvmInklHtpkan2/AveB98CVBdxJ1lfLZKFg6HYlTtwCcVUAN4EXwDowMbAYLWoJo1MQh9m61jG0MjPiNvAW+B457hfwCTgA3kT9Cg2B62v+P1E3KZYY91TSVbPFNcVAPsBCGe3P5jJhnXkMnAFP7F6r2kp4c6kY9QZQmj4Ctuw6G9NeKATvBnCnLaB9Qxqrbx9WAVBYe2vRNOoWSWMDyFotM45uO610HkgACSABJIAEkADGCuDGCKDK539WuCMNtvxtm2w/B+xL5ZS0isl1wOcuAFNrT4CfbdvZniS86wfwumZTFEA4wp0Ce1a9kB0ywhm3Dy0rZZUM2AXe2XXZtbS4Jumlhpfnkq63VSTaKnOzTmc7XBZ3N3pwKW/u+pGLAvHhDBt6La//K99Xw3s7A1TrNeWAGUgxKdylP7oTQAJIAAlgGTkHQowg38EMG1kAAAAASUVORK5CYII=",
        ["gamepad"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAEIElEQVR42u2ZTYhWVRjHf/fed8qM6APFAslGCyJoIxGiq+gbGipoEYUtCkIwF26iFlKCm6BdEBi2NYWwRREVREEYIVQgQY0hJn1QzmSWOjXOvPff5jn1cDr36/WdxdA9cLgzZ855vs7/+TqTSWI5j5xlPnoFegV6BXoFegX+3woMRjiTuTmuNB5oqSvNrgoUxqBcQkTkwHApFCgc4Q3AJLAGuNIsOMoQ8DvwC3ACOJ7gVX91LYo5D5VNwJPAFHDtmK3/M/A2sA84kuA9kgKBQAbsBp4Brra/Lbo9FzMUoeE08ArwYislJNXNXNKlkl7Tv+OCpKHGP4ZGO4xXjXdeJ2Od8IV99zgGZcRwMVobxyidgfZEsvxnVkEoONEdwHvuepcibygBxdLWh8B9wEdVjp3X4L4AngYusYPx3hPmbOciQbqM0vEcRnKVxvsp+11Jf6uBzk2SZqIrDZA5LGmt7dspaSEBsa6wSflEKemUpPVVUKqDxA3AKrNESC4XzBIfAj/Y+lsWAgEWWt5EsPwbwG3ARuBld1buFlZbzmmdyAKR9RHBArgsYiCH1dyuvI3wOfAjsMslr6+Ae4FbHVwC/ckqmNYpcF2UBz4GDpoAn9k3A2aBnZYfbgS2A1dU5IjSCfWHnS1M8T+B3xKOnVnGT/tZRexH0g7DYCnpjKTbG3JGmIcchutwPi/pHndug6ST0dngc9si2f6ZdbXQtyNWnKpYy4APgPeBtcATwOvAfquHtgLXO3j6qHi8KusPKsIowPfAHLDCCraXIggdtb0rgbuBawxCd0UhL/z8qWE8jCPmxM9W8C8NXnPAT11KiXBNqyR9YVe5EF3/btuXSVon6buaELnosuqEpJWSVki62UqHRaNfVpz73GTB+DWG0WCxX4Fptz40RwvOG6JJZpYqXZhNWfQWC7NzwF8WJAb290ECHoHOtMmSdQmjE8Zs2q0NLFpkwJ3AXguFD7ooMZFgFIw0ZRXmN8DlwLYGHwvrxyKZWjU0/nDYF3IBwGbgE+CUWXYiit1VzcgLLftyOdmO1ZUqbRSYtYwcE5iMMmTmvoOaJOYTVNHQi8xGKOikQAZ8Dcy4kqJIJKU88ol54FCiby6AhyyqNQkfeM0Y5Kqh1qIfOGiJZdjQjIRo9WgNzcfc3iZ6paQDTf1AUzeGpIejrFgVJudNwMAwi2YQYqvrvIYVlWmgOVWVgdsoEOJuLmlfomPyzM87y6eEzxwtJD1uZ7zF43J8rzvHxSiQWQJ6XtLZhMW+lLSp6ardHNh3s6SjCXpnJT1nPPMmBbo+q6wDHgG2WFJ7F3jHapmiw4NU2HsV8ABwv5Xqh4E3gZPjelaJQ6RqXtTKEV7hyhH5dVbAE86jgqvze2binTV3Apdd6GX9v1l7BXoFegV6BXoFlvP4G2RqxTBp7vG9AAAAAElFTkSuQmCC",
        ["ghost"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADwklEQVR42u2Z34tVVRTHP/vci84M6PiQgpMEIVkoSEijgRVGxIz0UL5Lr9IfIJHUXyC91INGT/rgPyAoTJgPSQWGJL30kvSgPmhCiuKMc8/9+rJ2LHfn3Dnn3HMnjLNhs8+Ptdde33X2Xr9OkMTz3DKe89YB+L8DCNYn1voTELhn4xCQU1Rm97l7Pv6CLVmhYALmFel7CcD/DEDcHpHJDHAY2AtsATbb8wfA38B14AKwXDJ/XbdQZloEmAOOA+8Dr5mGi9oA+B34DvgSuFXAq16T1KQHG2ckfSbpnp5tK5KeJH0loflL0qeSphOetXoT4TMb5yQtOYGGknIby1oRzQXj5XlPDEBc4FVJ10yAVTVvce41SbuagKhziOOB2wScB94BngAbxjQkkccPwAfAwzoHO6tpcQScMuEHLQiP8RgAbwNf2xqhbTMarcQicNGu2/bikecCsFTVMtUBsBH4HjhgWpoUgJ+A94CVKgCyir5iCHwEzJcIP0z6KCHL6KLG54EP7bo/LoDgDtO75qDyEs1lSczzL5dTQJeCyE3oQ25OGMcTB2O6DdhfAjoDbgC/mEXZa72I13XgN9uObwAvlyh0P7AVuDtCIZU8cbTJeyQ9cs5IkgY2/uwcEZKmJJ2zd7mjOytpo6PbIelqwivyfiBpdxW/kFW0/ZstUMvdtorjaeA2MGWaXQZOuq2WAav2bMVopoGbwDfJFoth+CbrrLWFqlqSFwqcSwyf79nZGJigGfAIuG/Xwa6XHZhVm3PXePSSM+XXHOsQR4GnSs5GH9ieJClDC6W32PN4P+uEi4nNi84wpJqeqeKRq36BUUw+AV539y8BnzvtR2NxAtjheO0DjjVcs3Y+EEqyKkz4q8CPtnUO2R73/kLAEfOyl+1rvOnW7006oQlraKpv8REl9jse+BkL2Khg58N6VSV8WjgcsXhwZ0R1hFyvqkTVEkqrMVRX2OoAdAA6AP+YUE2QfmIA5JxRSIKxsozMm9yxgYwTCw2dIHcsqWFEkTd3692wOcGF0I1ioaymppWkkY+BL4CdwG7gY8sN0tQzhsy3gaNGu9PmLifpZb2vskZG1rPxLZcxxazpD0kLBXP2SLpSUIW7Yu9S+kVJfxbwP5jI0Ki0GKxPSTrj0sRLkl4xmn4B4FlJX1npcNWuZwsE6rtS5WUH4FtLP0PbpcUF+9xLloH1bUzD7NzF/EPg14J3Ph6LvBatMLDUdmUuFOzLUZWzIvowYm83/j9Q9w9NVsFUjvqD0zb/1v6RdaFEB6AD0AFo1p4C9MSZzEXoEHgAAAAASUVORK5CYII=",
        ["gift"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAEE0lEQVR42u2ZS4tdRRDHf33m3hnGV6IjRkHELHwgUcQsAoJKTEAlC5OFuPYLCCLiVvwIbiQICYhuJBsXYhSH4AN1YRSMEI0Iio8EmUAcUe/Mvff83VRjU557ps+5Z+YmMAXFOf2qR3d1VXV3kMSVDAVXOGwrsK3AlNCbYuxcMgECxvbNgWDjg5VLG98YQksvVBhTL1SoqM8ZW1ffqQIpk/uAB4GdwFngbddPyYp45QLwJHAXcAn4FDjTShFJuRjse5Wko5Iu6D8YSvpc0mFJRTKmZxjLhaQj1neUjD8v6VVJi47XhthU+B2STiWMR5LWk3IpaVnSgYrxB21smfRfd4osG49sJZooUEh60xiNDZWUPZyQtN+UOVHR7sfH8hvGqzMFogk8brM3drMY/09K2ivpAUmvuTZZ3V7D9yvay0SRg473VAr07ftysuweViTd5MY9IulLSaclPezabpZ0sYJOpP2S4z0Rm8SBvvMs0f8H4Ffgd/vvmU//ENhn/YbmXQpruwCcB25IaJDQn+8yEsegM0jcYdom4B7gBWDBhC3tP8KC1Y1MuBeBu53wUZ4A/OMCXWs3GhI73C3ppwrbTeGMpKfM1XpaV0t6WtI3E2jE8o+Sbkv2QGhrQnF2R8B+YA/w9wbpwh7gLeAD4BNnGg8BBxz9/82nzf5hC2yn2q5ADEZL5jpXlQel8+seRjWr52FV0uuSrncyZXmhQtKCpOOJYMMJ/n6SoGsOR5ljx8YrwjFJ85MUqMqF5sxT7AM+s/9iBql3aViYLF8kstV6ISXJWpjhuaFIvvc62bIU2FWz2bYKIu9bmiiQLuHlcGWhpoEsav2b/Y9nKPzYZPh5kjXUxYGPgD+AHcCabaCt3sTzwIqLKVlxIEa/I5LOaXbwraRDdXGg7kgZI/GtwO4ObLeNM/ghMWW1ORPPzXgPbChDzqG+AK61jFIN7PfPhPGc0SgauM81o1F2cSvxCvCYEQsbmE2wjfcM8L3V3wkcB5YqUugqGgXwHvBsVxdbt5sQubALWEzKi5apXteAxndd3swNXG5SZzqFpd2lq/8LuKYBjUGXChQuN8nt2zWN1pe7s8iHQpcKDJg+n2maVw26UCAkG6qNEP7it4myZ3NWIleB03XRcBOyz2A8p1Yg+uSP7aDes2sTbZLgQ+OxbDfWRZt0umo2VoHn7QKrb3VDw9EEVIVwVf0inWC0fwGes0w4TKsAyZn4a7sWOQmsG7O+zVjEefsuORfdA250fSJGOmvAO8CjdqVS5ORhvQa5TbDN/ARwCLgfuMPRiCZ3CbiY1K8Ax+wxxKcjI+Ac8BXwbmL35Wa80IScY14Hvl+b9cin5AI32Ox1cR7oJw992opHvhyhNEVftuKZtSljbT90bytwGcK/Vay3dOpY0dIAAAAASUVORK5CYII=",
        ["heart"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADLElEQVR42u2Zv2sUURDHv7unaNAkGFOIgpWFqAQJKAgRbP0XRGz1HxBBtFLEQizETosUKSxEQUStVAgB0SogCAYtREQMoolKksvdfWzm4WO9vX27t3eXkBt47N6PefP9zsy+N/M2ArSeJdY6lz6BPoGNTmBTG7pR4ipJ2MjSy6uTPlnOZdQZbwREthHwnQr8pzCBJPgdksYk7ZFUkfRd0ltJnxJgknp7JR2StFNSXdJnSbOSFjy98KgAISPy7o8BU8ACUOefNIAl4AEw4ek53RPAQ2DZ/uukbnNNAkdTbKaOEPCxXbcBN4Aq2bICnPeAXAZqAXrLwDVgSyiJEPARMAw88jzdCkzNi8xZ4LTn6Sw9F5l75rDYc2AhAs4Dd23iaiL8adKw8Qf45X0O0XMRvhkShZDUOeV5MI80Uu5D9Jytkwks/420Vcit09slzUg62OWNr262Xkma8FYkQndit5RNSNrXZPPptDh7ByQdMSxxnlKiYtfDkgYk1bpMwO0hw5LGW2FNI+BvVr2Sml13FSnmXK4N9JCAi/hwwqnBz4AkLa6BgnOxSAo5+dbDstvZnG8nheYkVe2h7mb3j9lckvQ+bQltRcCtwzOSPphyo4sEGmbzo2GIDVOuCERW4k73cB94Kem33ZO3H3CAxyS9se4t6mIKLds+NFckhXyFWUlTBr7epTIiknQnK/9DOjJXUuy3VBppta2XlPuRpK+Sjtsz0LKFjQMmjCW9k3TRiwIdShsH9IItHtk9cmBL6crZyYKldYi4OW9nldB5W0q/tx0Enpmh1RLBu7nuAwOJXroUAr5HRoEXXhtYFvjH1roGez8vAQEVu+4Gpksg4dLmqTnGt9ERAr53RoDnbaST7/mhPEcp7RLwvTQKPPEAhTbuq97pw2DetCmDgE9iyFudsk4f6t7vt4DN7YBvl4Af8gpwPXHG0+zcx8mlJid3PSGQBHEO+NEEsEuZeeBM4tBMvSbgSMTe2enrJhGYBsbLBF8mgeRzMQJcBX4CX4ArRdb4kJH3/UCIVLyqdavVOCtNfiuncejQe+LkGX+UVRavNQL9l3x9An0CfQIbhMBfeQiQy/CTXAoAAAAASUVORK5CYII=",
        ["home"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADEklEQVR42u2ZO2sVQRTHf7s3MWITrC1EYhqLqIWK4AMf0ZBWCNoqdrbW+QKCBD+BWNmJVRQJokZUUIl2RrERxUaIIPEm2f3bnIFhvdnn7JXgPbDM7OzsOf/zmDOvSBJbmWK2OA0UGCjQkIZaNEwHSL33xHsPRlELWSjOARqHViKkByIrU2AXMAPssbbPwF3gq9cvjOUkhXgiSbHVL0n6pL/po6SL1ie2fxrLDgW+Y/VZD/Ca96x77bPWtxNCiabgY6+c80Bu9PCA3zbXg0ffFXBW3ybpjgcy1eaUeorctn99Xn1TwFltVNJ9A7Su8rRm5T3jUdsTTSw/LmkxJ2SKKLFyUdJYXU9UBT9s5RFJyw3AZ8fFB+PpywiuwJCVk5K+Z0KhCTke3ySdzcgKpoCLzxlJK5kQCEGO14qkC1XGRJWYv+pZK1V4cjy7kq6UHRNFa6HIpvwzwLwtPdIWV7GOdxeYAh57GGov5nYA74CxlsFnlVgGJoDfdfcD7tsJA9+v/YOTMQ4cK5Ibl1hdTpsL+7n7d/KmM1hqKXDA6mlFAIkHJKlogNRkHmyiAEU/FwjvWOnXq25mhvu9pZQZZRVYAF5Y+1HgNLDd+kQV+PVNAQdsGbgGPMx8nwJuAXsrKtGXUwlnqV/AZQM/bKHTsfq8fVsNuaWMA+buCLgBPANGgHUbvInVR4CnwM2a46E1BWRW3gBeGrikR7/Evj23eieEF0JOTF2z9GZzhmvvFs2u//JkToH6DM5G60xkZVNjVMELUYh5oFvhlG/DBudQjqykwvzTDeGBJW+G3cxKqc2ypwxg10uhSabtnPVNcywcm8ylJh5wefqtBzIqCIvrwH7gS4++AnYDkyXCzRnsdQZLpQ2NAzVquXufl7/bJCfjPXAc+JmXvcpuKQ/bUmCnxyjNyfVFPKOccI6AH+apN4VH8iUPb5E0IWkh8GlEr9OJRyaLMoe/ZS84Ii8uzwMngUPAtoYrS/fvGvAKeAI88MabQt7QxG1cETWVVeeKKc6J4xD74LTtK6Z+eWGwFhooMFDgf1DgDwf2lA6rA0dcAAAAAElFTkSuQmCC",
        ["info"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADvElEQVR42u2Zz2tVRxTHP3deEgxof2ipS1HBUBqzqoI/AtVuhZD/oCtx1Z2UioRCF6V/QSkFoe1KRBDcqF2J0gpC6aKWarNoSUQa07QQI0mae7/dnIHhcu97M/fdmDzIgeG9e+/MnB9zzpkz38kkMcjkGHDaUWCraWgT5sxKv55kbdsq4IAOkANFjbDlPv1bq4Us5MzaefBuF7AbeM0UWQZeAKtBn459K7ZqBZwx9wKMAaeBY8AB4G1gv337C1gA/gQeAveAJxVzpZOkJq0T/D8r6XtJ84qneUm3JZ2pmTO6NRHe2e9RSdcl5YFguaR1SRvWcmv+eb2i/zVJ402VSOmcWUPStKTFkiC5pCLC+kXQ39NzSVMVfFpVwFv+E0lrxnhD/ZOfY1XSxRKv1hTwE14uWT3G2jGrEs51KUWJlICdNittRAhfNFgJHyurxisqJnrtAx1Lb4eAnyyvF5ElSAH8Yf8PVuzMdWMcsAgct7RL1xQb6ULfRvq8t/yCpdcRax8EQZ9HxsSVIKgbuZAL8nwR6fO+z9cVGeWbxNjJJU32igfXoyADmLFnJRRyz8wVRqw5YK6myKt0DBvzaY1MPcvpzPxuAjiayBjghI1fs1bYOxIr0gngXRufpdRCPnjPAHutUOtE1kcCzgJfAjfs3bTNpcgE4IznW8Ap4JHJuh4TxN5vO7bNy0qAWApT6D+S/m2YXj3P70weVxXQrsZ9BLxp6TP15CZgA/gKGDcXvAL8l+g+nucR4I26VNpNsFHL+7H+jy27s5L5AvDUgvc88EvgGim0x2SplKObArtM8yaUBzE2bM+zicbw/V43WZIP9YUtexMaDTKZKk5sqcZQEwVWgL8bpD4qzsRKsHyZFk2WSjlcl1y+AixtIWLig3bJztNJK+DsID7bs5jaPPKG/B14WbcP1a2A7/xgCwEwv5k+KG2SUSvgA+4H88FOg1XI+nQfZ0jGjyWZohTwW/4j4NeGqJoCRVzieM/vN4NfXOpGFjL7IhAiJY0OG1OPwu1LyGgeLPu8LVzoVmItvybpo+BAMyVpOXIO//1mjGy9jpR+6Y4Dd622zxL8e84qyMOJbrcKnAR+7onaJSAS50uAVduUB+DXhzHHyVhUIguU+OwVwCozASKRtY3MIenjQQS2qqDF5y1CiwuSzm02tFiOiXE7sfUL7l6V9M6rAHe7wet3GsLr7/cLr/dzQ1NOb2PAJPBexAXHfeBxGxccA3/F1IYCKRd42/KSL+WalbavWoc28SCinZv6HQUGgP4HR3oaFO8/NDUAAAAASUVORK5CYII=",
        ["key"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADVUlEQVR42u2YTahNURTHf/uci8FTQigZ+AqlSEm9IXkDL0x9lBmlN1GSiQFmxmRiLsrARGEgxUB5JR95IsrMZ0ik551z/iZr1+50zrn7uvfx5Kxanbvv/vyvvdf6r72dJP5lSfjHpQXQAmgBtABaAP83gE4fwB1QACGVu0DLddMirsdUwgEpkFUAKmp2t5gpAMJFLgU2AFuBVcAi4AswATwDHgMPrW0K5NOGQFKMJvadL+m4pAk1Sy7prKTl1s9FztOzxjRK7Tsq6UmwyClJmS22sG9m/3t5Lemg9e/8DQDe8odLC8+77EAh6WdQPhaAcH8KgLf8fluQzMK9SGZ9C0lHSkYZiNY5cWoOuw64DSyx8u/whix6CRgFbtRErWkhsjFb/FQfpOcsCjngBDAHmGXaqVDXLwAf9lYDe8xSnQqrlsvqMk8ObLFdmDSjZBWqXkBUHSG/3WPAeZs4reibBzszu4ej9BZ4GcwT1r0BzgAPovmjwUEuBuExjC6SdFPSsKQFklZIOiVpMqjvR95JGokNvXUVHUkPSov2QF7Zwst9zpbaNZFcVqOeQz5K2hlDgknDmZ1fU/cU+GRO6BPC1KJLTO6TWPsq7dhxWghcBvZbOek1Cjlg6DfC5UDyMzPCEHAB2GHltBcAOfC+pm49sMAcGIscObBzgHeMBPhpIA4GvOFiAWTA/VJ4TOz3SuASMGxAVgCngUPdtjs4YlOmecSOvg3GVUwU8lS/t0v6kEn6YdGnH8lrxpak55LWmCOnVU7cdCO7B7wDFlekEQocL7SW62L5xDjgrrXdBGwsje955xmwD3gREGE0D/is8WSQgfYjhY0xKWl3MM9iSbeCOfxujktaFZP8NaXRziZ4FBnfu2WlknQlMJA/EvMkXQva3jFyjCKypiul9/zNlpHObUgrmhzRh8AJYLulC0nwf26cctR44BzwNTpjjbzQ7JL0IbBmFml13+6xpLU1R6KKad0gr5Sz7LvRtrd8MyuCnCmvAHhV0rLSJalqwR2byw36ThxazUkaM4t2k9uSDlSMwZ+4kdVRvG+8BNgGjNitLQW+A5+BV8B1YBz4FoRWzdSHrbTksOWXv2wmvczFvLq5IILMuKfF9nW6BdACaAG0AFoALYBByi/Qvz9IqOt4hQAAAABJRU5ErkJggg==",
        ["lab"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAEIUlEQVR42u2ZS6hcRRCGvz5nbrhmkYciPogIBhGiEgIhgogERTRBXWXhSnDhRpBsRASRrETBnQlusgmYhQrBB8qNWSh4QcRXgslCNEZCBB8LRYNebzJzfjfVUGnOzPSd6RNyZRqaM4/u013VVX/9VR0ksZpbxSpvMwH+rwIE6+nn4q3X0XvlFNSsphOImt4APA8cA14GbshYL5hCe0CdryqpZA/23K9L21uS5iVVbkyRHgrGgWCmcy1wBrjKmZOAu4Djpt1BYgUNcDfwNHAd8AFwAFh27+38BGp77k2037fnvuSU/OfHJC0l8xYkrR23bkkBKuuLkhpJA9tIY/20pLkhZveOjb3oBJakne7dreuWcuLazGAHcOcQGN0M3Gef/bpzwDabXzsHFrA1AYfOUCgusBtYD/STRRvb0OP29P9dAD6yvfRtbB+4CHzs5nfmAxFZNkj6OrH72KI5nZV0vTO3aBpbJP2VzHm1xWc6QaE509Zu4H1nCmkbmJb3AvuBeUOZaC7bgF2GQp8B7wJLSWAsegKVc8qNkj5PtK0WNGoknZK02eb1po0Nk6BM+vu9kj51iDOqReGOS3qo5f21WyeUCmQRNXzw2Qg8DOwBdgLrzHSqTJ4UgH+BReBt4AjwW4JqyuFRK/GBTQZre4BHgGsS+65X4Dfp+PPAUeANi9Y/JtF9Ki60XtJLkr4bYhLjzGZYa4b4yzlJByTdaGYUJvWBSA1eSxxxoG7awCJxbIdzBBhmQvHoauCURVEBay5DkjWwvmSQujxpPhAd92fD+p45VVcJSuOAYA3wrUXkiRIafyzPAN84NIqC9cc6WL7G++7dATgNPGX/hWlQKDjTeQB4wnj9poTrVxNq3CvxV+Ar4DDwHvB3DgrlxgE/6FajDbuAB1vwPTcOxLYILBgNOTli3ampRGWhP36fl7Rd0kFH3lYCqQcl3SNpXYJ8VVdUoo0DxX6/pH/GCNCYoOclPZnMn3OwTdcC+EzKc5YXhlDpNLV8xWm7njbJr6as/TQu4zoEnBtSC4oU+w+jCxFtBtMiWVWoiBWAn4zPhBYB4iZPGNKQg/GlBQgJVvvNVfZcsMhZt+TMAG+Oy3FXnMtmstHQolkPc3FD88AXwO2OccYT+hO4Bfj9cpcWg7P3m4wXpXgeT2EJ+DARKib0R0pvPkeAuIm1wItWJfgEeN0qcCRCRGdWsvngzKcuKkEG5iPp0RZY3DeianAsGful5RWUro1WmWXyLYYaF1zNZmsL8Yu+8qz5wi9GD54zH6gLEcDs+4HIPM+6sdEkzoyA1BNWpbsD+N4VaQflbyLyTOhqSUclLVs/Kem2EXXLNJOqCpfxJypsBeBmg8ofzIxy4kZT2mwmjQPK+O2KveRTy4XdFXFD3pvw8m52TzwTYCbATIAy7T8vksgtGl+CbQAAAABJRU5ErkJggg==",
        ["layers"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAEhUlEQVR42u2aS6hVVRjH//s8uBZEUYPopqNUHPSgB5QlJUrlpCDMMiuihBqUDYogqGZNSoIKgtKsrEsPCyqsBp1IhSYNylCp7A6EHNSgrvbS7j3n3F+Tb8HHx97nuc/NC3fB5p699/qea33/9V9r3wzQfG4VzfO2EMBCAEO22gh1Z3ZJEnbNmwDSyM66+8zdn5IBZM7J5OgKy/zhEFxpI1IryfGqpJY5VZd0v6S7JS2xPj9LmpC0TVLT2W4PHQgwzFUBMvt9BnAHcJDidgDYaH1lspVhfBhEKM/o7cBe5+gs0ALadrXsWWp7TCbqzEYdQNUZyYB1wD7nWHQ0thSYD+T6EEh1FAFExdcAH1t2vfO9Nt+3DXwIrCxI1NABeEVXA28FZ9pdst5pNNrhfmcIJCtrBJab8mMFxodtXtcx4A1g2bAjkAF14CHghDMwM2DGexmRGXf/D/Cg+VA4ElnBfqBqGL1GUsMWn5Y9z0ZMbzDbNVsQ10ra63zqicyl55fb35YpzOaAn2Vmq2X3V3TytdIhC5J0JIfXzEXzHOpI8KmnANqWiYak1ywjcxGId7wmaYf5kOVNn25UIhVO3Zb/QwHHy0YhvzYcAm4Dat3gtJ81YJGhwg/OULME572O783GWK9rwSDc5yzgMWCyw6LUS8Y9FP8EPAqcWUAUS+FCNZtOiVIsAZ4ApkI2u3Ehn/HfgMeBxY5C1M1WNio2God1MfAC8GsXXuSf/QI8D5zfD23oZyHzmJwgbLOtC5OSdkqaCn0vlvSApPskLSrQd9KQZZukg84Gks6RdI+kZfbuZQedDLqhSVnZGLL5I7DFhluhRi4CdhgV8LRgO3BhAcptAQ4HGw+XVcQCvrS5ezLM4QPArcDprk6SzHnABmA9MB5qSSazwXT4GvrXONHXvezWeh2B7TmF6Iu1Adzcx9y9BfgiR6dHsqfLGIHMrrMNOn8P2Wq54mwCu4GrnHzdTTPZu0+co0nej+qUQeppzn5pKDQObAWOBnRphsBetVpIcpcAr+f088h01HSPj2pL6e+XGnQeD4G0QuFuBZ4LBR37HTdIXdrF5lA1kAGP2D54U9ipvdIls0UjNWOyy52+TcBHZqsUKpFQ4N7gzH5Dl9TvMuA94O9w+tB0AaWi/wt4F7jUya8Hvgs2NudA9MBcaJ85MB2MfB4CWQN80IFKvA+sDo43Qp9ps/VVGVwoocCLHdCnbU7c4ORWG0ymfg3gOvd+nb2f7YBGL5WBQkl4LIeBRoNt4FPgSid/LbDK3a8EPgtrSKyZSbM1VuZKnK5zgaeMjBUFAvC2HX4luVXAOzn7gEjwnjQbIzla9CdzFwDPGrUocugPO995034XBXwCeMZ05tkqlU5XAt9ZAUwAf7pp1C7YqTXde0xmIsBord/T6jKO1VPR7iqYIq0c7rQrFPXAx+zDfh+Ih743htPq2PYAawc5xB1VAHlztgrcBXzrFrVvgDtz+g1tu9uObNBvZLJd2U22m9otaXoU38jKDCAemM328OyUDcB//FMpH/P+hwAW/tWgl/Yf4yidi2o7rA4AAAAASUVORK5CYII=",
        ["link"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADoklEQVR42u2Zz4scRRTHPz3TuzkkJm5WkJCNQY0/IKgXUdQogqCCEsWA4sn/QQX/BAl4ETyr4EXEy4oogqDrKkLwoiJoghd/LhJJYvDHTs/Mx8trKJue3u7ZLBLogkdPV1fVq++rV9/3qiZTuZzLgMu89AB6AD2AHkAPoAfQA/g/S77N/lnDN7fRdscAZCHTORTb0iPsMm7WIRsdApPkfTdwAFiuAflTSFpWQqoKfwd+Bf5s0NVgFm0jg3juVZ9Q31bPqyO1UMeJjNRN9WV1IeSVqBtV2hZRd059S31MvaKis1G6TP4edc32pVCvU4+okw791tS724LYyoUG4e+PA68D+4Bx4qvTGpcw9tYQuDHafhv9JjWbOYs25d7KgfPAM8A7yRw6u1CJ/rZY4tKqxvJvVVbVPeES77ZoP67oOKse3WolZq1AyTaLwPvA/WG9YVg4A84A68lmLS2YARvAm8C5+LYMPAVcHf0HycqtAPcBR5KxS10fAo8CxUx2moEsj+fxsMyk4scn1ZWWBNBGDqkvJeNP1GnofqQyp/9I3sDZGfBgWKKIJ7EXXqjskeuBO4JWS0uNE4tlScwZAD8DXwDfx/uPwPPAVeH7RP8F4GHgvZmxocH3l9RTFf8cqQfULOgxU69Rv7J7+TJWsRwL9WDQbarzc/XKWXuhKRfaAyxV6r4BfkusIXAvcEusUsk0TTKOtreG76eW3QC+q0TupQianZO5AtisSQOqlDbdRi5lzVjV8UZNUXnQMOgfYZE0ETsKHI73kk0+CTZaSPi/SfJo+zGwVmGka0NHqnMj4kJtPpXPADAE/gqXeSCsMgjFLwJPhysMgV/i/RhwMLHgJPk9SEig3MTrkQNlMRYxdh5zKKn0a+CfqB+3pdFyUz2ZUOh0B2l0pUKj09A5Vk9U5tQpkO0GPgDuCvR5QrGngU9nBLKzwCrwQ3w7DBwPmiRxQYBDQQRpICt1fQY8BPzdNZCllHWnenGOVOIjdV9Q4PocqcQF9fZ5U4lqMncCeBXYm/j+tCGZKzdr22RumKQQOXAhAtrqlmeDLXwzS9AfSwJb23KDelPHPqdCV6t0uuuBZr/6nHqm5iCTHmgK9TV1Ud2lvpF8q+tTqKfVZ9XlLgeaeY+Ui8DNEa0nNW63GfRXRN1CROtdNYFqCFwMNyu6Himzjv/QdD50b/PS4JIDaHtN0vVaZe6rlfwS5jHsxAT7q8UeQA+gB9AD6AH0AHoAO1j+BehvkK9C9SaHAAAAAElFTkSuQmCC",
        ["lock"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAD2UlEQVR42u2Zy4sdRRTGf9W3Y6IxyQjxDaLCrGKEIVnoQhAVwbgQUQiCGBHXBl269N+QbHQTwRcI4gs3KioS0bW6EJ/JIpMbMOpM3/7cfAVF0zNT/Zh7HZiCou+trjp16rzqO6eDJHZyK9jhbfcAi27lNtEN7rHJ/X9/gABMgBlQb7BXNeqGI0ah0JDyYeCgx6bAxcRsR9PIWBqIUi+Ap4EHgCPAzWb0N+Ar4AP3eJB68M6ShvbCz9slfazN29+Szkhaaqzt3YeaUDSbm4BPLPXa2pA1g/8DXOXnt8CjwJ8tpjc3DQRL8EAi+XVJs000MJNU+feHkvabRujLRzHQ7mvgGeAhR5fC/SLwInDc/SWPFZZ4BTwMnDKNybw1ECV2SNKXkmpLv5Z0QdLdLWvu8rt07ueSDjZodup9DzDx86ikK2YmmsZJvys9b5LMf8pzKq/5S9KRBs25mRDAdcDVNomJnfKLxDFniQMHv7vguRVwDbC0SCx0wIzGeP4r8G/LRRX//wP84rHaY4cWcZFpA8wT34WGcDa6fdvWz+UAwWsnLcyv+5linqih9ZZDTIYggrIn89GuLzfe7QGut8QnCeOF1xxu2fOyDxv6XGplD5+p7bwngCcTxgGWgTcs6aJharXnLTfWnAZuAd4HLnXGSD0wzzFJ32v89p2kla4YKRcLRakcB94z9olhsmz4QJ1BK3XcGIKDUetjwLlcTeQcINrmtcCnwLHGpmO0VBjfGI5fyckbig6Y5zlgxcyXGczPPLdKnH6rqFZZQM/mYqQig3AF7AMe6XDxKQmPMdyqQ6A4YehdbSWoMhPvLzlS5GotOAN7x/8fB+7pgAxudaQ7v1VozQ2j+zKv/NpMfG0prnr8VeBt4P5kzmZtyRhrVCykDtHqZTO/130VeMU0ikWVVXIjzsygLgBrydo/WsLuXCtzypyzx5mWkgxNHivHLnBtV2nxtGN5zAceBF7oKCyNfYDQYfP9wJ3JJXiHk5e6Z2lybiaUzltLGFlbdHU6V6Up1F6xxGv/jmE2jCis7IgwBX4HbssgHmmeMn4qgCcSWLLVPRJB3eoYB4iRZAr8BNybgVFCkvA/39GPYjr6o/cshoI5JUTeTQq4uSF1fYM0crO9KuCtRi49OKGJCcabjbrOWC2tK53tktR0SWjk0PiRnzEZ0YC8QAmUBvjBJcefkzR0tJQylv5ulPS6pOmIGphKek3SDV3LjF3L62mad5+Tj2U7bN2junHJUj8HfNbnw0ef7wOha6zeTrrlgKrcJJHWrIcfqIXGwj7yhYElyoV/5NPul/rdA+zQ9h95rUrdy5qpOwAAAABJRU5ErkJggg==",
        ["logout"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADfUlEQVR42u2ZS2sUQRDHfzOzeSgYouJFSATBgwiCIoqihwQ9CCEa8SboFxAPfgAPgqDoKQ+IBwVREEFQwSjiyYsERAVfoAiKF734IAE12ZkpL9XQDJmdnp3ZiSHbUPTudvdO/es91Z6IsJSHzxIfbQBtAMsdQK0geE/JZQgQ67yoAHxlJC7wXK8sIHkBBEAEdAD7gUFgI7AuQxNfgVfAA+BFqVoQEVfydd4lItMiEkv+UReR6yLSLSKeEkUoL/PDIjJjMRSLSCQiYQrVRWROROb1c6jnJvX/CgPwHEoJYzZ7gIdAj34PMs7FGVFuCJiyfKolPuArsyuAC8p86HBO9Ow88Ab4nVgD2KEAvFb6gG06YplAoxGpaX0WkcNFTSSLag5mYNQtDtKy95wF7qq2FgqbototFFZrjqFzq6Oqjel8AR7rWVGzS8sHnuUvcStKCV9tP8+YAb6rhGOH7Ow7OH2hWqiZmkkc/m+Lauo5cExBBFXVQkXKiBhYC1wFdurvN4DVwLjyFf5PAOyiz4Tm9RpKY0vyY6q5Cd0nWc5dRTkdWLYeq2QFeKvS9q0oFAGjwElXn6hVIPFQP6+xpGnM6DywHdibWBuz5sAKt5UBsNW+DzgF9CVCsQfUFZgN2pjNqIKcaJQnWukDxq4vA5ubcHKAS8BL4GmaJmotjjQB0A/8bWDPwQKh00i8SzVHWiL1W+y8deAm0A10ptBCcT9S3qaBR1bkqtQHjBRPA/eADYlayQNmgRPAgLUWKV/vgOPAr8XyAfPAWeB+yp5hYJu115jde+AI8DGrRqotQuvG+Ec/MAn0Wt0Kw/whnTMzchWJzE5isRUmu4CVuqeuzL8GDirzvks54VeQyNJK7g/ARf2tC3gGjACfVPJxmbVQVGIlaq+dUzvvA64AP1UTISVWoxHwIyeAHq0251IEYIO4ldBcVPb7QKxNqczK0Ap3fcABZcbTRlgtQYElxI5mXyt9x/UpxwfYe85oNAnVScMERVaxV2/2nTirL2QY6tSe0GCOtorXoK0iwBMFGTThY7lai4HOu62unGt7pdE4mmjdtKwzZ3ekR4BrwKqENCUjB9jFWIea5FApXeqKm7uxiNwWkd4qe6Np7fUB9YlNDdrrxhf+AN+AO0rlZcwm7on9gpcbpV5weAUuuvNeMVHCzU6p1WipjLSvWdsA2gCWKYB/hnoHbdpjz5UAAAAASUVORK5CYII=",
        ["magnet"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADaklEQVR42u2az6tNURTHP+fe++S9wZPixZOBH8VEL8bSkwz8SAgzMqQYGPgDzOQPMJOJDAwoI8mP/IoSCcVAIiZ+hsHDu/ecr8natdvOOffs++5VT2fX7tzOXXut9b17r5/7JpKYzaPBLB81gBpADeA/B5BUoGkYXezoC+8kIg40c96lgUKKUF4RvAtHq0SAEzIJ7AEmgKFA8GvgInAZ6EQCmAPsAHYDy4Lv2sAT4AJw23ZCufwl5c2GPQ+r2jgnKbFJl+nozlfgm0k65K37i1+egKY9V0uakpRKahuzcKaSOiZsf7C+jPcBW9MxHnm8ncwpSauKeOcZkdumDcAwkNlRS3KmM7LMjgJdjM59t8vW+DzC2TI7GAbWB7qVeiFHNGafu3kYGZ+xCA805p3rKsa+KAaAr1iMe0wHRFvq3foZyJIB0dapRA2gBlADqAHUAHoCMB3Ja8Tyl6wgUCVeXjUSyft3LwB+REbVhcASLzfKkyVgqZc3VcmzAL4X0TdKQL0pSqBy6DNgMbDV6FtBltmwdwK2G20WcYTfFgIuydnXWU7u8vWykdrzg6TJoDDyC5GNkj4Fa8qKmUzStKSJonqgqGJC0gJJj73Co0r1JElfJR2XtNzjucLefQloy4aTeV/SvKKqrFVw7prAZ+AOsNa2u1kx7Z0PnAKOAB/tmCy0sx+TpjuZt80GWlZ3V+pKOOJtwCWvmK8iWAWGnEa0YJysn8AW4FYRgEZJwdEAbgCPKhpz2O/JjE/q/ZpV6wAn657XlejEuFHH4CdwIhKAz7tps5eAmZps9RrIXEC6Apw2RbJ/EFzd7p8E7noBsKfOnPPjo8B1YJ01nYYGpHzHzvo1YCfwy5TXTFqL7jyvBK5aF20QIJzyz4BNwCdP9oySOWeAr4B9wHNTPu3BLorsLTXlH1gbs5LyZa3FsnbjmKTLQQBLKwansjVnJY0GsrrOGAA+47mSjkl6Hyg2HaQfYQuybTT+eCHpoMe7EaNTTHs9tAks6h4F9gKrIuxiCngJnAXOmLuObdFH3w/kpdDyaoHNlnasBtYA454rzoB3wFNT/CFw0+vQFbfPBwSA4HIibBWOm+uVB/Sb5UZFu9lbO7BPN/WJlyq0u9C5qi3rhxdLBvBXg6Qk51GfXG/XK6aZ+nXVXYkawCwZfwDrJp3oYiLVbQAAAABJRU5ErkJggg==",
        ["map"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAACoUlEQVR42u2ZPWsVQRSGn9mPGMEmxDL+hIBiJWJjECzsAhb5A/4EFa2sBbES/GhFIcROLO0UFRVBBQlqYaX2ibl397XIGRyWnd29NxclOAPL3jn3fL07M2dn3nWS2M8tY5+3BCABSAD+YwDO7N2M/Dsgb5G5WQPIgBIQUNs9j/itgaLHXx74q0x2IJBpVgAyS6YGRtZfBi4C68BcoHsCuA4sAuNInMySr8zfArAC3Aa+AO+By8B85yhI6ruyRv+IpAuS1iVtabdtSiolOdNZMflLSauBrWvckXRM0lVJz9Xe1kyvaMuvL3kfqJR0RtIDSZ8D57WksaQPDQCnTe517ktabPhclfRE0vfA31hSZb9/me3NaQH4QKckvQ0c+0CjQPaxBYAkbZueTOb9lpI+Bf5GAWDfdux+y+zytjyLjoVVAceBx8ChYNESLFoF1aJZPbxeaBe2OigCxazLqJefteRHQdnMpiy3sTjZAHti1Shm7J/YUl8Zizif5R49NspRAK5h5AY+5a4+e3xhTjwCaS+UACQACUACkAAkAAlAApAAJABTAVDfHvwvHmjC4+jUBxr+4YHGAV+7ZkuxxwB1R7J1YzSH+vOJl8A3YMP69SynUGWMWx7hRxXIqwHTZGwJ+kO+gDfAOWAziDl4BHxCOw1+ssmF/gBeA3cC5gLgHfAQOG8xqkjiFX8oS9ilFF8A94CnAYVZT0otehZsLUL3PZN0RdLRHtpwVdKrCLG1afItSRtGVy710JoTM3Pzkq5ZkJ+S7hrvuRDo5ZFAXnZY0g1JJ4P/5iQ9knRJ0nLDvhiSuL/cwM+sB23ItwNZaUPbNccLm9+0TIW8YVtav56oTPUAcC0LOQ/WwtB3Td3h3w35DjAtgLSVSAASgAQgAehsvwFJ7Ifihi+t2wAAAABJRU5ErkJggg==",
        ["menu"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAABqklEQVR42u3ZsWoVQRQG4G/2XgmCBrTxBSJIsLARTJFC7HwLK7voG/gC+gB2KcQ3sI/Y2IitEB9BFESIopuxmQURyZ1wd4/3JnNg2WZ2Z/7z/2f+2bMp52ydo7Pm0QA0AA1AA9AALBXzU45PQevKYwNI5aWRtp1q5pufIiOXsIWLOJ5Q0kf4iG9jMDBk4T72cSVARhlf8ACvFjGRKg5zHQ6wG1yfB7i3iO15Ja2X8bNkIoKBhM2auWok9AuvcSuYgTfol5XQ8PBVPMR1bEy4GyX8wCGe4/MYNXAmjCyVsX2AFyTMinTzmE58HOjG1T5z5iU0FNAMd3CjOPGURXyED3hbswvJOZ90pXLfy/Hx6K81/POqkdAM77FdtNkF6L/DO+wsqofaxXxf5xro8QK3CxtTxzDHy5L9UZx4ZYv4XDlxF/hFlop8RnXiLvAo0dW68blx4pU9TtdK6An2gpN7DY+XZSCXMXf/wyflbtm++2WLuMcnXAhm4OsYu9Cgv2e4GdxWeTqGE/8ZK9nYqgWQgtuKk7QWo5u7eYrudG7/BxqABqABaAAagFWK35yFNOSG7S+yAAAAAElFTkSuQmCC",
        ["minimize"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAA/0lEQVR42u3YMW7CQBSE4d/GSRFKJG4DR8pt0iFxk1AgcRgElNCAh2aRVlaI18AiLOZJW9rP31uPbbmQRJ+rpOdlgAEGGGCAAQYYYIABBhjwFoAirNzVqU/V4cSK0LkgAuouB1SJExEwAr6BKfAVgR45+T2wAH6AXWNwV8hS2yolfUqa63k1k/QRev97fWVCRmpgDEyAE3AMU8mxjqHHNPSs23L6qk+hU2oW2gCXCayBJTAIuSkyrSr0WAGb6A64HpyEP3PNEE+AYaYQH4DfEOJt1PsuwF+71qvHaDwhuja4cSdI3eFbXmS5S/4WMsAAAwwwwAADDDDAAAMM6EOdAWiW7vw2CDiBAAAAAElFTkSuQmCC",
        ["moon"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADnklEQVR42u2aOYgUQRSGv+meRRAVV11vRdcDERXBAxVUBI9EQ8VABBMjA0ETQw1EBBMzMTA0ERUR8Qi9QBBMNnQNBA90RcF7evoZ+BcUbe9O93T3zAj7oOiZne7q99f7X72jtmZm/M8S8J/LOIBxAAWlXuHC1LwB0ATiXgcQaESdskCtpG00SKzudGAtMAAskBWuAq/12XrFAo4isUDsBg4BG4C5wCTv3o3AgbJpVC+ovGlsAk4DuzzOO/mlv03uJSd2lJkAnAFOAKF+iz2AAH26/5JnqfKsYGZ5R6DrfDO7a38lNrOm/SsNXZ+a2aTE86WMepsrPwe4A6zWjhOOElMcza4AX2XxqFuBzFGiH7juKV9P4b2jUgh8Bl4k6NU1ADFwTk7bzOhDH4Fhx9huAXDU2QEclfJhK/fS9a1AhN0C4Pb6qcD5BJ2yUG4kxzOVAAi14vuBdfqc5Tm32jOr4n8WADWP63typgFuxWcDs7wY0HEABiwCtnkWySMzgMGq0vcgxyoOyBq1HHM3gSnatSrxgyAjj5d7eU87clS+EJVthVaTOcdbo9XL+/JQc6wADnczDswr8A63/59SjRC34UeFATRLeNc04Jas2RwjBakEwEgJhU9T1dkNYJX8wfRb6JWjgUdXfxTahT4VdGLfHwaBB6LUgOZ0Bb8blvget1sTuxzooGraqIQy1A9oH5Vq31fO9AX4oXsmAgvlfw+B9+0AcGnESuCZJi1jP48TLReA78Abpd+R0vZlAnsH2JfGgnrGbfQV8FhFexlWCLw44ygzEViaEocaKqBS2zVZAlmfzHrTW7nS2jqyct0D00z4RJ9olhoEs/SFnKmnA48UleMOtCXdYr0D1ote/zQE8qTFH4CzVVVWYwC4KOXrabtRns6cQ39PvlClFdzcT4CdwM/RFi4vAAMWC8TSkhx6NOUbwGbg+Vh1SNCGSYcVF95L+UaJyvuOekzKB2NSto1mUqjrXjMb8RpYsRWTSNcvZnZE76i30qfdjpjrrm0ws8eeErEUyQLGdfP8e5+a2dY8HbwibT33gqlmdtLM3qa0FRsC5EbDzH5r+Ir/MrMLZtafsHLLUfR8IPRS7X7guEL+EpWSrWQIuA1cBl6mzNmRA45ayha3HdiitHlQSv1UVjuiMQRcA76lNBE6fkKTTJn9SfulWKSELcrwTNcAkChGohTF/KIlKhrVaxX/q0FtFGpYrx+zJhW18YPucQA9Kn8ABeJv9DE6i7UAAAAASUVORK5CYII=",
        ["palette"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAE1UlEQVR42u2ZTWhdRRTHf/e+vKS1CFVstTZBKvjRihYUFEUUuvHblVZxU7/QCC7dFDcWxYXdie5UELpTUdzoxo/6Qa1gxUoMGm2rRmysGmO0TV/evX83Z+A43PfuuzcvjZEMDDcvd+bOnDn/8z//mUkksZxLyjIvKwYsdRlYxG8n0W8tBwNSqwnQjt41rOauLnyV+sBCiatZhX4N80q+VB5IbQJy8NgMbAUuA0YcjARMA0eBL4ADwM8FcNOpMmDAQeRs4A7gTuAC4NySvieBSeAw8DLwBvCX80pWaSaSqtbUnsOSdkua1r9LLmlOUkvSvKstq3H5UdJOSWfadxtV5lNl4omb/E2SJqKJtCVlBcbEvzP39O33S7o8WqS+GhBWZoekEzbofMGKTkn6UtKfHYwIxnqjwneOSXq4iieqwmaHGzgrgM0uSaslNSVtkPRm1HZG0pOSrpe0XdLb1jePFuNBZ0SyUAM8bOYKXB9W87OCvhsd7nNJj0TvT7N+wcgAw2lJ23qBU9oDxwvYZIwx1EWCTFn7QccoU45h5oG37P8p0ASOA/uj3ACwFngBOMPGT+pqocDxu4B1RnGpe5dZFbDBni0zIrNcsMYtxmCU/Pyk/ZxyW7RR+2Zah0YD9i41fBYFoy9zkp6wGEDSiKTXoxh4LBrjdAv4zKCWO1jmkg5IWmMwKoyFblIiJKsXgfttVVLn0o8MEgD3AJfY32PAjHlkk/NWAswCzwETwCrgduCGCCK589Bx4Dbg3Sh5lnogWHuOpO+iIJOkVy0AQ/u1kvYVeCVTb2VS0iHXPndjPWpjNKsEccDlFcDGAv3zmq3OoLX9A3jJxUDmPFYUU3JtHwe2AdcB24GfIjU7XEcLhYG3GPO0baLB1S3rmzj5fML9bpTsEdrW/wPgafd+ErgYeMoJu9UOWj2zUGg8EmG47QxrmzCbt7+v7bCR6cRuAN9Y+6bVQYsh32am21wHOqxSMGCog4YfBb4Hxg0u1wD32rtGha3sVpvDvHt3lT2b5ulPu0rtEt3zvAVSq0Cg5ZJ+M/1SpwRB96ykLaZuRyXNOlnxjqShbjTayYAQ8bsLDCgSaFkPeaKTKpWkk04gBiY6KmlzxIo9s1DA8bESiZFHvN0r9n3wY9hf5eC1z/h/3DFfJRYKMXDEMN4s0CS9TrrI8DFLag1Ht78DB4GPgQ9tC5qU7ZkHSlbqIPCrbRtVY8JELPYD8ACwN9pLh0VTRBhZ3T1xEG0TwLfA+j6cgLSAuw0eZScc6nVvnJZ8LANecZitU0KMfGKTT0s8lVc5nUhLBsYkwuECl1cts90y6mKcjQYdPmvpPqk5eBjjSuCspTjcTYA9wPsWWO2aMFoHPNP3Q+UKe+KLJB0pOFWokrgk6S773kCNM6nKe2IcT38N3Af87fi7Cv8HVrl5AXCsfT8QjHgPuMUSXGoiLK+YxNZb5s0XkFdqXXDkljf2AreaSmzaN7IeGCoks18sJ6RLcUPTtj5jwI3ATttBNaLVDHyeOb3UtP57HMPpVARxtz0zks6304avOhw1yinah8rUZdW6kAuOJKLVJnAhcDVwnh2zD9vB1ue2jx53scB/5YYmrZClk37flfXjjizvcN0U37zki3HR1+9LPi3WbeTKRfeKASsG/E8N+Afg1wYS3D7S4QAAAABJRU5ErkJggg==",
        ["pause"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAACCklEQVR42u2YMWsUQRTHfzN3KU0TERSRgJ2xsVTExkoECyWlHyCd4GfxE1hZWKmlIDZ2IhLBRmKpghYmBHPc7d/i3sKw7tzNXFwh+AaG3X07b+b9Zt/MsP8giZNcIie8OIADOMB/ChCBUGDrK6Fn3LBqLGGFcyAA6gQ9y7xf5Aswsucm6a+pCWa8YvCXgG3gBrAOfAZeAE+B/QxEazsF3ANuA5vAT+A18AT4uGQC/iySSmuw63VJ39Rfnklat7ah4xvs3fOM7xdJ1zpjLa01AEhak7RrA04kNVZnko7M/qAniPb+obU5Mp/Wf2L29zZGcUyxInUArgBblqdrZm8X4Njsd3rSQNbmrrUZJ+snWF8NcNn6p3BDqAY4nwST213OZdbWCDizYLdq+7wwBEBbDgraHGYWoQr9fw15DsRjtokVX9tPYgdwAAdwAAdwAAdwAAdwAAdwgH9dNPQvpY7xSxgKgh8NAdAG/X0BRCsR/sjIg+m7nH8EvtZ8iVqAXWDPZnJqdiXBR+YyYdOZ7WC2V4n+mfpOrc0e8KEqlSpUsGjXW5KmGXnwraTTPdJitOcNSe8yvlPrOx1raa1Rp0MyMzeB+8BF5qraPvAGeGQpsEjcPQvsAFeZC8MT4BPwGHjZGWdweX3Uyf8aeT1V6GYFvn8NIKfjhyTXS3YyFfQ5GIAfZA7gAA7gAAD8BmdFSoERCOKgAAAAAElFTkSuQmCC",
        ["play"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAACjElEQVR42u2ZvYvUUBTFf+9ltnG1ECwULESxEFGEFeysBAsRBEGw0j/AP0DRThBUZFHBLURRC0FYWFCwEhT8ZGsVG5FFUBtLYdFJjs0NXIeFzEw+JiN5EIa8yeTd83Jy7rl3giSmeUSmfHQA/icAYVoBJEDPAMw0DSSUVKEIZCPMVz56JSmTAXuB08AssAzcB/r2fagdiKRxjmCfc5J+6N/xVtJhd23PXV/5UebHQdKSBb0q6bek1M5TSXck7XDXxzoAlHkHZoCPwHZHF9mRi8N3YB64Cay6+awNKhSN93HgvcjPU2ALcAV4BRyxwDOnWhOXURXIa2ZA5oAnwD1gp73kqkLG687E0QEJwCngDXAOWO+oFNtuJTz3NwGXgJfAUTefjEOrpr1QdLTaBzwGHgK7bE4GpNVmztMK4CTwGrgAbDAgQ3urSbpRr1YbgYsG5LgTiFAnAFWk54ndKwX2AIvAI2DzMCBiSyx0cLQScMJkd3baCproDOB+4FhRvmhrRRYs2e0uetJtBJA5q/+uyDvVaSXGuVff0egB8LRonbY8Abld/wactSKpXyQUZSuyWBFd8vvcBa4CnwYsei0Ayu546tZfBs4Dz1xuSOuuicvserC1vwLXgRvAH/dUUxoo6scNPKfLbeAy8NnRSKME3xSAQbrkxu3FAF2yptsqw+56tHVWgGvALQvYm7mJ9IWGpUsGLJi6rAzQRZMsKVPgpytE1kpGz4GDwBkLPnEANcmiPvcqi84O9526fLGgDxnnk1HVpYnOXJS0TtKC68r9kjQvaWvdDa0qGls+Sx4AtgHvgQ+jJqNJdqfDGmYrqbBaqx2A90Squm3YFIDuP7IOQAegA9AB6AB0AMYdfwGlDFnMw8sjCAAAAABJRU5ErkJggg==",
        ["player"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADt0lEQVR42u2Zu2sUURSHv5kdJRokGmNjohIjPgoFC13RymhnJaSwjFYRlaiIj9ZOkej/IIiVDxBRC7VRkHQWRhAlhsSAEmNiEDbJzLE5Fy7D7jwyd5cE9sLh7s7jnvu7533GExFW8vBZ4aMJoAmg4AgKgvcc7UOAqBEAPEtqoePDLOkcKaBsG8rhRv3YKXUquRjjwI8EXoUl4OmCm4FrQBnYBKx3BOAP8BP4ANxWMF4mSYhIEnki4ut8RkQmpf5jQkT6Y7xr7jELAETktMUgFJFFnUMRiQpSGFvTjP7YHqpSkg0YEfYAw0CbXvPq7BlFaUZV9UuSOvkZvMJ5YIMFqt7D8NgADMT2kguA8QJl61SyjijjtTQplNPe9VNc5nagK6fqRNa680q5XKPFbwuwNbZmJgBms9051ccwegP0AbuU+oC3OUAYXu3AjkT+Nay7pPMxEZlTrxCluD9zf8h636ZARO7lXGtO90CNNZ0lc6Ge0Evgsp5yyVKFkj5zEXil1xaXSzYqlngf6LxKN2yMMdRrAA9dZsKuAPjAFDCiYMIEKY0A0znsQRpVD4TAQobnKjkzWa/eAEyU7AB2xlQqzkvUK23U0/eWgwp5lvscBFrVQEsxWtB7gxZob7mUlCUFcRi4A7Somti0FhgCDlleiqI2EOC2vo40f9kP3AJG9V4PcBU4kBRVG10TJ0XjMvCoYD6UyYgDxymwb/2ft8TvAatj9bSTpkDgMJB5wCfgGfBe69zv+sw2TcyOACeAPVWC4JJsoGguZK5Ni8g5EWlNqfAQkTYRuSQifzOsm5oLBQV13Qd+AaeA15ZHqlY/GCnNAHeBb8B9YF2KJOoaiReB67r5NVYaEVkgxGpcGd1vAZ4CN4s0tYoAMKc/BjzX35WMVVukQc0HnmgLpZQAopAXSisl/wG/lUmQo+w06fSE9oQ6l8g/VQKTwGwNXRQtN3tVNSpWCZlGJqE7qmtIDb2fjXXscrUWPc3hh4G9VcK/Mbxx4LGm014O19sBnNTTj0dnYysfgYOqcpJXhUp6WmPAviqbM/+7gAuOczLjsUZ1D0GtCi5JAia36QVexErEuFGGOdsuWKWmX0Pv54HjwLvE4idja/GKFWTstqLL1qJpL5oxmKW1mAVAoPNZjbj1HtMiMqCN3aBIb7Ra1bVb0+Ruba23OkoG5zRCfwVuAJ+zttfzALDdW4sab7sjAFPqzSo1+Dn5QmN/YnL9eSle2dXlE1M1N+c5riekUfXAkpjR/E7cBNAE4Hz8BxEu8aF4JmZLAAAAAElFTkSuQmCC",
        ["plus"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAABzUlEQVR42u2ZsUoEMRCGv8Q9QbETxdrSUmwEPXwin0NErLQUC/E5lCu8TuwsfQG1EURkb8fCOQjr7W6yXM5dyMDPLTu3mfxJZiaZGBGhz2LpuSQCiUAi0HPJIrZtFACi6M0MTDteKNx3nZ8B44z2tj6/zNB1cgamo7wF3AIjxQ2wGWUmRGSeMPp7Ln/lpPSfuWDeS0h0hHeBvKTbi7GEskiBYaBti7NsVlQ3SXkgEUgEEoFWBIxnEpKWulA7wWFUHNJ1BpYq9EbtTRpsFEGp3+NQP00+68AxMARWa0bTADvAWun9B/Dc8N0ncAdcAO9eic8jXVsRWRaRa1mcXInIQG3X9s96+EgBbACHOv25s7+vQt0SqUOuNg7UZtHkpzZg/U8WGFwK3z2T9WjIAq/AWB00cyJFFZoiTBUytfGgNm2TU3fViS+BNx8nNi1Kiz5h9B7YL+1Gx8DRvMNo1vKci4ejznqfe3xvApJeq0TmSzRUF2onbeYSgUSAVButzN7fM8oqX6Ex/r8qcwI86eC4eHTqRp2vjZ7yW0ocaqdHwFmMAq+JcEu50OKuiXTNWt4OmDZZ9j+jkHt+trE6H/uGJtqtTEpkiUAikAh0R34Am/HAv6B13oMAAAAASUVORK5CYII=",
        ["power"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAEvUlEQVR42u2aX4wdcxTHPzNz1xataiOEqIjwUFuhHvyJRELtIuJfiAj1og2JyCaNEi8i8dZoiCeEJxGJFyStV2l5EA8IrSpJm2rZLOrPtkLtvTNfL+eXnPzMvTNz5y7dZCf5Zef+/pz/5/zOObOJJBbzk7LInyUG/u+ns4CwExsAsrFoNBAIL2z4uZNeA4mT9oX291DJ2kmpgSDlVcCrwG4bL9vc6DUhaZQjtb9369/PpK1lbn9iY2icaUvtxdIM5nE+kANdGzlwSbQnGYUldFrYeNHH7sPvzP3OHC6V7NewPpK2cNB7gesjAuriFLAe+AT4FHi0xI9G7gPBXlNJ282ue5LelrQq8oFpt96z92kHa4WkPZGPPO9wJAvhAwkwbtHlCTd3HzDdUHrXAOuAnvmHgK3AK8ApTbRQl4HMbP4FYLMhliEHWN3QlPYDPzm/SAzmI8B2w5WNioHMCL0V2GSIMiN2DPgBeN2IqAvvCHAXMOOEkxnszcCk4czaMpAa8DOAZ0y9fu1r4BZgjzGQ12CgsLMfm1D2R3QsA54FVrqI1UoDAm4Ero2k8gtwO7DXMVr3CRL/ErjTYHltX2cRrmjLQCDqsSh+JyalA2bHxRD3SW5nvwWei2ALeDyioTEDgfPLgQ0OcGpSf9PmhiHeCygB3gD2uTsiAW4CLquiM63B3AYHOESZt4A554BtGMiA3w2mrx1S4Iaq8FxHA1c5ZB3gGPBhxbUf6gC5tKMY4GMJ8BFwPDLJq9tEodwurrWRLc6aulVCVID3nb2nJuHU1QRpCbMymLMRrgmjoWjKQDCZs4Dl0drPwG/uLijLRncDOyyud4H3gF19LjsZrKMG2z/L7ZJUP1qrstGxksvkr6jeLYtax4A7rCIrgMMle8rq5xMll15nmHRajpAY6Ok1ivTgH4cGpNwxPgGnRvMngD8GpSlV98Ac8Hc0t9Ju5nxAdFCfzkQ/GnLgTFd2egbmholCMu3klq94Ca4BrigpWgZJtk5lt94qOZ8+fO9CbWMNeIf01/wKy39G1esJcKbMaX26sqsyy60oYJC0zhUluaRC0mFJ57oCp00TIJF0nqQjDkcohiYiWhoVNIHrvcBO9zuY0ZYRauBJM5/Cze0AvmqjAV8iTkYaKOz9ZlvvNGyPJHYGSbcZbA/Xt2EGargOolTSmKR3nWoLez8qacrtHatgJN4zZTACA117f8f2pVWCadKsmpD0o0kod0wcl7RR0rg707EGVupGx62PS3rIzspJPpc0K+nSOtKvy4Dvpm2KTCl3XYWdkh6UtHoAnNMkPSDpfXfOm6UkPVzSwes7kgafmELVtQ14Kkp7CxeSvwE+s37PPguLF1tmeaV1I3xpWbgLbxvwdKMKr6HjBZVudRILIbbr5hQ5ZjzXjc7mkrZEobUWXU3jtge8UdLBiLCeEdeLCI/XvOkdkHR/HxwjZyB27AskvSRpvqQbXdj8fIkWZPMvSlpT12Hb+kBZJttzdfM91r24yJKyZdH+eUsMZ4APgNeAz0tgNWvWqt134jJnW2t1wNnAOeboM1b3/gl8AfxaAeM/Y8Dn+mmfMnNQq7I18mQBvtSnJR8/fB5VjPI7WbL0rwZLDCwxsLiffwCv+ytE+XJ/pwAAAABJRU5ErkJggg==",
        ["radar"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAFK0lEQVR42u2a32tdRRDHv/fkxtZoqynaCioRTC3RKEYJ+lCrFERBoZS+KCpC9UERfVEDYh8U9cUWxL/ABxEstSgqqPHBlgb6INQiCjWtitJKmxgsJqZN74+PL7MwrHvPPfeXbSELyzln7/6Y7+zM7MzsLQG6mEumi7wsAzjfpdyDOUvRMxSsXrAAMkl9kmqS6g2Ijft0zq0uWKHMuF1zbZdKukzSKvuel7Qg6azr02cg6+drBzJbPBCwQdJGSeOSbpB0taR19tspSTOSfpP0raQDkqYTc7VegHZqn3vfDHwNHKd4OQ5M2tjUnIVrO8Rn9rwF2AvUHGE14BxQAar2XbP3iv0W9/8IGG0XRCudS1YFbAVmI0JqQD16D6XeoE8os8CWxDpdByDgFWDJFq46IqoRUY1KLTEO4CzwUrTLTWtRKxSUbIekN6ytbu3BvodD8aikQ/acNQt1laT1ku6UNOzGl6zW3fgdkt4qrNgtKOw247zntOf4JLAdWJsz1zrgKevbaGeWTEQL6UQR4jNgGPgrIjo8TwOPAwNuXNmN7bNadr8PAE8C805H/JxzwI02PuuGDrwfyWtY8A9go+vXbwuWHNEBTMl+63f6tCkBIqzxXqR7LQMIyO9zlsNblTngLrdTRa1H5kTjBeDvhFUK35uaKXWexQmD9kWcCc/tkZx64seAl+2c2Gvvt0drvBgRTMIyfeMAlFoBEIi/zTgdm78vgZUmHp7zg8AuO7TiUgF2AtcBEznE+7Y/gVvzdqERgH57Puc4EsRoEXjI9Qu7dQUwlXN4hTLtzpEAdL/t0hk3NjDr2YimpgBKTgk/tEnOuQl/NCtSirj/bkQUOZz174eAa22OI5FLAvCBE6H/iFHWICBB0qCkmyKXWZK+k7Ro7nAIVDZLet5c6nJBDzaT9L2kbZJO2PfhRLS4XtKVjYKhvJBypaTLE5HWtCM8jN/qTtWiJ/svRvyvklYYqKOJaG6V0ZKK8nIBDEha4waGwTMOQGgbdm1ND397HpF0TFK/pIq1nUyst8ZoaTmor0paSrT3J9rmG3EoJ2ZecL6Uj9JSdNTbAfCPpLlEQL420hWZLBfNcoQ+h13sHEBdk9jJWQNbGAAJAL59xAEInPnEdqtIWFiXdEbSx5FXGsLSmGFzRktSRLMcYAsmo4oIG5W02rY2APlB0k4bV80hvmJ93jYdCITXzNKMRkAl6WcD0NfKDoTOB521CRwfknRvlBTIJO2SNOXacCYTpz8HJL3j5iw7UzzkdiSY3INuDYrGA+HYvhk4lXAlPgMuadOVGIwOzDKwwtyTOLI7CWxox5Xwztz+6GgPkz+S48zdYaHnp8AecxPGEuFpGPtYNHdYa1+7zpxH/GDkr4f3GWC8RXe6FLkqAu42py2eH+CBdt3puH4RcSgscMIFNFkkUqmAJohMIOgeC4pSUdnn3chKhIXGzVOsJRY6DTzquF/KCSlLbt4nLJiJGRM83rEicXEr6ZRnnCKngvrdwP1NYtjMxGJPwiv1cz9dJJwsmlbxqY83Jb2aSKuEfouSfrJz4XfzmzLLk15vdn7EnLNGaZXXJb1mprze1L9qI7E1YUmoOLFVaSE3WmmQ2JooyvlOU4tbGqQWvRikUovVqG8oM8DDvU4txomuUZPlTpO7u4GR/yO5m5den2wjvf6VpWw6Sq93ckMT5y79BceQud2NLjimTNk7vuDo1RVTCEdXmxXp2RVTNwC0coF3QV7ytXLNqm5ftfbinrgnhC7/1WAZQI/Kvzcblml8wGEBAAAAAElFTkSuQmCC",
        ["reconnect"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAD8ElEQVR42u2ZPYgVVxTHfzPzNq4fmFWxSCBuIyoaRcQPRNIbSGEtIghGqwiJhmAEGxGVED8KbSwsLKwMSZHGJqZLYQgWojaCGjSJazB+LLvuvjlp/heuw9z5eO/N21XegcO8mXdn7jnnnv85554bmRlvM8W85TRQYKBAl9Tq8L3I416QedyoAhGQAKm4196QAO06ikQVw2jkWcrRKuD9TqyW8+3/gDsl83W1Au5D64GvgRXAB8C8HikwDjwG7gLfATerO59ZEUdmlphZy8y+MbNX1jy9MLNDZjakuaMiGasogJkd9SaYFrfNLO0Rt73vOvo2I0MuF2EgFlC3Ab/oPg5Enra4Co4cWIvcNQWmgE+AG3rX6uYB998BYKggbJoEeq+Eh8RlkcbNMwx8VSZnq+AjbWCuok0oRpvG/g5cAyYLcsMwsADYAGzVszQgnJvvY703GVyFgG8lum40szH5ZJoBW1vXP8xstARLPo+Y2R4z+zfwXf/ZEzPbkJHpDS4LoyOyAAG/j4HrwH2NSzP+7pNLfs+AS8A94CqwuGAl5gKLuqmFqsT4aQk8DbwWT+bwlASNhIVfgRNFAK0iQ4vuKfKwgJLb2hxDPQT+9PAVA1eAL4DRglWgaQWyFlou67ZyXO4wcFr3CfBIAWC004we92gFsvctCeg4Vig9CHzorZiLYBTkhqjf+wETDqY8dtiYAyzNjP9nJvYDRS7UUvTIo5vArUysX5HJKX0HcZbGgMuZ1Y2Bv4DzilaJBFsEfFqiAP2IQr6lHgC7K7wzDewEVgvgHWGgiRUITep2cq5Y2wUc84rGWYOB0DO/gIuBfXKhdoXqtK9hNBaIs+x8PJbQXwKvdG81V7ORMOomWgP8DTwVj+n6mSdoovh/zsvMs6YvlKhsdpafp+sZYKGHg1jPbsuV09migOVYNFWJcTyzWmNqEtBpj6mpUiK0QdoLbNdvh4efgR91n86EAq8914lVOoeUHAZOycVS7/n1mhGtsgJRhf9WyYcnJNSmQFh0eWCdXMm52krg8wJ5ukpkz2XR+YF3DdgBXAQuqPF1KmePkO10HACWaH+wXzu/vPETwItOWotuohHgNxVcaUnC6Rb4Uc529S6wRYbMzdghF3LCPlO5WxYh3H63TmPWHx8C/hMJn4QAHldI4We931aAJdewimp2o6PAvCnwfRmQ4xILRcAPargmXjhMvYTUC/ZX0LXwTwI/lYbXis3dITM7bGbjfWjujmuuVpXmbp3zAQM2qwT+yOsZ9aK9PiG8PQCOePvkxg44FgLLFF57ocBLtV2e1z3giGoedPvlMA0VgmkTR0zvzCFfdkIG58QDBQYKzCz9D7B1uLqw91DWAAAAAElFTkSuQmCC",
        ["refresh"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAE/ElEQVR42u2ZS2icVRTHf9/MlxBNNI2tUcG6ERVctIgVi6hgxVSxuGnxAa58RBR8gFJFURFx46IgFWx1oaBFQVTwgYu6qUahC6tVfCLWEkwb05raNqbOZObv5lw43M7Md2cyBYtz4HLvzP3u+c4597y/TBInM5Q4yaHHQI+B/zsD+QnCm9kIIBv/WQYCwfUCgsNzRfs4XK1fvMg4kJkQqu6/AWAlMAosBQ4AO4FZYMGpbgbUIlyemHK033UGMiftJcAaYD1wLbDMEQkwB/wAvA+8C3wXERmIz4Dzgb+AmSQqJHUySm49LulzpcNRSa9IuszhKkkakPSCpGlJuyTdZPtZK1o6Ib5s84WSPnKEVSXVJC1I+kdSxdZ1m4/ZCHBA0t0O71jE6JSk/iJ6OiV+TNJ+e9GCjUB8EQQGA2yVlEtaH+GpSrqo6BbyNmNGzXR8m+n5gtP1oO+7ge2mw4eBv4HTgDOAK4DrI90fNwN/D5gHhswe6sA5wE8NDLxtGwg6f4mkP01yNVOPAG9Luk7SaAs8A5KukvSJnambpOt2E3vc/5J0cwOba1uFMkMwJOkLpwYBDkm6PzqTS+qzEdb9kUAed6pUd0Lx8EA3GAh6vzEy1poZ4pWO0XKrl9kzuft9m6TDztgVMfRcRMNxo5So92cDdzhfndneU8CEBTPZs60iqMxu+oFzgV+Ar80mFD2HBcNFxYEgzdud9IN0thdJpwmudZJ+ljRvt1ht4KmCKn3gVLIjLxSkuc7dSN0k9mIkraKbrJs3ehK4wH6X3J7HFfZGu5HM9QNXuxeUgClzl6ngmazYXHPpfKzKZZt3FQkpL8h1ZNJa5nxz2fR+sqV/Pp6BHDgCvGw4R83vz9k4amMW2Ad8BbzqmO34BipAn63D/LEh7Ysy0VYQMtHXzXBXWKY6Axy09VzbKWVCDMgkPStp1vz2W5JONaPM3Ug15qzAZfdb3EjC1046vcTSgckWUk9VqXKUjodRjmqG+omqBwbNLpYCZ9r6G+DbLlR35xkzkylCyRMLlw3ADZZcjVjCNWSMDAKnANPAI8AbhnehzcKoD9gMrDXJbwGeL7zRhBTisYQUuWLzDsuZCguRBu+5qwHe4aLzeYJk1tpcdf46i/x3uYE/T7GHoOenA/fY81XDt9+9pymuFBU65oiMA04IRhULbpvNlycV5M6Ix4BVdqZsYytwqBs2sK9JilECdgCP2jMzxkiWSHxow+TAw1HA2wu8FrVh2u7MhUPTkdrgiFxpBvy7q85S3WiATcBqx7SAp80LFbvShOzxoSaZYphnrRIL5/rsbBYFr3KDAPWEy3KDI3jJBcZsMUV9YODWqMj4VdKmqHqal3Rf5DVC8dKowFlhEV2ugJekd4zJ5EZDCgNroorpiKRV1kWYjW7nU0l3Wl3sCR+WtFrSvZK2GI64NH3TXHBWUNUlMxCu7+KojKxKusX2LpX0YVQOStKPkr6U9JmknZK+l3SwgRrKmgQPupo569YNhDEo6Y/o5Ze7KimTdKOkiSbVVTPYa/q+PDHR6yiZCy5sHNhov7cBz5h3yCIvsQG4xrzTWZYrjbj9KWv0TlgfaE+DPmt7Ddo2krnlNk82cce+ZT5i5eMgMGy+vWJ5/2/OZea27rzDnMiADyZZi95+2XUnWkFfQgej6zdQauNrSxblMTTI/bvzZaX3obvHQI+BHgM9BhYD/wJjE5gx+hkWTgAAAABJRU5ErkJggg==",
        ["remote"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADX0lEQVR42u2Zu2tUQRTGf3PvmqgJCVHEQkHFB2h8dSJBsTCIf4BgIwiCZSwEU9gL0UZIKQSEiJWIZRAEFS0s1Mb3uxAf0YhvTTZ7bM7AMLn37t7HPoI7MNzNkp37nTnf+eabGSMizOcWMM9bO4B2AP97AKWUwRrt9WyivVJUAIEOVmkSQyp5ArADdAAHgAFgDdBdJ8A/gJfATeASMFM1CBGJ60afK0XksjS+XRKRFR6WOd3ErMSB8nA5MAFs1b9pAJWssBjgHrAfmIx9d8zMB/oc1dmYbkIG7DvPKq4gKhNRGbCcWwfcAXqbJLl2tr8AO4AXUfUQBcrK5GqgT6kTpJTBIlTL0ngpsMrDlhiAffEWh/dpwBsdNwBmM4wRNWZ/XA0kzezilIuWBS/AE+ANEOp3ebJhgJ4sVkJSggf4BRwDdgJ7gFP6XZBmdU1gRd280KzO1DVgVAvvNXAS2AVcdahVbkUzZzPwUccMnX4X2AccBV6l9F+5AjA5vIuly6xDn3OajTHPtNVaB3WtgaTfWP6GwFvgCHAxg0A0JAOmSp2UNJCJlO8wrbChCRxarU2ZZSliQ5N1pozOulWfg8BQq24pKzF2oAysB8aV/71FUahU8MwvcahinM3QEHACWOat2i1TxKGC3QsMOmMPAjeAMwp+NqNAhFky8DmDTncpRa6oHR/wvFCYcYM/mSYA6yKfOuas1iBELfhhry6CHNQ0wAMPWyKFLOCHGkSYwoQZZxWWnEJhV/HHwPM0drqimXkHjCiocspMBDnPj8QxiCPAe8UktZ5KGO2dInJBmtfGRaTDwTMHay3HKt0iMiQiUyJSbgDosoh80nd2J4FPOlbxOY0uPht0Qerx+Gj/rwsY1uMYV+vt5w9KiZ8RAhEA37TungFfIzDMBSjVb2hMCt/SAdwHNnrqYz8/ArYD0ymkWfKejUqErLmKsMCT0LDKgtQHTDm/mfEERdLsFUyOO7IetQe7gYWOem0CFsVQ6LfKc1kB/wGuA6eB79n0Kr6I43qoz+ECC/e4N3bNPY+Z61cu+ytt0h2CTw3728004ILDb7eBQwW52VuNDMB6kTGgE9imT8ngc/6qap33xq59kPl+0V3KuYkp5Tz/NHnPUIvIgCnoUKzhGSgEQPuiux1Ak9s/RfszDWnsuEQAAAAASUVORK5CYII=",
        ["rocket"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAEfUlEQVR42u2ZS4hcRRSGv7rdnRhBSUYM4gM1ysRnhGgCQkRcBVEExScD4sJHZuXClTtduIigICohunARcBMJiAYXSjSgIpqVZGFMMGiQhDAKmkGddPf93ZzCoqzq++geJyNTcLm3b9fj/FX/OfWfuk4Sy7kULPOyAmCpS3eJxnWZ9zrXARRmfJkwtjB7BAzrgnFLGIXOs2sA/GlGh6WTeLdkK+Apsw140oy7CLgQWAB+A04DPwHHgI+A34O2WkoADugBfeB7YAq4d0R9Ad8Be4EXqqi02BQKaVAAlwM3Am8Bl5hxhd29Ib2g/QfADHDG6pX/BQAXOCpGkxngLuBOYL29LzNhXEHbDvAa8Fz0ftEAhLM5Bcya8ddn6pcj9iJv8AC4DTiccuzuhI33M/QQ8DJwlf0e2qocAo4YTW42OnljXcbxVwOPGIDy3zClSVwdu6+T9Lb+KUNJA7s/H7VZI2mX1SuVLqVdhyQVqbEnYXzX7tdI+tIGHtjAffu9J6jbldST5Az4VwHYXDkj6YLU+MUEaDMArrWIcbv99juu7/8Te/b1+wGfP62QFwBrgA2pesWYIbIEbgD2m6MOza9cxOt+RusUwB81I9vFkwTQNWNvAT4Epg1MJxp0YM+bgv+7AcgS2FpDyBXA2nSsas5570w3SToecD5VPK9/lbQ90dfTkhYCZx1VHojGR1LjMOpD5WZgH3ClrUSnYl9YB7wH7AYOGKfvBp6wtqrwgRKYH1dKeGMuNSOmK4yPNyVv4AKwqsLguAyAW4FvY3HX1AdkkmAaOFvT+FBR9m1jcvZcd/b6wPGUr7RxYtWRuSNUqZcavRqr4Ps/kotWbQB8BhwNDOi3AFKXPj5zOxDIkdYAvPD6GbgPeN+SDg9kyOSL953Pc5vduGr0DuBR4DGLNNSIKE0mzAG/2A5/LJlmttQ/LhBwSLpO0s5E/B+nnLX7mxb7O5MQc0W0kXSijp8JFGg5hvFDaz8vaWskGmmzkblERhTy3uui3fZ+VxBtXEvuFyYQvw5EYCsp4YLn7ZJ2BO9dRlrPBnq+KZ38yp2UdEVmnEYUcpLOl/RGYMzOgEI5EDta0MnnEKWkmZT2aQrASVolaV+UIUnSK5lVcsGgs4l2o4oXhe9Y0tMZNftVALxzvmid9gNj/ECv1qDTsxVpo6L+D1r25aqMHwXAG79R0mmjwjAz4EuZpfahtifp46hNTnb/IOmyxKpmr6LiKPBBy4SU2LXDc5+URFAgNd61KOIySrMAfgTut52+qC1PRkSd1ZL2R8l5vMmckHR1tGpxXz4IHI7oF3L+hKQtdZy2zgr4WVoPbIySc3/Q1APmgKdM5ua0kIK8d0+0Sj6XmAMeBr6xVLNstmPkU8YNkk5lHPALSZsbcNVJmpJ0NOrvlKRtbWa+yokLc77XAyebk7RX0uOS1jYc1IPcZODnzbG3jGO8pKwadUHScY/R5qCdEjf6AJHos2Mp5V8Bxcq2krWNnI6Pw2kBInWeumgAiihsLruvlOek4SsfulcArAD4nwD4G0hDAOnAi2GXAAAAAElFTkSuQmCC",
        ["save"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADb0lEQVR42u2ZPWgVQRDHf7vvkqBGiR+FnxEjaRQUG8VKBLXRQqws/AAbUWwFKysNaGcjCCKilZV9OgMRBEnEj06EoCYIwRhRBPPejc0srMd79/bu9j0NvIFh4b52/vO1M3NGRFjOZFnm1APQA1CRkhLvGI+rkABptwHUgIZuHoNqujbKfsAEplHjCV0DdgDrKrruDDCXuZZ2wgJO+FXADeAwsBYYrKj9BWAWeArcUeGLgxCRPDa6jojIc+kcPRORXbqXbSPTXxziQgPABLBffdV4QUiJYDZeABvPLT8CJ4GpQpbIQVfT9aZqqd4Bzae6NnSdE5EDum9SxQJOS2uAl8DOJufGIvAYeF3CCoPACY0n0fcbaolZ4BTwIsgSbbS/R7Xia8tZ4nYRX23Cm0RkXr/rLLCk64zu3TYm2p3EG4DVTQ4ggDeqsUQ1Fco15V/A20yKTlTjw8AjYGW7M8cGBFwrStXsaQlu5ByIVu/tBa7rM7XlWAsJcBzoy7NCFQAmgpCmTb01BIx4h1xUAHV935Rg630jD9gQsDkPbFJBa9tLVpN+wA4HWMLGLqddQF0C5jUb2YIV6grgNDCq79kAwNEA4FngfslS2NesqRJrScUsYfJSXOD7Xe/IipwRzrVcLreRs1glAHmatS38WmIJ3ikALl8vaKH3Xq+PAmc1LaYF07d0C4ATbBK4rFWqTw+Au8DBEiA6PlZxAn0CzqnwfRl+BZzRxqVI62i6NRcSYAz4APQDSxnu13u3/rfBlgva78C015xkybWj0/qsjTGeiQUA4KcKJi0Ec9cXgR8hARryjI1YUa4HtubUL67w26aNUuhZYLoBoK7Ti2OeS5kmpYMARzQe6jHOBFvFfJkCT4ArKuBvFS5RNnrtqD4jgSWIVHWhWfXZdmCMN0N6CJzXNFlXToELem8gwDXcXt80NReejfoDp2lgtwpRK1CgTWnaNNpV7StQTriM9U7fS1sqMWCwda3gYKvhjWCyQ6xG4DfcXlczshQeLbpyecIrAXwNmhYWaDb7t94908JlxAv4SeCQt2el4e6wiIxL92hc9/RlKD3cNV5qvKit4BYdscekr8Bn4Alwzxv+SuwfHAAbvYY8Fs0AX3L2rATA92ObMw6J0Z+kRaYdpuSfehu7syr70y+pUP/T+0/cA9AD8O/pDzkqKF5pUgnEAAAAAElFTkSuQmCC",
        ["scripts"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADbElEQVR42u2Zu2sUURSHvzuzIoZIMIqCT0RFo40KkRSiEhDRSsRGBA0IFoqgf4CFWKUSQexEm4AgQoSg4gMrCx9YRESLgNHCB0TQ+MDEzBybc+G67szcmZ3NJrAHDsPszr1z3ufc3xgRYTZTwCynlgLNpkqd602BNdJsBUL1XKxc5J0GiAqu/9eCOatQqC8uM4Tj6VDAOK7fBnQDXcCCAiHxAXgNPAJGq/YuEJAiWWz0OldE+kVkTMqhURHp071DDzlqcpYHbJK2AUPALr238Vs0iUOnAl4EThf2hKf1L6jVpkQkLsH6sYhEzl6H9D1BmR6wFukChtViZfcN68WXQA/wO2+pDTzCZ6eWvkY1PQMsBzap4EFZndj+t0M3jlNiOtZrEscJVrVltBPYUmQ68Hl4ZUKCiSaz0X1MCgdO86qmKb0uK9LdK55xmuT6EPimQgQJVja6RxswT58xTOMoYRLC5hdwHngMTKaUQft7B3AQON7sWShWaw8C/TnXPgG2Axs1nMJmjNPijAS+MWtzYRIYa7YHrNL7gQHgrcc+RvNkD7C5SLksUwFr8XXAPeCLpzAxsAJoLzORK3V20cXKeUPQzIQTmW8IRI7ApkzhyzhS3gfuABNVgsXAQuAosLZsq9ergBXmIbDP6aS1aEAHwfaZhErYMvpchQ8TONAK9a4Rh/kyqlC3rk/zwGpgVR0IRkMV6AVuZ+RAn4ZPmpJT9Rzu603i3cr1vMf+194MBZLm/NjBf14BN4BnwHhKUXiv93+mU4Eg5dD+EzgLXMohVOhhnFIVqCW8AN+Bw4pk5KEoBY8q9TyQ5ZWrKvwctX4vsFcPNMbDCGPAdeBNphIpkEVFr0MOpOJDEyKy3gGrTiqEkpe+ikhPFbzzHwceDWvYc/y1z38CRjQcKsApXRs5gLAPdwAnauSGdwhZgV4451qfcBp3QOAKsCRLiIRcEIVbCo8StrzdBZ46VsyiTkf5CPjoW1FqJO/nMhT4ARxRQUJHmKiKY70uApY6Nf2K02kjD44dFPBWBjKSC53eICIPPBPwnIN1tonIYIEkvqyFwNSDTlcjaKF6YyuwBpifgFiMAMecvgBwBjjg0dnHgZvANZ9ekOcLTdGByzRqlC7yiYkqGDEtf6IaY4LJMWPFjVKA1nfilgItBVoKlEZ/Abp5i6piX2QzAAAAAElFTkSuQmCC",
        ["search"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAESklEQVR42u2ZS4scVRTH/9U1IfERjZiFRgwtMgYlEhVRosaFTggRXAhZiInZCG78AO4DwQ9gNgqBEAcEQVFkMFsVBI0EXySB+FhEo3HGxNEEM+mu+rk5B46Xqp6u7hp0sC9cbnV133vO/7zP7QzQah4drfIxATAB8H8HMNXSOVky4yCZ/xkAzmzZkLlOm2CmxjA9jHlJ2iRpt6RpSZsl3S6pL+mcpJ8knZV0TNK3YU/WCgig6czC8wzwBvAHy48rwBywJ5zRGYH+P2bTDbmtm4DXK5gsgQLo2yzsXTqOAhsqBLKiAJz5e4FTxogz6cz3gKvAkq298D323LPnT4GtydmNZzZkLeT2Oi1pzta+pDw48qCQXNhvffQkrZH0jaSdks6HiNUskgwBwB32TmP+LmN+yt572PxT0ieSvpe0IOlmSV1J2yXdFBj03/sZb0p6zuiUbTtxFmz0qKm+F0zGxyHgHuCaZP9aYAtwsGafm9eLo5rSsHa/IzhnGZx1CXihYs+aCmb2AIsJCD/vNHBdIrDWnDgD3kkk5utLIRx2Kohn4TsBz5omygREEbQw1RYAZ2YDcKlC7W81iOWZaUXAa4kp+vqx0WqkhUFfOmNPBWm55K4A9xuhvEEYzoBp4JcgjDKE4G1NE1xniEr1yRBGC3v+SNLphjVNYWeekXQiiUqFRaRbQ9hurZzeYmsZmD0l6S+L7eUIBeCXCf2sglZrANYnpbEkLRrRvGnUtvlbjaS7TRPaMADmEwlK0vVJNdq0DF9fw+hCmyZEAqATDu5aKVA0IRZ86e6Ehq9nVsIHvg7O5mXFDkl31HRgg2iV1js8XAPsbJsACluPBdt1JjZKej5pTpaTvDv8Pmt6PCp5oXdc0smmTjxsxns/SWIlcBnYFWJ8PiD+e3bdDlwIpYhnYoCX287EMaE8bnVPP6llfgf2Jszmti9PmHkaOJfsdxA/ALeFfa0B8FpmLfCeEVtKiHuH9VDNGQ8Ar1aUIrGD+xl4dBQNDNMP5Gan90n6QNItST/gNn5B0meSPpf0q/UDD5rDbkwyb9znzdBFSc9I+tDO7rfpA25KO0NhF83p6jINfa+inqJCK/PAI03qoVFuI2aA7xITiLOs+C4+k1ShqTOfDyDytm8lXCqbgXcrGPJGvh8+p9r5whqkvRUa8PUi8NgwPjHKTUCUyi7gbXPCQeMScBJ4Bbg27N9vAMuKyDQfQGTj3krUZVUfWyU9YdVkV9IN5tQ/2jxuczEEBkJiO2ylCUlym5c0I+mrEEzGvplLTSqvaORvDB1YnfaieeyrMCP3kTnrl6ta1rFvp8sgUdfKkk1/75IrKyTo4XjWPrsmytDodCWtk3Q51GKtX68Xgbms5n3d6Btjs8bckYSvWesfqu+Nxr1cbXG6ee0GTgALwAFgXZ35jOPEK/mPUWkayIMpjnW1+G+BiObIagIw+ZdyAmACYAJgFY2/AeJ9McnCVKlxAAAAAElFTkSuQmCC",
        ["server"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAEOElEQVR42u2aT4wURRTGf9UzCCrLggnBf4kIaAyiNzABMR4ENXIxRuPZg168wIGbkXA1aPTmHj3ABRL8k4ghRk0w0bgao1ERJWrQ6AElgLvA7mw/L18llbK6pnt2ejaEraTSsz3dVe/V++q976tZZ2Zcza3gKm+LDiw6cK070G3orFNvs5l6OSwHCg1WLhBCyvk44Ae4EXgWeAC4E1jWksGXgV+Az4FDwHRfJ8ysqjtd15vZcRt9O2ZmayNb/tddRSUuhMPbgQ+Bu4JVaLt0u8CGk8AO4A/dL+tEwAV9QqsxE61OaWazZtZrMQJ+zonIpr4R8Ji7B5gEro+yj9XIRHMNI+WATnTPr/YUsBn4MbUfikwI12vzlgnj/wGOACcqDOooQdTtnUwCGQPWRbZls5D3cGP0knfkd+Bp4AtgObAbeFnfF8BF/T1ZIwpOz2wD9gI3RRF2gS3vp/ZALo1elygwBfA18Jm+P6909wJws547DLzWcOOeAO4GnhP8YruWDpNKuCgbdaNxuqOkNbnJpiMIeMMfBB4FPlZBex5YrZXrAM8AV4Ava1RvP+Y24CnN101E/lLlAJks9ATwHtCrGPQnbbBbWqwJflEeB47p81y/CPhVOaVsszKROp0wmyNjTSBRJoiiTwpnZUtt3PlNdBqY0DNXMoamFqAYAP9xipzRvTeBX2XTXB0IhTC6TaHbBMxWTNQGnS6BJcA3wGPAn5WkrgaZu9/M3lkAMnfUzDYNSubiQrMEeFgFZYPohbVA4qaBn4HvgE+UQFxuLlfjXKiTwt6IWt+5uzUxGbbliSo9rDYD/JuZu7EDfgVuBV4C7gNW6b02INQDzgHfAvu1ebu6P7Aie8jMTi/AJj5lZtsH3cR+5e8FPgXGAyyOIo16G86JunxftR+KTOZZIVY5rhB21ItA3llQuOLuGvTwPT9PT3A9IMqSFFKpCHhPt+h0wBtfV5H5QtRpyHniIhmOs1n6ohYXIlBklqDQTqH9SCx0ezSpl4fnNVk/ZzuKchUS0FHOZN0s5Mv12ohgecJ1RopsUpJzN7AvYI5nRLF/y/Cl0EgnyfiGrmUAbT/3usi2WhEoKhTZV4LWUuACcFCKzNPqo+JPTdoP4jwvBnCKYT00FTSm66yuK4Abgu83DJh97hgky+UiMJVQZAZsBfYAbwFrJODHA4jtBN5WFOb6cRnZsAt4JKPIpgZRZLuAdysUmT/H7M5DAzdRZDuB46kslDsXOgn8neDh3uNlGUrR9CS7TIzjI3pW4irJjfopstf1zGwipZLB7HwVmSnyBfCqTqy7qYWpohIet2M6gduh+70RUQkPyw+AJ3Uqkd5LNcjcKjM7YGYXR0jkLpjZK5p7KIrMH++tUVFp6weOS4LLX6oNDEORucqzeVr/ealfJW+kyIpgNayFvWDBYtX+kc8t/q/EogPXuAP/AZs9hc7ZiwxSAAAAAElFTkSuQmCC",
        ["settings"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAFEUlEQVR42tWa36tVRRTHP3vvc++xH1cisfAhb0ok9suSqKh7TYkILaJeCglfegqC8KHoP+hBKunVh9BAEq/cIAiCCoMsrB4MC6FIUFPLSOqYN673/Pj2siaGaf+YfX5cuQPD3mfPzJq1Zmat9Z21TiKJpVxSlnhpjHhx3AL1rC4ZAdIcptNRCDFsARJAxuhtwF32/XvgZNBnOEXSMGtiz12SfpHUlrQg6YykN4I+Q6nDZD6154sqLjuCvgPXpIYZTaz2Agsm7/f1wFfAeqALZNbm3n8ApoA5j07iKbqjo9hjltZQSgVK6JRUwDJjchuwzr5lntCZfbsD2Gp9l3k0Q7qK5S1mB5zSTQA7gCeAeeAw8AXwI9ABVgEfAvcbEyEDbhe+BZ4GfgPGgNuBaWALcA3wMfAecDlG4asEcNu7CtgPbA7a54BPgZ+MiYdswqTIZljbURN+HfAYcF3Q7zDwgglJmRCxAswCz9hK+2c/K2Cw1PDl9OkGutAADgHPDSKA2741wM8lDHe9M5tF6lTXGE08XQnbAdYCZ8qOUowjW+6tSp6Q/TjDrELYzHZ7YhAr5CQ+CbTqmLZBfavVFnC66gjFmKrLwN7AB4yyuKP1rs09kB9w7XuBv2vgGN9HqAYadQp+CdgXw2MaQTADzgEnIhFlx4PSzpG5350IwVMDf2c9B9gXGk08ZVoBrI4wkzKap4BvgO+s/wbgAeDWChpuhydtzpbR6xYKUoEqkbRZ0mcGxrqqLgclTebQnJR0KGK8m+MTSZsKeCpFo67jRkkzki4ZwV7JpB17HvDoNAx1pvbuaDsh2iX03Fwt42FjkRBFzL/uMaXgvWjFTtsqJx7DBAIlktZKOhuxo+3g/bU8IcIJkDQtad4b2KvY8nD1x0rwu2ubjVgYtxNOkHlJDwe85lqhJ4Em0DYFSiK8KgbQEg8GFEGIBDgSjC0zJA3jpWlw3cdo/wngO6kb+nRYnRp92306uBUBVspFlr/XjCC4fhsKAF+4WwLuC8bGOLgUuBDuXJrDyPvAr7ZlnYoj4ZdpYKWNaRT4nA5wE/BIDdTaAcaB88CB/wleYIWeknQi0gr57ftyzGgWmNH9NWnKeNlWZYVCIZZL2inpuOqVGUmrB3Bkfjku6RVJE0V+oOhC4+vAzcCrVnsREDzxoMQxO6/3AA8aRKiCI26OXcDb3rnP1cuqG9kYsGCW6XNT1CohOiUYq1OBvxztY3bJb9n5b/dzI5OHLMdz4kBlADGM+SjyBihv3LiHYAe60PRs5e8MglUxkekQTsdcNXvA3cC9MWY2jbTxL3sMLUbJgJdifEVMYGulKeW1i5y7mLP7wx/97oBb7VvsPC52aVpAjbKdjwmJnDNFSnLOfy8IyqY14EfROHeHXjDvO1BYJTE7/I7HvIKIdMNqnXxb3jh5c2bAbuBiZSAhImGRSmpKeiu4ZHQlfSBpu6THJe2JuKS4tj02ZrvR6AYQ4k1J4zZ3Mqz8AOZNtwI3AjMWoPWP40Hg2QJz65zYLPB8AL+nLQ56EfjIIthDTTElFZmZpr1vkfSPrWg3WPmupDlJj1rfZkWmJioVldbA436oJQuiyVfs2xHga8+DOmV1Hv0o8KX1vRJ47JCuFjvJ51Zzk6S/cs7/n5KmrmaOrE6adQrYacEsGTLdbfmzoaZZkxH8VyL1ArRrjNlT3rVwqAHiZER/9shyrqJZjevpVRfAT8syytxCYxESFSMt/wLvsimzZYo4kwAAAABJRU5ErkJggg==",
        ["shield"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAELklEQVR42u2aXYgWVRiAnznfFxqCu4gIkkiQWgkhq8LSRd54IZQiZoJUIER3mbf+oCKKetF1dFFeKCgRhIiQspJSEkFkSBSWltofeLFiSP5+O/N68x56O8x8c+Znd1vwhcPMznfm/f89s4mIMJXBMcXhsQCTDd1xVk6i9wJkU0WAjl7THFqS8/x/I4ALGJ8LPKX3fwI3gn3ZZAuQKDNpwNBK4BVgFbBYn/0AjACfAZ/nWCxT61RnokYdcEq0Z54NAm8AG4EhYEYglNf6HeA74GPgGPC3wfGEKiMbLwFCjU9XZjcCrwOzzd6eCmmDOFUmPYwCR1WYi8D9OhaJFSAxCOcBa4E16iYWMt2bFOARXWH6Pg2cBE4Af+XQLAYRKVtOr4Mi8p6IXJV/IdVVF8aC939VGgMB7cJVxnyi1yERuRQQ7kl70FOcHn4UkSUBD7krxoVmauA9kxOUbYPFfwVYCvxTt5XwBeltw7xryPyYBnPahx+ntBYCbwW8VBLAB+LLTfJ0oN2uMtOJSJeZ0qZPUigUIDEEZkZqvUxIBxwGNgOnSnD6TDUYZLfoLJSY4LlgArcI0oL7zPy92+B/UkRGcvZLQOtCDj//Wa7FPuga8EDvxRQvB+wE9qoWpwH3gCNG2/0s0XgeKCOQAXuAFcCrwC/G3F1gN7DfFLiH+tu6Mv+OggYu5OvAseDdZ0XkJ/1tlz7rKD5fmA70cR9L69syF+o2sIAP8ut6nabPfgbeBIaB901L4Puog8C2voE5QRZINUh/E5EXjKZdgMcZXPtNcGclLUaUBVwfrScFk1UYP/OB49r7p8bXXYBvH7Aj2BNbmQsbOxcR4HdKil2qlfpTvabm3a4ycVAzUVqxkt8u4zMG2WhJtuhoi/CctsQLzGDS0wy0zcRBjOaTgHatNOpN9kdEuvOafh44o3PCHOADdZusgttYWr+XpvKIOWBdhbY4NUF639zXhdVlc0FMOz1bU+WMCk2bCzRXJ13eBp4GbjWtxKPA+QqHUy5whaTmTHC2jPkYAfzvH0bPqM3B91GHYniMTWlfAJc046TjyHyqNC4CX7ZxuOuHkJtqBcbRChbvRxoD3TK3jQli78fT1S+Hg0Btcx52qvmVxtLSxrmQn1Nf1IDuBO1GG9pP9HBrGPg+NuZcRe18DWxp+cjcjqLvKPMu2lUjDrbs6uh1q5kJmhQqO3K+q7i7VXiqKoBta7cH7W9WkfExU723xJ7ENRUgbDM2ichdw8hY5CmcF/aWiGwIrDshAiTG1C+JyFcBg2lgEe8q9jjynIgsq+M2bQhAjsk3icj5CAuMGK3XcpuqzVxMJvPlfwBYDrwGrAdm6Z6bwCc69HwD3G3rU1MbAvhi5wcbDwPAIhXsspmu/PyQtlHV2xKg6CsObX4PmwgBiiYrmYofupmI9vvx/0pMNjwC6bD92mjsQwgAAAAASUVORK5CYII=",
        ["shop"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAEgklEQVR42u2aS4scVRTHf1XdHUfRGTHOTB6CBkQRBMX3gzhiRMSNwQeIuNFPoC7yGRINqHtXunGjWYioCyNRI0FciRBGnYCRIBqNMTOKk+6q4+Z/4VDU41Z1t+PAHLjc6apT555z73nfScyMzQwpmxy2BNho6E+RdqIRIN8sAvQ0Z4AV1jI9/98K0HMMzgALevYncK4EZ/xjnpAbTdxu7wP2A9cDNwLbgDPA58AR4HjJN93BzMYdieYZMztoZmtWDefN7FXh+m87j0mcQDDW94HH9Oyidneg3yPN2zR/ADwuw7aNPIFU8wHtcKYRYKhhJe8PFGh0GuMw35MK3C+1ycxsJObOmdnzZnaLxgtSHxNOZmYXzOwe0ehthAADzYfF2LrmVTNbKsF/yNlHwD1UoNV6pGNE8Fwucbf0OOjyW8AxueiBRh84CrwdNFdjl6OV/hepRCqmc/nyFNhZiLifOMMdaowK74Lx79KcuQ1JphXIUpcOXAHMafevcgwBLAI3OEHDt5kCm8edB+5QnDgPrJWsNZFAFgheDbwI3CfmF4DLXZqQiIn1ktPNgUuEH3BHwv8VOA18CbyhqB0nRKS3wcz2mdmyTR9OyuCJ8U5NJxDC/a3AR1KPoXYnKck4vYGWPa/Dz13w+xl4FPimKeWIUaGB8pc7pce9Kaf4I6nkV1LVrKsXCu/uFfMWwXyMQVmEYzHgLuDugtG3EiB89GSEMQUVSBp2LBNOTA6UA0818RkTB25v8AhBt31wq6sXcmdDVsN8CtzW9QTCTg7k9qqIhF0/DixJ2MM1ArwinAeBE+40qk7/SvGQVQrRkGVeY2anXCZZhJC8LRXqgxU9zzXMzH4oyY08DStkrSY6u+uy1rRB/3cCsxUn4I//b6lHX3hnnJ4H+/hRJ94X7lqE/c2KB7qoEMAOJ0BdGXmdYzQHfirQToFv3fsc2BPhlebEQyWvMQIMagw4ca7W47wGfOeYXQbedPgmH19noLnWXqzDa0rmFp37G9S0UJ5TDnNaz74Wg0ti5Bjwh/NCe4BnCzSKGzPSBi90yUZzZwNE+Ot54BDwjEsHfgfeK0T0YBcHlRjG1AE76hpjaY0LTZuOz73LgaeBl/V76Ir4GTE/FN2XFKAsgi6u3ih3pTUudM7MvqhxdR5y9/e7ZrbXzBYKdB8ws3cqvimD0Az4zMxmq1xpnQ1cWuNCq3YrB54AHgZ+UZGyLj2/WYWQj8QxNOfEy4VYGwhubRX4rUWSFlRyJMFnazLNNnBWvJTykVYIkAJ/ASsdOst9FxMyN6wl82HNUy5QWmwcCM8/db+tZbcuNAB6HYp1c2sereO1qqDxAedj4JFxWh8dIBROH6pdmVSpUF1FFlKFm9RZ3u6ONZkS4+Z2+yywV1G8MvVOI47xpBqxK/qdVtS2k2gQB/rfa83lJvWNqYnDhcR2tVT2A9fKJU4SVpWxHgFeV2ul8TKkbV8I4DLVq/Pq80zihuSiVOYE8E+b5lbb+4HepO+4xl2jywVHEhlJuxhw6wuPZOtfDbYE2BJgc8O/W8N49kjfEy8AAAAASUVORK5CYII=",
        ["skull"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAEm0lEQVR42u2Zz4sdRRDHPzNvFiWuRmNM4gbjbw2ygiCJIEbJKgiKGslBL+bgURBUPHgwXgT1X/AgihrFk+JJWMWEiCKBCF6CB38TCbqrQddE9r2Zr5dqKNr5+d484sIWDPPedHdNdVfX91vVk0hiLUvKGpf1CZxryaaoO4n+6/8+gcQ8mtg1itpnbBICir4mlPSAQsHwLkaNM6b3CSQlW+MOYA7YCVzrPDwCvgVOACeBzxv0TH0LDYDcfm8DDgCPAtcAGxvGnga+Aw4BbwG/lehsL5K6XqndN0p6StKS/iurkobRtVrS75SkJyRtiHS3vroaP7D7LklHnSGFpJHdC1VLaM+j54uS5qN39D6BoHjBrfqwweAmKUyHJP1iC9PJE22DOCDGzcAisNUCsy8YDrq+BxaAHyy41QcThz6XAW+a8XnPHJKZzquB14ALHJ9MNIGgoAAOArfYag2mlNaMzANP2jvTSXkgbJ1bgS/M8KQmTUjagl9F/8Lup4A9Brepe97ZA2HgAZcKJBWGtCGkpv7B2DngoTYE1yaIZ4GfgEtKjAlG/Aj8CVwFXFjh/tw8+JcF68XAjhJdwaCvgN2N5FYDUYnd95ZAZfi/JOlBSedJmpG0RdJ7UR//+x1JmyVlNmafpOWS/oEMr4hs6cQDAfefq8Dvs5Lurhi3aP1yZ9hiBUndY7rKFmlf0wTawOiVUTwU5u5PgU+irRLymZdd37AFXnLbyO/5j4EjprOIttR1TbGatkzcygLxG2srSqB32cVBaob/XoE6A9NVJlv7ILIzEeSFMfNmWOIMTW2ClztECUZuszbfNzEd8xXvnuljAqcryG0P8ICrsApgCGww0gveCx583tqGrr+Ah62OKLNneZJ0OiRUj9Wg0IqkpyXtlLRd0l2SDteg0GHrM2djnpH0dwUKFZIeaUru6nggJFPXWyU1qOGBP4BfgRvd3k5L9nvq4mdLCbd4GQI3WGI3EZGlwNfATRX075GlaNiacXtesTAyItvVxMRpyzT67QjmYpRShDp1+nwxP6iYZGrlZqONbZO5HcCX5vZpHojlpvtn4DZL6iZO5jLLhV5xmD6NQyq5uHrRjB/UGd+2qE/sSiV9aAgxUv8SSstDLiVJ+iopAyJtB953wZXUrKT3cFGSRpch2hFgv7F2u7OiDkV9WI3Nkj6wRC1vWbjXSdDzrqSLmpK3cT0QJ2uzwDE7gYsxf8USvVngThvzmXHF7cClbsXD2BNW9Z1tCtpJT+bCC1eNaMr44FngVXt2zIzda/Xu41a0FxGEDl1epWkfLRauNvZ7OHjhqOktgOPAP+7Y5LiLDZUc9qpDXT02noej87wi0M+3dpnxcmOSGvzPuxo/jgdkY4aWKcpxRRwLAjZVoJIcpyTAkunMSr4r9O6BEGBv2MszFxMj4D7Tu8nYdLcV8Clwv/UZ2pjMdLwe6Z7q6bS/XrCUOpYzEcSO7FksK5IOTmLDuB84PFosAPcayeG8IrcdMhcHYdxJ4CODXMZBoD4+MaVjub1HHZMe0AZITbsGnwv8nHP8kY+O56K9fnbNek6HWf9Svz6BNSb/AhhB5yD63IljAAAAAElFTkSuQmCC",
        ["sliders"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAEeElEQVR42u2aX4gVVRzHP3Pv3b2bua0V0V8DFSqjwl5UEMFQy3qr9KGQCGrBBx+s7LnegigKeggqeiiiIoKgHiyE6B9ERmlosW66axQmaLQha+7evd9evgPHcWbuzJ311tI9cDh3jzPn/P5+f99zxkgSC7nVWOCtr0BfgYqt0eP9IhstAtqA3LtfsIcoVLPQSYWookQvPdAGLgVuB4aBn4FDgSK6UAo0SuZKG5gLBIrcHwGeAK4FmsBJ4GtgF/BLQolG4LFW7m6SLlSPgvElZbdJSav8XJSzTmovkgN3AmuAekEPHAXeA/62RW8GvgCW2KL1IO7lv18DRgMvbAbWAvuAPd14oOFxm6RplW8vBGvt8lwr5bmWpLakCUlX+vm7gj3PSNqakOmc3im2NwNDwGngbIE+7fjfEuTNOls1ykCmCLjMnoo9PgT86VzZ2E0Sx5uN+/fikuBwNIDM3wPcPy8APE4DJ/z7kJ9fEqxFhgEyFWj5hVeBEWBDQcSSBXg2iOcPgZ32TC0hSJwTB4Ex//u7wFJgE/CZZYiy0KhoIatlWSClzaUUqTeB7cCMBY49EhtlDfBNotjVMrxWCkajTjCWAZvx75p/L5P0TkoSH5P0UM770XzAaBFuM5czFxaoO4DVwOXAD8CXwGSVSlxFgXDTxcAVxv7jKSGQFw6NjtW2ogK1QNh2Qvi66cEWYAXwF3AAeBH4NqFkZGHjAlYLEjkPFNpVcyAtJyJJyyV9klHITkoaTXmnCiXpOgeWAtcbj48H4fAU8HQK6sy6AE0A64HfgndWOv6LksJjfr+0B+oe10k6Yqv+KOkWzzcl7Zc0l0ERZjxuDdbcKWmqJCUZk7Q6IVMhKhFb8z5guanESmCb528DrrNl09aoO343BHOjwCWmHK0OfdaAcANwf97xt+yZOEaLgYKFrZlCG4oiXGiM0of6eLP3gSOGyTHgA8//ZLLVzkCJmIocCOZeMUo1jUad+hBw2NQ8E63KJPFkIiFfBnYEwkaB8INWcL15TgynPUviIjA6LOmjjOQ7IemBRPL9azDaqZA9DtztQnYa+A54Htjfi0L2v6AS803m1vp6JSRz3bce0GkkrZD0VgadfrAXdLrKgWYQeBu41wWqljjQyOfeT7s50GQpEG8+AjzmDYre4h30kXLcwm33ieyslYkS9aLhC66NwBngYjPc+Ej5HDCVWQwzXDPgcbe6a3uCEHg951plztcqU+ZdmMWG7cmETOf0Rob14zC4NeAlgwXDpw4sAy6yRa/JuVaJC2DTiR2fj2d9U7EIuCmA2/NObrUM7I3nvzLvGfYmnfoij99baVLqQXIvAX845AD2es8Rj/vyLoDzckDmIw8DV9kCRcjfjGP+V6+xCfg4xTjh1eJe4B57cMB7Xu2a8oY9GZXJgfm63K27P5OTLxOSbkzAbuHeCUbj8h9RnnYnIfBRYLev1weBU8DnRpyQJIZ7ymvpv/CFBifqKsf3ePCBo9glVv8TU/VPTMmPfO2qi0b9/2rQV6CvwMJu/wAQn8MWHOnH7QAAAABJRU5ErkJggg==",
        ["star"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADiUlEQVR42u2ZzYtcRRTFf1XzeuJC/MhEAkYMRo2bASELGQVF/wGzEcnCRRQGF0FEJS4UXfjPuDa6V1ExIAgiBpyFoKAbExQcIcl0v+PmFF6a1x/vdb9MD3RB8V7Xq7r3nqpb956qTpI4yiVzxMsawBrAgqXqUfYGkPwuYHSUAKQGg5OBrDyAYuhTwAW3fQx81weItOQ8kFy3gc+B426/DrwA/BRcaiU3sYAa+MjG33I94Tat8gpkG78DfBNWI874M8DV0Hclw+j7lquxlUnAe8HVVsqFKs/o8651g5HyPnjOEapaJQACBsAucLcNTGN6Rv626746rD2QxmoF3AbOAV/buDwBpNz3WeB7YBMYhm+tN3lu0W/Dxia7yMjKb/r3ZeDYDOAAdwFvecxNyxgFt6usKy8jkaUQGmM5BZx2fRh4DHjJffOMiRDwMrAP/AL8Bvzq+nuDrqnJbx4XqoDzDo9ngQeBLeB+4L4l7aG/gb+AG8AfwB7wLfDJLA41CUCJ0yeBK6YFk8qBn4OWRs8z7irwIvDnpNyRpzBJgNds/NCD6+CvCtFn0GHWByEaaUx2ed8BXp3m7tWUsIhdpQjsk7k2Jbdbbtuaxp/yDACfhlmuuXOldoitgc9C29wASiL6Eng7xPw7cYWhoO8d4KsJ5wv3lqbVDT8v6f8yUn8lyr40ZkNjnQUASZWfu5KGVlL3YHxt2UPriroXApAkZb9flHQ7KFym8bLsi9aVrXthAOMr8YqkgyWCKDIOLHuume8CAEkDPy9I2l+COxW32bfMqGOu2paNFi5TmU1uO7zlBcJlBn40mx0FstjLeaCE0m3TjGWVk5aptqe13DFrnjaZW/R4WMYet0z6BlD6P2o3Gi4BwNCyznSxqS2Akg0fmZbeO2TezjJzh+vCzaAsz3FHVM+gICkAGLRd1dzBX08EAGlCZCnfsmuaMrsRwFaftxIpUOymFSgcvrT94JPceb/H24m6wYYznpx2drVIGoVUPe0kNAwJ6SC8X5P0uqTNMPaY265NGFNk7cxD4Lpm4iL0CUn/NlCJnyVdlnRPGJMDj0LSvZLelbTXwED/kXS2TwBFcCXpzTCD1yV9IOlUA1gmtD0k6UNJNwKJe8N9NvqkErE8CTwOfOHr83JEHU2JOsnn7aF/P+CryL2wTw7ldjq15DB5WVftiwCIx0wdloy0/qd+DWANYA3gUMt/DQfkTXBGrIgAAAAASUVORK5CYII=",
        ["stop"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAACEUlEQVR42u2ZMWsbQRCFv92TiCFVjINTBByICxFBDCakjIs0SpufkDb/J3WqpAmosjqlDNilTYgbQVSKGLlIKd1Nmlk4hCPt3e0eHOzAciuhm6c3M3s7+86ICF02S8ctEUgEEoGOW6/h/UZHExMdrRIwQAbkQBEgCD31VZmIqbGRmQ2gx8CjGpkQ4A74s8V38Aw4gB7wEXgNDIAjXU9SwU8OzIEb4AL4pN/ZSlkVEd9h9ToQkamEt3MROd7A2jl8S8hF5Q3wTctmrRG3NRezW7yF+siABfAe+OGdCQ+WRiPyUEQmGq1VhAys9TpRLKvYW/+f9VwnBTAC3uk8i7QnFYox0nkvxEbmauyVXvMAz/5tC7uMJU0JWK31PeCkBBTLnO+XwAPFNiFaiafAqc4z4rc2Q+CJT8B8CeTAyjetgYjYkM2clOqzDfPuj2yN+kztdCKQCCQCiUAikAi0TUACqA9VrAjdSiz1AB67mXO+54rZmIA7r/4FZi1kwkV+ppg7z8U+GXD9/1VLDZ0Brn1lHx8Ca/3dV9Vv+nVVNI92vQ9cAl8UcxVKmXOpHAJT4FA/54FklUz9LIC3wM+QssqmsPVcRMYRZJVxTGFrMxMAH4Az4AXwTKNYVVr8DfwCvgOf78GIJu6WH3kHwH7NEloCt//xG41AWRJfB1jMjXyZhu+JO/uCIwh4auYSgUQgEeg+gX/QvXmVMYCw2gAAAABJRU5ErkJggg==",
        ["sun"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAEr0lEQVR42u2ZTYgcRRTHf90zuutHVtcVFcWDUU/iRXLQi4KLisYlIB5M8GIOicegiOjZg4KS5OJBTdSDHwGj0RDRSFbUwxLM6sGDJwPCLhtxw2wwWb+m++/lFTzbrpnqnVnjyhYU011d9X9Vr9579X81mSTWcslZ42V9Af/nBWSR5zWzAEWe//MLyKzeA3wEfADc7dqHK2zIYTQHSuA6YAa43trngNuBedfnvO1AihbHgQmbaGnv40PCHmgBudlzK9H+czdGidj5ai6gtMkXfTRWVsxEPcwmq2CXw15AEDAG7ANmgV1uYlmN5k8C0679mLVllZ3w708Y9ivAhmSTktSv5pLakvbq7+Ula88q/cP7NZK2W73aYVX7tiXtqWDvltSq6f+P2m/yYTIjkr4y8F8llfb8tH1vRcb1agtjnjGs0rAl6XNJF/bASl6A19oWSedMwLKkrqQT9q3t+rcjmstr+iHpG8NaNuyzkqYiO7aiBXigR50gSdrhvmcVbU1IusHqRM1OBMydDu+cpG2pk5fU6CALDncfMAWcAN6occaHgAeAW4Fr7ds88B3wMfB+zZjHgE3Ah8DRGmcfyInrdsJrM2h0TNKbkgrFSyHpNUmX1IynieZXsgOhtCrxXsDFwGHjPAK6FqKzyjnQtrYjwMPAb/buw3nRjDL217ivsZD5smm46yJUXSndDu2JRJmsRu6KdiBGuoJ9tk3TdwGf2c6kMM5AKwpjrF84rJjtRwlguw9tuNJIWQb8CfzgTt/wu9Vwij54XgFd4ALgEVuAx8yBjYYl4DSw2MSEwpZuljQraVFSR9KCpHfsVA19rpD0tXPQ1NK13+OSxp3cqyQdkHTKZC7aWbM5dqj1sv2ZiPCdrt9GSXMrWEDoO2cYAW9HpP9MzBfyAVPFYaeeMf/5vQkbzcz+nzN2eBpYAk4B7wKHnKAlYGGAyS8AZ5zcQ8ABk7VksmeB521OWYoTB40cAY5XnPikc7gW0DEBm0xA3iCvyO0077g84Cdz7BvNyatOrCY5cWoYnQQ+dSE0NYyWRkumBwmjeYKWfPUCgsBp4G0nRH0mH3DfsrEhrPoEqSq3HBYXCjw+VM+DPnFR4w8LlYXVrrWFctTGBC7kMRvNZ1Ay52PzBkn7LX7HSkfS69b3XydzwXzuBx40591fY6N3AFuAO4GbzPl/BL40ujxTM2Y7cJtdhK0KnQ5a2ebSPkl6vJIeeu2NS7rZDqrxGqxYQrO1yU6k2jyS7pX0SyWlnKlJKVuVd59CthJSyjOSJiO5duOTOBxqI8BTwKXG4Uctdh+uic9FhNNX28OYg4Y1athjJmskdnit5GKrsPtNTFAG7AZetOeixlcustRzysZU75AKe38B2GvPo/ZtPjmxSTChECUul/SqpG8l7Ypcl/hrmIPOtt+TNNqjP5KeNOx9ki5LuVIZJKUsahJz/+0WowlBo8tGN76vOZg8RqtpSpk3vJXOTUArwk1UYZVKkOUvgoum97VtmtFe1dh8L78JlKRI4EilCxqr+v9Ais11rIZd+7lnWjhArpGtwh/dQdOTwLPAWYsyxxqdsOdxAUk0eK38zVqu/826/k/9+gJWt/wF96jdjnNH6h4AAAAASUVORK5CYII=",
        ["sword"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADZUlEQVR42u1aTWsUQRB9M7uJEFQ0YlCioIIxKiiigl+giOBNFL0pXvxC1JPgxaNevASD+As86sEQPfkfjEiMkIiYHPQggreN+zHPg1VQNDOz80VmVrahmJ3uYfq96lfd1T3rkUQvFx89XvoE+gTCiyfWswQoVutVAqsEfKcbxqoRqMv1LIBXAM4ACOLk5FdQ+wAwCuA8gCkhESmnqkooANAGMATgihBj2EhUlUBdjAA2AhgQUpGaq4p8agJ00NR1kgRN2cB9Ab4sdQ3T3gTQqioB1bZ6+SCAYQAnHAKsIgH1+iiAhwCOyO/VErxtwffHPM8qEFCttwFcBjAJYEPEagxDoDIj4An4OwCeOYHqheRBLdMWlE2gbsBPGk/H5TxNZ5ErhYAnfbUA3BXPI2pxSkPAX0ECLQA3AUwI8KALeMW2VHYyVxewtwA8l1W1W99KrgFgxtSFhDqZ1TySNTEvon1Aft8mGfBf6bB7acv1hbzHj+gDecC7dX7E/Q2STSGQBvx7kuu7YckDfpjkA5KPSY5IXd25XhfwNCMQV/TZDyR3xDgrMwH16maSM6bjOZJ7pG3QgG9lkM0nkuPyjlrRI6CafmQ8ph1/JblP2q+RXM4gm1mSYxGSDLV6jg2HXjVX3w7gpdh92dcywUzXknd8BHAJwILJkxJs/9ONgM444yS/OfJwPR2k9PwuJ34SWZYg1qE9SvK7Az4wlhT8XFrZFDGNakfHSP5I4XEtGtyfSe7OCj4PATvbnCK5mIKEjtYCyf1ZZFMUAUviXkIC2j5Pcm8ezxc5AsdJfklAoBMCvpbTgZkJaMeHSC4lAK9tiyR3OmtKLsuSjeqZ5QGZ87fKvReyVjDkfl1sdpn6GDjb7HPYeL4TI5ewdeI3yZNJ8pyiJaTgt0m+YqdDKxWd39/KAhVG4qdJO7yVIqAdTUSAtwBfS5CPmQBvO9fpIgLZT/nRAQA2RexR25LDTMtxSRPAPIBzAGYldpryHACMrHQMqIROk2yItzsiG83jp0iuNc/rAjXupN8ByQtlrAOeSZfd8sbsoGohU+4Wkk9JviN5tYwghtmfguRFyWV+kXxCck0MKFs3VITn1byMX+r1UHZAtL3s1EedgOgpXK3bsXliIDn+amA3HZ4T6EnIo2wC/Q/dfQL/A4G/0VF81xTk888AAAAASUVORK5CYII=",
        ["target"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAEPklEQVR42u2Zy6tXVRTHP+f3+5WkaReblELNxaSISCowEhw4qAh6kD2ggsr8CyobNHAeQQ+QyHxkcyV6TgujSZhggwihUnv4ukLqvefTZB1YbM69P3/3np/dGx7YnHP2Y621917f9di7UlnMT49F/lydwP99Ar1x8+iNmXYdZWx8BmOcQA2sBgR+W0w7UMX7eeAr4Gvg2aKtO2Yd+4E+MA2sAX6If4ApYC1wNPVZkDtQBc2bQtCLUQahTr2FioEGsFPxfz50vxFYYDL6lGP+8x0YJEFWAI8BO9Ju9OJ7B/Bo9GlA3p83d3WupVJ78b1WfU897vDnd/VtdU2M7QWtOckxH+Gb7xfUk4WQU+p0vPN3fk6qz81Ac6wTaBjdoO5pEfrSLKt/qWUyu4LWnCYxqhmtkt7uBp4Ik9gr7Pxp4DhwJupWADcDNyRQZxzsB56O+jq1d46BRue3qXWsaJ1W9IT6mnqPOpHGTaj3qa+rf0Tf6bRjtbq14NG5CjWE71TPBdNGCNVDCZh5TCnQWvX7YhJ10Lxj1EnMBQOfFMxVf1RXRfs1al8dFKUfbair1SMtdPZ2DeIqGDdlpXqqWP2/1Lui/2AIEKvog7o+aOVd+FNdkfgNNbHDHJkB0qZsBCYCmE2Y/AHwXTi06RhTAa8An0XZFnUNvQHwLfBh8sgVcCPwQOI3HNBDTGVfXaduCBB+mkym6tmozys7UHe3mNCPij6Ver86WdA8EDQ3qLclPFSjqFAvhN+uXmwRptHZw+qypGqoW6KtTo6sjrotaWEIdTlS0MzPP+qrSZ0uS4V6KRl5Mbb7QgRqdWHHJyNw6yUfsCnaDRvfT/+biqj1bNAofcNU8FwCvAysmimz63UUDNpBAjQbDkeKRpuZ/gq8H6uxJHai9LjLw7tmsH2eVjjnxFUAmuRxV6botEoyDYLnBeDdSEnbw+8RQXyw8LyTAcQSxHtb9Hlv0Qd1o3o+gbjuCsQzlYeSQA2435rBB2xW90fZ3OILKvWdgpbqg+N0ZMsjlsmO7FQ4pVEd2b3qmcKRnVCvH6cjOwccLIA3AeyMaHMq9LexPoOW/6mwcDtD/6uEgQNhlebtyGYL5m4PB9ZlMNc4xXVFptd5MNcQfimF01mIk0PC6e0zhNNTkdllJze2hKYxibuAJy8joSFM7WwJzT7gmVTnOJP6nFLua0kXLyelvFSY1zmnlF0k9VvDmoya1J9OWdick/r5HC1WSR3WAU8BjwO3DBl3DPgY2AMcLuhc0XMhWkC3VH1E/bLFynyhPqxeN8NYrvQOlDGVaSXvBr5Jh7h9YD1wqLD79UI53K3TWWgPWJrqGyGXpXa7EH5cFxx1mNEKuDbV/93ZeegYj9eb3PYo8CbwC/Az8AbwU1dqM84LDlLyDnBrfB9raVuwE6DFNFYdZG5X9JbSlmtWF9stpeMS+upN/dUJdPj8C75PJM/GuQ7XAAAAAElFTkSuQmCC",
        ["teleport"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAEAUlEQVR42u2az4scVRDHP929u9kVjSYBIxExqKuSg+jmoH9B8Bd68aAiniRn/4DoHyAoOUpOuUiI4MEFE5CAIEgUdKNBRdFERYxRCZIlbGQz3V8v9aBoXve87unZzcI+eExPd1V1/a56NZNJYiuvnC2+tgXY7DUzJbqZbb9k+6YVIAMKY7JsYLYwuHIoYbKBslAOVO77LuAWYMG+XwfWgH9bcDbFAplpsjKGXwCeAB4F9gC3G9xV4ApwDvgc+MAE8jT6LUl9d+6uX5J0XunrG0kvNtDqtCdlfpekk46xStK6pJGksrZH9qxy8CeMRm8hJmH+YUlnHeNljbmmVYc9a7R6CdE1iEPg7QVOAUuWUYqeHhxwvwKeAv7pGtx5j6I3B7xrzK+3MB+Cu2oJ0sJoHASOAbMGm08jiIN5XzXTjxpcpGxxn6ZngdYrXV0p1YVCqttpqXB/gwUrd++iwWaWVu+LwHg8gAtm2WtDWyCXlEk6nBCkv0p6VtKc4WR2/Zw9G7deM5x8yCxU2OeyZY9Rgwt8K+neFjr7JX3f4IIjo/1h7Z0TCxA0cY+k3yK+HNLiqqRDBjtrWgw0MruHwawaXhWJj18k3Z1qhTzR/wEesvaAWqcZfPo88LFlkhu1zCO7N2sw3xmNKvKePcADhpMNkUYDkVuB+RYaK45ZWlKrh429fx64LaKoievA7Bj4vxIas6DVP8c0mPPTKGRr5gZNWj2QYPYg4IEWa627TnUQAcJLLgOrLc8PWvushuocDjt3WK5vEuAqcCnBHZMFCIH2A/B3hHABjIBF4Ij1N5W1HIXtObtXAm8Y7KgmaOVcMRbkExWyGfs82dAS+HR4RNKOCI15SW824Hiax2vvHKSVCB3iy8B7CfCngNPAj4a7CDwDPJmA+zywnNqVdm2nd1qPs7slzfn2es1gFiLPYnH0h9WbtWlkocyC+OgY/wwxUbqDfRnx+Vh6fdsJPfhUIpj0LuBLYF9C766EghSs8hPwuE0ukg81XSxQWZG5DLyTOE3IxjDv8d8y5osuJ7KuMZC5cv+JaayaYEQZcE8DT9t1pwlen8FWMO8S8FmXst/g91dslvRznxlRPoHWVqxwYQHahw7A68Z83mvA1XMulNmBY0bS+2POyLGxyg27PuoOL9lGDrb8MXOfpK87CBEq7rKkBUeHjRbAn9YWJV1MECJo/gtJu5012SwB/Nn1MUmXWoQI91bsyDjRTHRIAXzjtSTp99oh3Q8Bzkm6v0uztlECeG0+IulCxAKfSrpzCLeZlgBeqw9KOiPpP0nXJX0kae+Qmu873E1ZhetvDlm+P+PulYP+GDelH7pjFTW72X/ki7UJhes4p6Op7b8abAuwLcDWXv8DAI3+4gutxIQAAAAASUVORK5CYII=",
        ["terminal"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADJUlEQVR42u2Zv2sUQRTHP7N7oNHDXyiKKUwQBJUQf4E2VkpaBQutFBvF0t7/QLugVRpTprBQKxF/BRQEQUHBCFp4aoIRI/EHRG/vWfgGhuWye7s7u7ngDQx3O7c3877z3rzve2+MiLCcW8Aybz0APQD/O4Bajv8Y7WU00V4KgABo5Vkkp2W0fAKwEwbAdmAnsMWz0NPAa+Cts1Y6CBFJ60Y/h0RkUkQWRCQS/y3SuR+IyK7Y2ov2ToUfEZFZqa59FpGjnYAwCaGEUVvvB54Bmx3VltnsGjPAAeCjI0smN2q9zRUVPqrI7QZAU8/YZUeWTDxgD9Am4JCiN1TLT6Jrb0jSfJCw+wDbgHrJvj/JAurAQJIW0kxiDdDXAfm0PHODFXYVsN43E8eFd7VTtakVOpRW2HfABDCrz1EJ4YV3AFb4R8Be4BSwD5gEwhJAeAdgzeQqMK9Cf1Agj/W51c0ArHBHYnN9Ao4BT/Q58nigvWtAgLPamzpXDfgCnFAQoQfvJGWaUA24BpxWEJGOTQMngVf6bqvbNOBOvAIYA847nBACDeCSjgXdlJGlqdrdsbUOyZmETTR5TajmgQcWgHPAuENqTWBYA8GwzENcy3mA7PiCms64zmWAP8oNd4DvwKiSXNDGk/UDFzRgW0xLhTRgUn4bBa7rPKI7vxu4oXHMYU0Tk9pd7eFSENlLZywChoBbGkG+UF6wGxW06Sjx/V4qIruowkbAQeA2MKi/7wH263tNHYt3o+y9smovZBOOYeA+8BQYAdY5yUcfcFPNYyZGajboG1A2N3kj2VpB7yAqxIBz4ALnex04XtDbmDJ5wDiFrnjWZmLmlteMCwGYA34BqxNUnJZuBgU45qfGVpknt7Y6pSCqKCe2q5F+A94k8UGQ4GVC3YGHS5DQW83eUwtYNL9IK2wBbASeA1vVc4QlC95U036vjD6XRwPuH2Y1XG5UILw9lw3gDPA1NZzIUNwdFJExEZkvsbg7r2sMdlrcNR1es7ql7rrWLHd43vkp/tVgf2S5IzAZ7omDqhL1LGuZnBfdQTdcLxVh4hb0bil7AHoAegA8tL+9ib3ao5zfrgAAAABJRU5ErkJggg==",
        ["trash"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADsklEQVR42u2ZS4sVRxTHf9VzR/NCMSKSKFnFlYoRCSiCwZUQs0tEN3HhB8iH8Cu4FV87MYjge+0DMQFRN1llETRBYjIzC+/Euff2P5vTcCj63lv9ujowBU13V3edOqfqPP7nVJDEam4Zq7ytCfCuW68DmmHKd72POxCAeWBuCoOyf+YTBE2buAUvFBqsami6I72WmP8IOAnsBjYB+YQdXwCeAZeA5cZCSKp7ZXbfIem+qrd7kr6MaFW+6qpQob8fAD8D3wIrCYbq9X4dcAv4AfivroGnCpC5CYK958DXwCNgaMaZapgCRqbCB4DHjqYcnbwNGwgRIbn3bfZeTPoHcAMYGEOKaMwD3wFfuHGf2be8ZAen2kcvcbX2AF8BG2zlgjH5jT0XK/YG+A14G7nUYOPWA4ddXwC+B7aYcIWbXQKeAM+bqFAh/SHgrun7LNsb4AjwYNJOZAl6f8xWZ2Cr6K98jG5PumJG8pJ/BsCHNvdEPlNU6C9noGUM5xVXdpTwz5wx/bJJHAh23ybpumbfrkra4vhoFAfWA7tsW7sCgZg7xiL0U/feKA6EthFkm1gp1Y0G5xY3A0cTdbkqMr4J/OvcrtoCc3LB5nPgXAerLWAv8HcUBFvPB/o2iVzob3IVNF6b7nee0PSBxTHgSyWwwPv7fMwYjGZ/FvnAsoX6UIIwwxTfPslYl9wOqAsB5ARYGGPof1ro3w7sM8iMQe1fLTAdNDtSJPBCnR2okjwEd79iwWZg95GkFUnH3P93XFC66fpP2LhRRONyNEcSX1nFHSi8w0Kk8xnwyhBkz1b2sRv7i/X17J9XEf4vbEAJhYFGRjznJiuLokMXPYcl+GdoULsswi7V4SmrmUouTUkXNcGGwhhjX0ysKzUSQM7g2qorZZEAmoUAi258E5ykdynASkvVtWC0FmdZWhwXNUPF55To3pkAcdT0LjWL0OrI9Xuo4YPjzFWoH63oJoPaBYNb3bitrn8z8Gk0tl8S3TvBQoUAryMVErAROA2cAXYCJ9z348DvVnL5ycozilTon1rVuRr1yJ7dr0vKJQ2jXDafkOfG34bWdy2iTRdQgqjcd9EFJUWgLl7Jskqb3PjzqaXENs8HMuAC8KMxM5jibWKBCqR6HjhVO/euWdYu0OInks5JelujbLIs6aykj6si0DbK67E6HAX2Wx6wbkp5fQV4ATwEbjetfLRxxJTV0d0WxrZWoMpdDjBM3LkC8w95Dw75qhyxtn7U2uugtsPaSf2aAKuo/Q+0yV7/psWtOAAAAABJRU5ErkJggg==",
        ["trophy"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADP0lEQVR42u2ZPWgUQRTHf7O70cQYbAQLSwULe5EUIgYj2FkpRMFGVLCxUAtrrbWysIgfhamMpYqCNtqkURQiFtoErPxCoiZ3+7d5C4/lch87e+qRGxj2Zmb3vfefN+9j3gVJDHJLGPA2BDAEsN4BZBVBB+t1NgG5PfsKIB90DewHjgG7Kn7fqjWARWAOeN6b3qROPUhKJKWSrkrK1b/WlHTFeCXGu618oYtInNkOzQB3ba7p1kMNZ79oqY2PA/cc78peKJiwo8AJN85cTyO7p9U0mY4DG20cYgEI2ArssN8ZsABcc+dVETv/zGgtGG0BO42nYgH4Y7TRjeeB88BshGcqvpk1WvNubRTY0M9ANmbqH6/BA40brbE2thENoAmsOHXK5vIajLdpXe7YrnQy3l4B/AK+u/FEDUEtlIBscWvfgJ91ACiM6DPw3s3tAUZsp2I18Nvsa6+bewd8NfkUC6Bwby9txxvAJLDPmMRq4CswZZvSMB4vjGfa0Ra6iMRFRNwu6ZNF4lzSK0nXXQStEnVlNN44uh8lbXMZQFv5ugGAI3TJmK7as1FD+tAoPc+VeNYCwBO8b4xWasp/ckfrTi/C9wqgUOkWSXMthKgiuG83JY13m8RVAYAjnEk6JelDRRD+3UVJR1vw6AuAMoMJSSclLfUAonhnSdKMpE2ObuhVnm7S6bVcYHCBbAp46Nxe0ib/CeYuDwNPnDtXpaSwggbKPbPn5RaeRWvMXSx9W7nXASCU3Oxym+OzLOmCvZtWOTL9AFC2jYOSXrvzXpz5V7ZGHYLH2kCn6+ck8NTdIX4DBywdybrNNPtVleh0Scks+fPXwSbwxdby/6kyVy5wyXY3Lc0Hm2uUPE10gSyrqaJQVOsS2+G0xbvFJT5xFbhobcTEAezeeho44q6EObAZ2O00nANvgR9u7ifwALgBrFYuDkR6nLM1JHNnYjxTEnl0ps1AGy6SrhVRy+sN+/ZQRGkmygaCq07kXRhjaOFAEqMR/gUAgGXnJlXB5SaOxl91o0Xy9djGIxVKiiP27aMOCWBfNFDs9i0rTE0Dmypo7zFwO8YGwqD/T1xHKpFGRFOVSvXrTwPDv1mHAIYABrz9AWk5lOLOGdsGAAAAAElFTkSuQmCC",
        ["unlock"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADzklEQVR42u2Zz6tVVRTHP/vcY2lp9iD8NYgMglIJHkrUIISsQCf9ciJELyJwpg6c6NB/o1kNlDAynoMoeUlBOYkQdNIPUkvFHLxeBNJ999xvk7Vhcbnvvn3OPu9dLrwNm3PvOfusvdfaa333d60TJDHJrWDC25oC427lCskN1n3rT4ICAegA1ZAFd+x5r9UJW0ShAHhhTwCP2b1/gftOkf7A2LHvQLR6AbwLvAo8B2y3xd4HfgAuAl+6+Mt3K0m5vbDrU5K+1uj2QNKnkrYMvNu457pQdJttwCVgt1m1svuDfv+QXX8C3gZuDHG9VduBYBbc5Cy/KKkasPqi+125/3OSNpiM0HQdRabf94H3zed75tcF8AdwEngB2Ae8B1x3z3vAfnu3n3UeZVgfSZslfW8W7dr1sqTtQ97ZKul3FwuVpFm3A2E1dyC+9yQw7az4H3AKuGs71LH7JXAPOGH+vt7uX87dgVwYnbLFdC1AbwC3XGBGmJQt8gvgKPAGcB44a2Mbnwu5CmyyiePk87YLGqASfsxH1sdKJTSC8/j7Sz2LbqPcE7nMwP/SfLyJ8lGJjjuRG7lR2XDxlf3+Z8jiKnddrlVuXGhyqJUN0KdvwXsIODwg52nz7wfORUbJmgd+tpP520YcqQHn2SvpqtptC5IuSNpVlyOlcqFolX3ArHGf6CblEBeqGw9RxgLwpp0PSTuRokD0zY3AHLDXqEBnCZRpimrRGNeA14C/UlCqqMF5PrBTt2cThYQA7VmvElGtB+wBjticZW4QRyq8HjhYI8A0BGKVoHS0+PPOCCORqUzk+48DO2rsWgCuAJ/b/7eAFxNjLQDPGtLNL4tmNbKtW47TL9XisyuSppycKUnf1Hj/ps25LCIVDehDClqdNus9bH0eOONI3VjKKqmIUwF/2viue/fuENhd1cqcEsesA2actaMPz9jiNQmlxePAK47rHACO1TSW2lYg1Jj8UeNF8RDcCTxSg+OE1PnadiE/rusW0h13dTp1Sz3VnnY8f9oVeEOLxkpGhAXgjiXxSpQ5Y/ypAN5xtGRUiwreNujNViAiyQLwG/CSy6SWi5Up4MOacRTpxq82Z5FL5uSEXHAF3FRIXbSeOj4WvT5z61MbCU08zs/bUd+T1G8xoembTEk6VyepqZPQyKDxK7ti1lJGXjCY0PwCvA7cdIl/ayllcCXCTywNbDOl/NiV3cNKldd9PvCyZWfPWMD2G1Q3/jar/wh81ySpb/J9INTF6pWUW2ZU5XxRqmoQBxoiY2wf+UJmiXLsH/m09qV+TYEJbf8DblZbvf+zxqQAAAAASUVORK5CYII=",
        ["updown"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAACyklEQVR42u1ZTWsUQRB9M5scVHZzFCMIukejrqJHD979wt8h/gvJbxAMAYmiuSir8SIoiVdjBD0YUA9R493czM48L6+xbCab3ZmeyW4yDcXM9lT31Kuu6nldG5HEOLcYY95qADWAGkANoO/ckaS090yUaHxqfjOjbyQBOI+nAC4BuCnjnwF4JxCUhGkkQ0qs63WSW/zXfpO85ukEkZDGN3S9YozvSRyIy57uyABwXj1H8ocxnt79d+kEW4mQnj9Jct0zOJXYvnXpBlmJUJ4/SnJNBibeNatvTWMKr0QcYKtsAXgCoAOgp10o0fNZSay+SDodAI8BNDVHVPUuFMlzR0i+NCGSGi8vSC/SvVuBlOS2fndJHtJcUZUh5F72wItvZ9iSMSzW/ZKn48bMeXOWDsAl3h3PEOf5FZItE98uxqdIvvV03djbefOhCIAPMuCPhCQ/kpzO2GHc/XHp0IzrkVzV84kqk3gVQAPApOSrqMOmSVrXXFL/BHALwDczriGagVwUo0D8T5F8RHKT5HuSnQHCwD27oBX8pQRv5s2DKGdVIjLeOg1gA8CW17/b2BaAEwA+Zcw5uCEFyyqWIg9jgNUtRLMP7InMfTlThVBTHo2G8H4LwIy3gpUAsAY8BPAKwLLoAXeZ0x1ozgNY0dgFzcVcIAp8B+7z//aF5Kk+O5Hra0vXtnt52WmRHLio/X1b0gbwFMAxhYWdu6G+aem0zbhEx8/Kk3hehsX6IKUAzgJYVEik5oycqG8RwBk9m9TYBoC5vWCjIDm/A5nrZpC556NC5nw6/cKj070+dLqXQacP7wWdth5rknxjvGtB3CU5u4Pxr4tQiH1zpKzyUO88/3mUDvXDllU2SM6MWlllXxS2/JW4kVFavFpGabEonR6kuJsA6JribtAKdWgA6MPxx6K8DkOzY3NoicowvswVqP8jqwHUAGoABwTAXzS2vPuOJ9pDAAAAAElFTkSuQmCC",
        ["upload"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADzklEQVR42u2aT4hURxDGf/3ejKvRgEoWI5u4i0kExWtyUAmBPXmV3BQhkrOCgUBA8BC9BFRQb4JiQlBBveUkCHrwoB4lERECyUVYlOgu7q6771UuX0PzmHnz/vSsLExBMzuve6qrqqu+qq63zsxYzZSwymmkwEiBltRp+DsXjBhkwRiqAg5IgQzIIxvTSZ6sjiKuIoy6wFKedgEfNrFaD96zwJ8D9mt1Ap7RV8Bx4AvgY2BdJAXmgRfAM+AM8Li685mVDWdmqZmtMbMTZjZvw6e3ZvaT9kwlQ18ZqyiAmZ0ONljWyMwsjzSygK+nUwUZeo6yGEgUqN8Ad3TUSUTkKXPXXJ/TwP1Allp5wM8dU6w0gc28AVq5AJGODpIzKWGSAesVsHUx2gL+SVVE6ZEXdggosn7GS0oUM2Cn0MbVyNq51ufAeeCieLkap+FddatksH77D4LRjcDami6TAAvAd8B1PX8AXAHGgjVVaB2wqU0esAbCLwKHgFuBoNc0f7WBEkOphfoJvyzL3wpKDr/PDa35Vd+jKJFEFP4dcFjW7gbCI8W6mjustS5GPZVEwGzv8174VAIXaVlz14Aj+p60LUWSlsJ7K34vF+mUQK5/3gF+1288PFrTOGyjgHeRcxJoTZC4poDxYO24nvn5rmLhfIHXip1AiMtPCvGwF/gN2BA836BnewrB+1eQOG0lFQg3/AHYDiyp3L4NfKa48LQIfK65LxXE21WmFO8AKwajqZTYDdwFHqnw+wh4XjCOA+akxB/APSm7TTzS95UH/ElMatBHIBcoPA58WwCCKrfBoSUyV7iUpwPWZjGbAp2IF/KqicnFbOd0IrdF8pILuQvWEOsEYlgiC6zqLz5TwH7hfVd/TwYXlSRwJ9oUlJ0Ilk8Fk3PB1S8BTgFfa49p4L9gLlduGHufLuQR5CZwGXjVI9F5AS8U3Atgs8qJAxXRqJECbkAF+gL4Efi7oRGeKXNvKSmvXZsYmJV79KMFjbrI4mNgoZCxe/GfbXICPnCeAjO61uUBxns/ngAOApcUrHXuvEu6uU30sL7/PiMZ+gZzp8RFUuA18LLPMToJ/bPq+6RBDE0FJXgv/jPAm8LtrnIMeKZnVUUWU7//XKvOQdtEWNzXVKqXQ2nF1uKZQmsxC1qLmZktNRwhj6zQWvylSmuxigIdNVpPmtm7FWjuzquR3K3S3K36fsDTPuAk8Il6RmOR2uuLSnT/AieAh8N+wbER+BT4IJICb4F/BBq1XnDUPQGP9xnDoTToTEc9gaGWxAF01xbGjf7VYKTASIHVTf8DIrye0nId5z8AAAAASUVORK5CYII=",
        ["users"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAEVklEQVR42u2ZTagWVRjHf2fmvdeyMBMxIYncaLeCRKtFZUkQURjWqk1EhNDGTVBIBIqLIKiFENEyql1EuBDcSEJfN67UJsIizahbUSZpYnLfj/m3eQ48DHPn652XlN4DhxnOnI/nf87z8X/OBElcySXhCi9TAFMA/3cAvQ7mCLmqXL1sAUSBsxJBgz11uZ5ABqwFHgTuBm4DfgaOA0eB0w7IZEBIalMTSUHSE5JOqrj8LekFSatsTGi5VmltMygKciAncCZpKGmUaz9kIIIB9/MkklK3IRMH0LPnThOuSGAPaMne99m4NDdPvqZNAYQGXCjq8Q3AMWAOGAFpmYZaHQDbzTZ6wBC4HrgRuAY4D5yyfonZVudxIPbdbMIPK4THeakVZujBxj0OHAG+sDoPfAhstf7JJIw46u9up+91SlSxd2z8HkkD993Pc0bSI02MvskJRF1b7/x7k7IKuAd43amR7BQF9M0lv2lrqM5JtFGhrxsGp2gHPwL7TJ1GBiI4VZs1G9gIPJ8Llp1yoR9MgKQmCJkQJ4Bt1pZWOIo5Azjq8gQyW+AUcLimt4g7/T3wUU3vEtxanXqhqJP/AHuBv2wnhwV8SNYeQb4EnLTTUwmQ2H7a1KnXNZ0e2c58BzxnIHpOnQauT9TxV4BD9v6+PQclJzwwHkUtW2vJQWIknZN0WNJiznWelbQg6dEcd1ot6WPrs+Qi+cC527ebROUwxq2Et4HNwP3A7cBPwCfAQs4wY/9bgFeBXQVzvgHsB87V9XJhzGsVnxPU+RbB9IB7gbuADeahvjKq0UyAMQBEARPnMSK9iLudFWRmZd4raZrJNQVQtuMpcK15qUGJw8gc8FHB3DQhc00ApG7BBNgE7DDd3whcZVG2D1wCFs0WjgLfOqEijcDG9GzMyM2fVqSqjb1QJHKrJT0t6Zjj+lWlb57nWUlrbJ4Z80rbJf0i6Q9Jn0naK2lTQfLUOqHxWdQOW6SIbQ6dSxyVJDoLjm1GN/lwASM9IOm63Oa1AhAHPynpgi0wKMnCVJKdRQp9SdIzuXjysosNscxLWl91EnWE35YTfpwydPM84E5iraQT7lvf3o9IurosZ65SnVnT9y6Ez4P40mwqbtRBZzP+xHaX5dFJicfJgIeA+1zi0dV1ZgZsAXY673Q8d1cVPdAul0OEumQudrzDub3QEYDg8oktrn0RuODWiRt2K7DO5RWVAHygumlCN2qRUmxwgp6z+OF3P3KopAmd9kh/r5PWtbkQdPPH9zXAytxVTAC+AX5djlpX5QOfFpwKHdynxk2ad/PeaVQkqs8KYAk4aGDSQm2oEcTe0mTKe+YikbRS0geSzlsg+03S55Ieq4oDZVwoOL7yFPAicPOYP0UyM9bXgHeBi9Y+a/Y2Y31GwJ9mF6W5dxMyN2OLrGupTglwxhKefs1r97TqZqIOgNCxDSzH+5Nl7pM6zwe68kD/yR8aTf9STgFMAUwBdFr+BTfp6H5OQBiPAAAAAElFTkSuQmCC",
        ["warn"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAADxUlEQVR42u2ZO6hdRRSGvz3nBIxGMcZnYyEGowY0KUzQhEiIiiA2cisVH4WFAUEbJZUWWllIqhAlhZCEVGqvhWAhCCEGQQtRxNflYjS23rP3b/MPDJt9trMf58YLZ2DYr5k1a81a619rzS4ksZlbYJO3pQBLAQa26QJpF+4Act80Gpj4Wrmn78bdpZFhNN1xgN2+fpN81//ZhCJzbwArwG1+/h04C7w7ugokjdELSRNJU0nHNb+953GTkdYdTYCpryuSSkkzSeu+L30/c3/KY0cRYgwfiEBwPfApsAcoG5w2vjsPPAJcThz9iqNQBbzQwnxEoRmwF3h2KONjoVBElduBr62FnHYJuB/4ZSgyhZHw/k0zX2Vqawfw1hg8hIEQPAMOGTKrBkgt3dXgDyvAAd9PN1qAqPatwOvANj+H2piJe1FbU8C1jhdX+bnYaAFK4AngsZrjxt1eBd4G3gHWat+mnvO4aZR9BRgSuLZJ+s4BqvK19PWSpP3J+AOSLtfGxDnfSrrGNDvzEnravoBXgbtq6o87/KX71P0LP6djohnuMi318YXQA3VK4G7gaINzRkH+rplEAfxVG5Om2Ue9GWXXrDX09JvXgFtabLeO7fOcNJjGraZZLFIDcbF9wNOGzTFy/IlpPQPs9xphURoojCpbG8xhaA1xtWkXi9BA8C4958Clkau5GBsOJXlSGEuAOOZm4FgNSXJ2NldTkeYx4KZc/kImIxXwCrDT6UPI3NFpArs5c2ZGo5e9ZjE0kAUHmF2S1hx8ypaKa+brxaTIiQXPxdqYplZ6jVVJO712GFKRxckf1qJoW4sR9rSkI5IelXSm9k0Zm3CqxkPniiw67mFXWl1Qp8kJqw6OHwPcYeDzhJfsgqbwpC3AZ8CDHRkA+BP4wbTuALZ3rPCCU5Aj9o2qETzmqCYW3C8lRXpOiyb2mxO4SO+g7TrXDJUcDLzYdgjQ5rg7JF3IcLwmAU6Y1pbEmT/oIYAknTcvjQ4dWvKY3cB9HU0n+shaklkGpwurHf0opi57gHvm5VOhJaDcmzhT0fFk7iHb7Trwj98f7BAE042UBWicO23ZxZ96nBjEAPYwcA445XfPu/7tmoLEE+7v52mvCYUiZN0JfAVcNyD11oCkr0rQ7AHgxyY4DS0Q9jPwke+jJqqMHseVtVOIqiONyN8nwK9J2p0Fo7E+3S7pfcPZRrd1SScl3dAWkXNP5vYCTwI3jlQD/JfZ/QF8DFwYerRYLOrXUI8zqF4/OFRLLTayVTn/1orln/qlAEsBlgJc0fYvxvICaAW3tPYAAAAASUVORK5CYII=",
        ["wifi"] = "iVBORw0KGgoAAAANSUhEUgAAADAAAAAwCAYAAABXAvmHAAAEw0lEQVR42u2ZXYhVVRTHf+fe+SjBmcwZTG2mGoioHFMoNCqql6igMoOiIIoKSpBEEaSHqMAionrpQUp6keotIjIoqJgwsjC1oS/pO/sYJzXLwBln7r3/Xtam1e6cM+fO3MkZuhsW59xzzl57ff7X2vsmkpjNo8QsH00Fmgr83xVoaSCvxBHuGobcVe73CVMgMQ/WpiBUzKN+ISZRBxKgDFTcs1ZgGXAxMN/RaUAVOAgcNjoE7AQGgfHImNV6FalXgbItAjAPWAJcBawGzrH3RUYV2Ae8DLwFfAocSVmjYQoENwOcBNwN3A6siL7LCyefIzF4fAC8ADwPjLo1Jw5LSXmUSCrZfaukuyQN6u9RkTQuacyuRYefU3HPByXdKanFrZ/kyZjngcShxirgYeCCyNJEYTNsNAIcBYbsu8XAXOBkYIGRDyciz+wFHgJei+Qo7IGSs8DmyHoVSVX3+5ikVyWtl7RUUnuOxdol9UvaYHNGHJ9q5A1JeiRFpn9QVtggqVPSS87l8QK/m3JLJLWlzM/jjc3pNx5/pBgohOQ2SR1ZvLMW6pQ04BjWnNVHJG2R1Jsj6BxJXZLOltQnqdueZX3fazxHnDdqzmADToncHAgQ9gDwmN179PgCWA+8mRKNFwIrgeVAj9WBHsP6YcP/H4CPgQ+Bj1J4XA08DZwboVkZ2AQ88S+YjTQq23WTaV5zrt0maaFDpBAGayTtlnSoDhQ6aHPWuPALPBdJejFlzsa0XMiK0Q5Jb5gLhyTdn5JMN0namwKPo0bHIwrPY7jdI2l1inDrJB0wGV6XNDctD/ISrVXSjZZonnmnpK1OgJpherUOD1RtjvfwFhfnYa2lkla5yEjqqQNpuXG+VcsVLj/kasFvwDvAuxbzB+xdF9ANXAFcCZzqakDiKu/7wD2Wa8Vaigkgr8VVxfmSPjdrxdb7UtJ9WUgRUYektTYn9ogkfSZpnn0b1s+EZgosGBS4wYQed4tJ0lMGmbHi5YhiQbokPen4jLl6c10EKkxFgbDoKZZwYRyVdKv7rtUpO5FBWt3v2yT96fjutjybsA+qJwdCrJ8JbAZOt1qx02I1cfuDBdZmLwfOAsaAnwz/PwF+df2/LM4vAR4F9gMPWr1IiuwN6tkPJBktcmi0eoB7geuB/gweg8ArwFbgl5xGLSm8sSng8qzE9q32tZK+ifqZMVcD4nb7K0nXOMgsFUnYyeZAFoUEWynpsAl2PKVbjbvNAACjkm4pmqxZVGrAkcylhuujFtdle/e19fPb7b5k78q2X2gH7rDn1ZRTjGk/lQhbzLetWQublB+t8XrPNvOJK2KPAwttYwOwyxXC6qSkmEIIeYi9XNJ2w/XunO/PsL5mv9WPtgJ7iIbA6GRGG9BnRy773BFKG9BrYTX107QGKVAySkzQi4BnrF6Uge+AtcAeB5H+pOOEK+Cxuw/YASyK3v8MXAZ87xJ3Rh3uho50gwlfMQvXTNjFwDpTMmEGn06f54QsuTVkLcaMP14fTrFw2FMPzWQFQkI+a/fllKPJ56LDrBmnQAIMADdbsobQ+dae7airUfuPUSi29hzrTI+Y4McaBZ3TrQAZgjZc+OlUIA7RGrPgP7K8xG7+S9lUoKlAU4H08ReiefPh8VQKGwAAAABJRU5ErkJggg==",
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

        -- Delicate role-aware specular bevel rim
        if record.stroke and record.rimGrad then
            local colorSeq, transSeq = Theme.GetRimSequence(role)
            local isOuter = (role == "Sidebar" or role == "Popover" or role == "Lens")
            record.stroke.Thickness = record.strokeThickness or (isOuter and Theme.State.RimThickness or 1.0)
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
        pad.PaddingTop = UDim.new(0, opts.PaddingTop or 12)
        pad.PaddingBottom = UDim.new(0, opts.PaddingBottom or 12)
        pad.PaddingLeft = UDim.new(0, opts.PaddingX or 14)
        pad.PaddingRight = UDim.new(0, opts.PaddingX or 14)
        pad.Parent = content

        local layout = Instance.new("UIListLayout")
        layout.SortOrder = Enum.SortOrder.LayoutOrder
        layout.Padding = UDim.new(0, opts.Spacing or 8)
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

            local titleRow = Instance.new("Frame")
            titleRow.Name = "TitleRow"
            titleRow.BackgroundTransparency = 1
            titleRow.Size = UDim2.new(1, 0, 0, 20)
            titleRow.LayoutOrder = 1
            titleRow.ZIndex = content.ZIndex
            titleRow.Parent = headerWrap

            local tRowLayout = Instance.new("UIListLayout")
            tRowLayout.FillDirection = Enum.FillDirection.Horizontal
            tRowLayout.VerticalAlignment = Enum.VerticalAlignment.Center
            tRowLayout.SortOrder = Enum.SortOrder.LayoutOrder
            tRowLayout.Padding = UDim.new(0, 7)
            tRowLayout.Parent = titleRow

            local headerIcon = nil
            if opts.Icon then
                headerIcon = Icons.Create(titleRow, opts.Icon, 15, Theme.State.Accent)
                headerIcon.LayoutOrder = 1
                headerIcon.ZIndex = content.ZIndex + 1
            end

            local titleLbl = Instance.new("TextLabel")
            titleLbl.Name = "Title"
            titleLbl.BackgroundTransparency = 1
            titleLbl.Size = UDim2.new(0, 0, 1, 0)
            titleLbl.AutomaticSize = Enum.AutomaticSize.X
            titleLbl.Font = Enum.Font.GothamBold
            titleLbl.Text = opts.Title
            titleLbl.TextSize = 14
            titleLbl.TextXAlignment = Enum.TextXAlignment.Left
            titleLbl.LayoutOrder = 2
            titleLbl.ZIndex = content.ZIndex
            titleLbl.Parent = titleRow

            local badgeLbl = nil
            if opts.Badge then
                badgeLbl = Instance.new("TextLabel")
                badgeLbl.Name = "Badge"
                badgeLbl.Size = UDim2.new(0, 0, 0, 17)
                badgeLbl.AutomaticSize = Enum.AutomaticSize.X
                badgeLbl.BackgroundTransparency = 0.80
                badgeLbl.BorderSizePixel = 0
                badgeLbl.Font = Enum.Font.GothamBold
                badgeLbl.Text = tostring(opts.Badge)
                badgeLbl.TextSize = 9
                badgeLbl.LayoutOrder = 3
                badgeLbl.ZIndex = content.ZIndex + 1
                badgeLbl.Parent = titleRow

                local bPad = Instance.new("UIPadding")
                bPad.PaddingLeft = UDim.new(0, 7)
                bPad.PaddingRight = UDim.new(0, 7)
                bPad.Parent = badgeLbl

                local bCorn = Instance.new("UICorner")
                bCorn.CornerRadius = UDim.new(1, 0)
                bCorn.Parent = badgeLbl

                local bStroke = Instance.new("UIStroke")
                bStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
                bStroke.Thickness = 1
                bStroke.Transparency = 0.68
                bStroke.Parent = badgeLbl

                Controls.BindTheme(titleRow, function(state, pal)
                    titleLbl.TextColor3 = pal.TextPrimary
                    local acc = opts.BadgeColor or state.Accent
                    if headerIcon then Icons.SetColor(headerIcon, acc) end
                    badgeLbl.BackgroundColor3 = acc
                    badgeLbl.TextColor3 = pal.Mode == "Light" and acc:Lerp(Color3.new(0, 0, 0), 0.38) or acc:Lerp(Color3.new(1, 1, 1), 0.28)
                    bStroke.Color = acc
                end)
            else
                Controls.BindTheme(titleRow, function(state, pal)
                    titleLbl.TextColor3 = pal.TextPrimary
                    if headerIcon then Icons.SetColor(headerIcon, opts.BadgeColor or state.Accent) end
                end)
            end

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
                subLbl.LayoutOrder = 2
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
        local hPad = opts.IconOnly and 10 or (opts.Size == "Small" and 12 or 15)
        local textSizePx = opts.Size == "Small" and 12 or (opts.Size == "Large" and 14 or 13)
        local curText = (opts.Text and opts.Text ~= "") and tostring(opts.Text) or ""
        local hasIcon = opts.Icon ~= nil

        local function computeAutoWidth()
            if opts.Width then return opts.Width end
            local w = hPad * 2
            if hasIcon then w = w + iconSize end
            if curText ~= "" then
                local ok, sz = pcall(function()
                    return Services.TextService:GetTextSize(curText, textSizePx, Enum.Font.GothamSemibold, Vector2.new(800, height))
                end)
                local tw = (ok and sz and sz.X > 0) and math.ceil(sz.X) or math.ceil(#curText * textSizePx * 0.62)
                if hasIcon then w = w + 7 end
                w = w + tw + 4
            end
            return math.max(height, w)
        end

        local holder = Instance.new("Frame")
        holder.Name = "Btn_" .. tostring(opts.Text or opts.Icon or "Action")
        holder.BackgroundTransparency = 1
        holder.Size = opts.FullWidth and UDim2.new(1, 0, 0, height) or UDim2.fromOffset(computeAutoWidth(), height)
        holder.LayoutOrder = opts.LayoutOrder or 0
        holder.ZIndex = opts.ZIndex or (parent and parent.ZIndex + 1 or 6)
        holder.Parent = parent

        local btnFrame, record = Glass.CreateSurface({
            Name = "Surface",
            Parent = holder,
            Role = curStyle == "Clear" and "Lens" or "Pill",
            Pill = true,
            Size = UDim2.fromScale(1, 1),
            ZIndex = holder.ZIndex,
        })

        local uiScale = Instance.new("UIScale")
        uiScale.Scale = 1
        uiScale.Parent = btnFrame

        local inner = Instance.new("Frame")
        inner.Name = "Inner"
        inner.BackgroundTransparency = 1
        inner.Size = UDim2.fromScale(1, 1)
        inner.ZIndex = btnFrame.ZIndex + 2
        inner.Parent = btnFrame

        local pad = Instance.new("UIPadding")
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

        if hasIcon then
            iconObj = Icons.Create(inner, opts.Icon, iconSize, Color3.new(1, 1, 1))
            iconObj.LayoutOrder = 1
            iconObj.ZIndex = inner.ZIndex
        end

        if curText ~= "" then
            textLbl = Instance.new("TextLabel")
            textLbl.Name = "Label"
            textLbl.BackgroundTransparency = 1
            textLbl.Size = UDim2.new(0, 0, 1, 0)
            textLbl.AutomaticSize = Enum.AutomaticSize.X
            textLbl.Font = Enum.Font.GothamSemibold
            textLbl.Text = curText
            textLbl.TextSize = textSizePx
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
            curText = tostring(txt or "")
            if textLbl then textLbl.Text = curText end
            if not opts.FullWidth and not opts.Width then
                holder.Size = UDim2.fromOffset(computeAutoWidth(), height)
            end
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
            hasIcon = iconName ~= nil
            if iconName then
                iconObj = Icons.Create(inner, iconName, iconSize, Color3.new(1, 1, 1))
                iconObj.LayoutOrder = 1
                iconObj.ZIndex = inner.ZIndex
            end
            if not opts.FullWidth and not opts.Width then
                holder.Size = UDim2.fromOffset(computeAutoWidth(), height)
            end
            syncColors()
        end

        return btnApi
    end

    -- ============================================================
    -- BUTTON GROUP ("Related actions share one piece of glass")
    -- ============================================================
    function Controls.CreateButtonGroup(parent, items, opts)
        opts = opts or {}
        local height = opts.Height or 34

        local groupFrame, groupRec = Glass.CreateSurface({
            Name = "ButtonGroup",
            Parent = parent,
            Role = "Control",
            Pill = true,
            CustomColor = opts.Color,
            TransparencyOverride = opts.Color and 0.42 or nil,
            Size = opts.FullWidth and UDim2.new(1, 0, 0, height) or UDim2.fromOffset(120, height),
            LayoutOrder = opts.LayoutOrder or 0,
            ZIndex = opts.ZIndex or (parent and parent.ZIndex + 1 or 6),
        })

        local inner = Instance.new("Frame")
        inner.Name = "Items"
        inner.BackgroundTransparency = 1
        inner.Size = opts.FullWidth and UDim2.fromScale(1, 1) or UDim2.new(0, 0, 1, 0)
        inner.AutomaticSize = opts.FullWidth and Enum.AutomaticSize.None or Enum.AutomaticSize.X
        inner.ZIndex = groupFrame.ZIndex + 2
        inner.Parent = groupFrame

        if not opts.FullWidth then
            local function syncGroupW()
                if groupFrame and groupFrame.Parent and inner and inner.Parent then
                    local w = math.max(60, math.ceil(inner.AbsoluteSize.X))
                    if groupFrame.Size.X.Offset ~= w then
                        groupFrame.Size = UDim2.fromOffset(w, height)
                    end
                end
            end
            inner:GetPropertyChangedSignal("AbsoluteSize"):Connect(syncGroupW)
            task.defer(syncGroupW)
        end

        local row = Instance.new("UIListLayout")
        row.FillDirection = Enum.FillDirection.Horizontal
        row.VerticalAlignment = Enum.VerticalAlignment.Center
        row.SortOrder = Enum.SortOrder.LayoutOrder
        row.Parent = inner

        for idx, item in ipairs(items) do
            local cell = Instance.new("TextButton")
            cell.Name = "GroupItem_" .. idx
            cell.BackgroundTransparency = 1
            cell.AutoButtonColor = false
            cell.Text = ""
            cell.Size = opts.FullWidth and UDim2.new(1 / #items, 0, 1, 0) or UDim2.new(0, 0, 1, 0)
            cell.AutomaticSize = opts.FullWidth and Enum.AutomaticSize.None or Enum.AutomaticSize.X
            cell.LayoutOrder = idx * 2 - 1
            cell.ZIndex = inner.ZIndex + 1
            cell.Parent = inner

            local cPad = Instance.new("UIPadding")
            local padX = opts.FullWidth and 6 or 14
            cPad.PaddingLeft = UDim.new(0, padX)
            cPad.PaddingRight = UDim.new(0, padX)
            cPad.Parent = cell

            local cellRow = Instance.new("UIListLayout")
            cellRow.FillDirection = Enum.FillDirection.Horizontal
            cellRow.HorizontalAlignment = Enum.HorizontalAlignment.Center
            cellRow.VerticalAlignment = Enum.VerticalAlignment.Center
            cellRow.Padding = UDim.new(0, 5)
            cellRow.Parent = cell

            local ic = nil
            if item.Icon then
                ic = Icons.Create(cell, item.Icon, 12, Color3.new(1, 1, 1))
                ic.ZIndex = cell.ZIndex + 1
            end

            local lbl = nil
            if item.Text then
                lbl = Instance.new("TextLabel")
                lbl.BackgroundTransparency = 1
                lbl.Size = UDim2.new(0, 0, 1, 0)
                lbl.AutomaticSize = Enum.AutomaticSize.X
                lbl.Font = Enum.Font.GothamSemibold
                lbl.Text = item.Text
                lbl.TextSize = opts.FullWidth and 11 or 12
                lbl.TextTruncate = Enum.TextTruncate.AtEnd
                lbl.ZIndex = cell.ZIndex + 1
                lbl.Parent = cell
            end

            Controls.BindTheme(cell, function(_, pal)
                local fg = item.TextColor or pal.TextPrimary
                local icCol = item.IconColor or item.Color or fg
                if lbl then lbl.TextColor3 = fg end
                if ic then
                    Icons.SetColor(ic, icCol)
                end
            end)

            cell.MouseEnter:Connect(function()
                cell.BackgroundColor3 = item.Color or Theme.GetPalette().RimLight
                cell.BackgroundTransparency = item.Color and 0.72 or 0.88
            end)
            cell.MouseLeave:Connect(function()
                cell.BackgroundTransparency = 1
            end)
            cell.Activated:Connect(function()
                if item.Callback then
                    task.spawn(item.Callback)
                end
            end)

            if idx < #items then
                local sep = Instance.new("Frame")
                sep.Name = "Sep_" .. idx
                sep.Size = UDim2.new(0, 1, 0.52, 0)
                sep.BorderSizePixel = 0
                sep.LayoutOrder = idx * 2
                sep.ZIndex = inner.ZIndex
                sep.Parent = inner
                Controls.BindTheme(sep, function(_, pal)
                    sep.BackgroundColor3 = pal.Divider
                    sep.BackgroundTransparency = pal.DividerTrans
                end)
            end
        end

        return groupFrame
    end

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

        -- Full-row tap button so mobile & desktop users can tap anywhere on the toggle row
        local rowHit = Instance.new("TextButton")
        rowHit.Name = "RowHitbox"
        rowHit.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
        rowHit.BackgroundTransparency = 1
        rowHit.BorderSizePixel = 0
        rowHit.Position = UDim2.fromOffset(-6, -2)
        rowHit.Size = UDim2.new(1, 12, 1, 4)
        rowHit.Text = ""
        rowHit.AutoButtonColor = false
        rowHit.ZIndex = row.ZIndex
        rowHit.Parent = row

        local rowHitCorn = Instance.new("UICorner")
        rowHitCorn.CornerRadius = UDim.new(0, 10)
        rowHitCorn.Parent = rowHit

        rowHit.MouseEnter:Connect(function()
            rowHit.BackgroundTransparency = Theme.GetPalette().Mode == "Light" and 0.68 or 0.94
        end)
        rowHit.MouseLeave:Connect(function()
            rowHit.BackgroundTransparency = 1
        end)
        rowHit.Activated:Connect(function()
            api:Set(not stateVal, false)
        end)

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
                pill.BackgroundTransparency = 0.06
                pillStroke.Color = Color3.fromRGB(165, 178, 198)
                pillStroke.Transparency = 0.62
            else
                pill.BackgroundColor3 = pal.PillActiveBg:Lerp(state.Accent, 0.14)
                pill.BackgroundTransparency = 0.56
                pillStroke.Color = Color3.fromRGB(255, 255, 255)
                pillStroke.Transparency = 0.68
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
            local baseTrans = pal.Mode == "Light" and 0.06 or 0.56
            pill.BackgroundTransparency = math.clamp(baseTrans + speed, 0.05, 0.82)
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
    function Controls.CreateStepper(parent, opts)
        opts = opts or {}
        local minVal = opts.Min or 0
        local maxVal = opts.Max or 100
        local step = opts.Step or 1
        local val = math.clamp(opts.Default or minVal, minVal, maxVal)
        local suffix = opts.Suffix or ""

        local row = Instance.new("Frame")
        row.Name = "Stepper_" .. tostring(opts.Title or "Num")
        row.BackgroundTransparency = 1
        row.Size = UDim2.new(1, 0, 0, 34)
        row.LayoutOrder = opts.LayoutOrder or 0
        row.ZIndex = opts.ZIndex or (parent and parent.ZIndex + 1 or 6)
        row.Parent = parent

        local leftOffset = 0
        if opts.Icon then
            local badge = Icons.CreateBadge(row, opts.Icon, opts.IconColor or Theme.Accents.Purple, 26)
            badge.AnchorPoint = Vector2.new(0, 0.5)
            badge.Position = UDim2.new(0, 0, 0.5, 0)
            badge.ZIndex = row.ZIndex + 1
            leftOffset = 36
        end

        local titleLbl = Instance.new("TextLabel")
        titleLbl.BackgroundTransparency = 1
        titleLbl.Position = UDim2.fromOffset(leftOffset, 0)
        titleLbl.Size = UDim2.new(1, -(leftOffset + 152), 1, 0)
        titleLbl.Font = Enum.Font.GothamMedium
        titleLbl.Text = opts.Title or "Value"
        titleLbl.TextSize = 13
        titleLbl.TextXAlignment = Enum.TextXAlignment.Left
        titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
        titleLbl.ZIndex = row.ZIndex + 1
        titleLbl.Parent = row

        local readLbl = Instance.new("TextLabel")
        readLbl.BackgroundTransparency = 1
        readLbl.AnchorPoint = Vector2.new(1, 0.5)
        readLbl.Position = UDim2.new(1, -86, 0.5, 0)
        readLbl.Size = UDim2.fromOffset(64, 22)
        readLbl.Font = Enum.Font.GothamSemibold
        readLbl.Text = tostring(val) .. suffix
        readLbl.TextSize = 12
        readLbl.TextXAlignment = Enum.TextXAlignment.Right
        readLbl.ZIndex = row.ZIndex + 1
        readLbl.Parent = row

        local api = {}
        local function setVal(nextV, silent)
            val = math.clamp(nextV, minVal, maxVal)
            readLbl.Text = tostring(val) .. suffix
            if not silent and opts.Callback then
                task.spawn(opts.Callback, val)
            end
        end

        local grp = Controls.CreateButtonGroup(row, {
            { Text = "−", Callback = function() setVal(val - step, false) end },
            { Text = "+", Callback = function() setVal(val + step, false) end },
        }, { Height = 26, ZIndex = row.ZIndex + 2 })
        grp.AnchorPoint = Vector2.new(1, 0.5)
        grp.Position = UDim2.new(1, 0, 0.5, 0)

        Controls.BindTheme(row, function(_, pal)
            titleLbl.TextColor3 = pal.TextPrimary
            readLbl.TextColor3 = pal.TextSecondary
        end)

        api.Instance = row
        api.Set = function(_, v, silent) setVal(v, silent) end
        api.Get = function() return val end
        return api
    end

    -- ============================================================
    -- LIQUID GLASS CHECKBOX (rust-glass feedback.jpg style)
    -- ============================================================
    function Controls.CreateCheckbox(parent, opts)
        opts = opts or {}
        local checked = opts.Default == true
        local activeColor = opts.Color

        local row = Instance.new("TextButton")
        row.Name = "Checkbox_" .. tostring(opts.Title or "Item")
        row.BackgroundTransparency = 1
        row.AutoButtonColor = false
        row.Text = ""
        row.Size = UDim2.new(1, 0, 0, 30)
        row.LayoutOrder = opts.LayoutOrder or 0
        row.ZIndex = opts.ZIndex or (parent and parent.ZIndex + 1 or 6)
        row.Parent = parent

        local box = Instance.new("Frame")
        box.Name = "CheckBox"
        box.AnchorPoint = Vector2.new(0, 0.5)
        box.Position = UDim2.new(0, 0, 0.5, 0)
        box.Size = UDim2.fromOffset(20, 20)
        box.BorderSizePixel = 0
        box.ZIndex = row.ZIndex + 1
        box.Parent = row

        local boxCorner = Instance.new("UICorner")
        boxCorner.CornerRadius = UDim.new(0, 6)
        boxCorner.Parent = box

        local boxStroke = Instance.new("UIStroke")
        boxStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        boxStroke.Color = Color3.fromRGB(255, 255, 255)
        boxStroke.Thickness = 1.1
        boxStroke.Transparency = 0.62
        boxStroke.Parent = box

        local checkIc = Icons.Create(box, "check", 12, Color3.fromRGB(255, 255, 255))
        checkIc.AnchorPoint = Vector2.new(0.5, 0.5)
        checkIc.Position = UDim2.fromScale(0.5, 0.5)
        checkIc.ZIndex = row.ZIndex + 2

        local checkScale = Instance.new("UIScale")
        checkScale.Scale = checked and 1 or 0.01
        checkScale.Parent = checkIc

        local titleLbl = Instance.new("TextLabel")
        titleLbl.BackgroundTransparency = 1
        titleLbl.Position = UDim2.fromOffset(29, 0)
        titleLbl.Size = UDim2.new(1, -29, 1, 0)
        titleLbl.Font = Enum.Font.GothamMedium
        titleLbl.Text = tostring(opts.Title or "Checkbox")
        titleLbl.TextSize = 13
        titleLbl.TextXAlignment = Enum.TextXAlignment.Left
        titleLbl.ZIndex = row.ZIndex + 1
        titleLbl.Parent = row

        local popSpring = Spring.new(checked and 1 or 0, 420, 24, function(s)
            if checkScale and checkScale.Parent then
                local clamped = math.clamp(s, 0.01, 1.15)
                checkScale.Scale = clamped
                checkIc.Visible = s > 0.05
            end
        end)

        local function syncVisual(state, pal)
            state = state or Theme.State
            pal = pal or Theme.GetPalette()
            local acc = activeColor or state.Accent
            titleLbl.TextColor3 = pal.TextPrimary
            if checked then
                box.BackgroundColor3 = acc
                box.BackgroundTransparency = 0.06
                boxStroke.Transparency = 0.35
                local lum = 0.299 * acc.R + 0.587 * acc.G + 0.114 * acc.B
                Icons.SetColor(checkIc, lum > 0.72 and Color3.fromRGB(10, 16, 26) or Color3.new(1, 1, 1))
            else
                box.BackgroundColor3 = pal.TrackOff
                box.BackgroundTransparency = 0.66
                boxStroke.Transparency = 0.65
            end
        end

        Controls.BindTheme(row, syncVisual)
        checkIc.Visible = checked

        local api = { Instance = row }
        function api:Set(val, silent)
            local nv = val and true or false
            if nv == checked then return end
            checked = nv
            syncVisual()
            popSpring:SetTarget(checked and 1 or 0)
            if not silent and opts.Callback then
                task.spawn(opts.Callback, checked)
            end
        end
        function api:Get() return checked end

        row.Activated:Connect(function()
            api:Set(not checked, false)
        end)
        row.Destroying:Connect(function()
            popSpring:Destroy()
        end)

        return api
    end

    -- ============================================================
    -- LIQUID GLASS RADIO GROUP (rust-glass feedback.jpg style)
    -- ============================================================
    function Controls.CreateRadioGroup(parent, opts)
        opts = opts or {}
        local options = opts.Options or { "Automatic", "High", "Low" }
        local selected = opts.Default or options[1]

        local wrap = Instance.new("Frame")
        wrap.Name = "RadioGroup"
        wrap.BackgroundTransparency = 1
        wrap.Size = UDim2.new(1, 0, 0, 0)
        wrap.AutomaticSize = Enum.AutomaticSize.Y
        wrap.LayoutOrder = opts.LayoutOrder or 0
        wrap.ZIndex = opts.ZIndex or (parent and parent.ZIndex + 1 or 6)
        wrap.Parent = parent

        local list = Instance.new("UIListLayout")
        list.FillDirection = opts.Vertical and Enum.FillDirection.Vertical or Enum.FillDirection.Horizontal
        pcall(function() list.Wraps = true end)
        list.VerticalAlignment = Enum.VerticalAlignment.Center
        list.Padding = UDim.new(0, opts.Vertical and 6 or 14)
        list.Parent = wrap

        local items = {}

        local function syncAll(state, pal)
            state = state or Theme.State
            pal = pal or Theme.GetPalette()
            local acc = opts.Color or state.Accent
            for _, it in ipairs(items) do
                local isSel = (it.value == selected)
                it.lbl.TextColor3 = isSel and pal.TextPrimary or pal.TextSecondary
                if isSel then
                    it.outer.BackgroundColor3 = acc
                    it.outer.BackgroundTransparency = 0.05
                    it.stroke.Transparency = 0.3
                else
                    it.outer.BackgroundColor3 = pal.TrackOff
                    it.outer.BackgroundTransparency = 0.68
                    it.stroke.Transparency = 0.65
                end
                it.dotSpring:SetTarget(isSel and 1 or 0)
            end
        end

        local api = { Instance = wrap }

        function api:Set(val, silent)
            if val == selected then return end
            selected = val
            syncAll()
            if not silent and opts.Callback then
                task.spawn(opts.Callback, selected)
            end
        end
        function api:Get() return selected end

        for idx, optVal in ipairs(options) do
            local btn = Instance.new("TextButton")
            btn.BackgroundTransparency = 1
            btn.AutoButtonColor = false
            btn.Text = ""
            btn.Size = opts.Vertical and UDim2.new(1, 0, 0, 28) or UDim2.new(0, 0, 0, 28)
            if not opts.Vertical then btn.AutomaticSize = Enum.AutomaticSize.X end
            btn.LayoutOrder = idx
            btn.ZIndex = wrap.ZIndex + 1
            btn.Parent = wrap

            local outer = Instance.new("Frame")
            outer.AnchorPoint = Vector2.new(0, 0.5)
            outer.Position = UDim2.new(0, 0, 0.5, 0)
            outer.Size = UDim2.fromOffset(18, 18)
            outer.BorderSizePixel = 0
            outer.ZIndex = btn.ZIndex + 1
            outer.Parent = btn

            local oc = Instance.new("UICorner")
            oc.CornerRadius = UDim.new(1, 0)
            oc.Parent = outer

            local st = Instance.new("UIStroke")
            st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
            st.Color = Color3.fromRGB(255, 255, 255)
            st.Thickness = 1.1
            st.Parent = outer

            local dot = Instance.new("Frame")
            dot.AnchorPoint = Vector2.new(0.5, 0.5)
            dot.Position = UDim2.fromScale(0.5, 0.5)
            dot.Size = UDim2.fromOffset(7, 7)
            dot.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
            dot.BorderSizePixel = 0
            dot.ZIndex = outer.ZIndex + 1
            dot.Parent = outer

            local dc = Instance.new("UICorner")
            dc.CornerRadius = UDim.new(1, 0)
            dc.Parent = dot

            local dScale = Instance.new("UIScale")
            dScale.Scale = (optVal == selected) and 1 or 0.01
            dScale.Parent = dot

            local dotSp = Spring.new((optVal == selected) and 1 or 0, 420, 24, function(s)
                if dScale and dScale.Parent then
                    dScale.Scale = math.clamp(s, 0.01, 1.15)
                    dot.Visible = s > 0.05
                end
            end)
            dot.Visible = (optVal == selected)

            local lbl = Instance.new("TextLabel")
            lbl.BackgroundTransparency = 1
            lbl.Position = UDim2.fromOffset(25, 0)
            lbl.Size = opts.Vertical and UDim2.new(1, -25, 1, 0) or UDim2.new(0, 0, 1, 0)
            if not opts.Vertical then lbl.AutomaticSize = Enum.AutomaticSize.X end
            lbl.Font = Enum.Font.GothamMedium
            lbl.Text = tostring(optVal)
            lbl.TextSize = 13
            lbl.TextXAlignment = Enum.TextXAlignment.Left
            lbl.ZIndex = btn.ZIndex + 1
            lbl.Parent = btn

            btn.Activated:Connect(function()
                api:Set(optVal, false)
            end)

            table.insert(items, { value = optVal, outer = outer, stroke = st, lbl = lbl, dotSpring = dotSp })
        end

        Controls.BindTheme(wrap, syncAll)
        wrap.Destroying:Connect(function()
            for _, it in ipairs(items) do it.dotSpring:Destroy() end
        end)

        return api
    end

    -- ============================================================
    -- LIQUID GLASS KPI STAT GRID (2-4 live dashboard metric tiles)
    -- ============================================================
    function Controls.CreateStatGrid(parent, specs, opts)
        opts = opts or {}
        specs = specs or {}
        local count = math.max(1, #specs)

        local grid = Instance.new("Frame")
        grid.Name = "GlassStatGrid"
        grid.BackgroundTransparency = 1
        grid.Size = UDim2.new(1, 0, 0, opts.Height or 66)
        grid.LayoutOrder = opts.LayoutOrder or 0
        grid.ZIndex = opts.ZIndex or (parent and parent.ZIndex + 1 or 10)
        grid.Parent = parent

        local gap = opts.Gap or 8
        local tiles = {}

        for i, spec in ipairs(specs) do
            local tile = Glass.CreateSurface({
                Name = "Stat_" .. tostring(spec.Key or i),
                Parent = grid,
                Role = "Card",
                Radius = 14,
                Acrylic = false,
                Shadow = false,
                ClipsDescendants = true,
                Position = UDim2.new((i - 1) / count, i > 1 and (gap * 0.5) or 0, 0, 0),
                Size = UDim2.new(1 / count, count == 1 and 0 or ((i == 1 or i == count) and -(gap * 0.5) or -gap), 1, 0),
                ZIndex = grid.ZIndex + 1,
            })

            -- Subtle semantic accent top-wash glow so each KPI tile has crisp visual identity
            local glowWash = Instance.new("Frame")
            glowWash.Name = "AccentWash"
            glowWash.Size = UDim2.fromScale(1, 1)
            glowWash.BackgroundColor3 = spec.Color or Theme.State.Accent
            glowWash.BackgroundTransparency = 0
            glowWash.BorderSizePixel = 0
            glowWash.ZIndex = tile.ZIndex + 1
            glowWash.Parent = tile

            local glowCorner = Instance.new("UICorner")
            glowCorner.CornerRadius = UDim.new(0, 14)
            glowCorner.Parent = glowWash

            local glowGrad = Instance.new("UIGradient")
            glowGrad.Rotation = 135
            glowGrad.Transparency = NumberSequence.new({
                NumberSequenceKeypoint.new(0.00, 0.84),
                NumberSequenceKeypoint.new(0.55, 0.96),
                NumberSequenceKeypoint.new(1.00, 1.00),
            })
            glowGrad.Parent = glowWash

            local ic = Icons.Create(tile, spec.Icon or "activity", 13, spec.Color or Theme.State.Accent)
            ic.Position = UDim2.fromOffset(11, 10)
            ic.ZIndex = tile.ZIndex + 2

            local labelLbl = Instance.new("TextLabel")
            labelLbl.BackgroundTransparency = 1
            labelLbl.Position = UDim2.fromOffset(29, 9)
            labelLbl.Size = UDim2.new(1, -36, 0, 15)
            labelLbl.Font = Enum.Font.GothamMedium
            labelLbl.Text = tostring(spec.Label or "Metric")
            labelLbl.TextSize = 11
            labelLbl.TextXAlignment = Enum.TextXAlignment.Left
            labelLbl.TextTruncate = Enum.TextTruncate.AtEnd
            labelLbl.ZIndex = tile.ZIndex + 2
            labelLbl.Parent = tile

            local valLbl = Instance.new("TextLabel")
            valLbl.BackgroundTransparency = 1
            valLbl.Position = UDim2.fromOffset(11, 29)
            valLbl.Size = UDim2.new(1, -22, 0, 22)
            valLbl.Font = Enum.Font.GothamBold
            valLbl.Text = tostring(spec.Value or "--")
            valLbl.TextSize = 15
            valLbl.TextXAlignment = Enum.TextXAlignment.Left
            valLbl.TextTruncate = Enum.TextTruncate.AtEnd
            valLbl.ZIndex = tile.ZIndex + 2
            valLbl.Parent = tile

            local customTint = spec.Color
            Controls.BindTheme(tile, function(state, pal)
                local col = customTint or state.Accent
                labelLbl.TextColor3 = pal.TextMuted
                valLbl.TextColor3 = pal.TextPrimary
                Icons.SetColor(ic, col)
                glowWash.BackgroundColor3 = col
            end)

            local key = spec.Key or i
            tiles[key] = {
                Set = function(_, newVal, newColor)
                    valLbl.Text = tostring(newVal)
                    if newColor then
                        customTint = newColor
                        Icons.SetColor(ic, newColor)
                        glowWash.BackgroundColor3 = newColor
                    end
                end,
            }
        end

        return {
            Instance = grid,
            Set = function(_, key, val, col)
                if tiles[key] then tiles[key]:Set(val, col) end
            end,
        }
    end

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
    function Inputs.CreateSearchBar(parent, opts)
        opts = opts or {}
        local box, record = Glass.CreateSurface({
            Name = "GlassSearchBar",
            Parent = parent,
            Role = "Control",
            Pill = true,
            Size = UDim2.new(1, 0, 0, opts.Height or 36),
            LayoutOrder = opts.LayoutOrder or 0,
            ZIndex = opts.ZIndex or (parent and parent.ZIndex + 1 or 6),
        })

        local searchIcon = Icons.Create(box, "search", 14, Color3.new(1, 1, 1))
        searchIcon.AnchorPoint = Vector2.new(0, 0.5)
        searchIcon.Position = UDim2.new(0, 12, 0.5, 0)
        searchIcon.ZIndex = box.ZIndex + 2

        local textBox = Instance.new("TextBox")
        textBox.Name = "Query"
        textBox.BackgroundTransparency = 1
        textBox.Position = UDim2.new(0, 34, 0, 0)
        textBox.Size = UDim2.new(1, -66, 1, 0)
        textBox.Font = Enum.Font.Gotham
        textBox.Text = opts.Default or ""
        textBox.PlaceholderText = opts.Placeholder or "Search..."
        textBox.TextSize = 13
        textBox.TextXAlignment = Enum.TextXAlignment.Left
        textBox.ClearTextOnFocus = false
        textBox.ZIndex = box.ZIndex + 2
        textBox.Parent = box

        local clearBtn = Instance.new("TextButton")
        clearBtn.Name = "Clear"
        clearBtn.AnchorPoint = Vector2.new(1, 0.5)
        clearBtn.Position = UDim2.new(1, -10, 0.5, 0)
        clearBtn.Size = UDim2.fromOffset(22, 22)
        clearBtn.BackgroundTransparency = 1
        clearBtn.Text = ""
        clearBtn.AutoButtonColor = false
        clearBtn.Visible = (textBox.Text ~= "")
        clearBtn.ZIndex = box.ZIndex + 3
        clearBtn.Parent = box

        local clearIcon = Icons.Create(clearBtn, "close", 10, Color3.new(1, 1, 1))
        clearIcon.AnchorPoint = Vector2.new(0.5, 0.5)
        clearIcon.Position = UDim2.fromScale(0.5, 0.5)
        clearIcon.ZIndex = clearBtn.ZIndex + 1

        Controls.BindTheme(box, function(_, pal)
            textBox.TextColor3 = pal.TextPrimary
            textBox.PlaceholderColor3 = pal.TextMuted
            Icons.SetColor(clearIcon, pal.TextMuted)
            Icons.SetColor(searchIcon, pal.TextMuted)
        end)

        textBox.Focused:Connect(function()
            if record.stroke then
                record.stroke.Thickness = 1.45
                record.stroke.Color = Theme.State.Accent
            end
            if record.rimGrad then
                record.rimGrad.Transparency = NumberSequence.new(0.28)
            end
            Icons.SetColor(searchIcon, Theme.State.Accent)
        end)

        textBox.FocusLost:Connect(function()
            if record.stroke then
                record.stroke.Color = Color3.fromRGB(255, 255, 255)
            end
            Glass._applySurfaceStyle(record)
            Icons.SetColor(searchIcon, Theme.GetPalette().TextMuted)
        end)

        textBox:GetPropertyChangedSignal("Text"):Connect(function()
            clearBtn.Visible = textBox.Text ~= ""
            if opts.Callback then
                task.spawn(opts.Callback, textBox.Text)
            end
        end)

        clearBtn.Activated:Connect(function()
            textBox.Text = ""
        end)

        return {
            Instance = box,
            TextBox = textBox,
            Get = function() return textBox.Text end,
            Set = function(_, v) textBox.Text = tostring(v or "") end,
        }
    end

    -- ============================================================
    -- SINGLE-LINE OR MULTI-LINE GLASS TEXT FIELD
    -- ============================================================
    function Inputs.CreateTextInput(parent, opts)
        opts = opts or {}
        local multi = opts.MultiLine == true
        local boxH = opts.Height or (multi and 126 or 36)

        local wrap = Instance.new("Frame")
        wrap.Name = "Input_" .. tostring(opts.Title or "Field")
        wrap.BackgroundTransparency = 1
        wrap.Size = UDim2.new(1, 0, 0, opts.Title and (boxH + 22) or boxH)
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
            titleLbl.TextSize = 12
            titleLbl.TextXAlignment = Enum.TextXAlignment.Left
            titleLbl.ZIndex = wrap.ZIndex + 1
            titleLbl.Parent = wrap
        end

        local field, record = Glass.CreateSurface({
            Name = "FieldSurface",
            Parent = wrap,
            Role = "Control",
            Pill = not multi,
            Radius = multi and 14 or nil,
            Position = UDim2.fromOffset(0, opts.Title and 22 or 0),
            Size = UDim2.new(1, 0, 0, boxH),
            ClipsDescendants = true,
            ZIndex = wrap.ZIndex + 1,
        })

        local tb = Instance.new("TextBox")
        tb.Name = "TextBox"
        tb.BackgroundTransparency = 1
        tb.Position = UDim2.fromOffset(14, multi and 10 or 0)
        tb.Size = UDim2.new(1, -28, 1, multi and -20 or 0)
        tb.Font = multi and Enum.Font.Code or Enum.Font.Gotham
        tb.Text = opts.Default or ""
        tb.PlaceholderText = opts.Placeholder or "Type here..."
        tb.TextSize = multi and 12 or 13
        tb.TextXAlignment = Enum.TextXAlignment.Left
        tb.TextYAlignment = multi and Enum.TextYAlignment.Top or Enum.TextYAlignment.Center
        tb.MultiLine = multi
        tb.TextWrapped = multi
        tb.ClearTextOnFocus = false
        tb.ZIndex = field.ZIndex + 2
        tb.Parent = field

        Controls.BindTheme(wrap, function(_, pal)
            if titleLbl then titleLbl.TextColor3 = pal.TextSecondary end
            tb.TextColor3 = pal.TextPrimary
            tb.PlaceholderColor3 = pal.TextMuted
        end)

        tb.Focused:Connect(function()
            if record.stroke then
                record.stroke.Thickness = 1.45
                record.stroke.Color = Theme.State.Accent
            end
            if record.rimGrad then
                record.rimGrad.Transparency = NumberSequence.new(0.28)
            end
        end)

        tb.FocusLost:Connect(function(enterPressed)
            if record.stroke then
                record.stroke.Color = Color3.fromRGB(255, 255, 255)
            end
            Glass._applySurfaceStyle(record)
            if opts.OnSubmit and (enterPressed or not multi) then
                task.spawn(opts.OnSubmit, tb.Text, enterPressed)
            end
        end)

        if opts.Callback then
            tb:GetPropertyChangedSignal("Text"):Connect(function()
                task.spawn(opts.Callback, tb.Text)
            end)
        end

        return {
            Instance = wrap,
            TextBox = tb,
            Get = function() return tb.Text end,
            Set = function(_, v) tb.Text = tostring(v or "") end,
        }
    end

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
        local trigger, triggerRec = Glass.CreateSurface({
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
                ClipsDescendants = false,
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
                lbl.TextTruncate = Enum.TextTruncate.AtEnd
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

        hit.MouseEnter:Connect(function()
            Glass.PlaySweep(triggerRec)
        end)
        hit.Activated:Connect(openMenu)
        wrap.Destroying:Connect(closeMenu)

        api.Instance = wrap
        return api
    end

    -- ============================================================
    -- KEYBIND PICKER
    -- ============================================================
    function Inputs.CreateKeybind(parent, opts)
        opts = opts or {}
        local currentKey = opts.Default or Enum.KeyCode.RightShift
        local listening = false

        local row = Instance.new("Frame")
        row.Name = "Keybind_" .. tostring(opts.Title or "Key")
        row.BackgroundTransparency = 1
        row.Size = UDim2.new(1, 0, 0, 34)
        row.LayoutOrder = opts.LayoutOrder or 0
        row.ZIndex = opts.ZIndex or (parent and parent.ZIndex + 1 or 6)
        row.Parent = parent

        local leftOffset = 0
        if opts.Icon then
            local badge = Icons.CreateBadge(row, opts.Icon, opts.IconColor or Theme.Accents.Blue, 26)
            badge.AnchorPoint = Vector2.new(0, 0.5)
            badge.Position = UDim2.new(0, 0, 0.5, 0)
            badge.ZIndex = row.ZIndex + 1
            leftOffset = 36
        end

        local titleLbl = Instance.new("TextLabel")
        titleLbl.BackgroundTransparency = 1
        titleLbl.Position = UDim2.fromOffset(leftOffset, 0)
        titleLbl.Size = UDim2.new(1, -(leftOffset + 110), 1, 0)
        titleLbl.Font = Enum.Font.GothamMedium
        titleLbl.Text = opts.Title or "Keybind"
        titleLbl.TextSize = 13
        titleLbl.TextXAlignment = Enum.TextXAlignment.Left
        titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
        titleLbl.ZIndex = row.ZIndex + 1
        titleLbl.Parent = row

        local pill = Glass.CreateSurface({
            Name = "KeyPill",
            Parent = row,
            Role = "Control",
            Pill = true,
            AnchorPoint = Vector2.new(1, 0.5),
            Position = UDim2.new(1, 0, 0.5, 0),
            Size = UDim2.fromOffset(96, 26),
            ZIndex = row.ZIndex + 2,
        })

        local keyBtn = Instance.new("TextButton")
        keyBtn.BackgroundTransparency = 1
        keyBtn.Size = UDim2.fromScale(1, 1)
        keyBtn.Font = Enum.Font.GothamSemibold
        keyBtn.Text = currentKey.Name
        keyBtn.TextSize = 11
        keyBtn.AutoButtonColor = false
        keyBtn.ZIndex = pill.ZIndex + 2
        keyBtn.Parent = pill

        Controls.BindTheme(row, function(_, pal)
            titleLbl.TextColor3 = pal.TextPrimary
            keyBtn.TextColor3 = listening and Theme.State.Accent or pal.TextPrimary
        end)

        keyBtn.Activated:Connect(function()
            listening = true
            keyBtn.Text = "Press key..."
            keyBtn.TextColor3 = Theme.State.Accent
        end)

        local conn = Services.UserInputService.InputBegan:Connect(function(input, gp)
            if listening and input.UserInputType == Enum.UserInputType.Keyboard then
                if input.KeyCode ~= Enum.KeyCode.Unknown then
                    listening = false
                    if input.KeyCode ~= Enum.KeyCode.Escape then
                        currentKey = input.KeyCode
                        if opts.OnChanged then
                            task.spawn(opts.OnChanged, currentKey)
                        end
                    end
                    keyBtn.Text = currentKey.Name
                    keyBtn.TextColor3 = Theme.GetPalette().TextPrimary
                end
            elseif not gp and not listening and input.KeyCode == currentKey then
                if opts.Callback then
                    task.spawn(opts.Callback, currentKey)
                end
            end
        end)

        row.Destroying:Connect(function()
            conn:Disconnect()
        end)

        return {
            Instance = row,
            Get = function() return currentKey end,
            Set = function(_, kc)
                currentKey = kc
                keyBtn.Text = kc.Name
            end,
        }
    end

    -- ============================================================
    -- COMPACT GLASS ACCENT / COLOR PICKER (Swatch pills)
    -- ============================================================
    function Inputs.CreateColorPicker(parent, opts)
        opts = opts or {}
        local swatches = opts.Swatches or {
            Theme.Accents.Cyan,
            Theme.Accents.Blue,
            Theme.Accents.Green,
            Theme.Accents.Orange,
            Theme.Accents.Purple,
            Theme.Accents.Pink,
            Theme.Accents.Red,
        }
        local currentColor = opts.Default or Theme.State.Accent

        local row = Instance.new("Frame")
        row.Name = "ColorPicker_" .. tostring(opts.Title or "Accent")
        row.BackgroundTransparency = 1
        row.Size = UDim2.new(1, 0, 0, 34)
        row.LayoutOrder = opts.LayoutOrder or 0
        row.ZIndex = opts.ZIndex or (parent and parent.ZIndex + 1 or 6)
        row.Parent = parent

        local titleLbl = Instance.new("TextLabel")
        titleLbl.BackgroundTransparency = 1
        titleLbl.Size = UDim2.new(0.44, 0, 1, 0)
        titleLbl.Font = Enum.Font.GothamMedium
        titleLbl.Text = opts.Title or "Accent Color"
        titleLbl.TextSize = 13
        titleLbl.TextXAlignment = Enum.TextXAlignment.Left
        titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
        titleLbl.ZIndex = row.ZIndex + 1
        titleLbl.Parent = row

        local swatchRow = Instance.new("Frame")
        swatchRow.BackgroundTransparency = 1
        swatchRow.AnchorPoint = Vector2.new(1, 0.5)
        swatchRow.Position = UDim2.new(1, 0, 0.5, 0)
        swatchRow.Size = UDim2.new(0.56, 0, 0, 24)
        swatchRow.ZIndex = row.ZIndex + 1
        swatchRow.Parent = row

        local layout = Instance.new("UIListLayout")
        layout.FillDirection = Enum.FillDirection.Horizontal
        layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
        layout.VerticalAlignment = Enum.VerticalAlignment.Center
        layout.SortOrder = Enum.SortOrder.LayoutOrder
        layout.Padding = UDim.new(0, 7)
        layout.Parent = swatchRow

        local strokes = {}
        local function refreshSelected()
            local isLight = Theme.GetPalette().Mode == "Light"
            for idx, col in ipairs(swatches) do
                local st = strokes[idx]
                if st then
                    local isSel = (math.abs(col.R - currentColor.R) < 0.02 and math.abs(col.G - currentColor.G) < 0.02 and math.abs(col.B - currentColor.B) < 0.02)
                    st.Color = (isSel and isLight) and Color3.fromRGB(24, 30, 42) or Color3.fromRGB(255, 255, 255)
                    st.Thickness = isSel and 2.4 or 1
                    st.Transparency = isSel and 0.08 or 0.65
                end
            end
        end

        for idx, col in ipairs(swatches) do
            local dot = Instance.new("TextButton")
            dot.Name = "Swatch_" .. idx
            dot.Size = UDim2.fromOffset(22, 22)
            dot.BackgroundColor3 = col
            dot.BorderSizePixel = 0
            dot.Text = ""
            dot.AutoButtonColor = false
            dot.LayoutOrder = idx
            dot.ZIndex = row.ZIndex + 2
            dot.Parent = swatchRow

            local c = Instance.new("UICorner")
            c.CornerRadius = UDim.new(1, 0)
            c.Parent = dot

            local st = Instance.new("UIStroke")
            st.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
            st.Color = Color3.fromRGB(255, 255, 255)
            st.Thickness = 1
            st.Transparency = 0.65
            st.Parent = dot
            strokes[idx] = st

            dot.Activated:Connect(function()
                currentColor = col
                refreshSelected()
                if opts.Callback then
                    task.spawn(opts.Callback, col)
                end
            end)
        end

        Controls.BindTheme(row, function(_, pal)
            titleLbl.TextColor3 = pal.TextPrimary
            refreshSelected()
        end)

        return {
            Instance = row,
            Get = function() return currentColor end,
            Set = function(_, col)
                currentColor = col
                refreshSelected()
            end,
        }
    end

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
        local isMob = Services.IsMobile()
        local toastW = math.min(310, math.max(220, vp.X - 28))
        local stack = Instance.new("Frame")
        stack.Name = "ToastStack"
        stack.BackgroundTransparency = 1
        if isMob then
            -- Top-center on mobile so notifications NEVER cover the jump button or thumbstick!
            stack.AnchorPoint = Vector2.new(0.5, 0)
            stack.Position = UDim2.new(0.5, 0, 0, 56)
        else
            stack.AnchorPoint = Vector2.new(1, 1)
            stack.Position = UDim2.new(1, -14, 1, -14)
        end
        stack.Size = UDim2.fromOffset(toastW, 380)
        stack.ZIndex = 240
        stack.Parent = overlayRoot

        local layout = Instance.new("UIListLayout")
        layout.SortOrder = Enum.SortOrder.LayoutOrder
        layout.VerticalAlignment = isMob and Enum.VerticalAlignment.Top or Enum.VerticalAlignment.Bottom
        layout.HorizontalAlignment = isMob and Enum.HorizontalAlignment.Center or Enum.HorizontalAlignment.Right
        layout.Padding = UDim.new(0, 8)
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
                Position = isMob and UDim2.fromOffset(0, -24) or UDim2.fromOffset(36, 0),
                ClipsDescendants = false,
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

            local dismissed = false
            local slideSpring = Spring.new(isMob and -24 or 36, 360, 26, function(v)
                if toast and toast.Parent then
                    toast.Position = isMob and UDim2.fromOffset(0, v) or UDim2.fromOffset(v, 0)
                end
            end)
            local scaleSpring = Spring.new(0.92, 360, 26, function(s)
                if scaleObj and scaleObj.Parent then
                    scaleObj.Scale = s
                end
            end)

            local function dismissToast()
                if dismissed then return end
                dismissed = true
                if not holder or not holder.Parent then
                    slideSpring:Destroy()
                    scaleSpring:Destroy()
                    return
                end
                slideSpring:SetTarget(isMob and -28 or 48)
                scaleSpring:SetTarget(0.88)
                task.delay(0.22, function()
                    slideSpring:Destroy()
                    scaleSpring:Destroy()
                    if holder and holder.Parent then
                        holder:Destroy()
                    end
                end)
            end

            -- Tap anywhere on toast to dismiss early
            local tapDismiss = Instance.new("TextButton")
            tapDismiss.BackgroundTransparency = 1
            tapDismiss.Size = UDim2.fromScale(1, 1)
            tapDismiss.Text = ""
            tapDismiss.AutoButtonColor = false
            tapDismiss.ZIndex = 249
            tapDismiss.Parent = toast
            tapDismiss.Activated:Connect(dismissToast)

            slideSpring:SetTarget(0)
            scaleSpring:SetTarget(1)

            -- Smooth progress shrink
            local tween = Services.TweenService:Create(
                bar,
                TweenInfo.new(duration, Enum.EasingStyle.Linear),
                { Size = UDim2.new(0, 0, 0, 2) }
            )
            tween:Play()

            task.delay(duration, dismissToast)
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
        btnLayout.SortOrder = Enum.SortOrder.LayoutOrder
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
                LayoutOrder = 1,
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
            LayoutOrder = 2,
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
    function Feedback.CreateProgressBar(parent, opts)
        opts = opts or {}
        local wrap = Instance.new("Frame")
        wrap.Name = "ProgressBar"
        wrap.BackgroundTransparency = 1
        wrap.Size = UDim2.new(1, 0, 0, opts.Title and 30 or 12)
        wrap.LayoutOrder = opts.LayoutOrder or 0
        wrap.ZIndex = opts.ZIndex or (parent and parent.ZIndex + 1 or 6)
        wrap.Parent = parent

        local titleLbl, pctLbl
        if opts.Title then
            titleLbl = Instance.new("TextLabel")
            titleLbl.BackgroundTransparency = 1
            titleLbl.Size = UDim2.new(0.7, 0, 0, 16)
            titleLbl.Font = Enum.Font.GothamMedium
            titleLbl.Text = opts.Title
            titleLbl.TextSize = 12
            titleLbl.TextXAlignment = Enum.TextXAlignment.Left
            titleLbl.ZIndex = wrap.ZIndex + 1
            titleLbl.Parent = wrap

            pctLbl = Instance.new("TextLabel")
            pctLbl.BackgroundTransparency = 1
            pctLbl.AnchorPoint = Vector2.new(1, 0)
            pctLbl.Position = UDim2.new(1, 0, 0, 0)
            pctLbl.Size = UDim2.new(0.3, 0, 0, 16)
            pctLbl.Font = Enum.Font.GothamSemibold
            pctLbl.Text = string.format("%d%%", math.floor((opts.Default or 0) * 100 + 0.5))
            pctLbl.TextSize = 11
            pctLbl.TextXAlignment = Enum.TextXAlignment.Right
            pctLbl.ZIndex = wrap.ZIndex + 1
            pctLbl.Parent = wrap
        end

        local track = Instance.new("Frame")
        track.Position = UDim2.fromOffset(0, opts.Title and 21 or 3)
        track.Size = UDim2.new(1, 0, 0, 6)
        track.BorderSizePixel = 0
        track.ZIndex = wrap.ZIndex + 1
        track.Parent = wrap

        local tc = Instance.new("UICorner")
        tc.CornerRadius = UDim.new(1, 0)
        tc.Parent = track

        local fill = Instance.new("Frame")
        fill.Size = UDim2.fromScale(math.clamp(opts.Default or 0, 0, 1), 1)
        fill.BorderSizePixel = 0
        fill.ZIndex = wrap.ZIndex + 2
        fill.Parent = track

        local fc = Instance.new("UICorner")
        fc.CornerRadius = UDim.new(1, 0)
        fc.Parent = fill

        Controls.BindTheme(wrap, function(state, pal)
            if titleLbl then titleLbl.TextColor3 = pal.TextPrimary end
            if pctLbl then pctLbl.TextColor3 = pal.TextSecondary end
            track.BackgroundColor3 = pal.TrackOff
            track.BackgroundTransparency = 0.62
            fill.BackgroundColor3 = opts.Color or state.Accent
        end)

        local spring = Spring.new(math.clamp(opts.Default or 0, 0, 1), 240, 24, function(v)
            if fill and fill.Parent then
                fill.Size = UDim2.fromScale(math.clamp(v, 0, 1), 1)
            end
        end)

        wrap.Destroying:Connect(function()
            spring:Destroy()
        end)

        return {
            Instance = wrap,
            Set = function(_, alpha, labelOverride)
                local a = math.clamp(alpha, 0, 1)
                spring:SetTarget(a)
                if pctLbl then
                    pctLbl.Text = labelOverride or string.format("%d%%", math.floor(a * 100 + 0.5))
                end
            end,
        }
    end

    -- ============================================================
    -- COLLAPSING GLASS SECTION (rust-glass feedback.jpg style)
    -- ============================================================
    function Feedback.CreateCollapsingSection(parent, opts)
        opts = opts or {}
        local expanded = opts.DefaultOpen == true

        local card = Glass.CreateSurface({
            Name = "Collapse_" .. tostring(opts.Title or "Section"),
            Parent = parent,
            Role = "Card",
            Acrylic = false,
            Shadow = false,
            Size = UDim2.new(1, 0, 0, 48),
            LayoutOrder = opts.LayoutOrder or 0,
            ZIndex = opts.ZIndex or 10,
        })

        local inner = Instance.new("Frame")
        inner.Name = "Content"
        inner.BackgroundTransparency = 1
        inner.Size = UDim2.new(1, 0, 0, 0)
        inner.AutomaticSize = Enum.AutomaticSize.Y
        inner.ZIndex = card.ZIndex + 1
        inner.Parent = card

        Glass.BindAutoHeight(card, inner, 46)

        local pad = Instance.new("UIPadding")
        pad.PaddingTop = UDim.new(0, 12)
        pad.PaddingBottom = UDim.new(0, 12)
        pad.PaddingLeft = UDim.new(0, 16)
        pad.PaddingRight = UDim.new(0, 16)
        pad.Parent = inner

        local list = Instance.new("UIListLayout")
        list.SortOrder = Enum.SortOrder.LayoutOrder
        list.Padding = UDim.new(0, 10)
        list.Parent = inner

        local headerBtn = Instance.new("TextButton")
        headerBtn.BackgroundTransparency = 1
        headerBtn.Size = UDim2.new(1, 0, 0, 22)
        headerBtn.Text = ""
        headerBtn.AutoButtonColor = false
        headerBtn.LayoutOrder = 1
        headerBtn.ZIndex = card.ZIndex + 2
        headerBtn.Parent = inner

        local chev = Icons.Create(headerBtn, "chevron-right", 13, Color3.new(1, 1, 1))
        chev.AnchorPoint = Vector2.new(0, 0.5)
        chev.Position = UDim2.new(0, 0, 0.5, 0)
        chev.Rotation = expanded and 90 or 0
        chev.ZIndex = headerBtn.ZIndex + 1

        local titleLbl = Instance.new("TextLabel")
        titleLbl.BackgroundTransparency = 1
        titleLbl.Position = UDim2.fromOffset(22, 0)
        titleLbl.Size = UDim2.new(1, -22, 1, 0)
        titleLbl.Font = Enum.Font.GothamBold
        titleLbl.Text = tostring(opts.Title or "Section")
        titleLbl.TextSize = 13
        titleLbl.TextXAlignment = Enum.TextXAlignment.Left
        titleLbl.TextTruncate = Enum.TextTruncate.AtEnd
        titleLbl.ZIndex = headerBtn.ZIndex + 1
        titleLbl.Parent = headerBtn

        local body = Instance.new("Frame")
        body.Name = "Body"
        body.BackgroundTransparency = 1
        body.Size = UDim2.new(1, 0, 0, 0)
        body.AutomaticSize = Enum.AutomaticSize.Y
        body.Visible = expanded
        body.LayoutOrder = 2
        body.ZIndex = card.ZIndex + 2
        body.Parent = inner

        local bodyLayout = Instance.new("UIListLayout")
        bodyLayout.SortOrder = Enum.SortOrder.LayoutOrder
        bodyLayout.Padding = UDim.new(0, 10)
        bodyLayout.Parent = body

        local chevSpring = Spring.new(expanded and 90 or 0, 380, 26, function(deg)
            if chev and chev.Parent then
                chev.Rotation = deg
            end
        end)

        Controls.BindTheme(card, function(_, pal)
            titleLbl.TextColor3 = pal.TextPrimary
            Icons.SetColor(chev, pal.TextSecondary)
        end)

        headerBtn.Activated:Connect(function()
            expanded = not expanded
            body.Visible = expanded
            chevSpring:SetTarget(expanded and 90 or 0)
        end)

        card.Destroying:Connect(function()
            chevSpring:Destroy()
        end)

        return card, body
    end

    -- ============================================================
    -- SCRIPT HUB CARD (Category badge, Execute, Copy, Favorite)
    -- ============================================================
    function Feedback.CreateScriptCard(parent, opts)
        opts = opts or {}
        local favorited = opts.Favorited == true

        local card, cardRec = Glass.CreateSurface({
            Name = "ScriptCard_" .. tostring(opts.Name or "Script"),
            Parent = parent,
            Role = "Card",
            Acrylic = false,
            Shadow = false,
            Size = UDim2.new(1, 0, 0, 96),
            LayoutOrder = opts.LayoutOrder or 0,
            ZIndex = opts.ZIndex or 10,
        })

        local inner = Instance.new("Frame")
        inner.Name = "Content"
        inner.BackgroundTransparency = 1
        inner.Size = UDim2.new(1, 0, 0, 0)
        inner.AutomaticSize = Enum.AutomaticSize.Y
        inner.ZIndex = card.ZIndex + 1
        inner.Parent = card

        Glass.BindAutoHeight(card, inner, 88)

        card.MouseEnter:Connect(function()
            Glass.PlaySweep(cardRec)
        end)

        local pad = Instance.new("UIPadding")
        pad.PaddingTop = UDim.new(0, 12)
        pad.PaddingBottom = UDim.new(0, 12)
        pad.PaddingLeft = UDim.new(0, 14)
        pad.PaddingRight = UDim.new(0, 14)
        pad.Parent = inner

        local stack = Instance.new("UIListLayout")
        stack.SortOrder = Enum.SortOrder.LayoutOrder
        stack.Padding = UDim.new(0, 8)
        stack.Parent = inner

        -- Top row: Icon + Title + Category Tag + Star
        local topRow = Instance.new("Frame")
        topRow.BackgroundTransparency = 1
        topRow.Size = UDim2.new(1, 0, 0, 28)
        topRow.LayoutOrder = 1
        topRow.ZIndex = card.ZIndex + 2
        topRow.Parent = inner

        local badge = Icons.CreateBadge(topRow, opts.Icon or "code", opts.BadgeColor or Theme.State.Accent, 26)
        badge.AnchorPoint = Vector2.new(0, 0.5)
        badge.Position = UDim2.new(0, 0, 0.5, 0)
        badge.ZIndex = topRow.ZIndex + 1

        local nameLbl = Instance.new("TextLabel")
        nameLbl.BackgroundTransparency = 1
        nameLbl.Position = UDim2.fromOffset(36, 0)
        nameLbl.Size = UDim2.new(1, -135, 1, 0)
        nameLbl.Font = Enum.Font.GothamBold
        nameLbl.Text = tostring(opts.Name or "Unnamed Script")
        nameLbl.TextSize = 14
        nameLbl.TextXAlignment = Enum.TextXAlignment.Left
        nameLbl.TextTruncate = Enum.TextTruncate.AtEnd
        nameLbl.ZIndex = topRow.ZIndex + 1
        nameLbl.Parent = topRow

        -- Category pill (auto-sized + crisp Light/Dark rim)
        local tag = Instance.new("TextLabel")
        tag.AnchorPoint = Vector2.new(1, 0.5)
        tag.Position = UDim2.new(1, -28, 0.5, 0)
        tag.Size = UDim2.new(0, 0, 0, 20)
        tag.AutomaticSize = Enum.AutomaticSize.X
        tag.Font = Enum.Font.GothamBold
        tag.Text = tostring(opts.Category or "Utility")
        tag.TextSize = 10
        tag.BackgroundTransparency = 0.82
        tag.BorderSizePixel = 0
        tag.ZIndex = topRow.ZIndex + 1
        tag.Parent = topRow

        local tagPad = Instance.new("UIPadding")
        tagPad.PaddingLeft = UDim.new(0, 9)
        tagPad.PaddingRight = UDim.new(0, 9)
        tagPad.Parent = tag

        local tagCorner = Instance.new("UICorner")
        tagCorner.CornerRadius = UDim.new(1, 0)
        tagCorner.Parent = tag

        local tagStroke = Instance.new("UIStroke")
        tagStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        tagStroke.Thickness = 1
        tagStroke.Transparency = 0.68
        tagStroke.Parent = tag

        local starBtn = Instance.new("TextButton")
        starBtn.AnchorPoint = Vector2.new(1, 0.5)
        starBtn.Position = UDim2.new(1, 0, 0.5, 0)
        starBtn.Size = UDim2.fromOffset(24, 24)
        starBtn.BackgroundTransparency = 1
        starBtn.Text = ""
        starBtn.AutoButtonColor = false
        starBtn.ZIndex = topRow.ZIndex + 2
        starBtn.Parent = topRow

        local starIcon = Icons.Create(starBtn, "star", 13, favorited and Theme.Accents.Orange or Theme.GetPalette().TextMuted)
        starIcon.AnchorPoint = Vector2.new(0.5, 0.5)
        starIcon.Position = UDim2.fromScale(0.5, 0.5)
        starIcon.ZIndex = starBtn.ZIndex + 1

        local descLbl = Instance.new("TextLabel")
        descLbl.BackgroundTransparency = 1
        descLbl.Size = UDim2.new(1, 0, 0, 0)
        descLbl.AutomaticSize = Enum.AutomaticSize.Y
        descLbl.Font = Enum.Font.Gotham
        descLbl.Text = tostring(opts.Description or "")
        descLbl.TextSize = 12
        descLbl.TextWrapped = true
        descLbl.TextXAlignment = Enum.TextXAlignment.Left
        descLbl.LayoutOrder = 2
        descLbl.ZIndex = card.ZIndex + 2
        descLbl.Parent = inner

        local actions = Instance.new("Frame")
        actions.BackgroundTransparency = 1
        actions.Size = UDim2.new(1, 0, 0, 30)
        actions.LayoutOrder = 3
        actions.ZIndex = card.ZIndex + 2
        actions.Parent = inner

        local actLayout = Instance.new("UIListLayout")
        actLayout.FillDirection = Enum.FillDirection.Horizontal
        actLayout.VerticalAlignment = Enum.VerticalAlignment.Center
        actLayout.SortOrder = Enum.SortOrder.LayoutOrder
        actLayout.Padding = UDim.new(0, 8)
        actLayout.Parent = actions

        Controls.CreateButton(actions, {
            Text = opts.ExecuteText or "Run",
            Icon = "play",
            Style = "Prominent",
            Size = "Small",
            LayoutOrder = 1,
            ZIndex = actions.ZIndex + 1,
            Callback = opts.OnExecute,
        })

        if opts.OnCopy then
            Controls.CreateButton(actions, {
                Text = "Copy",
                Icon = "copy",
                Style = "Regular",
                Size = "Small",
                LayoutOrder = 2,
                ZIndex = actions.ZIndex + 1,
                Callback = opts.OnCopy,
            })
        end

        Controls.BindTheme(card, function(state, pal)
            nameLbl.TextColor3 = pal.TextPrimary
            descLbl.TextColor3 = pal.TextSecondary
            local col = opts.BadgeColor or state.Accent
            tag.BackgroundColor3 = col
            tag.TextColor3 = pal.Mode == "Light" and col:Lerp(Color3.new(0, 0, 0), 0.38) or col:Lerp(Color3.new(1, 1, 1), 0.28)
            tagStroke.Color = col
            Icons.SetColor(starIcon, favorited and Theme.Accents.Orange or pal.TextMuted)
        end)

        starBtn.Activated:Connect(function()
            favorited = not favorited
            Icons.SetColor(starIcon, favorited and Theme.Accents.Orange or Theme.GetPalette().TextMuted)
            if opts.OnFavorite then
                task.spawn(opts.OnFavorite, favorited)
            end
        end)

        return {
            Instance = card,
            SetVisible = function(_, vis) card.Visible = vis end,
            IsFavorited = function() return favorited end,
        }
    end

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
    local function attachBuilders(container, overlayRoot, registerItem)
        local nextOrder = 1
        local function getOrder(opts)
            if opts and opts.LayoutOrder then
                return opts.LayoutOrder
            end
            local o = nextOrder
            nextOrder = nextOrder + 1
            return o
        end

        local function indexEntry(title, kind, icon, inst)
            if registerItem and title and title ~= "" then
                local resolvedInst = typeof(inst) == "table" and inst.Instance or inst
                registerItem({
                    Title = tostring(title),
                    Kind = kind,
                    Icon = icon,
                    Instance = resolvedInst,
                })
            end
        end

        local api = {}
        api.Container = container

        function api:AddDivider()
            return Controls.CreateDivider(container, getOrder())
        end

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

        function api:AddButtonRow(buttons, opts)
            opts = opts or {}
            local row = Instance.new("Frame")
            row.Name = "ButtonRow"
            row.BackgroundTransparency = 1
            row.Size = UDim2.new(1, 0, 0, 0)
            row.AutomaticSize = Enum.AutomaticSize.Y
            row.LayoutOrder = getOrder(opts)
            row.ZIndex = (container.ZIndex or 5) + 1
            row.Parent = container

            local layout = Instance.new("UIListLayout")
            layout.FillDirection = Enum.FillDirection.Horizontal
            pcall(function() layout.Wraps = true end)
            layout.VerticalAlignment = Enum.VerticalAlignment.Center
            layout.SortOrder = Enum.SortOrder.LayoutOrder
            layout.Padding = UDim.new(0, opts.Spacing or 8)
            layout.Parent = row

            local created = {}
            for i, bOpts in ipairs(buttons) do
                bOpts.LayoutOrder = i
                bOpts.ZIndex = row.ZIndex + 1
                local b = Controls.CreateButton(row, bOpts)
                indexEntry(bOpts.Text, "Action", bOpts.Icon or "bolt", b.Instance)
                table.insert(created, b)
            end
            return row, created
        end

        function api:AddButton(opts)
            opts = opts or {}
            opts.LayoutOrder = getOrder(opts)
            local b = Controls.CreateButton(container, opts)
            indexEntry(opts.Text, "Action", opts.Icon or "bolt", b.Instance)
            return b
        end

        function api:AddButtonGroup(items, opts)
            opts = opts or {}
            opts.LayoutOrder = getOrder(opts)
            local g = Controls.CreateButtonGroup(container, items, opts)
            for _, it in ipairs(items or {}) do
                indexEntry(it.Text, "Action", it.Icon or "bolt", g)
            end
            return g
        end

        function api:AddToggle(opts)
            opts = opts or {}
            opts.LayoutOrder = getOrder(opts)
            local t = Controls.CreateToggle(container, opts)
            indexEntry(opts.Title, "Toggle", opts.Icon or "sliders", t.Instance)
            return t
        end

        function api:AddCheckbox(opts)
            opts = opts or {}
            opts.LayoutOrder = getOrder(opts)
            local cb = Controls.CreateCheckbox(container, opts)
            indexEntry(opts.Title, "Option", "check", cb.Instance)
            return cb
        end

        function api:AddRadioGroup(opts)
            opts = opts or {}
            opts.LayoutOrder = getOrder(opts)
            local rg = Controls.CreateRadioGroup(container, opts)
            indexEntry(opts.Title, "Select", "sliders", rg.Instance)
            return rg
        end

        function api:AddStatGrid(specs, opts)
            opts = opts or {}
            opts.LayoutOrder = getOrder(opts)
            return Controls.CreateStatGrid(container, specs, opts)
        end

        function api:AddSlider(opts)
            opts = opts or {}
            opts.LayoutOrder = getOrder(opts)
            local s = Controls.CreateSlider(container, opts)
            indexEntry(opts.Title, "Slider", opts.Icon or "sliders", s.Instance)
            return s
        end

        function api:AddSegmented(opts)
            opts = opts or {}
            opts.LayoutOrder = getOrder(opts)
            return Controls.CreateSegmented(container, opts)
        end

        function api:AddStepper(opts)
            opts = opts or {}
            opts.LayoutOrder = getOrder(opts)
            local st = Controls.CreateStepper(container, opts)
            indexEntry(opts.Title, "Stepper", opts.Icon or "sliders", st.Instance)
            return st
        end

        function api:AddSearch(opts)
            opts = opts or {}
            opts.LayoutOrder = getOrder(opts)
            return Inputs.CreateSearchBar(container, opts)
        end

        function api:AddInput(opts)
            opts = opts or {}
            opts.LayoutOrder = getOrder(opts)
            return Inputs.CreateTextInput(container, opts)
        end

        function api:AddDropdown(opts)
            opts = opts or {}
            opts.LayoutOrder = getOrder(opts)
            local dd = Inputs.CreateDropdown(container, overlayRoot, opts)
            indexEntry(opts.Title, "Menu", opts.Icon or "updown", dd.Instance)
            return dd
        end

        function api:AddKeybind(opts)
            opts = opts or {}
            opts.LayoutOrder = getOrder(opts)
            local kb = Inputs.CreateKeybind(container, opts)
            indexEntry(opts.Title, "Keybind", opts.Icon or "key", kb.Instance)
            return kb
        end

        function api:AddColorPicker(opts)
            opts = opts or {}
            opts.LayoutOrder = getOrder(opts)
            local cp = Inputs.CreateColorPicker(container, opts)
            indexEntry(opts.Title, "Color", "palette", cp.Instance)
            return cp
        end

        function api:AddProgress(opts)
            opts = opts or {}
            opts.LayoutOrder = getOrder(opts)
            return Feedback.CreateProgressBar(container, opts)
        end

        function api:AddScriptCard(opts)
            opts = opts or {}
            opts.LayoutOrder = getOrder(opts)
            local sc = Feedback.CreateScriptCard(container, opts)
            indexEntry(opts.Name, "Script", opts.Icon or "scripts", sc.Instance)
            return sc
        end

        return api
    end

    -- ============================================================
    -- FLOATING LIQUID GLASS COMMAND PALETTE (Quick Search / Ctrl+K)
    -- ============================================================
    local function openCommandPalette(overlayRoot, searchIndex, onSelectItem, onClosed)
        local pal = Theme.GetPalette()
        local vp = Services.GetViewportSize()
        local modalW = math.clamp(vp.X - 32, 280, 440)
        local modalH = math.clamp(vp.Y - 96, 210, 316)

        local scrim = Instance.new("TextButton")
        scrim.Name = "CommandPaletteScrim"
        scrim.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
        scrim.BackgroundTransparency = 0.45
        scrim.BorderSizePixel = 0
        scrim.Size = UDim2.fromScale(1, 1)
        scrim.Text = ""
        scrim.AutoButtonColor = false
        scrim.ZIndex = 240
        scrim.Parent = overlayRoot

        local modal = Glass.CreateSurface({
            Name = "CommandPaletteModal",
            Parent = scrim,
            Role = "Popover",
            Radius = 18,
            Shadow = true,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.new(0.5, 0, 0.46, 0),
            Size = UDim2.fromOffset(modalW, modalH),
            ClipsDescendants = false,
            ZIndex = 244,
        })

        local modalScale = Instance.new("UIScale")
        modalScale.Scale = 0.92
        modalScale.Parent = modal

        local popSp = Spring.new(0.92, 420, 26, function(s)
            if modalScale and modalScale.Parent then
                modalScale.Scale = math.max(0.01, s)
            end
        end)
        popSp:SetTarget(1.0)

        -- Search header row
        local header = Instance.new("Frame")
        header.BackgroundTransparency = 1
        header.Size = UDim2.new(1, 0, 0, 46)
        header.ZIndex = 248
        header.Parent = modal

        local sIcon = Icons.Create(header, "search", 15, Theme.State.Accent)
        sIcon.AnchorPoint = Vector2.new(0, 0.5)
        sIcon.Position = UDim2.new(0, 16, 0.5, 0)
        sIcon.ZIndex = 249

        local box = Instance.new("TextBox")
        box.Name = "PaletteInput"
        box.BackgroundTransparency = 1
        box.Position = UDim2.fromOffset(40, 0)
        box.Size = UDim2.new(1, -84, 1, 0)
        box.Font = Enum.Font.GothamMedium
        box.PlaceholderText = "Search tabs, controls, scripts..."
        box.PlaceholderColor3 = pal.TextMuted
        box.Text = ""
        box.TextColor3 = pal.TextPrimary
        box.TextSize = 13
        box.TextXAlignment = Enum.TextXAlignment.Left
        box.ClearTextOnFocus = false
        box.ZIndex = 249
        box.Parent = header

        local closeBtn = Instance.new("TextButton")
        closeBtn.AnchorPoint = Vector2.new(1, 0.5)
        closeBtn.Position = UDim2.new(1, -12, 0.5, 0)
        closeBtn.Size = UDim2.fromOffset(26, 26)
        closeBtn.BackgroundColor3 = pal.TrackOff
        closeBtn.BackgroundTransparency = 0.72
        closeBtn.BorderSizePixel = 0
        closeBtn.Text = ""
        closeBtn.AutoButtonColor = false
        closeBtn.ZIndex = 249
        closeBtn.Parent = header

        local closeC = Instance.new("UICorner")
        closeC.CornerRadius = UDim.new(1, 0)
        closeC.Parent = closeBtn

        local closeIc = Icons.Create(closeBtn, "close", 11, pal.TextSecondary)
        closeIc.AnchorPoint = Vector2.new(0.5, 0.5)
        closeIc.Position = UDim2.fromScale(0.5, 0.5)
        closeIc.ZIndex = 250

        local hLine = Instance.new("Frame")
        hLine.AnchorPoint = Vector2.new(0, 1)
        hLine.Position = UDim2.new(0, 12, 1, 0)
        hLine.Size = UDim2.new(1, -24, 0, 1)
        hLine.BackgroundColor3 = pal.Divider
        hLine.BackgroundTransparency = pal.DividerTrans
        hLine.BorderSizePixel = 0
        hLine.ZIndex = 249
        hLine.Parent = header

        local results = Instance.new("ScrollingFrame")
        results.Name = "PaletteResults"
        results.BackgroundTransparency = 1
        results.BorderSizePixel = 0
        results.Position = UDim2.fromOffset(0, 48)
        results.Size = UDim2.new(1, 0, 1, -54)
        results.ScrollBarThickness = 0
        results.ScrollBarImageTransparency = 1
        results.AutomaticCanvasSize = Enum.AutomaticSize.Y
        results.CanvasSize = UDim2.fromOffset(0, 0)
        results.ZIndex = 248
        results.Parent = modal

        local rPad = Instance.new("UIPadding")
        rPad.PaddingTop = UDim.new(0, 4)
        rPad.PaddingBottom = UDim.new(0, 8)
        rPad.PaddingLeft = UDim.new(0, 10)
        rPad.PaddingRight = UDim.new(0, 10)
        rPad.Parent = results

        local rList = Instance.new("UIListLayout")
        rList.SortOrder = Enum.SortOrder.LayoutOrder
        rList.Padding = UDim.new(0, 4)
        rList.Parent = results

        local closed = false
        local escConn = nil
        local function dismiss()
            if closed then return end
            closed = true
            if escConn then pcall(function() escConn:Disconnect() end) end
            popSp:Destroy()
            if scrim and scrim.Parent then scrim:Destroy() end
            if onClosed then onClosed() end
        end

        local firstMatch = nil
        local function renderResults(query)
            for _, ch in ipairs(results:GetChildren()) do
                if ch:IsA("TextButton") or ch:IsA("TextLabel") then
                    ch:Destroy()
                end
            end

            local q = string.lower(query or "")
            local shown = 0
            firstMatch = nil

            for _, entry in ipairs(searchIndex) do
                local hay = string.lower(entry.Title .. " " .. (entry.TabTitle or "") .. " " .. (entry.Kind or ""))
                if q == "" or string.find(hay, q, 1, true) ~= nil then
                    shown = shown + 1
                    if not firstMatch then firstMatch = entry end
                    if shown > 24 then break end

                    local row = Instance.new("TextButton")
                    row.Name = "Res_" .. shown
                    row.Size = UDim2.new(1, 0, 0, 36)
                    row.BackgroundColor3 = pal.Mode == "Light" and Color3.fromRGB(255, 255, 255) or Theme.State.Accent
                    row.BackgroundTransparency = shown == 1 and (pal.Mode == "Light" and 0.45 or 0.88) or 1
                    row.BorderSizePixel = 0
                    row.Text = ""
                    row.AutoButtonColor = false
                    row.LayoutOrder = shown
                    row.ZIndex = 249
                    row.Parent = results

                    local rc = Instance.new("UICorner")
                    rc.CornerRadius = UDim.new(0, 10)
                    rc.Parent = row

                    local ric = Icons.Create(row, entry.Icon or "cube", 15, shown == 1 and Theme.State.Accent or pal.TextSecondary)
                    ric.AnchorPoint = Vector2.new(0, 0.5)
                    ric.Position = UDim2.new(0, 12, 0.5, 0)
                    ric.ZIndex = 250

                    local rTitle = Instance.new("TextLabel")
                    rTitle.BackgroundTransparency = 1
                    rTitle.Position = UDim2.fromOffset(36, 0)
                    rTitle.Size = UDim2.new(1, -126, 1, 0)
                    rTitle.Font = Enum.Font.GothamSemibold
                    rTitle.Text = entry.Title
                    rTitle.TextColor3 = pal.TextPrimary
                    rTitle.TextSize = 12
                    rTitle.TextXAlignment = Enum.TextXAlignment.Left
                    rTitle.TextTruncate = Enum.TextTruncate.AtEnd
                    rTitle.ZIndex = 250
                    rTitle.Parent = row

                    local tagPill = Instance.new("TextLabel")
                    tagPill.AnchorPoint = Vector2.new(1, 0.5)
                    tagPill.Position = UDim2.new(1, -10, 0.5, 0)
                    tagPill.Size = UDim2.new(0, 0, 0, 20)
                    tagPill.AutomaticSize = Enum.AutomaticSize.X
                    tagPill.BackgroundColor3 = pal.TrackOff
                    tagPill.BackgroundTransparency = 0.72
                    tagPill.BorderSizePixel = 0
                    tagPill.Font = Enum.Font.GothamMedium
                    tagPill.Text = (entry.TabTitle or "") .. " · " .. (entry.Kind or "")
                    tagPill.TextColor3 = pal.TextSecondary
                    tagPill.TextSize = 10
                    tagPill.ZIndex = 250
                    tagPill.Parent = row

                    local tpC = Instance.new("UICorner")
                    tpC.CornerRadius = UDim.new(1, 0)
                    tpC.Parent = tagPill
                    local tpP = Instance.new("UIPadding")
                    tpP.PaddingLeft = UDim.new(0, 8)
                    tpP.PaddingRight = UDim.new(0, 8)
                    tpP.Parent = tagPill

                    row.MouseEnter:Connect(function()
                        row.BackgroundTransparency = pal.Mode == "Light" and 0.40 or 0.85
                    end)
                    row.MouseLeave:Connect(function()
                        row.BackgroundTransparency = 1
                    end)
                    row.Activated:Connect(function()
                        dismiss()
                        if onSelectItem then onSelectItem(entry) end
                    end)
                end
            end

            if shown == 0 then
                local empty = Instance.new("TextLabel")
                empty.BackgroundTransparency = 1
                empty.Size = UDim2.new(1, 0, 0, 44)
                empty.Font = Enum.Font.Gotham
                empty.Text = "No matching tabs, controls, or scripts."
                empty.TextColor3 = pal.TextMuted
                empty.TextSize = 12
                empty.ZIndex = 249
                empty.Parent = results
            end
        end

        renderResults("")

        box:GetPropertyChangedSignal("Text"):Connect(function()
            renderResults(box.Text)
        end)

        box.FocusLost:Connect(function(enterPressed)
            if enterPressed and firstMatch then
                local target = firstMatch
                dismiss()
                if onSelectItem then onSelectItem(target) end
            end
        end)

        escConn = Services.UserInputService.InputBegan:Connect(function(inp)
            if inp.UserInputType == Enum.UserInputType.Keyboard and inp.KeyCode == Enum.KeyCode.Escape then
                dismiss()
            end
        end)

        scrim.Activated:Connect(dismiss)
        closeBtn.Activated:Connect(dismiss)

        if not Services.IsMobile() then
            task.defer(function()
                if box and box.Parent then
                    pcall(function() box:CaptureFocus() end)
                end
            end)
        end

        return dismiss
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

        -- Left cluster: Mobile menu button + Brand badge + Title + Tag pill + Breadcrumb active tab
        local leftCluster = Instance.new("Frame")
        leftCluster.Name = "LeftCluster"
        leftCluster.BackgroundTransparency = 1
        leftCluster.Position = UDim2.fromOffset(14, 0)
        leftCluster.Size = UDim2.new(1, -162, 1, 0)
        leftCluster.ClipsDescendants = true
        leftCluster.ZIndex = 13
        leftCluster.Parent = topBar

        local leftLayout = Instance.new("UIListLayout")
        leftLayout.FillDirection = Enum.FillDirection.Horizontal
        leftLayout.VerticalAlignment = Enum.VerticalAlignment.Center
        leftLayout.SortOrder = Enum.SortOrder.LayoutOrder
        leftLayout.Padding = UDim.new(0, 8)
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

        -- Optional status/version tag pill (e.g. "v2.0")
        local tagColorOverride = opts.TagColor
        local tagPill = Instance.new("TextLabel")
        tagPill.Name = "StatusTag"
        tagPill.Size = UDim2.new(0, 0, 0, 19)
        tagPill.AutomaticSize = Enum.AutomaticSize.X
        tagPill.BackgroundColor3 = tagColorOverride or Theme.State.Accent
        tagPill.BackgroundTransparency = 0.80
        tagPill.BorderSizePixel = 0
        tagPill.Font = Enum.Font.GothamBold
        tagPill.Text = tostring(opts.Tag or "")
        tagPill.TextSize = 10
        tagPill.Visible = opts.Tag ~= nil and tostring(opts.Tag) ~= ""
        tagPill.LayoutOrder = 4
        tagPill.ZIndex = 14
        tagPill.Parent = leftCluster

        local tagCorner = Instance.new("UICorner")
        tagCorner.CornerRadius = UDim.new(1, 0)
        tagCorner.Parent = tagPill

        local tagPad = Instance.new("UIPadding")
        tagPad.PaddingLeft = UDim.new(0, 7)
        tagPad.PaddingRight = UDim.new(0, 7)
        tagPad.Parent = tagPill

        local tagStroke = Instance.new("UIStroke")
        tagStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        tagStroke.Thickness = 1
        tagStroke.Color = tagColorOverride or Theme.State.Accent
        tagStroke.Transparency = 0.65
        tagStroke.Parent = tagPill

        local sepSlash = Instance.new("TextLabel")
        sepSlash.Name = "BreadcrumbSep"
        sepSlash.BackgroundTransparency = 1
        sepSlash.Size = UDim2.new(0, 8, 1, 0)
        sepSlash.Font = Enum.Font.Gotham
        sepSlash.Text = "/"
        sepSlash.TextSize = 13
        sepSlash.LayoutOrder = 5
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
        pageTitleLbl.LayoutOrder = 6
        pageTitleLbl.ZIndex = 14
        pageTitleLbl.Parent = leftCluster

        -- Right cluster: Search, Quick Light/Dark Toggle, Minimize & Close glass circles
        local winBtns = Instance.new("Frame")
        winBtns.Name = "WindowControls"
        winBtns.BackgroundTransparency = 1
        winBtns.AnchorPoint = Vector2.new(1, 0.5)
        winBtns.Position = UDim2.new(1, -12, 0.5, 0)
        winBtns.Size = UDim2.fromOffset(138, 30)
        winBtns.ZIndex = 14
        winBtns.Parent = topBar

        local wbLayout = Instance.new("UIListLayout")
        wbLayout.FillDirection = Enum.FillDirection.Horizontal
        wbLayout.HorizontalAlignment = Enum.HorizontalAlignment.Right
        wbLayout.VerticalAlignment = Enum.VerticalAlignment.Center
        wbLayout.SortOrder = Enum.SortOrder.LayoutOrder
        wbLayout.Padding = UDim.new(0, 6)
        wbLayout.Parent = winBtns

        local function makeCircleBtn(iconName, order, onClick, hoverColor)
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
                if hoverColor then
                    local hc = (hoverColor == "accent") and Theme.State.Accent or hoverColor
                    circle.BackgroundColor3 = hc
                    circle.BackgroundTransparency = 0.35
                    local lum = 0.299 * hc.R + 0.587 * hc.G + 0.114 * hc.B
                    Icons.SetColor(ic, lum > 0.72 and Color3.fromRGB(10, 16, 26) or Color3.new(1, 1, 1))
                end
            end)
            btn.MouseLeave:Connect(function()
                if hoverColor then
                    Glass._applySurfaceStyle(circleRec)
                    Icons.SetColor(ic, Theme.GetPalette().TextPrimary)
                end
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
        local navRowHeight = Services.IsMobile() and 34 or 32
        local navRowStep = navRowHeight + 3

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

        -- Crisp 3px rounded left accent bar anchored cleanly inside the active tab pill
        local navAccentBar = Instance.new("Frame")
        navAccentBar.Name = "ActiveAccentBar"
        navAccentBar.AnchorPoint = Vector2.new(0, 0.5)
        navAccentBar.Position = UDim2.new(0, 4, 0.5, 0)
        navAccentBar.Size = UDim2.fromOffset(3, 14)
        navAccentBar.BackgroundColor3 = Theme.State.Accent
        navAccentBar.BorderSizePixel = 0
        navAccentBar.ZIndex = 31
        navAccentBar.Parent = navPill

        local navAccCorner = Instance.new("UICorner")
        navAccCorner.CornerRadius = UDim.new(1, 0)
        navAccCorner.Parent = navAccentBar

        local navItemsHolder = Instance.new("Frame")
        navItemsHolder.Name = "NavItems"
        navItemsHolder.BackgroundTransparency = 1
        navItemsHolder.Size = UDim2.new(1, 0, 0, 0)
        navItemsHolder.AutomaticSize = Enum.AutomaticSize.Y
        navItemsHolder.ZIndex = 31
        navItemsHolder.Parent = navContainer

        local navLayout = Instance.new("UIListLayout")
        navLayout.SortOrder = Enum.SortOrder.LayoutOrder
        navLayout.Padding = UDim.new(0, 3)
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

        -- Desktop resize grip in bottom-right corner (clean subtle 2-line diagonal handle)
        local resizeGrip = Instance.new("TextButton")
        resizeGrip.Name = "ResizeGrip"
        resizeGrip.AnchorPoint = Vector2.new(1, 1)
        resizeGrip.Position = UDim2.new(1, -6, 1, -6)
        resizeGrip.Size = UDim2.fromOffset(18, 18)
        resizeGrip.BackgroundTransparency = 1
        resizeGrip.AutoButtonColor = false
        resizeGrip.Text = ""
        resizeGrip.ZIndex = 20
        resizeGrip.Parent = shellClip

        local gripLineA = Instance.new("Frame")
        gripLineA.AnchorPoint = Vector2.new(0.5, 0.5)
        gripLineA.Position = UDim2.fromOffset(10, 10)
        gripLineA.Size = UDim2.fromOffset(11, 1.5)
        gripLineA.Rotation = -45
        gripLineA.BackgroundTransparency = 0.55
        gripLineA.BorderSizePixel = 0
        gripLineA.ZIndex = 21
        gripLineA.Parent = resizeGrip
        Instance.new("UICorner", gripLineA).CornerRadius = UDim.new(1, 0)

        local gripLineB = Instance.new("Frame")
        gripLineB.AnchorPoint = Vector2.new(0.5, 0.5)
        gripLineB.Position = UDim2.fromOffset(13, 13)
        gripLineB.Size = UDim2.fromOffset(6, 1.5)
        gripLineB.Rotation = -45
        gripLineB.BackgroundTransparency = 0.55
        gripLineB.BorderSizePixel = 0
        gripLineB.ZIndex = 21
        gripLineB.Parent = resizeGrip
        Instance.new("UICorner", gripLineB).CornerRadius = UDim.new(1, 0)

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
        miniLabel.Size = UDim2.new(1, -56, 1, 0)
        miniLabel.Font = Enum.Font.GothamBold
        miniLabel.Text = titleText
        miniLabel.TextSize = 13
        miniLabel.TextXAlignment = Enum.TextXAlignment.Left
        miniLabel.TextTruncate = Enum.TextTruncate.AtEnd
        miniLabel.ZIndex = 164
        miniLabel.Parent = miniPill

        -- Subtle online status dot on the floating minimized pill
        local miniDot = Instance.new("Frame")
        miniDot.Name = "StatusDot"
        miniDot.AnchorPoint = Vector2.new(1, 0.5)
        miniDot.Position = UDim2.new(1, -13, 0.5, 0)
        miniDot.Size = UDim2.fromOffset(7, 7)
        miniDot.BackgroundColor3 = Theme.Accents.Green
        miniDot.BorderSizePixel = 0
        miniDot.ZIndex = 164
        miniDot.Parent = miniPill

        local miniDotCorner = Instance.new("UICorner")
        miniDotCorner.CornerRadius = UDim.new(1, 0)
        miniDotCorner.Parent = miniDot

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

            -- Hide bulky sidebar material controls on compact heights so all 6 tabs stay visible at once!
            -- (Light/Dark is 1 tap in the titlebar & full sliders live in Material Lab.)
            footer.Visible = (not isCompact) and (rootFrame.Size.Y.Offset >= 390)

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

        local pageSlideSpring = Spring.new(0, 420, 30, function(offsetY)
            if activeTab and activeTab.Page and activeTab.Page.Parent then
                activeTab.Page.Position = UDim2.fromOffset(0, offsetY)
            end
        end)

        local searchIndex = {}
        local closePaletteFn = nil
        local pillBaseTitle = titleText

        local windowApi = {
            ScreenGui = screenGui,
            Root = rootFrame,
            Overlay = overlayRoot,
            FooterTintSlider = footerTintSlider,
            FooterAppearance = footerAppearance,
            FooterPreset = footerPreset,
        }

        function windowApi:SetTag(text, color)
            tagPill.Text = tostring(text or "")
            tagPill.Visible = (text ~= nil and tostring(text) ~= "")
            if color then tagColorOverride = color end
            local col = tagColorOverride or Theme.State.Accent
            tagPill.BackgroundColor3 = col
            tagPill.TextColor3 = col
        end

        function windowApi:SetPillStatus(statusText, dotColor)
            if statusText and tostring(statusText) ~= "" then
                miniLabel.Text = pillBaseTitle .. "  •  " .. tostring(statusText)
                miniPill.Size = UDim2.fromOffset(212, 40)
            else
                miniLabel.Text = pillBaseTitle
                miniPill.Size = UDim2.fromOffset(178, 40)
            end
            if dotColor then
                miniDot.BackgroundColor3 = dotColor
            end
        end

        function windowApi:OpenSearch()
            if closePaletteFn then
                closePaletteFn()
                closePaletteFn = nil
                return
            end
            if not isOpen then self:SetVisible(true) end
            closePaletteFn = openCommandPalette(overlayRoot, searchIndex, function(entry)
                if entry.Tab then
                    windowApi:SelectTab(entry.Tab)
                    Glass.PlaySweep(shellRec)
                end
            end, function()
                closePaletteFn = nil
            end)
        end

        function windowApi:EditOpenButton(bOpts)
            bOpts = bOpts or {}
            if bOpts.Title then
                pillBaseTitle = tostring(bOpts.Title)
                miniLabel.Text = pillBaseTitle
            end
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
                if closePaletteFn then closePaletteFn() end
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
            if closePaletteFn then pcall(closePaletteFn) end
            for _, fn in ipairs(cleanupHooks) do pcall(fn) end
            for _, c in ipairs(connections) do pcall(function() c:Disconnect() end) end
            openSpring:Destroy()
            miniSpring:Destroy()
            navPillSpring:Destroy()
            pageSlideSpring:Destroy()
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

        -- 1. Quick Search / Command Palette button
        makeCircleBtn("search", 1, function()
            windowApi:OpenSearch()
        end, "accent")

        -- 2. Quick 1-Tap Dark / Light Theme Toggle button
        do
            local thCircle, thRec = Glass.CreateSurface({
                Name = "WinBtn_theme",
                Parent = winBtns,
                Role = "Control",
                Pill = true,
                Size = UDim2.fromOffset(28, 28),
                LayoutOrder = 2,
                ZIndex = 15,
            })
            local sunIc = Icons.Create(thCircle, "sun", 13, Color3.new(1, 1, 1))
            sunIc.AnchorPoint = Vector2.new(0.5, 0.5)
            sunIc.Position = UDim2.fromScale(0.5, 0.5)
            sunIc.ZIndex = 16

            local moonIc = Icons.Create(thCircle, "moon", 13, Color3.new(1, 1, 1))
            moonIc.AnchorPoint = Vector2.new(0.5, 0.5)
            moonIc.Position = UDim2.fromScale(0.5, 0.5)
            moonIc.ZIndex = 16

            local thBtn = Instance.new("TextButton")
            thBtn.BackgroundTransparency = 1
            thBtn.Size = UDim2.fromScale(1, 1)
            thBtn.Text = ""
            thBtn.AutoButtonColor = false
            thBtn.ZIndex = 17
            thBtn.Parent = thCircle

            Controls.BindTheme(thCircle, function(_, pal)
                local isDark = pal.Mode == "Dark"
                sunIc.Visible = isDark
                moonIc.Visible = not isDark
                Icons.SetColor(sunIc, pal.TextPrimary)
                Icons.SetColor(moonIc, pal.TextPrimary)
            end)

            thBtn.MouseEnter:Connect(function() Glass.PlaySweep(thRec) end)
            thBtn.Activated:Connect(function()
                local nextMode = Theme.GetPalette().Mode == "Dark" and "Light" or "Dark"
                Theme.SetAppearance(nextMode, Services.Lighting)
                Glass.PlaySweep(shellRec)
            end)
        end

        -- 3. Minimize & 4. Close buttons
        makeCircleBtn("minimize", 3, function()
            windowApi:SetVisible(false)
        end)

        makeCircleBtn("close", 4, function()
            windowApi:Alert({
                Title = "Unload " .. titleText .. "?",
                Message = "This will cleanly disconnect all scripts, remove backdrop blur, and unmount the CoreGui interface.",
                ConfirmText = "Unload",
                CancelText = "Minimize",
                Destructive = true,
                OnConfirm = function() windowApi:Destroy() end,
                OnCancel = function() windowApi:SetVisible(false) end,
            })
        end, Theme.Accents.Red)

        table.insert(connections, Services.UserInputService.InputBegan:Connect(function(input, gp)
            if gp or input.UserInputType ~= Enum.UserInputType.Keyboard then return end
            if input.KeyCode == toggleKey then
                windowApi:Toggle()
            elseif input.KeyCode == Enum.KeyCode.K and (
                Services.UserInputService:IsKeyDown(Enum.KeyCode.LeftControl)
                or Services.UserInputService:IsKeyDown(Enum.KeyCode.RightControl)
            ) then
                windowApi:OpenSearch()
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
            local tCol = tagColorOverride or state.Accent
            tagPill.BackgroundColor3 = tCol
            tagPill.TextColor3 = pal.Mode == "Light" and tCol:Lerp(Color3.fromRGB(0, 0, 0), 0.35) or tCol:Lerp(Color3.new(1, 1, 1), 0.25)
            tagStroke.Color = tCol
            navAccentBar.BackgroundColor3 = state.Accent
            sepSlash.TextColor3 = pal.TextMuted
            pageTitleLbl.TextColor3 = pal.TextSecondary
            headerLine.BackgroundColor3 = pal.Divider
            headerLine.BackgroundTransparency = pal.DividerTrans
            sideStroke.Color = pal.Divider
            sideStroke.Transparency = pal.DividerTrans
            appLabel.TextColor3 = pal.TextSecondary
            Icons.SetColor(menuIcon, pal.TextPrimary)
            gripLineA.BackgroundColor3 = pal.TextMuted
            gripLineB.BackgroundColor3 = pal.TextMuted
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

            if Theme.State.ReducedMotion then
                tabObj.Page.Position = UDim2.fromOffset(0, 0)
                pageSlideSpring:Snap(0)
            else
                pageSlideSpring:Snap(10)
                pageSlideSpring:SetTarget(0)
            end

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

            local tabApi = nil
            local function regForTab(entry)
                entry.Tab = tabApi
                entry.TabTitle = tTitle
                table.insert(searchIndex, entry)
            end

            tabApi = attachBuilders(page, overlayRoot, regForTab)
            tabApi.Index = idx
            tabApi.Title = tTitle
            tabApi.Page = page
            tabApi.NavButton = navBtn
            tabApi.Label = lbl
            tabApi.Icon = iconObj

            table.insert(searchIndex, {
                Title = tTitle,
                Kind = "Tab",
                Icon = tabOpts.Icon or "cube",
                Tab = tabApi,
                TabTitle = "Navigation",
                Instance = navBtn,
            })

            local cardOrder = 0
            function tabApi:AddCard(cOpts)
                cOpts = cOpts or {}
                cardOrder = cardOrder + 1
                cOpts.LayoutOrder = cOpts.LayoutOrder or cardOrder
                local cardFrame, contentFrame = Controls.CreateCard(page, cOpts)
                local cardApi = attachBuilders(contentFrame, overlayRoot, regForTab)
                cardApi.Card = cardFrame
                return cardApi
            end

            function tabApi:AddCollapsingSection(cOpts)
                cOpts = cOpts or {}
                cardOrder = cardOrder + 1
                cOpts.LayoutOrder = cOpts.LayoutOrder or cardOrder
                local cardFrame, bodyFrame = Feedback.CreateCollapsingSection(page, cOpts)
                local secApi = attachBuilders(bodyFrame, overlayRoot, regForTab)
                secApi.Card = cardFrame
                return secApi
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

        function S.CreateTextbox(tabWrap, title, desc, placeholder, cb)
            local card = ensureCard(tabWrap)
            if desc and desc ~= "" then
                card:AddLabel(tostring(desc), { Muted = true, TextSize = 11 })
            end
            local inp = card:AddInput({
                Title = tostring(title or "Input"),
                Placeholder = tostring(placeholder or ""),
                OnSubmit = function(txt, enterPressed)
                    if S.IsAlive() and cb then
                        cb(txt, enterPressed)
                    end
                end,
                Callback = function(txt)
                    if S.IsAlive() and cb then
                        cb(txt, false)
                    end
                end,
            })
            return inp.TextBox
        end
        S.CreateTextBox = S.CreateTextbox
        S.CreateInput = S.CreateTextbox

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

__modules["Hub"] = function()
    -- Reconnect Glass Hub :: Ready-to-Run CoreGui Script Hub Application
    -- Inspired by MasterKPG/rust-glass (Apple Liquid Glass aesthetics & Material Lab)

    local function runHub(Library)
        local Services = Library.Services
        local Spring   = Library.Spring
        local Theme    = Library.Theme
        local Glass    = Library.Glass
        local Icons    = Library.Icons

        local localPlayer = Services.WaitForGame(true)

        local CONFIG_PATH = "ReconnectGlassHub/config.json"

        -- Runtime feature states (cleanly torn down on hub Destroy)
        local runtime = {
            antiAfk = true,
            infiniteJump = false,
            noclip = false,
            fullbright = false,
            removeFog = false,
            blackScreen = false,
            walkSpeed = 16,
            jumpPower = 50,
            gravity = Services.Workspace.Gravity,
            fov = Services.Workspace.CurrentCamera and Services.Workspace.CurrentCamera.FieldOfView or 70,
            savedLighting = {
                Brightness = Services.Lighting.Brightness,
                ClockTime = Services.Lighting.ClockTime,
                FogEnd = Services.Lighting.FogEnd,
                GlobalShadows = Services.Lighting.GlobalShadows,
                Ambient = Services.Lighting.Ambient,
            },
            conns = {},
            blackScreenFrame = nil,
        }

        -- Load persisted glass appearance if available
        local function loadConfig()
            local raw = Services.SafeReadFile(CONFIG_PATH)
            if not raw then return nil end
            local ok, data = pcall(function()
                return Services.HttpService:JSONDecode(raw)
            end)
            return ok and typeof(data) == "table" and data or nil
        end

        local savedCfg = loadConfig()
        if savedCfg then
            if savedCfg.Preset and Theme.Presets[savedCfg.Preset] then
                Theme.ApplyPreset(savedCfg.Preset)
            end
            if typeof(savedCfg.GlassTint) == "number" then Theme.State.GlassTint = savedCfg.GlassTint end
            if typeof(savedCfg.RimIntensity) == "number" then Theme.State.RimIntensity = savedCfg.RimIntensity end
            if typeof(savedCfg.SheenIntensity) == "number" then Theme.State.SheenIntensity = savedCfg.SheenIntensity end
            if typeof(savedCfg.Dispersion) == "number" then Theme.State.Dispersion = savedCfg.Dispersion end
            if typeof(savedCfg.BlurAmount) == "number" then Theme.State.BlurAmount = savedCfg.BlurAmount end
            if typeof(savedCfg.BlurEnabled) == "boolean" then Theme.State.BlurEnabled = savedCfg.BlurEnabled end
            if typeof(savedCfg.AcrylicBlur) == "boolean" then Theme.State.AcrylicBlur = savedCfg.AcrylicBlur end
            if typeof(savedCfg.ReducedTransparency) == "boolean" then Theme.State.ReducedTransparency = savedCfg.ReducedTransparency end
            if typeof(savedCfg.ReducedMotion) == "boolean" then
                Theme.State.ReducedMotion = savedCfg.ReducedMotion
                Spring.SetReducedMotion(savedCfg.ReducedMotion)
            end
            if typeof(savedCfg.IncreaseContrast) == "boolean" then Theme.State.IncreaseContrast = savedCfg.IncreaseContrast end
        end

        local Window = Library:CreateWindow({
            Title = "Reconnect Hub",
            Subtitle = "Liquid Glass • CoreGui",
            Tag = "v2.0",
            Appearance = (savedCfg and savedCfg.Appearance) or "Dark",
            Preset = (savedCfg and savedCfg.Preset) or "Regular",
            ToggleKey = Enum.KeyCode.RightShift,
            Width = 640,
            Height = 420,
            SidebarWidth = 178,
        })

        local function saveConfig()
            local payload = {
                Appearance = Theme.State.Appearance,
                Preset = Theme.State.Preset,
                GlassTint = Theme.State.GlassTint,
                RimIntensity = Theme.State.RimIntensity,
                SheenIntensity = Theme.State.SheenIntensity,
                Dispersion = Theme.State.Dispersion,
                BlurEnabled = Theme.State.BlurEnabled,
                AcrylicBlur = Theme.State.AcrylicBlur,
                BlurAmount = Theme.State.BlurAmount,
                ReducedTransparency = Theme.State.ReducedTransparency,
                ReducedMotion = Theme.State.ReducedMotion,
                IncreaseContrast = Theme.State.IncreaseContrast,
            }
            local ok, json = pcall(function()
                return Services.HttpService:JSONEncode(payload)
            end)
            if ok and Services.SafeWriteFile(CONFIG_PATH, json) then
                Window:Notify({ Title = "Config Saved", Message = "Saved glass profile to " .. CONFIG_PATH, Type = "Success" })
            else
                Window:Notify({ Title = "File IO Unavailable", Message = "This executor does not expose writefile().", Type = "Warning" })
            end
        end

        -- Utility actions
        local function rejoinServer()
            Window:Notify({ Title = "Rejoining Server", Message = "Teleporting back to current PlaceId...", Type = "Info" })
            pcall(function()
                if #Services.Players:GetPlayers() <= 1 then
                    Services.TeleportService:Teleport(game.PlaceId, localPlayer)
                else
                    Services.TeleportService:TeleportToPlaceInstance(game.PlaceId, game.JobId, localPlayer)
                end
            end)
        end

        local function serverHop()
            Window:Notify({ Title = "Server Hopping", Message = "Searching for an open server instance...", Type = "Info" })
            task.spawn(function()
                local ok, body = pcall(function()
                    return game:HttpGet(
                        "https://games.roblox.com/v1/games/" .. tostring(game.PlaceId) .. "/servers/Public?sortOrder=Asc&limit=50"
                    )
                end)
                if ok and body then
                    local decOk, data = pcall(function()
                        return Services.HttpService:JSONDecode(body)
                    end)
                    if decOk and data and data.data then
                        for _, srv in ipairs(data.data) do
                            if srv.id ~= game.JobId and srv.playing < srv.maxPlayers then
                                pcall(function()
                                    Services.TeleportService:TeleportToPlaceInstance(game.PlaceId, srv.id, localPlayer)
                                end)
                                return
                            end
                        end
                    end
                end
                Window:Notify({ Title = "Server Hop Fallback", Message = "Joining random server via TeleportService.", Type = "Warning" })
                pcall(function()
                    Services.TeleportService:Teleport(game.PlaceId, localPlayer)
                end)
            end)
        end

        local function optimizeMap()
            local changed = 0
            for _, inst in ipairs(Services.Workspace:GetDescendants()) do
                if inst:IsA("ParticleEmitter") or inst:IsA("Trail") or inst:IsA("Smoke") or inst:IsA("Fire") then
                    pcall(function() inst.Enabled = false end)
                    changed = changed + 1
                elseif inst:IsA("BasePart") and inst.Material ~= Enum.Material.SmoothPlastic then
                    pcall(function()
                        inst.Material = Enum.Material.SmoothPlastic
                        inst.CastShadow = false
                    end)
                    changed = changed + 1
                end
            end
            pcall(function()
                Services.Lighting.GlobalShadows = false
                Services.Lighting.FogEnd = 9e9
            end)
            Window:Notify({
                Title = "Performance Boost Applied",
                Message = "Simplified " .. tostring(changed) .. " parts & effects.",
                Type = "Success",
            })
        end

        local toggleSync = {}

        local function setFullbright(enabled)
            runtime.fullbright = enabled and true or false
            if runtime.fullbright then
                Services.Lighting.Brightness = 2.2
                Services.Lighting.GlobalShadows = false
                Services.Lighting.Ambient = Color3.fromRGB(165, 165, 165)
            else
                Services.Lighting.Brightness = runtime.savedLighting.Brightness
                Services.Lighting.GlobalShadows = runtime.savedLighting.GlobalShadows
                Services.Lighting.Ambient = runtime.savedLighting.Ambient
            end
            if toggleSync.homeFullbright then toggleSync.homeFullbright:Set(runtime.fullbright, true) end
            if toggleSync.worldFullbright then toggleSync.worldFullbright:Set(runtime.fullbright, true) end
        end

        local function setAntiAfk(enabled)
            runtime.antiAfk = enabled and true or false
            if toggleSync.homeAntiAfk then toggleSync.homeAntiAfk:Set(runtime.antiAfk, true) end
            if toggleSync.playerAntiAfk then toggleSync.playerAntiAfk:Set(runtime.antiAfk, true) end
        end

        local function setBlackScreen(enabled)
            runtime.blackScreen = enabled and true or false
            if runtime.blackScreen then
                if not runtime.blackScreenFrame then
                    local bs = Instance.new("Frame")
                    bs.Name = "ReconnectBlackScreen"
                    bs.Size = UDim2.fromScale(1, 1)
                    bs.BackgroundColor3 = Color3.fromRGB(4, 6, 10)
                    bs.BorderSizePixel = 0
                    bs.ZIndex = 1
                    bs.Parent = Window.ScreenGui
                    runtime.blackScreenFrame = bs
                end
                runtime.blackScreenFrame.Visible = true
                pcall(function() Services.RunService:Set3dRenderingEnabled(false) end)
            else
                if runtime.blackScreenFrame then
                    runtime.blackScreenFrame.Visible = false
                end
                pcall(function() Services.RunService:Set3dRenderingEnabled(true) end)
            end
            if toggleSync.homeBlackScreen then toggleSync.homeBlackScreen:Set(runtime.blackScreen, true) end
            if toggleSync.worldBlackScreen then toggleSync.worldBlackScreen:Set(runtime.blackScreen, true) end
        end

        -- ============================================================
        -- TAB 1: HOME
        -- ============================================================
        local HomeTab = Window:CreateTab({ Title = "Home", Icon = "home" })

        -- Hero Profile Card (sleek compact height + accent avatar ring + live online badge)
        local profileCard = HomeTab:AddCard({ Name = "ProfileCard", PaddingTop = 10, PaddingBottom = 10 })
        do
            local profileRow = Instance.new("Frame")
            profileRow.BackgroundTransparency = 1
            profileRow.Size = UDim2.new(1, 0, 0, 48)
            profileRow.LayoutOrder = 1
            profileRow.ZIndex = 12
            profileRow.Parent = profileCard.Container

            local avatar = Instance.new("ImageLabel")
            avatar.Size = UDim2.fromOffset(44, 44)
            avatar.Position = UDim2.fromOffset(0, 2)
            avatar.BackgroundColor3 = Color3.fromRGB(26, 32, 44)
            avatar.BorderSizePixel = 0
            avatar.ZIndex = 13
            avatar.Parent = profileRow

            local avCorner = Instance.new("UICorner")
            avCorner.CornerRadius = UDim.new(1, 0)
            avCorner.Parent = avatar

            local avStroke = Instance.new("UIStroke")
            avStroke.Color = Theme.State.Accent
            avStroke.Thickness = 1.5
            avStroke.Transparency = 0.25
            avStroke.Parent = avatar

            -- Online status dot on bottom-right of avatar
            local avDot = Instance.new("Frame")
            avDot.AnchorPoint = Vector2.new(1, 1)
            avDot.Position = UDim2.new(1, 1, 1, 1)
            avDot.Size = UDim2.fromOffset(11, 11)
            avDot.BackgroundColor3 = Theme.Accents.Green
            avDot.BorderSizePixel = 0
            avDot.ZIndex = 15
            avDot.Parent = avatar

            local avDotC = Instance.new("UICorner")
            avDotC.CornerRadius = UDim.new(1, 0)
            avDotC.Parent = avDot

            local avDotSt = Instance.new("UIStroke")
            avDotSt.Color = Color3.fromRGB(16, 20, 28)
            avDotSt.Thickness = 2
            avDotSt.Parent = avDot

            task.spawn(function()
                local ok, img = pcall(function()
                    return Services.Players:GetUserThumbnailAsync(
                        localPlayer.UserId,
                        Enum.ThumbnailType.HeadShot,
                        Enum.ThumbnailSize.Size100x100
                    )
                end)
                if ok and img and avatar and avatar.Parent then
                    avatar.Image = img
                end
            end)

            local helloLbl = Instance.new("TextLabel")
            helloLbl.BackgroundTransparency = 1
            helloLbl.Position = UDim2.fromOffset(56, 3)
            helloLbl.Size = UDim2.new(1, -138, 0, 21)
            helloLbl.Font = Enum.Font.GothamBold
            helloLbl.Text = "Welcome, " .. localPlayer.DisplayName
            helloLbl.TextSize = 15
            helloLbl.TextXAlignment = Enum.TextXAlignment.Left
            helloLbl.TextTruncate = Enum.TextTruncate.AtEnd
            helloLbl.ZIndex = 13
            helloLbl.Parent = profileRow

            local metaLbl = Instance.new("TextLabel")
            metaLbl.BackgroundTransparency = 1
            metaLbl.Position = UDim2.fromOffset(56, 25)
            metaLbl.Size = UDim2.new(1, -138, 0, 17)
            metaLbl.Font = Enum.Font.Gotham
            metaLbl.Text = "@" .. localPlayer.Name .. "  •  " .. Services.GetExecutorName()
            metaLbl.TextSize = 11
            metaLbl.TextXAlignment = Enum.TextXAlignment.Left
            metaLbl.TextTruncate = Enum.TextTruncate.AtEnd
            metaLbl.ZIndex = 13
            metaLbl.Parent = profileRow

            -- Right-side CoreGui live badge pill
            local statusPill = Instance.new("Frame")
            statusPill.AnchorPoint = Vector2.new(1, 0.5)
            statusPill.Position = UDim2.new(1, 0, 0.5, 0)
            statusPill.Size = UDim2.fromOffset(74, 24)
            statusPill.BackgroundColor3 = Theme.Accents.Green
            statusPill.BackgroundTransparency = 0.84
            statusPill.BorderSizePixel = 0
            statusPill.ZIndex = 13
            statusPill.Parent = profileRow

            local spCorner = Instance.new("UICorner")
            spCorner.CornerRadius = UDim.new(1, 0)
            spCorner.Parent = statusPill

            local spStroke = Instance.new("UIStroke")
            spStroke.Color = Theme.Accents.Green
            spStroke.Thickness = 1
            spStroke.Transparency = 0.65
            spStroke.Parent = statusPill

            local spDot = Instance.new("Frame")
            spDot.AnchorPoint = Vector2.new(0, 0.5)
            spDot.Position = UDim2.new(0, 9, 0.5, 0)
            spDot.Size = UDim2.fromOffset(6, 6)
            spDot.BackgroundColor3 = Theme.Accents.Green
            spDot.BorderSizePixel = 0
            spDot.ZIndex = 14
            spDot.Parent = statusPill

            local spDotC = Instance.new("UICorner")
            spDotC.CornerRadius = UDim.new(1, 0)
            spDotC.Parent = spDot

            local spLbl = Instance.new("TextLabel")
            spLbl.BackgroundTransparency = 1
            spLbl.Position = UDim2.fromOffset(20, 0)
            spLbl.Size = UDim2.new(1, -24, 1, 0)
            spLbl.Font = Enum.Font.GothamBold
            spLbl.Text = "ONLINE"
            spLbl.TextColor3 = Theme.Accents.Green
            spLbl.TextSize = 10
            spLbl.TextXAlignment = Enum.TextXAlignment.Left
            spLbl.ZIndex = 14
            spLbl.Parent = statusPill

            local unsubProfile = Theme.Subscribe(function(state, pal)
                if helloLbl and helloLbl.Parent then helloLbl.TextColor3 = pal.TextPrimary end
                if metaLbl and metaLbl.Parent then metaLbl.TextColor3 = pal.TextSecondary end
                if avStroke and avStroke.Parent then avStroke.Color = state.Accent end
                if avDotSt and avDotSt.Parent then avDotSt.Color = pal.CardBg end
                if spLbl and spLbl.Parent then
                    spLbl.TextColor3 = pal.Mode == "Light" and Color3.fromRGB(22, 138, 56) or Theme.Accents.Green
                end
            end)
            helloLbl.TextColor3 = Theme.GetPalette().TextPrimary
            metaLbl.TextColor3 = Theme.GetPalette().TextSecondary
            avDotSt.Color = Theme.GetPalette().CardBg
            Window:OnCleanup(unsubProfile)
        end

        -- Live 4-Tile Liquid Glass KPI Stat Grid
        local statGrid = HomeTab:AddStatGrid({
            { Key = "fps", Label = "FPS", Value = "60", Icon = "bolt", Color = Theme.Accents.Green },
            { Key = "ping", Label = "Ping", Value = "-- ms", Icon = "wifi", Color = Theme.Accents.Cyan },
            { Key = "mem", Label = "Memory", Value = "-- MB", Icon = "cpu", Color = Theme.Accents.Purple },
            { Key = "players", Label = "Players", Value = tostring(#Services.Players:GetPlayers()), Icon = "users", Color = Theme.Accents.Blue },
        }, { Height = 58 })

        -- Quick Actions Glass Button Group (compact so Profile + Stats + Actions fit above the fold!)
        local quickCard = HomeTab:AddCard({
            Title = "Quick Actions",
            Icon = "bolt",
            Badge = "TOOLS",
            PaddingTop = 10,
            PaddingBottom = 10,
        })
        quickCard:AddButtonGroup({
            { Text = "Rejoin", Icon = "refresh", Callback = rejoinServer },
            { Text = "Server Hop", Icon = "globe", Callback = serverHop },
            { Text = "Boost FPS", Icon = "bolt", Callback = optimizeMap },
            {
                Text = "Copy JobId",
                Icon = "copy",
                Callback = function()
                    if Services.SetClipboard(game.JobId) then
                        Window:Notify({ Title = "Copied", Message = "Server JobId copied to clipboard.", Type = "Success" })
                    else
                        Window:Notify({ Title = "JobId", Message = tostring(game.JobId), Type = "Info" })
                    end
                end,
            },
        }, { FullWidth = true, Height = 34 })

        -- Quick Synced Toggles Card on Home
        do
            local qtCard = HomeTab:AddCard({
                Title = "Quick Toggles",
                Subtitle = "Tap anywhere on a row to toggle essential utilities.",
                Icon = "sliders",
                Badge = "SYNC",
            })
            toggleSync.homeAntiAfk = qtCard:AddToggle({
                Title = "Anti-AFK Guard",
                Icon = "shield",
                IconColor = Theme.Accents.Cyan,
                Default = runtime.antiAfk,
                Callback = setAntiAfk,
            })
            qtCard:AddDivider()
            toggleSync.homeFullbright = qtCard:AddToggle({
                Title = "Fullbright Lighting",
                Icon = "sun",
                IconColor = Theme.Accents.Orange,
                Default = runtime.fullbright,
                Callback = setFullbright,
            })
            qtCard:AddDivider()
            toggleSync.homeBlackScreen = qtCard:AddToggle({
                Title = "Black Screen CPU Saver",
                Icon = "moon",
                IconColor = Theme.Accents.Purple,
                Default = runtime.blackScreen,
                Callback = setBlackScreen,
            })
        end

        -- Live Client Telemetry Card
        local perfCard = HomeTab:AddCard({
            Title = "Live Telemetry",
            Subtitle = "Real-time frame rate, network ping, and client memory.",
            Icon = "activity",
            Badge = "LIVE",
            BadgeColor = Theme.Accents.Green,
        })
        local fpsBar = perfCard:AddProgress({ Title = "Frame Rate", Default = 1, Color = Theme.Accents.Green })
        local pingBar = perfCard:AddProgress({ Title = "Network Ping", Default = 0.2, Color = Theme.Accents.Cyan })
        local memBar = perfCard:AddProgress({ Title = "Memory Usage", Default = 0.35, Color = Theme.Accents.Purple })

        -- ============================================================
        -- TAB 2: SCRIPTS (Built-in Hub + Custom Script Executor)
        -- ============================================================
        local ScriptsTab = Window:CreateTab({ Title = "Scripts", Icon = "scripts" })

        local filterCard = ScriptsTab:AddCard({
            Title = "Script Library",
            Subtitle = "Search, filter, and launch verified utilities or save your own Lua snippets.",
            Icon = "scripts",
            Badge = "LIBRARY",
        })

        local activeCategory = "All"
        local searchQuery = ""
        local scriptCards = {}

        local function applyScriptFilter()
            local q = string.lower(searchQuery)
            for _, entry in ipairs(scriptCards) do
                local catMatch = (activeCategory == "All") or (entry.Category == activeCategory)
                local textMatch = (q == "")
                    or (string.find(string.lower(entry.Name), q, 1, true) ~= nil)
                    or (string.find(string.lower(entry.Description), q, 1, true) ~= nil)
                entry.Card:SetVisible(catMatch and textMatch)
            end
        end

        filterCard:AddSearch({
            Placeholder = "Search scripts by name or feature...",
            Callback = function(txt)
                searchQuery = txt
                applyScriptFilter()
            end,
        })

        filterCard:AddSegmented({
            Options = { "All", "Reconnect", "Player", "Utility" },
            Default = "All",
            FullWidth = true,
            Callback = function(cat)
                activeCategory = cat
                applyScriptFilter()
            end,
        })

        local builtinScripts = {
            {
                Name = "Anti-AFK Guard",
                Category = "Reconnect",
                Icon = "shield",
                Color = Theme.Accents.Cyan,
                Description = "Intercepts Idled signals with VirtualUser to prevent 20-minute idle kicks.",
                Code = "-- Built-in Anti-AFK Guard enabled via Reconnect Glass Hub",
                Run = function()
                    setAntiAfk(true)
                    Window:Notify({ Title = "Anti-AFK Active", Message = "Idle kick protection is running.", Type = "Success" })
                end,
            },
            {
                Name = "Instant Server Rejoin",
                Category = "Reconnect",
                Icon = "refresh",
                Color = Theme.Accents.Blue,
                Description = "Reconnects you cleanly to the same server instance (or PlaceId if solo).",
                Code = 'game:GetService("TeleportService"):TeleportToPlaceInstance(game.PlaceId, game.JobId, game:GetService("Players").LocalPlayer)',
                Run = rejoinServer,
            },
            {
                Name = "Smart Server Hop",
                Category = "Reconnect",
                Icon = "globe",
                Color = Theme.Accents.Teal,
                Description = "Queries public servers for the current experience and joins a fresh non-full server.",
                Code = "-- Smart Public Server Hop",
                Run = serverHop,
            },
            {
                Name = "FPS & Map Optimizer",
                Category = "Utility",
                Icon = "bolt",
                Color = Theme.Accents.Orange,
                Description = "Disables heavy particle emitters, shadows, and complex part materials for smoother FPS.",
                Code = "-- Reconnect Extreme FPS Optimizer",
                Run = optimizeMap,
            },
            {
                Name = "Fullbright Lighting",
                Category = "Utility",
                Icon = "sun",
                Color = Theme.Accents.Purple,
                Description = "Removes darkness and fog across the map for crystal-clear visibility.",
                Code = 'local L=game:GetService("Lighting"); L.Brightness=2; L.ClockTime=14; L.FogEnd=1e5; L.GlobalShadows=false',
                Run = function()
                    setFullbright(true)
                    Services.Lighting.ClockTime = 14
                    Services.Lighting.FogEnd = 100000
                    Window:Notify({ Title = "Fullbright Enabled", Message = "Map lighting boosted.", Type = "Success" })
                end,
            },
            {
                Name = "Speed + Jump Preset",
                Category = "Player",
                Icon = "movement",
                Color = Theme.Accents.Green,
                Description = "Quickly applies WalkSpeed 32 and JumpPower 75 with Infinite Jump enabled.",
                Code = 'local h=game.Players.LocalPlayer.Character.Humanoid; h.WalkSpeed=32; h.JumpPower=75',
                Run = function()
                    runtime.walkSpeed = 32
                    runtime.jumpPower = 75
                    runtime.infiniteJump = true
                    local hum = localPlayer.Character and localPlayer.Character:FindFirstChildOfClass("Humanoid")
                    if hum then
                        hum.WalkSpeed = 32
                        hum.JumpPower = 75
                    end
                    Window:Notify({ Title = "Movement Boost", Message = "WalkSpeed 32, JumpPower 75, InfJump ON.", Type = "Success" })
                end,
            },
        }

        for _, sc in ipairs(builtinScripts) do
            local cardObj = ScriptsTab:AddScriptCard({
                Name = sc.Name,
                Category = sc.Category,
                Icon = sc.Icon,
                BadgeColor = sc.Color,
                Description = sc.Description,
                OnExecute = sc.Run,
                OnCopy = function()
                    if Services.SetClipboard(sc.Code) then
                        Window:Notify({ Title = "Copied Script", Message = sc.Name .. " copied to clipboard.", Type = "Success" })
                    else
                        Window:Notify({ Title = "Clipboard Unsupported", Message = "Executor has no setclipboard().", Type = "Warning" })
                    end
                end,
            })
            table.insert(scriptCards, {
                Name = sc.Name,
                Category = sc.Category,
                Description = sc.Description,
                Card = cardObj,
            })
        end

        -- Custom Lua Executor Card
        local execCard = ScriptsTab:AddCard({
            Title = "Quick Lua Runner",
            Subtitle = "Run custom Luau snippets directly or save them to your live Script Library.",
            Icon = "terminal",
            Badge = "LUAU",
        })
        local snippetNameInput = execCard:AddInput({
            Placeholder = "Snippet name (optional, for saving to library)...",
        })
        local codeInput = execCard:AddInput({
            MultiLine = true,
            Height = 104,
            Placeholder = 'print("Hello from Reconnect Liquid Glass Hub!")',
        })
        local function runLuaSource(src)
            local loader = loadstring or load
            if typeof(loader) ~= "function" then
                Window:Notify({ Title = "Unsupported", Message = "loadstring() is unavailable in this environment.", Type = "Error" })
                return
            end
            local fn, compileErr = loader(src)
            if not fn then
                Window:Notify({ Title = "Syntax Error", Message = tostring(compileErr), Type = "Error", Duration = 5 })
                return
            end
            local ok, runErr = pcall(fn)
            if ok then
                Window:Notify({ Title = "Executed", Message = "Custom script ran cleanly.", Type = "Success" })
            else
                Window:Notify({ Title = "Runtime Error", Message = tostring(runErr), Type = "Error", Duration = 5 })
            end
        end
        execCard:AddButtonRow({
            {
                Text = "Execute",
                Icon = "play",
                Style = "Prominent",
                Callback = function()
                    local src = codeInput:Get()
                    if src == "" then
                        Window:Notify({ Title = "Empty Editor", Message = "Paste a script before executing.", Type = "Warning" })
                        return
                    end
                    runLuaSource(src)
                end,
            },
            {
                Text = "Save to Library",
                Icon = "save",
                Style = "Tinted",
                Callback = function()
                    local src = codeInput:Get()
                    if src == "" then
                        Window:Notify({ Title = "Nothing to Save", Message = "Enter Lua code before saving.", Type = "Warning" })
                        return
                    end
                    local title = snippetNameInput:Get()
                    if title == "" then
                        title = "Custom Snippet #" .. tostring(#scriptCards + 1)
                    end
                    local cardObj = ScriptsTab:AddScriptCard({
                        Name = title,
                        Category = "Utility",
                        Icon = "terminal",
                        BadgeColor = Theme.State.Accent,
                        Description = "Saved custom snippet (" .. tostring(#src) .. " chars).",
                        OnExecute = function() runLuaSource(src) end,
                        OnCopy = function()
                            if Services.SetClipboard(src) then
                                Window:Notify({ Title = "Copied", Message = title .. " copied to clipboard.", Type = "Success" })
                            end
                        end,
                    })
                    table.insert(scriptCards, {
                        Name = title,
                        Category = "Utility",
                        Description = "Saved custom snippet",
                        Card = cardObj,
                    })
                    applyScriptFilter()
                    snippetNameInput:Set("")
                    Window:Notify({ Title = "Saved to Library", Message = title .. " added to Scripts tab.", Type = "Success" })
                end,
            },
            {
                Text = "Clear",
                Icon = "trash",
                Style = "Regular",
                Callback = function()
                    codeInput:Set("")
                    snippetNameInput:Set("")
                end,
            },
        })

        -- ============================================================
        -- TAB 3: PLAYER & MOVEMENT (Liquid Lens Sliders & Switches)
        -- ============================================================
        local PlayerTab = Window:CreateTab({ Title = "Player", Icon = "player" })

        local moveCard = PlayerTab:AddCard({
            Title = "Movement Sliders",
            Subtitle = "Drag any slider — the thumb lifts into a clear glass lens and stretches with motion.",
            Icon = "bolt",
        })

        local wsSlider = moveCard:AddSlider({
            Title = "WalkSpeed",
            Min = 8,
            Max = 150,
            Step = 1,
            Default = 16,
            Color = Theme.Accents.Blue,
            Callback = function(v)
                runtime.walkSpeed = v
                local hum = localPlayer.Character and localPlayer.Character:FindFirstChildOfClass("Humanoid")
                if hum then hum.WalkSpeed = v end
            end,
        })

        local jpSlider = moveCard:AddSlider({
            Title = "JumpPower",
            Min = 20,
            Max = 200,
            Step = 1,
            Default = 50,
            Color = Theme.Accents.Orange,
            Callback = function(v)
                runtime.jumpPower = v
                local hum = localPlayer.Character and localPlayer.Character:FindFirstChildOfClass("Humanoid")
                if hum then
                    hum.UseJumpPower = true
                    hum.JumpPower = v
                end
            end,
        })

        local gravSlider = moveCard:AddSlider({
            Title = "Workspace Gravity",
            Min = 20,
            Max = 300,
            Step = 1,
            Default = math.floor(runtime.gravity + 0.5),
            Color = Theme.Accents.Purple,
            Callback = function(v)
                runtime.gravity = v
                Services.Workspace.Gravity = v
            end,
        })

        local fovSlider = moveCard:AddSlider({
            Title = "Camera Field of View",
            Min = 40,
            Max = 120,
            Step = 1,
            Default = math.floor(runtime.fov + 0.5),
            Suffix = "°",
            Color = Theme.Accents.Pink,
            Callback = function(v)
                runtime.fov = v
                local cam = Services.Workspace.CurrentCamera
                if cam then cam.FieldOfView = v end
            end,
        })

        local charSwitches = PlayerTab:AddCard({
            Title = "Character Abilities",
            Subtitle = "Physics-driven liquid switches with clean automatic teardown.",
            Icon = "player",
        })

        charSwitches:AddToggle({
            Title = "Infinite Jump",
            Description = "Jump repeatedly in mid-air via JumpRequest.",
            Icon = "bolt",
            IconColor = Theme.Accents.Green,
            Default = false,
            Callback = function(on) runtime.infiniteJump = on end,
        })
        charSwitches:AddDivider()
        charSwitches:AddToggle({
            Title = "Noclip",
            Description = "Disable character part collisions while moving.",
            Icon = "ghost",
            IconColor = Theme.Accents.Blue,
            Default = false,
            Callback = function(on)
                runtime.noclip = on
                if not on and localPlayer.Character then
                    for _, p in ipairs(localPlayer.Character:GetDescendants()) do
                        if p:IsA("BasePart") then p.CanCollide = true end
                    end
                end
            end,
        })
        charSwitches:AddDivider()
        toggleSync.playerAntiAfk = charSwitches:AddToggle({
            Title = "Anti-AFK Protection",
            Description = "Automatically prevents 20-minute idle disconnect.",
            Icon = "shield",
            IconColor = Theme.Accents.Cyan,
            Default = true,
            Callback = setAntiAfk,
        })

        PlayerTab:AddButtonRow({
            {
                Text = "Reset Movement",
                Icon = "refresh",
                Style = "Regular",
                Callback = function()
                    wsSlider:Set(16)
                    jpSlider:Set(50)
                    gravSlider:Set(196)
                    fovSlider:Set(70)
                    Window:Notify({ Title = "Movement Reset", Message = "Restored default WalkSpeed, Jump, Gravity & FOV.", Type = "Info" })
                end,
            },
            {
                Text = "Respawn Character",
                Icon = "warn",
                Style = "Tinted",
                Color = Theme.Accents.Red,
                Callback = function()
                    local hum = localPlayer.Character and localPlayer.Character:FindFirstChildOfClass("Humanoid")
                    if hum then hum.Health = 0 end
                end,
            },
        })

        -- ============================================================
        -- TAB 4: WORLD & VISUALS
        -- ============================================================
        local WorldTab = Window:CreateTab({ Title = "World", Icon = "world" })

        local envCard = WorldTab:AddCard({
            Title = "Environment & Rendering",
            Subtitle = "Lighting overrides, CPU saver, and FPS controls.",
            Icon = "sun",
        })

        toggleSync.worldFullbright = envCard:AddToggle({
            Title = "Fullbright",
            Icon = "sun",
            IconColor = Theme.Accents.Orange,
            Default = false,
            Callback = setFullbright,
        })
        envCard:AddDivider()
        envCard:AddToggle({
            Title = "Remove Atmospheric Fog",
            Icon = "eye",
            IconColor = Theme.Accents.Teal,
            Default = false,
            Callback = function(on)
                runtime.removeFog = on
                Services.Lighting.FogEnd = on and 1000000 or runtime.savedLighting.FogEnd
            end,
        })
        envCard:AddDivider()
        toggleSync.worldBlackScreen = envCard:AddToggle({
            Title = "Black Screen CPU Saver",
            Description = "Disables 3D world rendering while keeping the Glass Hub active.",
            Icon = "moon",
            IconColor = Theme.Accents.Purple,
            Default = false,
            Callback = setBlackScreen,
        })
        envCard:AddDivider()
        envCard:AddSlider({
            Title = "Time of Day",
            Min = 0,
            Max = 24,
            Step = 0.5,
            Default = math.floor(Services.Lighting.ClockTime * 2 + 0.5) / 2,
            Suffix = "h",
            Color = Theme.Accents.Cyan,
            Callback = function(v)
                Services.Lighting.ClockTime = v
            end,
        })

        local fpsCard = WorldTab:AddCard({
            Title = "Frame Rate Cap",
            Subtitle = "Requires executor setfpscap() support.",
            Icon = "activity",
        })
        fpsCard:AddStepper({
            Title = "Target FPS Cap",
            Icon = "bolt",
            IconColor = Theme.Accents.Green,
            Min = 15,
            Max = 240,
            Step = 15,
            Default = 60,
            Suffix = " FPS",
            Callback = function(cap)
                if typeof(setfpscap) == "function" then
                    pcall(setfpscap, cap)
                    Window:Notify({ Title = "FPS Cap Updated", Message = "Set FPS cap to " .. tostring(cap), Type = "Success" })
                else
                    Window:Notify({ Title = "Unavailable", Message = "setfpscap() not supported by this executor.", Type = "Warning" })
                end
            end,
        })

        -- ============================================================
        -- TAB 5: MATERIAL LAB (Direct Homage to MasterKPG/rust-glass!)
        -- ============================================================
        local LabTab = Window:CreateTab({ Title = "Material Lab", Icon = "lab" })

        -- Interactive "Drag me" Clear Glass Lens playground (exact homage to lab-clear.jpg!)
        local lensStageCard = LabTab:AddCard({
            Title = "Interactive Glass Lens",
            Subtitle = "Drag the floating crystal lens below to inspect specular rim light & sheen.",
            Icon = "lab",
            Badge = "INTERACTIVE",
        })
        local stageBox = Instance.new("Frame")
        stageBox.Name = "LensStage"
        stageBox.Size = UDim2.new(1, 0, 0, 118)
        stageBox.BackgroundColor3 = Color3.fromRGB(16, 20, 32)
        stageBox.BackgroundTransparency = 0.45
        stageBox.ClipsDescendants = true
        stageBox.BorderSizePixel = 0
        stageBox.LayoutOrder = 2
        stageBox.ZIndex = 12
        stageBox.Parent = lensStageCard.Container

        local stageCorner = Instance.new("UICorner")
        stageCorner.CornerRadius = UDim.new(0, 14)
        stageCorner.Parent = stageBox

        local stageStroke = Instance.new("UIStroke")
        stageStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        stageStroke.Color = Color3.fromRGB(255, 255, 255)
        stageStroke.Thickness = 1
        stageStroke.Transparency = 0.78
        stageStroke.Parent = stageBox

        -- Decorative aurora ribbon stripe behind the lens so refraction/transparency pops
        local ribbon = Instance.new("Frame")
        ribbon.Size = UDim2.new(1.3, 0, 0, 38)
        ribbon.AnchorPoint = Vector2.new(0.5, 0.5)
        ribbon.Position = UDim2.fromScale(0.5, 0.52)
        ribbon.Rotation = -11
        ribbon.BorderSizePixel = 0
        ribbon.ZIndex = 13
        ribbon.Parent = stageBox
        local ribGrad = Instance.new("UIGradient")
        ribGrad.Color = ColorSequence.new({
            ColorSequenceKeypoint.new(0, Color3.fromRGB(10, 132, 255)),
            ColorSequenceKeypoint.new(0.5, Color3.fromRGB(34, 211, 238)),
            ColorSequenceKeypoint.new(1, Color3.fromRGB(191, 90, 242)),
        })
        ribGrad.Parent = ribbon

        local dragLens = Glass.CreateSurface({
            Name = "DragMeLens",
            Parent = stageBox,
            Role = "Lens",
            Radius = 26,
            Acrylic = false,
            Shadow = true,
            AnchorPoint = Vector2.new(0.5, 0.5),
            Position = UDim2.fromScale(0.5, 0.5),
            Size = UDim2.fromOffset(170, 82),
            StrokeThickness = 1.25,
            ZIndex = 15,
        })

        local dragLbl = Instance.new("TextLabel")
        dragLbl.BackgroundTransparency = 1
        dragLbl.Size = UDim2.fromScale(1, 1)
        dragLbl.Font = Enum.Font.GothamBold
        dragLbl.Text = "Drag me"
        dragLbl.TextColor3 = Color3.fromRGB(255, 255, 255)
        dragLbl.TextSize = 14
        dragLbl.ZIndex = 17
        dragLbl.Parent = dragLens

        -- Dragging constrained smoothly inside stageBox (single-touch tracked + scroll-locked for mobile)
        do
            dragLens.Active = true
            local draggingLens = false
            local lensTouch = nil
            local lockedScroll = nil
            local lStart = nil
            local lOrigin = nil
            local function unlockLensScroll()
                if lockedScroll and lockedScroll.Parent then
                    lockedScroll.ScrollingEnabled = true
                end
                lockedScroll = nil
            end
            dragLens.InputBegan:Connect(function(inp)
                local isTouch = inp.UserInputType == Enum.UserInputType.Touch
                if inp.UserInputType == Enum.UserInputType.MouseButton1 or isTouch then
                    draggingLens = true
                    lensTouch = isTouch and inp or nil
                    lStart = inp.Position
                    lOrigin = dragLens.Position
                    local sc = dragLens:FindFirstAncestorOfClass("ScrollingFrame")
                    if sc and sc.ScrollingEnabled then
                        lockedScroll = sc
                        lockedScroll.ScrollingEnabled = false
                    end
                end
            end)
            table.insert(runtime.conns, Services.UserInputService.InputChanged:Connect(function(inp)
                if not draggingLens or not lStart or not lOrigin then return end
                local matched = lensTouch and (inp == lensTouch) or (not lensTouch and inp.UserInputType == Enum.UserInputType.MouseMovement)
                if matched then
                    local d = inp.Position - lStart
                    local halfW = math.max(20, stageBox.AbsoluteSize.X * 0.5 - 88)
                    local halfH = math.max(10, stageBox.AbsoluteSize.Y * 0.5 - 42)
                    dragLens.Position = UDim2.new(
                        0.5, math.clamp(lOrigin.X.Offset + d.X, -halfW, halfW),
                        0.5, math.clamp(lOrigin.Y.Offset + d.Y, -halfH, halfH)
                    )
                end
            end))
            table.insert(runtime.conns, Services.UserInputService.InputEnded:Connect(function(inp)
                if not draggingLens then return end
                if lensTouch then
                    if inp == lensTouch then
                        draggingLens = false
                        lensTouch = nil
                        unlockLensScroll()
                    end
                elseif inp.UserInputType == Enum.UserInputType.MouseButton1 then
                    draggingLens = false
                    unlockLensScroll()
                end
            end))
        end

        local matCard = LabTab:AddCard({
            Title = "Material Properties",
            Subtitle = "Tune glass optics live — every panel updates immediately.",
            Icon = "sliders",
        })

        local labPresetSeg = matCard:AddSegmented({
            Options = { "Regular", "Clear", "Thick", "Lens" },
            Default = Theme.State.Preset,
            FullWidth = true,
            Callback = function(preset)
                Theme.ApplyPreset(preset)
            end,
        })

        local sTint = matCard:AddSlider({
            Title = "Glass Tint (Clear to Tinted)",
            Min = 0, Max = 100, Step = 1,
            Default = math.floor(Theme.State.GlassTint * 100 + 0.5),
            Suffix = "%",
            Callback = function(v) Theme.Set("GlassTint", v / 100) end,
        })
        local sRim = matCard:AddSlider({
            Title = "Specular Rim Light",
            Min = 0, Max = 100, Step = 1,
            Default = math.floor(Theme.State.RimIntensity * 100 + 0.5),
            Suffix = "%",
            Callback = function(v) Theme.Set("RimIntensity", v / 100) end,
        })
        local sDisp = matCard:AddSlider({
            Title = "Chromatic Dispersion",
            Min = 0, Max = 100, Step = 1,
            Default = math.floor(Theme.State.Dispersion * 100 + 0.5),
            Suffix = "%",
            Callback = function(v) Theme.Set("Dispersion", v / 100) end,
        })
        local sSheen = matCard:AddSlider({
            Title = "Inner Gloss Sheen",
            Min = 0, Max = 100, Step = 1,
            Default = math.floor(Theme.State.SheenIntensity * 100 + 0.5),
            Suffix = "%",
            Callback = function(v) Theme.Set("SheenIntensity", v / 100) end,
        })
        local sBlur = matCard:AddSlider({
            Title = "Backdrop Blur Radius",
            Min = 0, Max = 24, Step = 1,
            Default = Theme.State.BlurAmount,
            Suffix = "px",
            Callback = function(v) Theme.Set("BlurAmount", v) end,
        })
        local sRadius = matCard:AddSlider({
            Title = "Corner Radius",
            Min = 8, Max = 30, Step = 1,
            Default = Theme.State.CornerRadius,
            Suffix = "px",
            Callback = function(v)
                Theme.State.CardRadius = math.max(8, v - 6)
                Theme.Set("CornerRadius", v)
            end,
        })
        local sParallax = matCard:AddSlider({
            Title = "Cursor Specular Parallax",
            Min = 0, Max = 100, Step = 1,
            Default = math.floor(Theme.State.Parallax * 100 + 0.5),
            Suffix = "%",
            Callback = function(v) Theme.Set("Parallax", v / 100) end,
        })

        matCard:AddColorPicker({
            Title = "Accent & Button Color",
            Default = Theme.State.Accent,
            Callback = function(col)
                Theme.Set("Accent", col)
            end,
        })

        -- Live Button Color & Style Showcase
        local btnLabCard = LabTab:AddCard({
            Title = "Dynamic Button Colors",
            Subtitle = "Buttons adapt to Theme Accent automatically or support runtime btn:SetColor(Color3).",
            Icon = "palette",
        })
        local _, demoBtns = btnLabCard:AddButtonRow({
            { Text = "Prominent", Icon = "bolt", Style = "Prominent" },
            { Text = "Tinted", Icon = "lab", Style = "Tinted" },
            { Text = "Outline", Icon = "shield", Style = "Outline" },
            { Text = "Regular", Icon = "settings", Style = "Regular" },
        })
        local cycleColors = {
            Theme.Accents.Cyan,
            Theme.Accents.Blue,
            Theme.Accents.Green,
            Theme.Accents.Orange,
            Theme.Accents.Purple,
            Theme.Accents.Pink,
            Theme.Accents.Red,
        }
        local cycleIdx = 1
        btnLabCard:AddButton({
            Text = "Cycle Custom Button Color",
            Icon = "palette",
            Style = "Tinted",
            Color = Theme.Accents.Purple,
            Callback = function()
                cycleIdx = (cycleIdx % #cycleColors) + 1
                local nextCol = cycleColors[cycleIdx]
                demoBtns[1]:SetColor(nextCol)
                demoBtns[2]:SetColor(nextCol)
                demoBtns[3]:SetColor(nextCol)
                Window:Notify({ Title = "Button Color Changed", Message = "Applied custom Color3 via btn:SetColor().", Type = "Info" })
            end,
        })

        -- New Liquid Glass Controls Showcase (Checkboxes + Radio Group)
        do
            local widgetCard = LabTab:AddCard({
                Title = "Liquid Controls Preview",
                Subtitle = "Spring checkboxes and radio selectors matching the rust-glass system.",
                Icon = "layers",
                Badge = "NEW",
            })
            widgetCard:AddCheckbox({
                Title = "Enable Toast Notifications",
                Default = true,
                Callback = function(on)
                    Window:Notify({ Title = "Checkbox", Message = "Notifications " .. (on and "enabled" or "muted"), Type = "Info" })
                end,
            })
            widgetCard:AddCheckbox({
                Title = "Specular Hover Sweep",
                Default = true,
            })
            widgetCard:AddDivider()
            widgetCard:AddLabel("Glass Quality Profile", { Muted = true, TextSize = 11 })
            widgetCard:AddRadioGroup({
                Title = "Glass Quality",
                Options = { "Automatic", "High", "Performance" },
                Default = "Automatic",
                Callback = function(mode)
                    if mode == "Performance" then
                        Theme.Set("BlurEnabled", false)
                    else
                        Theme.Set("BlurEnabled", true)
                    end
                    Window:Notify({ Title = "Quality Profile", Message = "Switched glass mode to " .. mode, Type = "Info" })
                end,
            })
        end

        local opticalCard = LabTab:AddCard({
            Title = "Optical Effects",
            Icon = "drop",
        })
        opticalCard:AddToggle({
            Title = "Backdrop Frost Blur",
            Description = "Soft spring-animated Lighting.BlurEffect for frosted glass on Mobile & PC (all Graphics).",
            Icon = "drop",
            IconColor = Theme.Accents.Cyan,
            Default = Theme.State.BlurEnabled,
            Callback = function(on) Theme.Set("BlurEnabled", on) end,
        })
        opticalCard:AddDivider()
        opticalCard:AddToggle({
            Title = "3D Acrylic Window Pane (Experimental)",
            Description = "Optional 3D Glass brick behind the window (Graphics >= 8; sharp rectangular edge).",
            Icon = "spark",
            IconColor = Theme.Accents.Purple,
            Default = Theme.State.AcrylicBlur,
            Callback = function(on) Theme.Set("AcrylicBlur", on) end,
        })

        local telemetryLbl = LabTab:AddLabel("Engine telemetry: initializing...", { Muted = true, TextSize = 11 })

        -- Sync Material Lab sliders when a preset is clicked
        local unsubLab = Theme.Subscribe(function(st)
            labPresetSeg:Set(st.Preset, true)
            sTint:Set(math.floor(st.GlassTint * 100 + 0.5), true)
            sRim:Set(math.floor(st.RimIntensity * 100 + 0.5), true)
            sDisp:Set(math.floor(st.Dispersion * 100 + 0.5), true)
            sSheen:Set(math.floor(st.SheenIntensity * 100 + 0.5), true)
            sBlur:Set(st.BlurAmount, true)
            sRadius:Set(st.CornerRadius, true)
            sParallax:Set(math.floor(st.Parallax * 100 + 0.5), true)
        end)
        Window:OnCleanup(unsubLab)

        -- ============================================================
        -- TAB 6: SETTINGS (rust-glass/preview/settings.jpg style)
        -- ============================================================
        local SettingsTab = Window:CreateTab({ Title = "Settings", Icon = "settings" })

        local generalCard = SettingsTab:AddCard({ Title = "General", Icon = "settings" })
        generalCard:AddKeybind({
            Title = "Toggle Hub Keybind",
            Icon = "key",
            IconColor = Theme.Accents.Blue,
            Default = Window:GetToggleKey(),
            OnChanged = function(kc)
                Window:SetToggleKey(kc)
                Window:Notify({ Title = "Keybind Updated", Message = "Press " .. kc.Name .. " to toggle the hub.", Type = "Info" })
            end,
        })
        generalCard:AddDivider()
        generalCard:AddStepper({
            Title = "UI Scale",
            Icon = "windows",
            IconColor = Theme.Accents.Purple,
            Min = 80,
            Max = 120,
            Step = 5,
            Default = 100,
            Suffix = "%",
            Callback = function(pct)
                Theme.Set("UIScale", pct / 100)
            end,
        })

        local accessCard = SettingsTab:AddCard({ Title = "Accessibility", Icon = "eye" })
        accessCard:AddToggle({
            Title = "Reduce Transparency",
            Icon = "eye",
            IconColor = Theme.Accents.Blue,
            Default = Theme.State.ReducedTransparency,
            Callback = function(on) Theme.Set("ReducedTransparency", on) end,
        })
        accessCard:AddDivider()
        accessCard:AddToggle({
            Title = "Reduce Motion",
            Icon = "bolt",
            IconColor = Theme.Accents.Green,
            Default = Theme.State.ReducedMotion,
            Callback = function(on)
                Theme.State.ReducedMotion = on
                Spring.SetReducedMotion(on)
                Theme.Emit()
            end,
        })
        accessCard:AddDivider()
        accessCard:AddToggle({
            Title = "Increase Contrast",
            Icon = "moon",
            IconColor = Theme.Accents.Orange,
            Default = Theme.State.IncreaseContrast,
            Callback = function(on) Theme.Set("IncreaseContrast", on) end,
        })

        local cfgCard = SettingsTab:AddCard({
            Title = "Profile & Controls",
            Subtitle = "Persist your Liquid Glass configuration or cleanly unload from CoreGui.",
            Icon = "save",
        })
        cfgCard:AddButtonRow({
            { Text = "Save Config", Icon = "save", Style = "Prominent", Callback = saveConfig },
            {
                Text = "Reset Glass",
                Icon = "refresh",
                Style = "Regular",
                Callback = function()
                    Theme.ApplyPreset("Regular")
                    Theme.Set("Accent", Theme.Accents.Cyan)
                    Theme.Set("ReducedTransparency", false)
                    Theme.Set("IncreaseContrast", false)
                    Spring.SetReducedMotion(false)
                    Theme.State.ReducedMotion = false
                    Window:Notify({ Title = "Defaults Restored", Message = "Liquid Glass reset to Regular preset.", Type = "Info" })
                end,
            },
            {
                Text = "Test Toast",
                Icon = "bell",
                Style = "Clear",
                Callback = function()
                    Window:Notify({ Title = "Liquid Glass", Message = "Spring-animated CoreGui notification toast.", Type = "Success" })
                end,
            },
            {
                Text = "Unload Hub",
                Icon = "power",
                Style = "Tinted",
                Color = Theme.Accents.Red,
                Callback = function()
                    Window:Alert({
                        Title = "Unload Reconnect Hub?",
                        Message = "All connections, noclip/fullbright hooks, blur effects, and CoreGui frames will be removed cleanly.",
                        ConfirmText = "Unload",
                        Destructive = true,
                        OnConfirm = function() Window:Destroy() end,
                    })
                end,
            },
        })

        -- ============================================================
        -- LIVE RUNTIME HOOKS (Anti-AFK, InfJump, Noclip, Telemetry)
        -- ============================================================
        table.insert(runtime.conns, localPlayer.Idled:Connect(function()
            if runtime.antiAfk then
                pcall(function()
                    Services.VirtualUser:CaptureController()
                    Services.VirtualUser:ClickButton2(Vector2.new(0, 0))
                end)
            end
        end))

        table.insert(runtime.conns, Services.UserInputService.JumpRequest:Connect(function()
            if runtime.infiniteJump then
                local hum = localPlayer.Character and localPlayer.Character:FindFirstChildOfClass("Humanoid")
                if hum then
                    hum:ChangeState(Enum.HumanoidStateType.Jumping)
                end
            end
        end))

        table.insert(runtime.conns, Services.RunService.Stepped:Connect(function()
            if runtime.noclip and localPlayer.Character then
                for _, part in ipairs(localPlayer.Character:GetDescendants()) do
                    if part:IsA("BasePart") and part.CanCollide then
                        part.CanCollide = false
                    end
                end
            end
        end))

        table.insert(runtime.conns, localPlayer.CharacterAdded:Connect(function(char)
            local hum = char:WaitForChild("Humanoid", 5)
            if hum then
                if runtime.walkSpeed ~= 16 then hum.WalkSpeed = runtime.walkSpeed end
                if runtime.jumpPower ~= 50 then
                    hum.UseJumpPower = true
                    hum.JumpPower = runtime.jumpPower
                end
            end
        end))

        -- Lightweight 1 Hz telemetry loop (with immediate initial sample & mobile executor fallback)
        local function sampleTelemetry(fps)
            local pingMs = 0
            pcall(function()
                local item = Services.Stats.Network.ServerStatsItem["Data Ping"]
                if item then pingMs = math.floor(item:GetValue() + 0.5) end
            end)
            if pingMs <= 0 then
                pcall(function()
                    pingMs = math.floor(localPlayer:GetNetworkPing() * 1000 + 0.5)
                end)
            end

            local memMb = 0
            pcall(function()
                memMb = math.floor(Services.Stats:GetTotalMemoryUsageMb() + 0.5)
            end)
            if memMb <= 0 then
                pcall(function()
                    memMb = math.floor(gcinfo() / 1024 + 0.5)
                end)
            end

            local fpsCol = fps >= 50 and Theme.Accents.Green or (fps >= 30 and Theme.Accents.Orange or Theme.Accents.Red)
            local pingCol = pingMs <= 90 and Theme.Accents.Cyan or (pingMs <= 180 and Theme.Accents.Orange or Theme.Accents.Red)
            local plCount = #Services.Players:GetPlayers()
            local maxPl = Services.Players.MaxPlayers

            statGrid:Set("fps", tostring(fps), fpsCol)
            statGrid:Set("ping", tostring(pingMs) .. " ms", pingCol)
            statGrid:Set("mem", tostring(memMb) .. " MB", Theme.Accents.Purple)
            statGrid:Set("players", tostring(plCount) .. (maxPl > 0 and ("/" .. tostring(maxPl)) or ""), Theme.Accents.Blue)

            Window:SetPillStatus(tostring(fps) .. " FPS", fpsCol)

            fpsBar:Set(math.clamp(fps / 60, 0, 1), tostring(fps) .. " FPS")
            pingBar:Set(math.clamp(pingMs / 250, 0, 1), tostring(pingMs) .. " ms")
            memBar:Set(math.clamp(memMb / 1500, 0, 1), tostring(memMb) .. " MB")

            local spStats = Spring.GetStats()
            telemetryLbl:Set(string.format(
                "Spring step: %.2f ms  •  Active springs: %d  •  Glass elements: %d  •  Mode: %s (%s)",
                spStats.lastStepMs,
                spStats.activeSprings,
                Glass.GetElementCount(),
                Theme.State.Appearance,
                Theme.State.ResolvedMode
            ))
        end

        sampleTelemetry(60)

        local frameCount = 0
        local lastSample = os.clock()
        table.insert(runtime.conns, Services.RunService.RenderStepped:Connect(function()
            frameCount = frameCount + 1
            local now = os.clock()
            if now - lastSample >= 1.0 then
                local fps = math.floor(frameCount / (now - lastSample) + 0.5)
                frameCount = 0
                lastSample = now
                sampleTelemetry(fps)
            end
        end))

        -- Full clean teardown when Window:Destroy() runs
        Window:OnCleanup(function()
            for _, c in ipairs(runtime.conns) do
                pcall(function() c:Disconnect() end)
            end
            table.clear(runtime.conns)
            if runtime.blackScreen then
                setBlackScreen(false)
            end
            if runtime.fullbright then
                pcall(function()
                    Services.Lighting.Brightness = runtime.savedLighting.Brightness
                    Services.Lighting.GlobalShadows = runtime.savedLighting.GlobalShadows
                    Services.Lighting.Ambient = runtime.savedLighting.Ambient
                end)
            end
            if runtime.removeFog then
                pcall(function() Services.Lighting.FogEnd = runtime.savedLighting.FogEnd end)
            end
        end)

        Window:Notify({
            Title = "Reconnect Glass Hub",
            Message = Services.IsMobile()
                and "Loaded in CoreGui • Tap – to fold into the floating glass pill."
                or "Loaded in CoreGui • Press RightShift to toggle.",
            Type = "Success",
            Duration = 4,
        })

        return Window
    end

    return runHub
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

local __RunHub = __load("Hub")
return __RunHub(ReconnectGlass)
