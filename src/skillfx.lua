-- Hero skill effects (Commander Arena and Commander Craft share the skill code): beams, lightning,
-- frost, curses, shockwave rings, light pillars, cyclones and warning zones. Drawn bold, with
-- additive glow, so a skill reads at a glance in a crowded fight. Cheap: a few dozen shapes each.
local F = {}
local lg = love.graphics

local function glowOn() lg.setBlendMode("add") end
local function glowOff() lg.setBlendMode("alpha") end

-- a steady pseudo-random number per effect, so sparks don't flicker frame to frame
local function rnd(fx, i)
  local s = math.sin((fx.x * 12.9898 + fx.y * 78.233 + i * 37.719)) * 43758.5453
  return s - math.floor(s)
end

local function beam(fx, k)
  local c = fx.color or { 1, 0.9, 0.6 }
  local a = 1 - k
  local w = (fx.size or 4) * (1 - k * 0.4)
  glowOn()
  for i, m in ipairs({ 4.5, 2.6, 1.4 }) do
    lg.setColor(c[1], c[2], c[3], (0.14 + 0.14 * i) * a)
    lg.setLineWidth(w * m + 4)
    lg.line(fx.x, fx.y, fx.x2, fx.y2)
  end
  lg.setColor(1, 1, 1, 0.9 * a)
  lg.setLineWidth(math.max(1.5, w * 0.45))
  lg.line(fx.x, fx.y, fx.x2, fx.y2)
  -- flares where it leaves and where it lands
  lg.setColor(c[1], c[2], c[3], 0.55 * a)
  lg.circle("fill", fx.x, fx.y, w * 2 + 6)
  lg.circle("fill", fx.x2, fx.y2, w * 3 + 10 * (1 - k))
  lg.setColor(1, 1, 1, 0.8 * a)
  lg.circle("fill", fx.x2, fx.y2, w * 1.2 + 3)
  glowOff()
end

