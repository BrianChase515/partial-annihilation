-- Battlefield dressing, purely visual (nothing here blocks movement or touches the simulation):
--   * wrecks: burnt-out vehicles and rubble where things died, fading after a while. Units walk
--     straight over them. At most MAX_WRECKS at once; the oldest goes first.
--   * Commander Craft: corpses and blood instead of wrecks (borrowed from War is Hell), and blood
--     on hits. Mechanical things (catapults, buildings) still leave wreckage.
--   * smoke from damaged vehicles and buildings, fire on badly damaged buildings
--   * tread marks and footprints behind land vehicles and mechs, wakes behind ships, vapour
--     trails behind jets
-- Only what the player can see leaves marks (so wrecks never give away fights in the fog), and
-- everything is capped, so a long game costs well under a megabyte.
local SPR = require("src.sprites")

local DC = {}
DC.MAX_WRECKS = 80
DC.MAX_BLOOD = 260
DC.MAX_MARKS = 700
DC.MAX_PARTS = 360
DC.WRECK_LIFE = 150     -- seconds before a wreck starts to fade
DC.CORPSE_LIFE = 45     -- corpses decay faster (Warcraft style)
DC.BLOOD_LIFE = 120
DC.MARK_LIFE = 22

local lg = love.graphics
local rand = love.math.random

-- what bleeds: Craft's people and beasts (not its catapult or buildings), the Arena heroes and
-- their creatures
local MECHANICAL = { demolisher = true, drone = true, decoy = true }
local BEASTS = { wolf = true, ghoul = true, gargantuan = true, shadow = true }
local function organic(world, e)
  if e.def.building or MECHANICAL[e.key] then return false end
  if world.craft and e.def.craftOnly then return true end
  if e.key == "commander" and e.class then return true end
  if BEASTS[e.key] then return true end
  return false
end
DC.organic = organic

local TRACKED = { tank = true, artillery = true, builder = true, flak = true, oretruck = true, scout = true, demolisher = true }
local WALKERS = { commander = true, leader = true, colossus = true, ravager = true }
local JETS = { fighter = true, bomber = true }

function DC.init(world)
  world.decor = { wrecks = {}, blood = {}, marks = {}, parts = {}, last = world.time or 0,
    lastPos = setmetatable({}, { __mode = "k" }), trail = setmetatable({}, { __mode = "k" }),
    nextPuff = setmetatable({}, { __mode = "k" }) }
end

