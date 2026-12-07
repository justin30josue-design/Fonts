--[[
    =================================================================================
    JAVIER FONT v4.2 - GLOBAL ROBLOX FONT & 5-STEP SIZE ENGINE
    Target: Roblox Mobile (Delta, Fluxus, CodeX, Arceus) & PC Executors
    Architecture:
      • Carpeta de fuentes: workspace/Javier Font (.ttf / .otf, auto-detección)
      • Sincroniza tus fuentes desde un repositorio de GitHub a la carpeta y las carga
      • 5-Step Text Size Scaling: 50%, 75%, 100%, 125%, 150%
      • Smart Icon & Glyph Filter (Protects TopBar, InGameMenu, Chrome/Unibar icons)
      • Global In-Game Text Hooking (Chat, Leaderboard, Overhead GUI, Game HUDs)
      • Dynamic DescendantAdded Auto-Hook for newly spawned text elements
      • Safe Reversible Architecture (Reset restores original fonts & sizes)
      • Glassmorphism Mobile Draggable UI (Synchronized with Shader Suite layout)
    =================================================================================
--]]

if not game:IsLoaded() then game.Loaded:Wait() end

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local LocalPlayer = Players.LocalPlayer

-- [2] STORAGE & ORIGINAL STATE BACKUP
local FontEngine = {
    CurrentFont = "Default",
    CurrentSizeStep = "Normal",
    SizeMultipliers = {
        Lowest = 0.50,
        Low = 0.75,
        Normal = 1.00,
        High = 1.25,
        Highest = 1.50,
    },
    OriginalFonts = {},
    OriginalSizes = {},
    OriginalScaled = {},
    OriginalFontFaces = {},
    CustomFonts = {},
    HookConnections = {},
    IsActive = false,
}

-- [3B] CARPETA DE FUENTES PERSONALES (.ttf / .otf)
local HttpService = game:GetService("HttpService")
local ROOT_FOLDER  = "Javier Font"            -- carpeta principal
local FONTS_FOLDER = ROOT_FOLDER               -- aquí quedan tus fuentes
local CACHE_FOLDER = ROOT_FOLDER .. "/Cache"   -- aquí se generan los .json internos

local FS = { Supported = false, GetAsset = nil }
do
    if type(getcustomasset) == "function" then
        FS.GetAsset = getcustomasset
    elseif type(getsynasset) == "function" then
        FS.GetAsset = getsynasset
    end
    FS.Supported = FS.GetAsset ~= nil
        and type(makefolder) == "function"
        and type(isfolder) == "function"
        and type(listfiles) == "function"
        and type(writefile) == "function"
end

local function EnsureFolder(path)
    pcall(function()
        if not isfolder(path) then makefolder(path) end
    end)
end

local function SetupFolders()
    if not FS.Supported then return end
    EnsureFolder(ROOT_FOLDER)
    EnsureFolder(FONTS_FOLDER)
    EnsureFolder(CACHE_FOLDER)
end

local function FileNameFromPath(path)
    local p = tostring(path):gsub("\\", "/")
    return p:match("([^/]+)$")
end

local function ListCustomFontFiles()
    local files = {}
    local ok, list = pcall(listfiles, FONTS_FOLDER)
    if not ok or type(list) ~= "table" then return files end
    for _, path in ipairs(list) do
        local name = FileNameFromPath(path)
        local ext = name and name:lower():match("%.(%w+)$")
        if ext == "ttf" or ext == "otf" then
            table.insert(files, name)
        end
    end
    table.sort(files, function(a, b) return a:lower() < b:lower() end)
    return files
end

-- Convierte un .ttf/.otf en un Font usable (genera un .json de familia y lo carga)
local function BuildCustomFont(fileName)
    local ok, result = pcall(function()
        local baseName = fileName:gsub("%.[^%.]+$", "")
        local safeName = baseName:gsub("[^%w_%-]", "_")
        local fontUri = FS.GetAsset(FONTS_FOLDER .. "/" .. fileName)
        local jsonPath = CACHE_FOLDER .. "/" .. safeName .. ".json"

        writefile(jsonPath, HttpService:JSONEncode({
            name = baseName,
            faces = {
                { name = "Regular", weight = 400, style = "normal", assetId = fontUri },
            },
        }))

        return Font.new(FS.GetAsset(jsonPath))
    end)
    if ok then return result end
    return nil