local function zig(fx, x1, y1, x2, y2, segs, amp, seed)
  local pts = { x1, y1 }
  for i = 1, segs - 1 do
    local t = i / segs
    pts[#pts + 1] = x1 + (x2 - x1) * t + (math.random() - 0.5) * amp
    pts[#pts + 1] = y1 + (y2 - y1) * t + (math.random() - 0.5) * amp
  end
  pts[#pts + 1] = x2; pts[#pts + 1] = y2
  return pts
end

local function bolt(fx, k)
  local c = fx.color or { 0.7, 0.85, 1 }
  local a = 1 - k
  local pts = zig(fx, fx.x, fx.y, fx.x2, fx.y2, 8, 26)
  glowOn()
  lg.setColor(c[1], c[2], c[3], 0.35 * a); lg.setLineWidth(11); lg.line(pts)
  lg.setColor(c[1], c[2], c[3], 0.8 * a); lg.setLineWidth(4.5); lg.line(pts)
  lg.setColor(1, 1, 1, 0.95 * a); lg.setLineWidth(1.8); lg.line(pts)
  -- a couple of forks off the main bolt
  for f = 1, 2 do
    local i = 2 * (2 + f * 2) - 1
    local bx, by = pts[i], pts[i + 1]
    if bx then
      local ang = math.atan2(fx.y2 - fx.y, fx.x2 - fx.x) + (f == 1 and 0.8 or -0.8)
      local fork = zig(fx, bx, by, bx + math.cos(ang) * 40, by + math.sin(ang) * 40, 3, 14)
      lg.setColor(c[1], c[2], c[3], 0.6 * a); lg.setLineWidth(2); lg.line(fork)
    end
  end
  lg.setColor(c[1], c[2], c[3], 0.5 * a); lg.circle("fill", fx.x2, fx.y2, 16 * (1 - k * 0.5))
  lg.setColor(1, 1, 1, 0.8 * a); lg.circle("fill", fx.x2, fx.y2, 6)
  glowOff()
end

local function frost(fx, k)
  local R = fx.size
  local a = 1 - k
  local r = R * (0.55 + 0.45 * math.min(1, k * 2.5))
  lg.setColor(0.55, 0.85, 1, 0.28 * a); lg.circle("fill", fx.x, fx.y, r)
  glowOn()
  lg.setColor(0.6, 0.9, 1, 0.35 * a); lg.circle("fill", fx.x, fx.y, r * 0.5)
  glowOff()
  -- ice shards radiating out
  local n = 10
  for i = 0, n - 1 do
    local ang = i * math.pi * 2 / n + rnd(fx, i) * 0.4
    local len = r * (0.55 + 0.4 * rnd(fx, i + 20))
    local cx, cy = fx.x + math.cos(ang) * len, fx.y + math.sin(ang) * len
    local px, py = -math.sin(ang), math.cos(ang)
    local wdt = 5 + R * 0.03
    lg.setColor(0.85, 0.97, 1, 0.85 * a)
    lg.polygon("fill", fx.x + math.cos(ang) * len * 0.45 + px * wdt, fx.y + math.sin(ang) * len * 0.45 + py * wdt,
      cx + math.cos(ang) * 14, cy + math.sin(ang) * 14,
      fx.x + math.cos(ang) * len * 0.45 - px * wdt, fx.y + math.sin(ang) * len * 0.45 - py * wdt)
  end
  lg.setColor(0.9, 0.98, 1, 0.95 * a); lg.setLineWidth(4); lg.circle("line", fx.x, fx.y, r)
  lg.setColor(1, 1, 1, 0.5 * a); lg.setLineWidth(2); lg.circle("line", fx.x, fx.y, r * 0.8)
  -- drifting snow
  lg.setColor(1, 1, 1, 0.85 * a)
  for i = 0, 13 do
    local ang, d = rnd(fx, i + 40) * math.pi * 2, rnd(fx, i + 60) * r
    lg.circle("fill", fx.x + math.cos(ang) * d, fx.y + math.sin(ang) * d - k * 12, 2.2)
  end
end

local function curse(fx, k, t)
  local R = fx.size
  local a = 1 - k
  local c = fx.color or { 0.75, 0.25, 0.95 }
  lg.setColor(c[1] * 0.6, c[2] * 0.4, c[3] * 0.7, 0.32 * a); lg.circle("fill", fx.x, fx.y, R)
  glowOn()
  lg.setColor(c[1], c[2], c[3], 0.25 * a * (0.6 + 0.4 * math.sin(t * 10))); lg.circle("fill", fx.x, fx.y, R * 0.55)
  glowOff()
  -- a turning ring of runes
  local spin = t * 1.6
  lg.setColor(c[1] + 0.15, c[2] + 0.2, c[3], 0.9 * a); lg.setLineWidth(3)
  lg.circle("line", fx.x, fx.y, R * (1 - 0.2 * k))
  lg.setLineWidth(2.5)
  for i = 0, 7 do
    local ang = spin + i * math.pi / 4
    local rx, ry = fx.x + math.cos(ang) * R * 0.78, fx.y + math.sin(ang) * R * 0.78
    lg.push(); lg.translate(rx, ry); lg.rotate(ang)
    lg.line(-6, -7, 0, 7, 6, -7); lg.line(-4, 0, 4, 0)
    lg.pop()
  end
  -- wisps rising
  for i = 0, 5 do
    local ang, d = rnd(fx, i) * math.pi * 2, rnd(fx, i + 9) * R * 0.8
    local rise = ((k + rnd(fx, i + 3)) % 1) * 40
    lg.setColor(c[1], c[2], c[3], 0.6 * a * (1 - rise / 40))
    lg.circle("fill", fx.x + math.cos(ang) * d, fx.y + math.sin(ang) * d - rise, 4)
  end
end

local function ring(fx, k)
  local c = fx.color or { 1, 0.85, 0.4 }
  local strong = (fx.life or 0.5) >= 0.45 -- a zone's quick ticks stay subtle
  local a = (1 - k) * (strong and 1 or 0.55)
  local R = fx.size
  local r = R * (0.15 + 0.85 * (1 - (1 - k) * (1 - k)))
  -- the swept area fills briefly, then the shockwave rolls out
  lg.setColor(c[1], c[2], c[3], 0.16 * a * (1 - k)); lg.circle("fill", fx.x, fx.y, r)
  glowOn()
  lg.setColor(c[1], c[2], c[3], 0.45 * a); lg.setLineWidth(12 * (1 - k) + 3); lg.circle("line", fx.x, fx.y, r)
  lg.setColor(1, 1, 1, 0.6 * a); lg.setLineWidth(2.5); lg.circle("line", fx.x, fx.y, r)
  glowOff()
  lg.setColor(c[1], c[2], c[3], 0.5 * a); lg.setLineWidth(2); lg.circle("line", fx.x, fx.y, r * 0.65)
  if strong then
    -- sparks thrown outward with the wave
    lg.setLineWidth(2.5)
    local n = R > 200 and 24 or 14
    for i = 0, n - 1 do
      local ang = i * math.pi * 2 / n + rnd(fx, i) * 0.3
      local r1 = r * (0.9 + 0.1 * rnd(fx, i + 5))
      lg.setColor(c[1], c[2], c[3], 0.8 * a)
      lg.line(fx.x + math.cos(ang) * r1, fx.y + math.sin(ang) * r1, fx.x + math.cos(ang) * (r1 + 14), fx.y + math.sin(ang) * (r1 + 14))
    end
  end
end

local function warn(fx, k, t)
  local pulse = 0.5 + 0.5 * math.sin(t * 14)
  local R = fx.size
  lg.setColor(1, 0.25, 0.15, 0.2 + 0.2 * pulse); lg.circle("fill", fx.x, fx.y, R)
  lg.setColor(1, 0.45, 0.25, 0.45); lg.circle("fill", fx.x, fx.y, R * k)
  lg.setColor(1, 0.4, 0.3, 0.95); lg.setLineWidth(3); lg.circle("line", fx.x, fx.y, R)
  lg.setLineWidth(2); lg.circle("line", fx.x, fx.y, R * (1 - k))
  -- a turning dashed outer ring and a target mark
  lg.setLineWidth(4)
  for i = 0, 11 do
    local a1 = i * math.pi / 6 + t * 1.5
    lg.arc("line", "open", fx.x, fx.y, R + 10, a1, a1 + math.pi / 14)
  end
  lg.setLineWidth(3)
  lg.line(fx.x - 22, fx.y, fx.x + 22, fx.y); lg.line(fx.x, fx.y - 22, fx.x, fx.y + 22)
end

local function pillar(fx, k)
  local a = 1 - k
  local w = 34 * (1 - k * 0.6)
  glowOn()
  lg.setColor(1, 0.9, 0.5, 0.25 * a); lg.rectangle("fill", fx.x - w * 1.6, fx.y - 460, w * 3.2, 460)
  lg.setColor(1, 0.95, 0.65, 0.6 * a); lg.rectangle("fill", fx.x - w / 2, fx.y - 460, w, 460)
  lg.setColor(1, 1, 0.9, 0.9 * a); lg.rectangle("fill", fx.x - w / 6, fx.y - 460, w / 3, 460)
  lg.setColor(1, 0.9, 0.5, 0.5 * a); lg.circle("fill", fx.x, fx.y, fx.size * (0.4 + 0.6 * k))
  glowOff()
  lg.setColor(1, 0.95, 0.6, 0.9 * a); lg.setLineWidth(4); lg.circle("line", fx.x, fx.y, fx.size * (0.3 + 0.7 * k))
  -- motes rising
  for i = 0, 9 do
    local d = (rnd(fx, i) - 0.5) * fx.size * 1.2
    local h = ((k * 1.5 + rnd(fx, i + 11)) % 1) * 200
    lg.setColor(1, 0.95, 0.7, 0.8 * a)
    lg.circle("fill", fx.x + d, fx.y - h, 3)
  end
end

local function spin(fx, k, t)
  local col = fx.kind == "whirl" and { 1, 0.5, 0.3 } or (fx.kind == "hammer" and { 1, 0.9, 0.5 } or { 0.6, 0.9, 1 })
  local a = 1 - k
  local R = fx.size * 0.85
  lg.setColor(col[1], col[2], col[3], 0.12 * a); lg.circle("fill", fx.x, fx.y, R)
  glowOn()
  local a0 = t * 10
  for layer = 1, 3 do
    local rr = R * (0.45 + layer * 0.2)
    lg.setColor(col[1], col[2], col[3], (0.25 + 0.15 * layer) * a)
    lg.setLineWidth(7 - layer)
    for i = 0, 2 do
      local ang = a0 * (1 + layer * 0.15) + i * 2.09 + layer
      lg.arc("line", "open", fx.x, fx.y, rr, ang, ang + 1.25)
    end
  end
  glowOff()
  -- debris caught in the spin
  for i = 0, 9 do
    local ang = a0 * 0.8 + rnd(fx, i) * math.pi * 2
    local d = R * (0.4 + 0.6 * rnd(fx, i + 7))
    lg.setColor(col[1] * 0.8, col[2] * 0.8, col[3] * 0.8, 0.8 * a)
    lg.circle("fill", fx.x + math.cos(ang) * d, fx.y + math.sin(ang) * d, 3)
  end
end

-- big explosions from skills (meteor impact, bombs) also throw a shockwave
local function boomRing(fx, k)
  if (fx.size or 0) < 90 then return end
  lg.setColor(1, 0.8, 0.45, 0.7 * (1 - k)); lg.setLineWidth(6 * (1 - k) + 2)
  lg.circle("line", fx.x, fx.y, fx.size * (0.5 + k * 0.9))
end

local DRAW = { beam = beam, bolt = bolt, frost = frost, curse = curse, ring = ring, warn = warn, pillar = pillar,
  whirl = spin, hammer = spin, cyclone = spin }

-- draw fx if it's a skill effect; false if render.lua should draw it the classic way
function F.draw(fx, k, t)
  if fx.kind == "boom" then boomRing(fx, k); return false end
  local f = DRAW[fx.kind]
  if not f then return false end
  lg.push("all")
  f(fx, k, t or 0)
  lg.pop()
  return true
end

return F
