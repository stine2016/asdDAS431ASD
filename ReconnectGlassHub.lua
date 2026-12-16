-- ============================================================================
-- Reconnect Script Hub :: Full Liquid Glass Hub (Single-File Bundle)
-- Inspired by MasterKPG/rust-glass (Apple Liquid Glass aesthetics & spring UI)
-- CoreGui / gethui() safe • Zero external asset dependencies • Idle-zero CPU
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
        Accent = Theme.Accents.Blue,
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

    local CACHE_DIR = "ReconnectGlassHub/icons_v1"
    local BASE_URL = "https://app.reconnect-tool.top/assets/icons/hub/png"
    local ENABLE_REMOTE_PACK = true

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

    -- Try to resolve a cached local PNG immediately via getcustomasset
    local function getCachedCustomAsset(canonical)
        if customAssetCache[canonical] then
            return customAssetCache[canonical]
        end
        if not canCacheRemote() or not packSet[canonical] then
            return nil
        end
        local path = CACHE_DIR .. "/" .. canonical .. ".png"
        local okExists, exists = pcall(isfile, path)
        if okExists and exists then
            local fn = getCustomAssetFn()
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
    -- LIQUID GLASS BUTTON (Regular | Prominent | Clear | Tinted | Icon)
    -- Swells gently with spring physics on hover & press
    -- ============================================================
    function Controls.CreateButton(parent, opts)
        opts = opts or {}
        local style = opts.Style or "Regular" -- Regular | Prominent | Clear | Tinted
        local height = opts.Height or (opts.Size == "Small" and 28 or (opts.Size == "Large" and 40 or 33))
        local tintColor = opts.Color or Theme.State.Accent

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

        local surfaceRole = style == "Clear" and "Lens" or "Pill"
        local isFilledAccent = (style == "Prominent" or style == "Tinted")

        local btnFrame, record = Glass.CreateSurface({
            Name = "Surface",
            Parent = holder,
            Role = surfaceRole,
            Pill = true,
            Size = opts.FullWidth and UDim2.fromScale(1, 1) or UDim2.new(0, opts.Width or 0, 1, 0),
            AutomaticSize = (not opts.FullWidth and not opts.Width) and Enum.AutomaticSize.X or Enum.AutomaticSize.None,
            CustomColor = isFilledAccent and tintColor or nil,
            TransparencyOverride = isFilledAccent and (style == "Prominent" and 0.08 or 0.22) or nil,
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
        row.Padding = UDim.new(0, 7)
        row.Parent = inner

        local iconObj = nil
        local textLbl = nil

        if opts.Icon then
            iconObj = Icons.Create(inner, opts.Icon, opts.Size == "Small" and 12 or 14, Color3.new(1, 1, 1))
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
            textLbl.ZIndex = inner.ZIndex
            textLbl.Parent = inner
        end

        local function syncColors(state, pal)
            local accentNow = opts.Color or state.Accent
            if isFilledAccent then
                record.customColor = accentNow
                btnFrame.BackgroundColor3 = accentNow
            end
            local fg = isFilledAccent and pal.TextOnAccent or pal.TextPrimary
            if textLbl then
                textLbl.TextColor3 = fg
            end
            if iconObj then
                Icons.SetColor(iconObj, fg)
            end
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

        local hovering = false
        clickBtn.MouseEnter:Connect(function()
            hovering = true
            scaleSpring:SetTarget(1.035)
            Glass.PlaySweep(record)
            if not isFilledAccent then
                record.transparencyOverride = math.max(0.08, Theme.GetSurfaceTransparency(surfaceRole) - 0.12)
                Glass._applySurfaceStyle(record)
            end
        end)

        clickBtn.MouseLeave:Connect(function()
            hovering = false
            scaleSpring:SetTarget(1.0)
            if not isFilledAccent then
                record.transparencyOverride = nil
                Glass._applySurfaceStyle(record)
            end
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

        return {
            Instance = holder,
            SetText = function(_, txt)
                if textLbl then
                    textLbl.Text = tostring(txt)
                end
            end,
        }
    end

    -- ============================================================
    -- BUTTON GROUP ("Related actions share one piece of glass")
    -- ============================================================
    function Controls.CreateButtonGroup(parent, items, opts)
        opts = opts or {}
        local height = opts.Height or 34

        local groupFrame = Glass.CreateSurface({
            Name = "ButtonGroup",
            Parent = parent,
            Role = "Control",
            Pill = true,
            Size = opts.FullWidth and UDim2.new(1, 0, 0, height) or UDim2.new(0, 0, 0, height),
            AutomaticSize = opts.FullWidth and Enum.AutomaticSize.None or Enum.AutomaticSize.X,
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
                if lbl then lbl.TextColor3 = pal.TextPrimary end
                if ic then
                    Icons.SetColor(ic, pal.TextPrimary)
                end
            end)

            cell.MouseEnter:Connect(function()
                cell.BackgroundColor3 = Theme.GetPalette().RimLight
                cell.BackgroundTransparency = 0.88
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
        titleLbl.Size = UDim2.new(1, -(leftOffset + 135), 1, 0)
        titleLbl.Font = Enum.Font.GothamMedium
        titleLbl.Text = opts.Title or "Value"
        titleLbl.TextSize = 13
        titleLbl.TextXAlignment = Enum.TextXAlignment.Left
        titleLbl.ZIndex = row.ZIndex + 1
        titleLbl.Parent = row

        local readLbl = Instance.new("TextLabel")
        readLbl.BackgroundTransparency = 1
        readLbl.AnchorPoint = Vector2.new(1, 0.5)
        readLbl.Position = UDim2.new(1, -86, 0.5, 0)
        readLbl.Size = UDim2.fromOffset(48, 22)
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
                record.stroke.Thickness = Theme.State.RimThickness + 0.55
            end
        end)

        textBox.FocusLost:Connect(function()
            if record.stroke then
                record.stroke.Thickness = Theme.State.RimThickness
            end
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
                record.stroke.Thickness = Theme.State.RimThickness + 0.55
            end
        end)

        tb.FocusLost:Connect(function(enterPressed)
            if record.stroke then
                record.stroke.Thickness = Theme.State.RimThickness
            end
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
            Theme.Accents.Blue,
            Theme.Accents.Cyan,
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
        titleLbl.Size = UDim2.new(0.45, 0, 1, 0)
        titleLbl.Font = Enum.Font.GothamMedium
        titleLbl.Text = opts.Title or "Accent Color"
        titleLbl.TextSize = 13
        titleLbl.TextXAlignment = Enum.TextXAlignment.Left
        titleLbl.ZIndex = row.ZIndex + 1
        titleLbl.Parent = row

        local swatchRow = Instance.new("Frame")
        swatchRow.BackgroundTransparency = 1
        swatchRow.AnchorPoint = Vector2.new(1, 0.5)
        swatchRow.Position = UDim2.new(1, 0, 0.5, 0)
        swatchRow.Size = UDim2.new(0.55, 0, 0, 24)
        swatchRow.ZIndex = row.ZIndex + 1
        swatchRow.Parent = row

        local layout = Instance.new("UIListLayout")
        layout.FillDirection = Enum.FillDirection.Horizontal
        layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
        layout.VerticalAlignment = Enum.VerticalAlignment.Center
        layout.Padding = UDim.new(0, 7)
        layout.Parent = swatchRow

        local strokes = {}
        local function refreshSelected()
            for idx, col in ipairs(swatches) do
                local st = strokes[idx]
                if st then
                    local isSel = (math.abs(col.R - currentColor.R) < 0.02 and math.abs(col.G - currentColor.G) < 0.02 and math.abs(col.B - currentColor.B) < 0.02)
                    st.Thickness = isSel and 2.4 or 1
                    st.Transparency = isSel and 0.05 or 0.65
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
        end)

        refreshSelected()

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

        local chev = Instance.new("TextLabel")
        chev.BackgroundTransparency = 1
        chev.Size = UDim2.fromOffset(16, 22)
        chev.Font = Enum.Font.GothamBold
        chev.Text = expanded and "v" or ">"
        chev.TextSize = 13
        chev.ZIndex = headerBtn.ZIndex + 1
        chev.Parent = headerBtn

        local titleLbl = Instance.new("TextLabel")
        titleLbl.BackgroundTransparency = 1
        titleLbl.Position = UDim2.fromOffset(22, 0)
        titleLbl.Size = UDim2.new(1, -22, 1, 0)
        titleLbl.Font = Enum.Font.GothamBold
        titleLbl.Text = tostring(opts.Title or "Section")
        titleLbl.TextSize = 13
        titleLbl.TextXAlignment = Enum.TextXAlignment.Left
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

        Controls.BindTheme(card, function(_, pal)
            titleLbl.TextColor3 = pal.TextPrimary
            chev.TextColor3 = pal.TextSecondary
        end)

        headerBtn.Activated:Connect(function()
            expanded = not expanded
            body.Visible = expanded
            chev.Text = expanded and "v" or ">"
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

        -- Category pill
        local tag = Instance.new("TextLabel")
        tag.AnchorPoint = Vector2.new(1, 0.5)
        tag.Position = UDim2.new(1, -28, 0.5, 0)
        tag.Size = UDim2.fromOffset(72, 20)
        tag.Font = Enum.Font.GothamSemibold
        tag.Text = tostring(opts.Category or "Utility")
        tag.TextSize = 10
        tag.BackgroundTransparency = 0.80
        tag.BorderSizePixel = 0
        tag.ZIndex = topRow.ZIndex + 1
        tag.Parent = topRow

        local tagCorner = Instance.new("UICorner")
        tagCorner.CornerRadius = UDim.new(1, 0)
        tagCorner.Parent = tag

        local starBtn = Instance.new("TextButton")
        starBtn.AnchorPoint = Vector2.new(1, 0.5)
        starBtn.Position = UDim2.new(1, 0, 0.5, 0)
        starBtn.Size = UDim2.fromOffset(24, 24)
        starBtn.BackgroundTransparency = 1
        starBtn.Text = ""
        starBtn.AutoButtonColor = false
        starBtn.ZIndex = topRow.ZIndex + 2
        starBtn.Parent = topRow

        local starIcon = Icons.Create(starBtn, "spark", 13, favorited and Theme.Accents.Orange or Theme.GetPalette().TextMuted)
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
        actLayout.Padding = UDim.new(0, 8)
        actLayout.Parent = actions

        Controls.CreateButton(actions, {
            Text = opts.ExecuteText or "Run",
            Icon = "play",
            Style = "Prominent",
            Size = "Small",
            ZIndex = actions.ZIndex + 1,
            Callback = opts.OnExecute,
        })

        if opts.OnCopy then
            Controls.CreateButton(actions, {
                Text = "Copy",
                Icon = "copy",
                Style = "Regular",
                Size = "Small",
                ZIndex = actions.ZIndex + 1,
                Callback = opts.OnCopy,
            })
        end

        Controls.BindTheme(card, function(state, pal)
            nameLbl.TextColor3 = pal.TextPrimary
            descLbl.TextColor3 = pal.TextSecondary
            tag.BackgroundColor3 = state.Accent
            tag.TextColor3 = state.Accent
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
            layout.Padding = UDim.new(0, opts.Spacing or 8)
            layout.Parent = row

            local created = {}
            for i, bOpts in ipairs(buttons) do
                bOpts.LayoutOrder = i
                bOpts.ZIndex = row.ZIndex + 1
                table.insert(created, Controls.CreateButton(row, bOpts))
            end
            return row, created
        end

        function api:AddButton(opts)
            opts = opts or {}
            opts.LayoutOrder = getOrder(opts)
            return Controls.CreateButton(container, opts)
        end

        function api:AddButtonGroup(items, opts)
            opts = opts or {}
            opts.LayoutOrder = getOrder(opts)
            return Controls.CreateButtonGroup(container, items, opts)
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

        function api:AddSegmented(opts)
            opts = opts or {}
            opts.LayoutOrder = getOrder(opts)
            return Controls.CreateSegmented(container, opts)
        end

        function api:AddStepper(opts)
            opts = opts or {}
            opts.LayoutOrder = getOrder(opts)
            return Controls.CreateStepper(container, opts)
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
            return Inputs.CreateDropdown(container, overlayRoot, opts)
        end

        function api:AddKeybind(opts)
            opts = opts or {}
            opts.LayoutOrder = getOrder(opts)
            return Inputs.CreateKeybind(container, opts)
        end

        function api:AddColorPicker(opts)
            opts = opts or {}
            opts.LayoutOrder = getOrder(opts)
            return Inputs.CreateColorPicker(container, opts)
        end

        function api:AddProgress(opts)
            opts = opts or {}
            opts.LayoutOrder = getOrder(opts)
            return Feedback.CreateProgressBar(container, opts)
        end

        function api:AddScriptCard(opts)
            opts = opts or {}
            opts.LayoutOrder = getOrder(opts)
            return Feedback.CreateScriptCard(container, opts)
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

        -- Sleek Liquid Glass active tab highlight (concentric 11px radius, inset so rim never clips,
        -- soft accent-tinted glass gradient + crisp 3px glowing accent bar on left edge!)
        local navPill = Instance.new("Frame")
        navPill.Name = "ActiveNavPill"
        navPill.Position = UDim2.fromOffset(2, 0)
        navPill.Size = UDim2.new(1, -4, 0, navRowHeight)
        navPill.BorderSizePixel = 0
        navPill.Visible = false
        navPill.ZIndex = 30
        navPill.Parent = navContainer

        local navPillCorner = Instance.new("UICorner")
        navPillCorner.CornerRadius = UDim.new(0, 11)
        navPillCorner.Parent = navPill

        local navPillGrad = Instance.new("UIGradient")
        navPillGrad.Rotation = 0
        navPillGrad.Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.0),
            NumberSequenceKeypoint.new(0.65, 0.25),
            NumberSequenceKeypoint.new(1, 0.55),
        })
        navPillGrad.Parent = navPill

        local navPillStroke = Instance.new("UIStroke")
        navPillStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        navPillStroke.Color = Color3.fromRGB(255, 255, 255)
        navPillStroke.Thickness = 1
        navPillStroke.Parent = navPill

        local navPillRimGrad = Instance.new("UIGradient")
        navPillRimGrad.Rotation = 135
        navPillRimGrad.Transparency = NumberSequence.new({
            NumberSequenceKeypoint.new(0, 0.52),
            NumberSequenceKeypoint.new(0.4, 0.92),
            NumberSequenceKeypoint.new(0.7, 0.94),
            NumberSequenceKeypoint.new(1, 0.72),
        })
        navPillRimGrad.Parent = navPillStroke

        -- Crisp 3px accent indicator bar on the left edge of the active tab
        local navAccentBar = Instance.new("Frame")
        navAccentBar.Name = "AccentIndicator"
        navAccentBar.AnchorPoint = Vector2.new(0, 0.5)
        navAccentBar.Position = UDim2.new(0, 3, 0.5, 0)
        navAccentBar.Size = UDim2.fromOffset(3, math.floor(navRowHeight * 0.48))
        navAccentBar.BackgroundColor3 = Theme.State.Accent
        navAccentBar.BorderSizePixel = 0
        navAccentBar.ZIndex = 31
        navAccentBar.Parent = navPill

        local navAccentCorner = Instance.new("UICorner")
        navAccentCorner.CornerRadius = UDim.new(1, 0)
        navAccentCorner.Parent = navAccentBar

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
                navPill.Position = UDim2.fromOffset(2, y)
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

            navAccentBar.BackgroundColor3 = state.Accent
            if pal.Mode == "Light" then
                navPill.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
                navPill.BackgroundTransparency = 0.22
                navPillStroke.Color = Color3.fromRGB(255, 255, 255)
            else
                navPill.BackgroundColor3 = state.Accent:Lerp(Color3.fromRGB(255, 255, 255), 0.30)
                navPill.BackgroundTransparency = 0.82
                navPillStroke.Color = state.Accent:Lerp(Color3.fromRGB(255, 255, 255), 0.62)
            end

            footerTintSlider:Set(math.floor(state.GlassTint * 100 + 0.5), true)
            footerAppearance:Set(state.Appearance, true)
            footerPreset:Set(state.Preset, true)

            if rootScale and rootScale.Parent then
                rootScale.Scale = responsiveFactor * state.UIScale * math.max(0.01, openScaleVal)
            end

            for _, t in ipairs(tabs) do
                local isAct = (t == activeTab)
                t.Label.TextColor3 = isAct and pal.TextPrimary or pal.TextSecondary
                Icons.SetColor(t.Icon, isAct and state.Accent or pal.TextPrimary)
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

            for _, t in ipairs(tabs) do
                local isAct = (t == activeTab)
                t.Page.Visible = isAct
                t.Label.TextColor3 = isAct and pal.TextPrimary or pal.TextSecondary
                t.Label.Font = isAct and Enum.Font.GothamBold or Enum.Font.GothamMedium
                Icons.SetColor(t.Icon, isAct and state.Accent or pal.TextPrimary)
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

            local iconObj = Icons.Create(navBtn, tabOpts.Icon or "cube", 15, Theme.GetPalette().TextPrimary)
            iconObj.AnchorPoint = Vector2.new(0, 0.5)
            iconObj.Position = UDim2.new(0, 14, 0.5, 0)
            iconObj.ZIndex = 33

            local lbl = Instance.new("TextLabel")
            lbl.BackgroundTransparency = 1
            lbl.Position = UDim2.fromOffset(37, 0)
            lbl.Size = UDim2.new(1, -44, 1, 0)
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

            function tabApi:AddCollapsingSection(cOpts)
                cOpts = cOpts or {}
                cardOrder = cardOrder + 1
                cOpts.LayoutOrder = cOpts.LayoutOrder or cardOrder
                local cardFrame, bodyFrame = Feedback.CreateCollapsingSection(page, cOpts)
                local secApi = attachBuilders(bodyFrame, overlayRoot)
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

__modules["Library"] = function()
    -- Reconnect Glass Hub :: Reusable Liquid Glass UI Library Entrypoint
    -- Can be used standalone via dist/ReconnectGlassLib.lua to build any Roblox CoreGui script hub.

    local function createLibrary(modules)
        local Services = modules.Services
        local Spring   = modules.Spring
        local Theme    = modules.Theme
        local Glass    = modules.Glass
        local Icons    = modules.Icons
        local Controls = modules.Controls
        local Inputs   = modules.Inputs
        local Feedback = modules.Feedback
        local Window   = modules.Window

        -- Initialize subsystems in dependency order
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

        local function setBlackScreen(enabled)
            runtime.blackScreen = enabled
            if enabled then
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
        end

        -- ============================================================
        -- TAB 1: HOME
        -- ============================================================
        local HomeTab = Window:CreateTab({ Title = "Home", Icon = "home" })

        -- Hero Profile Card
        local profileCard = HomeTab:AddCard({ Name = "ProfileCard" })
        local profileRow = Instance.new("Frame")
        profileRow.BackgroundTransparency = 1
        profileRow.Size = UDim2.new(1, 0, 0, 56)
        profileRow.LayoutOrder = 1
        profileRow.ZIndex = 12
        profileRow.Parent = profileCard.Container

        local avatar = Instance.new("ImageLabel")
        avatar.Size = UDim2.fromOffset(52, 52)
        avatar.Position = UDim2.fromOffset(0, 2)
        avatar.BackgroundColor3 = Color3.fromRGB(30, 36, 48)
        avatar.BorderSizePixel = 0
        avatar.ZIndex = 13
        avatar.Parent = profileRow

        local avCorner = Instance.new("UICorner")
        avCorner.CornerRadius = UDim.new(1, 0)
        avCorner.Parent = avatar

        local avStroke = Instance.new("UIStroke")
        avStroke.Color = Color3.fromRGB(255, 255, 255)
        avStroke.Thickness = 1.4
        avStroke.Transparency = 0.45
        avStroke.Parent = avatar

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
        helloLbl.Position = UDim2.fromOffset(66, 6)
        helloLbl.Size = UDim2.new(1, -72, 0, 22)
        helloLbl.Font = Enum.Font.GothamBold
        helloLbl.Text = "Welcome, " .. localPlayer.DisplayName
        helloLbl.TextSize = 16
        helloLbl.TextXAlignment = Enum.TextXAlignment.Left
        helloLbl.ZIndex = 13
        helloLbl.Parent = profileRow

        local metaLbl = Instance.new("TextLabel")
        metaLbl.BackgroundTransparency = 1
        metaLbl.Position = UDim2.fromOffset(66, 29)
        metaLbl.Size = UDim2.new(1, -72, 0, 18)
        metaLbl.Font = Enum.Font.Gotham
        metaLbl.Text = "@" .. localPlayer.Name .. "  •  " .. Services.GetExecutorName() .. "  •  Place " .. tostring(game.PlaceId)
        metaLbl.TextSize = 11
        metaLbl.TextXAlignment = Enum.TextXAlignment.Left
        metaLbl.TextTruncate = Enum.TextTruncate.AtEnd
        metaLbl.ZIndex = 13
        metaLbl.Parent = profileRow

        local unsubProfile = Theme.Subscribe(function(_, pal)
            if helloLbl and helloLbl.Parent then helloLbl.TextColor3 = pal.TextPrimary end
            if metaLbl and metaLbl.Parent then metaLbl.TextColor3 = pal.TextSecondary end
        end)
        helloLbl.TextColor3 = Theme.GetPalette().TextPrimary
        metaLbl.TextColor3 = Theme.GetPalette().TextSecondary
        Window:OnCleanup(unsubProfile)

        -- Quick Actions Glass Button Group
        local quickCard = HomeTab:AddCard({
            Title = "Quick Actions",
            Subtitle = "Related Reconnect actions share one piece of glass.",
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
        }, { FullWidth = true, Height = 36 })

        -- Live Client Telemetry Card
        local perfCard = HomeTab:AddCard({
            Title = "Live Telemetry",
            Subtitle = "Real-time frame rate, network ping, and client memory.",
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
            Subtitle = "Search, filter, and launch verified utilities or run your own Lua snippets.",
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
                    runtime.antiAfk = true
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
                    runtime.fullbright = true
                    Services.Lighting.Brightness = 2
                    Services.Lighting.ClockTime = 14
                    Services.Lighting.FogEnd = 100000
                    Services.Lighting.GlobalShadows = false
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
            Subtitle = "Paste any Luau snippet or loadstring(game:HttpGet(...))() and run it directly.",
        })
        local codeInput = execCard:AddInput({
            MultiLine = true,
            Height = 112,
            Placeholder = 'print("Hello from Reconnect Liquid Glass Hub!")',
        })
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
                end,
            },
            {
                Text = "Clear",
                Icon = "trash",
                Style = "Regular",
                Callback = function()
                    codeInput:Set("")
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
        charSwitches:AddToggle({
            Title = "Anti-AFK Protection",
            Description = "Automatically prevents 20-minute idle disconnect.",
            Icon = "shield",
            IconColor = Theme.Accents.Cyan,
            Default = true,
            Callback = function(on) runtime.antiAfk = on end,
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
        })

        envCard:AddToggle({
            Title = "Fullbright",
            Icon = "sun",
            IconColor = Theme.Accents.Orange,
            Default = false,
            Callback = function(on)
                runtime.fullbright = on
                if on then
                    Services.Lighting.Brightness = 2.2
                    Services.Lighting.GlobalShadows = false
                    Services.Lighting.Ambient = Color3.fromRGB(165, 165, 165)
                else
                    Services.Lighting.Brightness = runtime.savedLighting.Brightness
                    Services.Lighting.GlobalShadows = runtime.savedLighting.GlobalShadows
                    Services.Lighting.Ambient = runtime.savedLighting.Ambient
                end
            end,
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
        envCard:AddToggle({
            Title = "Black Screen CPU Saver",
            Description = "Disables 3D world rendering while keeping the Glass Hub active.",
            Icon = "moon",
            IconColor = Theme.Accents.Purple,
            Default = false,
            Callback = function(on)
                setBlackScreen(on)
            end,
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
            Title = "Accent Tint",
            Default = Theme.State.Accent,
            Callback = function(col)
                Theme.Set("Accent", col)
            end,
        })

        local opticalCard = LabTab:AddCard({
            Title = "Optical Effects",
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

        local generalCard = SettingsTab:AddCard({ Title = "General" })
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

        local accessCard = SettingsTab:AddCard({ Title = "Accessibility" })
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
        })
        cfgCard:AddButtonRow({
            { Text = "Save Config", Icon = "save", Style = "Prominent", Callback = saveConfig },
            {
                Text = "Reset Glass",
                Icon = "refresh",
                Style = "Regular",
                Callback = function()
                    Theme.ApplyPreset("Regular")
                    Theme.Set("Accent", Theme.Accents.Blue)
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

        -- Lightweight 1 Hz telemetry loop
        local frameCount = 0
        local lastSample = os.clock()
        table.insert(runtime.conns, Services.RunService.RenderStepped:Connect(function()
            frameCount = frameCount + 1
            local now = os.clock()
            if now - lastSample >= 1.0 then
                local fps = math.floor(frameCount / (now - lastSample) + 0.5)
                frameCount = 0
                lastSample = now

                local pingMs = 0
                pcall(function()
                    local item = Services.Stats.Network.ServerStatsItem["Data Ping"]
                    if item then pingMs = math.floor(item:GetValue() + 0.5) end
                end)

                local memMb = 0
                pcall(function()
                    memMb = math.floor(Services.Stats:GetTotalMemoryUsageMb() + 0.5)
                end)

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
    Services = __load("Services"),
    Spring   = __load("Spring"),
    Theme    = __load("Theme"),
    Icons    = __load("Icons"),
    Glass    = __load("Glass"),
    Controls = __load("Controls"),
    Inputs   = __load("Inputs"),
    Feedback = __load("Feedback"),
    Window   = __load("Window"),
})

local __RunHub = __load("Hub")
return __RunHub(ReconnectGlass)