end

-- Descarga (compatible con la mayoría de executors)
local function HttpGetBody(url)
    local req = (syn and syn.request) or request or http_request or (http and http.request) or (fluxus and fluxus.request)
    if req then
        local ok, res = pcall(req, { Url = url, Method = "GET", Headers = { ["User-Agent"] = "JavierFont" } })
        if ok and type(res) == "table" then
            local code = res.StatusCode or res.status_code
            if res.Success ~= false and (code == nil or code == 200) and type(res.Body) == "string" then
                return res.Body
            end
            return nil, "HTTP " .. tostring(code)
        end
    end
    local ok, body = pcall(function() return game:HttpGet(url) end)
    if ok and type(body) == "string" then return body end
    return nil, "sin conexión"
end

local function LooksLikeFont(body)
    if #body < 1000 then return false end
    local h = body:sub(1, 4)
    return h == "\0\1\0\0" or h == "true" or h == "OTTO" or h == "ttcf"
end

local function DownloadFont(url, fileName)
    if not FS.Supported then return false, "executor sin soporte de archivos" end
    SetupFolders()
    local body, err = HttpGetBody(url)
    if not body then return false, err or "descarga fallida" end
    if not LooksLikeFont(body) then return false, "el link no es un .ttf/.otf válido" end
    local ok, werr = pcall(writefile, FONTS_FOLDER .. "/" .. fileName, body)
    if not ok then return false, tostring(werr) end
    return true
end

-- ===== SINCRONIZACIÓN CON TU REPOSITORIO DE GITHUB =====
-- ⚠️ REPOSITORIO DE GITHUB (público). Para cambiarlo, edita SOLO esta línea.
-- Formatos: "usuario/repo", "usuario/repo/carpeta" o el link github.com/usuario/repo/tree/rama/carpeta
-- Déjalo vacío ("") para no descargar nada y usar solo lo que haya en la carpeta Javier Font.
local GITHUB_REPO = "https://github.com/justin30josue-design/Fonts/tree/main/Fonts"

-- Acepta: "usuario/repo", "usuario/repo/carpeta" o un link github.com/usuario/repo/tree/rama/carpeta
local function ParseRepo(str)
    str = tostring(str or ""):gsub("^https?://github%.com/", ""):gsub("%.git$", ""):gsub("/+$", "")
    local parts = {}
    for seg in str:gmatch("[^/]+") do table.insert(parts, seg) end
    if #parts < 2 then return nil end

    local user, repo = parts[1], parts[2]
    local branch, startIdx = nil, 3
    if parts[3] == "tree" or parts[3] == "blob" then
        branch = parts[4]
        startIdx = 5
    end
    local pathParts = {}
    for i = startIdx, #parts do table.insert(pathParts, parts[i]) end
    return user, repo, branch, table.concat(pathParts, "/")
end

local function IsFontName(name)
    local ext = tostring(name):lower():match("%.(%w+)$")
    return ext == "ttf" or ext == "otf"
end

local function UrlEncodePath(p)
    return (p:gsub("[^%w%-%._~/]", function(c) return string.format("%%%02X", string.byte(c)) end))
end

-- Lista los archivos con la API de GitHub (límite ~60 consultas/hora por IP)
local function ListViaGitHubApi(user, repo, branch, path)
    local api = "https://api.github.com/repos/" .. user .. "/" .. repo .. "/contents"
    if path ~= "" then api = api .. "/" .. UrlEncodePath(path) end
    if branch then api = api .. "?ref=" .. branch end

    local body, err = HttpGetBody(api)
    if not body then return nil, err end
    local ok, list = pcall(function() return HttpService:JSONDecode(body) end)
    if not ok or type(list) ~= "table" then return nil, "respuesta inválida" end
    if list.message then return nil, tostring(list.message) end

    local out = {}
    for _, item in ipairs(list) do
        if item.type == "file" and item.download_url and IsFontName(item.name) then
            table.insert(out, { name = item.name, urls = { item.download_url } })
        end
    end
    return out
