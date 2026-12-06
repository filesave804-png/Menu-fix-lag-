-- LagMenu v6: mặc định chỉ ẨN. Xóa là lệnh riêng (giữ quái + NPC + nhân vật). Có sàn bật/tắt
local genv = (getgenv and getgenv()) or _G
local SG = game:GetService("StarterGui")
local function note(t)
    pcall(function() SG:SetCore("SendNotification", {Title="LagMenu", Text=tostring(t):sub(1,180), Duration=5}) end)
end
if genv.LagMenu_Stop then pcall(genv.LagMenu_Stop) end
if not game:IsLoaded() then game.Loaded:Wait() end

local W, L = workspace, game:GetService("Lighting")
local R = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local HS = game:GetService("HttpService")
local Plrs = game:GetService("Players")
local P = Plrs.LocalPlayer
local T = W:WaitForChild("Terrain")

-- ===== CẤU HÌNH =====
local DEF = {map=true, fx=true, lite=true, fps=true, mute=true} -- bật khi chạy lần đầu (thêm floor=true nếu muốn tự bật sàn)
local ALWAYS_DEFAULT = false
local AUTO_SCAN = true

local stopped = false
local conns = {}
local function C(sig, fn) local c = sig:Connect(fn); conns[#conns + 1] = c; return c end
local weak = {__mode = "k"}
local st, orig = {}, {}
local sMap, sFx, sTex, sMat, sLite = setmetatable({}, weak), setmetatable({}, weak),
    setmetatable({}, weak), setmetatable({}, weak), setmetatable({}, weak)
local f, tg, g, guiParent, delBtn
local paints = {}
local delOn = false
local floorPart, floorY, floorConn

-- ===== LƯU SETTINGS =====
local FILE = "LagMenu6_settings.json"
local canFS = (writefile and readfile and isfile) and true or false
local cfg = {}
if canFS then pcall(function() if isfile(FILE) then cfg = HS:JSONDecode(readfile(FILE)) end end) end
local hasSave = next(cfg) ~= nil
local function save()
    if not canFS then return end
    local d = {}
    for k, v in pairs(st) do d[k] = v end
    if f and tg then
        d.fx_, d.fy_ = f.Position.X.Offset, f.Position.Y.Offset
        d.tx_, d.ty_ = tg.Position.X.Offset, tg.Position.Y.Offset
        d.open_ = f.Visible
    end
    pcall(function() writefile(FILE, HS:JSONEncode(d)) end)
end
note("[1/4] Khởi tạo OK")

-- ===== PHẠM VI: mọi thứ trong workspace trừ quái/NPC/nhân vật =====
local SKIP = {Camera=true, Terrain=true, Enemies=true, NPCs=true, Characters=true, _WorldOrigin=true}

local function hasHum(v)
    local p = v.Parent
    while p and p ~= W do
        if p:IsA("Model") and p:FindFirstChildOfClass("Humanoid") then return true end
        p = p.Parent
    end
    return false
end
local function topOf(v)
    local c = v
    while c.Parent and c.Parent ~= W do c = c.Parent end
    if c.Parent == W then return c end
end
local function inScope(v)
    if v == floorPart then return false end
    local top = topOf(v)
    if not top or SKIP[top.Name] or top:IsA("Camera") or top:IsA("Terrain") then return false end
    if hasHum(v) then return false end
    return true
end

-- ===== LOGIC ẨN =====
local FXC = {"ParticleEmitter","Trail","Beam","Fire","Smoke","Sparkles"}
local function isFx(v) for _, c in ipairs(FXC) do if v:IsA(c) then return true end end return v:IsA("Light") end

local function doMap(v)
    if v:IsA("BasePart") and inScope(v) then
        if sMap[v] == nil then sMap[v] = v.Transparency end
        v.Transparency = 1; v.CastShadow = false
    end
end
local function doFx(v)
    if isFx(v) then
        if sFx[v] == nil then sFx[v] = v.Enabled end
        v.Enabled = false
    end
end
local function doTex(v)
    if not (v:IsA("Decal") or v:IsA("Texture") or v:IsA("MeshPart")) or not inScope(v) then return end
    if v:IsA("MeshPart") then
        if v.TextureID ~= "" then
            if sTex[v] == nil then sTex[v] = v.TextureID end
            v.TextureID = ""
        end
    else
        if sTex[v] == nil then sTex[v] = v.Transparency end
        v.Transparency = 1
    end
end
local function doMat(v)
    if v:IsA("BasePart") and inScope(v) then
        if sMat[v] == nil then sMat[v] = {v.Material, v.Reflectance} end
        v.Material = Enum.Material.SmoothPlastic; v.Reflectance = 0
    end
end
local function applyAll(v)
    if st.map then doMap(v) end
    if st.fx then doFx(v) end
    if st.tex then doTex(v) end
    if st.mat then doMat(v) end
end

local function restore(tbl, fn)
    for v, o in pairs(tbl) do if v.Parent then pcall(fn, v, o) end end
    table.clear(tbl)
end
local function sweepList(list, fn)
    task.spawn(function()
        for i = 1, #list do
            if stopped then return end
            pcall(fn, list[i])
            if i % 300 == 0 then task.wait() end
        end
    end)
end
local function sweepWith(fn) sweepList(W:GetDescendants(), fn) end

local function applyLite()
    if L.GlobalShadows then L.GlobalShadows = false end
    if L.FogEnd < 9e9 then L.FogEnd = 9e9 end
    if T.WaterWaveSize ~= 0 then T.WaterWaveSize = 0 end
    if T.WaterWaveSpeed ~= 0 then T.WaterWaveSpeed = 0 end
    for _, v in ipairs(L:GetChildren()) do
        if v:IsA("PostEffect") then
            if sLite[v] == nil then sLite[v] = v.Enabled end
            v.Enabled = false
        elseif v:IsA("Atmosphere") then
            if sLite[v] == nil then sLite[v] = {v.Density, v.Haze} end
            v.Density = 0; v.Haze = 0
        end
    end
    pcall(function()
        local r = settings().Rendering
        if r.QualityLevel.Value ~= 1 then r.QualityLevel = Enum.QualityLevel.Level01 end
    end)
end

local A = {}
function A.map(on)
    if on then
        sweepWith(doMap)
        if orig.wt == nil then orig.wt = T.WaterTransparency end
        T.WaterTransparency = 1
    else
        restore(sMap, function(v, t) v.Transparency = t end)
        T.WaterTransparency = orig.wt or 0.5
    end
end
function A.fx(on) if on then sweepWith(doFx) else restore(sFx, function(v, e) v.Enabled = e end) end end
function A.tex(on)
    if on then sweepWith(doTex)
    else restore(sTex, function(v, o) if typeof(o) == "string" then v.TextureID = o else v.Transparency = o end end) end
end
function A.mat(on)
    if on then sweepWith(doMat)
    else restore(sMat, function(v, o) v.Material = o[1]; v.Reflectance = o[2] end) end
end
function A.lite(on)
    if on then
        if orig.gs == nil then orig.gs, orig.fe, orig.ws = L.GlobalShadows, L.FogEnd, T.WaterWaveSize end
        applyLite()
    else
        L.GlobalShadows = orig.gs ~= false; L.FogEnd = orig.fe or 1e5; T.WaterWaveSize = orig.ws or 0.15
        restore(sLite, function(v, o)
            if typeof(o) == "table" then v.Density = o[1]; v.Haze = o[2] else v.Enabled = o end
        end)
    end
end
function A.r3d(on) R:Set3dRenderingEnabled(not on) end
function A.fps(on) pcall(function() setfpscap(on and 30 or 60) end) end
function A.mute(on) pcall(function() UserSettings():GetService("UserGameSettings").MasterVolume = on and 0 or 1 end) end
function A.floor(on)
    if floorConn then floorConn:Disconnect(); floorConn = nil end
    if floorPart then pcall(function() floorPart:Destroy() end); floorPart = nil end
    if on then
        floorPart = Instance.new("Part")
        floorPart.Name = "LagFloor"
        floorPart.Size = Vector3.new(60, 1, 60); floorPart.Anchored = true
        floorPart.Transparency = 1; floorPart.Parent = W
        floorY = nil
        floorConn = C(R.Heartbeat, function()
            local c = P.Character
            local r = c and c:FindFirstChild("HumanoidRootPart")
            if not r or not floorPart then return end
            local y = r.Position.Y
            if not floorY or y < floorY - 4 then floorY = y - 3.5 end
            floorPart.CFrame = CFrame.new(r.Position.X, floorY, r.Position.Z)
        end)
    end
end

local function setFeat(k, on)
    st[k] = on
    pcall(A[k], on)
    if paints[k] then pcall(paints[k]) end
    save()
end

-- ===== XÓA (lệnh riêng, không hoàn tác) =====
local function strong(inst, top)
    for _, c in ipairs(inst:GetChildren()) do
        if c:IsA("Camera") or c:IsA("Terrain") or c:IsA("Humanoid") then
        elseif c == floorPart then
        elseif top and SKIP[c.Name] then
        elseif Plrs:GetPlayerFromCharacter(c) then
        elseif c:IsA("Model") and c:FindFirstChildOfClass("Humanoid") then
        elseif c:FindFirstChildWhichIsA("Humanoid", true) then strong(c, false)
        elseif c:IsA("BasePart") or c:IsA("Model") or c:IsA("Folder") then
            pcall(c.Destroy, c)
        end
    end
end
local function deleteAll()
    strong(W, true)
    pcall(function() T:Clear() end)
end
local function startDelete()
    if delOn then return end
    delOn = true
    pcall(deleteAll)
    if delBtn then
        delBtn.Text = "ĐÃ XÓA MAP (đang tự dọn)"
        delBtn.BackgroundColor3 = Color3.fromRGB(80, 80, 80)
    end
    note("Đã xóa map (giữ quái, NPC). Không hoàn tác")
end

-- ===== QUÉT KHI QUA MAP KHÁC =====
local lastScan = 0
local function rescan()
    if stopped or tick() - lastScan < 3 then return end
    lastScan = tick()
    task.spawn(function()
        task.wait(1.5)
        if stopped then return end
        if st.map or st.fx or st.tex or st.mat then sweepWith(applyAll) end
        if st.lite then pcall(applyLite) end
    end)
end

local queue = {}
C(W.DescendantAdded, function(v)
    if st.map or st.fx or st.tex or st.mat then queue[#queue + 1] = v end
end)

-- ===== LỆNH CHAT =====
local FEAT = {an="map", fx="fx", tex="tex", mat="mat", lite="lite", ["3d"]="r3d",
    fps="fps", mute="mute", floor="floor"}
local last, lastT = "", 0
local function toggleMenu()
    if not f then note("Menu chưa tạo được") return end
    f.Visible = not f.Visible
    if tg then tg.BackgroundColor3 = f.Visible and Color3.fromRGB(40, 140, 70) or Color3.fromRGB(150, 45, 45) end
    save()
end
local function handle(msg)
    if type(msg) ~= "string" then return end
    msg = msg:lower():match("^%s*(.-)%s*$")
    local c = msg:match("^[/!](%w+)")
    if not c then return end
    if msg == last and tick() - lastT < 0.5 then return end
    last, lastT = msg, tick()
    if c == "hien" then setFeat("map", false); note("Đã hiện map")
    elseif c == "xoa" then startDelete()
    elseif c == "quet" then lastScan = 0; rescan(); note("Đã quét lại")
    elseif c == "menu" then toggleMenu()
    elseif c == "bat" then for k, v in pairs(DEF) do setFeat(k, v) end; note("Đã bật mặc định")
    elseif c == "tat" then
        for _, k in pairs(FEAT) do if st[k] then setFeat(k, false) end end
        note("Đã tắt hết")
    elseif FEAT[c] then
        local k = FEAT[c]; setFeat(k, not st[k]); note(c .. ": " .. (st[k] and "BẬT" or "TẮT"))
    elseif c == "help" then
        note("!an !hien !floor !fx !tex !mat !lite !3d !fps !mute !quet !menu !bat !tat | !xoa = XÓA map")
    end
end
C(P.Chatted, handle)
pcall(function()
    C(game:GetService("TextChatService").MessageReceived, function(m)
        if m.TextSource and m.TextSource.UserId == P.UserId then handle(m.Text) end
    end)
end)
note("[2/4] Lệnh chat OK (!help)")

-- ===== GUI =====
local function clampPos(x, y, w, h)
    local vs = (W.CurrentCamera and W.CurrentCamera.ViewportSize) or Vector2.new(800, 600)
    return math.clamp(x, 0, math.max(0, vs.X - w)), math.clamp(y, 0, math.max(0, vs.Y - h))
end
local function makeDrag(handle_, target, onTap)
    local dragging, moved, start, startPos
    handle_.InputBegan:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 or i.UserInputType == Enum.UserInputType.Touch then
            dragging, moved, start, startPos = true, false, i.Position, target.Position
            i.Changed:Connect(function()
                if i.UserInputState == Enum.UserInputState.End then
                    dragging = false
                    if not moved and onTap then onTap() end
                    if moved then save() end
                end
            end)
        end
    end)
    C(UIS.InputChanged, function(i)
        if dragging and (i.UserInputType == Enum.UserInputType.MouseMovement or i.UserInputType == Enum.UserInputType.Touch) then
            local d = i.Position - start
            if d.Magnitude > 6 then moved = true end
            target.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end
    end)
end

local items = {
    {"map", "Ẩn map"}, {"floor", "Sàn khóa độ cao"}, {"fx", "Tắt hiệu ứng"},
    {"tex", "Tắt texture map"}, {"mat", "Vật liệu nhẵn (map)"}, {"lite", "Tắt bóng/sương/nước"},
    {"r3d", "Tắt hình 3D"}, {"fps", "FPS 30"}, {"mute", "Tắt âm thanh"},
}

local okGui, errGui = pcall(function()
    g = Instance.new("ScreenGui")
    g.Name = "LagMenu"; g.ResetOnSpawn = false; g.DisplayOrder = 999
    local cands = {}
    if gethui then pcall(function() cands[#cands + 1] = gethui() end) end
    pcall(function() cands[#cands + 1] = game:GetService("CoreGui") end)
    local pg = P:FindFirstChild("PlayerGui") or P:WaitForChild("PlayerGui", 10)
    if pg then cands[#cands + 1] = pg end
    for _, p in ipairs(cands) do
        if pcall(function() g.Parent = p end) and g.Parent == p then guiParent = p break end
    end
    if not guiParent then error("không gắn được menu") end

    f = Instance.new("Frame", g)
    f.Size = UDim2.fromOffset(190, 280)
    local x, y = clampPos(cfg.fx_ or 70, cfg.fy_ or 60, 190, 280)
    f.Position = UDim2.fromOffset(x, y)
    f.BackgroundColor3 = Color3.fromRGB(25, 25, 25); f.BorderSizePixel = 0
    Instance.new("UICorner", f)

    local title = Instance.new("TextLabel", f)
    title.Size = UDim2.new(1, 0, 0, 28)
    title.Text = "Giảm lag (kéo để di chuyển)" .. (canFS and "" or " [không lưu]")
    title.BackgroundColor3 = Color3.fromRGB(45, 45, 45); title.TextColor3 = Color3.new(1, 1, 1)
    title.Font = Enum.Font.GothamBold; title.TextSize = 11; title.BorderSizePixel = 0
    Instance.new("UICorner", title)

    local sf = Instance.new("ScrollingFrame", f)
    sf.Position = UDim2.fromOffset(0, 32); sf.Size = UDim2.new(1, 0, 1, -34)
    sf.BackgroundTransparency = 1; sf.BorderSizePixel = 0; sf.ScrollBarThickness = 4
    sf.AutomaticCanvasSize = Enum.AutomaticSize.Y; sf.CanvasSize = UDim2.new()
    local lay = Instance.new("UIListLayout", sf)
    lay.Padding = UDim.new(0, 3); lay.HorizontalAlignment = Enum.HorizontalAlignment.Center

    local function btn(text)
        local b = Instance.new("TextButton", sf)
        b.Size = UDim2.new(1, -10, 0, 26); b.BorderSizePixel = 0; b.Text = text
        b.Font = Enum.Font.Gotham; b.TextSize = 12; b.TextColor3 = Color3.new(1, 1, 1)
        b.BackgroundColor3 = Color3.fromRGB(60, 60, 60)
        return b
    end
    for _, it in ipairs(items) do
        local k, name = it[1], it[2]
        local b = btn(name)
        paints[k] = function()
            b.Text = name .. ": " .. (st[k] and "BẬT" or "TẮT")
            b.BackgroundColor3 = st[k] and Color3.fromRGB(40, 140, 70) or Color3.fromRGB(60, 60, 60)
        end
        paints[k]()
        b.MouseButton1Click:Connect(function() setFeat(k, not st[k]) end)
    end

    delBtn = btn("XÓA MAP (vĩnh viễn)")
    delBtn.BackgroundColor3 = Color3.fromRGB(150, 45, 45)
    local sure = false
    delBtn.MouseButton1Click:Connect(function()
        if delOn then return end
        if not sure then
            sure = true; delBtn.Text = "Bấm lần nữa để xác nhận"
            task.delay(3, function() if not delOn then sure = false; delBtn.Text = "XÓA MAP (vĩnh viễn)" end end)
        else startDelete() end
    end)

    tg = Instance.new("TextButton", g)
    tg.Size = UDim2.fromOffset(40, 40)
    local tx, ty = clampPos(cfg.tx_ or 20, cfg.ty_ or 60, 40, 40)
    tg.Position = UDim2.fromOffset(tx, ty)
    tg.Text = "≡"; tg.TextSize = 24; tg.Font = Enum.Font.GothamBold
    tg.TextColor3 = Color3.new(1, 1, 1); tg.BorderSizePixel = 0
    Instance.new("UICorner", tg).CornerRadius = UDim.new(1, 0)
    f.Visible = cfg.open_ ~= false
    tg.BackgroundColor3 = f.Visible and Color3.fromRGB(40, 140, 70) or Color3.fromRGB(150, 45, 45)

    makeDrag(title, f)
    makeDrag(tg, tg, toggleMenu)
end)
if okGui then note("[3/4] Menu gắn vào: " .. guiParent.Name)
else note("[3/4] Menu lỗi: " .. tostring(errGui) .. " (vẫn dùng được lệnh chat)") end

-- ===== VÒNG LẶP NHẸ =====
C(L:GetPropertyChangedSignal("GlobalShadows"), function()
    if st.lite and L.GlobalShadows then L.GlobalShadows = false end
end)
C(L:GetPropertyChangedSignal("FogEnd"), function()
    if st.lite and L.FogEnd < 9e9 then L.FogEnd = 9e9 end
end)
C(L.ChildAdded, function(v)
    if st.lite and (v:IsA("PostEffect") or v:IsA("Atmosphere")) then task.defer(function() pcall(applyLite) end) end
end)

local function watch()
    if g then
        if not g.Parent and guiParent then pcall(function() g.Parent = guiParent end) end
        g.Enabled = true
    end
    if st.lite then applyLite() end
    if st.r3d then R:Set3dRenderingEnabled(false) end
    if st.fps then A.fps(true) end
    if st.mute then A.mute(true) end
    if st.floor and (not floorPart or not floorPart.Parent) then A.floor(true) end
end

C(W.ChildAdded, function(v) if AUTO_SCAN then rescan() end end)
C(P.CharacterAdded, function() task.wait(2); if AUTO_SCAN then rescan() end end)

local tw, tp, td, lastPos = 0, 0, 0, nil
C(R.Heartbeat, function(dt)
    if stopped then return end
    local n = #queue
    if n > 0 then
        if n > 30000 then table.clear(queue)
        else
            for _ = 1, math.min(n, 120) do
                local v = table.remove(queue)
                if v and v.Parent then pcall(applyAll, v) end
            end
        end
    end
    tw = tw + dt
    if tw >= 3 then tw = 0; pcall(watch) end
    if delOn then
        td = td + dt
        if td >= 1 then td = 0; pcall(deleteAll) end
    end
    tp = tp + dt
    if tp >= 0.5 then
        tp = 0
        if AUTO_SCAN then
            local c = P.Character
            local r = c and c:FindFirstChild("HumanoidRootPart")
            if r then
                local p = r.Position
                if lastPos and (p - lastPos).Magnitude > 200 then rescan() end
                lastPos = p
            end
        end
    end
end)

genv.LagMenu_Stop = function()
    stopped = true
    for _, c in ipairs(conns) do pcall(function() c:Disconnect() end) end
    pcall(function() if g then g:Destroy() end end)
    pcall(function() if floorPart then floorPart:Destroy() end end)
end

-- ===== TỰ BẬT KHI CHẠY (chỉ ẩn, KHÔNG xóa) =====
task.spawn(function()
    for _, it in ipairs(items) do
        local k = it[1]
        local on
        if ALWAYS_DEFAULT or not hasSave then on = DEF[k] else on = cfg[k] end
        if on then setFeat(k, true) end
    end
    save()
    note("[4/4] Chạy xong (chỉ ẩn, chưa xóa)")
end)
