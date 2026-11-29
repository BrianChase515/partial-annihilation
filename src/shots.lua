-- Projectiles that look like what they are: artillery shells arcing with a smoke trail, bombs,
-- torpedoes with bubbles, missiles with a flame and smoke, flak tracers, plain tracers in the
-- team's colour, and in Commander Craft and the Arena arrows, spears, musket balls, boulders and
-- magic bolts in each caster's colour. A handful of shapes each, nothing kept between frames.
local U = require("src.util")

local SH = {}
local lg = love.graphics

local ARROW = { gnollarcher = true, v_tower = true, cls_ranger = true }
local SPEAR = { headhunter = true, w_tower = true, w_burrow = true, gryphon = true, wyvern = true }
local BULLET = { rifleman = true }
local ORB = {
  cleric = { 1, 0.85, 0.4 }, magus = { 0.45, 0.75, 1 }, shaman = { 0.5, 0.9, 1 }, mystic = { 0.8, 0.45, 1 },
  cls_elementalist = { 1, 0.55, 0.2 }, cls_hexer = { 0.5, 1, 0.3 }, cls_spiritcaller = { 0.55, 0.95, 1 },
  cls_warden = { 1, 0.9, 0.5 }, cls_reclaimer = { 0.6, 0.85, 1 }, cls_shifter = { 0.6, 1, 0.5 },
  cls_ascetic = { 1, 0.8, 0.4 }, cls_juggernaut = { 1, 0.45, 0.3 }, cls_infiltrator = { 0.75, 0.5, 1 },
  shadow = { 0.75, 0.5, 1 }, sentry = { 0.6, 0.85, 1 },
}

local function styleOf(p)
  local src = p.source
  local key = src and src.key
  if key == "commander" and src.class then key = "cls_" .. src.class end
  local w = p.weapon
  if w.bomb then return "bomb" end
  if w.torpedo then return "torpedo" end
  if w.ballistic then
    if key == "demolisher" then return "boulder" end
    if key == "mortar" then return "mortar" end
    return "shell"
  end
  if key then
    if ARROW[key] then return "arrow" end
    if SPEAR[key] then return "spear" end
    if BULLET[key] then return "bullet" end
    if ORB[key] then return "orb", ORB[key] end
  end
  local t = w.targets or {}
  if t.air and not t.land and not t.sea then return "flak" end
  if (w.splash or 0) > 0 and (w.range or 0) >= 300 then return "missile" end
  return "tracer"
end

local function arcAt(p, f)
  local total = U.dist(p.sx, p.sy, p.tx, p.ty)
  return math.sin(f * math.pi) * math.min(60, total * 0.2)
end

