-- Unit and building pictures. Every picture is drawn in code, once,
-- into small textures the first time it's needed; nothing is loaded from disk.
--
-- A picture faces +x (right) and is drawn in "unit space": the unit's radius is 1 (a building's
-- half-width is 1). Each part (the body, and a turret that turns on its own) has up to three
-- layers:
--   base  colours that never change (steel, glass, wood)
--   team  greyscale paint that takes the team colour: white = full colour, grey = shaded,
--         black = outline
--   top   colours drawn over the paint (cockpits, helmets, emblems)
-- They bake into two textures per part (colours, team paint) plus one small shadow: about
-- 0.2 MB of video memory for a unit, 0.4 MB with a turret, 0.5-0.9 MB for a building.
-- The pictures themselves live in sprites_rts.lua, sprites_craft.lua and sprites_heroes.lua,
-- built from the parts kit below. Anything without a picture keeps the classic shapes.
local S = {}
local DEFS = {}
local cache = {}

-- always on; S.force = false (tests) draws the classic shapes instead
function S.on() return S.force ~= false end

---------------------------------------------------------------------------
-- the parts kit (unit space)

local lg = love.graphics
local K = {}
S.kit = K
local SEG = 40
K.lg = lg
function K.circ(mode, x, y, r) lg.circle(mode, x, y, r, SEG) end
function K.ell(mode, x, y, rx, ry) lg.ellipse(mode, x, y, rx, ry, SEG) end
function K.rect(mode, x1, y1, x2, y2, rr)
  if rr then lg.rectangle(mode, x1, y1, x2 - x1, y2 - y1, rr, rr, 6)
  else lg.rectangle(mode, x1, y1, x2 - x1, y2 - y1) end
end
function K.poly(mode, pts) lg.polygon(mode, pts) end
function K.line(...) lg.line(...) end
function K.grey(v, a) lg.setColor(v, v, v, a or 1) end
function K.ink(a) lg.setColor(0.05, 0.05, 0.07, a or 1) end
function K.lw(w) lg.setLineWidth(w) end
function K.col(c, a) lg.setColor(c[1], c[2], c[3], a or c[4] or 1) end
function K.rgb(r, g, b, a) lg.setColor(r, g, b, a or 1) end

K.STEEL_D = { 0.17, 0.18, 0.21 }
K.STEEL = { 0.36, 0.38, 0.42 }
K.STEEL_L = { 0.62, 0.65, 0.70 }
K.GOLD = { 0.96, 0.78, 0.30 }
K.GOLD_D = { 0.62, 0.45, 0.14 }
K.GLASS_D = { 0.12, 0.35, 0.50 }
K.GLASS = { 0.45, 0.88, 1.0 }
K.WOOD = { 0.48, 0.32, 0.18 }
K.WOOD_D = { 0.32, 0.20, 0.11 }
K.STONE = { 0.55, 0.54, 0.50 }
K.STONE_D = { 0.38, 0.37, 0.34 }
K.SKIN = { 0.86, 0.66, 0.50 }
K.GREEN_SKIN = { 0.42, 0.62, 0.30 }
K.HIDE = { 0.60, 0.46, 0.30 }
K.CONCRETE = { 0.33, 0.34, 0.36 }
K.HAZARD = { 0.95, 0.75, 0.15 }

-- filled shape + outline in one go
function K.fillLine(fill, shape, ...)
  fill(); shape("fill", ...)
  K.ink(); shape("line", ...)
end
local function oc(shape, ...) K.ink(); shape("line", ...) end
K.outline = oc

-- the scissor box in canvas pixels for a unit-space rectangle (set while baking)
local bake = { scale = 1, half = 0 }
function K.clipTo(x1, y1, x2, y2)
  local s, h = bake.scale, bake.half
  lg.setScissor(math.floor(h + x1 * s), math.floor(h + y1 * s), math.ceil((x2 - x1) * s), math.ceil((y2 - y1) * s))
end
function K.unclip() lg.setScissor() end

