--[[
    SIROCCO UI  -  port para Luau (Roblox) do menu "Sirocco" (C++ / ImGui / DX11, design por typex)

    Uso rapido (no fim do arquivo tem um demo completo que recria o print):

        local Sirocco = loadstring(readfile("Sirocco_UI.lua"))()
        local win  = Sirocco.new({ name = "sirocco", accentFrom = 4 })
        local tab  = win:Tab("Aimbot", "aimbot")
        local card = tab:Card("Aimbot", "Section description", { toggle = true, default = true, side = "left" })
        card:Keybind("Aim key", { default = Enum.UserInputType.MouseButton2, mode = "Hold" })
        card:Slider("FOV size", { min = 10, max = 500, default = 120, step = 5, format = "%.0f px" })

    Tudo (cores, medidas, animacoes) segue theme/colors.h, layout.h e anim.h do projeto original.
]]

local Players          = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService       = game:GetService("RunService")
local TextService      = game:GetService("TextService")
local Lighting         = game:GetService("Lighting")
local HttpService      = game:GetService("HttpService")

local TweenService     = game:GetService("TweenService")

local Sirocco = {}
Sirocco.__index = Sirocco

local Tab = {}
Tab.__index = Tab

local Card = {}
Card.__index = Card

--------------------------------------------------------------------------------
-- tema (theme/config.h, colors.h, layout.h)
--------------------------------------------------------------------------------
local COL = {
    accent = Color3.fromRGB(0xF6, 0xC0, 0x6A),
    panel  = Color3.fromRGB(0x16, 0x18, 0x1C),
    text   = Color3.fromRGB(255, 255, 255),
    soft   = Color3.fromRGB(0xC3, 0xC5, 0xC9),
    muted  = Color3.fromRGB(0xA9, 0xAC, 0xB2),
    ink    = Color3.fromRGB(0x1B, 0x1C, 0x20),
    danger = Color3.fromRGB(0xFF, 0x8A, 0x7A),
    bubble = Color3.fromRGB(0x11, 0x11, 0x14),
    white  = Color3.new(1, 1, 1),
    black  = Color3.new(0, 0, 0),
}

-- alphas do original convertidos para Transparency do Roblox (1 - alpha)
local TR = {
    card      = 0.82, -- preto 18%
    line      = 0.93, -- branco 7%
    edge      = 0.89, -- branco 11%
    fill      = 0.92, -- branco 8%
    fillHot   = 0.87, -- branco 13%
    track     = 0.86, -- branco 14%
    switchOff = 0.82, -- branco 18%
    ring      = 0.70, -- branco 30%
}

local L = {
    menuW = 640, menuH = 546, radius = 12, margin = 14,
    headerH = 66, headerPad = 20, logo = 30, headerBtn = 34,
    railW = 52, railPad = 5, tile = 42, railGap = 6,
    gap = 12, cardR = 9, cardPad = 14, cardHead = 60, padTop = 10, padBottom = 14,
    checkH = 36, valueH = 40, sliderH = 51, segLabelH = 30,
    fieldH = 36, fieldPad = 14, fieldR = 8, itemR = 6, buttonH = 44,
    configRowH = 54, configGap = 8, toolbarGap = 8, rowBtn = 30,
    checkSize = 18, switchW = 34, switchH = 20, chipH = 24, ddItemH = 32,
}

local TEXT_SIZE = { body = 13, strong = 13, title = 14, caption = 12, wordmark = 19 }

--------------------------------------------------------------------------------
-- utilitarios
--------------------------------------------------------------------------------
local ATAN2 = math.atan2 or function(y, x) return math.atan(y, x) end
local function clamp(x, a, b) if x < a then return a elseif x > b then return b end return x end
local function sat(x) return clamp(x, 0, 1) end
local function lerp(a, b, t) return a + (b - a) * t end
local function easeOutCubic(t) t = 1 - sat(t); return 1 - t * t * t end
local function mixColor(a, b, t) return a:Lerp(b, sat(t)) end
local function round(x) return math.floor(x + 0.5) end

local function new(class, props, parent)
    local o = Instance.new(class)
    if props then
        for k, v in pairs(props) do o[k] = v end
    end
    if parent then o.Parent = parent end
    return o
end

local function corner(o, r)
    return new("UICorner", { CornerRadius = (r == "full") and UDim.new(1, 0) or UDim.new(0, r) }, o)
end

local function stroke(o, color, transparency, thickness)
    return new("UIStroke", {
        Color = color, Transparency = transparency, Thickness = thickness or 1,
        ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
    }, o)
end

local function padding(o, t, r, b, l)
    return new("UIPadding", {
        PaddingTop = UDim.new(0, t or 0), PaddingRight = UDim.new(0, r or 0),
        PaddingBottom = UDim.new(0, b or 0), PaddingLeft = UDim.new(0, l or 0),
    }, o)
end

local function listLayout(o, gap, order)
    return new("UIListLayout", {
        Padding = UDim.new(0, gap or 0), SortOrder = order or Enum.SortOrder.LayoutOrder,
        FillDirection = Enum.FillDirection.Vertical,
    }, o)
end

local function frame(props, parent)
    local p = { BorderSizePixel = 0, BackgroundColor3 = COL.white, BackgroundTransparency = 1 }
    for k, v in pairs(props or {}) do p[k] = v end
    return new("Frame", p, parent)
end

local function px(x, y) return UDim2.fromOffset(x, y) end

-- fontes: Gotham (a Onest original nao existe no Roblox)
local FONT_FAMILY = "rbxasset://fonts/families/GothamSSm.json"
local FONT_CACHE = {}
local function fontFace(kind)
    if FONT_CACHE[kind] ~= nil then return FONT_CACHE[kind] or nil end
    local weight = (kind == "title" or kind == "wordmark") and Enum.FontWeight.SemiBold
        or (kind == "strong") and Enum.FontWeight.Medium or Enum.FontWeight.Regular
    local ok, f = pcall(function() return Font.new(FONT_FAMILY, weight) end)
    FONT_CACHE[kind] = ok and f or false
    return ok and f or nil
end

local function setFont(obj, kind)
    local f = fontFace(kind)
    local okSet = false
    if f then okSet = pcall(function() obj.FontFace = f end) end
    if not okSet then
        pcall(function()
            obj.Font = (kind == "title" or kind == "wordmark") and Enum.Font.GothamBold
                or (kind == "strong") and Enum.Font.GothamMedium or Enum.Font.Gotham
        end)
    end
    obj.TextSize = TEXT_SIZE[kind] or 13
end

local function textLabel(parent, p)
    local l = new("TextLabel", {
        BackgroundTransparency = 1, BorderSizePixel = 0,
        Text = p.Text or "", TextColor3 = p.Color or COL.text,
        TextXAlignment = p.XAlign or Enum.TextXAlignment.Left,
        TextYAlignment = Enum.TextYAlignment.Center,
        TextTruncate = p.Truncate == false and Enum.TextTruncate.None or Enum.TextTruncate.AtEnd,
        Position = p.Position or px(0, 0), Size = p.Size or UDim2.new(1, 0, 1, 0),
        AnchorPoint = p.AnchorPoint or Vector2.new(0, 0),
        RichText = p.RichText or false, ZIndex = p.ZIndex or 1, Name = p.Name or "Text",
        TextWrapped = false,
    }, nil)
    setFont(l, p.Kind or "body")
    if p.TextSize then l.TextSize = p.TextSize end
    l.Parent = parent
    return l
end

local function measure(str, kind)
    local size = TEXT_SIZE[kind or "body"] or 13
    local font = (kind == "title" or kind == "wordmark") and Enum.Font.GothamBold
        or (kind == "strong") and Enum.Font.GothamMedium or Enum.Font.Gotham
    local ok, v = pcall(function() return TextService:GetTextSize(str, size, font, Vector2.new(100000, 100000)) end)
    if ok and v then return v.X end
    return #str * size * 0.55
end

-- botao transparente que cobre uma area
local function hitbox(parent, p)
    return new("TextButton", {
        Name = p.Name or "Hit", BackgroundTransparency = 1, BorderSizePixel = 0, Text = "",
        AutoButtonColor = false, Position = p.Position or px(0, 0), Size = p.Size or UDim2.new(1, 0, 1, 0),
        ZIndex = p.ZIndex or 1, AnchorPoint = p.AnchorPoint or Vector2.new(0, 0),
    }, parent)
end

local function pressInput(input)
    return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

--------------------------------------------------------------------------------
-- animacao (theme/anim.h): follow, spring e glide (borda traseira atrasada)
--------------------------------------------------------------------------------
local Anim = { active = {}, conn = nil }

local Follower = {}
Follower.__index = Follower
function Follower.new(value, speed, fn)
    local s = setmetatable({ value = value, target = value, speed = speed, fn = fn }, Follower)
    if fn then fn(value) end
    return s
end
function Follower:to(target, speed)
    if speed then self.speed = speed end
    if self.target == target and self.value == target then return end
    self.target = target
    Anim.active[self] = true
end
function Follower:snap(v)
    self.value, self.target = v, v
    Anim.active[self] = nil
    if self.fn then self.fn(v) end
end
function Follower:step(dt)
    local v = self.value + (self.target - self.value) * (1 - math.exp(-self.speed * dt))
    if math.abs(self.target - v) < 0.0005 then
        v = self.target
        Anim.active[self] = nil
    end
    self.value = v
    if self.fn then self.fn(v) end
end

local Spring = {}
Spring.__index = Spring
function Spring.new(value, stiffness, damping, fn)
    local s = setmetatable({ value = value, target = value, vel = 0, k = stiffness or 420, d = damping or 27, fn = fn }, Spring)
    if fn then fn(value) end
    return s
end
function Spring:to(target, k, d)
    if k then self.k = k end
    if d then self.d = d end
    if self.target == target and self.value == target and self.vel == 0 then return end
    self.target = target
    Anim.active[self] = true
end
function Spring:snap(v)
    self.value, self.target, self.vel = v, v, 0
    Anim.active[self] = nil
    if self.fn then self.fn(v) end
end
function Spring:step(dt)
    local slice = 1 / 480
    local left = math.min(dt, 0.05)
    while left > 0 do
        local h = math.min(left, slice)
        self.vel = self.vel + ((self.target - self.value) * self.k - self.vel * self.d) * h
        self.value = self.value + self.vel * h
        left = left - slice
    end
    if math.abs(self.target - self.value) < 0.001 and math.abs(self.vel) < 0.01 then
        self.value, self.vel = self.target, 0
        Anim.active[self] = nil
    end
    if self.fn then self.fn(self.value) end
end

-- duas bordas (from/to) com a de tras mais lenta, igual anim::slide
local Glide = {}
Glide.__index = Glide
function Glide.new(from, to, fn)
    local g = setmetatable({}, Glide)
    g.fn = fn
    g.a = Follower.new(from, 13, function() if g.a and g.b then fn(g.a.value, g.b.value) end end)
    g.b = Follower.new(to, 28, function() if g.a and g.b then fn(g.a.value, g.b.value) end end)
    fn(from, to)
    return g
end
function Glide:to(from, to, speed)
    speed = speed or 1
    local forward = from + to > self.a.value + self.b.value
    self.a:to(from, (forward and 13 or 28) * speed)
    self.b:to(to, (forward and 28 or 13) * speed)
end
function Glide:snap(from, to)
    self.a:snap(from)
    self.b:snap(to)
end