function SH.draw(p, teamColor)
  if not p.style then p.style, p.orbColor = styleOf(p) end
  local st = p.style
  local dx, dy = p.tx - p.x, p.ty - p.y
  local nx, ny = U.norm(dx, dy)
  if nx ~= nx then nx, ny = 1, 0 end
  local total = U.dist(p.sx, p.sy, p.tx, p.ty)
  local f = 1 - U.dist(p.x, p.y, p.tx, p.ty) / math.max(total, 1)
  lg.push("all")
  if st == "shell" or st == "mortar" or st == "boulder" then
    local arc = arcAt(p, f)
    lg.setColor(0, 0, 0, 0.3); lg.circle("fill", p.x, p.y, 3)
    -- smoke trail along the arc behind it
    for i = 1, 6 do
      local fi = f - i * 0.03
      if fi > 0 then
        local x = p.sx + (p.tx - p.sx) * fi
        local y = p.sy + (p.ty - p.sy) * fi - arcAt(p, fi)
        lg.setColor(0.55, 0.55, 0.55, 0.35 * (1 - i / 7))
        lg.circle("fill", x, y, 2.5 + i * 0.6)
      end
    end
    if st == "boulder" then
      lg.setColor(0.5, 0.48, 0.45); lg.circle("fill", p.x, p.y - arc, 5.5)
      lg.setColor(0.62, 0.6, 0.56); lg.circle("fill", p.x - 1.5, p.y - arc - 1.5, 2.5)
    elseif st == "mortar" then
      lg.setColor(0.15, 0.15, 0.16); lg.circle("fill", p.x, p.y - arc, 3.5)
      lg.setColor(1, 0.6, 0.2, 0.8); lg.circle("fill", p.x, p.y - arc, 1.5)
    else
      lg.setBlendMode("add")
      lg.setColor(1, 0.6, 0.2, 0.45); lg.circle("fill", p.x, p.y - arc, 7)
      lg.setBlendMode("alpha")
      lg.setColor(1, 0.85, 0.5); lg.circle("fill", p.x, p.y - arc, 3.5)
    end
  elseif st == "bomb" then
    lg.setColor(0, 0, 0, 0.3); lg.circle("fill", p.x + 3, p.y + 4, 4)
    local s = 1 + (1 - f) * 0.5
    lg.push(); lg.translate(p.x, p.y); lg.rotate(math.atan2(ny, nx))
    lg.setColor(0.18, 0.19, 0.21); lg.ellipse("fill", 0, 0, 6 * s, 3 * s)
    lg.setColor(0.3, 0.32, 0.35); lg.polygon("fill", -6 * s, 0, -9 * s, -3.5 * s, -9 * s, 3.5 * s)
    lg.pop()
  elseif st == "torpedo" then
    for i = 1, 5 do
      lg.setColor(0.85, 0.95, 1, 0.4 * (1 - i / 6))
      lg.circle("line", p.x - nx * i * 6 + math.sin(i * 2.1 + p.sx) * 2, p.y - ny * i * 6, 1.5 + i * 0.3)
    end
    lg.push(); lg.translate(p.x, p.y); lg.rotate(math.atan2(ny, nx))
    lg.setColor(0.2, 0.24, 0.28); lg.ellipse("fill", 0, 0, 6, 2.2)
    lg.pop()
  elseif st == "missile" then
    local back = math.min(42, U.dist(p.sx, p.sy, p.x, p.y))
    for i = 1, 7 do
      local k = i / 7
      lg.setColor(0.7, 0.7, 0.72, 0.4 * (1 - k))
      lg.circle("fill", p.x - nx * back * k, p.y - ny * back * k, 2 + k * 3.5)
    end
    lg.setBlendMode("add")
    lg.setColor(1, 0.55, 0.15, 0.85); lg.circle("fill", p.x - nx * 5, p.y - ny * 5, 3.5)
    lg.setBlendMode("alpha")
    lg.push(); lg.translate(p.x, p.y); lg.rotate(math.atan2(ny, nx))
    lg.setColor(0.92, 0.93, 0.95); lg.rectangle("fill", -5, -1.6, 9, 3.2)
    lg.setColor(0.85, 0.25, 0.2); lg.polygon("fill", 4, -1.6, 7, 0, 4, 1.6)
    lg.pop()
  elseif st == "flak" then
    lg.setBlendMode("add")
    lg.setColor(1, 0.85, 0.3, 0.5); lg.setLineWidth(4); lg.line(p.x, p.y, p.x - nx * 16, p.y - ny * 16)
    lg.setColor(1, 1, 0.75, 0.95); lg.setLineWidth(1.6); lg.line(p.x, p.y, p.x - nx * 13, p.y - ny * 13)
  elseif st == "arrow" or st == "spear" then
    local len = st == "spear" and 16 or 12
    lg.push(); lg.translate(p.x, p.y); lg.rotate(math.atan2(ny, nx))
    lg.setColor(0.45, 0.3, 0.17); lg.setLineWidth(st == "spear" and 2 or 1.4); lg.line(-len, 0, 0, 0)
    lg.setColor(0.85, 0.87, 0.9); lg.polygon("fill", 0, -2.2, 4, 0, 0, 2.2)
    if st == "arrow" then lg.setColor(0.95, 0.95, 0.92); lg.line(-len, 0, -len - 2, -2.5); lg.line(-len, 0, -len - 2, 2.5) end
    lg.pop()
  elseif st == "bullet" then
    lg.setColor(1, 0.95, 0.75, 0.9); lg.setLineWidth(1.5); lg.line(p.x, p.y, p.x - nx * 9, p.y - ny * 9)
    lg.setColor(0.8, 0.8, 0.8, 0.3); lg.circle("fill", p.sx + (p.x - p.sx) * 0.1, p.sy + (p.y - p.sy) * 0.1, 3)
  elseif st == "orb" then
    local c = p.orbColor
    lg.setBlendMode("add")
    lg.setColor(c[1], c[2], c[3], 0.25); lg.circle("fill", p.x, p.y, 8)
    lg.setColor(c[1], c[2], c[3], 0.5); lg.setLineWidth(3); lg.line(p.x, p.y, p.x - nx * 12, p.y - ny * 12)
    lg.setColor(c[1], c[2], c[3], 0.9); lg.circle("fill", p.x, p.y, 4)
    lg.setColor(1, 1, 1, 0.9); lg.circle("fill", p.x, p.y, 1.8)
  else
    -- a tracer in the team's colour, with a hot head
    local cr, cg, cb = teamColor(p.team)
    lg.setBlendMode("add")
    lg.setColor(cr, cg, cb, 0.45); lg.setLineWidth(4); lg.line(p.x, p.y, p.x - nx * 12, p.y - ny * 12)
    lg.setColor(math.min(1, cr + 0.5), math.min(1, cg + 0.5), math.min(1, cb + 0.4), 0.95)
    lg.setLineWidth(1.8); lg.line(p.x, p.y, p.x - nx * 10, p.y - ny * 10)
    lg.setColor(1, 1, 0.9, 0.9); lg.circle("fill", p.x, p.y, 1.8)
  end
  lg.pop()
end

return SH