end

-- Respaldo sin límite de GitHub: lista con jsDelivr y baja desde raw.githubusercontent / jsDelivr
local function ListViaJsDelivr(user, repo, branch, path)
    local branches = branch and { branch } or { "main", "master" }
    local lastErr = "sin respuesta"

    for _, br in ipairs(branches) do
        local endpoints = {
            "https://data.jsdelivr.com/v1/packages/gh/" .. user .. "/" .. repo .. "@" .. br .. "?structure=flat",
            "https://data.jsdelivr.com/v1/package/gh/" .. user .. "/" .. repo .. "@" .. br .. "/flat",
        }
        for _, endpoint in ipairs(endpoints) do
            local body, err = HttpGetBody(endpoint)
            if body then
                local ok, data = pcall(function() return HttpService:JSONDecode(body) end)
                if ok and type(data) == "table" and type(data.files) == "table" then
                    local prefix = (path ~= "") and ("/" .. path .. "/") or "/"
                    local out = {}
                    for _, f in ipairs(data.files) do
                        local full = tostring(f.name)
                        if full:sub(1, #prefix) == prefix then
                            local rest = full:sub(#prefix + 1)
                            if not rest:find("/", 1, true) and IsFontName(rest) then
                                local enc = UrlEncodePath(full:sub(2))
                                table.insert(out, {
                                    name = rest,
                                    urls = {
                                        "https://raw.githubusercontent.com/" .. user .. "/" .. repo .. "/" .. br .. "/" .. enc,
                                        "https://cdn.jsdelivr.net/gh/" .. user .. "/" .. repo .. "@" .. br .. "/" .. enc,
                                    },
                                })
                            end
                        end
                    end
                    if #out > 0 then return out end
                    lastErr = "no hay .ttf/.otf en esa carpeta"
                else
                    lastErr = "respuesta inválida"
                end
            else
                lastErr = err
            end
        end
    end
    return nil, lastErr
end

-- Descarga todos los .ttf/.otf del repo a la carpeta Javier Font
-- Devuelve: true, descargadas, fallidas  (o false, mensajeDeError)
local function SyncFromGitHub(repoStr, progress)
    local user, repo, branch, path = ParseRepo(repoStr)
    if not user then return false, "Formato: usuario/repo/carpeta" end

    local targets, apiErr = ListViaGitHubApi(user, repo, branch, path)
    if not targets or #targets == 0 then
        local jsTargets, jsErr = ListViaJsDelivr(user, repo, branch, path)
        if not jsTargets then
            return false, "No se pudo leer el repo (GitHub: " .. tostring(apiErr or "sin fuentes")
                .. " | jsDelivr: " .. tostring(jsErr) .. ")"
        end
        targets = jsTargets
    end

    local done, failed = 0, 0
    for i, item in ipairs(targets) do
        if progress then progress(i, #targets, item.name) end
        local safeName = item.name:gsub("[^%w%._%-]", "_")
        local okDl = false
        for _, url in ipairs(item.urls) do
            okDl = DownloadFont(url, safeName)
            if okDl then break end
        end
        if okDl then done = done + 1 else failed = failed + 1 end
    end
    return true, done, failed
end

-- [4] SMART ICON & GLYPH FILTER
local function IsIconOrProtectedElement(inst)
    if not inst or not inst.Parent then return true end

    -- 1. Protect our own UIs & Masterstrap Suite
    local p = inst
    while p do
        local n = p.Name
        if n == "JavierFont_UI" or n == "Masterstrap_ShaderUI" then
            return true
        end
        -- Protect Roblox TopBar, Chrome Unibar, InGameMenu, Voice & Core system icons
        if n == "TopBarApp" or n == "Chrome" or n == "UnibarLeftFrame" or n == "UnibarRightFrame" 
           or n == "InGameMenuInformational" or n == "CoreGuiTopBar" or n == "ControlBar"
           or n == "TopBarFrame" or n == "RightIconsFrame" or n == "LeftIconsFrame" then
            return true
        end
        p = p.Parent
    end

    -- 2. Check Instance Name heuristics for Icon containers
    local nameLower = inst.Name:lower()
    if nameLower:find("icon") or nameLower:find("glyph") or nameLower:find("symbol") 
       or nameLower:find("vector") or nameLower:find("badge") or nameLower:find("dot") 
       or nameLower:find("avatar") or nameLower:find("thumb") or nameLower:find("arrow") then
        return true
    end

    -- 3. Check Text content for known Roblox icon glyph slugs
    local txt = tostring(inst.Text or "")
    if #txt == 0 then return false end

    -- Glyphs with slug names (e.g., three-dots-horizontal, magnifying-glass-pl, arrow-from-bottom-right, etc.)
    if txt:find("%-") and (
        txt:find("arrow") or txt:find("dots") or txt:find("glass") or txt:find("speech") 
        or txt:find("bubble") or txt:find("circle") or txt:find("cross") or txt:find("settings") 
        or txt:find("flag") or txt:find("help") or txt:find("tilt") or txt:find("report") 
        or txt:find("camera") or txt:find("volume") or txt:find("mic") or txt:find("player")
        or txt:find("heart") or txt:find("star") or txt:find("check") or txt:find("shield")
        or txt:find("chevron") or txt:find("menu") or txt:find("close") or txt:find("search")
    ) then
        return true
    end

    -- Single/multi-byte special unicode icon codepoints
    if #txt <= 4 then
        local b1 = string.byte(txt, 1) or 0
        if b1 >= 0xE0 and b1 <= 0xF4 then
            return true
        end
    end

    return false
end

-- [5] INJECTION & RESTORATION ENGINE
local function ApplyFontAndSizeToInstance(inst, fontData, sizeMultiplier)
    if not inst or not inst.Parent then return end
    if inst:IsA("TextLabel") or inst:IsA("TextButton") or inst:IsA("TextBox") then
        -- Skip if protected icon / topbar element
        if IsIconOrProtectedElement(inst) then return end

        pcall(function()
            if not FontEngine.OriginalFonts[inst] then
                FontEngine.OriginalFonts[inst] = inst.Font
            end
            if not FontEngine.OriginalFontFaces[inst] then
                FontEngine.OriginalFontFaces[inst] = inst.FontFace
            end
            if not FontEngine.OriginalSizes[inst] then
                FontEngine.OriginalSizes[inst] = inst.TextSize
            end
            if FontEngine.OriginalScaled[inst] == nil then
                FontEngine.OriginalScaled[inst] = inst.TextScaled
            end

            if fontData then
                if fontData.fontFace then
                    inst.FontFace = fontData.fontFace
                end
            end

            if sizeMultiplier and sizeMultiplier ~= 1.0 then
                local baseSize = FontEngine.OriginalSizes[inst] or 14
                if inst.TextScaled then
                    inst.TextScaled = false
                end
                local newSize = math.clamp(math.round(baseSize * sizeMultiplier), 8, 80)
                inst.TextSize = newSize
            elseif sizeMultiplier == 1.0 then
                if FontEngine.OriginalSizes[inst] then
                    inst.TextSize = FontEngine.OriginalSizes[inst]
                end
                if FontEngine.OriginalScaled[inst] ~= nil then
                    inst.TextScaled = FontEngine.OriginalScaled[inst]
                end
            end
        end)
    end
end

local function GetCurrentFontData()
    if FontEngine.CurrentFont == "Default" then return nil end
    if FontEngine.CustomFonts[FontEngine.CurrentFont] then
        return FontEngine.CustomFonts[FontEngine.CurrentFont]
    end
    return nil
end

local function ScanAndApplyAll()
    local fontData = GetCurrentFontData()
    local sizeMult = FontEngine.SizeMultipliers[FontEngine.CurrentSizeStep] or 1.0

    local function scanTree(parent)
        if not parent then return end
        for _, child in ipairs(parent:GetDescendants()) do
            ApplyFontAndSizeToInstance(child, fontData, sizeMult)
        end
    end

    if LocalPlayer then pcall(function() scanTree(LocalPlayer:FindFirstChild("PlayerGui")) end) end
    pcall(function() scanTree(game:GetService("CoreGui")) end)
    pcall(function() scanTree(workspace) end)
end

local function StopAutoHooks()
    for _, conn in pairs(FontEngine.HookConnections) do
        pcall(function()
            if typeof(conn) == "RBXScriptConnection" then
                conn:Disconnect()
            end
        end)
    end
    FontEngine.HookConnections = {}
end

local function StartAutoHooks()
    StopAutoHooks()

    local function setupListener(parent, name)
        if not parent then return end
        local conn = parent.DescendantAdded:Connect(function(child)
            if FontEngine.IsActive then
                local fontData = GetCurrentFontData()
                local sizeMult = FontEngine.SizeMultipliers[FontEngine.CurrentSizeStep] or 1.0
                ApplyFontAndSizeToInstance(child, fontData, sizeMult)
            end
        end)
        FontEngine.HookConnections[name] = conn
    end

    if LocalPlayer then pcall(function() setupListener(LocalPlayer:WaitForChild("PlayerGui", 5), "PlayerGui") end) end
    pcall(function() setupListener(game:GetService("CoreGui"), "CoreGui") end)
    pcall(function() setupListener(workspace, "Workspace") end)
end

function FontEngine:ApplyFont(fontId)
    if fontId == "Default" or fontId == "Reset" then
        self:ResetToDefault()
        return
    end

    self.CurrentFont = fontId
    self.IsActive = true

    ScanAndApplyAll()
    StartAutoHooks()
end

function FontEngine:SetSizeStep(stepKey)
    if not self.SizeMultipliers[stepKey] then return end
    self.CurrentSizeStep = stepKey
    self.IsActive = true

    ScanAndApplyAll()
    StartAutoHooks()
end

function FontEngine:ResetToDefault()
    self.IsActive = false
    self.CurrentFont = "Default"
    self.CurrentSizeStep = "Normal"
    StopAutoHooks()

    for inst, originalFont in pairs(self.OriginalFonts) do
        if inst and inst.Parent then
            pcall(function()
                if self.OriginalFontFaces[inst] then
                    inst.FontFace = self.OriginalFontFaces[inst]
                else
                    inst.Font = originalFont
                end
                if self.OriginalSizes[inst] then
                    inst.TextSize = self.OriginalSizes[inst]
                end
                if self.OriginalScaled[inst] ~= nil then
                    inst.TextScaled = self.OriginalScaled[inst]
                end
            end)
        end
    end
    self.OriginalFonts = {}
    self.OriginalFontFaces = {}
    self.OriginalSizes = {}
    self.OriginalScaled = {}
end

-- [6] MOBILE USER INTERFACE (SYNCHRONIZED WITH SHADER.LUA SKELETON)
local function BuildFontUI()
    pcall(function()
        local function purge(parent)
            if not parent then return end
            for _, c in ipairs(parent:GetChildren()) do
                if c.Name == "JavierFont_UI" then
                    c:Destroy()
                end
            end
        end
        pcall(function() purge(game:GetService("CoreGui")) end)
        if LocalPlayer then pcall(function() purge(LocalPlayer:FindFirstChild("PlayerGui")) end) end
    end)

    local sg = Instance.new("ScreenGui")
    sg.Name = "JavierFont_UI"
    sg.ResetOnSpawn = false
    sg.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    sg.DisplayOrder = 160

    pcall(function()
        if syn and syn.protect_gui then
            syn.protect_gui(sg)
            sg.Parent = game:GetService("CoreGui")
        elseif gethui then
            sg.Parent = gethui()
        else
            sg.Parent = game:GetService("CoreGui")
        end
    end)
    if not sg.Parent then
        sg.Parent = LocalPlayer:WaitForChild("PlayerGui")
    end

    local Theme = {
        Bg = Color3.fromRGB(16, 16, 22),
        Card = Color3.fromRGB(26, 26, 34),
        CardHover = Color3.fromRGB(36, 36, 48),
        Border = Color3.fromRGB(48, 48, 64),
        Accent = Color3.fromRGB(0, 165, 255),
        AccentGreen = Color3.fromRGB(46, 204, 113),
        Text = Color3.fromRGB(245, 245, 250),
        Muted = Color3.fromRGB(140, 140, 160),
    }

    -- Floating Icon Button (Positioned at Y=136 directly below shader.lua Y=80)
    local MiniBar = Instance.new("Frame", sg)
    MiniBar.Name = "MiniBar"
    MiniBar.Size = UDim2.new(0, 46, 0, 46)
    MiniBar.Position = UDim2.new(0, 18, 0, 136)
    MiniBar.BackgroundColor3 = Theme.Bg
    MiniBar.BackgroundTransparency = 0.15
    Instance.new("UICorner", MiniBar).CornerRadius = UDim.new(0, 12)
    local MiniStroke = Instance.new("UIStroke", MiniBar)
    MiniStroke.Color = Theme.Accent
    MiniStroke.Thickness = 1.5

    local MiniBtn = Instance.new("TextButton", MiniBar)
    MiniBtn.Size = UDim2.new(1, 0, 1, 0)
    MiniBtn.BackgroundTransparency = 1
    MiniBtn.Text = "🔤"
    MiniBtn.TextSize = 22
    MiniBtn.Font = Enum.Font.GothamBold

    -- Main Card Panel
    local MainCard = Instance.new("Frame", sg)
    MainCard.Name = "MainCard"
    MainCard.Size = UDim2.new(0, 215, 0, 375)
    MainCard.Position = UDim2.new(0, 72, 0, 136)
    MainCard.BackgroundColor3 = Theme.Bg
    MainCard.BackgroundTransparency = 0.12
    Instance.new("UICorner", MainCard).CornerRadius = UDim.new(0, 14)
    local CardStroke = Instance.new("UIStroke", MainCard)
    CardStroke.Color = Theme.Border
    CardStroke.Thickness = 1.2

    -- Title Bar
    local Title = Instance.new("TextLabel", MainCard)
    Title.Size = UDim2.new(1, -20, 0, 32)
    Title.Position = UDim2.new(0, 10, 0, 4)
    Title.BackgroundTransparency = 1
    Title.Text = "Javier Font"
    Title.TextColor3 = Theme.Text
    Title.Font = Enum.Font.GothamBold
    Title.TextSize = 12
    Title.TextXAlignment = Enum.TextXAlignment.Center

    -- 5-Step Size Selector Bar
    local SizeBar = Instance.new("Frame", MainCard)
    SizeBar.Name = "SizeBar"
    SizeBar.Size = UDim2.new(1, -16, 0, 28)
    SizeBar.Position = UDim2.new(0, 8, 0, 36)
    SizeBar.BackgroundColor3 = Theme.Card
    Instance.new("UICorner", SizeBar).CornerRadius = UDim.new(0, 7)

    local sizeSteps = {
        { id = "Lowest", label = "50%", posIdx = 0 },
        { id = "Low", label = "75%", posIdx = 1 },
        { id = "Normal", label = "100%", posIdx = 2 },
        { id = "High", label = "125%", posIdx = 3 },
        { id = "Highest", label = "150%", posIdx = 4 },
    }

    local sizeButtons = {}
    local function UpdateSizeVisuals(selectedStep)
        for stepId, b in pairs(sizeButtons) do
            local isSel = (stepId == selectedStep)
            b.BackgroundColor3 = isSel and Theme.Accent or Color3.fromRGB(0, 0, 0)
            b.BackgroundTransparency = isSel and 0 or 1
            b.TextColor3 = isSel and Color3.new(1, 1, 1) or Theme.Muted
        end
    end

    local stepW = 1 / #sizeSteps
    for _, step in ipairs(sizeSteps) do
        local b = Instance.new("TextButton", SizeBar)
        b.Size = UDim2.new(stepW, -2, 1, -4)
        b.Position = UDim2.new(step.posIdx * stepW, 1, 0, 2)
        b.BackgroundTransparency = 1
        b.Text = step.label
        b.Font = Enum.Font.GothamBold
        b.TextSize = 9
        b.TextColor3 = Theme.Muted
        Instance.new("UICorner", b).CornerRadius = UDim.new(0, 6)
        sizeButtons[step.id] = b

        b.MouseButton1Click:Connect(function()
            UpdateSizeVisuals(step.id)
            FontEngine:SetSizeStep(step.id)
        end)
    end

    -- Scroll List for Fonts
    local Scroll = Instance.new("ScrollingFrame", MainCard)
    Scroll.Size = UDim2.new(1, -16, 1, -74)
    Scroll.Position = UDim2.new(0, 8, 0, 68)
    Scroll.BackgroundTransparency = 1
    Scroll.BorderSizePixel = 0
    Scroll.ScrollBarThickness = 2
    Scroll.ScrollBarImageColor3 = Theme.Border
    Scroll.CanvasSize = UDim2.new(0, 0, 0, 0)
    Scroll.AutomaticCanvasSize = Enum.AutomaticSize.Y

    local Layout = Instance.new("UIListLayout", Scroll)
    Layout.SortOrder = Enum.SortOrder.LayoutOrder
    Layout.Padding = UDim.new(0, 5)
    Layout.HorizontalAlignment = Enum.HorizontalAlignment.Center

    -- Dragging Logic (Identical to shader.lua)
    local function EnableDrag(targetFrame, dragHandle)
        local dragging = false
        local dragInput, dragStart, startPos
        dragHandle.InputBegan:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
                dragging = true
                dragStart = input.Position
                startPos = targetFrame.Position
                input.Changed:Connect(function()
                    if input.UserInputState == Enum.UserInputState.End then
                        dragging = false
                    end
                end)
            end
        end)
        dragHandle.InputChanged:Connect(function(input)
            if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
                dragInput = input
            end
        end)
        UserInputService.InputChanged:Connect(function(input)
            if input == dragInput and dragging then
                local delta = input.Position - dragStart
                targetFrame.Position = UDim2.new(
                    startPos.X.Scale, startPos.X.Offset + delta.X,
                    startPos.Y.Scale, startPos.Y.Offset + delta.Y
                )
            end
        end)
    end
    EnableDrag(MiniBar, MiniBtn)
    EnableDrag(MainCard, Title)

    MiniBtn.MouseButton1Click:Connect(function()
        MainCard.Visible = not MainCard.Visible
    end)

    -- Estado / mensajes
    local statusLabel = Instance.new("TextLabel", Scroll)
    statusLabel.Name = "Status"
    statusLabel.Size = UDim2.new(1, -6, 0, 52)
    statusLabel.BackgroundTransparency = 1
    statusLabel.TextColor3 = Theme.Muted
    statusLabel.Font = Enum.Font.Gotham
    statusLabel.TextSize = 10
    statusLabel.TextWrapped = true
    statusLabel.TextXAlignment = Enum.TextXAlignment.Left
    statusLabel.TextYAlignment = Enum.TextYAlignment.Top
    statusLabel.LayoutOrder = 0
    statusLabel.Text = "Tus fuentes se descargan solas al abrir el script."

    local function SetStatus(t) statusLabel.Text = t end

    -- Lista de fuentes (las que están en la carpeta Javier Font)
    local activeButtons = {}
    local function UpdateButtonVisuals(selectedId)
        for id, btn in pairs(activeButtons) do
            local isSel = (id == selectedId)
            btn.BackgroundColor3 = isSel and Theme.AccentGreen or Theme.Card
            btn.TextColor3 = isSel and Color3.new(1, 1, 1) or Theme.Text
            local stroke = btn:FindFirstChildOfClass("UIStroke")
            if stroke then
                stroke.Color = isSel and Theme.AccentGreen or Theme.Border
            end
        end
    end

    local fontButtons = {}
    local loadedFonts = {}
    local lastSignature = nil

    local function RefreshFontList(force)
        if not FS.Supported then
            SetStatus("Tu executor no soporta archivos (necesita getcustomasset, listfiles, writefile).")
            return
        end

        SetupFolders()
        local files = ListCustomFontFiles()
        local signature = table.concat(files, "|")
        if not force and signature == lastSignature then return end
        lastSignature = signature
        if force then loadedFonts = {} end

        for _, btn in pairs(fontButtons) do btn:Destroy() end
        fontButtons = {}
        for k in pairs(activeButtons) do activeButtons[k] = nil end
        FontEngine.CustomFonts = {}

        for idx, fileName in ipairs(files) do
            local fontFace = loadedFonts[fileName] or BuildCustomFont(fileName)
            if fontFace then
                loadedFonts[fileName] = fontFace
                local id = "custom:" .. fileName
                local displayName = fileName:gsub("%.[^%.]+$", "")
                FontEngine.CustomFonts[id] = { id = id, name = displayName, fontFace = fontFace }

                local btn = Instance.new("TextButton", Scroll)
                btn.Name = "Btn_" .. fileName
                btn.Size = UDim2.new(1, -6, 0, 32)
                btn.BackgroundColor3 = Theme.Card
                btn.Text = displayName
                btn.TextColor3 = Theme.Text
                btn.FontFace = fontFace
                btn.TextSize = 12
                btn.AutoButtonColor = false
                btn.LayoutOrder = 10 + idx
                Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 7)
                local stroke = Instance.new("UIStroke", btn)
                stroke.Color = Theme.Border
                stroke.Thickness = 1

                fontButtons[id] = btn
                activeButtons[id] = btn

                btn.MouseButton1Click:Connect(function()
                    UpdateButtonVisuals(id)
                    FontEngine:ApplyFont(id)
                end)
            end
        end

        -- Si la fuente activa ya no existe, volver a la original
        local cur = FontEngine.CurrentFont
        if cur ~= "Default" and not FontEngine.CustomFonts[cur] then
            FontEngine:ResetToDefault()
            UpdateButtonVisuals("Default")
            UpdateSizeVisuals("Normal")
        elseif cur ~= "Default" then
            UpdateButtonVisuals(cur)
        end
    end

    local syncing = false
    local function DoSync()
        if syncing then return end
        local repoStr = (GITHUB_REPO or ""):gsub("%s+", "")
        if repoStr == "" then return end
        syncing = true
        SetStatus("⏳ Conectando con GitHub...")

        local ok, success, info, failed = pcall(SyncFromGitHub, repoStr, function(i, total, name)
            SetStatus("Descargando " .. i .. "/" .. total .. ": " .. tostring(name))
        end)

        syncing = false

        if not ok then
            SetStatus("❌ " .. tostring(success))
        elseif success == true then
            local msg = "✔ " .. tostring(info) .. " fuente(s) descargada(s)"
            if failed and failed > 0 then msg = msg .. " (" .. failed .. " fallaron)" end
            SetStatus(msg)
        else
            SetStatus("❌ " .. tostring(info))
        end
        pcall(RefreshFontList, true)
    end

    -- Al abrir: muestra lo que ya hay, descarga de GitHub (si GITHUB_REPO tiene valor) y vigila la carpeta
    task.spawn(function()
        pcall(RefreshFontList, false)
        DoSync()
        while sg and sg.Parent do
            task.wait(3)
            pcall(RefreshFontList, false)
        end
    end)

    -- Universal Reset Button
    local resetBtn = Instance.new("TextButton", Scroll)
    resetBtn.Name = "Btn_Reset"
    resetBtn.Size = UDim2.new(1, -6, 0, 30)
    resetBtn.BackgroundColor3 = Color3.fromRGB(45, 22, 26)
    resetBtn.Text = "🔄 Reset Default Fonts"
    resetBtn.TextColor3 = Color3.fromRGB(255, 120, 130)
    resetBtn.Font = Enum.Font.GothamBold
    resetBtn.TextSize = 11
    resetBtn.LayoutOrder = 99
    Instance.new("UICorner", resetBtn).CornerRadius = UDim.new(0, 7)
    local rStroke = Instance.new("UIStroke", resetBtn)
    rStroke.Color = Color3.fromRGB(90, 40, 50)
    rStroke.Thickness = 1

    resetBtn.MouseButton1Click:Connect(function()
        UpdateButtonVisuals("Default")
        UpdateSizeVisuals("Normal")
        FontEngine:ResetToDefault()
    end)

    -- Default Selection
    UpdateButtonVisuals("Default")
    UpdateSizeVisuals("Normal")
end

-- Launch Suite
BuildFontUI()
print("[Javier Font v4.2] Smart Icon Filter & Global Font Engine Loaded.")