local function ensureAnimLoop()
    if Anim.conn then return end
    Anim.conn = RunService.RenderStepped:Connect(function(dt)
        local list = {}
        for a in pairs(Anim.active) do list[#list + 1] = a end
        for _, a in ipairs(list) do
            if Anim.active[a] then a:step(dt) end
        end
    end)
end

--------------------------------------------------------------------------------
-- base64 + assets embutidos (logo e icones PNG do projeto original, mascaras brancas)
--------------------------------------------------------------------------------
local ASSETS_B64 = {
    logo = "iVBORw0KGgoAAAANSUhEUgAAAB4AAAAeCAYAAAA7MK6iAAACPklEQVR4nMWUsW7TYBhFv3+EBSO6UsqAxIBEYGUgSyeGBPEABFaQ0j4B8RPghZmwIiHSgQUGYMiERNKNbG67FmEWOoZz29hyYjtJWzs90ulNReJjO6bOlmQ8HteYp6j1sIZiiBEO8Z1zTruQuWFiHtPGLfRwGSIMOAGfLcRhLkSbzGvcsLMRmtk2J9BjMzjMQFTBLSyDDnGfncLhFETfMi0rly7xZ2yCwwSiAdPGKvCdcx2bkISJNpmPWCWPiffYkzBRjxnghlVLSPgmaw4V7pjZK1wFvuOWx+E/jK56FUSErzqidTP7iqvklsIBL9pYNXuoVpcrjhT+ZmYPsSr+YkCsYykUHrA1rILv2CIa2gwKj9kq2CYYsBlIrik85PVdLItd1FXquAl0LjP3cBPXHT+O4R/qZtaceANPyx52CHZtBo79gGngGooDx48MvLHGtMysbovvxi4G2CMasQkcR6HneBvTjHLDafiwx9QmeigiHGJILLQc+JxuaQN1i2f5ou/4Ci/u4IiDHLLnguMVXWWa5E/mG+YS/sI+DjiJf+zScAxd2SY2cB5HHPtFHNabZYyiA/yJuhP6PRc+u87o4ZGKL+IDx/sUh/UBH69hHvt4gPFXodup92rlMvzG90R/sObwGOL3mZdYNkf4meAOm5CEBfEGI8uijztED9kppsKC+CPmCZ6HESqohzWXTDiGE9BDo+/vOuq/hn7Xk1+EvkM9jH2CeibmUhguYnJCehjT7BMrfPLzOHW4LC4s/B9TqcpPNTEyUgAAAABJRU5ErkJggg==",
    configs = "iVBORw0KGgoAAAANSUhEUgAAABIAAAASCAYAAABWzo5XAAAAdElEQVR4nO3MwQ1AQABE0ZmOqMDqiArUoAQd6MCqgFJ0sIaERLAIhz34yWRuj/iogCHnXKEz2NaTzPWXzZCQSNdpR5XCMr23BTIAGu0si32DVpGs9bchX7Gw/gsoJWl/yFvKcKEpYRZAoj2pJWmgVuht4UEjPjg+EwQGavoAAAAASUVORK5CYII=",
    save = "iVBORw0KGgoAAAANSUhEUgAAABAAAAAQCAYAAAAf8/9hAAAAxklEQVR4nKWRiw2DMBBD7U26CiN0AsIkzU1SukG7SUfoCGyQOmmC+JWPeJJ1Er48ECFO0gtCCLXGBeu8SL41e6jEww7AXdmiUyoOJEXgAdyUiClLlL5TKmYJlZFARXo2RTtBo9ApFSVJy+o8jgkiRtKnZXUeWSA8lvEYY/wj2Itxh+ChRGplinFD0JBsIdQ7zK/ZuCZQmbqCdoLGEOOaQFy18NSMvcPRL8i0+OEwxzgQOMzfsEVD/aMkiGTJBfv4xMMQVE7xBQLvYxHAT0N/AAAAAElFTkSuQmCC",
    load = "iVBORw0KGgoAAAANSUhEUgAAABAAAAAQCAYAAAAf8/9hAAAA3ElEQVR4nMWO7Q2CMBRF35tARnADcQIZgRFwA5kEN5ARGAEmUDdwBJignpa0gVj8CD88yc0tr30nqKzkrcAYU1GiqiUV5ZPAUFaw+G7xwsL+HwTs5JRdajgHAccwpwIxQU9tyJFciMWfBwQJHVAyA0FKtTJKpgwkQ3CjAy8CS0QSXbY4AQuFiOx4UNIOZinVyshsmbuKujOrvaAVkQMD9+1hvhVg/JAJzA3VqWrmFvhuJSJYgvdxAdkzDL8ag7cpdSWdTgQnqiK/UCI4e0FCFSKSk29oSI2gd4I1PAHdmGgRjpmhgwAAAABJRU5ErkJggg==",
    copy = "iVBORw0KGgoAAAANSUhEUgAAABAAAAAQCAYAAAAf8/9hAAAAz0lEQVR4nK2MMQ6CQBRE55/AxAuIsbS25xa2cg3PYG+pLaUtFYklrS0RCltiaYcPEhLANUbXlwyzZHeeyZP/Ceq6XlBrMiVjMjOL6Rf6gi3lGnfESDJ6QF+wozoe5EIq0pEjyOkBLkEz3vP4Rn/EJTgzPvEfSjqQQEMKSZGZpQIjLQw6QcJlwv+VcyA3BW/mtIy0MBgLas5v4U27bT8NvPcWRNSS/CZoYLOiKu5yzt8L+rC/UxPiojSzQGDECYJQ0lHSjPQpyQZBKjDihbfgCS5lXBG7HvckAAAAAElFTkSuQmCC",
    paste = "iVBORw0KGgoAAAANSUhEUgAAABAAAAAQCAYAAAAf8/9hAAAAnklEQVR4nO2NUQ3CQBBEZx1UQi0gASc4AAcUB+AAJ0jAAhLq4HhT6IZLQ0noBz+8ZDOTNvMutJC3glLKlmg400fEiZxQCRh50OoxvHCvrDhzQ9aTA8ElCK6EX1vTd/SGM/525Jv/iz7KJoJCmLN4STWtpI0AQRADWQz7UTAL+9xlMez/AiA+wj53WQz73ws6SXtujkNEdHpSCb5hseAOG0REEdb3dT0AAAAASUVORK5CYII=",
    footprints = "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",
    volleyball = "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",
    user = "iVBORw0KGgoAAAANSUhEUgAAAEgAAABICAYAAABV7bNHAAAABmJLR0QA/wD/AP+gvaeTAAADS0lEQVR4nO2ay04UQRSGT0NCJLCBjUZdg67FhRduPoDGcHkBL0+g6NIYoyZGEl/BjcDOJeJCiNGF+gDgios6sGBDXDqfC2sMt6rqmT7VRZP6ktkcMn+fc5juqjr9iyQSiUQiUVWyWBcG2kXkiojcEJEBETkpImfNn9dFZEtEvojIWxH5lGXZn1i5lgrQCTwEtsjPJvAA6Iydf1CASWCjicbsZw0Yi12HOkAGPALqBZrToA48B9pi16UC0AbMKjRmPzPHoknAswDNafAkdn2FACZy3FbzwC2gH+gynz7gNvDO8916ZZ9JZrVadxS3DAzm0BkCVhw6q8CJcqpSxCzlNj4APU1o9QCLDr2psNUoA7Q79jnLzTRnl2av45dUMxvPagAMO/7bIwV0hxy6V3WrCAjw0lLEvIL2gkX7hU72ewm1jxiwxGcVtOcs8QsK2gcI1aBTlvhHBe0lS/y0gnY5ADuW26BbQbvbor2jk/1eqrhVt+VcL/NiRflpiZ9R0LbdSr8UtA8QqkG2ZL075xwMW+I/FLQPEKpBXy3xSQXtCUv8m4J2OQCDjg3dtQK6Iw7dy7pVBMQcNTYthawUOGp8t2jWKjcbMjNkG4tNHlZ7gSWH3v2w1QQgx7hjJc+5DBh1/HKo7LhD/hU3nmNgtgDcAc6ZYVk3cB64C7z3fLcO3IxdZyGAp54ii/A4dn2FMUP7mQDNeVO5B7ON9NonJ8CYefnXKquVf+b4MKvblNm75KUG3IuxWsU2L1wSkesictHMkBrmhQ0Rqe0yL3zOsizIaT2RSCQSieNLkGV+l/+wsYQ3/IddSpf4bbYCm5XyMbboP9TiaPsYjf/QNf8pi3VgPHY//qN8ENXkVfQDbUD/oRZxfYyB/YdaxPExmmeOj4b/sA/QWsHEjGb7j6yP0axWLkN4Lv+hYj7DHh/jWqmrm6b/UDGno+FjDOE/VMzN93IxvI/R4z8cDZ6AP7+4PsaQ/kMtNH2MrewRQvoPtVDzMbbSoJD+Qy3i+RhD+g+10PQxNj3uADhUKMuivSE5DK08j9/bSWVSgzykBnlIDfKQGuShlQZt54zFRiXPVhr0OmcsNnHyBDqAaWDbfKaBjuAXbpKq5JlIJBKJRDj+AsVCrvi60TdmAAAAAElFTkSuQmCC",
    eye = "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",
    settings = "iVBORw0KGgoAAAANSUhEUgAAAEgAAABICAYAAABV7bNHAAAABmJLR0QA/wD/AP+gvaeTAAAHdUlEQVR4nO2cW4ydVRXH/6sXA8xMMNQRynSCFYihRi0vLTSCotgLUMrNaNQWUJ4IqC+WvqFYjQGjcnkQBB4IoghIUlpAMH3CtpRASqUFC6XQlpuXxGkHaB1nfjy4JpxMv7W/6zmnqfNPJjn59l5r/fc6+3x77bXXHmkSk5hEG2HdNA5MkbRE0lJJ8ySd4E1vS3pa0iOSHjezsW7y7AqAJcA28vECsKjbfDsGwIDVwFgB54xjDLih29w7AuAnJRwzET/uNv+2wn9WdXFBt8fRFgDTgV0NOOhVYFqneE/plCFJF0r6RNC2S9JySQP+t0LSa0Hf2ZKOvFkE3B/MiJeBj2X07wd2BjK/684o2gh3RBYuTshcGsjs6Cz7NgP4KDCaMdD/Aj0JuR7vMxGjwLGd4N6pd9Clga3tZvZuJORt2zOapkgKZ16TqLQaAB+XtEDSTEm9knZL2mZmL2T0/ZSknwWqNhUw94ykz2Q8vxHYYGaH/NyAz0qaI2lQ0n7fumw0s3cKDbAqgKXA+uC9ALADuAE4B/iifx5K9D+3gM1FCfkh4Edu60tub0ei//q2xFHADOChhOEqKDJ7xu1vbtj2Q8CMppxzAvDXhgkeAOaX4HCmyzSJrcDxdZ0zDdjQMDGAyytw+XYbeGyoFZUD1zVMaD/wzRp8lruOJrEqZTNMmAHHSHpd0iFRrmOPpHWS3pd0hv9F+kYlrZW0ysxeKuWVQ3md5qviBYkwBUkbJG2WdLSk831Fy8I/JZ1kZu9lNaYctFzSPUHzryStNLORlv6zPDaZ707tk7TD45gHzWxXauBlAcyWdJmkT0s61Zfzf0naKOlhM3ujpe90STdK+n6gbrmZ3VuWwN3BlPxT3cF1C8DjwZjuimRSkfSc4Pkt9al2DbcFz6OxJiPpaK/zSjlOMYBBScv8HTFb0ixv2uPpjrWS1pjZnoZM7gyel9/XAZuC6biwLktgALgdGCmwyowCfwCiXFIZuwsDGxurKLsvUHZ/TZLLKi7V+4ALa9p+MND92yrKrkyQXVmR4HeDtEdRjALXVrSdiumuqKJwRs43/Us/+Cuq77wgt1PFSYVnEjDFuUbYBxxX2kGufHUO2TsK6hloOALeB5xY0PadObqqn7d5Rm9rjoFLapI8ANwMzHd7Pf75lpwNau6XA1yWw32L7xiqAzgZeD1h5B3gqIT8YOKntRf4XEJ2rvfJwohH75HsUc4twmvAJ2s5p8XYicCzCWNfS8heE8gcSDmnRX4ucDDQcXVC7usJvs8CM+v4JMtgH/B8YHBNQu7RQObmErZvDXSsTcisDWS2AL1VfFCE6FcCo1GEKuBvgcy8EnbPCHSEmQE/gc3Cl8uMuVR9kO+K35c0dULTiKSjzWw0Q2a/J/Ynos/Mhgva7fXd+kQMm1lfRv+pznP6hKZR5zkyUSZC2WOfJguuyuiKeLa9sKqsg87JmD2StCdr9jjeDJ6HO+gSfTN1O5e9GU1TfQyFUSYS7pN0U9C8LSEavZ++UdS2pG+V1J3idJOPpTn4Mv9c8NKjxjI/t4Dt09uwzD9XNBLPBXAKsDth7O2agWLoJHdOKlAcSMjmBYq7gZPrOqe3wJnYRQX0/CYhf9DjnDPdXq9/vi0xcwBuL2D3khzuz6eKJ4o46Kc5Bn5dUM+AbzCbwlDRSBi4I0fX6qrO6QeGE4p/ARReqr0+sal0x9ISdvPSHcOV0h3AVQmlPyit8H86r+1iwmxlQu+VVRT+PlBWq/zNK0RSFR8RhsrMnMB2VAZYfkzAM4GyUnuZQHe/54CKJu3vaWL3DZwb2ChcadKq7KVA2al1ibbYmAVcDawDtnvWcb9/Xudt4VJewd5pwZiyqthylT0dKFvSFOFOw3/eWQiPfVJbjReD59+rT7Xz8BX3mqA5nEGpk9X1krLqeBYB48UL/2khMOjFmvMl9Uvq8VPYbZIeMLPUvqk0PF361ZbihWGv1Ngk6Y+tp7HARyT9XFJ06Lk+spOq7ujx8peoVG2vpMckveelL/MS+sa8VOY6M4tmZiGUKH/Z7M7qkbS45Vh7IpLlL3lkVuWsMGUxDKwoTeRDPitygtcqSBZQ5RGaBvylYUIA36nAJRW4VsVTtS/GAMcXOBsri4PAghIcFuRsXKtgi9d71wdwXOLgvyo2l7AfBa1V8UDl4+YcoucDf05cp3zRC7vPBs4Crgf+nSCaW0oDLE7IDwE/dHtfcNtRgDsGPAmcV2bMlZLwQL+vXDN9ldjrVxEOiSc88n5KUtZ0vsvMrsqxdbekrM3k3yV93sxezpCZ48v/LEnvSnpL0iYz+0fZsXYEwOXBt7q1gGyUsKu8Gh52AI5NXIcKTzk9u3jkX4cysyFJr2Y0TZWUuhO/ODhm2uk6jxwk8ks7s5ZbDy+iS8D3dWcUbQRwcTBYvBTlCk9/DHr5X+okZVm3x9M4/Fp4VFBQBq908lp4R5ET0xRF7TLkwxp+K7Aqru82/47AI94ypxuj/zfOGYcn0Itsgrc0cVBQFYfDP1ha2PIPlsYLCt7w285rJD1hZnST5yQmMYm24QOy9+87YEPC4QAAAABJRU5ErkJggg==",
    target = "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",
}

local B64CHARS = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local B64REV = {}
for i = 1, 64 do B64REV[B64CHARS:sub(i, i)] = i - 1 end

local function b64decode(data)
    local out, acc, bits = {}, 0, 0
    for i = 1, #data do
        local v = B64REV[data:sub(i, i)]
        if v then
            acc = acc * 64 + v
            bits = bits + 6
            if bits >= 8 then
                bits = bits - 8
                local div = 2 ^ bits
                out[#out + 1] = string.char(math.floor(acc / div) % 256)
                acc = acc % div
            end
        end
    end
    return table.concat(out)
end

-- escreve os PNGs na pasta do executor e pega o asset (se o executor nao suportar, usa fallback)
local function loadAssets()
    local assets = {}
    if not (writefile and getcustomasset) then return assets end
    pcall(function()
        if makefolder and not (isfolder and isfolder("Sirocco")) then makefolder("Sirocco") end
    end)
    for name, data in pairs(ASSETS_B64) do
        local ok, id = pcall(function()
            local path = "Sirocco/" .. name .. ".png"
            writefile(path, b64decode(data))
            return getcustomasset(path)
        end)
        if ok and id then assets[name] = id end
    end
    return assets
end

--------------------------------------------------------------------------------
-- nomes de teclas (widgets.cpp key_name)
--------------------------------------------------------------------------------
local KEY_LABELS = {
    LeftShift = "Shift", RightShift = "Right Shift", LeftControl = "Ctrl", RightControl = "Right Ctrl",
    LeftAlt = "Alt", RightAlt = "Right Alt", CapsLock = "Caps Lock", Return = "Enter", Space = "Space",
    PageUp = "Page Up", PageDown = "Page Down", Zero = "0", One = "1", Two = "2", Three = "3", Four = "4",
    Five = "5", Six = "6", Seven = "7", Eight = "8", Nine = "9",
}
local MOUSE_LABELS = { MouseButton2 = "Mouse 2", MouseButton3 = "Mouse 3" }

local function keyName(key)
    if key == nil then return "None" end
    if typeof(key) == "EnumItem" then
        if key.EnumType == Enum.UserInputType then return MOUSE_LABELS[key.Name] or key.Name end
        return KEY_LABELS[key.Name] or key.Name
    end
    return tostring(key)
end

-- serializacao de tecla (para configs)
local function keyToString(key)
    if key == nil then return nil end
    return (key.EnumType == Enum.UserInputType and "UIT:" or "KC:") .. key.Name
end
local function keyFromString(s)
    if type(s) ~= "string" then return nil end
    local kind, name = s:match("^(%a+):(.+)$")
    if kind == "UIT" then return Enum.UserInputType[name] end
    if kind == "KC" then return Enum.KeyCode[name] end
    return nil
end

local function inputMatches(key, input)
    if key == nil then return false end
    if key.EnumType == Enum.UserInputType then return input.UserInputType == key end
    return input.KeyCode == key
end

--------------------------------------------------------------------------------
-- pecas de desenho reutilizaveis
--------------------------------------------------------------------------------

-- segmento de reta entre dois pontos (coordenadas do pai) usando um Frame rotacionado
local function newLine(parent, color, thickness)
    local f = frame({
        AnchorPoint = Vector2.new(0.5, 0.5), BackgroundColor3 = color, BackgroundTransparency = 0,
        Size = px(0, thickness),
    }, parent)
    corner(f, thickness / 2)
    return f, thickness
end

local function setLine(f, thickness, ax, ay, bx, by)
    local dx, dy = bx - ax, by - ay
    f.Size = px(math.sqrt(dx * dx + dy * dy), thickness)
    f.Position = px((ax + bx) / 2, (ay + by) / 2)
    f.Rotation = math.deg(ATAN2(dy, dx))
end

-- circulo centrado em (0,0) do holder
local function circle(parent, color, diameter, transparency)
    local c = frame({
        AnchorPoint = Vector2.new(0.5, 0.5), Position = px(0, 0), Size = px(diameter, diameter),
        BackgroundColor3 = color, BackgroundTransparency = transparency or 0,
    }, parent)
    corner(c, "full")
    return c
end

-- caixa de marcar (draw::check_box). cx, cy = centro dentro do pai
local function newCheckBox(parent, cx, cy)
    local obj = {}
    obj.ring = frame({
        AnchorPoint = Vector2.new(0.5, 0.5), Position = px(cx, cy), Size = px(17.5, 17.5),
        BackgroundTransparency = 1,
    }, parent)
    corner(obj.ring, 5)
    obj.ringStroke = stroke(obj.ring, COL.white, TR.ring, 1.5)
    obj.fill = frame({
        AnchorPoint = Vector2.new(0.5, 0.5), Position = px(cx, cy), Size = px(5, 5),
        BackgroundColor3 = COL.white, BackgroundTransparency = 1,
    }, parent)
    corner(obj.fill, 5)
    obj.l1, obj.t1 = newLine(parent, COL.ink, 1.9)
    obj.l2, obj.t2 = newLine(parent, COL.ink, 1.9)
    obj.l1.BackgroundTransparency, obj.l2.BackgroundTransparency = 1, 1
    obj.cx, obj.cy = cx, cy

    function obj:set(pop, hover, alpha)
        alpha = alpha or 1
        local on = sat(pop)
        local ringAlpha = 0.30 + 0.35 * hover
        self.ringStroke.Transparency = 1 - ringAlpha * (1 - on) * alpha
        if on < 0.02 then
            self.fill.BackgroundTransparency = 1
            self.l1.BackgroundTransparency = 1
            self.l2.BackgroundTransparency = 1
            return
        end
        local size = 9 * (0.3 + 0.7 * pop) * 2
        self.fill.Size = px(size, size)
        self.fill.BackgroundTransparency = 1 - on * alpha
        local p0x, p0y = -3.8, 0.3
        local p1x, p1y = -1.1, 2.9
        local p2x, p2y = 3.9, -2.7
        local first, second = sat(on / 0.4), sat((on - 0.4) / 0.6)
        local ex, ey = lerp(p0x, p1x, first), lerp(p0y, p1y, first)
        self.l1.BackgroundTransparency = 1 - alpha
        setLine(self.l1, self.t1, self.cx + p0x, self.cy + p0y, self.cx + ex, self.cy + ey)
        if second > 0.02 then
            self.l2.BackgroundTransparency = 1 - alpha
            setLine(self.l2, self.t2, self.cx + p1x, self.cy + p1y, self.cx + lerp(p1x, p2x, second), self.cy + lerp(p1y, p2y, second))
        else
            self.l2.BackgroundTransparency = 1
        end
    end
    obj:set(0, 0, 1)
    return obj
end

-- seta de dropdown (draw::chevron). flip 0 = para baixo, 1 = para cima
local function newChevron(parent, cx, cy, color)
    local obj = { cx = cx, cy = cy }
    obj.a, obj.ta = newLine(parent, color, 1.4)
    obj.b, obj.tb = newLine(parent, color, 1.4)
    function obj:set(flip, c, transparency)
        local dy = 2 * (1 - 2 * flip)
        local x, y = self.cx, self.cy
        setLine(self.a, self.ta, x - 4, y - dy, x, y + dy)
        setLine(self.b, self.tb, x, y + dy, x + 4, y - dy)
        if c then self.a.BackgroundColor3, self.b.BackgroundColor3 = c, c end
        if transparency then self.a.BackgroundTransparency, self.b.BackgroundTransparency = transparency, transparency end
    end
    obj:set(0)
    return obj
end

-- interruptor (widgets.cpp draw_switch). Retorna objeto com :set(value, hover, held)
local function newSwitch(parent, x, y, getAccent)
    local obj = { value = false, hover = 0, held = false, on = 0 }
    obj.root = frame({ Position = px(x, y), Size = px(L.switchW, L.switchH), BackgroundColor3 = COL.white, BackgroundTransparency = 0.82 }, parent)
    corner(obj.root, "full")
    obj.knob = frame({ BackgroundColor3 = COL.white, BackgroundTransparency = 0, Position = px(2, 2), Size = px(L.switchH - 4, L.switchH - 4), ZIndex = 2 }, obj.root)
    corner(obj.knob, "full")
    obj.glide = Glide.new(0, L.switchH, function(from, to)
        obj.knob.Position = px(from + 2, 2)
        obj.knob.Size = px(math.max(to - from - 4, 2), L.switchH - 4)
    end)

    function obj:paint()
        local offAlpha = 0.18 + 0.06 * self.hover
        local a = lerp(offAlpha, 1, self.on)
        self.root.BackgroundColor3 = mixColor(COL.white, getAccent(), self.on)
        self.root.BackgroundTransparency = 1 - a
    end

    function obj:set(value, hover, held)
        self.hover = hover or self.hover
        if held ~= nil then self.held = held end
        local lean = self.held and 5 or 0
        local left = value and (L.switchW - L.switchH) or 0
        if value ~= self.value or held ~= nil then
            self.value = value
            self.glide:to(left - (value and lean or 0), left + L.switchH + (value and 0 or lean))
        end
        self:paint()
    end

    function obj:setOn(v) self.on = v; self:paint() end
    obj:set(false, 0, false)
    return obj
end

-- celula de "ink": pilula branca que desliza com o texto invertido por dentro (segment_pill)
-- items: lista de strings; cellW/cellH em px; retorna {frame, update(from,to)}
local function newInkPill(parent, items, cellW, cellH, textKind, radius)
    local pill = frame({
        BackgroundColor3 = COL.white, BackgroundTransparency = 0, ClipsDescendants = true,
        Size = px(cellW, cellH), ZIndex = 5,
    }, parent)
    corner(pill, radius or L.itemR)
    local inks = {}
    for i, name in ipairs(items) do
        inks[i] = textLabel(pill, {
            Text = name, Color = COL.ink, Kind = textKind or "body", XAlign = Enum.TextXAlignment.Center,
            Size = px(cellW, cellH), Position = px((i - 1) * cellW, 0), ZIndex = 6,
        })
    end
    local obj = { frame = pill, inks = inks }
    -- from/to em unidades de celula
    function obj:place(from, to, originX, originY, cellWidth)
        local x0 = from * cellWidth
        pill.Position = px(originX + x0, originY)
        pill.Size = px((to - from) * cellWidth, cellH)
        for i, ink in ipairs(inks) do
            ink.Position = px((i - 1) * cellWidth - x0, 0)
            ink.Size = px(cellWidth, cellH)
        end
    end
    return obj
end

--------------------------------------------------------------------------------
-- sombra em camadas (draw::shadow)
--------------------------------------------------------------------------------
local function newShadow(parent, w, h, radius, spread, offY, strength)
    local layers = 8
    local obj = { items = {}, x = 0, y = 0, w = w, h = h, offY = offY, spread = spread }
    for i = layers, 1, -1 do
        local t = i / layers
        local g = spread * t
        local f = frame({ BackgroundColor3 = COL.black, ZIndex = 0, Name = "Shadow" }, parent)
        corner(f, radius + g)
        obj.items[#obj.items + 1] = { f = f, g = g, a = (1 - t) * (1 - t) * 0.16 * strength * 2.25 }
    end
    function obj:place(x, y, ww, hh)
        self.x, self.y, self.w, self.h = x, y, ww, hh
        for _, it in ipairs(self.items) do
            it.f.Position = px(x - it.g, y - it.g + self.offY)
            it.f.Size = px(ww + 2 * it.g, hh + 2 * it.g)
        end
    end
    function obj:set(vis)
        for _, it in ipairs(self.items) do it.f.BackgroundTransparency = 1 - it.a * vis end
    end
    function obj:destroy() for _, it in ipairs(self.items) do it.f:Destroy() end self.items = {} end
    obj:place(0, 0, w, h)
    obj:set(1)
    return obj
end

local function hexOf(c) return "#" .. string.upper(c:ToHex()) end

-- nomes de icone de outras bibliotecas (Lucide etc.) apontando para os icones embutidos
local ICON_ALIAS = {
    swords = "target", sword = "target", crosshair = "target", aim = "target", aimbot = "target",
    skull = "user", player = "user", players = "user", character = "user", smile = "user", face = "user",
    wind = "volleyball", ball = "volleyball", cog = "settings", gear = "settings", folder = "configs", view = "eye",
}

--------------------------------------------------------------------------------
-- janela
--------------------------------------------------------------------------------
function Sirocco.new(opts)
    opts = opts or {}
    pcall(function()
        local env = getgenv and getgenv() or _G
        if env.__SiroccoUI then env.__SiroccoUI:Unload() end
    end)

    local self = setmetatable({}, Sirocco)
    self.name = opts.name or "sirocco"
    self.accentFrom = opts.accentFrom or 4
    self.accent = opts.accent or COL.accent
    self.opacity = opts.opacity or 72
    self.blur = opts.blur or 4
    self.menuKey = opts.menuKey or Enum.KeyCode.Insert
    self.open = true
    self.tabs = {}
    self.flags = {}
    self.conns = {}
    self.accentUsers = {}
    self.popup = nil
    self.listening = nil -- keybind esperando tecla
    self.keybinds = {}
    self.dragFn = nil
    self.current = nil
    self.previous = nil
    self.assets = loadAssets()
    ensureAnimLoop()

    -- ScreenGui ---------------------------------------------------------------
    local gui = new("ScreenGui", {
        Name = "Sirocco", ResetOnSpawn = false, IgnoreGuiInset = true,
        ZIndexBehavior = Enum.ZIndexBehavior.Sibling, DisplayOrder = 9999,
    })
    pcall(function() if syn and syn.protect_gui then syn.protect_gui(gui) end end)
    local okParent = pcall(function() gui.Parent = (gethui and gethui()) or game:GetService("CoreGui") end)
    if not okParent or not gui.Parent then gui.Parent = Players.LocalPlayer:WaitForChild("PlayerGui") end
    self.gui = gui

    local main = frame({
        Name = "Main", AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
        Size = px(L.menuW, L.menuH), Visible = true,
    }, gui)
    self.main = main
    self.mainScale = new("UIScale", { Scale = 0.9 }, main)
    self.shadow = newShadow(main, L.menuW, L.menuH, L.radius, 30, 14, 0.48)

    local body = new("CanvasGroup", {
        Name = "Body", Size = UDim2.fromScale(1, 1), BackgroundColor3 = COL.panel,
        BackgroundTransparency = 1 - self.opacity / 100, BorderSizePixel = 0, GroupTransparency = 1, ZIndex = 2,
    }, main)
    corner(body, L.radius)
    self.body = body

    local edge = frame({ Name = "Edge", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, ZIndex = 3 }, main)
    corner(edge, L.radius)
    self.edgeStroke = stroke(edge, COL.white, 1, 1)

    self.popupLayer = frame({ Name = "Popups", Size = UDim2.fromScale(1, 1), ZIndex = 50 }, gui)
    self.popupLayer.Active = false

    -- animacao de abrir / fechar (gui.cpp render) --------------------------------
    self.openT = Follower.new(0, 11, function(v)
        local a = easeOutCubic(v)
        body.GroupTransparency = 1 - a
        self.shadow:set(a)
        self.edgeStroke.Transparency = 1 - (1 - TR.edge) * a
        main.Visible = v > 0.002 or self.open
    end)
    self.dpi = 1
    pcall(function() -- telas pequenas (celular): encolhe o menu para caber
        local vp = workspace.CurrentCamera.ViewportSize
        local fit = math.min(1, (vp.X - 16) / L.menuW, (vp.Y - 16) / L.menuH)
        if fit < 1 then self.dpi = clamp(fit, 0.5, 1) end
    end)
    self.openScale = Spring.new(0, 260, 21, function(v)
        self.openScaleValue = v
        self.mainScale.Scale = (0.9 + 0.1 * v) * self.dpi
    end)
    self.glass = Follower.new(self.opacity / 100, 16, function(v)
        body.BackgroundTransparency = 1 - v
    end)

    -- cor de destaque que anima ate o alvo ---------------------------------------
    self._accFrom, self._accTo = self.accent, self.accent
    self._accT = Follower.new(1, 14, function(t)
        self.accent = self._accFrom:Lerp(self._accTo, t)
        for _, fn in ipairs(self.accentUsers) do fn(self.accent) end
    end)

    self:_buildHeader()
    self:_buildRail()
    self:_buildInput()
    self:_buildBlur()
    if opts.mobileButton ~= false and UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
        self:_buildMobileButton()
    end

    -- paginas fixas: settings ------------------------------------------------------
    self.settingsTab = Tab._new(self, opts.interfaceName or "Interface", nil, true)
    self:_buildSettings()

    pcall(function() (getgenv and getgenv() or _G).__SiroccoUI = self end)
    self:SetOpen(true)
    return self
end

function Sirocco:_accentUser(fn)
    self.accentUsers[#self.accentUsers + 1] = fn
    fn(self.accent)
end

function Sirocco:SetAccent(color)
    self._accFrom = self.accent
    self._accTo = color
    self._accT.value = 0
    self._accT.target = 1
    Anim.active[self._accT] = true
end

-- escala da interface (equivale ao "DPI Scale" do Obsidian)
function Sirocco:SetScale(scale)
    self.dpi = clamp(scale, 0.5, 2)
    self.mainScale.Scale = (0.9 + 0.1 * (self.openScaleValue or 1)) * self.dpi
end

function Sirocco:SetOpacity(percent)
    self.opacity = percent
    self.glass:to(percent / 100)
end

-- (blur de fundo removido a pedido do usuario; a funcao fica vazia para nao quebrar quem ainda chama self:_buildBlur())
function Sirocco:_buildBlur() end

function Sirocco:SetBlur(v)
    self.blur = v
end

--------------------------------------------------------------------------------
-- header
--------------------------------------------------------------------------------
function Sirocco:_wordmarkText()
    local n, k = self.name, self.accentFrom
    return string.format('%s<font color="%s">%s</font>', n:sub(1, k), hexOf(self.accent), n:sub(k + 1))
end

function Sirocco:_buildHeader()
    local body = self.body
    local header = frame({ Name = "Header", Size = px(L.menuW, L.headerH), ZIndex = 2 }, body)
    self.header = header

    -- arrastar a janela pelo header
    header.Active = true
    header.InputBegan:Connect(function(input)
        if pressInput(input) then
            local start, origin = input.Position, self.main.Position
            self:_beginDrag(function(pos)
                self.main.Position = UDim2.new(origin.X.Scale, origin.X.Offset + (pos.X - start.X), origin.Y.Scale, origin.Y.Offset + (pos.Y - start.Y))
            end)
        end
    end)

    -- logo (png original, tingido com o accent) com "pop" no abrir
    local logoHolder = frame({ Name = "Logo", AnchorPoint = Vector2.new(0.5, 0.5),
        Position = px(L.headerPad + L.logo / 2, L.headerH / 2), Size = px(L.logo, L.logo) }, header)
    self.logoScale = new("UIScale", { Scale = 0 }, logoHolder)
    local logoVisual
    if self.assets.logo then
        logoVisual = new("ImageLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Image = self.assets.logo, ImageColor3 = self.accent }, logoHolder)
        self:_accentUser(function(c) logoVisual.ImageColor3 = c end)
    else
        logoVisual = frame({ Size = UDim2.fromScale(1, 1), BackgroundTransparency = 0, BackgroundColor3 = self.accent }, logoHolder)
        corner(logoVisual, "full")
        self:_accentUser(function(c) logoVisual.BackgroundColor3 = c end)
    end
    self.logoSpring = Spring.new(0, 240, 15, function(v) self.logoScale.Scale = math.max(v, 0.001) end)

    -- wordmark + nome da aba (com slide) + aviso
    local wordsX = L.headerPad + L.logo + 14
    local words = frame({ Name = "Words", Position = px(wordsX, (L.headerH - 40) / 2), Size = px(280, 40), ClipsDescendants = true }, header)
    self.wordmark = textLabel(words, { Text = self:_wordmarkText(), RichText = true, Kind = "wordmark", Size = px(280, 22), Position = px(0, 0), Name = "Wordmark" })
    self:_accentUser(function() self.wordmark.Text = self:_wordmarkText() end)
    self.tabLabelA = textLabel(words, { Text = "", Color = COL.muted, Size = px(280, 18), Position = px(0, 22), Name = "TabNameA" })
    self.tabLabelB = textLabel(words, { Text = "", Color = COL.muted, Size = px(280, 18), Position = px(0, 22), Name = "TabNameB" })
    self.tabLabelB.TextTransparency = 1
    self._nameCurrent, self._nameOld = self.tabLabelA, self.tabLabelB
    self.tabSwitch = Follower.new(1, 12, function(t)
        self._nameCurrent.Position = px(0, 22 + 16 * (1 - t))
        self._nameCurrent.TextTransparency = 1 - t
        self._nameOld.Position = px(0, 22 - 16 * t)
        self._nameOld.TextTransparency = t
    end)

    local nameW = measure(self.name, "wordmark")
    local closeX = L.menuW - L.margin - L.headerBtn
    local gearX = closeX - L.headerBtn - 6
    local searchW = 190
    local searchX = gearX - 6 - searchW

    self.notice = textLabel(header, {
        Text = "", Kind = "strong", XAlign = Enum.TextXAlignment.Right,
        Position = px(wordsX + nameW + 20, 0), Size = px(math.max(searchX - 12 - (wordsX + nameW + 20), 40), L.headerH), Name = "Notice",
    })
    self.notice.TextTransparency = 1
    self._noticeAt = -10
    self.noticeT = Follower.new(0, 12, function(t)
        self.notice.TextTransparency = 1 - t
        self.notice.Position = px(wordsX + nameW + 20 + (1 - t) * 10, 0)
    end)

    self:_buildSearch(header, searchX, searchW)
    self:_buildHeaderButtons(header, gearX, closeX)
end

function Sirocco:Notify(text)
    self.notice.Text = text
    self.noticeT:to(1)
    local stamp = os.clock()
    self._noticeAt = stamp
    task.delay(2.6, function()
        if self._noticeAt == stamp then self.noticeT:to(0) end
    end)
end

-- aviso empilhado no canto inferior direito (aceita texto longo, quebra a linha)
function Sirocco:Toast(text, duration)
    duration = tonumber(duration) or 4
    if not self.toastHolder then
        self.toastOrder = 0
        local holder = frame({
            Name = "Toasts", AnchorPoint = Vector2.new(1, 1), Position = UDim2.new(1, -16, 1, -16),
            Size = px(300, 0), AutomaticSize = Enum.AutomaticSize.Y, ZIndex = 80,
        }, self.gui)
        new("UIListLayout", {
            Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder,
            HorizontalAlignment = Enum.HorizontalAlignment.Right,
        }, holder)
        self.toastHolder = holder
    end
    self.toastOrder = self.toastOrder + 1
    local box = new("CanvasGroup", {
        Name = "Toast", BackgroundColor3 = mixColor(COL.panel, COL.white, 0.04), BackgroundTransparency = 0.04,
        BorderSizePixel = 0, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
        LayoutOrder = self.toastOrder, GroupTransparency = 1,
    }, self.toastHolder)
    corner(box, L.cardR)
    stroke(box, COL.white, TR.edge, 1)
    padding(box, 10, 14, 10, 14)
    local label = textLabel(box, { Text = tostring(text), Truncate = false, Size = UDim2.new(1, 0, 0, 0) })
    label.TextWrapped = true
    label.AutomaticSize = Enum.AutomaticSize.Y
    label.TextYAlignment = Enum.TextYAlignment.Top
    TweenService:Create(box, TweenInfo.new(0.2, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { GroupTransparency = 0 }):Play()
    task.delay(duration, function()
        if not box.Parent then return end
        local t = TweenService:Create(box, TweenInfo.new(0.25), { GroupTransparency = 1 })
        t:Play()
        t.Completed:Once(function() box:Destroy() end)
    end)
end

-- botao flutuante para abrir/fechar o menu em celular (sem teclado)
function Sirocco:_buildMobileButton()
    local btn = new("TextButton", {
        Name = "MobileToggle", Text = "", AutoButtonColor = false, BorderSizePixel = 0,
        BackgroundColor3 = COL.panel, BackgroundTransparency = 0.12, Position = px(12, 64), Size = px(44, 44), ZIndex = 90,
    }, self.gui)
    corner(btn, L.cardR)
    stroke(btn, COL.white, TR.edge, 1)
    if self.assets.logo then
        local img = new("ImageLabel", { BackgroundTransparency = 1, Image = self.assets.logo, ImageColor3 = self.accent, Size = px(24, 24), Position = px(10, 10), ZIndex = 91 }, btn)
        self:_accentUser(function(c) img.ImageColor3 = c end)
    else
        textLabel(btn, { Text = (self.name or "s"):sub(1, 1):upper(), Kind = "title", XAlign = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), ZIndex = 91 })
    end
    btn.InputBegan:Connect(function(input)
        if not pressInput(input) then return end
        local start, origin, moved = input.Position, btn.Position, false
        self:_beginDrag(function(pos)
            local dx, dy = pos.X - start.X, pos.Y - start.Y
            if moved or math.sqrt(dx * dx + dy * dy) > 8 then
                moved = true
                btn.Position = UDim2.new(origin.X.Scale, origin.X.Offset + dx, origin.Y.Scale, origin.Y.Offset + dy)
            end
        end, function()
            if not moved then self:SetOpen(not self.open) end
        end)
    end)
    self.mobileButton = btn
end

function Sirocco:_setTabName(name, animate)
    if self._nameCurrent.Text == name then return end
    if animate == false then
        self._nameCurrent.Text = name
        return
    end
    self._nameCurrent, self._nameOld = self._nameOld, self._nameCurrent
    self._nameCurrent.Text = name
    self.tabSwitch:snap(0)
    self.tabSwitch:to(1)
end

function Sirocco:_buildSearch(header, x, w)
    local box = frame({ Name = "Search", Position = px(x, (L.headerH - 34) / 2), Size = px(w, 34), BackgroundColor3 = COL.white, BackgroundTransparency = TR.fill }, header)
    corner(box, L.fieldR)
    -- lupa feita de formas
    local lens = frame({ Position = px(13, 10), Size = px(10, 10), BackgroundTransparency = 1 }, box)
    corner(lens, "full")
    local lensStroke = stroke(lens, COL.muted, 0, 1.4)
    local handle = newLine(box, COL.muted, 1.4)
    setLine(handle, 1.4, 22.5, 20.5, 26, 24)

    local input = new("TextBox", {
        Name = "Input", BackgroundTransparency = 1, BorderSizePixel = 0, Position = px(34, 0), Size = px(w - 34 - 56, 34),
        Text = "", PlaceholderText = "Search features", PlaceholderColor3 = COL.muted, TextColor3 = COL.text,
        TextXAlignment = Enum.TextXAlignment.Left, ClearTextOnFocus = false, ClipsDescendants = true,
    }, box)
    setFont(input, "body")
    local chip = frame({ Position = px(w - 52, 8), Size = px(44, 18), BackgroundColor3 = COL.white, BackgroundTransparency = TR.fill }, box)
    corner(chip, 5)
    textLabel(chip, { Text = "Ctrl F", Color = COL.muted, Size = UDim2.fromScale(1, 1), XAlign = Enum.TextXAlignment.Center, TextSize = 11, Name = "Hint" })

    local hover = Follower.new(0, 16, function(v)
        box.BackgroundTransparency = lerp(TR.fill, TR.fillHot, v)
        lensStroke.Color = mixColor(COL.muted, COL.text, v)
    end)
    input.Focused:Connect(function() hover:to(1) end)
    input.FocusLost:Connect(function() hover:to(0) end)
    box.MouseEnter:Connect(function() if not input:IsFocused() then hover:to(0.6) end end)
    box.MouseLeave:Connect(function() if not input:IsFocused() then hover:to(0) end end)
    input:GetPropertyChangedSignal("Text"):Connect(function()
        chip.Visible = input.Text == ""
        self:_applySearch(input.Text)
    end)
    self.searchBox = input
end

function Sirocco:_buildHeaderButtons(header, gearX, closeX)
    local function button(name, x, draw)
        local b = frame({ Name = name, Position = px(x, (L.headerH - L.headerBtn) / 2), Size = px(L.headerBtn, L.headerBtn), BackgroundColor3 = COL.white, BackgroundTransparency = 1 }, header)
        corner(b, L.fieldR)
        local hit = hitbox(b, { Name = name .. "Hit", ZIndex = 5 })
        local obj = { frame = b, hit = hit, hover = nil, active = 0 }
        obj.hoverF = Follower.new(0, 16, function(v)
            b.BackgroundTransparency = 1 - (1 - TR.fill) * v
            draw(v, obj.active)
        end)
        hit.MouseEnter:Connect(function() obj.hoverF:to(1) end)
        hit.MouseLeave:Connect(function() obj.hoverF:to(0) end)
        obj.activeF = Follower.new(0, 14, function(v)
            obj.active = v
            draw(obj.hoverF.value, v)
        end)
        return obj
    end

    -- engrenagem (dois sliders) -> abre Settings
    local cx, cy = L.headerBtn / 2, L.headerBtn / 2
    local lines, knobs = {}, {}
    local gear
    local function drawGear(t, on)
        local ink = mixColor(mixColor(COL.muted, COL.text, t), self.accent, on)
        for i, row in ipairs({ -1, 1 }) do
            local y = cy + 3.5 * row
            local kx = cx - row * 3 * (1 - 2 * t)
            lines[i].BackgroundColor3 = ink
            setLine(lines[i], 1.6, cx - 7.5, y, cx + 7.5, y)
            knobs[i].BackgroundColor3 = ink
            knobs[i].Position = px(kx, y)
        end
    end
    gear = button("Gear", gearX, function(t, on) if lines[2] then drawGear(t, on) end end)
    for i = 1, 2 do
        lines[i] = newLine(gear.frame, COL.muted, 1.6)
        knobs[i] = circle(gear.frame, COL.muted, 5.6)
    end
    drawGear(0, 0)
    gear.hit.MouseButton1Click:Connect(function() self:SelectTab(self.settingsTab) end)
    self.gearButton = gear
    self:_accentUser(function() drawGear(gear.hoverF.value, gear.active) end)

    -- fechar (X que gira)
    local xl = {}
    local close
    local function drawClose(t)
        local ink = mixColor(COL.muted, COL.text, t)
        for i = 0, 1 do
            local angle = math.pi * (0.25 + 0.5 * i + 0.5 * t)
            local ax, ay = math.cos(angle) * 6.5, math.sin(angle) * 6.5
            xl[i + 1].BackgroundColor3 = ink
            setLine(xl[i + 1], 1.7, cx - ax, cy - ay, cx + ax, cy + ay)
        end
    end
    close = button("Close", closeX, function(t) if xl[2] then drawClose(t) end end)
    xl[1] = newLine(close.frame, COL.muted, 1.7)
    xl[2] = newLine(close.frame, COL.muted, 1.7)
    drawClose(0)
    close.hit.MouseButton1Click:Connect(function() self:SetOpen(false) end)
end

--------------------------------------------------------------------------------
-- trilho de abas (tab_rail.cpp)
--------------------------------------------------------------------------------
function Sirocco:_buildRail()
    local railH = L.menuH - L.headerH - L.margin
    local rail = frame({ Name = "Rail", Position = px(L.margin, L.headerH), Size = px(L.railW, railH), BackgroundColor3 = COL.black, BackgroundTransparency = TR.card, ZIndex = 2 }, self.body)
    corner(rail, L.cardR)
    self.rail = rail
    self.railInner = frame({ Name = "Inner", Position = px(L.railPad, L.railPad), Size = px(L.railW - L.railPad * 2, railH - L.railPad * 2), ZIndex = 2 }, rail)
    local innerW = L.railW - L.railPad * 2

    -- pilula accent (com icones em "ink" por dentro, recortados pela pilula)
    self.pill = frame({ Name = "Pill", BackgroundColor3 = self.accent, BackgroundTransparency = 1, ClipsDescendants = true, ZIndex = 5, Size = px(innerW, L.tile) }, self.railInner)
    corner(self.pill, L.itemR)
    self:_accentUser(function(c) self.pill.BackgroundColor3 = c end)
    self.pillOn = Spring.new(0, 420, 27, function(v) self:_placePill() end)
    self.pillGlide = Glide.new(0, L.tile, function() self:_placePill() end)
    self.railTiles = {}
    self.railIcons = {}
    self.railInk = {}
    self.railCount = 0
    self:_placePill()
end

function Sirocco:_placePill()
    if not (self.pill and self.pillGlide and self.pillOn) then return end
    local innerW = L.railW - L.railPad * 2
    local on = sat(self.pillOn.value)
    local thin = (1 - on) * innerW * 0.5
    local from, to = self.pillGlide.a.value, self.pillGlide.b.value
    self.pill.Position = px(thin, from)
    self.pill.Size = px(innerW - 2 * thin, math.max(to - from, 1))
    self.pill.BackgroundTransparency = 1 - on
    for i, ink in ipairs(self.railInk) do
        local tileY = (i - 1) * (L.tile + L.railGap)
        ink.Position = px(L.tile / 2 - thin - 9 + 0, tileY - from + L.tile / 2 - 9)
        ink.ImageTransparency = 1 - on
    end
end

function Sirocco:_addRailTile(tab)
    local i = self.railCount + 1
    self.railCount = i
    local y = (i - 1) * (L.tile + L.railGap)
    local innerW = L.railW - L.railPad * 2
    local tile = frame({ Name = tab.name, Position = px(0, y), Size = px(innerW, L.tile), BackgroundColor3 = COL.white, BackgroundTransparency = 1, ZIndex = 3 }, self.railInner)
    corner(tile, L.itemR)
    local asset = self.assets[ICON_ALIAS[tab.icon or ""] or tab.icon or ""]
    local icon, ink
    if asset then
        icon = new("ImageLabel", { BackgroundTransparency = 1, Image = asset, ImageColor3 = COL.muted, Size = px(18, 18), Position = px(L.tile / 2 - 9, L.tile / 2 - 9), ZIndex = 4 }, tile)
        ink = new("ImageLabel", { BackgroundTransparency = 1, Image = asset, ImageColor3 = COL.ink, Size = px(18, 18), ZIndex = 6, ImageTransparency = 1 }, self.pill)
    else
        icon = textLabel(tile, { Text = (tab.name or "?"):sub(1, 1), Color = COL.muted, XAlign = Enum.TextXAlignment.Center, Kind = "title", Size = UDim2.fromScale(1, 1), ZIndex = 4 })
        ink = new("ImageLabel", { BackgroundTransparency = 1, Size = px(18, 18), ZIndex = 6, ImageTransparency = 1 }, self.pill)
    end
    local hit = hitbox(tile, { ZIndex = 7 })
    local hoverF = Follower.new(0, 16, function(v)
        tile.BackgroundTransparency = 1 - (1 - TR.fill) * v
        if asset then icon.ImageColor3 = mixColor(COL.muted, COL.text, v) else icon.TextColor3 = mixColor(COL.muted, COL.text, v) end
    end)
    hit.MouseEnter:Connect(function() if self.current ~= tab then hoverF:to(1) end end)
    hit.MouseLeave:Connect(function() hoverF:to(0) end)
    hit.MouseButton1Click:Connect(function() self:SelectTab(tab) end)
    tab.tileHover = hoverF
    tab.railIndex = i
    self.railIcons[i] = icon
    self.railInk[i] = ink
    self.railTiles[i] = tile
    self:_placePill()
end

--------------------------------------------------------------------------------
-- tabs
--------------------------------------------------------------------------------
function Sirocco:Tab(name, icon)
    local tab = Tab._new(self, name, icon, false)
    self.tabs[#self.tabs + 1] = tab
    self:_addRailTile(tab)
    if not self.current then self:SelectTab(tab, true) end
    return tab
end

function Sirocco:SelectTab(tab, instant)
    if self.current == tab then return end
    local prev = self.current
    self:_closePopup()
    pcall(function() self.searchBox:ReleaseFocus() end)
    local forward = true
    if prev and not prev.isSettings and not tab.isSettings then forward = tab.railIndex > prev.railIndex end
    self.previous, self.current = prev, tab
    for _, t in ipairs(self.tabs) do t.page.Visible = (t == tab) end
    self.settingsTab.page.Visible = (tab == self.settingsTab)
    if not instant then
        self:_enterPage(forward and 36 or -36)
    end
    self:_setTabName(tab.name, not instant)

    -- pilula
    if tab.isSettings then
        self.pillOn:to(0)
    else
        local y = (tab.railIndex - 1) * (L.tile + L.railGap)
        self.pillOn:to(1)
        if instant or not prev then
            self.pillGlide:snap(y, y + L.tile)
        else
            self.pillGlide:to(y, y + L.tile)
        end
    end
    for _, t in ipairs(self.tabs) do if t.tileHover then t.tileHover:to(0) end end
    if self.gearButton then self.gearButton.activeF:to(tab.isSettings and 1 or 0) end
    if self.searchBox and self.searchBox.Text ~= "" then self:_applySearch(self.searchBox.Text) end
end

function Sirocco:_enterPage(fromY)
    self.pageFromY = fromY
    if not self.pageAnim then
        self.pageAnim = Follower.new(1, 9, function(t)
            local page = self.current and self.current.page
            if page then
                page.GroupTransparency = 1 - sat(t)
                page.Position = px(L.margin + L.railW + L.gap, L.headerH + (self.pageFromY or 0) * (1 - t))
            end
        end)
    end
    self.pageAnim:snap(0)
    self.pageAnim:to(1)
end

--------------------------------------------------------------------------------
-- busca (filtra linhas e cards da aba atual)
--------------------------------------------------------------------------------
function Sirocco:_applySearch(query)
    local q = (query or ""):lower()
    local tab = self.current
    if not tab then return end
    local anyVisible = false
    for _, card in ipairs(tab.cards) do
        local titleHit = q == "" or card.title:lower():find(q, 1, true) ~= nil
        local rowHit = false
        for _, row in ipairs(card.rowList) do
            local match = q == "" or titleHit or (row.label:lower():find(q, 1, true) ~= nil)
            row.frame.Visible = match
            if match and q ~= "" and not titleHit then rowHit = true end
        end
        card.frame.Visible = titleHit or rowHit
        if card.frame.Visible then anyVisible = true end
    end
    if tab.emptyLabel then tab.emptyLabel.Visible = (q ~= "" and not anyVisible) end
end

--------------------------------------------------------------------------------
-- abrir / fechar
--------------------------------------------------------------------------------
function Sirocco:SetOpen(open)
    self.open = open
    self:_closePopup()
    self.listening = nil
    pcall(function() self.searchBox:ReleaseFocus() end)
    self.openT:to(open and 1 or 0, open and 11 or 18)
    self.openScale:to(open and 1 or 0, 260, open and 21 or 34)
    if open then
        self.main.Visible = true
        self:_enterPage(26)
        self.logoSpring:snap(0)
        task.delay(0.1, function() if self.open then self.logoSpring:to(1) end end)
    end
    -- blur de fundo removido: o menu nao borra mais o jogo atras dele
end

--------------------------------------------------------------------------------
-- input global
--------------------------------------------------------------------------------
function Sirocco:_beginDrag(onMove, onEnd)
    self.dragFn = { move = onMove, finish = onEnd }
end

function Sirocco:_buildInput()
    local function hold(c) self.conns[#self.conns + 1] = c end

    hold(UserInputService.InputChanged:Connect(function(input)
        if self.dragFn and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
            self.dragFn.move(input.Position)
        end
    end))

    hold(UserInputService.InputEnded:Connect(function(input)
        if pressInput(input) and self.dragFn then
            local d = self.dragFn
            self.dragFn = nil
            if d.finish then d.finish() end
        end
        -- soltar tecla: modo Hold
        for _, kb in ipairs(self.keybinds) do kb:_released(input) end
    end))

    hold(UserInputService.InputBegan:Connect(function(input, processed)
        -- escutando uma tecla para o bind
        if self.listening then
            local kb = self.listening
            local it = input.UserInputType
            if input.KeyCode ~= Enum.KeyCode.Unknown and it == Enum.UserInputType.Keyboard then
                if input.KeyCode == Enum.KeyCode.Backspace or input.KeyCode == Enum.KeyCode.Delete then kb:_bind(nil)
                elseif input.KeyCode ~= Enum.KeyCode.Escape then kb:_bind(input.KeyCode) end
                kb:_stopListening()
                return
            elseif it == Enum.UserInputType.MouseButton2 or it == Enum.UserInputType.MouseButton3 then
                kb:_bind(it)
                kb:_stopListening()
                return
            elseif it == Enum.UserInputType.MouseButton1 or it == Enum.UserInputType.Touch then
                -- clique fora do chip cancela
                if not kb:_contains(input.Position) then kb:_stopListening() end
            end
        end

        -- clique fora fecha popup
        if self.popup and (pressInput(input) or input.UserInputType == Enum.UserInputType.MouseButton2) then
            local p = self.popup
            if os.clock() - (p.openedAt or 0) > 0.05 and not p.contains(input.Position) then self:_closePopup() end
        end

        if input.UserInputType == Enum.UserInputType.Keyboard then
            if UserInputService:GetFocusedTextBox() then return end
            if input.KeyCode == Enum.KeyCode.Escape and self.popup then self:_closePopup() return end
            if input.KeyCode == self.menuKey and not self.listening then
                self:SetOpen(not self.open)
                return
            end
            if self.open and input.KeyCode == Enum.KeyCode.F
                and (UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) or UserInputService:IsKeyDown(Enum.KeyCode.RightControl)) then
                self.searchBox:CaptureFocus()
                task.defer(function() self.searchBox.Text = "" end)
                return
            end
        end

        for _, kb in ipairs(self.keybinds) do kb:_pressed(input) end
    end))
end

function Sirocco:Unload()
    for _, c in ipairs(self.conns) do pcall(function() c:Disconnect() end) end
    self.conns = {}
    pcall(function() if self.blurEffect then self.blurEffect:Destroy() end end)
    pcall(function() self.gui:Destroy() end)
    pcall(function()
        local env = getgenv and getgenv() or _G
        if env.__SiroccoUI == self then env.__SiroccoUI = nil end
    end)
    for a in pairs(Anim.active) do Anim.active[a] = nil end
end

--------------------------------------------------------------------------------
-- popups (popup.cpp, dropdown.cpp, color_picker.cpp, bind_menu.cpp, row_menu.cpp, tooltip.cpp)
--------------------------------------------------------------------------------
local function popupPlace(win, apos, asize, size, gap)
    gap = gap or 8
    local screen = win.gui.AbsoluteSize
    local x = math.max(8, apos.X + asize.X - size.X)
    x = math.min(x, math.max(8, screen.X - 8 - size.X))
    local y = apos.Y + asize.Y + gap
    local above = false
    if y + size.Y > screen.Y - 8 then
        y = apos.Y - gap - size.Y
        above = true
    end
    y = clamp(y, 8, math.max(8, screen.Y - 8 - size.Y))
    return Vector2.new(math.floor(x), math.floor(y)), above
end

local function insideGui(obj, position)
    local ap, as = obj.AbsolutePosition, obj.AbsoluteSize
    return position.X >= ap.X and position.X <= ap.X + as.X and position.Y >= ap.Y and position.Y <= ap.Y + as.Y
end

function Sirocco:_closePopup()
    local p = self.popup
    self.popup = nil
    if p then p.close() end
end

function Sirocco:_registerPopup(p)
    if self.popup and self.popup ~= p then self.popup.close() end
    self.popup = p
    p.openedAt = os.clock()
end

-- casca com vidro, sombra e animacao de entrada (popup::begin / popup::end)
local function newPopup(win, owner, pos, size, above, lift, radius)
    radius = radius or L.cardR
    local p = { owner = owner, open = true, win = win }
    local root = frame({
        Name = "Popup", AnchorPoint = Vector2.new(1, above and 1 or 0),
        Position = px(pos.X + size.X, above and pos.Y + size.Y or pos.Y), Size = px(size.X, size.Y),
    }, win.popupLayer)
    local scale = new("UIScale", { Scale = 0.92 }, root)
    local shadow = newShadow(root, size.X, size.Y, radius, 22, 10, 0.7)
    local glass = new("CanvasGroup", {
        Name = "Glass", Size = UDim2.fromScale(1, 1), BackgroundColor3 = mixColor(COL.panel, COL.white, lift or 0.05),
        BackgroundTransparency = 0.02, BorderSizePixel = 0, ZIndex = 2, GroupTransparency = 1,
    }, root)
    corner(glass, radius)
    local edge = frame({ Size = UDim2.fromScale(1, 1), ZIndex = 3 }, root)
    corner(edge, radius)
    local edgeStroke = stroke(edge, COL.white, 1, 1)
    p.root, p.glass, p.size = root, glass, size

    local baseX, baseY = pos.X + size.X, above and pos.Y + size.Y or pos.Y
    p.spring = Spring.new(0, 340, 25, function(v)
        local a = sat(v * 1.6)
        scale.Scale = 0.92 + 0.08 * math.min(v, 1)
        root.Position = px(baseX, baseY + (above and 6 or -6) * (1 - math.min(v, 1)))
        glass.GroupTransparency = 1 - a
        shadow:set(a)
        edgeStroke.Transparency = 1 - (1 - TR.edge) * a
        if p.onReveal then p.onReveal(v) end
        if not p.open and v < 0.01 then
            Anim.active[p.spring] = nil
            if p.onDestroy then p.onDestroy() end
            shadow:destroy()
            root:Destroy()
        end
    end)
    p.spring:to(1)

    function p.contains(position) return insideGui(root, position) end
    function p.close()
        if not p.open then return end
        p.open = false
        if win.popup == p then win.popup = nil end
        p.spring:to(0, 340, 38)
        if p.onClose then p.onClose() end
    end
    win:_registerPopup(p)
    return p
end

--------------------------------------------------------------------------------
-- conteudo de um "campo" (label muted + valor + seta). Usado na linha e no popup
--------------------------------------------------------------------------------
local function buildFieldContents(parent, label, height)
    local obj = { flip = 0 }
    local labelW = measure(label, "body")
    obj.label = textLabel(parent, { Text = label, Color = COL.muted, Position = px(L.fieldPad, 0), Size = px(labelW + 4, height), Truncate = false, Name = "Label" })
    local valueX = L.fieldPad + labelW + 12
    obj.value = textLabel(parent, { Text = "", Color = COL.text, Position = px(valueX, 0), Size = UDim2.new(1, -(valueX + L.fieldPad + 9 + 8), 1, 0), XAlign = Enum.TextXAlignment.Right, Name = "Value" })
    local holder = frame({ Name = "ChevronHolder", Position = UDim2.new(1, -(L.fieldPad + 9), 0, 0), Size = px(9, height) }, parent)
    obj.chevron = newChevron(holder, 4.5, height / 2, COL.muted)
    function obj:setAlpha(a)
        self.label.TextTransparency = 1 - a
        self.value.TextTransparency = 1 - a
        self.chevron:set(self.flip, nil, 1 - a)
    end
    function obj:setFlip(f) self.flip = f; self.chevron:set(f) end
    return obj
end

--------------------------------------------------------------------------------
-- dropdown (simples e multiplo)
--------------------------------------------------------------------------------
-- cfg = { owner, field(GuiObject), label, items, index(opcional), picked(opcional tabela de bool),
--         onPick(i), onToggle(i, state), summary() }
function Sirocco:_openDropdown(cfg)
    if self.popup and self.popup.owner == cfg.owner then self:_closePopup() return end
    local items = cfg.items
    local count = #items
    local pad, itemPad = 6, 12
    local fpos, fsize = cfg.field.AbsolutePosition, cfg.field.AbsoluteSize
    local fw, fh = fsize.X, fsize.Y
    local full = L.ddItemH * count + pad * 2
    local screen = self.gui.AbsoluteSize
    -- lista longa: limita a altura (7 itens ou o que couber na tela) e rola
    local cap = math.min(L.ddItemH * 7 + pad * 2, math.max(screen.Y - 16 - fh, L.ddItemH * 2 + pad * 2))
    local body = math.min(full, cap)
    local scrolls = full > body
    local upward = fpos.Y + fh + body > screen.Y - 8
    local total = fh + body

    local p = { owner = cfg.owner, open = true, win = self }
    local baseY = upward and (fpos.Y + fh) or fpos.Y

    local shadowHolder = frame({ Name = "DDShadow", Position = px(fpos.X, upward and (fpos.Y + fh - total) or fpos.Y), Size = px(fw, total) }, self.popupLayer)
    local shadow = newShadow(shadowHolder, fw, total, L.fieldR, 22, 10, 0.7)

    local clip = frame({
        Name = "Dropdown", Position = px(fpos.X, baseY), AnchorPoint = Vector2.new(0, upward and 1 or 0),
        Size = px(fw, fh), BackgroundColor3 = mixColor(COL.panel, COL.white, 0.09), BackgroundTransparency = 1,
        ClipsDescendants = true, ZIndex = 2,
    }, self.popupLayer)
    corner(clip, L.fieldR)
    local clipStroke = stroke(clip, COL.white, 1, 1)

    local content = frame({
        Name = "Content", Size = px(fw, total), AnchorPoint = Vector2.new(0, upward and 1 or 0),
        Position = upward and UDim2.new(0, 0, 1, 0) or px(0, 0),
    }, clip)

    local fieldY = upward and body or 0
    local fieldFrame = frame({ Position = px(0, fieldY), Size = px(fw, fh) }, content)
    local fc = buildFieldContents(fieldFrame, cfg.label, fh)
    local fieldHit = hitbox(fieldFrame, { ZIndex = 5 })
    fieldHit.MouseButton1Click:Connect(function() self:_closePopup() end)

    local innerY = upward and pad or (fh + pad)
    local rowsParent = content
    if scrolls then
        rowsParent = new("ScrollingFrame", {
            Name = "List", BackgroundTransparency = 1, BorderSizePixel = 0,
            Position = px(0, upward and 0 or fh), Size = px(fw, body), CanvasSize = px(0, full),
            ScrollBarThickness = 3, ScrollBarImageColor3 = COL.white, ScrollBarImageTransparency = TR.ring,
            ScrollingDirection = Enum.ScrollingDirection.Y, VerticalScrollBarInset = Enum.ScrollBarInset.None, ZIndex = 2,
        }, content)
        innerY = pad -- dentro da lista as linhas comecam no topo dela
    end
    local rows = {}
    local innerW = fw - pad * 2
    local multi = cfg.picked ~= nil

    local function summaryText()
        if multi then return cfg.summary() end
        return items[cfg.index()]
    end
    fc.value.Text = summaryText()

    local pillGlide, pillFrame, inks
    if not multi then
        pillFrame = frame({ Name = "Pill", BackgroundColor3 = COL.white, BackgroundTransparency = 1, ClipsDescendants = true, ZIndex = 6, Size = px(innerW, L.ddItemH) }, rowsParent)
        corner(pillFrame, L.itemR)
        inks = {}
        for i, name in ipairs(items) do
            inks[i] = textLabel(pillFrame, { Text = name, Color = COL.ink, Position = px(itemPad, (i - 1) * L.ddItemH), Size = px(innerW - itemPad, L.ddItemH), ZIndex = 7 })
        end
        local cur = cfg.index() - 1
        pillGlide = Glide.new(cur, cur + 1, function(from, to)
            pillFrame.Position = px(pad, innerY + from * L.ddItemH)
            pillFrame.Size = px(innerW, math.max((to - from) * L.ddItemH, 1))
            for i, ink in ipairs(inks) do ink.Position = px(itemPad, (i - 1 - from) * L.ddItemH) end
        end)
    end

    for i = 1, count do
        local row = frame({ Name = "Item" .. i, Position = px(pad, innerY + (i - 1) * L.ddItemH), Size = px(innerW, L.ddItemH), BackgroundColor3 = COL.white, BackgroundTransparency = 1, ZIndex = 3 }, rowsParent)
        corner(row, L.itemR)
        local r = { row = row, hover = 0, alpha = 0 }
        local textX = itemPad
        if multi then
            r.check = newCheckBox(row, itemPad + 9, L.ddItemH / 2)
            r.pop = Spring.new(cfg.picked[i] and 1 or 0, 560, 24, function(v) r.check:set(v, r.hover, r.alpha) end)
            textX = itemPad + L.checkSize + 10
        end
        r.text = textLabel(row, { Text = items[i], Color = COL.soft, Position = px(textX, 0), Size = px(innerW - textX - 8, L.ddItemH), ZIndex = 4 })
        r.baseY = innerY + (i - 1) * L.ddItemH
        r.textX = textX
        local hit = hitbox(row, { ZIndex = 8 })
        r.hoverF = Follower.new(0, 18, function(v)
            r.hover = v
            r.row.BackgroundTransparency = 1 - (1 - TR.fill) * v * r.alpha
            local lit = v
            if multi then lit = math.max(v, sat(r.pop.value)) end
            r.text.TextColor3 = mixColor(COL.soft, COL.text, lit)
            r.text.Position = px(r.textX + 4 * v, (1 - (r.t or 1)) * -10)
            if multi then r.check:set(r.pop.value, v, r.alpha) end
        end)
        hit.MouseEnter:Connect(function() if p.open then r.hoverF:to(1) end end)
        hit.MouseLeave:Connect(function() r.hoverF:to(0) end)
        hit.MouseButton1Click:Connect(function()
            if not p.open then return end
            if multi then
                local st = not cfg.picked[i]
                cfg.picked[i] = st
                r.pop:to(st and 1 or 0)
                if cfg.onToggle then cfg.onToggle(i, st) end
                fc.value.Text = cfg.summary()
            else
                if p.picked then return end
                p.picked = true
                cfg.onPick(i)
                pillGlide:to(i - 1, i, 1.2)
                fc.value.Text = items[i]
                task.delay(0.16, function() if self.popup == p then self:_closePopup() end end)
            end
        end)
        rows[i] = r
    end

    p.spring = Spring.new(0, 300, 25, function(v)
        local t = math.max(v, 0)
        local solid = sat(t * 5)
        local grown = math.floor(body * t)
        clip.Size = px(fw, fh + grown)
        clip.BackgroundTransparency = 1 - solid * 0.98
        clipStroke.Transparency = 1 - (1 - TR.edge) * solid
        shadow:set(sat(t))
        local palpha = sat((t - 0.15) / 0.6)
        fc:setAlpha(sat(v * 5))
        fc:setFlip(sat(v))
        for i, r in ipairs(rows) do
            local ti = sat(v * (1 + 0.14 * count) - 0.14 * i)
            r.t = ti
            r.alpha = palpha * ti
            r.text.TextTransparency = 1 - r.alpha
            r.row.BackgroundTransparency = 1 - (1 - TR.fill) * r.hover * r.alpha
            r.text.Position = px(r.textX + 4 * r.hover, (1 - ti) * -10)
            if multi then r.check:set(r.pop.value, r.hover, r.alpha) end
        end
        if pillFrame then
            pillFrame.BackgroundTransparency = 1 - palpha
            for _, ink in ipairs(inks) do ink.TextTransparency = 1 - palpha end
        end
        if not p.open and v < 0.01 then
            Anim.active[p.spring] = nil
            shadow:destroy()
            shadowHolder:Destroy()
            clip:Destroy()
        end
    end)
    p.spring:to(1)

    function p.contains(position) return insideGui(clip, position) end
    function p.close()
        if not p.open then return end
        p.open = false
        if self.popup == p then self.popup = nil end
        p.spring:to(0, 300, 38)
        if cfg.onClose then cfg.onClose() end
    end
    self:_registerPopup(p)
    return p
end

--------------------------------------------------------------------------------
-- color picker
--------------------------------------------------------------------------------
local PICK = { pad = 10, square = 216, barH = 8, barGap = 9, foot = 28, pct = 56 }

-- cfg = { owner, anchor(GuiObject), color(Color3), alpha(number), opacity(bool), onChange(color, alpha) }
function Sirocco:_openColorPicker(cfg)
    if self.popup and self.popup.owner == cfg.owner then self:_closePopup() return end
    local pad, sq, bh, bg = PICK.pad, PICK.square, PICK.barH, PICK.barGap
    local width = sq + pad * 2
    local bars = (bg + bh) * (cfg.opacity and 2 or 1)
    local height = sq + bars + bg + 2 + PICK.foot + pad * 2
    local apos, asize = cfg.anchor.AbsolutePosition, cfg.anchor.AbsoluteSize
    local pos, above = popupPlace(self, apos, asize, Vector2.new(width, height), 8)
    local p = newPopup(self, cfg.owner, pos, Vector2.new(width, height), above, 0.02)
    local glass = p.glass

    local h, s, v = cfg.color:ToHSV()
    local a = cfg.alpha or 1
    if s <= 0 then h = cfg.lastHue or 0 end
    local function current() return Color3.fromHSV(math.min(h, 0.999), s, v) end

    -- quadrado SV
    local square = frame({ Name = "Square", Position = px(pad, pad), Size = px(sq, sq), BackgroundColor3 = COL.white, BackgroundTransparency = 0, ZIndex = 2 }, glass)
    corner(square, L.itemR)
    local satGrad = new("UIGradient", { Color = ColorSequence.new(COL.white, Color3.fromHSV(math.min(h, 0.999), 1, 1)), Rotation = 0 }, square)
    local shade = frame({ Size = UDim2.fromScale(1, 1), BackgroundColor3 = COL.black, BackgroundTransparency = 0, ZIndex = 3 }, square)
    corner(shade, L.itemR)
    new("UIGradient", { Transparency = NumberSequence.new(1, 0), Rotation = 90 }, shade)
    local cursor = frame({ Name = "Cursor", AnchorPoint = Vector2.new(0.5, 0.5), Size = px(13, 13), BackgroundColor3 = current(), BackgroundTransparency = 0, ZIndex = 5 }, square)
    corner(cursor, "full")
    local cursorStroke = stroke(cursor, COL.white, 0, 2)

    -- barra de matiz
    local hueY = pad + sq + bg
    local hue = frame({ Name = "Hue", Position = px(pad, hueY), Size = px(sq, bh), BackgroundColor3 = COL.white, BackgroundTransparency = 0, ZIndex = 2 }, glass)
    corner(hue, bh / 2)
    local keys = {}
    for i = 0, 6 do keys[#keys + 1] = ColorSequenceKeypoint.new(i / 6, Color3.fromHSV(math.min(i / 6, 0.999), 1, 1)) end
    new("UIGradient", { Color = ColorSequence.new(keys) }, hue)

    local function handle(parentBar, y)
        local hnd = frame({ AnchorPoint = Vector2.new(0.5, 0.5), Size = px(9, 15), BackgroundColor3 = COL.white, BackgroundTransparency = 0, ZIndex = 6 }, glass)
        corner(hnd, 4)
        local inner = frame({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = px(5, 11), BackgroundColor3 = COL.white, BackgroundTransparency = 0 }, hnd)
        corner(inner, 2.5)
        return hnd, inner, y
    end
    local hueHandle, hueInner = handle(hue, hueY + bh / 2)

    -- barra de opacidade
    local alphaBar, alphaHandle, alphaInner, alphaGrad
    local alphaY = hueY + bh + bg
    if cfg.opacity then
        local checker = frame({ Name = "Alpha", Position = px(pad, alphaY), Size = px(sq, bh), BackgroundColor3 = Color3.fromRGB(0x55, 0x55, 0x5A), BackgroundTransparency = 0, ClipsDescendants = true, ZIndex = 2 }, glass)
        corner(checker, bh / 2)
        local cell = bh / 2
        for x = 0, math.floor(sq / cell) - 1 do
            frame({ Position = px(x * cell, (x % 2) * cell), Size = px(cell, cell), BackgroundColor3 = Color3.fromRGB(0x9A, 0x9A, 0xA0), BackgroundTransparency = 0, ZIndex = 3 }, checker)
        end
        alphaBar = frame({ Size = UDim2.fromScale(1, 1), BackgroundColor3 = current(), BackgroundTransparency = 0, ZIndex = 4 }, checker)
        alphaGrad = new("UIGradient", { Transparency = NumberSequence.new(1, 0), Rotation = 0 }, alphaBar)
        alphaHandle, alphaInner = handle(checker, alphaY + bh / 2)
    end

    -- rodape: hex + copiar/colar + porcentagem
    local footY = height - pad - PICK.foot
    local footW = sq
    local pctW = cfg.opacity and (PICK.pct + 8) or 0
    local hexChip = frame({ Name = "Hex", Position = px(pad, footY), Size = px(footW - pctW, PICK.foot), BackgroundColor3 = COL.white, BackgroundTransparency = TR.fill, ZIndex = 2 }, glass)
    corner(hexChip, L.itemR)
    local hexLabel = textLabel(hexChip, { Text = "", Color = COL.soft, Position = px(10, 0), Size = px(footW - pctW - 70, PICK.foot), ZIndex = 3, Name = "HexText" })
    local pctLabel
    if cfg.opacity then
        local pctBox = frame({ Position = px(pad + footW - PICK.pct, footY), Size = px(PICK.pct, PICK.foot), BackgroundColor3 = COL.white, BackgroundTransparency = TR.fill, ZIndex = 2 }, glass)
        corner(pctBox, L.itemR)
        pctLabel = textLabel(pctBox, { Text = "100%", Color = COL.soft, XAlign = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), ZIndex = 3, Name = "Pct" })
    end
    local chipW = footW - pctW
    frame({ Position = px(chipW - 4 - 24 - 24 - 4, 7), Size = px(1, PICK.foot - 14), BackgroundColor3 = COL.white, BackgroundTransparency = TR.edge, ZIndex = 3 }, hexChip)

    local function footButton(name, x, asset, fallback, enabledFn)
        local b = hitbox(hexChip, { Position = px(x, 0), Size = px(24, PICK.foot), ZIndex = 5, Name = name })
        local img
        if asset then
            img = new("ImageLabel", { BackgroundTransparency = 1, Image = asset, ImageColor3 = COL.soft, Size = px(16, 16), Position = px(4, 6), ZIndex = 6 }, b)
        else
            img = textLabel(b, { Text = fallback, Color = COL.soft, XAlign = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), ZIndex = 6 })
        end
        local hov = Follower.new(0, 18, function(t)
            local col = mixColor(COL.soft, COL.white, t)
            if asset then img.ImageColor3 = col else img.TextColor3 = col end
        end)
        b.MouseEnter:Connect(function() hov:to(1) end)
        b.MouseLeave:Connect(function() hov:to(0) end)
        return b
    end
    local copyBtn = footButton("Copy", chipW - 4 - 24 - 24, self.assets.copy, "C")
    local pasteBtn = footButton("Paste", chipW - 4 - 24, self.assets.paste, "P")

    local function refresh(fire)
        local c = current()
        satGrad.Color = ColorSequence.new(COL.white, Color3.fromHSV(math.min(h, 0.999), 1, 1))
        cursor.BackgroundColor3 = c
        cursor.Position = px(s * sq, (1 - v) * sq)
        hueHandle.Position = px(pad + lerp(bh / 2, sq - bh / 2, math.min(h, 0.999)), hueY + bh / 2)
        hueInner.BackgroundColor3 = Color3.fromHSV(math.min(h, 0.999), 1, 1)
        if cfg.opacity then
            alphaBar.BackgroundColor3 = c
            alphaHandle.Position = px(pad + lerp(bh / 2, sq - bh / 2, a), alphaY + bh / 2)
            alphaInner.BackgroundColor3 = c
            pctLabel.Text = string.format("%d%%", round(a * 100))
        end
        hexLabel.Text = hexOf(c)
        if fire and cfg.onChange then cfg.onChange(c, a, h) end
    end
    refresh(false)

    local sqBtn = hitbox(glass, { Position = px(pad, pad), Size = px(sq, sq), ZIndex = 7 })
    sqBtn.InputBegan:Connect(function(input)
        if not pressInput(input) then return end
        local function update(pos)
            local ap, as = square.AbsolutePosition, square.AbsoluteSize
            s = sat((pos.X - ap.X) / as.X)
            v = 1 - sat((pos.Y - ap.Y) / as.Y)
            refresh(true)
        end
        update(input.Position)
        self:_beginDrag(update)
    end)
    local hueBtn = hitbox(glass, { Position = px(pad, hueY - 4), Size = px(sq, bh + 8), ZIndex = 7 })
    hueBtn.InputBegan:Connect(function(input)
        if not pressInput(input) then return end
        local function update(pos)
            local ap, as = hue.AbsolutePosition, hue.AbsoluteSize
            h = sat((pos.X - ap.X - bh / 2) / (as.X - bh))
            refresh(true)
        end
        update(input.Position)
        self:_beginDrag(update)
    end)
    if cfg.opacity then
        local alphaBtn = hitbox(glass, { Position = px(pad, alphaY - 4), Size = px(sq, bh + 8), ZIndex = 7 })
        alphaBtn.InputBegan:Connect(function(input)
            if not pressInput(input) then return end
            local function update(pos)
                local ap, as = alphaBar.Parent.AbsolutePosition, alphaBar.Parent.AbsoluteSize
                a = sat((pos.X - ap.X - bh / 2) / (as.X - bh))
                refresh(true)
            end
            update(input.Position)
            self:_beginDrag(update)
        end)
    end

    copyBtn.MouseButton1Click:Connect(function()
        pcall(function() if setclipboard then setclipboard(hexOf(current())) end end)
        self:Notify("Cor copiada: " .. hexOf(current()))
    end)
    pasteBtn.MouseButton1Click:Connect(function()
        local ok, text = pcall(function() return getclipboard and getclipboard() or nil end)
        if ok and type(text) == "string" then
            local hex = text:gsub("^%s*#?", ""):gsub("%s*$", "")
            if #hex == 6 and hex:match("^%x+$") then
                local c = Color3.fromHex(hex)
                h, s, v = c:ToHSV()
                refresh(true)
            end
        end
    end)
    p.owner = cfg.owner
    return p
end

--------------------------------------------------------------------------------
-- menu de modo do bind (Hold / Toggle / Always)
--------------------------------------------------------------------------------
function Sirocco:_openBindMenu(owner, anchor, label, getMode, setMode)
    if self.popup and self.popup.owner == owner then self:_closePopup() return end
    local names = { "Hold", "Toggle", "Always" }
    local width, pad, labelH, segH = 248, 12, 24, 30
    local height = pad * 2 + labelH + segH
    local pos, above = popupPlace(self, anchor.AbsolutePosition, anchor.AbsoluteSize, Vector2.new(width, height), 8)
    local p = newPopup(self, owner, pos, Vector2.new(width, height), above, 0.06)
    textLabel(p.glass, { Text = label, Color = COL.muted, Kind = "caption", Position = px(pad + 2, pad - 2), Size = px(width - pad * 2, labelH), ZIndex = 3 })

    local box = frame({ Position = px(pad, pad + labelH), Size = px(width - pad * 2, segH), BackgroundColor3 = COL.white, BackgroundTransparency = TR.fill, ZIndex = 2 }, p.glass)
    corner(box, L.fieldR)
    local innerW, innerH = width - pad * 2 - 6, segH - 6
    local cell = innerW / 3
    local texts, hov = {}, {}
    for i, n in ipairs(names) do
        texts[i] = textLabel(box, { Text = n, Color = COL.soft, XAlign = Enum.TextXAlignment.Center, Position = px(3 + (i - 1) * cell, 3), Size = px(cell, innerH), ZIndex = 3 })
        local hit = hitbox(box, { Position = px(3 + (i - 1) * cell, 3), Size = px(cell, innerH), ZIndex = 8 })
        hov[i] = Follower.new(0, 18, function(t) texts[i].TextColor3 = mixColor(COL.soft, COL.text, t) end)
        hit.MouseEnter:Connect(function() hov[i]:to(1) end)
        hit.MouseLeave:Connect(function() hov[i]:to(0) end)
        hit.MouseButton1Click:Connect(function()
            setMode(names[i])
            p.glide:to(i - 1, i)
            task.delay(0.3, function() if self.popup == p then self:_closePopup() end end)
        end)
    end
    local pill = newInkPill(box, names, cell, innerH, "body", L.itemR)
    local cur = 0
    for i, n in ipairs(names) do if n == getMode() then cur = i - 1 end end
    p.glide = Glide.new(cur, cur + 1, function(from, to) pill:place(from, to, 3, 3, cell) end)
    return p
end

--------------------------------------------------------------------------------
-- menu de linha (Rename / Duplicate / Delete)
--------------------------------------------------------------------------------
function Sirocco:_openRowMenu(owner, anchor, items, onPick)
    if self.popup and self.popup.owner == owner then self:_closePopup() return end
    local width, pad = 148, 6
    local height = L.ddItemH * #items + pad * 2
    local pos, above = popupPlace(self, anchor.AbsolutePosition, anchor.AbsoluteSize, Vector2.new(width, height), 8)
    local p = newPopup(self, owner, pos, Vector2.new(width, height), above, 0.09)
    local asked = false
    for i, name in ipairs(items) do
        local last = i == #items
        local row = frame({ Position = px(pad, pad + (i - 1) * L.ddItemH), Size = px(width - pad * 2, L.ddItemH), BackgroundColor3 = COL.white, BackgroundTransparency = 1, ZIndex = 2 }, p.glass)
        corner(row, L.itemR)
        local t = textLabel(row, { Text = name, Color = last and COL.danger or COL.soft, Position = px(10, 0), Size = px(width - pad * 2 - 10, L.ddItemH), ZIndex = 3 })
        local hit = hitbox(row, { ZIndex = 6 })
        local hv = Follower.new(0, 18, function(v)
            row.BackgroundTransparency = 1 - (1 - TR.fill) * v
            t.Position = px(10 + 3 * v, 0)
            if not last then t.TextColor3 = mixColor(COL.soft, COL.text, v) end
        end)
        hit.MouseEnter:Connect(function() hv:to(1) end)
        hit.MouseLeave:Connect(function() hv:to(0) end)
        hit.MouseButton1Click:Connect(function()
            if last and not asked then
                asked = true
                t.Text = "Sure?"
                return
            end
            onPick(i, name)
            self:_closePopup()
        end)
    end
    return p
end

--------------------------------------------------------------------------------
-- tooltip (tooltip.cpp): balao escuro com setinha, aparece apos 0.4s de hover
--------------------------------------------------------------------------------
function Sirocco:Tooltip(obj, text)
    local win = self
    local stamp = 0
    local bubble
    local function hide()
        stamp = stamp + 1
        if bubble then bubble:Destroy() bubble = nil end
    end
    obj.MouseEnter:Connect(function()
        stamp = stamp + 1
        local mine = stamp
        task.delay(0.4, function()
            if stamp ~= mine or win.popup then return end
            local w = math.floor(measure(text, "caption")) + 22
            local ap, as = obj.AbsolutePosition, obj.AbsoluteSize
            local x = clamp(math.floor(ap.X + as.X / 2 - w / 2), 8, math.max(8, win.gui.AbsoluteSize.X - w - 8))
            local below = ap.Y - 5 - 28 < 8
            local y = below and (ap.Y + as.Y + 2 + 5) or (ap.Y - 2 - 5 - 28)
            bubble = frame({ Name = "Tooltip", Position = px(x, y), Size = px(w, 28), BackgroundColor3 = COL.bubble, BackgroundTransparency = 0, ZIndex = 60 }, win.popupLayer)
            corner(bubble, L.itemR)
            textLabel(bubble, { Text = text, Kind = "caption", XAlign = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), ZIndex = 62 })
            local arrow = frame({ AnchorPoint = Vector2.new(0.5, 0.5), Position = px(ap.X + as.X / 2 - x, below and 0 or 28), Size = px(8, 8), BackgroundColor3 = COL.bubble, BackgroundTransparency = 0, Rotation = 45, ZIndex = 61 }, bubble)
        end)
    end)
    obj.MouseLeave:Connect(hide)
    obj.InputBegan:Connect(function(input) if pressInput(input) then hide() end end)
end

--------------------------------------------------------------------------------
-- paginas e cards (widgets.cpp begin_page / begin_card)
--------------------------------------------------------------------------------
local PAGE_W = L.menuW - L.margin * 2 - L.railW - L.gap -- 548
local PAGE_H = L.menuH - L.headerH - L.margin           -- 466

function Tab._new(win, name, icon, isSettings)
    local tab = setmetatable({ win = win, name = name, icon = icon, isSettings = isSettings, cards = {}, nextSide = 1, toolbarH = 0 }, Tab)
    local page = new("CanvasGroup", {
        Name = name .. "Page", Position = px(L.margin + L.railW + L.gap, L.headerH), Size = px(PAGE_W + 8, PAGE_H),
        BackgroundTransparency = 1, BorderSizePixel = 0, Visible = false, ZIndex = 2,
    }, win.body)
    local scroll = new("ScrollingFrame", {
        Name = "Scroll", Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, BorderSizePixel = 0,
        ScrollBarThickness = 3, ScrollBarImageColor3 = COL.white, ScrollBarImageTransparency = TR.ring,
        CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollingDirection = Enum.ScrollingDirection.Y,
        VerticalScrollBarInset = Enum.ScrollBarInset.None,
    }, page)
    for _, prop in ipairs({ "TopImage", "MidImage", "BottomImage" }) do
        pcall(function() scroll[prop] = "rbxasset://textures/ui/Scroll/scroll-middle.png" end)
    end
    padding(scroll, 0, 8, 0, 0)
    local cols = frame({ Name = "Columns", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y }, scroll)
    tab.left = frame({ Name = "Left", Size = UDim2.new(0.5, -L.gap / 2, 0, 0), AutomaticSize = Enum.AutomaticSize.Y }, cols)
    listLayout(tab.left, L.gap)
    tab.right = frame({ Name = "Right", Position = UDim2.new(0.5, L.gap / 2, 0, 0), Size = UDim2.new(0.5, -L.gap / 2, 0, 0), AutomaticSize = Enum.AutomaticSize.Y }, cols)
    listLayout(tab.right, L.gap)
    tab.page, tab.scroll, tab.cols = page, scroll, cols
    tab.emptyLabel = textLabel(page, { Text = "No results", Color = COL.muted, XAlign = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), Name = "Empty" })
    tab.emptyLabel.Visible = false
    return tab
end

-- reserva uma faixa fixa no topo da pagina (toolbar da aba Configs); a rolagem fica abaixo
function Tab:_reserveTop(height)
    self.toolbarH = height + L.gap
    self.scroll.Position = px(0, self.toolbarH)
    self.scroll.Size = UDim2.new(1, 0, 1, -self.toolbarH)
    local bar = frame({ Name = "Toolbar", Size = px(PAGE_W, height), ZIndex = 3 }, self.page)
    return bar
end

local function fire(ctrl, ...)
    if ctrl.callback then
        local ok, err = pcall(ctrl.callback, ...)
        if not ok then warn("[Sirocco] erro no callback de '" .. tostring(ctrl.flag) .. "': " .. tostring(err)) end
    end
    if ctrl.win and ctrl.win.onChange then pcall(ctrl.win.onChange, ctrl) end
end

local function colorToTable(c, a) return { r = c.R, g = c.G, b = c.B, a = a or 1 } end
local function colorFromTable(t) return Color3.new(t.r, t.g, t.b), t.a or 1 end

function Tab:Card(title, description, o)
    o = o or {}
    local win = self.win
    local side = o.side or (self.nextSide == 1 and "left" or "right")
    if not o.side then self.nextSide = 3 - self.nextSide end
    local column = side == "left" and self.left or self.right
    local card = setmetatable({ win = win, tab = self, title = title, rowList = {}, order = 0, toggleable = o.toggle == true }, Card)
    self.cards[#self.cards + 1] = card

    card.frame = frame({
        Name = title, Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y,
        BackgroundColor3 = COL.black, BackgroundTransparency = TR.card, LayoutOrder = #self.cards,
    }, column)
    corner(card.frame, L.cardR)
    listLayout(card.frame, 0)

    -- cabecalho
    local head = frame({ Name = "Header", Size = UDim2.new(1, 0, 0, L.cardHead), LayoutOrder = 1 }, card.frame)
    local switchW = card.toggleable and (L.switchW + 8) or 0
    textLabel(head, { Text = title, Kind = "title", Position = px(L.cardPad, 13), Size = UDim2.new(1, -(L.cardPad * 2 + switchW), 0, 18), Name = "Title" })
    textLabel(head, { Text = description or "", Kind = "caption", Color = COL.muted, Position = px(L.cardPad, 31), Size = UDim2.new(1, -(L.cardPad * 2 + switchW), 0, 16), Name = "Caption" })
    local divider = frame({ Name = "Divider", Position = px(0, L.cardHead - 1), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = COL.white, BackgroundTransparency = TR.line }, head)

    -- area de linhas (colapsa quando o card e desligado)
    card.clip = frame({ Name = "RowsClip", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, ClipsDescendants = true, LayoutOrder = 2 }, card.frame)
    card.rows = new("CanvasGroup", { Name = "Rows", Size = UDim2.new(1, 0, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, BorderSizePixel = 0 }, card.clip)
    padding(card.rows, L.padTop, L.cardPad, L.padBottom, L.cardPad)
    listLayout(card.rows, 0)

    card.enabled = o.default ~= false
    card.rowsOn = Follower.new(1, 13, function(v)
        card.rows.GroupTransparency = 1 - v
        divider.BackgroundTransparency = 1 - (1 - TR.line) * v
        if v >= 0.9999 then
            card.clip.AutomaticSize = Enum.AutomaticSize.Y
            card.clip.Size = UDim2.new(1, 0, 0, 0)
            card.clip.Visible = true
        else
            card.clip.AutomaticSize = Enum.AutomaticSize.None
            card.clip.Size = UDim2.new(1, 0, 0, math.floor((card.fullH or 0) * v))
            card.clip.Visible = v > 0.001
        end
    end)

    if card.toggleable then
        local sw = newSwitch(head, 0, (L.cardHead - L.switchH) / 2, function() return win.accent end)
        sw.root.AnchorPoint = Vector2.new(1, 0)
        sw.root.Position = UDim2.new(1, -L.cardPad, 0, (L.cardHead - L.switchH) / 2)
        local hit = hitbox(head, { ZIndex = 4, Name = "ToggleHit" })
        local hoverF = Follower.new(0, 16, function(v) sw.hover = v sw:paint() end)
        local onF = Follower.new(card.enabled and 1 or 0, 16, function(v) sw:setOn(v) end)
        win:_accentUser(function() sw:paint() end)
        sw:set(card.enabled, 0, false)
        local ctrl = { win = win, kind = "card", flag = o.flag or (title .. ":enabled"), callback = o.callback }
        function ctrl:Get() return card.enabled end
        function ctrl:Set(v, silent)
            v = v and true or false
            if v == card.enabled then return end
            card.enabled = v
            card:_applyEnabled()
            sw:set(v, hoverF.value)
            onF:to(v and 1 or 0)
            if not silent then fire(ctrl, v) end
        end
        ctrl.serialize = function() return card.enabled end
        ctrl.deserialize = function(v) ctrl:Set(v, true) end
        hit.MouseEnter:Connect(function() hoverF:to(1) end)
        hit.MouseLeave:Connect(function() hoverF:to(0) sw.held = false end)
        hit.InputBegan:Connect(function(input) if pressInput(input) then sw:set(card.enabled, hoverF.value, true) end end)
        hit.InputEnded:Connect(function(input) if pressInput(input) then sw:set(card.enabled, hoverF.value, false) end end)
        hit.MouseButton1Click:Connect(function() ctrl:Set(not card.enabled) end)
        card.toggle = ctrl
        win.flags[ctrl.flag] = ctrl
        card.enabled = card.enabled
        if not card.enabled then
            card.rowsOn:snap(0)
        end
    end
    function card:_applyEnabled()
        if self.enabled then
            self.rowsOn:to(1)
        else
            self.fullH = self.rows.AbsoluteSize.Y
            self.clip.AutomaticSize = Enum.AutomaticSize.None
            self.clip.Size = UDim2.new(1, 0, 0, self.fullH)
            self.rowsOn:to(0)
        end
    end
    if self.isSettings == nil then end
    return card
end

function Card:_next()
    self.order = self.order + 1
    return self.order
end

function Card:_row(label, height, class)
    local row = new(class or "Frame", {
        Name = label, Size = UDim2.new(1, 0, 0, height), BackgroundTransparency = 1, BorderSizePixel = 0, LayoutOrder = self:_next(),
    })
    if class == "TextButton" then
        row.Text = ""
        row.AutoButtonColor = false
    end
    row.Parent = self.rows
    self.rowList[#self.rowList + 1] = { frame = row, label = label }
    return row
end

function Card:_register(label, o, ctrl)
    ctrl.win = self.win
    ctrl.flag = o.flag or (self.title .. ":" .. label)
    ctrl.callback = o.callback
    self.win.flags[ctrl.flag] = ctrl
    return ctrl
end

--------------------------------------------------------------------------------
-- Checkbox (opcionalmente com bolinha de cor)
--------------------------------------------------------------------------------
function Card:Checkbox(label, o)
    o = o or {}
    local win = self.win
    local row = self:_row(label, L.checkH, "TextButton")
    local ctrl = self:_register(label, o, { kind = "checkbox", value = o.default == true })
    local hasColor = o.color ~= nil
    local hover, on = 0, ctrl.value and 1 or 0

    local box = newCheckBox(row, L.checkSize / 2, L.checkH / 2)
    local text = textLabel(row, { Text = label, Color = COL.soft, Position = px(L.checkSize + 10, 0), Size = UDim2.new(1, -(L.checkSize + 10 + (hasColor and 26 or 0)), 1, 0) })

    local pop = Spring.new(ctrl.value and 1 or 0, 560, 24, function(v) box:set(v, hover, 1) end)
    local function paint()
        text.Position = px(L.checkSize + 10 + 3 * hover, 0)
        text.TextColor3 = mixColor(COL.soft, COL.text, math.max(on, hover))
        box:set(pop.value, hover, 1)
    end
    local hoverF = Follower.new(0, 16, function(v) hover = v paint() end)
    local onF = Follower.new(on, 18, function(v) on = v paint() end)
    row.MouseEnter:Connect(function() hoverF:to(1) end)
    row.MouseLeave:Connect(function() hoverF:to(0) end)

    local function attachColor()
        text.Size = UDim2.new(1, -(L.checkSize + 10 + 26), 1, 0)
        local holder = frame({ AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = px(16, 16), ZIndex = 3 }, row)
        local dot = frame({ Size = UDim2.fromScale(1, 1), BackgroundColor3 = ctrl.color, BackgroundTransparency = 0 }, holder)
        corner(dot, "full")
        local ring = frame({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = px(16, 16), BackgroundTransparency = 1 }, holder)
        corner(ring, "full")
        local ringStroke = stroke(ring, COL.white, 0.82, 1.2)
        local dotHit = hitbox(row, { Position = UDim2.new(1, 6, 0.5, 0), AnchorPoint = Vector2.new(1, 0.5), Size = px(30, 28), ZIndex = 6, Name = "DotHit" })
        local dHover, used = 0, ctrl.value and 1 or 0.45
        local function paintDot()
            dot.BackgroundColor3 = ctrl.color
            dot.BackgroundTransparency = 1 - (0.4 + 0.6 * ctrl.alpha) * used
            local d = 16 + 5 * dHover
            ring.Size = px(d, d)
            ringStroke.Transparency = 1 - (0.18 + 0.5 * dHover)
        end
        local dHoverF = Follower.new(0, 16, function(v) dHover = v paintDot() end)
        local usedF = Follower.new(used, 16, function(v) used = v paintDot() end)
        dotHit.MouseEnter:Connect(function() dHoverF:to(1) end)
        dotHit.MouseLeave:Connect(function() dHoverF:to(0) end)
        dotHit.MouseButton1Click:Connect(function()
            win:_openColorPicker({
                owner = ctrl, anchor = holder, color = ctrl.color, alpha = ctrl.alpha, opacity = true,
                onChange = function(c, a)
                    ctrl.color, ctrl.alpha = c, a
                    paintDot()
                    local cb = ctrl.onColor or o.onColor
                    if cb then pcall(cb, c, a) else fire(ctrl, ctrl.value, c, a) end
                end,
            })
        end)
        ctrl._usedF = usedF
        function ctrl:SetColor(c, a)
            self.color = c
            if a then self.alpha = a end
            paintDot()
        end
        paintDot()
    end
    if hasColor then
        ctrl.color, ctrl.alpha = o.color, o.colorAlpha or 1
        attachColor()
    end
    -- adiciona a bolinha de cor depois da criacao (usado pela camada de compatibilidade)
    function ctrl:AttachColor(color, alpha, onColor)
        if hasColor then return false end
        hasColor = true
        self.color, self.alpha, self.onColor = color, alpha or 1, onColor
        attachColor()
        return true
    end

    function ctrl:Get() return self.value end
    function ctrl:Set(v, silent)
        v = v and true or false
        if v == self.value then return end
        self.value = v
        pop:to(v and 1 or 0)
        onF:to(v and 1 or 0)
        if self._usedF then self._usedF:to(v and 1 or 0.45) end
        if not silent then fire(self, v, self.color, self.alpha) end
    end
    ctrl.serialize = function()
        return { v = ctrl.value, c = hasColor and colorToTable(ctrl.color, ctrl.alpha) or nil }
    end
    ctrl.deserialize = function(t)
        if type(t) ~= "table" then return end
        if hasColor and t.c then ctrl.color, ctrl.alpha = colorFromTable(t.c) end
        ctrl:Set(t.v, true)
        if hasColor and ctrl._usedF then ctrl._usedF:snap(ctrl.value and 1 or 0.45) end
    end
    row.MouseButton1Click:Connect(function() ctrl:Set(not ctrl.value) end)
    paint()
    return ctrl
end

--------------------------------------------------------------------------------
-- Slider
--------------------------------------------------------------------------------
function Card:Slider(label, o)
    o = o or {}
    local win = self.win
    local min, max, step = o.min or 0, o.max or 100, o.step or 1
    local fmt = o.format or "%.0f"
    local row = self:_row(label, L.sliderH, "Frame")
    local ctrl = self:_register(label, o, { kind = "slider", value = clamp(o.default or min, min, max) })

    local function formatValue(v)
        local ok, s = pcall(string.format, fmt, v)
        return ok and s or tostring(v)
    end
    textLabel(row, { Text = label, Position = px(0, 6), Size = UDim2.new(1, 0, 0, 20), Name = "Label" })
    local valueText = textLabel(row, { Text = "", Position = px(0, 6), Size = UDim2.new(1, 0, 0, 20), XAlign = Enum.TextXAlignment.Right, Name = "Value" })

    local track = frame({ Name = "Track", Position = px(0, 36), Size = UDim2.new(1, 0, 0, 4), BackgroundColor3 = COL.white, BackgroundTransparency = TR.track }, row)
    corner(track, 2)
    local fillBar = frame({ Name = "Fill", Size = UDim2.new(0, 0, 1, 0), BackgroundColor3 = win.accent, BackgroundTransparency = 0 }, track)
    corner(fillBar, 2)
    -- bolinha: halo accent, borda branca, miolo ink
    local knob = frame({ Name = "Knob", Position = UDim2.new(0, 7, 0, 38), Size = px(0, 0), ZIndex = 3 }, row)
    local halo = circle(knob, win.accent, 14, 1)
    local white = circle(knob, COL.white, 14, 0)
    local core = circle(knob, COL.ink, 8, 0)

    local fill, shown, grab, hover = 0, ctrl.value, 0, 0
    local function paint()
        valueText.Text = formatValue(shown)
        local kx = fill
        knob.Position = UDim2.new(kx, 7 - 14 * kx, 0, 38)
        fillBar.Size = UDim2.new(kx, 7 - 14 * kx, 1, 0)
        fillBar.Visible = fill > 0.001
        local g = math.max(grab, 0)
        local hd = (7 + 8 * g) * 2
        halo.Size = px(hd, hd)
        halo.BackgroundTransparency = 1 - 0.28 * sat(grab)
        local wd = (7 + hover + grab) * 2
        white.Size = px(wd, wd)
        local cd = (4 + grab * 1.5) * 2
        core.Size = px(cd, cd)
        core.BackgroundColor3 = mixColor(COL.ink, win.accent, sat(grab))
        halo.BackgroundColor3 = win.accent
        fillBar.BackgroundColor3 = win.accent
    end
    local fillF = Follower.new((ctrl.value - min) / (max - min), 22, function(v) fill = v paint() end)
    local shownF = Follower.new(ctrl.value, 20, function(v) shown = v paint() end)
    local grabS = Spring.new(0, 480, 22, function(v) grab = v paint() end)
    local hoverF = Follower.new(0, 16, function(v) hover = v paint() end)
    win:_accentUser(function() paint() end)

    local held = false
    local hit = hitbox(row, { Position = px(-6, 26), Size = UDim2.new(1, 12, 0, 25), ZIndex = 4 })
    local function setFromX(x)
        local ap, as = track.AbsolutePosition, track.AbsoluteSize
        local t = sat((x - ap.X - 7) / math.max(as.X - 14, 1))
        local raw = min + (max - min) * t
        ctrl:Set(clamp(round(raw / step) * step, min, max))
    end
    hit.MouseEnter:Connect(function() hoverF:to(1) end)
    hit.MouseLeave:Connect(function() if not held then hoverF:to(0) end end)
    hit.InputBegan:Connect(function(input)
        if not pressInput(input) then return end
        held = true
        grabS:to(1)
        hoverF:to(1)
        setFromX(input.Position.X)
        win:_beginDrag(function(pos) setFromX(pos.X) end, function()
            held = false
            grabS:to(0)
            hoverF:to(0)
        end)
    end)

    function ctrl:Get() return self.value end
    function ctrl:Set(v, silent)
        v = clamp(v, min, max)
        if v == self.value then return end
        self.value = v
        fillF:to((v - min) / (max - min))
        shownF:to(v)
        if not silent then fire(self, v) end
    end
    ctrl.serialize = function() return ctrl.value end
    ctrl.deserialize = function(v) if type(v) == "number" then ctrl:Set(v, true) fillF:snap((ctrl.value - min) / (max - min)) shownF:snap(ctrl.value) end end
    paint()
    return ctrl
end

--------------------------------------------------------------------------------
-- Keybind (chip com modo Hold/Toggle/Always no clique direito)
--------------------------------------------------------------------------------
function Card:Keybind(label, o)
    o = o or {}
    local win = self.win
    local row = self:_row(label, L.valueH, "Frame")
    local ctrl = self:_register(label, o, {
        kind = "keybind", key = (typeof(o.default) == "EnumItem") and o.default or nil, mode = o.mode or "Hold", state = false, stateless = o.stateless == true,
    })
    textLabel(row, { Text = label, Position = px(0, 0), Size = UDim2.new(1, -120, 1, 0), Name = "Label" })

    local chip = frame({ Name = "Chip", AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, 0, 0.5, 0), Size = px(44, L.chipH), BackgroundColor3 = COL.white, BackgroundTransparency = TR.fill, ZIndex = 2 }, row)
    corner(chip, L.itemR)
    local pulseRing = frame({ AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5), Size = px(44, L.chipH), BackgroundTransparency = 1, ZIndex = 3 }, chip)
    corner(pulseRing, L.itemR)
    local pulseStroke = stroke(pulseRing, win.accent, 1, 1.5)
    local chipText = textLabel(chip, { Text = "", XAlign = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), ZIndex = 4, Truncate = false, Name = "Key" })
    local hit = hitbox(chip, { ZIndex = 6 })
    local rowHit = hitbox(row, { ZIndex = 1, Name = "RowHit" })

    local width = Follower.new(44, 20, function(w)
        chip.Size = px(math.floor(w), L.chipH)
        pulseRing.Size = px(math.floor(w), L.chipH)
    end)
    local hover = 0
    local hoverF = Follower.new(0, 16, function(v)
        hover = v
        chip.BackgroundTransparency = lerp(TR.fill, TR.fillHot, v)
    end)
    local pulse = Follower.new(1, 9, function(t)
        local grow = easeOutCubic(t) * 6
        pulseRing.Size = px(math.floor(width.value) + grow * 2, L.chipH + grow * 2)
        pulseStroke.Transparency = t >= 0.99 and 1 or (1 - (1 - t) * 0.7)
    end)
    local function ping() pulse:snap(0) pulse:to(1) end

    local function refreshText()
        local name = ctrl._listening and "Press a key" or keyName(ctrl.key)
        chipText.Text = name
        chipText.TextColor3 = ctrl.key == nil and COL.muted or COL.text
        width:to(math.max(44, measure(name, "body") + 22))
        hoverF:to((ctrl._listening or ctrl._hovering) and 1 or 0)
        if ctrl._listening then chipText.TextColor3 = win.accent end
    end
    win:_accentUser(function(c) pulseStroke.Color = c if ctrl._listening then chipText.TextColor3 = c end end)

    local function setState(v)
        if ctrl.state == v and not (o.sync and ctrl.mode == "Toggle") then return end
        ctrl.state = v
        if not ctrl.stateless then
            if o.sync then o.sync:Set(v) end -- SyncToggleState: a tecla liga/desliga o toggle
            fire(ctrl, v)
        end
    end
    if ctrl.mode == "Always" then ctrl.state = true end

    function ctrl:Get() return { key = self.key, mode = self.mode } end
    function ctrl:IsActive() return self.mode == "Always" or self.state end
    function ctrl:Set(v, silent)
        if type(v) == "table" then
            self.key = v.key
            if v.mode then self.mode = v.mode end
        else
            self.key = v
        end
        if self.mode == "Always" then self.state = true elseif not self.stateless then self.state = false end
        refreshText()
        if not silent then fire(self, self:IsActive()) end
    end
    function ctrl:_bind(key)
        self.key = key
        ping()
        if self.stateless and self.onBind then self.onBind(key) end
        fire(self, self:IsActive(), key)
    end
    function ctrl:_stopListening()
        self._listening = false
        if win.listening == self then win.listening = nil end
        if self._pulseConn then self._pulseConn:Disconnect() self._pulseConn = nil end
        refreshText()
    end
    function ctrl:_contains(pos) return insideGui(chip, pos) end
    function ctrl:_pressed(input)
        if self.stateless or win.listening or self.mode == "Always" then return end
        if inputMatches(self.key, input) and not UserInputService:GetFocusedTextBox() then
            if self.mode == "Hold" then setState(true)
            elseif o.sync then setState(not o.sync:Get())  -- Toggle sincronizado: inverte o estado real do toggle
            else setState(not self.state) end
        end
    end
    function ctrl:_released(input)
        if self.stateless or self.mode ~= "Hold" then return end
        if inputMatches(self.key, input) then setState(false) end
    end
    function ctrl:SetMode(mode)
        self.mode = mode
        if mode == "Always" then setState(true)
        else
            self.state = false
            if mode == "Hold" and o.sync then o.sync:Set(false) end -- Hold: o toggle passa a seguir a tecla (solta = desligado)
        end
        ping()
        fire(self, self:IsActive())
    end

    local function startListening()
        if win.listening == ctrl then ctrl:_stopListening() return end
        if win.listening then win.listening:_stopListening() end
        win:_closePopup()
        ctrl._listening = true
        win.listening = ctrl
        refreshText()
        ctrl._pulseConn = RunService.RenderStepped:Connect(function()
            chipText.TextTransparency = 1 - (0.65 + 0.35 * math.sin(os.clock() * 6))
        end)
        task.defer(function() end)
    end
    hit.MouseButton1Click:Connect(startListening)
    hit.MouseEnter:Connect(function() ctrl._hovering = true hoverF:to(1) end)
    hit.MouseLeave:Connect(function() ctrl._hovering = false if not ctrl._listening then hoverF:to(0) end end)
    if not ctrl.stateless then
        hit.MouseButton2Click:Connect(function()
            win:_openBindMenu(ctrl, chip, label, function() return ctrl.mode end, function(m) ctrl:SetMode(m) end)
        end)
    end
    win.keybinds[#win.keybinds + 1] = ctrl
    ctrl.serialize = function() return { key = keyToString(ctrl.key), mode = ctrl.mode } end
    ctrl.deserialize = function(t)
        if type(t) ~= "table" then return end
        ctrl:Set({ key = keyFromString(t.key), mode = t.mode or ctrl.mode }, true)
    end
    refreshText()
    width:snap(math.max(44, measure(keyName(ctrl.key), "body") + 22))
    return ctrl
end

--------------------------------------------------------------------------------
-- linhas de "campo" (dropdown, multi, cor)
--------------------------------------------------------------------------------
function Card:_fieldRow(label)
    local row = self:_row(label, L.buttonH, "Frame")
    local field = new("TextButton", {
        Name = "Field", Text = "", AutoButtonColor = false, BorderSizePixel = 0,
        Position = px(0, (L.buttonH - L.fieldH) / 2), Size = UDim2.new(1, 0, 0, L.fieldH),
        BackgroundColor3 = COL.white, BackgroundTransparency = TR.fill,
    }, row)
    corner(field, L.fieldR)
    local f = { row = row, field = field, hoverTarget = 0, open = false }
    f.hoverF = Follower.new(0, 16, function(v) field.BackgroundTransparency = lerp(TR.fill, TR.fillHot, v) end)
    field.MouseEnter:Connect(function() f.hovering = true f.hoverF:to(1) end)
    field.MouseLeave:Connect(function() f.hovering = false f.hoverF:to(f.open and 1 or 0) end)
    function f:setOpen(v) self.open = v self.hoverF:to((v or self.hovering) and 1 or 0) end
    return f
end

function Card:Dropdown(label, o)
    local win = self.win
    local items = o.items or {}
    local default = o.default or 1
    if type(default) == "string" then
        for i, n in ipairs(items) do if n == default then default = i end end
    end
    local f = self:_fieldRow(label)
    local ctrl = self:_register(label, o, { kind = "dropdown", index = clamp(default, 1, math.max(#items, 1)), items = items })
    local fc = buildFieldContents(f.field, label, L.fieldH)
    fc.value.Text = items[ctrl.index] or ""
    local function openIt()
        f:setOpen(true)
        win:_openDropdown({
            owner = ctrl, field = f.field, label = label, items = items,
            index = function() return ctrl.index end,
            onPick = function(i) ctrl:Set(i) end,
            onClose = function() f:setOpen(false) end,
        })
    end
    f.field.MouseButton1Click:Connect(openIt)
    function ctrl:Get() return self.index, items[self.index] end
    function ctrl:Set(i, silent)
        if type(i) == "string" then for k, n in ipairs(items) do if n == i then i = k end end end
        if type(i) ~= "number" then return end
        i = clamp(i, 1, #items)
        if i == self.index then return end
        self.index = i
        fc.value.Text = items[i]
        if not silent then fire(self, i, items[i]) end
    end
    ctrl.serialize = function() return ctrl.index end
    ctrl.deserialize = function(v) if type(v) == "number" then ctrl:Set(v, true) end end
    return ctrl
end

function Card:MultiDropdown(label, o)
    local win = self.win
    local items = o.items or {}
    local picked = {}
    for i = 1, #items do picked[i] = false end
    for i, v in pairs(o.default or {}) do
        if type(i) == "number" then picked[i] = v == true else for k, n in ipairs(items) do if n == i then picked[k] = v == true end end end
    end
    local f = self:_fieldRow(label)
    local ctrl = self:_register(label, o, { kind = "multi", picked = picked, items = items })
    local fc = buildFieldContents(f.field, label, L.fieldH)
    local function summary()
        local names, n = {}, 0
        for i = 1, #items do if picked[i] then n = n + 1 names[#names + 1] = items[i] end end
        if n == 0 then return "None" end
        if n == #items then return "All" end
        return n > 2 and (n .. " selected") or table.concat(names, ", ")
    end
    ctrl.summary = summary
    fc.value.Text = summary()
    f.field.MouseButton1Click:Connect(function()
        f:setOpen(true)
        win:_openDropdown({
            owner = ctrl, field = f.field, label = label, items = items, picked = picked, summary = summary,
            onToggle = function() fc.value.Text = summary() fire(ctrl, picked) end,
            onClose = function() f:setOpen(false) end,
        })
    end)
    function ctrl:Get() return picked end
    function ctrl:Set(i, state, silent)
        if type(i) == "table" then
            for k = 1, #items do picked[k] = i[k] == true end
        else
            picked[i] = state == true
        end
        fc.value.Text = summary()
        if not silent then fire(self, picked) end
    end
    ctrl.serialize = function() local t = {} for i = 1, #items do t[i] = picked[i] end return t end
    ctrl.deserialize = function(t) if type(t) == "table" then ctrl:Set(t, nil, true) end end
    return ctrl
end

function Card:Color(label, o)
    o = o or {}
    local win = self.win
    local f = self:_fieldRow(label)
    local ctrl = self:_register(label, o, { kind = "color", color = o.default or COL.accent, alpha = o.alpha or 1 })
    local useOpacity = o.opacity ~= false
    local labelW = measure(label, "body")
    textLabel(f.field, { Text = label, Color = COL.muted, Position = px(L.fieldPad, 0), Size = px(labelW + 4, L.fieldH), Truncate = false })
    local holder = frame({ AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -L.fieldPad, 0.5, 0), Size = px(16, 16) }, f.field)
    local dot = frame({ Size = UDim2.fromScale(1, 1), BackgroundColor3 = ctrl.color, BackgroundTransparency = 0 }, holder)
    corner(dot, "full")
    stroke(dot, COL.white, 0.82, 1)
    local hex = textLabel(f.field, { Text = "", Position = px(L.fieldPad + labelW + 12, 0), Size = UDim2.new(1, -(L.fieldPad + labelW + 12 + L.fieldPad + 16 + 9), 1, 0), XAlign = Enum.TextXAlignment.Right })
    local function paint()
        dot.BackgroundColor3 = ctrl.color
        dot.BackgroundTransparency = 1 - (0.4 + 0.6 * ctrl.alpha)
        hex.Text = hexOf(ctrl.color)
    end
    paint()
    f.field.MouseButton1Click:Connect(function()
        f:setOpen(true)
        win:_openColorPicker({
            owner = ctrl, anchor = f.field, color = ctrl.color, alpha = ctrl.alpha, opacity = useOpacity,
            onChange = function(c, a) ctrl.color, ctrl.alpha = c, a paint() fire(ctrl, c, a) end,
        })
        if win.popup then win.popup.onClose = function() f:setOpen(false) end end
    end)
    function ctrl:Get() return self.color, self.alpha end
    function ctrl:Set(c, a, silent)
        self.color = c
        if a then self.alpha = a end
        paint()
        if not silent then fire(self, self.color, self.alpha) end
    end
    ctrl.serialize = function() return colorToTable(ctrl.color, ctrl.alpha) end
    ctrl.deserialize = function(t) if type(t) == "table" then local c, a = colorFromTable(t) ctrl:Set(c, a, true) end end
    return ctrl
end

--------------------------------------------------------------------------------
-- Segment (pilula que desliza entre opcoes)
--------------------------------------------------------------------------------
function Card:Segment(label, o)
    local win = self.win
    local items = o.items or {}
    local count = #items
    local row = self:_row(label, L.segLabelH + L.fieldH, "Frame")
    local ctrl = self:_register(label, o, { kind = "segment", index = clamp(o.default or 1, 1, math.max(count, 1)) })
    textLabel(row, { Text = label, Position = px(0, 0), Size = UDim2.new(1, 0, 0, L.segLabelH), Name = "Label" })
    local box = frame({ Name = "Box", Position = px(0, L.segLabelH), Size = UDim2.new(1, 0, 0, L.fieldH), BackgroundColor3 = COL.white, BackgroundTransparency = TR.fill }, row)
    corner(box, L.fieldR)
    local inner = frame({ Name = "Inner", Position = px(3, 3), Size = UDim2.new(1, -6, 1, -6) }, box)

    local texts, hov = {}, {}
    for i, name in ipairs(items) do
        texts[i] = textLabel(inner, { Text = name, Color = COL.soft, XAlign = Enum.TextXAlignment.Center, Position = UDim2.new((i - 1) / count, 0, 0, 0), Size = UDim2.new(1 / count, 0, 1, 0), ZIndex = 2 })
        local hit = hitbox(inner, { Position = UDim2.new((i - 1) / count, 0, 0, 0), Size = UDim2.new(1 / count, 0, 1, 0), ZIndex = 8 })
        hov[i] = Follower.new(0, 16, function(v) texts[i].TextColor3 = mixColor(COL.soft, COL.text, v) end)
        hit.MouseEnter:Connect(function() hov[i]:to(1) end)
        hit.MouseLeave:Connect(function() hov[i]:to(0) end)
        hit.MouseButton1Click:Connect(function() ctrl:Set(i) end)
    end
    local pill = frame({ Name = "Pill", BackgroundColor3 = COL.white, BackgroundTransparency = 0, ClipsDescendants = true, ZIndex = 5 }, inner)
    corner(pill, L.itemR)
    local inks = {}
    for i, name in ipairs(items) do
        inks[i] = textLabel(pill, { Text = name, Color = COL.ink, XAlign = Enum.TextXAlignment.Center, ZIndex = 6 })
    end
    local glide = Glide.new(ctrl.index - 1, ctrl.index, function(from, to)
        local span = math.max(to - from, 0.01)
        pill.Position = UDim2.new(from / count, 0, 0, 0)
        pill.Size = UDim2.new(span / count, 0, 1, 0)
        for i, ink in ipairs(inks) do
            ink.Position = UDim2.new((i - 1 - from) / span, 0, 0, 0)
            ink.Size = UDim2.new(1 / span, 0, 1, 0)
        end
    end)
    function ctrl:Get() return self.index, items[self.index] end
    function ctrl:Set(i, silent)
        if type(i) == "string" then for k, n in ipairs(items) do if n == i then i = k end end end
        if type(i) ~= "number" then return end
        i = clamp(i, 1, count)
        if i == self.index then return end
        self.index = i
        glide:to(i - 1, i)
        if not silent then fire(self, i, items[i]) end
    end
    ctrl.serialize = function() return ctrl.index end
    ctrl.deserialize = function(v) if type(v) == "number" then ctrl:Set(v, true) glide:snap(ctrl.index - 1, ctrl.index) end end
    return ctrl
end

--------------------------------------------------------------------------------
-- Button
--------------------------------------------------------------------------------
function Card:Button(label, callback)
    local row = self:_row(label, L.buttonH, "Frame")
    local btn = new("TextButton", {
        Name = "Button", Text = "", AutoButtonColor = false, BorderSizePixel = 0, Position = px(0, (L.buttonH - L.fieldH) / 2),
        Size = UDim2.new(1, 0, 0, L.fieldH), BackgroundColor3 = COL.white, BackgroundTransparency = TR.fill,
    }, row)
    corner(btn, L.fieldR)
    textLabel(btn, { Text = label, Kind = "strong", XAlign = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), Name = "Text" })
    local scale = new("UIScale", { Scale = 1 }, btn)
    local hover = Follower.new(0, 16, function(v) btn.BackgroundTransparency = lerp(TR.fill, TR.fillHot, v) end)
    local press = Spring.new(0, 520, 22, function(v) scale.Scale = 1 - 0.04 * v end)
    btn.MouseEnter:Connect(function() hover:to(1) end)
    btn.MouseLeave:Connect(function() hover:to(0) press:to(0) end)
    btn.InputBegan:Connect(function(i) if pressInput(i) then press:to(1) end end)
    btn.InputEnded:Connect(function(i) if pressInput(i) then press:to(0) end end)
    btn.MouseButton1Click:Connect(function() if callback then pcall(callback) end end)
    return btn
end


--------------------------------------------------------------------------------
-- Divider, Label, Input e Image (usados pelas groupboxes do Wyse)
--------------------------------------------------------------------------------
function Card:Divider()
    local row = self:_row("", 13, "Frame")
    frame({ Position = px(0, 6), Size = UDim2.new(1, 0, 0, 1), BackgroundColor3 = COL.white, BackgroundTransparency = TR.line }, row)
    return row
end

function Card:Label(text, wrap)
    local height = 28
    if wrap then
        local ok, v = pcall(function() return TextService:GetTextSize(text, TEXT_SIZE.body, Enum.Font.Gotham, Vector2.new(228, 10000)) end)
        height = (ok and v and v.Y or 16) + 14
    end
    local row = self:_row(text, height, "Frame")
    local l = textLabel(row, { Text = text, Color = COL.muted, Size = UDim2.fromScale(1, 1), Truncate = not wrap })
    if wrap then
        l.TextWrapped = true
        l.TextYAlignment = Enum.TextYAlignment.Top
        l.Position = px(0, 6)
        l.Size = UDim2.new(1, 0, 1, -6)
    end
    return row
end

function Card:Input(label, o)
    o = o or {}
    local win = self.win
    local row = self:_row(label, L.segLabelH + L.fieldH, "Frame")
    local ctrl = self:_register(label, o, { kind = "input", value = o.default or "" })
    textLabel(row, { Text = label, Position = px(0, 0), Size = UDim2.new(1, 0, 0, L.segLabelH), Name = "Label" })
    local box = frame({ Name = "Box", Position = px(0, L.segLabelH), Size = UDim2.new(1, 0, 0, L.fieldH), BackgroundColor3 = COL.white, BackgroundTransparency = TR.fill }, row)
    corner(box, L.fieldR)
    local tb = new("TextBox", {
        Name = "Input", BackgroundTransparency = 1, BorderSizePixel = 0, Position = px(L.fieldPad, 0), Size = UDim2.new(1, -L.fieldPad * 2, 1, 0),
        Text = ctrl.value, PlaceholderText = o.placeholder or "", PlaceholderColor3 = COL.muted, TextColor3 = COL.text,
        TextXAlignment = Enum.TextXAlignment.Left, ClearTextOnFocus = false, ClipsDescendants = true,
    }, box)
    setFont(tb, "body")
    local hover = Follower.new(0, 16, function(v) box.BackgroundTransparency = lerp(TR.fill, TR.fillHot, v) end)
    tb.Focused:Connect(function() hover:to(1) end)
    tb.FocusLost:Connect(function(enter)
        hover:to(0)
        ctrl:Set(tb.Text) -- confirma mesmo se o usuario clicou fora sem apertar Enter
    end)
    tb:GetPropertyChangedSignal("Text"):Connect(function()
        if o.numeric then
            local clean = tb.Text:gsub("%D", "")
            if clean ~= tb.Text then tb.Text = clean end
        end
        if o.finished == false then ctrl:Set(tb.Text) end
    end)
    ctrl.textbox = tb
    function ctrl:Get() return self.value end
    function ctrl:Set(v, silent)
        v = tostring(v or "")
        tb.Text = v
        if v == self.value then return end
        self.value = v
        if not silent then fire(self, v) end
    end
    ctrl.serialize = function() return ctrl.value end
    ctrl.deserialize = function(v) if type(v) == "string" then ctrl:Set(v, true) end end
    return ctrl
end

function Card:Image(o)
    o = o or {}
    local height = o.height or 140
    local row = self:_row("image", height + 6, "Frame")
    local box = frame({ Name = "ImageBox", Position = px(0, 3), Size = UDim2.new(1, 0, 0, height), BackgroundColor3 = COL.white, BackgroundTransparency = TR.fill, ClipsDescendants = true }, row)
    corner(box, L.fieldR)
    local img = new("ImageLabel", { BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1), Image = o.image or "", ScaleType = o.fit and Enum.ScaleType.Fit or Enum.ScaleType.Crop }, box)
    local ctrl = { image = img, frame = row }
    function ctrl:SetImage(id) img.Image = id or "" end
    return ctrl
end

-- Viewport 3D (preview de personagem): gira devagar em volta do modelo
function Card:Viewport(o)
    o = o or {}
    local win = self.win
    local height = o.height or 200
    local row = self:_row("viewport", height + 6, "Frame")
    local box = frame({ Name = "ViewportBox", Position = px(0, 3), Size = UDim2.new(1, 0, 0, height), BackgroundColor3 = COL.white, BackgroundTransparency = TR.fill, ClipsDescendants = true }, row)
    corner(box, L.fieldR)
    local vp = new("ViewportFrame", {
        Name = "Viewport", BackgroundTransparency = 1, BorderSizePixel = 0, Size = UDim2.fromScale(1, 1),
        Ambient = Color3.fromRGB(190, 190, 190), LightColor = Color3.fromRGB(255, 255, 255), ZIndex = 2,
    }, box)
    local cam = new("Camera", { FieldOfView = 40 }, vp)
    vp.CurrentCamera = cam
    local label = textLabel(box, { Text = o.placeholder or "", Color = COL.muted, XAlign = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), ZIndex = 3, Name = "Hint" })
    local ctrl = { viewport = vp, camera = cam, frame = row, model = nil, angle = 0, center = nil, dist = 8 }
    function ctrl:SetText(text)
        label.Text = text or ""
        label.Visible = self.model == nil or (text ~= nil and text ~= "")
    end
    function ctrl:SetModel(model)
        if self.model then pcall(function() self.model:Destroy() end) end
        self.model = model
        if not model then
            label.Visible = true
            return
        end
        model.Parent = vp
        label.Visible = false
        pcall(function()
            -- enquadra só o corpo: acessório/cabelo não infla a caixa
            local min, max
            for _, d in ipairs(model:GetDescendants()) do
                if d:IsA("BasePart") and not (d.Parent and d.Parent:IsA("Accoutrement")) then
                    local p, h = d.Position, d.Size * 0.5
                    local lo, hi = p - h, p + h
                    if min then
                        min = Vector3.new(math.min(min.X, lo.X), math.min(min.Y, lo.Y), math.min(min.Z, lo.Z))
                        max = Vector3.new(math.max(max.X, hi.X), math.max(max.Y, hi.Y), math.max(max.Z, hi.Z))
                    else
                        min, max = lo, hi
                    end
                end
            end
            if min and max then
                local size = max - min
                self.center = (min + max) * 0.5
                self.dist = math.clamp(math.max(size.Y, size.X, size.Z) * 1.5 + 2, 6, 22)
            else
                local cf, size = model:GetBoundingBox()
                self.center = cf.Position
                self.dist = math.clamp(math.max(size.Y, size.X) * 1.5 + 2, 6, 22)
            end
        end)
        pcall(self.Step, self, 0)
    end
    function ctrl:Step(dt)
        if not self.model or not self.center then return end
        self.angle = self.angle + dt * 0.9
        local c = self.center
        local eye = c + Vector3.new(math.sin(self.angle) * self.dist, self.dist * 0.12, math.cos(self.angle) * self.dist)
        cam.CFrame = CFrame.lookAt(eye, c)
    end
    win.conns[#win.conns + 1] = RunService.RenderStepped:Connect(function(dt)
        if win.open and row.Visible then pcall(ctrl.Step, ctrl, dt) end
    end)
    return ctrl
end

--------------------------------------------------------------------------------
-- aba Settings (settings_page.cpp)
--------------------------------------------------------------------------------
function Sirocco:_buildSettings()
    local tab = self.settingsTab
    local menu = tab:Card("Menu", "Section description", { side = "left" })
    local key = menu:Keybind("Menu key", { default = self.menuKey, stateless = true, flag = "sirocco:menu_key" })
    key.onBind = function(k) self.menuKey = k end
    menu:Slider("UI scale", { min = 50, max = 150, default = clamp(round(self.dpi * 100), 50, 150), step = 5, format = "%.0f%%", flag = "sirocco:scale", callback = function(v) self:SetScale(v / 100) end })

    local look = tab:Card("Look", "Section description", { side = "right" })
    look:Color("Accent color", { default = self.accent, opacity = false, flag = "sirocco:accent", callback = function(c) self:SetAccent(c) end })
    look:Slider("Glass opacity", { min = 40, max = 100, default = self.opacity, format = "%.0f%%", flag = "sirocco:opacity", callback = function(v) self:SetOpacity(v) end })
end

--------------------------------------------------------------------------------
-- aba Configs (configs_page.cpp + config_service.cpp): salva/carrega estado dos controles em JSON
--------------------------------------------------------------------------------
local CONFIG_DIR = "Sirocco/configs"

local ConfigStore = {}
ConfigStore.__index = ConfigStore

function ConfigStore.new()
    local s = setmetatable({ memory = {}, fs = false }, ConfigStore)
    s.fs = (writefile and readfile and listfiles and isfolder and makefolder) and true or false
    if s.fs then
        pcall(function()
            if not isfolder("Sirocco") then makefolder("Sirocco") end
            if not isfolder(CONFIG_DIR) then makefolder(CONFIG_DIR) end
        end)
    end
    return s
end

function ConfigStore:list()
    local names = {}
    if self.fs then
        local ok, files = pcall(listfiles, CONFIG_DIR)
        if ok and type(files) == "table" then
            for _, path in ipairs(files) do
                local name = tostring(path):match("([^/\\]+)%.json$")
                if name then names[#names + 1] = name end
            end
        end
    else
        for name in pairs(self.memory) do names[#names + 1] = name end
    end
    table.sort(names, function(a, b) return a:lower() < b:lower() end)
    return names
end

function ConfigStore:write(name, data)
    local json = HttpService:JSONEncode(data)
    if self.fs then
        local ok = pcall(writefile, CONFIG_DIR .. "/" .. name .. ".json", json)
        return ok
    end
    self.memory[name] = json
    return true
end

function ConfigStore:read(name)
    local json
    if self.fs then
        local ok, res = pcall(readfile, CONFIG_DIR .. "/" .. name .. ".json")
        if ok then json = res end
    else
        json = self.memory[name]
    end
    if not json then return nil end
    local ok, data = pcall(HttpService.JSONDecode, HttpService, json)
    return ok and data or nil
end

function ConfigStore:remove(name)
    if self.fs then
        pcall(function() if delfile then delfile(CONFIG_DIR .. "/" .. name .. ".json") end end)
    else
        self.memory[name] = nil
    end
end

function Sirocco:CaptureConfig()
    local data = {}
    for id, ctrl in pairs(self.flags) do
        if ctrl.serialize and not id:find("^sirocco:menu") then
            local ok, v = pcall(ctrl.serialize)
            if ok then data[id] = v end
        end
    end
    return data
end

-- depois de carregar uma config, dispara o callback de cada controle (quem usa a lib depende deles)
local function refire(ctrl)
    local k = ctrl.kind
    if k == "checkbox" then
        if ctrl.onColor and ctrl.color then pcall(ctrl.onColor, ctrl.color, ctrl.alpha) end
        fire(ctrl, ctrl.value, ctrl.color, ctrl.alpha)
    elseif k == "slider" or k == "input" then fire(ctrl, ctrl.value)
    elseif k == "dropdown" then fire(ctrl, ctrl.index, ctrl.items[ctrl.index])
    elseif k == "multi" then fire(ctrl, ctrl.picked)
    elseif k == "color" then fire(ctrl, ctrl.color, ctrl.alpha)
    elseif k == "keybind" then fire(ctrl, ctrl:IsActive())
    elseif k == "card" then fire(ctrl, ctrl:Get())
    end
end

function Sirocco:ApplyConfig(data, silent)
    for id, v in pairs(data or {}) do
        local ctrl = self.flags[id]
        if ctrl and ctrl.deserialize then
            local ok = pcall(ctrl.deserialize, v)
            if ok and not silent then pcall(refire, ctrl) end
        end
    end
end

function Sirocco:ConfigsTab()
    local win = self
    local store = ConfigStore.new()
    local tab = self:Tab("Configs", "configs")
    local bar = tab:_reserveTop(L.fieldH)
    tab.left.Size = UDim2.new(1, 0, 0, 0)
    tab.right.Visible = false

    local loaded = nil
    local autoSave = false
    local rowsByName = {}
    local rebuild

    local function saveCurrent()
        if loaded then store:write(loaded, win:CaptureConfig()) end
    end
    local saveStamp = 0
    win.onChange = function()
        if not (autoSave and loaded) then return end
        saveStamp = saveStamp + 1
        local mine = saveStamp
        task.delay(0.6, function() if mine == saveStamp then saveCurrent() end end)
    end

    -- toolbar: [Create Config][pasta][Auto-Save]
    local autoW, folderW = 132, L.fieldH
    local function barButton(x, w, name)
        local b = new("TextButton", {
            Name = name, Text = "", AutoButtonColor = false, BorderSizePixel = 0, Position = px(x, 0), Size = px(w, L.fieldH),
            BackgroundColor3 = COL.white, BackgroundTransparency = TR.fill,
        }, bar)
        corner(b, L.fieldR)
        local hv = Follower.new(0, 16, function(v) b.BackgroundTransparency = lerp(TR.fill, TR.fillHot, v) end)
        b.MouseEnter:Connect(function() hv:to(1) end)
        b.MouseLeave:Connect(function() hv:to(0) end)
        return b
    end
    local createW = PAGE_W - autoW - folderW - L.toolbarGap * 2
    local create = barButton(0, createW, "Create")
    textLabel(create, { Text = "Create Config", Kind = "strong", XAlign = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1) })
    local folder = barButton(createW + L.toolbarGap, folderW, "Folder")
    if self.assets.configs then
        new("ImageLabel", { BackgroundTransparency = 1, Image = self.assets.configs, ImageColor3 = COL.soft, Size = px(18, 18), Position = px(9, 9) }, folder)
    else
        textLabel(folder, { Text = "F", XAlign = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1) })
    end
    self:Tooltip(folder, "Open the configs folder")
    folder.MouseButton1Click:Connect(function()
        self:Notify(store.fs and ("Pasta: workspace/" .. CONFIG_DIR) or "Sem acesso a arquivos neste executor")
    end)

    local auto = barButton(createW + folderW + L.toolbarGap * 2, autoW, "AutoSave")
    local autoSw = newSwitch(auto, 0, (L.fieldH - L.switchH) / 2, function() return win.accent end)
    autoSw.root.AnchorPoint = Vector2.new(1, 0)
    autoSw.root.Position = UDim2.new(1, -8, 0, (L.fieldH - L.switchH) / 2)
    textLabel(auto, { Text = "Auto-Save", Color = COL.soft, Position = px(12, 0), Size = px(80, L.fieldH) })
    local autoOn = Follower.new(0, 16, function(v) autoSw:setOn(v) end)
    self:_accentUser(function() autoSw:paint() end)
    auto.MouseButton1Click:Connect(function()
        autoSave = not autoSave
        autoSw:set(autoSave, 0)
        autoOn:to(autoSave and 1 or 0)
    end)
    self:Tooltip(auto, "Saves every change")

    -- lista
    local function uniqueName(base)
        local names, taken = store:list(), {}
        for _, n in ipairs(names) do taken[n] = true end
        if not taken[base] then return base end
        local i = 2
        while taken[base .. " " .. i] do i = i + 1 end
        return base .. " " .. i
    end

    local emptyText = textLabel(tab.left, { Text = "No configs yet", Color = COL.muted, XAlign = Enum.TextXAlignment.Center, Size = UDim2.new(1, 0, 0, 120), Name = "Empty" })

    local function buildRow(name, index)
        local row = frame({ Name = name, Size = UDim2.new(1, 0, 0, L.configRowH), BackgroundColor3 = COL.black, BackgroundTransparency = TR.card, LayoutOrder = index }, tab.left)
        corner(row, L.cardR)
        local rs = stroke(row, COL.white, TR.line, 1)
        local label = textLabel(row, { Text = name, Color = COL.soft, Position = px(16, 0), Size = UDim2.new(1, -140, 1, 0) })
        local onF = Follower.new(loaded == name and 1 or 0, 16, function(v)
            row.BackgroundColor3 = mixColor(COL.black, COL.white, v)
            row.BackgroundTransparency = lerp(TR.card, TR.fillHot, v)
            rs.Transparency = lerp(TR.line, TR.edge, v)
            label.TextColor3 = mixColor(COL.soft, COL.text, v)
        end)
        row:SetAttribute("on", 0)
        rowsByName[name] = { frame = row, onF = onF }

        local function iconBtn(xRight, assetKey, fallback, tip)
            local b = new("TextButton", {
                Text = "", AutoButtonColor = false, BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0.5),
                Position = UDim2.new(1, -xRight, 0.5, 0), Size = px(L.rowBtn, L.rowBtn), BackgroundColor3 = COL.white, BackgroundTransparency = 1,
            }, row)
            corner(b, L.fieldR)
            local img
            if assetKey and win.assets[assetKey] then
                img = new("ImageLabel", { BackgroundTransparency = 1, Image = win.assets[assetKey], ImageColor3 = COL.soft, Size = px(16, 16), Position = px(7, 7) }, b)
            else
                img = textLabel(b, { Text = fallback, XAlign = Enum.TextXAlignment.Center, Size = UDim2.fromScale(1, 1), Color = COL.soft })
            end
            local hv = Follower.new(0, 16, function(v)
                b.BackgroundTransparency = 1 - (1 - TR.fill) * v
                local c = mixColor(COL.soft, COL.text, v)
                if assetKey and win.assets[assetKey] then img.ImageColor3 = c else img.TextColor3 = c end
            end)
            b.MouseEnter:Connect(function() hv:to(1) end)
            b.MouseLeave:Connect(function() hv:to(0) end)
            if tip then win:Tooltip(b, tip) end
            return b, hv
        end

        local more, moreHv = nil, nil
        more = new("TextButton", { Text = "", AutoButtonColor = false, BorderSizePixel = 0, AnchorPoint = Vector2.new(1, 0.5), Position = UDim2.new(1, -10, 0.5, 0), Size = px(L.rowBtn, L.rowBtn), BackgroundColor3 = COL.white, BackgroundTransparency = 1 }, row)
        corner(more, L.fieldR)
        local dots = {}
        for i = -1, 1 do dots[#dots + 1] = circle(more, COL.soft, 3.6) end
        moreHv = Follower.new(0, 16, function(v)
            more.BackgroundTransparency = 1 - (1 - TR.fill) * v
            for i, d in ipairs(dots) do
                d.Position = px(L.rowBtn / 2 + (5 + v) * (i - 2), L.rowBtn / 2)
                d.BackgroundColor3 = mixColor(COL.soft, COL.text, v)
            end
        end)
        more.MouseEnter:Connect(function() moreHv:to(1) end)
        more.MouseLeave:Connect(function() moreHv:to(0) end)
        win:Tooltip(more, "More")

        local saveB = iconBtn(10 + L.rowBtn + 4, "save", "S", "Save")
        local loadB = iconBtn(10 + (L.rowBtn + 4) * 2, "load", "L", "Load")
        saveB.MouseButton1Click:Connect(function()
            store:write(name, win:CaptureConfig())
            win:Notify("Config salva: " .. name)
        end)
        loadB.MouseButton1Click:Connect(function()
            local data = store:read(name)
            if not data then win:Notify("Falha ao carregar " .. name) return end
            win:ApplyConfig(data)
            loaded = name
            for n, r in pairs(rowsByName) do r.onF:to(n == name and 1 or 0) end
            win:Notify("Config carregada: " .. name)
        end)

        local function startRename()
            label.Visible = false
            local box = new("TextBox", {
                Text = name, BackgroundColor3 = COL.white, BackgroundTransparency = TR.fill, BorderSizePixel = 0,
                Position = px(10, (L.configRowH - L.fieldH) / 2), Size = px(260, L.fieldH), TextColor3 = COL.text, ClearTextOnFocus = false,
                TextXAlignment = Enum.TextXAlignment.Left, ZIndex = 5,
            }, row)
            setFont(box, "body")
            corner(box, L.fieldR)
            padding(box, 0, 0, 0, 12)
            box:CaptureFocus()
            box.FocusLost:Connect(function(enter)
                local new_ = box.Text:gsub("[^%w _%-]", ""):gsub("^%s+", ""):gsub("%s+$", "")
                box:Destroy()
                if enter and new_ ~= "" and new_ ~= name then
                    local data = store:read(name) or win:CaptureConfig()
                    store:remove(name)
                    local final = uniqueName(new_)
                    store:write(final, data)
                    if loaded == name then loaded = final end
                    win:Notify("Renomeada para " .. final)
                end
                rebuild()
            end)
        end
        more.MouseButton1Click:Connect(function()
            win:_openRowMenu(more, more, { "Rename", "Duplicate", "Delete" }, function(i)
                if i == 1 then startRename()
                elseif i == 2 then
                    local copy = uniqueName(name .. " copy")
                    store:write(copy, store:read(name) or win:CaptureConfig())
                    win:Notify("Duplicada: " .. copy)
                    rebuild()
                else
                    store:remove(name)
                    if loaded == name then loaded = nil end
                    win:Notify("Removida: " .. name)
                    rebuild()
                end
            end)
        end)
        return row
    end

    rebuild = function()
        for _, r in pairs(rowsByName) do r.frame:Destroy() end
        rowsByName = {}
        tab.cards = {}
        local names = store:list()
        emptyText.Visible = #names == 0
        for i, n in ipairs(names) do
            buildRow(n, i)
            -- registra para a busca
            tab.cards[#tab.cards + 1] = { title = n, rowList = {}, frame = rowsByName[n].frame }
        end
        emptyText.LayoutOrder = 0
    end

    create.MouseButton1Click:Connect(function()
        local name = uniqueName("Config")
        store:write(name, win:CaptureConfig())
        loaded = name
        win:Notify("Config criada: " .. name)
        rebuild()
        for n, r in pairs(rowsByName) do r.onF:snap(n == name and 1 or 0) end
    end)
    rebuild()
    tab.store = store
    return tab
end

--------------------------------------------------------------------------------
-- Camada de compatibilidade com a API do Obsidian: o script Wyse chama
-- Library:CreateWindow / AddTab / AddLeftGroupbox / AddToggle ... e tudo vira UI Sirocco.
-- Options[idx] / Toggles[idx] mantem .Value, :SetValue(), :OnChanged() como no Obsidian.
--------------------------------------------------------------------------------
local GROUP_DESC = {
    Bigfoot = "Reach settings", ["Reach Ball"] = "Hitbox on the ball", Visualizer = "Reach hitbox preview", ["Ball ESP"] = "Highlight the ball", ["Ball Trail"] = "Trail behind the ball", ["Ball Predict"] = "Predicted ball trajectory", ["Curve Detector"] = "Ball spin and curve direction",
    Humanoid = "Walk speed", Movement = "Jump and fly", Autoguard = "Follow and predict", Boosters = "Performance",
    ["Auto Leg"] = "Switch foot by ball side", Environment = "World and players", ["Char Skin"] = "Copy a player look", Skybox = "Custom sky and preview",
    Character = "Quick actions", Utility = "Misc tools", Menu = "Interface options",
    ["Auto Parry"] = "Parry when the ball is close", ["Parry Type"] = "Remote or keypress", ["Auto Spam"] = "Spam parry in clashes",
    ["Manual Spam"] = "On-screen spam button", ["Usage Effects"] = "Flash and counters", ["Ball Trail"] = "Trail behind the ball",
    ["Player Trail"] = "Trail behind you", ["Ball Colour"] = "Ball tint and rainbow", ["Ball Statistic"] = "Speed and peak panel",
    ["Skin Changer"] = "Sword skin", Render = "No render and anti-lag", Detections = "Skip wasted parries", Immortality = "Server desync",
    ["HUD and Alerts"] = "Overlay and warnings", Hotkeys = "Toggle from the keyboard",
}

local function keyFromName(n)
    if typeof(n) == "EnumItem" then return n end
    if type(n) ~= "string" or n == "" or n == "None" then return nil end
    local ok, k = pcall(function() return Enum.KeyCode[n] end)
    if ok and k then return k end
    return nil
end

function Sirocco.Obsidian()
    local Library = {
        Options = {}, Toggles = {}, Theme = {}, KeybindFrame = { Visible = false },
        ForceCheckbox = false, ShowToggleFrameInKeybinds = true, ShowCustomCursor = true, NotifySide = "Right",
    }
    -- ScreenGui vazio de proposito: o script recolore "tudo que parece accent" nesse gui e isso brigaria com a Sirocco
    Library.ScreenGui = Instance.new("ScreenGui")
    local win
    local Options, Toggles = Library.Options, Library.Toggles

    local function hook(obj, ctrl, userCb, conv)
        obj._changed = {}
        function obj:OnChanged(fn) table.insert(self._changed, fn) return { Disconnect = function() end } end
        ctrl.callback = function(...)
            local v = conv(...)
            obj.Value = v
            if userCb then
                local ok, err = pcall(userCb, v)
                if not ok then warn("[Wyse] erro no callback de '" .. tostring(ctrl.flag) .. "': " .. tostring(err)) end
            end
            for _, f in ipairs(obj._changed) do pcall(f, v) end
        end
    end

    local Group = {}
    Group.__index = Group

    local function addKeyPicker(group, idx, ko, toggleObj)
        ko = ko or {}
        if ko.NoUI then
            local stub = { Value = ko.Default or "None", Mode = ko.Mode or "Toggle", Type = "KeyPicker" }
            function stub:SetValue(v) if type(v) == "table" then self.Value, self.Mode = v[1] or self.Value, v[2] or self.Mode else self.Value = v end end
            function stub:GetState() return false end
            function stub:OnChanged() end
            function stub:OnClick() end
            Options[idx] = stub
            return toggleObj or group
        end
        local sync = toggleObj and ko.SyncToggleState and toggleObj.ctrl or nil
        local ctrl = group.card:Keybind(ko.Text or idx, { default = keyFromName(ko.Default), mode = ko.Mode or "Toggle", sync = sync, flag = idx })
        local obj = { Value = ko.Default or "None", Mode = ko.Mode or "Toggle", Type = "KeyPicker", ctrl = ctrl, _clicks = {} }
        hook(obj, ctrl, nil, function(state) return state end)
        local base = ctrl.callback
        ctrl.callback = function(state)
            base(state)
            obj.Value = ctrl.key and ctrl.key.Name or "None" -- Value sempre e o nome da tecla (nao o estado)
            for _, f in ipairs(obj._clicks) do pcall(f, state) end
        end
        -- seletor de modo visivel (antes so existia no clique direito da tecla); NoModeSelector = true esconde
        local modeCtrl
        if not ko.NoModeSelector then
            modeCtrl = group.card:Dropdown("Modo da tecla", { items = { "Hold", "Toggle" }, default = (ko.Mode == "Hold") and 1 or 2, flag = idx .. "_Mode" })
            modeCtrl.callback = function(_, name)
                ctrl:SetMode(name)
                obj.Mode = name
            end
        end
        local origSetMode = ctrl.SetMode
        function ctrl:SetMode(m)
            origSetMode(self, m)
            if modeCtrl then modeCtrl:Set(m, true) end
        end
        function obj:GetState() return ctrl:IsActive() end
        function obj:OnClick(fn) table.insert(self._clicks, fn) end
        function obj:SetValue(v)
            if type(v) == "table" then
                local k = keyFromName(v[1])
                ctrl:Set({ key = k, mode = v[2] }, true)
                self.Value, self.Mode = v[1] or "None", v[2] or self.Mode
            end
        end
        Options[idx] = obj
        return toggleObj or group
    end

    function Group:AddToggle(idx, o)
        o = o or {}
        local ctrl = self.card:Checkbox(o.Text or idx, { default = o.Default == true, flag = idx })
        local row = self.card.rowList[#self.card.rowList]
        local obj = { Value = ctrl:Get(), Type = "Toggle", ctrl = ctrl, group = self, _colors = 0 }
        hook(obj, ctrl, o.Callback, function(v) return v end)
        function obj:SetValue(v) ctrl:Set(v) end
        function obj:AddKeyPicker(kidx, ko) return addKeyPicker(self.group, kidx, ko, self) end
        function obj:AddColorPicker(cidx, co)
            co = co or {}
            local default = co.Default or Color3.new(1, 1, 1)
            local cobj = { Value = default, Transparency = co.Transparency or 0, Type = "ColorPicker" }
            local function onColor(c, a)
                cobj.Value, cobj.Transparency = c, 1 - a
                if co.Callback then
                    local ok, err = pcall(co.Callback, c, 1 - a)
                    if not ok then warn("[Wyse] erro no callback de '" .. cidx .. "': " .. tostring(err)) end
                end
                for _, f in ipairs(cobj._changed) do pcall(f, c) end
            end
            cobj._changed = {}
            function cobj:OnChanged(fn) table.insert(self._changed, fn) end
            if self._colors == 0 then
                ctrl:AttachColor(default, 1 - cobj.Transparency, onColor)
                function cobj:SetValueRGB(c) ctrl:SetColor(c) onColor(c, ctrl.alpha) end
            else
                -- segunda cor no mesmo toggle: vira uma linha propria com o titulo da cor
                local cc = self.group.card:Color(co.Title or cidx, { default = default, alpha = 1 - cobj.Transparency, flag = cidx })
                cc.callback = function(c, a) onColor(c, a) end
                function cobj:SetValueRGB(c) cc:Set(c) end
            end
            function cobj:SetValue(c) if typeof(c) == "Color3" then self:SetValueRGB(c) end end
            self._colors = self._colors + 1
            Options[cidx] = cobj
            return self
        end
        if o.Tooltip then pcall(function() win:Tooltip(row.frame, o.Tooltip) end) end
        Toggles[idx] = obj
        return obj
    end

    function Group:AddSlider(idx, o)
        o = o or {}
        local decimals = math.min(o.Rounding or 0, 2)
        if (o.Rounding or 0) > 2 then decimals = 0 end
        local ctrl = self.card:Slider(o.Text or idx, {
            min = o.Min or 0, max = o.Max or 100, default = o.Default, step = 10 ^ -decimals, format = "%." .. decimals .. "f", flag = idx,
        })
        local obj = { Value = ctrl:Get(), Type = "Slider", ctrl = ctrl, Min = o.Min, Max = o.Max }
        hook(obj, ctrl, o.Callback, function(v) return v end)
        function obj:SetValue(v) ctrl:Set(v) end
        if o.Tooltip then pcall(function() win:Tooltip(self.card.rowList[#self.card.rowList].frame, o.Tooltip) end) end
        Options[idx] = obj
        return obj
    end

    function Group:AddDropdown(idx, o)
        o = o or {}
        local items = o.Values or {}
        local ctrl = self.card:Dropdown(o.Text or idx, { items = items, default = o.Default or 1, flag = idx })
        local obj = { Value = items[ctrl:Get()], Type = "Dropdown", ctrl = ctrl, Values = items }
        hook(obj, ctrl, o.Callback, function(_, name) return name end)
        function obj:SetValue(v) ctrl:Set(v) end
        function obj:SetValues() end
        Options[idx] = obj
        return obj
    end

    function Group:AddInput(idx, o)
        o = o or {}
        local ctrl = self.card:Input(o.Text or idx, { default = o.Default or "", placeholder = o.Placeholder, numeric = o.Numeric, finished = o.Finished ~= false, flag = idx })
        local obj = { Value = ctrl:Get(), Type = "Input", ctrl = ctrl }
        hook(obj, ctrl, o.Callback, function(v) return v end)
        function obj:SetValue(v) ctrl:Set(v) end
        -- Value acompanha o que esta digitado (mesmo antes de confirmar), o callback continua so no Enter/ao sair do campo
        if ctrl.textbox then
            ctrl.textbox:GetPropertyChangedSignal("Text"):Connect(function() obj.Value = ctrl.textbox.Text end)
        end
        Options[idx] = obj
        return obj
    end

    function Group:AddButton(a, b)
        local o
    if type(a) == "table" then o = a
    elseif type(b) == "table" then o = b            -- AddButton(idx, { Text, Func, DoubleClick })
    else o = { Text = a, Func = b } end
        local text = o.Text or "Button"
        local last = -math.huge
        self.card:Button(text, function()
            if o.DoubleClick then
                if os.clock() - last > 2 then
                    last = os.clock()
                    win:Notify(text .. ": clique de novo para confirmar")
                    return
                end
                last = -math.huge
            end
            if o.Func then o.Func() end
        end)
        return self
    end

    function Group:AddViewport(idx, o)
        o = o or {}
        local ctrl = self.card:Viewport({ height = o.Height or 200, placeholder = o.Placeholder })
        Options[idx] = ctrl
        return ctrl
    end

    function Group:AddDivider() self.card:Divider() return self end

    function Group:AddLabel(text, wrap)
        local card = self.card
        local row = card:Label(text, wrap == true)
        local lbl = { group = self, text = text, entry = card.rowList[#card.rowList] }
        -- o seletor (tecla/cor) ocupa a linha do proprio label, entao a linha de texto sai
        function lbl:_dropRow()
            if not self.entry then return end
            for i, e in ipairs(card.rowList) do
                if e == self.entry then table.remove(card.rowList, i) break end
            end
            pcall(function() self.entry.frame:Destroy() end)
            self.entry = nil
        end
        function lbl:AddKeyPicker(idx, ko)
            ko = ko or {}
            ko.Text = ko.Text or self.text
            if not ko.NoUI then self:_dropRow() end
            addKeyPicker(self.group, idx, ko, nil)
            return self
        end
        function lbl:AddColorPicker(cidx, co)
            co = co or {}
            local default = co.Default or Color3.new(1, 1, 1)
            local cobj = { Value = default, Transparency = co.Transparency or 0, Type = "ColorPicker", _changed = {} }
            self:_dropRow()
            local cc = card:Color(co.Title or self.text, { default = default, alpha = 1 - cobj.Transparency, opacity = co.Transparency ~= nil, flag = cidx })
            cc.callback = function(c, a)
                cobj.Value, cobj.Transparency = c, 1 - a
                if co.Callback then
                    local ok, err = pcall(co.Callback, c, 1 - a)
                    if not ok then warn("[Sirocco] erro no callback de '" .. tostring(cidx) .. "': " .. tostring(err)) end
                end
                for _, f in ipairs(cobj._changed) do pcall(f, c) end
            end
            function cobj:OnChanged(fn) table.insert(self._changed, fn) end
            function cobj:SetValueRGB(c) cc:Set(c) end
            function cobj:SetValue(c) if typeof(c) == "Color3" then cc:Set(c) end end
            Options[cidx] = cobj
            return self
        end
        function lbl:SetText(t)
            self.text = tostring(t)
            local tl = row:FindFirstChildOfClass("TextLabel")
            if tl then tl.Text = self.text end
        end
        return lbl
    end

    function Group:AddImage(idx, o)
        o = o or {}
        local ctrl = self.card:Image({ height = o.Height or 140, image = o.Image, fit = true })
        Options[idx] = ctrl
        return ctrl
    end

    local TabObj = {}
    TabObj.__index = TabObj
    local function newGroup(tab, name, side)
        return setmetatable({ card = tab.tab:Card(name, GROUP_DESC[name] or "", { side = side }) }, Group)
    end
    function TabObj:AddLeftGroupbox(name) return newGroup(self, name, "left") end
    function TabObj:AddRightGroupbox(name) return newGroup(self, name, "right") end

    local Window = {}
    function Window:AddTab(name, icon) return setmetatable({ tab = win:Tab(name, icon) }, TabObj) end
    function Window:Toggle() end
    function Window:SetFooter() end

    function Library:CreateWindow(opts)
        opts = opts or {}
        local title = opts.Title or "sirocco"
        local key = (typeof(opts.ToggleKeybind) == "EnumItem") and opts.ToggleKeybind or Enum.KeyCode.RightShift
        win = Sirocco.new({ name = string.lower(title), accentFrom = opts.AccentFrom or math.max(1, math.floor(#title / 2)), menuKey = key, interfaceName = "Interface" })
        self.Window, self.Sirocco = Window, win
        return Window
    end
    function Library:Notify(o)
        if not win then return end
        if type(o) == "string" then win:Toast(o, 4) return end
        o = o or {}
        local text = (o.Title or "") .. ((o.Title and o.Description) and ": " or "") .. (o.Description or "")
        win:Toast(text, tonumber(o.Time) or 4)
    end
    function Library:SetNotifySide(side) self.NotifySide = side end
    function Library:SetDPIScale(n) if win and tonumber(n) then win:SetScale(tonumber(n) / 100) end end
    function Library:Unload() if win then win:Unload() end end
    return Library
end

return Sirocco