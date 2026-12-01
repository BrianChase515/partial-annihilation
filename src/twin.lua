-- Commander Only (an Annihilation variant, prototype): you steer just your Commander, twin-stick
-- style, while the computer plays the whole RTS for every side - yours included. Every
-- Commander (yours and the computer's) carries three switchable guns:
--   Q  Cannon   fast shells: the all-rounder against units and other Commanders
--   E  Flak     bursts where you aim it: shreds aircraft, does nothing to the ground
--   R  Rockets  slow and heavy: breaks buildings and armour, easy to sidestep
-- Shots fly where they're aimed and hit the first enemy in their path; shots at a Commander
-- (from units and Commanders) are aimed too, at where he'll be, so they can be dodged.
-- Space dashes (a short burst you can't be hurt during), F pings "attack here", G calls nearby
-- units to guard you, H sends the army home. Kills feed a little metal and energy to your side.
local D = require("src.defs")
local U = require("src.util")

local TW = {}

TW.SPEED_MUL = 1.7
TW.DEBUG = tonumber(os.getenv("PA_TWINDBG") or "") -- the Commander moves like a shooter hero, not a slow builder
TW.DASH = { time = 0.2, speed = 470, invuln = 0.3, cooldown = 3.2 }
TW.SWAP = 0.28 -- seconds to change guns
TW.ZOOM = 1.3

TW.ORDER = { "cannon", "flak", "rockets" }
TW.WEAPONS = {
  cannon = {
    key = "cannon", name = "Cannon", hotkey = "Q", damage = 38, reload = 0.42, speed = 760, range = 340, splash = 0,
    targets = { land = true, sea = true }, cmdMul = 1.25, col = { 1, 0.85, 0.4 },
    desc = "Fast shells. Best against units and Commanders.",
  },
  flak = {
    key = "flak", name = "Flak", hotkey = "E", damage = 40, reload = 0.3, speed = 950, range = 440, splash = 55, burst = true,
    targets = { air = true }, col = { 0.55, 0.9, 1 },
    desc = "Bursts at the cursor. Shreds aircraft; useless on the ground.",
  },
  rockets = {
    key = "rockets", name = "Rockets", hotkey = "R", damage = 105, reload = 1.45, speed = 430, range = 400, splash = 46,
    targets = { land = true, sea = true }, bldMul = 2.2, heavyMul = 1.35, lightMul = 0.55, col = { 1, 0.5, 0.3 },
    desc = "Slow and heavy. Breaks buildings and armour; easy to dodge.",
  },
}
for _, w in pairs(TW.WEAPONS) do w.minRange = 0 end

TW.HELP = [[
COMMANDER ONLY  (prototype)

You are the Commander. The computer runs the whole war around you - every base and army,
yours included. Keep him alive: when he dies, your side loses.

MOVE AND SHOOT
  WASD or the arrow keys    move
  Mouse                     aim       Left button (hold)   fire
  Space (or Shift)          dash: a short burst nothing can hurt; about 3 s to recharge
  Shots fly where they're aimed and hit the first enemy in the way. Shots at a Commander
  are aimed at where he'll be - keep moving and they miss. Shells land on a spot: step out.

THREE GUNS
  Q  Cannon    fast shells; the all-rounder, best against units and Commanders
  E  Flak      bursts at the cursor; shreds aircraft, does nothing to the ground
  R  Rockets   slow and heavy; breaks buildings and armour, weak on light units
  Tab cycles. Swapping takes a moment.

LOOKING AROUND
  Hold right (or middle) button   look ahead toward the pointer; let go to come back
  Click or drag the minimap       look anywhere; C (or taking a hit) brings the camera back
  Mouse wheel                     zoom

YOUR SIDE
  F  attack here (at the cursor)      G  nearby units guard you for 90 s
  H  everyone back to defend the base Right-click the minimap: attack there
  Flak trucks ride with you once your side has some; units close by cover you when you're hurt.
  Your kills pay your side 30% of their metal and 12% of their energy.

LEVELS
  He levels from kills, as in Annihilation:  Z / X  pick an upgrade,  N  nuke at the cursor (level 5+).
  He repairs only at home (his drop pod).

CONTROLLER
  Left stick move   Right stick aim + fire (or hold RT)   A dash   LB / RB switch guns
  X / Y / B  Cannon / Flak / Rockets   D-pad up / left / down  attack / guard / defend
  D-pad right  take an upgrade   Back  camera back to him

Esc: menu    F1: close this]]

-- kills feed the army: this share of the victim's cost goes to the Commander's side
TW.BOUNTY = { metal = 0.3, energy = 0.12 }

---------------------------------------------------------------------------
-- Setup

-- what hurts the Commanders (for tuning: --twintest prints it)
function TW.noteDamage(world, o, amount, attacker)
  local st = o.twin.taken or {}
  o.twin.taken = st
  local k = "other"
  if attacker and attacker.def then
    if attacker.key == "commander" then k = "commander"
    elseif attacker.def.building then k = "tower"
    else k = attacker.key end
  end
  st[k] = (st[k] or 0) + amount
end

function TW.report(world)
  for t = 1, world.np do
    local c = world.teams[t].commander
    if c and c.twin then
      local parts = {}
      for k, v in pairs(c.twin.taken or {}) do parts[#parts + 1] = { k, v } end
      table.sort(parts, function(a, b) return a[2] > b[2] end)
      local ps = {}
      for i = 1, math.min(6, #parts) do ps[#ps + 1] = string.format("%s=%d", parts[i][1], parts[i][2]) end
      print(string.format("TWINSTAT T%d %s L%d kills %d dealt %d dashes %d retreats %d | taken %s", t, c.alive and "alive" or "DEAD",
        c.clevel or 0, c.twin.kills, c.twin.dealt or 0, c.twin.dashes or 0, c.twin.retreats or 0, table.concat(ps, " ")))
    end
  end
end

local function freeSpot(world, x, y, r)
  local map = world.map
  for k = 0, 11 do
    local a = k / 12 * math.pi * 2
    local px, py = x + math.cos(a) * r, y + math.sin(a) * r
    local tx, ty = map:tileAt(px, py)
    if tx >= 0 and ty >= 0 and tx < map.w and ty < map.h and map:passable("land", tx, ty) then return px, py end
  end
  return x, y
end

function TW.setup(game)
  local world = game.world
  world.twin = { pings = {} }
  world.official = false -- (a prototype: its games don't go on the high-score board)
  for t = 1, world.np do
    local c = world.teams[t].commander
    if c and c.key == "commander" then
      c.twin = { weapon = "cannon", vx = 0, vy = 0, dashCd = 0, swap = 0, bot = not world.humanTeams[t] or game.opts.autotest,
        kills = 0, face = { shake = 0, lastHp = c.hp, grin = -99, ouch = -99 } }
      c.orders = {}
      -- the Commander doesn't build in this mode: two constructors start the base instead
      for k = 1, 2 do
        local bx, by = freeSpot(world, c.x, c.y, 46 + k * 10)
        world:spawn("builder", t, bx, by, 1)
      end
    end
  end
  game.cam.zoom = TW.ZOOM
  game.showSidebar = false
end

local function aiOf(game, team)
  for _, ai in ipairs(game.ais) do if ai.team == team then return ai end end
end
TW.aiOf = aiOf

---------------------------------------------------------------------------
-- Shooting

local function weaponMods(e)
  return e.mods or {}
end

function TW.fire(world, e, ax, ay)
  local tw = e.twin
  local w = TW.WEAPONS[tw.weapon]
  local m = weaponMods(e)
  local dx, dy, len = U.norm(ax - e.x, ay - e.y)
  if len < 1 then dx, dy = math.cos(e.turret or 0), math.sin(e.turret or 0) end
  local range = w.range * (m.range or 1)
  local L = e.clevel or 0
  local dmg = w.damage * (1 + 0.06 * L) * (m.dmg or 1)
  local life = range
  if w.burst then life = U.clamp(len, 60, range) end -- flak bursts at the aim point
  local sx, sy = e.x + dx * 14, e.y + dy * 14
  world.projectiles[#world.projectiles + 1] = {
    aimed = true, x = sx, y = sy, sx = sx, sy = sy, tx = sx + dx * life, ty = sy + dy * life, dx = dx, dy = dy, left = life,
    speed = w.speed, damage = dmg, splash = math.max(w.splash, m.splash or 0), team = e.team,
    weapon = w, tw = w, source = e, hits = w.targets, burst = w.burst,
    hitsAir = m.hitsAir, -- (Flak Mount: every gun hits aircraft too)
  }
  e.reload = w.reload / (m.rof or 1) / (1 + 0.04 * L)
  e.turret = math.atan2(dy, dx)
  e.flash = 0.08
  if world.onFire then world.onFire(e, nil) end
end

-- a homing shot at a Commander becomes an aimed one: at where he'll be when it arrives
function TW.convertShot(world, p, shooter, o)
  local tw = o.twin
  local d = U.dist(p.x, p.y, o.x, o.y)
  local t = d / math.max(60, p.speed)
  local skill = 0.65 + math.random() * 0.4
  local px, py = o.x + (tw.vx or 0) * t * skill, o.y + (tw.vy or 0) * t * skill
  local dx, dy = U.norm(px - p.x, py - p.y)
  p.target, p.aimed = nil, true
  p.dx, p.dy = dx, dy
  p.left = d + 70
  p.tx, p.ty = p.x + dx * p.left, p.y + dy * p.left
  p.hits = p.weapon.targets or { land = true }
end

local function canHitAimed(world, p, o)
  if not o.alive or o.neutral or o.dormant or not o.team or not world:hostile(o.team, p.team) then return false end
  if o.fadeUntil and world.time < o.fadeUntil then return false end
  local dom = o.def.domain or "land"
  if o.def.building then dom = "land" end
  return p.hits[dom] or (p.hitsAir and dom == "air")
end

local function bounty(world, src, o)
  if not src or not src.twin or o.alive or not o.def.cost then return end
  local tm = world.teams[src.team]
  tm.metal = math.min(tm.mStore, tm.metal + (o.def.cost.metal or 0) * TW.BOUNTY.metal)
  tm.energy = math.min(tm.eStore, tm.energy + (o.def.cost.energy or 0) * TW.BOUNTY.energy)
  src.twin.kills = src.twin.kills + 1
  src.twin.face.grin = world.time
end

local function hitOne(world, p, o)
  local dmg = p.damage
  local w = p.tw
  if w then
    if o.def.building and w.bldMul then dmg = dmg * w.bldMul
    elseif w.heavyMul and ((o.def.hp or 0) >= 600 or o.key == "commander") then dmg = dmg * w.heavyMul
    elseif w.lightMul and (o.def.hp or 0) < 300 then dmg = dmg * w.lightMul end
    if w.cmdMul and o.key == "commander" then dmg = dmg * w.cmdMul end
  end
  local hp0 = o.hp
  world:damage(o, dmg, p.source)
  local src = p.source
  if src and src.twin then src.twin.dealt = (src.twin.dealt or 0) + math.max(0, hp0 - math.max(0, o.hp)) end
  bounty(world, p.source, o)
end

local function explode(world, p, x, y, direct)
  if p.splash > 0 then
    world:query(x, y, p.splash + 30, function(o)
      if canHitAimed(world, p, o) then
        local d = U.dist(x, y, o.x, o.y) - o.def.radius * 0.5
        if d < p.splash then
          local f = (o == direct) and 1 or (1 - math.max(0, d) / p.splash * 0.6)
          local dmg0 = p.damage
          p.damage = dmg0 * f
          hitOne(world, p, o)
          p.damage = dmg0
        end
      end
    end)
    world.effects[#world.effects + 1] = { kind = "splash", x = x, y = y, t = 0, life = 0.35, size = p.splash }
    if world.onImpact then world.onImpact(p) end
  elseif direct then
    hitOne(world, p, direct)
    world.effects[#world.effects + 1] = { kind = "hit", x = x, y = y, t = 0, life = 0.15, size = 6 }
  else
    world.effects[#world.effects + 1] = { kind = "hit", x = x, y = y, t = 0, life = 0.12, size = 3 }
  end
end

-- one step of a non-homing shot; returns true while it's still flying
function TW.stepShot(world, p, dt)
  local step = math.min(p.left, p.speed * dt)
  local x0, y0 = p.x, p.y
  local x1, y1 = x0 + p.dx * step, y0 + p.dy * step
  -- the first enemy whose body the segment passes through
  local best, bt
  world:query((x0 + x1) / 2, (y0 + y1) / 2, step / 2 + 40, function(o)
    if canHitAimed(world, p, o) then
      local r = o.def.building and o.def.radius * 0.8 or o.def.radius + 3
      local ox, oy = o.x - x0, o.y - y0
      local t = U.clamp(ox * p.dx + oy * p.dy, 0, step)
      local cx, cy = x0 + p.dx * t, y0 + p.dy * t
      if U.dist2(cx, cy, o.x, o.y) <= r * r and (not bt or t < bt) then best, bt = o, t end
    end
  end)
  if best then
    local hx, hy = x0 + p.dx * bt, y0 + p.dy * bt
    p.x, p.y, p.tx, p.ty = hx, hy, hx, hy
    explode(world, p, hx, hy, best)
    return false
  end
  p.x, p.y = x1, y1
  p.left = p.left - step
  if p.left <= 0.5 then
    -- out of range: shells and rockets burst where they land, tracers just fizzle
    explode(world, p, x1, y1, nil)
    return false
  end
  return true
end

---------------------------------------------------------------------------
-- Movement (shared by the player and the bots): ctl = { mx, my (-1..1), ax, ay (aim point),
-- fire, dash }

-- a step that won't catch on corners: if the straight move (with the world's own axis slide)
-- barely gets anywhere, try turning a little either way, the side we last slid to first
local TURNS = { 0.6, -0.6, 1.1, -1.1 }
local function step(world, e, mx, my)
  local x0, y0 = e.x, e.y
  world:tryMove(e, mx, my)
  local want = mx * mx + my * my
  if want < 0.01 or (e.x - x0) ^ 2 + (e.y - y0) ^ 2 >= want * 0.2 then return end
  local got, bx, by = (e.x - x0) ^ 2 + (e.y - y0) ^ 2, e.x, e.y
  local pref = e.twin.slide or 1
  for k = 1, #TURNS do
    local a = TURNS[k] * pref
    e.x, e.y = x0, y0
    local c, s = math.cos(a), math.sin(a)
    world:tryMove(e, mx * c - my * s, mx * s + my * c)
    local g = (e.x - x0) ^ 2 + (e.y - y0) ^ 2
    if g >= want * 0.35 then e.twin.slide = a > 0 and pref or -pref; return end
    if g > got then got, bx, by = g, e.x, e.y end
  end
  e.x, e.y = bx, by
end

local function moveBy(world, e, vx, vy, dt)
  local sub = math.max(1, math.ceil(math.sqrt(vx * vx + vy * vy) * dt / 10))
  for _ = 1, sub do step(world, e, vx * dt / sub, vy * dt / sub) end
end

function TW.updateCommander(world, e, dt)
  local tw = e.twin
  e.orders, e.chase = {}, nil -- (e.path stays: the bot keeps its route there)
  if tw.bot then TW.botThink(world, e, dt) end
  local ctl = tw.ctl or {}
  tw.dashCd = math.max(0, tw.dashCd - dt)
  tw.swap = math.max(0, tw.swap - dt)
  e.reload = math.max(0, (e.reload or 0) - dt)
  if ctl.weapon and ctl.weapon ~= tw.weapon and TW.WEAPONS[ctl.weapon] then
    tw.weapon, tw.swap = ctl.weapon, TW.SWAP
    e.reload = math.max(e.reload, TW.SWAP)
  end
  ctl.weapon = nil
  local px, py = e.x, e.y
  if tw.dashT and tw.dashT > 0 then
    tw.dashT = tw.dashT - dt
    moveBy(world, e, tw.dashX * TW.DASH.speed, tw.dashY * TW.DASH.speed, dt)
  else
    local mx, my = ctl.mx or 0, ctl.my or 0
    local m = math.sqrt(mx * mx + my * my)
    if m > 1 then mx, my = mx / m, my / m end
    if ctl.dash and tw.dashCd <= 0 then
      local dx, dy = mx, my
      if m < 0.2 then dx, dy = math.cos(e.angle or 0), math.sin(e.angle or 0) end
      dx, dy = U.norm(dx, dy)
      tw.dashT, tw.dashX, tw.dashY = TW.DASH.time, dx, dy
      tw.dashCd = TW.DASH.cooldown
      tw.dashes = (tw.dashes or 0) + 1
      e.dashInvuln = world.time + TW.DASH.invuln
      world.effects[#world.effects + 1] = { kind = "ping", x = e.x, y = e.y, t = 0, life = 0.35, r = 0.6, g = 0.9, b = 1 }
    elseif m > 0.05 then
      local sp = world:speedOf(e) * TW.SPEED_MUL
      moveBy(world, e, mx * sp, my * sp, dt)
      e.angle = math.atan2(my, mx)
    end
  end
  ctl.dash = nil
  e.moving = (e.x ~= px or e.y ~= py)
  if dt > 0 then
    tw.vx = tw.vx + ((e.x - px) / dt - tw.vx) * math.min(1, dt * 12)
    tw.vy = tw.vy + ((e.y - py) / dt - tw.vy) * math.min(1, dt * 12)
  end
  if ctl.ax then
    e.turret = math.atan2(ctl.ay - e.y, ctl.ax - e.x)
    if ctl.fire and e.reload <= 0 and not e.disarmed and not (tw.dashT and tw.dashT > 0) then
      TW.fire(world, e, ctl.ax, ctl.ay)
    end
  end
  -- the portrait: how hard he's been hit lately
  local f = tw.face
  if e.hp < f.lastHp - 0.5 then
    f.shake = math.min(1, f.shake + (f.lastHp - e.hp) / e.maxhp * 12 + 0.15)
    f.ouch = world.time
  end
  f.lastHp = e.hp
  f.shake = math.max(0, f.shake - dt * 2.5)
end

---------------------------------------------------------------------------
-- Computer Commanders. Every quarter second each one sizes up where he is - how fast what's
-- around could kill him (the AI's own commanderSafe), how much of his side is with him, whether
-- the ground ahead is under enemy towers - and picks a mode:
--   retreat  hurt, or something here could kill him fast: back along a real route to the safest
--            place (home if home is quiet, else wherever his guns and army are), shooting as he goes
--   fight    a target worth it in reach: strafe at range, dash across incoming shots
--   move     nothing in reach: walk (pathfinding) to where his army is, a little behind it
-- Enemy Commanders are only duelled when he's the stronger (health and level), or has the backing

local function strength(world, team, x, y, r, hostile)
  local s = 0
  world:query(x, y, r, function(o)
    if o.alive and o.team and o.def.weapon and (o.built or 1) >= 1 and not o.disarmed and not (o.twin and o.team == team) then
      local h = world:hostile(o.team, team)
      local v = o.key == "commander" and 900 * o.hp / o.maxhp or ((o.def.cost and o.def.cost.metal) or 100) * (o.def.building and 1.5 or 1)
      if h == hostile then s = s + v end
    end
  end)
  return s
end
TW.strength = strength

local function pickWeapon(o)
  if o.def.domain == "air" then return "flak" end
  if o.def.building or (o.def.hp or 0) >= 600 then return "rockets" end
  return "cannon"
end

-- the next step along a real route to (gx, gy) (the world's own pathfinding, re-planned when the
-- goal moves or every few seconds)
local function navDir(world, e, b, gx, gy)
  if U.dist2(e.x, e.y, gx, gy) < 50 * 50 then return 0, 0 end
  if not e.path or not e.destX or not b.navGX or U.dist2(b.navGX, b.navGY, gx, gy) > 110 * 110 or world.time > (b.navAt or 0) then
    e.path, e.destX, e.destY = nil, nil, nil
    world:setDest(e, gx, gy)
    b.navGX, b.navGY, b.navAt = gx, gy, world.time + 4
  end
  local p = e.path and e.path[e.pathI or 1]
  while p and e.pathI < #e.path and U.dist2(e.x, e.y, p.x, p.y) < 24 * 24 do
    e.pathI = e.pathI + 1
    p = e.path[e.pathI]
  end
  if not p then return U.norm(gx - e.x, gy - e.y) end
  local nx, ny = U.norm(p.x - e.x, p.y - e.y)
  return nx, ny
end

-- enemy towers covering a point (their total metal value, x1.5 as strength() counts them)
local function towerCover(world, team, x, y)
  local s = 0
  world:query(x, y, 520, function(o)
    if o.alive and o.def.building and o.def.weapon and (o.built or 1) >= 1 and o.team and world:hostile(o.team, team) then
      local r = (o.def.weapon.range or 0) + 30
      if U.dist2(o.x, o.y, x, y) < r * r then s = s + ((o.def.cost and o.def.cost.metal) or 150) * 1.5 end
    end
  end)
  return s
end

local function power(c)
  return c.hp * (1 + 0.12 * (c.clevel or 0)) * ((c.mods and c.mods.dmg) or 1)
end

function TW.botThink(world, e, dt)
  local tw = e.twin
  local b = tw.botS
  local tm = world.teams[e.team]
  local game = world.game
  if not b then
    local p = game and game.players and game.players[e.team]
    local lvl = (p and p.level) or 5
    b = { t = 0, strafe = 1, strafeT = 0, level = lvl, dodge = math.min(0.9, 0.25 + 0.065 * lvl), retreat = false, hist = {} }
    tw.botS = b
  end
  tw.ctl = tw.ctl or {}
  local ctl = tw.ctl
  -- incoming fire: dash (or sidestep) across its line
  b.dodgeScan = (b.dodgeScan or 0) - dt
  if b.dodgeScan <= 0 then
    b.dodgeScan = 0.1
    for _, p in ipairs(world.projectiles) do
      -- shells and bombs land on a fixed spot: step out of the blast before they arrive
      if not p.aimed and p.weapon and p.weapon.ballistic and world:hostile(p.team, e.team) then
        local r = (p.splash or 0) + e.def.radius + 12
        if U.dist2(p.tx, p.ty, e.x, e.y) < r * r and U.dist(p.x, p.y, p.tx, p.ty) / p.speed < 1.2 and math.random() < b.dodge + 0.1 then
          local ax, ay = U.norm(e.x - p.tx, e.y - p.ty)
          if ax == 0 and ay == 0 then ax, ay = math.cos(e.angle or 0), math.sin(e.angle or 0) end
          b.side = 1
          b.sideUntil = world.time + 0.5
          b.sideX, b.sideY = ax, ay
          b.shellDodge = world.time + 0.5
          if tw.dashCd <= 0 and p.damage >= 70 and e.hp < e.maxhp * 0.6 then ctl.dash = true; b.dashX, b.dashY = ax, ay end
          break
        end
      end
      if p.aimed and world:hostile(p.team, e.team) and U.dist2(p.x, p.y, e.x, e.y) < 230 * 230 then
        local ox, oy = e.x - p.x, e.y - p.y
        local along = ox * p.dx + oy * p.dy
        if along > 0 and along / p.speed < 0.45 then
          local cx, cy = p.x + p.dx * along, p.y + p.dy * along
          if U.dist2(cx, cy, e.x, e.y) < (e.def.radius + 10) ^ 2 and math.random() < b.dodge then
            b.side = (ox * -p.dy + oy * p.dx) >= 0 and 1 or -1
            b.sideUntil = world.time + 0.35
            b.sideX, b.sideY = -p.dy * b.side, p.dx * b.side
            if tw.dashCd <= 0 and (p.damage >= 60 or e.hp < e.maxhp * 0.5 or math.random() < 0.3) then
              ctl.dash = true
              b.dashX, b.dashY = -p.dy * b.side, p.dx * b.side
            end
            break
          end
        end
      end
    end
  end
  -- every frame: steer (the plan comes from the think below)
  local function steer()
    local mx, my = 0, 0
    if b.mode == "retreat" or b.mode == "move" then
      mx, my = navDir(world, e, b, b.gx, b.gy)
      -- (retreating with an enemy close: keep a little sideways motion, harder to hit)
      if b.mode == "retreat" and b.tgt then
        local px, py = -my * b.strafe, mx * b.strafe
        mx, my = mx + px * 0.35, my + py * 0.35
      end
    elseif b.mode == "fight" and b.tgt and b.tgt.alive then
      local tgt = b.tgt
      local d = U.dist(e.x, e.y, tgt.x, tgt.y)
      local rx, ry = U.norm(tgt.x - e.x, tgt.y - e.y)
      local radial = U.clamp((d - b.keep) / 80, -1, 1)
      local side = (b.sideUntil and world.time < b.sideUntil) and b.side or b.strafe
      mx, my = rx * radial - ry * side * 0.8, ry * radial + rx * side * 0.8
    end
    if b.sideUntil and world.time < b.sideUntil and b.sideX and (b.mode ~= "fight" or (b.shellDodge and world.time < b.shellDodge)) then
      -- sidestep across the shot's line
      mx, my = mx * 0.5 + b.sideX, my * 0.5 + b.sideY
    end
    if ctl.dash and b.dashX then mx, my = b.dashX, b.dashY; b.dashX = nil end
    ctl.mx, ctl.my = mx, my
  end
  -- aim every frame at the chosen target, leading it
  local function aim()
    local tgt = b.tgt
    if not tgt or not tgt.alive then
      ctl.fire = false
      ctl.ax, ctl.ay = e.x + math.cos(e.angle or 0) * 100, e.y + math.sin(e.angle or 0) * 100
      return
    end
    local w = TW.WEAPONS[ctl.weapon or tw.weapon]
    local d = U.dist(e.x, e.y, tgt.x, tgt.y)
    local vx, vy = 0, 0
    if tgt.twin then vx, vy = tgt.twin.vx, tgt.twin.vy
    elseif tgt.moving then
      local a = tgt.angle or 0
      local sp = world:speedOf(tgt)
      vx, vy = math.cos(a) * sp, math.sin(a) * sp
    end
    local tt = d / w.speed * (0.45 + 0.055 * b.level)
    ctl.ax = tgt.x + vx * tt + b.errX
    ctl.ay = tgt.y + vy * tt + b.errY
    ctl.fire = d <= w.range * 1.02 and not (w.targets.air and tgt.def.domain ~= "air") and not (w.targets.land and tgt.def.domain == "air")
  end
  b.t = b.t - dt
  if b.t > 0 then
    steer(); aim()
    return
  end
  b.t = 0.22 + math.random() * 0.08
  local ai = game and aiOf(game, e.team)
  local hpf = e.hp / e.maxhp
  local homeX, homeY = world:homeOf(e.team)
  homeX, homeY = homeX or tm.startX or e.x, homeY or tm.startY or e.y
  -- how fast he's losing health (over the last ~3 s)
  local h = b.hist
  h[#h + 1] = { t = world.time, hp = e.hp }
  while #h > 1 and world.time - h[1].t > 3 do table.remove(h, 1) end
  local lost = (h[1].hp - e.hp) / e.maxhp
  local killT = math.huge
  if ai and ai.commanderSafe then
    local _, kt = ai:commanderSafe(e, e.x, e.y, 420)
    killT = kt
  end
  local danger = strength(world, e.team, e.x, e.y, 450, true)
  local support = strength(world, e.team, e.x, e.y, 450, false) + 700 * hpf
  -- retreat: hurt, bleeding fast, or something here kills him in seconds; back when whole
  local cautious = 0.03 * (b.level - 5)
  if not b.retreat and (hpf < 0.4 + cautious or (hpf < 0.75 and (killT < 9 or lost > 0.28)) or (killT < 5 and danger > support)
    or (killT < 9 and danger > support * 1.3 + 400)) then -- (outgunned out there: leave while still healthy)
    b.retreat = true
    tw.retreats = (tw.retreats or 0) + 1
    -- where to: home if it's quiet there, else the safest place nearby (the AI's own choice)
    local hd = strength(world, e.team, homeX, homeY, 550, true)
    local hs = strength(world, e.team, homeX, homeY, 550, false)
    if hd > hs * 0.8 + 300 and ai and ai.escapePoint then
      b.rx, b.ry = ai:escapePoint(e)
    else
      b.rx, b.ry = homeX, homeY
    end
  elseif b.retreat then
    -- he only repairs at home: once home is quiet again, that's where he goes; out of the fight
    -- somewhere else (home overrun) he comes back in when it's calm and he's not badly hurt
    local away = U.dist2(b.rx, b.ry, homeX, homeY) > 300 * 300
    if danger == 0 then b.calm = (b.calm or 0) + 1 else b.calm = 0 end
    if away and b.calm >= 12 then
      local hd = strength(world, e.team, homeX, homeY, 550, true)
      if hd == 0 then b.rx, b.ry = homeX, homeY
      elseif hpf > 0.6 then b.retreat = false end
    end
    if hpf > 0.92 then b.retreat = false end
  end
  -- where to be (and the anchor his fights stay near): early on, at home; later a little behind his army, or where his player pinged
  b.frontT = (b.frontT or 0) - 1
  if b.frontT <= 0 then
    b.frontT = 6
    local sx, sy, n = 0, 0, 0
    for _, o in ipairs(world.entities) do
      if o.alive and o.team == e.team and o.def.weapon and not o.def.building and o.key ~= "commander"
        and o.def.domain == "land" and not o.disarmed and U.dist2(o.x, o.y, homeX, homeY) > 450 * 450 then
        sx, sy, n = sx + o.x, sy + o.y, n + 1
      end
    end
    local mx, my = world.map.w * world.T / 2, world.map.h * world.T / 2
    if world.time > 150 and n >= 4 then
      local ax, ay = sx / n, sy / n
      local bx, by = U.norm(homeX - ax, homeY - ay)
      b.fx, b.fy = ax + bx * 140, ay + by * 140
    else
      b.fx, b.fy = homeX + (mx - homeX) * 0.18, homeY + (my - homeY) * 0.18
    end
    local pg = world.twin.pings[world.ally[e.team]]
    if pg and pg.kind == "attack" and world.time < pg.untilT then b.fx, b.fy = pg.x, pg.y end
    if pg and pg.kind == "defend" and world.time < pg.untilT then b.fx, b.fy = homeX, homeY end
  end
  -- target: the most valuable thing in reach that's worth fighting for here
  local look = 520
  local towersHere = towerCover(world, e.team, e.x, e.y)
  local tgt, ts
  world:query(e.x, e.y, look, function(o)
    if o.alive and o.team and world:hostile(o.team, e.team) and not o.neutral and not o.dormant
      and not (o.fadeUntil and world.time < o.fadeUntil) and world:spotted(e, o) then
      local d = U.dist(e.x, e.y, o.x, o.y)
      -- (a leash: nothing that would drag him far from his army, unless it's on top of him)
      if d < look and (d < 260 or not b.fx or U.dist2(o.x, o.y, b.fx, b.fy) < 700 * 700) then
        local s = d
        local ok = true
        if o.key == "commander" then
          -- a duel only when he's the stronger, or has the backing
          if power(e) >= power(o) * 0.9 or support > danger * 1.3 then s = s - 260 else s = s + 150 end
        end
        if o.def.domain == "air" then s = s - 140 end
        if o.def.weapon then s = s - 80 end
        -- under their towers: only with an army there to take them
        if not b.retreat then
          local cover = towerCover(world, e.team, o.x, o.y)
          if cover > 0 and cover > (support - 700 * hpf) * 0.8 then
            if o.def.building and o.def.weapon and d > (o.def.weapon.range or 0) + 20 then ok = false
            elseif not o.def.building or not o.def.weapon then ok = false end
          end
        end
        if ok and (not ts or s < ts) then tgt, ts = o, s end
      end
    end
  end)
  -- already standing under towers he can't take on: back out
  if not b.retreat and towersHere > 0 and towersHere > (support - 700 * hpf) * 0.8 + 200 then
    b.retreat = true
    b.rx, b.ry = homeX, homeY
    b.backOut = world.time + 3
  end
  if b.backOut and world.time > b.backOut and towersHere == 0 and hpf > 0.6 then b.retreat, b.backOut = false, nil end
  b.tgt = tgt
  b.errX = (math.random() - 0.5) * (11 - b.level) * 3
  b.errY = (math.random() - 0.5) * (11 - b.level) * 3
  if tgt then
    local want = pickWeapon(tgt)
    if want ~= tw.weapon then ctl.weapon = want end
  elseif tw.weapon ~= "cannon" then
    ctl.weapon = "cannon"
  end
  b.strafeT = b.strafeT - 0.25
  if b.strafeT <= 0 then b.strafe, b.strafeT = -b.strafe, 1.2 + math.random() * 2 end
  if b.retreat then
    b.mode, b.gx, b.gy = "retreat", b.rx, b.ry
  elseif tgt then
    local w = TW.WEAPONS[ctl.weapon or tw.weapon]
    b.mode = "fight"
    b.keep = w.range * ((tgt.def.building and tgt.def.weapon) and 0.95 or 0.75)
    if tgt.key == "commander" and power(e) < power(tgt) then b.keep = w.range * 0.95 end
    if danger > support then b.keep = w.range * 0.95 end
  else
    b.mode, b.gx, b.gy = "move", b.fx, b.fy
  end
  if TW.DEBUG and world.time - (b.dbgT or -99) > 2 and (e.team == TW.DEBUG or TW.DEBUG == 0) then
    b.dbgT = world.time
    print(string.format("BOT t=%d T%d %s hp=%d%% killT=%.0f lost=%.2f dng=%d sup=%d home=%d tgt=%s twr=%d pathN=%d pos=%d,%d",
      world.time, e.team, b.mode, hpf * 100, math.min(killT, 99), lost, danger, support, U.dist(e.x, e.y, homeX, homeY),
      tgt and tgt.key or "-", towersHere, e.path and #e.path or 0, e.x, e.y))
  end
  steer(); aim()
end

---------------------------------------------------------------------------
-- The computer side's own upgrades and nukes (AI:update calls this instead of its Commander
-- logic in this mode; the player picks his own)

function TW.aiThink(ai)
  local w = ai.world
  local c = w.teams[ai.team].commander
  if not c or not c.alive or c.key ~= "commander" then return end
  if not w.humanTeams[ai.team] or (w.game and w.game.opts.autotest) then
    while #c.offers > 0 do w:chooseUpgrade(c, ai:pickUpgrade(c, c.offers[1])) end
    if w:canNuke(c) and w.time >= (ai.nextNuke or 0) then
      local x, y, score = ai:bestNukeTarget()
      if x and score >= 500 then
        w:launchNuke(c, x, y)
        ai.nextNuke = w.time + 30
      end
    end
  end
  -- the player's pings steer his side's army
  local pg = w.twin.pings[w.ally[ai.team]]
  if pg and not pg.done and w.humanTeams[pg.team] and ai.team == pg.team then
    pg.done = true
    TW.applyPing(ai, pg)
  end
  -- the side looks after its Commander: flak trucks ride with him once it has some, units close by
  -- cover him when he's in trouble, and a hurt enemy Commander in reach gets hunted down
  if ai.escortFlak and w.time > 200 then ai:escortFlak(c) end
  if ai.goForTheKill then ai:goForTheKill() end
  TW.coverCommander(ai, c)
  -- guards called with G go back to the army after a while
  if ai.twinGuards and w.time > (ai.twinGuardsUntil or 0) then TW.releaseGuards(ai) end
end

function TW.coverCommander(ai, c)
  local w = ai.world
  if w.time < (ai.nextCover or 0) then return end
  if not (c.lastHit and w.time - c.lastHit < 2.5) or c.hp > c.maxhp * 0.7 then return end
  local danger = strength(w, c.team, c.x, c.y, 500, true)
  if danger <= 0 then return end
  ai.nextCover = w.time + 3
  local near = {}
  for _, u in ipairs(w.entities) do
    if u.alive and u.team == ai.team and u.def.weapon and not u.def.building and u.key ~= "commander" and u.key ~= "builder"
      and not u.disarmed and u.def.domain ~= "sea" and u.def.domain ~= "sub" and not (ai.reserved and ai.reserved[u]) then
      local d = U.dist2(u.x, u.y, c.x, c.y)
      if d < 900 * 900 then near[#near + 1] = { u = u, d = d } end
    end
  end
  table.sort(near, function(a, b) return a.d < b.d end)
  for i = 1, math.min(6, #near) do
    local u = near[i].u
    w:issue(u, { type = "amove", x = c.x, y = c.y })
    ai.wave[u] = nil
  end
end

function TW.releaseGuards(ai)
  for u in pairs(ai.twinGuards or {}) do
    if ai.reserved then ai.reserved[u] = nil end
    if u.alive then u.orders = {} end
  end
  ai.twinGuards = nil
end

local function armyOf(ai, pred)
  local out = {}
  for _, e in ipairs(ai.world.entities) do
    if e.alive and e.team == ai.team and e.def.weapon and not e.def.building and e.key ~= "commander"
      and e.key ~= "builder" and (e.built or 1) >= 1 and not e.disarmed and (not pred or pred(e)) then
      out[#out + 1] = e
    end
  end
  return out
end

function TW.applyPing(ai, pg)
  local w = ai.world
  if pg.kind == "attack" then
    -- most of the army that isn't busy defending goes; waves launched in the next minute go too
    local n = 0
    for _, u in ipairs(armyOf(ai, function(u) return u.def.domain ~= "sea" and not (ai.reserved and ai.reserved[u]) end)) do
      if U.dist2(u.x, u.y, pg.x, pg.y) < 2600 * 2600 and math.random() < 0.75 then
        w:issue(u, { type = "amove", x = pg.x + math.random(-60, 60), y = pg.y + math.random(-60, 60) })
        ai.wave[u] = true
        n = n + 1
      end
    end
    pg.n = n
  elseif pg.kind == "defend" then
    local tm = w.teams[ai.team]
    local n = 0
    for _, u in ipairs(armyOf(ai, function(u) return u.def.domain ~= "sea" end)) do
      w:issue(u, { type = "amove", x = tm.startX + math.random(-140, 140), y = tm.startY + math.random(-140, 140) })
      ai.wave[u] = nil
      n = n + 1
    end
    pg.n = n
  elseif pg.kind == "rally" then
    local c = w.teams[ai.team].commander
    if not c or not c.alive then return end
    TW.releaseGuards(ai)
    local list = armyOf(ai, function(u) return u.def.domain ~= "sea" and U.dist2(u.x, u.y, c.x, c.y) < 1100 * 1100 end)
    table.sort(list, function(a, b) return U.dist2(a.x, a.y, c.x, c.y) < U.dist2(b.x, b.y, c.x, c.y) end)
    ai.twinGuards = {}
    ai.reserved = ai.reserved or {}
    for i = 1, math.min(6, #list) do
      local u = list[i]
      w:issue(u, { type = "guard", target = c })
      ai.wave[u] = nil
      ai.reserved[u] = true
      ai.twinGuards[u] = true
    end
    ai.twinGuardsUntil = w.time + 90
    pg.n = math.min(6, #list)
  end
end

-- for AI2:pickTarget: the player's "attack here" holds for a minute
function TW.pingTarget(ai)
  local w = ai.world
  local pg = w.twin and w.twin.pings[w.ally[ai.team]]
  if pg and pg.kind == "attack" and w.time < pg.untilT and pg.team == ai.team then return pg.x, pg.y end
end

function TW.ping(game, kind, x, y)
  local w = game.world
  local c = w.teams[1].commander
  if not c or not c.alive then return end
  if kind == "rally" or kind == "defend" then x, y = c.x, c.y end
  if kind == "defend" then x, y = w.teams[1].startX, w.teams[1].startY end
  w.twin.pings[w.ally[1]] = { kind = kind, x = x, y = y, team = 1, t = w.time, untilT = w.time + 60 }
  local col = kind == "attack" and { 1, 0.4, 0.3 } or (kind == "rally" and { 0.4, 1, 0.5 } or { 0.5, 0.7, 1 })
  w.effects[#w.effects + 1] = { kind = "ping", x = x, y = y, t = 0, life = 1.2, r = col[1], g = col[2], b = col[3] }
  if game.minimapPing then game:minimapPing(x, y, col) end
  game:notice(kind == "attack" and "Ping: attack here" or (kind == "rally" and "Ping: to me! Nearby units guard you" or "Ping: defend the base"), 1.6)
end

---------------------------------------------------------------------------
-- Player input (each frame, before the world steps)

local function padState()
  local js = love.joystick and love.joystick.getJoysticks() or {}
  for _, j in ipairs(js) do if j:isGamepad() and j:isConnected() then return j end end
end

local function axis2(j, ax, ay, dead)
  local x, y = j:getGamepadAxis(ax), j:getGamepadAxis(ay)
  local m = math.sqrt(x * x + y * y)
  if m < dead then return 0, 0, 0 end
  return x, y, math.min(1, m)
end

function TW.playerInput(game, dt)
  local w = game.world
  local c = w.teams[1].commander
  if not c or not c.alive or not c.twin or c.twin.bot then return end
  local ctl = c.twin.ctl or {}
  c.twin.ctl = ctl
  local kd = love.keyboard.isDown
  local mx, my = 0, 0
  if kd("a") or kd("left") then mx = mx - 1 end
  if kd("d") or kd("right") then mx = mx + 1 end
  if kd("w") or kd("up") then my = my - 1 end
  if kd("s") or kd("down") then my = my + 1 end
  local sx, sy = love.mouse.getPosition()
  local ax, ay = game:screenToWorld(sx, sy)
  local UI = require("src.ui")
  local fire = love.mouse.isDown(1) and not UI.overPanel(game, sx, sy) and not game.menuOpen
  for _, ob in ipairs(game.offerBtns or {}) do
    if sx >= ob.x and sx <= ob.x + ob.w and sy >= ob.y and sy <= ob.y + ob.h then fire = false end
  end
  local j = padState()
  if j then
    local lx, ly, lm = axis2(j, "leftx", "lefty", 0.2)
    if lm > 0 then mx, my = lx, ly; game.padAim = true end
    local rx, ry, rm = axis2(j, "rightx", "righty", 0.25)
    if rm > 0 then
      local wpn = TW.WEAPONS[c.twin.weapon]
      local reach = wpn.burst and (120 + rm * (wpn.range - 120)) or wpn.range * 0.8
      local nx, ny = U.norm(rx, ry)
      ax, ay = c.x + nx * reach, c.y + ny * reach
      game.padAimX, game.padAimY = ax, ay
      fire = fire or rm > 0.55 or j:getGamepadAxis("triggerright") > 0.4
      game.padAim = true
    elseif game.padAim and game.padAimX then
      ax, ay = game.padAimX + c.twin.vx * dt, game.padAimY + c.twin.vy * dt
      game.padAimX, game.padAimY = ax, ay
    end
  end
  ctl.mx, ctl.my, ctl.ax, ctl.ay, ctl.fire = mx, my, ax, ay, fire
end

local PASS = { escape = true, f1 = true, f2 = true, f3 = true, f4 = true, f5 = true, f6 = true, f7 = true, f8 = true,
  f9 = true, f10 = true, f11 = true, f12 = true, pause = true, ["="] = true, ["-"] = true, ["+"] = true, kp_plus = true, kp_minus = true }

-- returns true when the key was this mode's (or is swallowed: RTS keys do nothing here)
function TW.keypressed(game, key)
  if PASS[key] then return false end
  local w = game.world
  local c = w.teams[1].commander
  if not c or not c.alive or not c.twin then return false end
  local ctl = c.twin.ctl or {}
  c.twin.ctl = ctl
  local sx, sy = love.mouse.getPosition()
  local wx, wy = game:screenToWorld(sx, sy)
  if key == "q" then ctl.weapon = "cannon"
  elseif key == "e" then ctl.weapon = "flak"
  elseif key == "r" then ctl.weapon = "rockets"
  elseif key == "space" or key == "lshift" or key == "rshift" then ctl.dash = true
  elseif key == "f" then TW.ping(game, "attack", wx, wy)
  elseif key == "g" then TW.ping(game, "rally")
  elseif key == "h" then TW.ping(game, "defend")
  elseif key == "z" or key == "x" then game:pickUpgrade(key == "z" and 1 or 2)
  elseif key == "n" then
    if w:canNuke(c) then
      w:launchNuke(c, wx, wy)
      game:notice("NUKE launched", 2)
    else
      game:notice(c.nukeReady and "Nuke not ready yet" or "The Nuke unlocks at Commander level 5", 1.5)
    end
  elseif key == "c" or key == "home" then TW.snapBack(game)
  elseif key == "tab" then
    local i = 1
    for k, n in ipairs(TW.ORDER) do if n == c.twin.weapon then i = k end end
    ctl.weapon = TW.ORDER[i % #TW.ORDER + 1]
  end
  return true
end

function TW.padPressed(game, b)
  local c = game.world.teams[1].commander
  if not c or not c.alive or not c.twin then return false end
  local ctl = c.twin.ctl or {}
  c.twin.ctl = ctl
  local i = 1
  for k, n in ipairs(TW.ORDER) do if n == c.twin.weapon then i = k end end
  if b == "a" or b == "leftstick" then ctl.dash = true
  elseif b == "rightshoulder" then ctl.weapon = TW.ORDER[i % #TW.ORDER + 1]
  elseif b == "leftshoulder" then ctl.weapon = TW.ORDER[(i - 2) % #TW.ORDER + 1]
  elseif b == "x" then ctl.weapon = "cannon"
  elseif b == "y" then ctl.weapon = "flak"
  elseif b == "b" then ctl.weapon = "rockets"
  elseif b == "dpup" then TW.ping(game, "attack", game.padAimX or c.x, game.padAimY or c.y)
  elseif b == "dpleft" then TW.ping(game, "rally")
  elseif b == "dpdown" then TW.ping(game, "defend")
  elseif b == "dpright" then game:pickUpgrade(1)
  elseif b == "back" then TW.snapBack(game)
  else return false end
  return true
end

---------------------------------------------------------------------------
-- Camera: follows the Commander, leaning toward where he aims

function TW.updateCamera(game, dt)
  local w = game.world
  local c = w.teams[1].commander
  if not c or not c.alive then return false end
  local UI = require("src.ui")
  -- looking round the map from the minimap: the camera stays put until C, or until he's hit
  if game.twinFree then
    if c.lastHit and w.time - c.lastHit < 0.2 and (game.twinFreeAt or 0) < c.lastHit then
      game.twinFree = nil
      game:notice("Under fire - camera back on your Commander", 1.5)
    else
      if not game.twinFreeAt then game.twinFreeAt = w.time end
      return true
    end
  end
  game.twinFreeAt = nil
  local vw, vh = game:viewSize()
  local z = game.cam.zoom
  local ctl = c.twin and c.twin.ctl
  local lx, ly = 0, 0
  local sx, sy = love.mouse.getPosition()
  local peek = (love.mouse.isDown(2) or love.mouse.isDown(3)) and not UI.overPanel(game, sx, sy)
  if peek then
    -- peek: hold the right (or middle) button and the view slides toward the pointer, up to
    -- about a screen away; let go and it comes back
    local cx, cy = vw / 2, (vh - UI.PANEL_H + UI.TOP_H) / 2
    lx, ly = (sx - cx) / z * 1.25, (sy - cy) / z * 1.25
    game.twinPeek = true
  elseif ctl and ctl.ax then
    game.twinPeek = nil
    lx, ly = (ctl.ax - c.x) * 0.25, (ctl.ay - c.y) * 0.25
    local m = math.sqrt(lx * lx + ly * ly)
    if m > 140 then lx, ly = lx / m * 140, ly / m * 140 end
  end
  local tx = c.x + lx - vw / 2 / z
  local ty = c.y + ly - (vh - UI.PANEL_H + UI.TOP_H) / 2 / z
  local k = math.min(1, dt * (peek and 4 or 7))
  game.cam.x = game.cam.x + (tx - game.cam.x) * k
  game.cam.y = game.cam.y + (ty - game.cam.y) * k
  game:clampCam()
  return true
end

-- back to the Commander (C, or the gamepad's Back button)
function TW.snapBack(game)
  game.twinFree, game.twinFreeAt = nil, nil
end

function TW.wheel(game, dy)
  local mx, my = love.mouse.getPosition()
  game:zoomAt(mx, my, dy > 0 and 1.1 or 1 / 1.1)
  game.cam.zoom = U.clamp(game.cam.zoom, 0.7, 1.9)
end

---------------------------------------------------------------------------
-- Drawing: the reticle and aim line in the world, the HUD bar with his portrait

function TW.drawWorld(game)
  local lg = love.graphics
  local c = game.world.teams[1].commander
  if not c or not c.alive or not c.twin then return end
  local ctl = c.twin.ctl
  if not ctl or not ctl.ax then return end
  local wpn = TW.WEAPONS[c.twin.weapon]
  local col = wpn.col
  local dx, dy, len = U.norm(ctl.ax - c.x, ctl.ay - c.y)
  local reach = math.min(len, wpn.range)
  lg.setLineWidth(1.5 / game.cam.zoom)
  lg.setColor(col[1], col[2], col[3], 0.22)
  lg.line(c.x + dx * 18, c.y + dy * 18, c.x + dx * reach, c.y + dy * reach)
  -- range ring, faint
  lg.setColor(col[1], col[2], col[3], 0.07)
  lg.circle("line", c.x, c.y, wpn.range)
  -- reticle (flak: where it will burst)
  local rx, ry = ctl.ax, ctl.ay
  if wpn.burst then rx, ry = c.x + dx * U.clamp(len, 60, wpn.range), c.y + dy * U.clamp(len, 60, wpn.range) end
  local ready = (c.reload or 0) <= 0
  lg.setColor(col[1], col[2], col[3], ready and 0.9 or 0.45)
  local r = wpn.burst and 14 or 9
  lg.circle("line", rx, ry, r)
  lg.line(rx - r - 5, ry, rx - r + 3, ry); lg.line(rx + r - 3, ry, rx + r + 5, ry)
  lg.line(rx, ry - r - 5, rx, ry - r + 3); lg.line(rx, ry + r - 3, rx, ry + r + 5)
  if wpn.burst then
    lg.setColor(col[1], col[2], col[3], 0.15)
    lg.circle("line", rx, ry, wpn.splash)
  end
  if c.twin.dashT and c.twin.dashT > 0 then
    lg.setColor(0.6, 0.9, 1, 0.35)
    lg.circle("fill", c.x, c.y, c.def.radius + 6)
  end
  lg.setLineWidth(1)
end

-- the portrait: the Commander's war-machine head, drawn in code - angular gunmetal plates, a
-- heavy brow over slanted red optics, a slatted jaw. It cracks, sheds a plate, leaks, smokes and
-- sparks as he loses health; it shakes and glances toward a hit; on a kill the optics flare and
-- the jaw drops open on the furnace behind it
local function poly(cx, cy, s, t, dx, dy)
  local out = {}
  for i = 1, #t, 2 do
    out[i] = cx + (t[i] + (dx or 0)) * s
    out[i + 1] = cy + (t[i + 1] + (dy or 0)) * s
  end
  return out
end
local function mirror(t)
  local out = {}
  for i = 1, #t, 2 do out[i], out[i + 1] = -t[i], t[i + 1] end
  return out
end

local HEAD = { -0.27, -0.38, 0.27, -0.38, 0.36, -0.22, 0.35, 0.06, 0.24, 0.27, 0.11, 0.40, -0.11, 0.40, -0.24, 0.27, -0.35, 0.06, -0.36, -0.22 }
local BROW = { -0.37, -0.21, 0.37, -0.21, 0.36, -0.13, 0.05, -0.02, 0, -0.05, -0.05, -0.02, -0.36, -0.13 }
local SOCKET = { -0.31, -0.11, -0.06, 0.0, -0.08, 0.06, -0.30, -0.03 }
local EYE = { -0.27, -0.075, -0.09, 0.005, -0.10, 0.035, -0.265, -0.035 }
local EYE_THIN = { -0.27, -0.06, -0.09, 0.015, -0.10, 0.025, -0.265, -0.045 }
local JAW = { -0.17, 0.13, 0.17, 0.13, 0.13, 0.35, -0.13, 0.35 }
local TORN = { 0.12, -0.38, 0.27, -0.38, 0.36, -0.22, 0.30, -0.12, 0.17, -0.2 }

function TW.drawFace(game, c, x, y, s)
  local lg = love.graphics
  local w = game.world
  local tw = c.twin
  local f = tw and tw.face or { shake = 0, grin = -99, ouch = -99 }
  local now = w.time
  local hpf = c.alive and c.hp / c.maxhp or 0
  local stage = c.alive and math.min(4, math.floor((1 - hpf) * 5)) or 5 -- 0 pristine .. 4 wrecked, 5 dead
  local shake = f.shake or 0
  local ox = (love.math.noise(now * 31, 1) - 0.5) * 14 * shake
  local oy = (love.math.noise(now * 29, 7) - 0.5) * 10 * shake
  local cx, cy = x + s / 2 + ox, y + s / 2 + oy
  local R = require("src.render")
  local tr, tg, tb = R.teamColor(c.team)
  local ouch = now - (f.ouch or -99) < 0.18
  local grin = stage < 5 and now - (f.grin or -99) < 1.2
  -- the screen: near black, a red under-glow, scanlines
  lg.setColor(0.025, 0.02, 0.025)
  lg.rectangle("fill", x, y, s, s, 6)
  lg.setScissor(x, y, s, s)
  lg.setColor(0.35, 0.03, 0.02, ouch and 0.5 or 0.12 + 0.05 * stage)
  lg.circle("fill", x + s / 2, y + s * 0.62, s * 0.55)
  -- head
  local dim = 1 - 0.08 * math.min(stage, 4)
  lg.setColor(0.17 * dim, 0.18 * dim, 0.2 * dim)
  lg.polygon("fill", poly(cx, cy, s, HEAD))
  -- plate seams and the crest (team colour, a thin strip)
  lg.setColor(0.09, 0.09, 0.1)
  lg.setLineWidth(1.5)
  lg.line(cx - s * 0.36, cy - s * 0.22, cx - s * 0.2, cy - s * 0.3, cx - s * 0.07, cy - s * 0.38)
  lg.line(cx + s * 0.36, cy - s * 0.22, cx + s * 0.2, cy - s * 0.3, cx + s * 0.07, cy - s * 0.38)
  lg.line(cx - s * 0.35, cy + s * 0.06, cx - s * 0.2, cy + s * 0.1)
  lg.line(cx + s * 0.35, cy + s * 0.06, cx + s * 0.2, cy + s * 0.1)
  lg.setColor(tr * 0.75 * dim, tg * 0.75 * dim, tb * 0.75 * dim)
  lg.polygon("fill", poly(cx, cy, s, { -0.025, -0.38, 0.025, -0.38, 0.012, -0.22, -0.012, -0.22 }))
  -- the brow: a heavy V over the optics
  lg.setColor(0.1 * dim, 0.105 * dim, 0.12 * dim)
  lg.polygon("fill", poly(cx, cy, s, BROW))
  lg.setColor(0.3, 0.31, 0.34, 0.6)
  lg.line(poly(cx, cy, s, { -0.36, -0.13, -0.05, -0.02, 0, -0.05, 0.05, -0.02, 0.36, -0.13 }))
  -- cheek vents
  lg.setColor(0.05, 0.05, 0.06)
  for k = 0, 2 do
    local vy = 0.1 + k * 0.045
    lg.polygon("fill", poly(cx, cy, s, { -0.31, vy, -0.2, vy + 0.015, -0.2, vy + 0.03, -0.31, vy + 0.015 }))
    lg.polygon("fill", poly(cx, cy, s, { 0.31, vy, 0.2, vy + 0.015, 0.2, vy + 0.03, 0.31, vy + 0.015 }))
  end
  -- rivets
  lg.setColor(0.32, 0.33, 0.36)
  for _, p in ipairs({ { -0.3, -0.27 }, { 0.3, -0.27 }, { -0.28, 0.17 }, { 0.28, 0.17 }, { -0.08, 0.36 }, { 0.08, 0.36 } }) do
    lg.circle("fill", cx + p[1] * s, cy + p[2] * s, s * 0.012)
  end
  -- the jaw: slatted, and on a kill it drops open on a red furnace
  local jd = grin and 0.045 or 0
  if grin then
    lg.setColor(1, 0.25, 0.08, 0.9)
    lg.polygon("fill", poly(cx, cy, s, { -0.15, 0.14, 0.15, 0.14, 0.12, 0.3, -0.12, 0.3 }))
  end
  lg.setColor(0.13 * dim, 0.135 * dim, 0.15 * dim)
  lg.polygon("fill", poly(cx, cy, s, JAW, 0, jd))
  lg.setColor(0.04, 0.04, 0.05)
  for k = -2, 2 do
    local sx = k * 0.05
    lg.line(cx + sx * s, cy + (0.16 + jd) * s, cx + sx * 0.8 * s, cy + (0.32 + jd) * s)
  end
  -- optics: slanted red slits under the brow, glowing; they look toward a hit, narrow on a dash,
  -- flare white-hot when hit or on a kill, flicker when he's wrecked
  lg.setColor(0.01, 0.01, 0.01)
  lg.polygon("fill", poly(cx, cy, s, SOCKET))
  lg.polygon("fill", poly(cx, cy, s, mirror(SOCKET)))
  if stage < 5 then
    local look = 0
    if c.hitFrom and now - c.hitFrom.t < 1.2 then look = U.clamp((c.hitFrom.x - c.x) / 200, -1, 1) * 0.025 end
    local flick = stage >= 3 and love.math.noise(now * 9, 3) < 0.2 + 0.1 * stage
    local thin = tw and tw.dashT and tw.dashT > 0
    local shape = thin and EYE_THIN or EYE
    local hot = ouch or grin
    local pulse = 0.85 + 0.15 * math.sin(now * 3)
    for k = -1, 1, 2 do
      local dead = stage >= 4 and k == -1 -- (the left optic is out once he's badly hurt)
      local t = k == -1 and shape or mirror(shape)
      if dead then
        lg.setColor(0.15, 0.03, 0.02)
        lg.polygon("fill", poly(cx, cy, s, t, look))
      elseif not flick then
        lg.setBlendMode("add")
        local ex = cx + (k * 0.18 + look) * s
        local ey = cy - s * 0.035
        lg.setColor(1, 0.12, 0.04, (hot and 0.4 or 0.22) * pulse)
        lg.circle("fill", ex, ey, s * (hot and 0.16 or 0.12))
        lg.setColor(1, 0.1, 0.03, 0.2 * pulse)
        lg.circle("fill", ex, ey, s * 0.07)
        lg.setBlendMode("alpha")
        if hot then lg.setColor(1, 0.85, 0.6) else lg.setColor(1, 0.16 * pulse, 0.06) end
        lg.polygon("fill", poly(cx, cy, s, t, look))
        lg.setColor(1, 0.75, 0.55, hot and 0.9 or 0.5)
        lg.line(poly(cx, cy, s, { t[1], t[2] + 0.02, t[3], t[4] + 0.01 }, look))
      end
    end
  end
  -- damage: scored metal, cracks, a torn plate with live wiring, leaking oil, smoke and sparks
  lg.setLineWidth(1.5)
  if stage >= 1 then
    lg.setColor(0.42, 0.43, 0.46, 0.7)
    lg.line(cx - s * 0.3, cy - s * 0.3, cx - s * 0.16, cy - s * 0.25)
    lg.line(cx + s * 0.14, cy + s * 0.2, cx + s * 0.3, cy + s * 0.12)
    lg.line(cx - s * 0.12, cy + s * 0.05, cx - s * 0.04, cy + s * 0.09)
  end
  if stage >= 2 then
    lg.setColor(0.02, 0.02, 0.02)
    lg.line(cx - s * 0.36, cy - s * 0.0, cx - s * 0.24, cy + s * 0.05, cx - s * 0.27, cy + s * 0.15, cx - s * 0.17, cy + s * 0.22)
    lg.line(cx + s * 0.04, cy - s * 0.38, cx + s * 0.08, cy - s * 0.3, cx + s * 0.03, cy - s * 0.25)
  end
  if stage >= 3 then
    lg.setColor(0.04, 0.03, 0.03)
    lg.polygon("fill", poly(cx, cy, s, TORN))
    lg.setColor(0.95, 0.5, 0.15, 0.85)
    lg.line(cx + s * 0.2, cy - s * 0.33, cx + s * 0.25, cy - s * 0.24, cx + s * 0.3, cy - s * 0.2)
    lg.setColor(0.25, 0.55, 0.9, 0.85)
    lg.line(cx + s * 0.24, cy - s * 0.36, cx + s * 0.28, cy - s * 0.28)
    lg.setColor(0.04, 0.035, 0.03, 0.95)
    lg.rectangle("fill", cx - s * 0.2, cy + s * 0.02, s * 0.022, s * (0.1 + 0.015 * math.sin(now * 2)))
  end
  if stage >= 2 and c.alive then
    local n = stage * 2
    for k = 1, n do
      local ph = (now * 0.6 + k / n) % 1
      local sx = cx + s * 0.24 + math.sin(k * 2.3 + now) * s * 0.05
      local sy = cy - s * 0.26 - ph * s * 0.4
      lg.setColor(0.3, 0.3, 0.32, 0.45 * (1 - ph))
      lg.circle("fill", sx, sy, s * (0.03 + 0.06 * ph))
    end
  end
  if stage >= 3 and c.alive and love.math.noise(now * 6, 11) > 0.6 then
    lg.setColor(1, 0.9, 0.45)
    local sx, sy = cx + s * 0.26, cy - s * 0.26
    for k = 1, 4 do
      local a = k * 1.7 + now * 13
      lg.line(sx, sy, sx + math.cos(a) * s * 0.07, sy + math.sin(a) * s * 0.07)
    end
  end
  -- scanlines over everything (a combat monitor, not a cartoon)
  lg.setColor(0, 0, 0, 0.22)
  for k = 0, s, 3 do lg.rectangle("fill", x, y + k, s, 1) end
  if stage >= 5 then
    lg.setColor(0, 0, 0, 0.6)
    lg.rectangle("fill", x, y, s, s)
    lg.setColor(0.7, 0.08, 0.04, 0.25 + 0.1 * math.sin(now * 5))
    for k = 0, s, 4 do lg.line(x, y + k, x + s, y + k) end
    lg.setFont(R.font(13))
    lg.setColor(1, 0.3, 0.2)
    lg.printf("SIGNAL LOST", x, y + s / 2 - 8, s, "center")
  end
  lg.setScissor()
  lg.setLineWidth(1)
  lg.setColor(0.5, 0.12, 0.08, 0.9)
  lg.rectangle("line", x, y, s, s, 6)
end

-- the bar: stats | face | guns | dash | nuke, centred as one group right of the minimap
function TW.drawHUD(game, L)
  local lg = love.graphics
  local R = require("src.render")
  local UI = require("src.ui")
  local font = R.font
  local w = game.world
  local c = w.teams[1].commander
  if not c or c.key ~= "commander" then return end
  local W = lg.getWidth()
  local x0 = L.infoX
  local y0 = L.panelY + 12
  local s = UI.PANEL_H - 40
  local statW, gunW, dashW, nukeW, gap = 170, 282, 104, 104, 18
  local total = statW + gap + s + gap + gunW + gap + dashW + gap + nukeW
  local gx = math.floor(x0 + math.max(0, (W - 12 - x0 - total) / 2))
  local tw = c.twin
  -- stats
  local hpf = c.alive and c.hp / c.maxhp or 0
  local sx = gx
  lg.setFont(font(13))
  lg.setColor(0.6, 0.66, 0.74)
  lg.print("HEALTH", sx, y0 + 4)
  lg.setFont(font(40))
  if hpf > 0.6 then lg.setColor(0.85, 0.95, 0.85) elseif hpf > 0.3 then lg.setColor(1, 0.8, 0.35) else lg.setColor(1, 0.35, 0.25) end
  local sh = tw and tw.face.shake or 0
  lg.print(string.format("%d%%", math.floor(hpf * 100 + 0.5)), sx + (math.random() - 0.5) * 6 * sh, y0 + 20)
  lg.setFont(font(12))
  lg.setColor(0.6, 0.66, 0.74)
  lg.print(string.format("%d / %d", math.floor(math.max(0, c.hp)), c.maxhp), sx, y0 + 70)
  local status
  if not c.alive then status = "DESTROYED"
  elseif c.healing and c.healing > 0 and c.hp < c.maxhp then status = "repairing at base"
  elseif w.time - (c.lastHit or -99) < 1.2 then status = "UNDER FIRE" end
  if status then
    local ok = status == "repairing at base"
    lg.setColor(ok and 0.5 or 1, ok and 1 or 0.4, 0.35)
    lg.print(status, sx, y0 + 88)
  end
  lg.setColor(0.95, 0.85, 0.5)
  lg.setFont(font(13))
  lg.print(string.format("LEVEL %d", c.clevel or 0), sx, y0 + 108)
  local xf = R.cmdXP and select(1, R.cmdXP(c)) or 0
  lg.setColor(0.1, 0.08, 0.2)
  lg.rectangle("fill", sx, y0 + 128, statW - 10, 6, 2)
  lg.setColor(0.65, 0.55, 1)
  lg.rectangle("fill", sx, y0 + 128, (statW - 10) * xf, 6, 2)
  lg.setFont(font(11))
  lg.setColor(0.6, 0.66, 0.74)
  lg.print(string.format("kills %d", tw and tw.kills or 0), sx, y0 + 140)
  -- the face
  local fx = sx + statW + gap
  TW.drawFace(game, c, fx, y0, s)
  -- guns: Q E R, the one in hand lit, its reload filling
  local wx = fx + s + gap
  lg.setFont(font(13))
  lg.setColor(0.6, 0.66, 0.74)
  lg.print("WEAPON", wx, y0 + 4)
  for i, k in ipairs(TW.ORDER) do
    local wp = TW.WEAPONS[k]
    local bx, by, bw, bh = wx + (i - 1) * 96, y0 + 24, 90, 64
    local on = tw and tw.weapon == k
    lg.setColor(on and 0.14 or 0.08, on and 0.17 or 0.1, on and 0.22 or 0.13, 0.95)
    lg.rectangle("fill", bx, by, bw, bh, 6)
    local col = wp.col
    lg.setColor(col[1], col[2], col[3], on and 1 or 0.35)
    lg.setLineWidth(on and 2 or 1)
    lg.rectangle("line", bx, by, bw, bh, 6)
    lg.setFont(font(18))
    lg.print(wp.hotkey, bx + 8, by + 6)
    lg.setFont(font(13))
    lg.print(wp.name, bx + 8, by + 34)
    if on then
      local frac = 1
      local full = wp.reload / ((c.mods and c.mods.rof) or 1)
      if (c.reload or 0) > 0 then frac = 1 - U.clamp(c.reload / math.max(full, TW.SWAP), 0, 1) end
      lg.setColor(col[1], col[2], col[3], 0.8)
      lg.rectangle("fill", bx + 6, by + bh - 9, (bw - 12) * frac, 4, 2)
    end
  end
  lg.setLineWidth(1)
  if tw then
    lg.setFont(font(11))
    lg.setColor(0.65, 0.72, 0.8)
    lg.printf(TW.WEAPONS[tw.weapon].desc, wx, y0 + 94, gunW)
  end
  -- dash and nuke: two small cooldown tiles
  local function tile(tx, title, key, ready, label, frac, col)
    lg.setFont(font(13))
    lg.setColor(0.6, 0.66, 0.74)
    lg.print(title, tx, y0 + 4)
    lg.setColor(0.08, 0.1, 0.13)
    lg.rectangle("fill", tx, y0 + 24, dashW, 64, 6)
    lg.setColor(col[1], col[2], col[3], ready and 0.9 or 0.35)
    lg.rectangle("line", tx, y0 + 24, dashW, 64, 6)
    lg.rectangle("fill", tx + 6, y0 + 79, (dashW - 12) * U.clamp(frac, 0, 1), 4, 2)
    lg.setFont(font(15))
    lg.print(label, tx + 10, y0 + 32)
    lg.setFont(font(11))
    lg.print(key, tx + 10, y0 + 56)
  end
  local dx = wx + gunW + gap
  local cd = tw and tw.dashCd or 0
  tile(dx, "DASH", "Space", cd <= 0, cd <= 0 and "READY" or string.format("%.1fs", cd), 1 - cd / TW.DASH.cooldown, { 0.6, 0.9, 1 })
  local nx = dx + dashW + gap
  local n = w:nukesReady(c)
  local nlabel, nfrac
  if not c.nukeReady then nlabel, nfrac = "Lv 5", (c.clevel or 0) / 5
  elseif n > 0 then nlabel, nfrac = n > 1 and ("READY x" .. n) or "READY", 1
  else
    -- (one more each level from 5 on)
    nlabel, nfrac = "Lv " .. ((c.clevel or 0) + 1), R.cmdXP and select(1, R.cmdXP(c)) or 0
  end
  if nx + nukeW <= W - 8 then tile(nx, "NUKE", "N", n > 0, nlabel, nfrac, { 1, 0.4, 0.25 }) end
  -- help line
  lg.setFont(font(11))
  lg.setColor(0.5, 0.56, 0.64)
  local help = "WASD / arrows move  ·  mouse aim, left button fire  ·  Q/E/R guns  ·  Space dash  ·  hold right button: look ahead  ·  minimap: look (C back)  ·  F attack here  ·  G guard me  ·  H defend  ·  N nuke  ·  Z/X upgrades"
  lg.printf(help, x0, L.panelY + UI.PANEL_H - 18, W - x0 - 12, "center")
  if game.twinFree and c.alive then
    local msg = "Looking around  -  C (or a hit) brings the camera back"
    lg.setFont(font(15))
    local tw2 = font(15):getWidth(msg) + 28
    lg.setColor(0.05, 0.07, 0.1, 0.85)
    lg.rectangle("fill", W / 2 - tw2 / 2, L.panelY - 44, tw2, 30, 6)
    lg.setColor(1, 0.85, 0.4)
    lg.print(msg, W / 2 - tw2 / 2 + 14, L.panelY - 38)
  end
  local pg = w.twin.pings[w.ally[1]]
  if pg and w.time - pg.t < 6 and pg.n then
    lg.setColor(0.7, 0.9, 0.7)
    lg.print(string.format("%d units answered your ping", pg.n), gx, L.panelY - 22)
  end
end

return TW