function K.hex(cx, cy, r, rot)
  local p = {}
  for i = 0, 5 do
    local a = i * math.pi / 3 + (rot or math.pi / 6)
    p[#p + 1] = cx + math.cos(a) * r
    p[#p + 1] = cy + math.sin(a) * r
  end
  return p
end
function K.ngon(cx, cy, r, n, rot)
  local p = {}
  for i = 0, n - 1 do
    local a = i * math.pi * 2 / n + (rot or 0)
    p[#p + 1] = cx + math.cos(a) * r
    p[#p + 1] = cy + math.sin(a) * r
  end
  return p
end

-- caterpillar tracks down both sides (y from |y1| to |y2|)
function K.tracks(x1, x2, y1, y2)
  for _, sy in ipairs({ -1, 1 }) do
    local a, b = sy < 0 and -y2 or y1, sy < 0 and -y1 or y2
    K.col(K.STEEL_D); K.rect("fill", x1, a, x2, b, 0.1)
    K.rgb(0.30, 0.31, 0.34); K.lw(0.06)
    for x = x1 + 0.1, x2 - 0.05, 0.18 do lg.line(x, a + 0.05, x, b - 0.05) end
    K.ink(); K.lw(0.055); K.rect("line", x1, a, x2, b, 0.1)
  end
end
-- wheels down both sides
function K.wheels(xs, y, rw, rh)
  for _, sy in ipairs({ -1, 1 }) do
    for _, x in ipairs(xs) do
      K.col(K.STEEL_D); K.rect("fill", x - rw, sy * y - rh, x + rw, sy * y + rh, rh * 0.6)
      K.ink(); K.lw(0.05); K.rect("line", x - rw, sy * y - rh, x + rw, sy * y + rh, rh * 0.6)
    end
  end
end
-- a gun barrel along +x from x1 to x2 at height y, with a muzzle brake
function K.barrel(x1, x2, y, w, muzzle)
  K.col(K.STEEL); K.rect("fill", x1, y - w, x2, y + w)
  K.ink(); K.lw(0.045); K.rect("line", x1, y - w, x2, y + w)
  if muzzle ~= false then
    K.col(K.STEEL_D); K.rect("fill", x2 - 0.22, y - w * 1.6, x2 + 0.04, y + w * 1.6, 0.02)
    K.ink(); K.rect("line", x2 - 0.22, y - w * 1.6, x2 + 0.04, y + w * 1.6, 0.02)
  end
end
-- team-painted polygon hull with a lighter front plate and an outline
function K.hull(pts, front)
  K.grey(0.82); lg.polygon("fill", pts)
  if front then K.grey(1.0); lg.polygon("fill", front) end
  K.ink(); K.lw(0.07); lg.polygon("line", pts)
end
-- a round team-painted turret with a highlight and a hatch
function K.disc(x, y, r)
  K.grey(0.9); K.circ("fill", x, y, r)
  K.grey(1.0); K.circ("fill", x - r * 0.18, y - r * 0.2, r * 0.6)
  K.grey(0.9); K.circ("fill", x, y, r * 0.45)
  K.ink(); K.lw(0.065); K.circ("line", x, y, r)
end
function K.hatch(x, y, r)
  K.grey(0.55); K.circ("fill", x, y, r)
  K.ink(); K.lw(0.045); K.circ("line", x, y, r)
end
-- vent slats on team paint
function K.vents(x1, y1, x2, y2, n)
  K.grey(0.5); K.rect("fill", x1, y1, x2, y2, 0.03)
  K.ink(); K.lw(0.04)
  for i = 1, n do
    local y = y1 + (y2 - y1) * i / (n + 1)
    lg.line(x1 + 0.04, y, x2 - 0.04, y)
  end
end
-- a cockpit canopy (glass, with a glint)
function K.canopy(x, y, rx, ry)
  K.col(K.GLASS_D); K.ell("fill", x, y, rx, ry)
  K.col(K.GLASS); K.ell("fill", x + rx * 0.15, y - ry * 0.15, rx * 0.7, ry * 0.65)
  K.rgb(1, 1, 1, 0.8); K.ell("fill", x + rx * 0.3, y - ry * 0.4, rx * 0.28, ry * 0.2)
  K.ink(); K.lw(0.04); K.ell("line", x, y, rx, ry)
end
function K.light(x, y, r, c)
  K.col(c or { 1, 0.3, 0.25 }); K.circ("fill", x, y, r)
end

-- a soldier seen from above: team-painted shoulders and a head or helmet on top.
-- o: { w (shoulder half-width), d (depth), head = colour, helmet = true, hood = true }
function K.shoulders(o)
  local w, d = o.w or 0.66, o.d or 0.44
  K.grey(o.paint or 0.82); K.ell("fill", -0.05, 0, d, w)
  K.ink(); K.lw(0.06); K.ell("line", -0.05, 0, d, w)
end
function K.head(o)
  local r = o.r or 0.32
  local c = o.color or K.STEEL
  K.col(c); K.circ("fill", o.x or 0, 0, r)
  K.rgb(1, 1, 1, 0.35); K.ell("fill", (o.x or 0) - r * 0.25, -r * 0.35, r * 0.4, r * 0.22)
  K.ink(); K.lw(0.05); K.circ("line", o.x or 0, 0, r)
end

-- buildings: a concrete pad with a faint grid
function K.pad(e, c)
  K.col(c or K.CONCRETE); K.rect("fill", -e, -e, e, e, 0.08)
  K.rgb(0, 0, 0, 0.1); K.lw(0.012)
  for v = -0.64, 0.65, 0.32 do lg.line(v, -e + 0.02, v, e - 0.02); lg.line(-e + 0.02, v, e - 0.02, v) end
  K.ink(); K.lw(0.025); K.rect("line", -e, -e, e, e, 0.08)
end
-- a hazard-striped strip
function K.hazard(x1, y1, x2, y2)
  K.col(K.HAZARD); K.rect("fill", x1, y1, x2, y2)
  K.clipTo(x1, y1, x2, y2)
  K.rgb(0.08, 0.08, 0.09)
  local h = y2 - y1
  for x = x1 - h * 1.2, x2, h * 0.4 do lg.polygon("fill", x, y2, x + h * 0.2, y2, x + h * 1.2, y1, x + h, y1) end
  K.unclip()
  K.ink(); K.lw(0.02); K.rect("line", x1, y1, x2, y2)
end
-- a corrugated team roof
function K.roof(x1, y1, x2, y2, n, vertical)
  K.grey(0.8); K.rect("fill", x1, y1, x2, y2)
  n = n or 8
  for i = 0, n - 1 do
    K.grey(i % 2 == 0 and 1.0 or 0.86)
    if vertical then
      local y = y1 + (y2 - y1) * i / n
      K.rect("fill", x1, y, x2, y + (y2 - y1) / n / 2)
    else
      local x = x1 + (x2 - x1) * i / n
      K.rect("fill", x, y1, x + (x2 - x1) / n / 2, y2)
    end
  end
  K.ink(); K.lw(0.025); K.rect("line", x1, y1, x2, y2)
end
function K.fan(x, y, r)
  K.col(K.STEEL_D); K.circ("fill", x, y, r)
  K.col(K.STEEL_L); K.lw(r * 0.2)
  for k = 0, 2 do
    local a = k * 2.094 + 0.4
    lg.line(x, y, x + math.cos(a) * r * 0.85, y + math.sin(a) * r * 0.85)
  end
  K.ink(); K.lw(0.02); K.circ("line", x, y, r)
end
function K.door(x1, x2, y1, y2)
  K.rgb(0.06, 0.06, 0.08); K.rect("fill", x1, y1, x2, y2)
  K.rgb(1.0, 0.72, 0.30, 0.8); K.rect("fill", x1 + 0.04, y2 - 0.04, x2 - 0.04, y2 - 0.01)
end
-- emblems (white, on top of the roof)
function K.gear(cx, cy, r)
  K.rgb(0.92, 0.93, 0.95)
  for k = 0, 7 do
    local a = k * math.pi / 4
    lg.push(); lg.translate(cx + math.cos(a) * r, cy + math.sin(a) * r); lg.rotate(a)
    K.rect("fill", -r * 0.24, -r * 0.24, r * 0.24, r * 0.24); lg.pop()
  end
  K.circ("fill", cx, cy, r)
  K.col(K.STEEL_D); K.circ("fill", cx, cy, r * 0.42)
end
-- a pitched roof seen from above: two slopes meeting at a ridge along x
function K.pitched(x1, y1, x2, y2, paint)
  local my = (y1 + y2) / 2
  K.grey(paint and 0.95 or 1); K.rect("fill", x1, y1, x2, my)
  K.grey(paint and 0.7 or 0.75); K.rect("fill", x1, my, x2, y2)
  K.rgb(0, 0, 0, 0.18); K.lw(0.015)
  for x = x1 + 0.08, x2 - 0.02, 0.08 do lg.line(x, y1, x, y2) end
  K.ink(); K.lw(0.03); K.rect("line", x1, y1, x2, y2); lg.line(x1, my, x2, my)
end
-- a stone wall ring / block
function K.stones(x1, y1, x2, y2)
  K.col(K.STONE); K.rect("fill", x1, y1, x2, y2, 0.03)
  K.col(K.STONE_D); K.lw(0.012)
  local h = 0.09
  local row = 0
  for y = y1 + h, y2 - 0.01, h do
    lg.line(x1, y, x2, y)
    row = row + 1
  end
  K.ink(); K.lw(0.025); K.rect("line", x1, y1, x2, y2, 0.03)
end
-- a round hut/tent seen from above (team-painted hide, with seams to the top)
function K.tent(x, y, r, n)
  K.grey(0.82); K.circ("fill", x, y, r)
  K.grey(0.62); K.lw(0.03)
  n = n or 8
  for i = 0, n - 1 do
    local a = i * math.pi * 2 / n
    lg.line(x, y, x + math.cos(a) * r, y + math.sin(a) * r)
  end
  K.ink(); K.lw(0.035); K.circ("line", x, y, r)
end
function K.spikes(x, y, r, n, len)
  for i = 0, n - 1 do
    local a = i * math.pi * 2 / n
    local c, s = math.cos(a), math.sin(a)
    K.rgb(0.9, 0.86, 0.75)
    lg.polygon("fill", x + c * r - s * 0.04, y + s * r + c * 0.04, x + c * r + s * 0.04, y + s * r - c * 0.04, x + c * (r + len), y + s * (r + len))
  end
end
-- a banner flag on a pole
function K.banner(x, y, h)
  K.col(K.WOOD_D); K.lw(0.04); lg.line(x, y, x, y - h)
end

---------------------------------------------------------------------------
-- baking

-- (the browser build gets plain canvases: WebGL 1 can't render to multisampled or mipmapped
-- ones, and an error there can't be caught - it would take the whole game down)
local WEB = love.system.getOS() == "Web"
local function newCanvas(px, mip)
  if WEB then
    local c = lg.newCanvas(px, px)
    c:setFilter("linear", "linear")
    return c
  end
  if mip then
    local c = lg.newCanvas(px, px, { mipmaps = "auto" })
    c:setFilter("linear", "linear")
    pcall(function() c:setMipmapFilter("linear") end)
    return c
  end
  return lg.newCanvas(px, px, { msaa = 4 })
end

-- draw fns into a fresh antialiased canvas, then copy into a mipmapped one (so pictures stay
-- smooth zoomed out); `erase` cuts holes (the top layer out of the team paint)
local function bakeLayer(px, extent, fns, erase, silhouette)
  local work = newCanvas(px, false)
  local out = newCanvas(px, true)
  -- always undo the graphics state, even if this machine can't bake (the caller then falls
  -- back to the classic shapes)
  local setColor = lg.setColor
  lg.push("all")
  local ok, err = pcall(function()
    lg.setCanvas(work)
    lg.clear(0, 0, 0, 0)
    lg.origin()
    bake.half, bake.scale = px / 2, px / (2 * extent)
    lg.translate(bake.half, bake.half)
    lg.scale(bake.scale)
    lg.setLineJoin("miter")
    if silhouette then lg.setColor = function(_, _, _, a) setColor(0, 0, 0, a or 1) end end
    for _, f in ipairs(fns) do if f then f(K) end end
    lg.setColor = setColor
    if erase then
      lg.setBlendMode("replace")
      lg.setColor = function() setColor(0, 0, 0, 0) end
      erase(K)
      lg.setColor = setColor
      lg.setBlendMode("alpha")
    end
    lg.setScissor()
    lg.setCanvas(out)
    lg.clear(0, 0, 0, 0)
    lg.origin()
    lg.setBlendMode("replace", "premultiplied")
    lg.setColor(1, 1, 1, 1)
    lg.draw(work)
  end)
  lg.setColor = setColor
  lg.setScissor()
  lg.pop()
  work:release()
  if not ok then out:release(); error(err, 0) end
  return out
end

local function bakePart(def, part)
  if not part then return nil end
  return {
    color = (part.base or part.top) and bakeLayer(def.px, def.extent, { part.base, part.top }) or nil,
    team = part.team and bakeLayer(def.px, def.extent, { part.team }, part.top) or nil,
  }
end

local function get(key)
  local c = cache[key]
  if c ~= nil then return c or nil end
  local def = DEFS[key]
  if not def then cache[key] = false; return nil end
  local ok, res = pcall(function()
    local b, t = def.body, def.turret
    local shadowPx = math.floor(def.px / 2)
    return {
      def = def,
      body = bakePart(def, b),
      turret = bakePart(def, t),
      shadow = bakeLayer(shadowPx, def.extent, { b.base, b.team, b.top, t and t.base, t and t.team, t and t.top }, nil, true),
    }
  end)
  if not ok then print("sprites: " .. key .. ": " .. tostring(res)) end
  cache[key] = ok and res or false
  return cache[key] or nil
end

-- which picture an entity uses (Arena and Craft heroes are Commanders with a class)
local function keyOf(e)
  if e.key == "commander" and e.class then return "cls_" .. e.class end
  return e.key
end

function S.has(e) return DEFS[keyOf(e)] ~= nil end

local function drawPart(p, x, y, a, s, half, tr, tg, tb, alpha, shade)
  if p.color then
    local v = alpha * shade
    lg.setColor(v, v, v * 0.95, alpha)
    lg.draw(p.color, x, y, a, s, s, half, half)
  end
  if p.team then
    local v = alpha * shade
    lg.setColor(tr * v, tg * v, tb * v, alpha)
    lg.draw(p.team, x, y, a, s, s, half, half)
  end
end

-- draw e's picture in team colour (tr, tg, tb); false when it has none (or pictures are off).
-- shade < 1 darkens it (wrecks are charred, corpses dimmed); noShadow skips the drop shadow
function S.draw(e, tr, tg, tb, alpha, shade, noShadow)
  if not S.on() then return false end
  local key = keyOf(e)
  if not DEFS[key] then return false end
  local sp = get(key)
  if not sp then return false end
  local def = sp.def
  local d = e.def
  local r = def.building and (d.w * 32 / 2) or d.radius
  local world = def.extent * r * 2
  local s, half = world / def.px, def.px / 2
  local a, ta
  if def.building then a, ta = 0, e.angle or 0
  else a = e.angle or 0; ta = e.turret or a end
  alpha = alpha or 1
  shade = shade or 1
  if d.domain == "sub" and not noShadow then alpha = alpha * 0.6 end
  lg.push("all")
  lg.setBlendMode("alpha", "premultiplied")
  -- shadow (the sun is up and to the left, like the classic shapes; aircraft fly high)
  local ss = world / (def.px / 2)
  local sx, sy = 3, 4
  if d.domain == "air" then sx, sy = 8, 14 end
  if d.domain ~= "sub" and not noShadow then
    lg.setColor(0, 0, 0, 0.3 * alpha)
    lg.draw(sp.shadow, e.x + sx, e.y + sy, a, ss, ss, def.px / 4, def.px / 4)
  end
  -- attacking: a picture with no turret turns to face what it's hitting; melee fighters lunge
  -- and twist into the blow (so the weapon in the picture sweeps), shooters rock back, and
  -- turrets recoil (the Commander's twists away from the arm cannon that just fired)
  local bx, by, tx, ty = e.x, e.y, e.x, e.y
  local now = S.now
  if now and not def.building then
    local st = e.swingT
    local ft = e.fireT
    if not sp.turret and e.turret and ((st and now - st < 1.2) or (ft and now - ft < 1.2)) then a = e.turret end
    if st and now - st >= 0 and now - st < 0.3 and not sp.turret then
      local p = (now - st) / 0.3
      local dir = e.swingDir or 1
      local sa = e.swingA or a
      local push = math.sin(p * math.pi) * r * 0.4
      bx, by = bx + math.cos(sa) * push, by + math.sin(sa) * push
      -- wind up the other way, then strike through
      a = a + dir * (p < 0.3 and -0.5 * (p / 0.3) or (-0.5 + 1.1 * ((p - 0.3) / 0.7) ^ 0.6) * (1 - p * 0.6))
    elseif ft and now - ft >= 0 and now - ft < 0.2 then
      local k = 1 - (now - ft) / 0.2
      local fa = sp.turret and ta or a
      local kick = r * (sp.turret and 0.16 or 0.14) * k
      if sp.turret then
        tx, ty = tx - math.cos(fa) * kick, ty - math.sin(fa) * kick
        if e.gunSide then ta = ta + e.gunSide * 0.07 * k end
      else
        bx, by = bx - math.cos(fa) * kick, by - math.sin(fa) * kick
      end
    end
  end
  -- aircraft: a team-coloured ring around them, so whose they are reads at a glance (their
  -- pictures are small and fast, and grey-heavy)
  if d.domain == "air" and not noShadow then
    local rr = r * 1.18
    local ra = 0.85 * alpha
    lg.setLineWidth(2)
    lg.setColor(0, 0, 0, 0.5 * alpha)
    lg.circle("line", bx, by, rr + 1.5, 24)
    lg.setColor(tr * ra, tg * ra, tb * ra, ra)
    lg.circle("line", bx, by, rr, 24)
    local fa = 0.16 * alpha
    lg.setColor(tr * fa, tg * fa, tb * fa, fa)
    lg.circle("fill", bx, by, rr, 24)
  end
  drawPart(sp.body, bx, by, a, s, half, tr, tg, tb, alpha, shade)
  if sp.turret then drawPart(sp.turret, tx, ty, ta, s, half, tr, tg, tb, alpha, shade) end
  lg.pop()
  return true
end

-- a hero's portrait for the UI: the picture facing up on a dark round medallion with a team-
-- coloured rim (team 0 = fallen: greyed out). false if there's no picture for key.
function S.portrait(key, x, y, size, team)
  local def = DEFS[key]
  if not def or def.building then return false end
  local sp = get(key)
  if not sp then return false end
  local tc = require("src.defs").teamColor[team or 1] or { 0.6, 0.6, 0.6 }
  local dead = team == 0
  local tr, tg, tb = tc[1], tc[2], tc[3]
  if dead then tr, tg, tb = 0.55, 0.55, 0.58 end
  local r = size / 2
  lg.push("all")
  lg.setColor(0.05, 0.06, 0.08, 0.95); lg.circle("fill", x, y, r)
  lg.setColor(tr * 0.35, tg * 0.35, tb * 0.35, 0.9); lg.circle("fill", x, y, r * 0.86)
  -- the hero, a little larger than life so the medallion is all hero
  local s, half = (size * 1.25) / def.px, def.px / 2
  lg.setStencilTest()
  lg.setBlendMode("alpha", "premultiplied")
  local shade = dead and 0.5 or 1
  drawPart(sp.body, x, y + r * 0.08, -math.pi / 2, s, half, tr, tg, tb, 1, shade)
  if sp.turret then drawPart(sp.turret, x, y + r * 0.08, -math.pi / 2, s, half, tr, tg, tb, 1, shade) end
  lg.setBlendMode("alpha")
  lg.setLineWidth(math.max(1.5, size * 0.06))
  lg.setColor(dead and 0.4 or 0.96, dead and 0.4 or 0.78, dead and 0.4 or 0.3, 0.95); lg.circle("line", x, y, r - 1)
  lg.pop()
  return true
end

-- video memory the baked pictures use, in bytes (for the memory report)
function S.memory()
  local n = 0
  local function add(c) if c then local w, h = c:getDimensions(); n = n + w * h * 4 * 4 / 3 end end
  for _, sp in pairs(cache) do
    if sp then
      add(sp.shadow)
      for _, p in ipairs({ sp.body, sp.turret }) do if p then add(p.color); add(p.team) end end
    end
  end
  return n
end

-- bake every picture now (tests and the memory report)
function S.bakeAll() for k in pairs(DEFS) do get(k) end end

S.DEFS = DEFS
require("src.sprites_rts")(DEFS, K)
require("src.sprites_craft")(DEFS, K)
require("src.sprites_heroes")(DEFS, K)
return S