local function push(list, item, cap)
  list[#list + 1] = item
  if #list > cap then table.remove(list, 1) end
end

local function seen(world, e)
  if world.noFog then return true end
  local ok, v = pcall(world.isVisible, world, e)
  return ok and v
end

local function puff(d, x, y, kind, size, life, vx, vy)
  push(d.parts, { x = x, y = y, kind = kind, size = size, life = life, t = 0, vx = vx or 0, vy = vy or 0,
    seed = rand() * 10 }, DC.MAX_PARTS)
end

local function bloodSpray(world, e, big)
  local fx = world.effects
  fx[#fx + 1] = { kind = "blood", x = e.x, y = e.y, t = 0, life = big and 0.9 or 0.45, size = big and 1 or 0.45, seed = rand() * 100 }
end

local function bloodPool(d, world, x, y, r)
  push(d.blood, { x = x, y = y, r = r, t = world.time, seed = rand() * 100 }, DC.MAX_BLOOD)
end

-- something died: leave a wreck, rubble, a corpse or an oil slick (if the player saw it happen)
function DC.died(world, o)
  local d = world.decor
  if not d or not seen(world, o) then return end
  local def = o.def
  local r = def.building and def.w * 16 or (def.radius or 10)
  local now = world.time
  if def.building then
    push(d.wrecks, { kind = "rubble", x = o.x, y = o.y, r = r, w = def.w * 32, h = def.h * 32, t = now, seed = rand() * 100,
      craft = world.craft }, DC.MAX_WRECKS)
    for _ = 1, 6 do puff(d, o.x + (rand() - 0.5) * r, o.y + (rand() - 0.5) * r, "smoke", 14 + rand() * 14, 3 + rand() * 2) end
    return
  end
  if def.domain == "sea" or def.domain == "sub" then
    push(d.blood, { x = o.x, y = o.y, r = r * 1.6, t = now, seed = rand() * 100, oil = true }, DC.MAX_BLOOD)
    for _ = 1, 4 do puff(d, o.x + (rand() - 0.5) * r, o.y + (rand() - 0.5) * r, "smoke", 10 + rand() * 8, 2.5) end
    return
  end
  if organic(world, o) then
    bloodSpray(world, o, true)
    bloodPool(d, world, o.x, o.y, r * (1.3 + rand() * 0.6))
    for _ = 1, 3 do
      local a, rr = rand() * math.pi * 2, r * (1 + rand() * 1.6)
      bloodPool(d, world, o.x + math.cos(a) * rr, o.y + math.sin(a) * rr, 2.5 + rand() * 5)
    end
    -- heroes rise again (the Arena respawns them, Craft at the altar): no body left behind
    if not (o.key == "commander") then
      push(d.wrecks, { kind = "corpse", key = o.key, class = o.class, def = def, team = o.team, x = o.x, y = o.y,
        angle = (o.angle or 0) + (rand() - 0.5) * 1.6, t = now, seed = rand() * 100 }, DC.MAX_WRECKS)
    end
    return
  end
  -- a burnt-out machine on a scorch mark (aircraft crash where they fall)
  push(d.wrecks, { kind = "wreck", key = o.key, class = o.class, def = def, team = o.team, x = o.x, y = o.y,
    angle = (o.angle or 0) + (rand() - 0.5) * 0.5, turret = (o.turret or o.angle or 0) + (rand() - 0.5) * 1.2,
    t = now, seed = rand() * 100, air = def.domain == "air", short = world.arena and o.key ~= "commander" }, DC.MAX_WRECKS)
  for _ = 1, 3 do puff(d, o.x, o.y, "smoke", 8 + rand() * 8, 2 + rand() * 2) end
end

-- something was hit: in Commander Craft, living things bleed
function DC.hit(world, o, amount)
  local d = world.decor
  if not d or not world.craft or not organic(world, o) then return end
  if rand() < 0.35 and seen(world, o) then
    bloodSpray(world, o, false)
    if rand() < 0.3 then bloodPool(d, world, o.x + (rand() - 0.5) * 12, o.y + (rand() - 0.5) * 12, 2 + rand() * 3) end
  end
end

-- each frame (game time, so it pauses with the game): smoke, marks, wakes, trails
function DC.update(world, list)
  local d = world.decor
  if not d then return end
  local now = world.time
  local dt = now - d.last
  d.last = now
  if dt <= 0 then return end
  dt = math.min(dt, 0.25)
  -- particles drift and age
  local parts = d.parts
  for i = #parts, 1, -1 do
    local p = parts[i]
    p.t = p.t + dt
    p.x, p.y = p.x + p.vx * dt, p.y + p.vy * dt
    if p.t >= p.life then table.remove(parts, i) end
  end
  for _, e in ipairs(list) do
    if e.alive and not e.dormant then
      local def = e.def
      local key = e.key
      -- damage smoke (and fire on buildings), or a blood drip for the living
      local frac = e.maxhp and e.maxhp > 0 and e.hp / e.maxhp or 1
      if frac < 0.5 and (e.built or 1) >= 1 then
        local nxt = d.nextPuff[e] or 0
        if now >= nxt then
          if organic(world, e) then
            if world.craft and frac < 0.35 then bloodPool(d, world, e.x + (rand() - 0.5) * 8, e.y + (rand() - 0.5) * 8, 1.5 + rand() * 2.5) end
            d.nextPuff[e] = now + 1.2
          else
            local r = def.building and def.w * 12 or def.radius
            local heavy = 0.5 - frac
            puff(d, e.x + (rand() - 0.5) * r, e.y + (rand() - 0.5) * r, "smoke", (def.building and 12 or 6) + heavy * 18, 2.2 + rand(), 6, -22)
            if def.building and frac < 0.35 then puff(d, e.x + (rand() - 0.5) * r, e.y + (rand() - 0.5) * r, "fire", 7 + rand() * 6, 0.6, 0, -18) end
            d.nextPuff[e] = now + 0.55 - heavy * 0.7
          end
        end
      end
      -- tracks, footprints and wakes
      if not def.building and def.domain ~= "air" then
        local lp = d.lastPos[e]
        if not lp then d.lastPos[e] = { x = e.x, y = e.y, n = 0 }
        else
          local dx, dy = e.x - lp.x, e.y - lp.y
          local step = (def.domain == "sea" or def.domain == "sub") and 14 or (WALKERS[key] and 16 or 9)
          if dx * dx + dy * dy > step * step then
            local a = math.atan2(dy, dx)
            if TRACKED[key] then
              push(d.marks, { x = e.x, y = e.y, a = a, w = def.radius * 0.75, kind = "track", t = now }, DC.MAX_MARKS)
            elseif WALKERS[key] and not (key == "commander" and e.class) then
              lp.n = lp.n + 1
              local side = lp.n % 2 == 0 and 1 or -1
              local px, py = -math.sin(a) * def.radius * 0.45 * side, math.cos(a) * def.radius * 0.45 * side
              push(d.marks, { x = e.x + px, y = e.y + py, a = a, w = def.radius * 0.3, kind = "foot", t = now }, DC.MAX_MARKS)
            elseif def.domain == "sea" then
              puff(d, e.x - math.cos(a) * def.radius, e.y - math.sin(a) * def.radius, "wake", def.radius * 0.7, 1.6)
            end
            lp.x, lp.y = e.x, e.y
          end
        end
      elseif JETS[key] then
        -- vapour trail: the last couple of seconds of flight
        local tr = d.trail[e]
        if not tr then tr = {}; d.trail[e] = tr end
        local last = tr[#tr]
        if not last or (e.x - last.x) ^ 2 + (e.y - last.y) ^ 2 > 100 then
          tr[#tr + 1] = { x = e.x, y = e.y, t = now }
          if #tr > 16 then table.remove(tr, 1) end
        end
      end
    end
  end
  -- old marks, blood and wrecks fade away
  local marks = d.marks
  while marks[1] and now - marks[1].t > DC.MARK_LIFE do table.remove(marks, 1) end
  local blood = d.blood
  while blood[1] and now - blood[1].t > DC.BLOOD_LIFE + 8 do table.remove(blood, 1) end
  local wrecks = d.wrecks
  for i = #wrecks, 1, -1 do
    local w = wrecks[i]
    local life = (w.kind == "corpse" and DC.CORPSE_LIFE or (w.short and 40 or DC.WRECK_LIFE)) + 8
    if now - w.t > life then table.remove(wrecks, i) end
  end
end

local function fade(now, t, life) return math.max(0, math.min(1, 1 - (now - t - life) / 8)) end

-- under the units: marks, blood, oil, scorch, rubble, wrecks and corpses
function DC.drawGround(world, x0, y0, x1, y1)
  local d = world.decor
  if not d then return end
  local now = world.time
  local function onScreen(x, y, r) return x + r > x0 and x - r < x1 and y + r > y0 and y - r < y1 end
  lg.push("all")
  -- tread marks and footprints
  for _, m in ipairs(d.marks) do
    if onScreen(m.x, m.y, 20) then
      local a = 0.22 * (1 - (now - m.t) / DC.MARK_LIFE)
      lg.setColor(0.12, 0.1, 0.07, a)
      local c, s = math.cos(m.a), math.sin(m.a)
      if m.kind == "track" then
        for _, side in ipairs({ -1, 1 }) do
          local px, py = -s * m.w * side, c * m.w * side
          lg.push(); lg.translate(m.x + px, m.y + py); lg.rotate(m.a); lg.rectangle("fill", -5, -2.2, 10, 4.4); lg.pop()
        end
      else
        lg.push(); lg.translate(m.x, m.y); lg.rotate(m.a); lg.ellipse("fill", 0, 0, m.w * 1.4, m.w, 10); lg.pop()
      end
    end
  end
  -- blood and oil
  for _, b in ipairs(d.blood) do
    if onScreen(b.x, b.y, b.r) then
      local a = fade(now, b.t, DC.BLOOD_LIFE)
      if b.oil then
        lg.setColor(0.03, 0.03, 0.05, 0.45 * a); lg.circle("fill", b.x, b.y, b.r)
        lg.setColor(0.35, 0.2, 0.5, 0.12 * a); lg.circle("line", b.x, b.y, b.r * 0.7)
      else
        lg.setColor(0.42, 0.03, 0.03, 0.75 * a); lg.circle("fill", b.x, b.y, b.r)
        lg.setColor(0.3, 0.02, 0.02, 0.6 * a)
        lg.circle("fill", b.x + math.sin(b.seed) * b.r * 0.3, b.y + math.cos(b.seed) * b.r * 0.3, b.r * 0.6)
      end
    end
  end
  -- wrecks, rubble and corpses
  for _, w in ipairs(d.wrecks) do
    local r = w.r or ((w.def and w.def.radius or 10) * 2)
    if onScreen(w.x, w.y, r * 2) then
      local life = w.kind == "corpse" and DC.CORPSE_LIFE or (w.short and 40 or DC.WRECK_LIFE)
      local a = fade(now, w.t, life)
      if w.kind == "rubble" then
        lg.setColor(0.07, 0.06, 0.05, 0.3 * a)
        lg.ellipse("fill", w.x, w.y, w.w * 0.42, w.h * 0.38)
        for i = 1, 12 do
          local s1 = math.sin(w.seed + i * 1.7)
          local s2 = math.cos(w.seed * 1.3 + i * 2.3)
          local bx, by = w.x + s1 * w.w * 0.32, w.y + s2 * w.h * 0.28
          local g = w.craft and 0.38 + (i % 3) * 0.06 or 0.22 + (i % 3) * 0.05
          lg.setColor(g, g * 0.95, g * 0.88, 0.9 * a)
          lg.push(); lg.translate(bx, by); lg.rotate(i * 0.9)
          local sz = 3 + (i % 4) * 2 + w.w * 0.02
          lg.rectangle("fill", -sz, -sz * 0.6, sz * 2, sz * 1.2)
          lg.pop()
        end
      else
        if w.kind == "wreck" then
          lg.setColor(0.06, 0.05, 0.04, 0.45 * a)
          lg.circle("fill", w.x, w.y, (w.def.radius or 10) * (w.air and 1.8 or 1.5))
        end
        local e = { key = w.key, class = w.class, def = w.def, x = w.x, y = w.y, angle = w.angle, turret = w.turret }
        local tc = require("src.defs").teamColor[w.team] or { 0.6, 0.6, 0.6 }
        local r_, g_, b_, shade
        if w.kind == "corpse" then
          -- dimmed and a little washed out
          r_, g_, b_, shade = 0.3 + tc[1] * 0.45, 0.3 + tc[2] * 0.45, 0.3 + tc[3] * 0.45, 0.55
        else
          -- burnt out: charcoal, with only a hint of whose it was
          r_, g_, b_, shade = 0.45 + tc[1] * 0.2, 0.42 + tc[2] * 0.2, 0.4 + tc[3] * 0.2, 0.3
        end
        if not SPR.draw(e, r_, g_, b_, a * 0.9, shade, true) then
          lg.setColor(0.15, 0.14, 0.13, a)
          lg.circle("fill", w.x, w.y, w.def.radius or 10)
        end
      end
    end
  end
  lg.pop()
end

-- over the units: smoke, fire, wakes and vapour trails
function DC.drawAir(world, x0, y0, x1, y1)
  local d = world.decor
  if not d then return end
  local now = world.time
  lg.push("all")
  for e, tr in pairs(d.trail) do
    if e.alive and #tr > 1 then
      for i = 2, #tr do
        local p0, p1 = tr[i - 1], tr[i]
        local age = now - p1.t
        local a = math.max(0, 0.35 - age * 0.18) * (i / #tr)
        if a > 0 then
          lg.setColor(1, 1, 1, a)
          lg.setLineWidth(2 + (1 - i / #tr) * 3)
          lg.line(p0.x, p0.y, p1.x, p1.y)
        end
      end
    elseif not e.alive then d.trail[e] = nil end
  end
  for _, p in ipairs(d.parts) do
    if p.x > x0 - 60 and p.x < x1 + 60 and p.y > y0 - 60 and p.y < y1 + 60 then
      local k = p.t / p.life
      if p.kind == "smoke" then
        local g = 0.2 + k * 0.25
        lg.setColor(g, g, g * 1.05, 0.42 * (1 - k))
        lg.circle("fill", p.x, p.y, p.size * (0.6 + k * 0.9))
      elseif p.kind == "fire" then
        lg.setBlendMode("add")
        lg.setColor(1, 0.5 + 0.3 * (1 - k), 0.15, 0.7 * (1 - k))
        lg.circle("fill", p.x, p.y, p.size * (1 - k * 0.5))
        lg.setBlendMode("alpha")
      elseif p.kind == "wake" then
        lg.setColor(0.85, 0.95, 1, 0.35 * (1 - k))
        lg.setLineWidth(2)
        lg.circle("line", p.x, p.y, p.size * (0.4 + k * 1.4))
      end
    end
  end
  lg.pop()
end

return DC
