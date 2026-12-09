-- Commander Wars (an Annihilation variant, prototype): you steer just your Commander, twin-stick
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
local ICONS = require("src.icons")

local TW = {}

TW.SPEED_MUL = 1.7
TW.DEBUG = tonumber(os.getenv("PA_TWINDBG") or "") -- the Commander moves like a shooter hero, not a slow builder
TW.DASH = { time = 0.2, speed = 470, invuln = 0.3, cooldown = 3.2 }
TW.SWAP = 0.28 -- seconds to change guns
TW.ZOOM = 1.3

TW.ORDER = { "cannon", "flak", "rockets" }
-- (rock-paper-scissors: Cannon beats Commanders and light, fast units; Rockets beat buildings,
-- armour and ships; Flak beats aircraft. The wrong gun for the job is clearly worse)
TW.WEAPONS = {
  cannon = {
    key = "cannon", name = "Cannon", hotkey = "Q", damage = 30, reload = 0.28, speed = 840, range = 360, splash = 0,
    targets = { land = true, sea = true }, cmdMul = 1.3, lightMul = 1.3, bldMul = 0.5, heavyMul = 0.75, col = { 1, 0.85, 0.4 },
    mk2 = { dmg = 1.4, rof = 1.2, range = 1.15 },
    desc = "Rapid and accurate. Use on Commanders and light, fast units; weak on buildings and armour.",
    descMk2 = "Mk II: +40% damage, fires 20% faster, reaches 15% further. Use on Commanders and light, fast units; weak on buildings and armour.",
  },
  flak = {
    key = "flak", name = "Flak", hotkey = "E", damage = 40, reload = 0.3, speed = 950, range = 440, splash = 55, burst = true,
    targets = { air = true }, col = { 0.55, 0.9, 1 },
    mk2 = { dmg = 1.4, splash = 1.5 }, -- (and its bursts shoot down enemy shells and shots: see intercept())
    desc = "Bursts at the cursor. Use on aircraft; it does nothing to the ground.",
    descMk2 = "Mk II: +40% damage, bursts half again as wide, and they shoot down the shells, bombs and rockets coming at you. Use on aircraft.",
  },
  rockets = {
    key = "rockets", name = "Rockets", hotkey = "R", damage = 46, salvo = 3, spread = 0.11, reload = 1.7, speed = 390, range = 330, splash = 50,
    targets = { land = true, sea = true }, bldMul = 2.5, heavyMul = 1.5, cmdMul = 0.8, lightMul = 0.4, col = { 1, 0.5, 0.3 },
    mk2 = { dmg = 1.15, rof = 1.25, salvo = 4 },
    desc = "A slow three-rocket salvo. Use on buildings, tanks and ships; light units slip it.",
    descMk2 = "Mk II: a four-rocket salvo (was three), +15% damage, reloads 25% faster. Use on buildings, tanks and ships; light units slip it.",
  },
}
for _, w in pairs(TW.WEAPONS) do w.minRange = 0 end

-- a gun as he has it now: its Mk II card (if he took it) and his upgrades
function TW.gun(e, key)
  local w = TW.WEAPONS[key or e.twin.weapon]
  local m = e.mods or {}
  local mk = (e.twin.wl and (e.twin.wl[w.key] or 1) >= 2) and w.mk2 or nil
  return {
    w = w, mk = mk ~= nil,
    range = w.range * (m.range or 1) * (mk and mk.range or 1),
    reload = w.reload / (m.rof or 1) / (mk and mk.rof or 1),
    damage = w.damage * (m.dmg or 1) * (mk and mk.dmg or 1),
    splash = math.max(w.splash * (mk and mk.splash or 1), m.splash or 0),
    salvo = (mk and mk.salvo) or w.salvo or 1,
  }
end

TW.HELP = [[
COMMANDER WARS  (prototype)

You are the Commander. The computer runs the whole war around you - every base and army,
yours included. Keep him alive: when he dies, your side loses. Only the tube at his drop pod
repairs him, and only while he's inside it - with his weapons powered down (guns and nukes).
Step out, whole or not, and they power up again.

MOVE AND SHOOT
  WASD or arrows   move              Mouse   aim         Left button (hold)   fire
  Space            dash: a burst straight through units that nothing can hurt (3 s to recharge)
  F                flee: a second's charge, then he's home at his drop pod (once every 2 minutes)
  Right button     look ahead toward the pointer (hold); the view is otherwise locked on him
  Shots fly where they're aimed and hit the first enemy in the way. Shots at a Commander are
  aimed at where he'll be - keep moving and they miss. Shells land on a spot: step out.

THREE GUNS
  Q  Cannon    rapid, accurate: Commanders and light, fast units. Weak on buildings and armour
  E  Flak      bursts at the cursor: aircraft only
  R  Rockets   slow three-rocket salvo (four at Mk II): buildings, tanks and ships. Light units slip it
  Each gun's Mk II card (from level-up offers) improves it; the gun's description says how

YOUR ARMY (over the radio - a few miss the call, some finish their fight first)
  Two ways to command, for whoever hears (1-4 a group, ` all of them - or the army panel, top left):
  Tab (hold)   STANDING ORDERS: what that group keeps doing until you change it - Free to act,
               Guard me, Guard the base, Attack, Hunt their Commander, Raid their economy. The
               game slows while the wheel is open. With more than one enemy, Attack / Hunt / Raid
               then ask which one (or the nearest): point and click, or tap Tab.
  Alt          A ONE-OFF ERRAND at the cursor: an enemy = attack it, one of ours = defend it, open
               ground = go there. They do it for a minute or so, then go back to their standing
               order. Over a unit or building, the cursor shows what Alt will do.
  G / H        errands too: guard me / defend the base
  Every unit belongs to one of four mixed groups (land, air and sea together).

LEVELS
  Z / X  pick an upgrade       N  nuke at the cursor (level 5+; a nuke costs a Commander a quarter)

CONTROLLER (Xbox, PlayStation, Steam Deck)
  Left stick move    Right stick aim + fire (or RT)    LT look ahead    A dash    B flee
  Y ping (hold: orders wheel)   X / LB / RB guns   D-pad < > who hears   ^ guard me   v defend base
  View / L3  upgrades    R3  nuke    Start  menu

Esc: menu    F1: close this]]

-- kills feed the army: this share of the victim's cost goes to the Commander's side
TW.BUILDER_HP = 1.5 -- constructors' health here, against Annihilation's (see W:spawn)
TW.BOUNTY = { metal = 0.2, energy = 0.08 }

-- catching up: a Commander two or more levels behind the strongest enemy Commander learns
-- faster (+40% per level behind past the first), so one bad start doesn't decide the game -
-- for you as much as for them
function TW.xpMul(world, e)
  local top = 0
  for t = 1, world.np do
    local c = world.teams[t].commander
    if c and c.alive and world:hostile(t, e.team) then top = math.max(top, c.clevel or 0) end
  end
  local behind = top - (e.clevel or 0)
  if behind >= 2 then return 1 + 0.4 * (behind - 1) end
  return 1
end

---------------------------------------------------------------------------
-- Setup

-- only the drop pod heals a Commander here: any health he gained since his last update that
-- didn't come from a level-up (his max health changing) is taken back before the pod's own repair
-- The tube: his recharge station at the drop pod, the only place he repairs. Inside it his weapons
-- power down (guns, anti-air, nukes) - repairing costs him the fight; stepping out, whole or not,
-- powers them up again. (The same 42 px the renderer lights the tube for)
TW.TUBE_R = 42
function TW.inTube(world, e)
  local hx, hy = world:homeOf(e.team)
  return hx and e.alive and U.dist2(e.x, e.y, hx, hy) < TW.TUBE_R * TW.TUBE_R or false
end

function TW.clampHeal(e)
  local tw = e.twin
  if tw.hpMark and e.maxhp == tw.markMax and e.hp > tw.hpMark then e.hp = tw.hpMark end
end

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
      print(string.format("TWINSTAT T%d %s L%d kills %d dealt %d dashes %d retreats %d shotdown %d | taken %s", t, c.alive and "alive" or "DEAD",
        c.clevel or 0, c.twin.kills, c.twin.dealt or 0, c.twin.dashes or 0, c.twin.retreats or 0, c.twin.intercepts or 0, table.concat(ps, " ")))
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
      -- the Commander doesn't build in this mode: a vehicle plant and two constructors start the
      -- base instead (with only the constructors, killing both in the first minute won the game)
      local ai = TW.aiOf(game, t)
      if ai then
        local bx, by = ai:baseTile()
        local tx, ty = ai:findSite("landfac", bx, by, 3, 20)
        if tx then
          local d = D.units.landfac
          world:spawn("landfac", t, (tx + d.w / 2) * world.T, (ty + d.h / 2) * world.T, 1)
        end
      end
      for k = 1, 2 do
        local bx, by = freeSpot(world, c.x, c.y, 46 + k * 10)
        world:spawn("builder", t, bx, by, 1)
      end
    end
  end
  world:rebuildGrid()
  game.cam.zoom = TW.ZOOM
  game.showSidebar = false
end

-- The lifeline: a side with no constructor and no vehicle plant to build one gets a constructor
-- from its drop pod after a while, as often as it takes. (It's worth nothing to kill: see fromPod)
TW.LIFELINE = 15
function TW.lifeline(world, e)
  local tw = e.twin
  if world.time < (tw.lifeCheck or 0) then return end
  tw.lifeCheck = world.time + 0.5
  for _, o in ipairs(world.entities) do
    if o.alive and o.team == e.team and (o.key == "builder" or (o.key == "landfac" and o.built >= 1)) then
      tw.lifeAt = nil
      return
    end
  end
  if not tw.lifeAt then
    tw.lifeAt = world.time + TW.LIFELINE
    if world.onLifeline then world.onLifeline(e.team, false) end
  elseif world.time >= tw.lifeAt then
    tw.lifeAt = nil
    local hx, hy = world:homeOf(e.team)
    local x, y = freeSpot(world, hx, hy, 46)
    world:spawn("builder", e.team, x, y, 1).fromPod = true
    world.effects[#world.effects + 1] = { kind = "levelup", x = x, y = y, t = 0, life = 0.8, size = 30 }
    if world.onLifeline then world.onLifeline(e.team, true) end
  end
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
  local g = TW.gun(e)
  local range = g.range
  local L = e.clevel or 0
  local dmg = g.damage * (1 + 0.06 * L)
  -- each trigger pull fires from one arm cannon, the next from the other; the shots angle in
  -- to meet at the aim point (or fly straight ahead when the aim is right on top of him)
  local ox, oy = world:muzzle(e, math.atan2(dy, dx))
  if len > 80 then
    local ndx, ndy, nl = U.norm(ax - ox, ay - oy)
    if nl > 1 then dx, dy = ndx, ndy end
  end
  local life = range
  if w.burst then life = U.clamp(U.dist(ox, oy, ax, ay), 60, range) end -- flak bursts at the aim point
  local n = g.salvo
  e.fireT = world.time
  for k = 1, n do
    -- (a salvo fans out a little)
    local a = n > 1 and (k - (n + 1) / 2) * (w.spread or 0) or 0
    local ddx, ddy = dx * math.cos(a) - dy * math.sin(a), dx * math.sin(a) + dy * math.cos(a)
    local sx, sy = ox, oy
    world.projectiles[#world.projectiles + 1] = {
      aimed = true, x = sx, y = sy, sx = sx, sy = sy, tx = sx + ddx * life, ty = sy + ddy * life, dx = ddx, dy = ddy, left = life,
      speed = w.speed * (1 - 0.04 * (k - 1)), damage = dmg, splash = g.splash, team = e.team,
      weapon = w, tw = w, source = e, hits = w.targets, burst = w.burst,
      hitsAir = m.hitsAir, -- (Flak Mount: every gun hits aircraft too)
      intercept = g.mk and w.key == "flak" or nil, -- (Flak Mk II: point defence)
    }
  end
  e.reload = g.reload / (1 + 0.04 * L)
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
  if not src or not src.twin or o.alive or not o.def.cost or o.fromPod then return end
  local tm = world.teams[src.team]
  local part = o.def.building and math.min(1, o.built or 1) or 1 -- (half-built, half paid)
  tm.metal = math.min(tm.mStore, tm.metal + (o.def.cost.metal or 0) * TW.BOUNTY.metal * part)
  tm.energy = math.min(tm.eStore, tm.energy + (o.def.cost.energy or 0) * TW.BOUNTY.energy * part)
  src.twin.kills = src.twin.kills + 1
  src.twin.face.grin = world.time
end

local function hitOne(world, p, o)
  local dmg = p.damage
  local w = p.tw
  if w then
    if o.def.building then dmg = dmg * (w.bldMul or 1)
    elseif o.key == "commander" then dmg = dmg * (w.cmdMul or 1)
    elseif (o.def.hp or 0) >= 600 or o.def.domain == "sea" or o.def.domain == "sub" then dmg = dmg * (w.heavyMul or 1)
    elseif (o.def.hp or 0) < 300 then dmg = dmg * (w.lightMul or 1) end
  end
  local hp0 = o.hp
  world:damage(o, dmg, p.source)
  local src = p.source
  if src and src.twin then src.twin.dealt = (src.twin.dealt or 0) + math.max(0, hp0 - math.max(0, o.hp)) end
  bounty(world, p.source, o)
end

-- Flak Mk II: a burst also destroys the enemy's shells, bombs and shots caught in it
local function intercept(world, p, x, y)
  local r = p.splash + 10
  local n = 0
  for _, q in ipairs(world.projectiles) do
    -- (shells, bombs and rockets - anything that bursts - and very heavy shots; ordinary
    -- bullets and tank rounds still have to be dodged)
    if q ~= p and not q.dead and q.team and world:hostile(q.team, p.team) and not q.melee
      and ((q.splash or 0) > 0 or (q.damage or 0) >= 60) and U.dist2(q.x, q.y, x, y) < r * r then
      q.dead = true
      n = n + 1
      world.effects[#world.effects + 1] = { kind = "hit", x = q.x, y = q.y, t = 0, life = 0.25, size = 8 }
    end
  end
  local src = p.source
  if n > 0 and src and src.twin then src.twin.intercepts = (src.twin.intercepts or 0) + n end
end

local function explode(world, p, x, y, direct)
  if p.intercept then intercept(world, p, x, y) end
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
  TW.lifeline(world, e)
  -- in the tube or not (the bot reads this too); entering or leaving it is announced to his player
  local wasIn = tw.inTube
  tw.inTube = TW.inTube(world, e)
  if wasIn ~= nil and wasIn ~= tw.inTube and world.onTube then world.onTube(e, tw.inTube) end
  if tw.bot then TW.botThink(world, e, dt) end
  local ctl = tw.ctl or {}
  tw.dashCd = math.max(0, tw.dashCd - dt)
  tw.swap = math.max(0, tw.swap - dt)
  e.reload = math.max(0, (e.reload or 0) - dt)
  tw.fleeCd = math.max(0, (tw.fleeCd or 0) - dt)
  if ctl.flee then TW.flee(world, e); ctl.flee = nil end
  if tw.fleeT then
    -- charging the jump home: he can't move or shoot
    tw.fleeT = tw.fleeT - dt
    if tw.fleeT <= 0 then
      tw.fleeT = nil
      tw.fleeCd = (e.mods and e.mods.recall) and TW.FLEE.cooldown / 2 or TW.FLEE.cooldown
      tw.fleeMax = tw.fleeCd
      tw.flees = (tw.flees or 0) + 1
      world.effects[#world.effects + 1] = { kind = "boom", x = e.x, y = e.y, t = 0, life = 0.5, size = 40 }
      e.x, e.y = world:homeOf(e.team)
      e.path, e.destX, e.destY = nil, nil, nil
      tw.vx, tw.vy = 0, 0
      world.effects[#world.effects + 1] = { kind = "levelup", x = e.x, y = e.y, t = 0, life = 0.8, size = 40 }
      if tw.botS then tw.botS.t, tw.botS.navAt = 0, 0 end
    end
    ctl.dash, ctl.weapon = nil, nil
    tw.hpMark, tw.markMax = e.hp, e.maxhp
    return
  end
  if ctl.weapon and ctl.weapon ~= tw.weapon and TW.WEAPONS[ctl.weapon] then
    tw.weapon, tw.swap = ctl.weapon, TW.SWAP
    e.reload = math.max(e.reload, TW.SWAP)
  end
  ctl.weapon = nil
  local px, py = e.x, e.y
  e.phasing = (tw.dashT and tw.dashT > 0) or nil -- (through units while dashing: W:separate)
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
      tw.dashT, tw.dashX, tw.dashY = TW.DASH.time * (tw.dashLen or 1), dx, dy -- (Long Dash)
      tw.dashCd = TW.DASH.cooldown * (tw.dashCdMul or 1) -- (Afterburner)
      tw.dashes = (tw.dashes or 0) + 1
      e.dashInvuln = world.time + TW.DASH.invuln * (tw.dashLen or 1)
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
    if ctl.fire and e.reload <= 0 and not e.disarmed and not tw.inTube and not (tw.dashT and tw.dashT > 0) then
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
  tw.hpMark, tw.markMax = e.hp, e.maxhp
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
      local v = o.key == "commander" and 600 * o.hp / o.maxhp or ((o.def.cost and o.def.cost.metal) or 100) * (o.def.building and 1.5 or 1)
      if h == hostile then s = s + v end
    end
  end)
  return s
end
TW.strength = strength

local function pickWeapon(o)
  if o.def.domain == "air" then return "flak" end
  if o.key == "commander" then return "cannon" end
  if o.def.building or (o.def.hp or 0) >= 600 or o.def.domain == "sea" then return "rockets" end
  return "cannon"
end

-- the next step along a real route to (gx, gy) (the world's own pathfinding, re-planned when the
-- goal moves or every few seconds)
local function navDir(world, e, b, gx, gy, arrive)
  arrive = arrive or 50
  if U.dist2(e.x, e.y, gx, gy) < arrive * arrive then return 0, 0 end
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
    -- with Flak Mk II he bursts the heavy stuff coming at him out of the air (when flak is in
    -- hand, or there's time to swap to it)
    local hasFlak2 = tw.wl and (tw.wl.flak or 1) >= 2
    if hasFlak2 and not (b.icptUntil and world.time < b.icptUntil) and math.random() < b.dodge then
      for _, p in ipairs(world.projectiles) do
        if not p.dead and p.team and world:hostile(p.team, e.team) and not p.melee
          and ((p.splash or 0) > 0 or (p.damage or 0) >= 60) and (p.damage or 0) >= 35 then
          local tx, ty = p.tx, p.ty
          local d = U.dist(p.x, p.y, e.x, e.y)
          local towardMe = U.dist2(tx, ty, e.x, e.y) < (e.def.radius + (p.splash or 0) + 20) ^ 2
          if d < 420 and d > 90 and towardMe then
            local tImp = U.dist(p.x, p.y, tx, ty) / math.max(60, p.speed)
            local ready = tw.weapon == "flak" and e.reload <= 0.05
            if ready or (tImp > TW.SWAP + 0.35 and e.reload <= TW.SWAP) then
              -- where the flak meets it: it closes on us while our burst flies out
              local nx, ny = U.norm(tx - p.x, ty - p.y)
              local t = d / (950 + p.speed)
              local ix, iy = p.x + nx * p.speed * t, p.y + ny * p.speed * t
              if U.dist2(ix, iy, e.x, e.y) > 70 * 70 then
                ctl.weapon = "flak"
                b.icptX, b.icptY, b.icptUntil, b.icptP = ix, iy, world.time + (ready and 0.15 or TW.SWAP + 0.2), p
                break
              end
            end
          end
        end
      end
    end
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
      -- (home means into the tube itself: that's the only place he repairs)
      local hx, hy = world:homeOf(e.team)
      local toTube = b.mode == "retreat" and hx and b.gx == hx and b.gy == hy
      mx, my = navDir(world, e, b, b.gx, b.gy, toTube and 16 or 50)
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
    if b.icptUntil and world.time < b.icptUntil and b.icptP and not b.icptP.dead then
      -- (bursting an incoming shell: aim where it'll be)
      local p = b.icptP
      local nx, ny = U.norm(p.tx - p.x, p.ty - p.y)
      local t = U.dist(p.x, p.y, e.x, e.y) / (950 + p.speed)
      ctl.ax, ctl.ay = p.x + nx * p.speed * t, p.y + ny * p.speed * t
      ctl.fire = tw.weapon == "flak"
      return
    end
    local tgt = b.tgt
    if not tgt or not tgt.alive then
      ctl.fire = false
      ctl.ax, ctl.ay = e.x + math.cos(e.angle or 0) * 100, e.y + math.sin(e.angle or 0) * 100
      return
    end
    local g = TW.gun(e, ctl.weapon or tw.weapon)
    local w = g.w
    local d = U.dist(e.x, e.y, tgt.x, tgt.y)
    local vx, vy = 0, 0
    if tgt.twin then vx, vy = tgt.twin.vx, tgt.twin.vy
    elseif tgt.moving then
      local a = tgt.angle or 0
      local sp = world:speedOf(tgt)
      vx, vy = math.cos(a) * sp, math.sin(a) * sp
    end
    local tt = d / w.speed * (0.45 + 0.055 * b.level) * (b.leadJ or 1)
    ctl.ax = tgt.x + vx * tt + b.errX
    ctl.ay = tgt.y + vy * tt + b.errY
    ctl.fire = d <= g.range * 1.02 and not (w.targets.air and tgt.def.domain ~= "air") and not (w.targets.land and tgt.def.domain == "air")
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
  if not b.retreat and (hpf < 0.35 + cautious or (hpf < 0.65 and (killT < 7 or lost > 0.32)) or (killT < 4 and danger > support)
    or (killT < 7 and danger > support * 1.5 + 500)) then -- (outgunned out there: leave while still healthy)
    b.retreat = true
    tw.retreats = (tw.retreats or 0) + 1
    -- where to: home if it's quiet there, else the safest place nearby (the AI's own choice)
    local hd = strength(world, e.team, homeX, homeY, 550, true)
    local hs = strength(world, e.team, homeX, homeY, 550, false)
    if hd > hs * 0.8 + 300 and ai and ai.escapePoint then
      b.rx, b.ry = ai:escapePoint(e)
    else
      b.rx, b.ry = homeX, homeY
      -- far out and in trouble: jump home (his flee, every two minutes) rather than run
      if (tw.fleeCd or 0) <= 0 and U.dist2(e.x, e.y, homeX, homeY) > 900 * 900 and (danger > 0 or hpf < 0.5) then ctl.flee = true end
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
    -- in the tube his guns are dead: with enemies on top of him and some health back, he steps out
    -- and fights rather than sit there taking it
    if b.retreat and tw.inTube and danger > 0 and hpf > 0.45 and danger > support * 0.6 then b.retreat = false end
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
    -- (he leads: with his army, a step ahead of it, and out from the start - he levels by fighting)
    local push = 0.6 + 0.08 * b.level
    if world.time > 75 and n >= 3 then
      local ax, ay = sx / n, sy / n
      local bx, by = U.norm(mx - ax, my - ay)
      b.fx, b.fy = ax + bx * 60 * push, ay + by * 60 * push
    else
      b.fx, b.fy = homeX + (mx - homeX) * (0.25 + 0.04 * b.level), homeY + (my - homeY) * (0.25 + 0.04 * b.level)
    end
    -- healthy and nothing to do: go hunting - the nearest thing of theirs he knows about that
    -- isn't under towers or guarded by more than he can take (expansions, stragglers, scouts)
    b.hunt = nil
    if hpf > 0.7 and ai and ai.enemyUnits and world.time > 45 then
      local units, blds = ai:enemyUnits()
      local best, bd
      local function consider(o)
        if o.alive and o.def.domain ~= "sea" and o.def.domain ~= "sub" and not (o.def.building and o.def.weapon) then
          local d = U.dist(e.x, e.y, o.x, o.y)
          if d < 900 + 60 * b.level and U.dist2(o.x, o.y, homeX, homeY) < (1500 + 80 * b.level) ^ 2 and (not bd or d < bd) and towerCover(world, e.team, o.x, o.y) == 0
            and strength(world, e.team, o.x, o.y, 450, true) < 700 * hpf + strength(world, e.team, o.x, o.y, 450, false) then
            best, bd = o, d
          end
        end
      end
      for _, o in ipairs(blds or {}) do consider(o) end
      for _, o in ipairs(units or {}) do consider(o) end
      if best then b.hunt = best; b.fx, b.fy = best.x, best.y end
    end
    local pg = world.twin.pings[world.ally[e.team]]
    -- (his human ally's pings: he goes there too)
    if pg and pg.team ~= e.team and pg.kind ~= "move" and world.time < pg.untilT then b.fx, b.fy = pg.x, pg.y end
  end
  -- target: the most valuable thing in reach that's worth fighting for here
  local look = 520 + 15 * b.level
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
          -- their Commander when there's an opening - hurt, clearly outgunned, or later on when
          -- it's even and a kill ends the game. Otherwise he's one target among many: early on
          -- XP and their economy are worth more than a duel nobody wins
          local ohp = o.hp / o.maxhp
          local mine, theirs = power(e), power(o)
          if ohp < 0.45 then s = s - 420
          elseif mine >= theirs * 1.25 or support > danger * 1.4 + 300 then s = s - 260
          elseif (world.time > 420 or (e.clevel or 0) >= 4) and mine >= theirs * (0.95 - 0.03 * b.level) then s = s - 180
          else s = s + 90 end
        elseif world.time < 480 and (o.key == "builder" or o.key == "mex" or o.key == "solar" or o.key == "seabuilder") then
          s = s - 110 -- (early: constructors and extractors - experience, and their economy)
        end
        if o.def.domain == "air" then s = s - 140 end
        if o.def.weapon and o.key ~= "commander" then s = s - 80 end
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
  -- (his aim wanders: a fresh error every think, bigger at low levels, and he misjudges how far
  -- to lead a moving target - so a Commander who keeps moving is hard for him to pin down)
  local ea, er = math.random() * math.pi * 2, math.sqrt(math.random()) * (16 + (10 - b.level) * 3.5)
  b.errX, b.errY = math.cos(ea) * er, math.sin(ea) * er
  b.leadJ = 0.55 + math.random() * (0.35 + 0.03 * b.level)
  if b.icptUntil and world.time < b.icptUntil then
    -- (mid-intercept: keep the flak in hand)
  elseif tgt then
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
    local g = TW.gun(e, ctl.weapon or tw.weapon)
    local w = g.w
    b.mode = "fight"
    b.keep = g.range * ((tgt.def.building and tgt.def.weapon) and 0.95 or 0.75)
    if tgt.key == "commander" and power(e) < power(tgt) then b.keep = g.range * 0.95 end
    if danger > support then b.keep = g.range * 0.95 end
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
-- logic in this mode; the player picks his own), its care for its Commander, and the player's
-- radio orders

-- a nuke when he's cornered: what's about to kill him, not the richest target on the map
function TW.survivalNuke(ai, c)
  local w = ai.world
  if not w:canNuke(c) then return false end
  local CMD = require("src.commander")
  local R = CMD.NUKE_RADIUS
  local hpf = c.hp / c.maxhp
  local danger = strength(w, c.team, c.x, c.y, 600, true)
  local support = strength(w, c.team, c.x, c.y, 600, false)
  if not (hpf < 0.55 and danger > support * 1.2 + 400) then return false end
  -- the heaviest enemy concentration near him that the blast won't catch him in
  local best, bx, by
  w:query(c.x, c.y, 750, function(o)
    if o.alive and o.team and w:hostile(o.team, c.team) and o.def.weapon and not o.def.building then
      local d = U.dist(c.x, c.y, o.x, o.y)
      if d > R + 90 then
        local s = strength(w, c.team, o.x, o.y, R, true) - 2 * strength(w, c.team, o.x, o.y, R, false)
        if not best or s > best then best, bx, by = s, o.x, o.y end
      end
    end
  end)
  if best and best > 600 then
    w:launchNuke(c, bx, by)
    ai.nextNuke = w.time + 20
    return true
  end
  return false
end

function TW.aiThink(ai)
  local w = ai.world
  local c = w.teams[ai.team].commander
  if not c or not c.alive or c.key ~= "commander" then return end
  if not w.humanTeams[ai.team] or (w.game and w.game.opts.autotest) then
    while #c.offers > 0 do w:chooseUpgrade(c, ai:pickUpgrade(c, c.offers[1])) end
    if w:canNuke(c) and w.time >= (ai.nextNuke or 0) and not TW.survivalNuke(ai, c) then
      local x, y, score = ai:bestNukeTarget()
      -- (holding one back while he's in danger: it may be what saves him)
      local hpf = c.hp / c.maxhp
      if x and score >= 500 and (hpf > 0.6 or w:nukesReady(c) > 1) then
        w:launchNuke(c, x, y)
        ai.nextNuke = w.time + 30
      end
    end
  end
  TW.assignGroups(ai)
  TW.runOrders(ai)
  TW.runDoctrines(ai)
  -- the side looks after its Commander: flak trucks ride with him once it has some, units close by
  -- cover him when he's in trouble, and a hurt enemy Commander in reach gets hunted down
  if ai.escortFlak and w.time > 200 then ai:escortFlak(c) end
  if ai.goForTheKill then ai:goForTheKill() end
  TW.coverCommander(ai, c)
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

local function armyOf(ai, pred)
  local out = {}
  for _, e in ipairs(ai.world.entities) do
    if e.alive and e.team == ai.team and e.def.weapon and not e.def.building and e.key ~= "commander"
      and e.key ~= "builder" and (e.built or 1) >= 1 and (not pred or pred(e)) then
      out[#out + 1] = e
    end
  end
  return out
end

local function value(u) return (u.def.cost and u.def.cost.metal) or 100 end

-- four mixed groups: each new unit joins the group that's weakest (by metal), so each holds a
-- bit of everything - land, air and sea alike
TW.GROUPS = 4
function TW.assignGroups(ai)
  local sums = {}
  for g = 1, TW.GROUPS do sums[g] = 0 end
  local new = {}
  for _, u in ipairs(armyOf(ai)) do
    if u.twinGroup then sums[u.twinGroup] = sums[u.twinGroup] + value(u) else new[#new + 1] = u end
  end
  for _, u in ipairs(new) do
    local best = 1
    for g = 2, TW.GROUPS do if sums[g] < sums[best] then best = g end end
    u.twinGroup = best
    sums[best] = sums[best] + value(u)
  end
  ai.groupValue = sums
end

-- who hears an order: one group, or all of them
TW.SELECT = { "all", 1, 2, 3, 4 }
function TW.selLabel(sel)
  if sel == "all" then return "All groups" end
  return "Group " .. sel
end

local function canReach(w, u, x, y)
  local layer = w:layerOf(u)
  if not layer then return true end
  return w.map:canReach(layer, u.x, u.y, x, y, 260)
end

-- the units an order goes to
function TW.recipients(ai, sel, kind, x, y, tgt)
  local w = ai.world
  local all = armyOf(ai, function(u) return u.twinGroup ~= nil and canReach(w, u, x, y) end)
  if sel == "all" then return all end
  local out = {}
  for _, u in ipairs(all) do if u.twinGroup == sel then out[#out + 1] = u end end
  return out
end

-- an order over the radio: every unit has to hear it and act on it, and it's never perfectly
-- clean - a few miss it, they start at different moments, some finish the fight they're in, and
-- they spread round the spot. How clean follows the side's level
function TW.order(ai, sel, kind, x, y, tgt)
  local w = ai.world
  local lvl = ai.level or 5
  local list = TW.recipients(ai, sel, kind, x, y, tgt)
  ai.twinPending = ai.twinPending or {}
  ai.reserved = ai.reserved or {}
  local heard = 0
  local hear = math.min(0.97, 0.78 + 0.018 * lvl)
  local spread = 50 + 9 * (11 - lvl)
  for _, u in ipairs(list) do
    if math.random() < hear then
      heard = heard + 1
      local a, r = math.random() * math.pi * 2, math.sqrt(math.random()) * spread
      ai.twinPending[#ai.twinPending + 1] = {
        u = u, kind = kind, x = x + math.cos(a) * r, y = y + math.sin(a) * r, tgt = tgt,
        at = w.time + 0.3 + math.random() * (3.2 - 0.2 * lvl), giveUp = w.time + 8,
      }
      ai.reserved[u] = true -- (the side's own waves leave it alone while it's on our errand)
      ai.wave[u] = nil
      u.twinOrderUntil = w.time + (kind == "defend" and 90 or 70)
    end
  end
  return #list, heard
end

-- carry out the orders whose moment has come; hand units back to the side when they're done
function TW.runOrders(ai)
  local w = ai.world
  local keep = {}
  for _, p in ipairs(ai.twinPending or {}) do
    local u = p.u
    if not u.alive then
      -- (gone)
    elseif w.time < p.at then
      keep[#keep + 1] = p
    elseif u.chase and u.chase.alive and U.dist2(u.x, u.y, u.chase.x, u.chase.y) < 260 * 260 and w.time < p.giveUp then
      keep[#keep + 1] = p -- finishing the fight in front of it first
    else
      if p.kind == "attack" then
        if p.tgt and p.tgt.alive and not p.tgt.def.building and w:canTarget(u, p.tgt) then
          w:issue(u, { type = "attack", target = p.tgt })
        else
          w:issue(u, { type = "amove", x = p.x, y = p.y })
        end
      elseif p.kind == "defend" then
        if p.tgt and p.tgt.alive and not p.tgt.def.building and p.tgt ~= u then
          w:issue(u, { type = "guard", target = p.tgt })
        else
          w:issue(u, { type = "amove", x = p.x, y = p.y })
        end
      elseif p.kind == "move" then
        w:issue(u, { type = "move", x = p.x, y = p.y })
      end
    end
  end
  ai.twinPending = keep
  -- done with the errand: back to the side
  for u in pairs(ai.reserved or {}) do
    if u.twinOrderUntil and (not u.alive or w.time > u.twinOrderUntil) then
      ai.reserved[u] = nil
      u.twinOrderUntil = nil
    end
  end
end

-- for AI2:pickTarget: "attack here" to the whole army holds the side's waves for a minute
function TW.pingTarget(ai)
  local w = ai.world
  local pg = w.twin and w.twin.pings[w.ally[ai.team]]
  if pg and pg.kind == "attack" and pg.sel == "all" and w.time < pg.untilT and pg.team == ai.team then return pg.x, pg.y end
end

-- the ping: what's under the cursor decides the order - an enemy: attack it; one of ours:
-- defend it; open ground: move there. G (guard me) and H (defend the base) are pings too
-- what's under the cursor for a ping (also drawn by the cursor, so you can see what Alt will do)
function TW.pingTargetAt(w, c, x, y)
  local function ok(o) return o.alive and o.team and o.team > 0 and not o.neutral and (not w:hostile(o.team, 1) or w:isVisible(o)) end
  local tgt = w:entityAt(x, y, ok)
  if not tgt then
    -- (a little slack round the cursor)
    local bd
    w:query(x, y, 60, function(o)
      if ok(o) and o ~= c then
        local d = U.dist2(x, y, o.x, o.y)
        if d < (o.def.radius + 18) ^ 2 and (not bd or d < bd) then tgt, bd = o, d end
      end
    end)
  end
  return tgt
end

function TW.ping(game, kind, x, y)
  local w = game.world
  local c = w.teams[1].commander
  if not c or not c.alive then return end
  local tgt
  if kind == "auto" then
    tgt = TW.pingTargetAt(w, c, x, y)
    if tgt and w:hostile(tgt.team, 1) then kind = "attack"
    elseif tgt then kind = "defend"
    else kind = "move" end
    if tgt == c then kind, tgt = "rally", nil end
  end
  if kind == "rally" then kind, tgt, x, y = "defend", c, c.x, c.y end
  if kind == "home" then kind, tgt, x, y = "defend", nil, w.teams[1].startX, w.teams[1].startY end
  if tgt then x, y = tgt.x, tgt.y end
  local sel = game.twinSel or "all"
  w.twin.pings[w.ally[1]] = { kind = kind, x = x, y = y, team = 1, t = w.time, untilT = w.time + 60, sel = sel }
  local ai = aiOf(game, 1)
  local n, heard = 0, 0
  if ai then n, heard = TW.order(ai, sel, kind, x, y, tgt) end
  local col = kind == "attack" and { 1, 0.4, 0.3 } or (kind == "defend" and { 0.4, 1, 0.5 } or { 0.5, 0.75, 1 })
  w.effects[#w.effects + 1] = { kind = "ping", x = x, y = y, t = 0, life = 1.2, r = col[1], g = col[2], b = col[3] }
  local what = kind == "attack" and "attack" or (kind == "move" and "move" or "defend")
  if tgt == c then what = "on me" elseif kind == "defend" and not tgt then what = "defend the base" end
  local who = TW.selLabel(sel)
  if n == 0 then game:notice(who .. ": nobody to send", 1.6)
  else game:notice(string.format("%s - %s.  %d of %d copy", who, what, heard, n), 2) end
end

-- flee: back to his drop pod - a second's charge-up, then he's home. Once every two minutes
TW.FLEE = { charge = 1.0, cooldown = 120 }
function TW.flee(world, e)
  local tw = e.twin
  if not e.alive or (tw.fleeCd or 0) > 0 or tw.fleeT then return false end
  tw.fleeT = (e.mods and e.mods.recall) and 0.25 or TW.FLEE.charge
  world.effects[#world.effects + 1] = { kind = "levelup", x = e.x, y = e.y, t = 0, life = TW.FLEE.charge, size = 34 }
  return true
end

---------------------------------------------------------------------------
-- Standing orders: what a group does until told otherwise, picked from the orders wheel (hold
-- Tab, or hold Y on a controller; the game slows while it's open). They go to whoever is set
-- to hear orders (a group 1-4, or all of them), and over the radio like pings: not everyone gets
-- the word at once

TW.DOCTRINES = {
  { key = "free", name = "Free to act", desc = "The side uses them as it sees fit" },
  { key = "guard", name = "Guard me", desc = "Stay with your Commander and fight around him" },
  { key = "home", name = "Guard the base", desc = "Hold the base and its towers" },
  { key = "attack", name = "Attack", desc = "Push into their base now" },
  { key = "hunt", name = "Hunt their Commander", desc = "Go where their Commander is" },
  { key = "raid", name = "Raid their economy", desc = "Hit outlying extractors and power" },
}
TW.DOC = {}
for _, d in ipairs(TW.DOCTRINES) do TW.DOC[d.key] = d end

-- which groups a selection means for a job at (x, y)
function TW.pickGroups(ai, sel, kind, x, y, tgt)
  local set = {}
  if sel == "all" then for g = 1, TW.GROUPS do set[g] = true end; return set end
  set[sel] = true
  return set
end

-- (free-for-alls: Attack, Hunt and Raid can name which enemy; nil = the nearest, as before)
TW.TARGETED = { attack = true, hunt = true, raid = true }

-- the enemy sides still in it (a base or a Commander standing)
function TW.liveEnemies(w, team)
  local out = {}
  for t = 1, w.np do
    if w:hostile(t, team) then
      local alive = false
      local ec = w.teams[t].commander
      if ec and ec.alive then alive = true end
      if not alive then
        for _, e in ipairs(w.entities) do if e.alive and e.team == t and e.def.building then alive = true; break end end
      end
      if alive then out[#out + 1] = t end
    end
  end
  return out
end

function TW.setDoctrine(game, key, target)
  local w = game.world
  local ai = aiOf(game, 1)
  if not ai then return end
  local c = w.teams[1].commander
  local tm = w.teams[1]
  local sel = game.twinSel or "all"
  local x, y = c.x, c.y
  if key == "home" then x, y = tm.startX, tm.startY end
  local set = TW.pickGroups(ai, sel, key == "home" and "defend" or "attack", x, y)
  ai.groupDoctrine = ai.groupDoctrine or {}
  ai.groupTarget = ai.groupTarget or {}
  ai.docChanged = ai.docChanged or {}
  local names = {}
  for g = 1, TW.GROUPS do
    if set[g] then
      ai.groupDoctrine[g] = key
      ai.groupTarget[g] = TW.TARGETED[key] and target or nil
      ai.docChanged[g] = w.time
      names[#names + 1] = tostring(g)
    end
  end
  local tname = target and (" - " .. (D.teamName[target] or ("team " .. target))) or ""
  game:notice(string.format("%s (group%s %s): %s%s", TW.selLabel(sel), #names > 1 and "s" or "", table.concat(names, ", "), TW.DOC[key].name, tname), 2.2)
end

-- each think: units adopt their group's standing order (once they've heard it) and act on it
function TW.runDoctrines(ai)
  local w = ai.world
  local gd = ai.groupDoctrine
  if not gd then return end
  if w.time < (ai.nextDoc or 0) then return end
  ai.nextDoc = w.time + 2
  local lvl = ai.level or 5
  local hear = math.min(0.95, 0.7 + 0.02 * lvl)
  local c = w.teams[ai.team].commander
  local tm = w.teams[ai.team]
  -- where each job is, worked out once
  local spots = {}
  local function spot(key, target)
    local ck = key .. ":" .. (target or 0)
    if spots[ck] ~= nil then return spots[ck] end
    local s = false
    if key == "attack" and target then
      -- (that side's nearest building we know of; else where their base is)
      local _, blds = ai:enemyUnits()
      local best, bd
      for _, b in ipairs(blds or {}) do
        if b.alive and b.team == target then
          local d = U.dist2(tm.startX, tm.startY, b.x, b.y)
          if not bd or d < bd then best, bd = b, d end
        end
      end
      s = best and { x = best.x, y = best.y } or { x = w.teams[target].startX, y = w.teams[target].startY }
    elseif key == "attack" then
      local x, y = ai:pickTarget("land")
      if x then s = { x = x, y = y } end
    elseif key == "hunt" then
      local best, bd
      for t = 1, w.np do
        local ec = w.teams[t].commander
        if ec and ec.alive and w:hostile(t, ai.team) and (not target or t == target) then
          -- (where he is if anyone of ours can see him; else where he was last seen, else his base)
          if ai:sees(ec) then ai.lastSeenCmd = ai.lastSeenCmd or {}; ai.lastSeenCmd[t] = { x = ec.x, y = ec.y } end
          local p = (ai.lastSeenCmd and ai.lastSeenCmd[t]) or { x = w.teams[t].startX, y = w.teams[t].startY }
          local d = U.dist2(c.x, c.y, p.x, p.y)
          if not bd or d < bd then best, bd = p, d end
        end
      end
      s = best or false
    elseif key == "raid" then
      local _, blds = ai:enemyUnits()
      local best, bd
      for _, b in ipairs(blds or {}) do
        if b.alive and (b.key == "mex" or b.key == "solar" or b.key == "tidal") and towerCover(w, ai.team, b.x, b.y) == 0
          and (not target or b.team == target) then
          local d = U.dist2(tm.startX, tm.startY, b.x, b.y)
          if not bd or d < bd then best, bd = b, d end
        end
      end
      s = best and { x = best.x, y = best.y } or false
    end
    spots[ck] = s
    return s
  end
  -- (a named enemy that's out of the game: the group goes back to the nearest)
  local live = {}
  for _, t in ipairs(TW.liveEnemies(w, ai.team)) do live[t] = true end
  ai.reserved = ai.reserved or {}
  for _, u in ipairs(armyOf(ai)) do
    local g = u.twinGroup
    local want = g and gd[g] or "free"
    -- hearing it: on the change, most do after a moment; the rest catch up over the next few calls
    if u.twinDoc ~= want then
      local since = w.time - ((ai.docChanged and ai.docChanged[g]) or 0)
      if since > 0.5 + math.random() * 2.5 and math.random() < (since < 3 and hear or 0.4) then u.twinDoc = want end
    end
    local d = u.twinDoc or "free"
    if u.twinOrderUntil then
      -- (on a ping's errand: that comes first)
    elseif d == "free" then
      if u.twinDocHeld then ai.reserved[u] = nil; u.twinDocHeld = nil end
    else
      ai.reserved[u] = true
      u.twinDocHeld = true
      ai.wave[u] = nil
      local o = u.orders[1]
      if d == "guard" and c and c.alive then
        if not (o and o.type == "guard" and o.target == c) then w:issue(u, { type = "guard", target = c }) end
      elseif d == "home" then
        if not o and U.dist2(u.x, u.y, tm.startX, tm.startY) > 520 * 520 then
          local a, r = math.random() * math.pi * 2, 120 + math.random() * 260
          w:issue(u, { type = "amove", x = tm.startX + math.cos(a) * r, y = tm.startY + math.sin(a) * r })
        end
      else
        local tg = ai.groupTarget and g and ai.groupTarget[g]
        if tg and not live[tg] then tg = nil end
        local p = spot(d, tg) or (tg and spot(d, nil))
        if p and (not o or o.type ~= "amove" or U.dist2(o.x, o.y, p.x, p.y) > 250 * 250) then
          local a, r = math.random() * math.pi * 2, math.random() * 110
          w:issue(u, { type = "amove", x = p.x + math.cos(a) * r, y = p.y + math.sin(a) * r })
        end
      end
    end
  end
end

-- the wheel (drawn and read here; opened and closed from the input code)
local function wheelPick(game)
  local wh = game.twinWheel
  local W, H = love.graphics.getDimensions()
  local cx, cy = W / 2, H / 2 - 40
  local dx, dy
  if wh.pad then
    local j
    for _, jj in ipairs(love.joystick.getJoysticks()) do if jj:isGamepad() then j = jj; break end end
    if not j then return nil end
    dx, dy = j:getGamepadAxis("rightx"), j:getGamepadAxis("righty")
    if dx * dx + dy * dy < 0.25 then return wh.lastPick end
  else
    local mx, my = love.mouse.getPosition()
    dx, dy = mx - cx, my - cy
    if dx * dx + dy * dy < 45 * 45 then return nil end
  end
  local n = wh.opts and #wh.opts or #TW.DOCTRINES
  local a = math.atan2(dy, dx) + math.pi / 2 -- (0 = straight up)
  local i = math.floor((a / (2 * math.pi)) * n + 0.5) % n + 1
  wh.lastPick = i
  return i
end

function TW.openWheel(game, pad)
  if game.twinWheel then return end
  game.twinWheel = { pad = pad }
end

-- Letting go on Attack, Hunt or Raid with more than one enemy still in the game: the wheel stays
-- open as a second ring - which enemy (or the nearest). Point and click (or tap Tab), or tilt and
-- press A / Y; right-click, Esc or B backs out
function TW.closeWheel(game, apply)
  local wh = game.twinWheel
  if not wh then return end
  local i = apply and wheelPick(game)
  if wh.opts then
    game.twinWheel = nil
    local o = i and wh.opts[i]
    if o then TW.setDoctrine(game, wh.key, o.team) end
    return
  end
  game.twinWheel = nil
  if not i then return end
  local key = TW.DOCTRINES[i].key
  local foes = TW.TARGETED[key] and TW.liveEnemies(game.world, 1) or {}
  if #foes > 1 then
    local opts = { { name = "Nearest", sub = "whoever is closest" } }
    for _, t in ipairs(foes) do
      local ec = game.world.teams[t].commander
      opts[#opts + 1] = { team = t, name = D.teamName[t] or ("Team " .. t),
        sub = (ec and ec.alive) and string.format("Commander level %d", ec.clevel or 0) or "Commander down" }
    end
    game.twinWheel = { pad = wh.pad, key = key, opts = opts, openedAt = love.timer.getTime() }
    return
  end
  TW.setDoctrine(game, key)
end

function TW.drawWheel(game)
  local wh = game.twinWheel
  if not wh then return end
  local lg = love.graphics
  local R = require("src.render")
  local font = R.font
  local W, H = lg.getDimensions()
  local cx, cy = W / 2, H / 2 - 40
  local pick = wheelPick(game)
  lg.setColor(0, 0, 0, 0.35)
  lg.rectangle("fill", 0, 0, W, H)
  local r0, r1 = 60, 190
  if wh.opts then
    -- the second ring: which enemy
    local n = #wh.opts
    for i, o in ipairs(wh.opts) do
      local a0 = (i - 1.5) / n * math.pi * 2 - math.pi / 2
      local a1 = (i - 0.5) / n * math.pi * 2 - math.pi / 2
      local pts = {}
      for k = 0, 8 do local a = a0 + (a1 - a0) * k / 8; pts[#pts + 1] = cx + math.cos(a) * r1; pts[#pts + 1] = cy + math.sin(a) * r1 end
      for k = 8, 0, -1 do local a = a0 + (a1 - a0) * k / 8; pts[#pts + 1] = cx + math.cos(a) * r0; pts[#pts + 1] = cy + math.sin(a) * r0 end
      local on = pick == i
      lg.setColor(on and 0.2 or 0.07, on and 0.3 or 0.09, on and 0.22 or 0.12, 0.95)
      lg.polygon("fill", pts)
      lg.setColor(on and 1 or 0.4, on and 0.85 or 0.48, on and 0.4 or 0.56, 0.9)
      lg.setLineWidth(on and 2 or 1)
      lg.polygon("line", pts)
      local am = (a0 + a1) / 2
      local tx, ty = cx + math.cos(am) * (r0 + r1) / 2, cy + math.sin(am) * (r0 + r1) / 2
      if o.team then
        local tc = R.teamColor and { R.teamColor(o.team) } or { 1, 1, 1 }
        lg.setColor(tc[1], tc[2], tc[3], 1)
        lg.circle("fill", tx, ty - 22, 9)
        lg.setColor(0, 0, 0, 0.6)
        lg.circle("line", tx, ty - 22, 9)
      end
      lg.setFont(font(15))
      lg.setColor(1, 1, 1, on and 1 or 0.85)
      lg.printf(o.name, tx - 65, ty - 8, 130, "center")
      lg.setFont(font(10))
      lg.setColor(0.75, 0.8, 0.88, on and 1 or 0.75)
      lg.printf(o.sub, tx - 65, ty + 12, 130, "center")
    end
    lg.setLineWidth(1)
    lg.setFont(font(13))
    lg.setColor(1, 0.85, 0.4)
    lg.printf(TW.DOC[wh.key].name .. " - which enemy?", cx - 200, cy - r1 - 34, 400, "center")
    lg.setFont(font(12))
    lg.setColor(0.8, 0.86, 0.94)
    lg.printf(wh.pad and "Tilt the right stick at one and press A (B: back out)" or "Point at one and click, or tap Tab (right-click or Esc: back out)",
      cx - 230, cy + r1 + 14, 460, "center")
    return
  end
  local n = #TW.DOCTRINES
  local ai = aiOf(game, 1)
  -- what the groups that would hear it are doing now
  local cur = {}
  if ai and ai.groupDoctrine then for g = 1, TW.GROUPS do cur[ai.groupDoctrine[g] or "free"] = true end end
  for i, d in ipairs(TW.DOCTRINES) do
    local a0 = (i - 1.5) / n * math.pi * 2 - math.pi / 2
    local a1 = (i - 0.5) / n * math.pi * 2 - math.pi / 2
    local pts = {}
    for k = 0, 8 do
      local a = a0 + (a1 - a0) * k / 8
      pts[#pts + 1] = cx + math.cos(a) * r1; pts[#pts + 1] = cy + math.sin(a) * r1
    end
    for k = 8, 0, -1 do
      local a = a0 + (a1 - a0) * k / 8
      pts[#pts + 1] = cx + math.cos(a) * r0; pts[#pts + 1] = cy + math.sin(a) * r0
    end
    local on = pick == i
    lg.setColor(on and 0.2 or 0.07, on and 0.3 or 0.09, on and 0.22 or 0.12, 0.95)
    lg.polygon("fill", pts)
    lg.setColor(on and 1 or 0.4, on and 0.85 or 0.48, on and 0.4 or 0.56, 0.9)
    lg.setLineWidth(on and 2 or 1)
    lg.polygon("line", pts)
    local am = (a0 + a1) / 2
    local tx, ty = cx + math.cos(am) * (r0 + r1) / 2, cy + math.sin(am) * (r0 + r1) / 2
    -- the order's symbol, the name under it
    lg.setColor(on and 1 or 0.78, on and 0.85 or 0.82, on and 0.45 or 0.9, on and 1 or 0.8)
    local iconed = ICONS.draw("order_" .. d.key, tx, ty - 18, on and 36 or 32)
    local f = font(14)
    local _, lines = f:getWrap(d.name, 130)
    local ny = iconed and ty + 4 or ty - 16
    lg.setFont(f)
    lg.setColor(1, 1, 1, on and 1 or 0.8)
    lg.printf(d.name, tx - 65, ny, 130, "center")
    if cur[d.key] then
      lg.setFont(font(10))
      lg.setColor(0.5, 1, 0.55, 0.9)
      lg.printf("in effect", tx - 60, ny + #lines * f:getHeight() + 1, 120, "center")
    end
  end
  lg.setLineWidth(1)
  lg.setFont(font(13))
  lg.setColor(1, 0.85, 0.4)
  local who = "Orders for: " .. TW.selLabel(game.twinSel or "all")
  lg.printf(who, cx - 160, cy - r1 - 34, 320, "center")
  lg.setFont(font(12))
  lg.setColor(0.8, 0.86, 0.94)
  lg.printf(pick and TW.DOCTRINES[pick].desc or (wh.pad and "Tilt the right stick at an order, let go of Y" or "Point at an order and let go of Tab (centre: cancel)"),
    cx - 220, cy + r1 + 14, 440, "center")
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
      local g = TW.gun(c)
      local reach = g.w.burst and (120 + rm * (g.range - 120)) or g.range * 0.8
      local nx, ny = U.norm(rx, ry)
      ax, ay = c.x + nx * reach, c.y + ny * reach
      game.padAimX, game.padAimY = ax, ay
      fire = fire or rm > 0.55
      game.padAim = true
    elseif game.padAim and game.padAimX then
      ax, ay = game.padAimX + c.twin.vx * dt, game.padAimY + c.twin.vy * dt
      game.padAimX, game.padAimY = ax, ay
    end
    if game.padAim and j:getGamepadAxis("triggerright") > 0.4 then fire = true end
    game.padPeek = j:getGamepadAxis("triggerleft") > 0.4 or nil
  else
    game.padPeek = nil
  end
  -- the orders wheel: Tab held (keyboard), Y held (controller); let go to give the order
  local wh = game.twinWheel
  if wh and not wh.pad and not wh.opts and not love.keyboard.isDown("tab") then TW.closeWheel(game, true) end
  -- (the second ring - which enemy: a click picks, a right-click backs out)
  local lmb, rmb = love.mouse.isDown(1), love.mouse.isDown(2)
  wh = game.twinWheel
  if wh and wh.opts and not wh.pad and love.timer.getTime() - (wh.openedAt or 0) > 0.15 then
    if lmb and not game.twinLmb then TW.closeWheel(game, true); game.twinHoldFire = true
    elseif rmb and not game.twinRmb then TW.closeWheel(game, false) end
  end
  game.twinLmb, game.twinRmb = lmb, rmb
  if j and game.twinYAt then
    if j:isGamepadDown("y") then
      if not game.twinWheel and love.timer.getTime() - game.twinYAt > 0.22 then TW.openWheel(game, true) end
    else
      if game.twinWheel and game.twinWheel.opts and game.twinWheel.pad then TW.closeWheel(game, true) -- (Y again: pick)
      elseif game.twinWheel and game.twinWheel.pad then TW.closeWheel(game, true)
      else TW.ping(game, "auto", game.padAimX or c.x, game.padAimY or c.y) end
      game.twinYAt = nil
    end
  end
  if game.twinWheel then fire = false end
  -- (the click that picked from the wheel isn't a shot: hold fire until that button comes up)
  if game.twinHoldFire then if lmb then fire = false else game.twinHoldFire = nil end end
  ctl.mx, ctl.my, ctl.ax, ctl.ay, ctl.fire = mx, my, ax, ay, fire
end

local PASS = { escape = true, f1 = true, f2 = true, f3 = true, f4 = true, f5 = true, f6 = true, f7 = true, f8 = true,
  f9 = true, f10 = true, f11 = true, f12 = true, pause = true, ["="] = true, ["-"] = true, ["+"] = true, kp_plus = true, kp_minus = true }

local SELKEY = { ["`"] = "all", ["1"] = 1, ["2"] = 2, ["3"] = 3, ["4"] = 4 }

function TW.select(game, sel)
  if type(sel) == "number" then game.twinLastGroup = sel end
  game.twinSel = sel
  game:notice("Orders go to: " .. TW.selLabel(sel), 1.2)
end

function TW.cycleSelect(game, dir)
  local i = 1
  for k, v in ipairs(TW.SELECT) do if v == (game.twinSel or "all") then i = k end end
  TW.select(game, TW.SELECT[(i - 1 + dir) % #TW.SELECT + 1])
end

local function nuke(game, c, x, y)
  local w = game.world
  if w:canNuke(c) then
    w:launchNuke(c, x, y)
    game:notice("NUKE launched", 2)
  else
    game:notice(c.nukeReady and "No nuke ready - another comes with the next level" or "The Nuke unlocks at Commander level 5", 1.5)
  end
end

local function fleeKey(game, c)
  local tw = c.twin
  if tw.fleeT then return end
  if (tw.fleeCd or 0) > 0 then game:notice(string.format("Flee recharging: %ds", math.ceil(tw.fleeCd)), 1.2); return end
  tw.ctl.flee = true
end

-- returns true when the key was this mode's (or is swallowed: RTS keys do nothing here)
function TW.keypressed(game, key)
  -- (the second ring of the orders wheel: Tab picks, Esc backs out)
  local wh = game.twinWheel
  if wh and wh.opts then
    if key == "tab" then TW.closeWheel(game, true); return true end
    if key == "escape" then TW.closeWheel(game, false); return true end
  end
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
  elseif key == "lalt" or key == "ralt" then TW.ping(game, "auto", wx, wy)
  elseif key == "f" then fleeKey(game, c)
  elseif key == "g" then TW.ping(game, "rally")
  elseif key == "h" then TW.ping(game, "home")
  elseif SELKEY[key] then TW.select(game, SELKEY[key])
  elseif key == "z" or key == "x" then game:pickUpgrade(key == "z" and 1 or 2)
  elseif key == "n" then nuke(game, c, wx, wy)
  elseif key == "tab" then TW.openWheel(game, false)
  end
  return true
end

-- the controller (Xbox / PlayStation / Steam Deck):
--   left stick move, right stick aim, RT fire, LT (hold) look ahead
--   A dash, B flee home, Y ping at the aim point, X next gun (LB / RB: previous / next)
--   D-pad left / right: who hears your orders, up: guard me, down: defend the base
--   View: take the left upgrade, L3: the right one, R3: nuke at the aim point, Start: menu
TW.PAD_HINTS = {
  { "LS", "Move" }, { "RS", "Aim + fire" }, { "RT", "Fire" }, { "LT", "Look ahead" }, { "A", "Dash" }, { "B", "Flee home" },
  { "Y", "Ping / hold: orders" }, { "X / LB RB", "Guns" }, { "D-pad < >", "Who hears" }, { "D-pad ^", "Guard me" }, { "D-pad v", "Defend base" },
  { "View / L3", "Upgrades" }, { "R3", "Nuke" },
}

function TW.padPressed(game, b)
  local c = game.world.teams[1].commander
  if not c or not c.alive or not c.twin then return false end
  local ctl = c.twin.ctl or {}
  c.twin.ctl = ctl
  local i = 1
  for k, n in ipairs(TW.ORDER) do if n == c.twin.weapon then i = k end end
  local ax, ay = game.padAimX or c.x, game.padAimY or c.y
  -- (the second ring of the orders wheel: A picks, B backs out)
  local wh = game.twinWheel
  if wh and wh.opts then
    if b == "a" then TW.closeWheel(game, true); return true end
    if b == "b" then TW.closeWheel(game, false); return true end
  end
  if b == "a" then ctl.dash = true
  elseif b == "b" then fleeKey(game, c)
  elseif b == "y" then game.twinYAt = love.timer.getTime() -- (tap: ping; hold: the orders wheel - see playerInput)
  elseif b == "x" or b == "rightshoulder" then ctl.weapon = TW.ORDER[i % #TW.ORDER + 1]
  elseif b == "leftshoulder" then ctl.weapon = TW.ORDER[(i - 2) % #TW.ORDER + 1]
  elseif b == "dpleft" then TW.cycleSelect(game, -1)
  elseif b == "dpright" then TW.cycleSelect(game, 1)
  elseif b == "dpup" then TW.ping(game, "rally")
  elseif b == "dpdown" then TW.ping(game, "home")
  elseif b == "back" then game:pickUpgrade(1)
  elseif b == "leftstick" then game:pickUpgrade(2)
  elseif b == "rightstick" then nuke(game, c, ax, ay)
  else return false end
  return true
end

---------------------------------------------------------------------------
-- Camera: follows the Commander, leaning toward where he aims

function TW.updateCamera(game, dt)
  if game.twinCamOff then return false end -- (the trailer tool frames its own shots)
  local w = game.world
  local c = w.teams[1].commander
  if not c or not c.alive then return false end
  local UI = require("src.ui")
  local vw, vh = game:viewSize()
  local z = game.cam.zoom
  local ctl = c.twin and c.twin.ctl
  local lx, ly = 0, 0
  local sx, sy = love.mouse.getPosition()
  local peek = (love.mouse.isDown(2) or love.mouse.isDown(3)) and not UI.overPanel(game, sx, sy)
  if game.padPeek and ctl and ctl.ax then
    -- (the controller: LT looks far along where he's aiming)
    local nx, ny = U.norm(ctl.ax - c.x, ctl.ay - c.y)
    lx, ly = nx * 560, ny * 560
    peek = true
  elseif peek then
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

function TW.wheel(game, dy)
  -- (the view is locked: a fixed zoom, so looking further means the right-button peek)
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
  local g = TW.gun(c)
  local reach = math.min(len, g.range)
  lg.setLineWidth(1.5 / game.cam.zoom)
  lg.setColor(col[1], col[2], col[3], 0.22)
  lg.line(c.x + dx * 18, c.y + dy * 18, c.x + dx * reach, c.y + dy * reach)
  -- range ring, faint
  lg.setColor(col[1], col[2], col[3], 0.07)
  lg.circle("line", c.x, c.y, g.range)
  -- reticle (flak: where it will burst)
  local rx, ry = ctl.ax, ctl.ay
  if wpn.burst then rx, ry = c.x + dx * U.clamp(len, 60, g.range), c.y + dy * U.clamp(len, 60, g.range) end
  local ready = (c.reload or 0) <= 0
  lg.setColor(col[1], col[2], col[3], ready and 0.9 or 0.45)
  local r = wpn.burst and 14 or 9
  lg.circle("line", rx, ry, r)
  lg.line(rx - r - 5, ry, rx - r + 3, ry); lg.line(rx + r - 3, ry, rx + r + 5, ry)
  lg.line(rx, ry - r - 5, rx, ry - r + 3); lg.line(rx, ry + r - 3, rx, ry + r + 5)
  if wpn.burst then
    lg.setColor(col[1], col[2], col[3], 0.15)
    lg.circle("line", rx, ry, g.splash)
  end
  if c.twin.dashT and c.twin.dashT > 0 then
    lg.setColor(0.6, 0.9, 1, 0.35)
    lg.circle("fill", c.x, c.y, c.def.radius + 6)
  end
  lg.setLineWidth(1)
  -- what Alt would do here, by the cursor (only over a unit or building: open ground is just
  -- "move there"). Tab gives standing orders; Alt sends whoever hears it on this one errand
  if not game.padAim and not game.twinWheel then
    local w = game.world
    local tgt = TW.pingTargetAt(w, c, ctl.ax, ctl.ay)
    if tgt and tgt ~= c then
      local hostile = w:hostile(tgt.team, 1)
      local text = hostile and "Alt: attack" or "Alt: defend"
      local s = 1 / game.cam.zoom
      local f = require("src.render").font(11)
      lg.setFont(f)
      local tx, ty = rx + (r + 10) * s, ry + 6 * s
      lg.setColor(0, 0, 0, 0.55)
      lg.rectangle("fill", tx - 3 * s, ty - 1 * s, (f:getWidth(text) + 6) * s, (f:getHeight() + 2) * s, 3 * s)
      if hostile then lg.setColor(1, 0.55, 0.45, 0.95) else lg.setColor(0.55, 1, 0.6, 0.95) end
      lg.print(text, tx, ty, 0, s, s)
    end
  end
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
  local annoyed = now - (f.annoy or -99) < 1.2 -- (you poked him)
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
    local thin = (tw and tw.dashT and tw.dashT > 0) or annoyed
    local shape = thin and EYE_THIN or EYE
    local hot = ouch or grin or annoyed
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

-- the army panel (top left, where the RTS modes keep their plants): one row per group with
-- its standing order, its units, and a ring that fills as they take the order up - over the
-- radio, not all at once. Click a row (or the header) to choose who hears your orders
local DOCCOL = { free = { 0.6, 0.66, 0.74 }, guard = { 0.4, 1, 0.5 }, home = { 0.45, 0.75, 1 }, attack = { 1, 0.45, 0.3 },
  hunt = { 1, 0.3, 0.6 }, raid = { 1, 0.8, 0.3 } }
TW.DOCCOL = DOCCOL

local function panelRows(game)
  local UI = require("src.ui")
  local x, y, w = 8, UI.TOP_H + 8, 236
  local rows = { header = { x = x, y = y, w = w, h = 40 }, all = { x = x + w - 84, y = y + 7, w = 76, h = 28 } }
  for g = 1, TW.GROUPS do rows[g] = { x = x, y = y + 44 + (g - 1) * 54, w = w, h = 50, g = g } end
  rows.rect = { x = x, y = y, w = w, h = 44 + TW.GROUPS * 54 }
  return rows
end

-- how far each group has come: units, how many have the order, how many are on a ping's errand
local function groupStats(game)
  local w = game.world
  local ai = aiOf(game, 1)
  local st = {}
  for g = 1, TW.GROUPS do st[g] = { n = 0, have = 0, errand = 0, land = 0, air = 0, sea = 0 } end
  for _, u in ipairs(w.entities) do
    local g = u.alive and u.team == 1 and u.twinGroup
    if g then
      local s = st[g]
      local want = (ai and ai.groupDoctrine and ai.groupDoctrine[g]) or "free"
      s.n = s.n + 1
      if (u.twinDoc or "free") == want then s.have = s.have + 1 end
      if u.twinOrderUntil then s.errand = s.errand + 1 end
      local d = u.def.domain
      if d == "air" then s.air = s.air + 1 elseif d == "sea" or d == "sub" then s.sea = s.sea + 1 else s.land = s.land + 1 end
    end
  end
  return st, ai
end

local function inside(r, x, y) return x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h end

local function alive(game)
  local c = game.world.teams[1].commander
  return c and c.alive
end

function TW.overPanel(game, x, y)
  return alive(game) and inside(panelRows(game).rect, x, y)
end

function TW.panelClick(game, x, y)
  if not alive(game) then return false end
  local rows = panelRows(game)
  if not inside(rows.rect, x, y) then return false end
  -- the All toggle: on = every group hears you; off = back to the group you had before
  if inside(rows.all, x, y) then
    if (game.twinSel or "all") == "all" then TW.select(game, game.twinLastGroup or 1) else TW.select(game, "all") end
  end
  for g = 1, TW.GROUPS do if inside(rows[g], x, y) then TW.select(game, g) end end
  return true
end

local function ring(lg, cx, cy, r, f, col)
  lg.setLineWidth(4)
  lg.setColor(0.15, 0.18, 0.22)
  lg.circle("line", cx, cy, r)
  if f > 0 then
    lg.setColor(col[1], col[2], col[3], 0.95)
    local a0 = -math.pi / 2
    lg.arc("line", "open", cx, cy, r, a0, a0 + math.pi * 2 * math.min(1, f), 28)
  end
  lg.setLineWidth(1)
end

function TW.drawArmyPanel(game)
  local lg = love.graphics
  local R = require("src.render")
  local font = R.font
  local c = game.world.teams[1].commander
  if not c or not c.alive then return end
  local rows = panelRows(game)
  local st, ai = groupStats(game)
  local sel = game.twinSel or "all"
  local mx, my = love.mouse.getPosition()
  local rr = rows.rect
  lg.setColor(0.05, 0.07, 0.1, 0.86)
  lg.rectangle("fill", rr.x, rr.y, rr.w, rr.h, 6)
  lg.setColor(0.25, 0.32, 0.4, 0.8)
  lg.rectangle("line", rr.x, rr.y, rr.w, rr.h, 6)
  -- header: who hears your orders now
  local hd = rows.header
  lg.setFont(font(13))
  lg.setColor(0.95, 0.85, 0.5)
  lg.print("YOUR ARMY", hd.x + 10, hd.y + 6)
  lg.setFont(font(11))
  lg.setColor(0.75, 0.8, 0.88)
  lg.print("Orders go to: " .. TW.selLabel(sel), hd.x + 10, hd.y + 23)
  -- the All toggle (a switch you can see, not just the ` key)
  local ab = rows.all
  local on = sel == "all"
  local aov = inside(ab, mx, my)
  if on then lg.setColor(0.55, 0.45, 0.12, 0.95) else lg.setColor(aov and 0.16 or 0.1, aov and 0.19 or 0.12, aov and 0.24 or 0.16, 0.95) end
  lg.rectangle("fill", ab.x, ab.y, ab.w, ab.h, 5)
  lg.setColor(1, 0.85, 0.35, on and 1 or (aov and 0.8 or 0.45))
  lg.setLineWidth(on and 2 or 1)
  lg.rectangle("line", ab.x + 0.5, ab.y + 0.5, ab.w - 1, ab.h - 1, 5)
  lg.setLineWidth(1)
  lg.rectangle(on and "fill" or "line", ab.x + 8, ab.y + 8, 12, 12, 2)
  lg.setFont(font(13))
  lg.setColor(1, 1, 1, on and 1 or 0.8)
  lg.print("ALL", ab.x + 28, ab.y + 6)
  local tip
  for g = 1, TW.GROUPS do
    local r = rows[g]
    local s = st[g]
    local d = (ai and ai.groupDoctrine and ai.groupDoctrine[g]) or "free"
    local col = DOCCOL[d] or DOCCOL.free
    local chosen = sel == g or sel == "all"
    local over = inside(r, mx, my)
    lg.setColor(over and 0.14 or 0.09, over and 0.17 or 0.11, over and 0.22 or 0.15, 0.95)
    lg.rectangle("fill", r.x + 4, r.y, r.w - 8, r.h, 5)
    if chosen then
      lg.setColor(1, 0.85, 0.35, sel == g and 0.95 or 0.45)
      lg.setLineWidth(sel == g and 2 or 1)
      lg.rectangle("line", r.x + 4.5, r.y + 0.5, r.w - 9, r.h - 1, 5)
      lg.setLineWidth(1)
    end
    -- the group's number (its key) in a coloured badge
    lg.setColor(col[1] * 0.35, col[2] * 0.35, col[3] * 0.35)
    lg.rectangle("fill", r.x + 10, r.y + 9, 26, 32, 4)
    lg.setColor(col[1], col[2], col[3])
    lg.setFont(font(18))
    lg.printf(tostring(g), r.x + 10, r.y + 13, 26, "center")
    -- (both lines must fit between the badge and the ring, however big the army gets: the long
    -- forms when they fit, compact ones when not, trimmed as a last resort - the tooltip has it all)
    local textW = r.w - 44 - 52
    local function fit(f, text)
      if f:getWidth(text) <= textW then return text end
      while #text > 1 and f:getWidth(text .. "...") > textW do text = text:sub(1, -2) end
      return text .. "..."
    end
    local tgt = ai and ai.groupTarget and ai.groupTarget[g]
    local nameX = r.x + 44
    if tgt then
      -- (a named enemy: its colour as a dot before the order)
      local tr, tg2, tb = R.teamColor(tgt)
      lg.setColor(tr, tg2, tb)
      lg.circle("fill", nameX + 5, r.y + 15, 5)
      nameX = nameX + 14
    end
    lg.setFont(font(13))
    lg.setColor(1, 1, 1)
    local f13 = font(13)
    local name = TW.DOC[d].name .. (tgt and (" " .. (D.teamName[tgt] or "")) or "")
    textW = textW - (nameX - r.x - 44)
    lg.print(fit(f13, name), nameX, r.y + 7)
    textW = r.w - 44 - 52
    lg.setFont(font(11))
    lg.setColor(0.65, 0.72, 0.8)
    local f11 = font(11)
    local line
    if s.n == 0 then line = "no units yet" else
      local long, short = {}, {}
      if s.land > 0 then long[#long + 1] = s.land .. " land"; short[#short + 1] = s.land .. "L" end
      if s.air > 0 then long[#long + 1] = s.air .. " air"; short[#short + 1] = s.air .. "A" end
      if s.sea > 0 then long[#long + 1] = s.sea .. " sea"; short[#short + 1] = s.sea .. "S" end
      local er = s.errand > 0 and ("  ·  " .. s.errand .. " on errand") or ""
      local er2 = s.errand > 0 and (" · " .. s.errand .. " errand") or ""
      local cands = { table.concat(long, " · ") .. er, table.concat(short, " ") .. er2, table.concat(short, " ") }
      for _, cnd in ipairs(cands) do if f11:getWidth(cnd) <= textW then line = cnd; break end end
      line = line or fit(f11, cands[3])
    end
    lg.print(line, r.x + 44, r.y + 27)
    -- the ring: how many have the order so far
    local f = s.n > 0 and s.have / s.n or 0
    local cx, cy = r.x + r.w - 27, r.y + r.h / 2
    ring(lg, cx, cy, 17, f, col)
    lg.setFont(font(10))
    lg.setColor(1, 1, 1, 0.9)
    local cnt = s.n > 0 and (s.have .. "/" .. s.n) or "-"
    lg.printf(cnt, cx - 16, cy - 6, 32, "center")
    if over then
      tip = string.format("Group %d: %s.\n%d of %d units have the order%s.\n\nYour army hears orders over the radio: AI units don't all react at once - some are a few seconds late, some finish the fight in front of them first, and a few miss the first call. Units on an errand (Alt, G, H) go back to this order when they're done.\n\nClick to send your next orders to this group (or press %d).",
        g, TW.DOC[d].name .. ((ai and ai.groupTarget and ai.groupTarget[g]) and (" (" .. (D.teamName[ai.groupTarget[g]] or "") .. ")") or ""), s.have, s.n, s.errand > 0 and string.format(", %d on an errand", s.errand) or "", g)
    end
  end
  if inside(rows.all, mx, my) then tip = "All groups: " .. (sel == "all" and "ON - every group hears your orders. Click to go back to one group." or "off. Click so every group hears your orders.") .. "\n\nOr press ` for all, 1-4 for one group." end
  if tip then
    local tw = 300
    lg.setFont(font(12))
    local _, lines = font(12):getWrap(tip, tw - 20)
    local th = #lines * font(12):getHeight() + 16
    local tx, ty = rr.x + rr.w + 8, math.min(my, love.graphics.getHeight() - th - 210)
    lg.setColor(0.04, 0.05, 0.07, 0.96)
    lg.rectangle("fill", tx, ty, tw, th, 6)
    lg.setColor(0.35, 0.42, 0.5)
    lg.rectangle("line", tx, ty, tw, th, 6)
    lg.setColor(0.9, 0.93, 0.97)
    lg.printf(tip, tx + 10, ty + 8, tw - 20)
  end
end

-- top right: every Commander's health and level - yours, your allies', the enemy's
function TW.drawCommanders(game)
  local lg = love.graphics
  local R = require("src.render")
  local UI = require("src.ui")
  local font = R.font
  local w = game.world
  local W = lg.getWidth()
  local rows = {}
  local mine = w.ally[1]
  for t = 1, w.np do
    local c = w.teams[t].commander
    if c and c.key == "commander" then rows[#rows + 1] = { t = t, c = c, friend = w.ally[t] == mine } end
  end
  table.sort(rows, function(a, b)
    if a.t == 1 or b.t == 1 then return a.t == 1 end
    if a.friend ~= b.friend then return a.friend end
    return a.t < b.t
  end)
  local bw, rh = 250, 40
  local x, y = W - bw - 10, UI.TOP_H + 8
  local bh = 12 + #rows * rh
  lg.setColor(0.05, 0.07, 0.1, 0.86)
  lg.rectangle("fill", x, y, bw, bh, 6)
  lg.setColor(0.25, 0.32, 0.4, 0.8)
  lg.rectangle("line", x, y, bw, bh, 6)
  local yy = y + 6
  for _, r in ipairs(rows) do
    local c = r.c
    local dead = not c.alive
    local cr, cg, cb = R.teamColor(r.t)
    -- side stripe: green yours, red theirs
    if r.friend then lg.setColor(0.35, 1, 0.45, dead and 0.35 or 0.9) else lg.setColor(1, 0.35, 0.3, dead and 0.35 or 0.9) end
    lg.rectangle("fill", x + 5, yy + 3, 3, rh - 8)
    lg.setColor(cr, cg, cb, dead and 0.4 or 1)
    lg.rectangle("fill", x + 13, yy + 5, 10, 10, 2)
    local name = r.t == 1 and "You" or ((r.friend and "Ally " or "") .. (D.teamName[r.t] or ("Team " .. r.t)))
    lg.setFont(font(13))
    lg.setColor(1, 1, 1, dead and 0.45 or 1)
    lg.print(name, x + 28, yy + 1)
    lg.setColor(0.95, 0.85, 0.5, dead and 0.45 or 1)
    local lv = "Lv " .. (c.clevel or 0)
    lg.print(lv, x + bw - 12 - font(13):getWidth(lv), yy + 1)
    -- status, small, next to the name
    local tw = c.twin
    local st
    if dead then st = "DESTROYED"
    elseif tw and tw.fleeT then st = "jumping home"
    elseif c.healing and c.healing > 0 and c.hp < c.maxhp then st = "repairing"
    elseif w.time - (c.lastHit or -99) < 1.5 then st = "under fire" end
    if st then
      lg.setFont(font(11))
      lg.setColor(st == "repairing" and 0.5 or 1, st == "repairing" and 1 or 0.55, 0.4, 0.9)
      lg.print(st, x + 34 + font(13):getWidth(name), yy + 3)
    end
    -- health
    local f = dead and 0 or c.hp / c.maxhp
    lg.setColor(0.12, 0.14, 0.18)
    lg.rectangle("fill", x + 13, yy + 20, bw - 25, 10, 3)
    if f > 0.6 then lg.setColor(0.35, 0.85, 0.4) elseif f > 0.3 then lg.setColor(1, 0.75, 0.25) else lg.setColor(1, 0.3, 0.2) end
    if w.time - (c.lastHit or -99) < 0.15 then lg.setColor(1, 1, 1) end
    lg.rectangle("fill", x + 13, yy + 20, (bw - 25) * f, 10, 3)
    lg.setFont(font(10))
    lg.setColor(1, 1, 1, 0.85)
    local ht = dead and "-" or string.format("%d / %d", math.floor(c.hp), c.maxhp)
    lg.print(ht, x + bw / 2 - font(10):getWidth(ht) / 2, yy + 19)
    yy = yy + rh
  end
  game.scoreBottom = y + bh
end

-- poke his portrait and he lets you know about it (each click within a few seconds of the last
-- winds him up further, the way RTS units always have)
TW.FACE_LINES = {
  "Eyes on the battlefield.",
  "What.",
  "I'm a little busy getting shot at here.",
  "Stop tapping the glass.",
  "Do you poke your toaster like this too?",
  "Fuck off, I'm working.",
  "Touch me again and the next nuke lands on YOUR house.",
  "Christ almighty. LEAVE. ME. ALONE.",
  "I will self-destruct out of pure spite. Try me.",
  "Fuck. Off.",
}
TW.FACE_HURT = {
  "I'm literally on fire, you absolute ass.",
  "Oh sure, poke the guy who's leaking oil.",
  "Not now, I'm fucking DYING.",
  "Get me to the pod or get your finger off me.",
}

function TW.faceClick(game, x, y)
  local r = game.twinFaceRect
  if not r or x < r.x or x > r.x + r.w or y < r.y or y > r.y + r.h then return false end
  local c = game.world.teams[1].commander
  if not c or not c.alive or not c.twin then return true end
  local f = c.twin.face
  local now = love.timer.getTime()
  if now - (f.pokeT or -99) > 4 then f.pokes = 0 end
  f.pokes, f.pokeT = (f.pokes or 0) + 1, now
  local line
  if c.hp < c.maxhp * 0.35 then
    line = TW.FACE_HURT[(f.pokes - 1) % #TW.FACE_HURT + 1]
  else
    local n = #TW.FACE_LINES
    local i = f.pokes <= n and f.pokes or (n - 4 + (f.pokes - n - 1) % 5)
    line = TW.FACE_LINES[i]
  end
  game.twinQuip = { text = line, t = now }
  f.annoy = game.world.time
  f.shake = math.min(1, (f.shake or 0) + 0.35)
  return true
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
  local statW, gunW, dashW, nukeW, gap = 170, 282, 92, 92, 14
  local total = statW + gap + s + gap + gunW + gap + dashW * 2 + gap * 2 + nukeW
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
  elseif tw and tw.inTube and c.hp < c.maxhp - 0.5 then status = "repairing in the tube"
  elseif tw and tw.inTube then status = "in the tube"
  elseif w.time - (c.lastHit or -99) < 1.2 then status = "UNDER FIRE" end
  if status then
    local ok = status ~= "UNDER FIRE"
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
  game.twinFaceRect = { x = fx, y = y0, w = s, h = s }
  -- what he said when you poked him
  local q = game.twinQuip
  if q and love.timer.getTime() - q.t < 3 and c.alive then
    local a = math.min(1, (3 - (love.timer.getTime() - q.t)) * 2)
    lg.setFont(font(14))
    local qw = math.min(420, font(14):getWidth(q.text) + 28)
    local _, wl = font(14):getWrap(q.text, qw - 24)
    local qh = #wl * font(14):getHeight() + 16
    local qx, qy = math.floor(fx + s / 2 - qw / 2), L.panelY - qh - 18
    lg.setColor(0.08, 0.04, 0.04, 0.92 * a)
    lg.rectangle("fill", qx, qy, qw, qh, 8)
    lg.polygon("fill", fx + s / 2 - 9, qy + qh, fx + s / 2 + 9, qy + qh, fx + s / 2, qy + qh + 12)
    lg.setColor(1, 0.35, 0.25, 0.9 * a)
    lg.rectangle("line", qx + 0.5, qy + 0.5, qw - 1, qh - 1, 8)
    lg.setColor(1, 0.92, 0.88, a)
    lg.printf(q.text, qx + 12, qy + 8, qw - 24, "center")
  end
  -- guns: Q E R, the one in hand lit, its reload filling
  local wx = fx + s + gap
  lg.setFont(font(13))
  lg.setColor(0.6, 0.66, 0.74)
  lg.print("WEAPON", wx, y0 + 4)
  for i, k in ipairs(TW.ORDER) do
    local wp = TW.WEAPONS[k]
    local bx, by, bw, bh = wx + (i - 1) * 96, y0 + 24, 90, 64
    local on = tw and tw.weapon == k
    -- (in hand: lit, bold border. Ready to switch to: the gun's own colour, lighter and thinner -
    -- never the grey of something locked, like a nuke before level 5)
    local locked = tw and tw.lockedGuns and tw.lockedGuns[k]
    lg.setColor(on and 0.14 or 0.11, on and 0.17 or 0.13, on and 0.22 or 0.17, 0.95)
    lg.rectangle("fill", bx, by, bw, bh, 6)
    local col = wp.col
    if locked then lg.setColor(0.45, 0.47, 0.5, 0.6)
    elseif on then lg.setColor(col[1], col[2], col[3], 1)
    else lg.setColor(0.55 + col[1] * 0.45, 0.55 + col[2] * 0.45, 0.55 + col[3] * 0.45, 0.8) end
    lg.setLineWidth(on and 2 or 1)
    lg.rectangle("line", bx, by, bw, bh, 6)
    lg.setFont(font(18))
    lg.print(wp.hotkey, bx + 8, by + 6)
    lg.setFont(font(13))
    lg.print(wp.name, bx + 8, by + 34)
    if tw and tw.wl and (tw.wl[k] or 1) >= 2 then
      lg.setFont(font(11))
      lg.setColor(1, 0.85, 0.35, on and 1 or 0.6)
      lg.print("Mk II", bx + bw - 8 - font(11):getWidth("Mk II"), by + 9)
    end
    if on then
      local frac = 1
      local full = TW.gun(c, k).reload
      if (c.reload or 0) > 0 then frac = 1 - U.clamp(c.reload / math.max(full, TW.SWAP), 0, 1) end
      lg.setColor(col[1], col[2], col[3], 0.8)
      lg.rectangle("fill", bx + 6, by + bh - 9, (bw - 12) * frac, 4, 2)
    end
  end
  lg.setLineWidth(1)
  -- in the tube: the guns are powered down - a band across them says so
  if tw and tw.inTube then
    local bx, bw = wx - 2, 3 * 96 - 2
    lg.setColor(0.05, 0.06, 0.08, 0.72)
    lg.rectangle("fill", bx, y0 + 24, bw, 64, 6)
    lg.setFont(font(15))
    lg.setColor(1, 0.55, 0.35)
    lg.printf("OFFLINE - in the tube", bx, y0 + 36, bw, "center")
    lg.setFont(font(11))
    lg.setColor(0.85, 0.88, 0.92)
    lg.printf("step out to power up", bx, y0 + 60, bw, "center")
  end
  if tw then
    lg.setFont(font(11))
    lg.setColor(0.65, 0.72, 0.8)
    local gw = TW.gun(c)
    lg.printf((gw.mk and gw.w.descMk2) or gw.w.desc, wx, y0 + 94, gunW)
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
  tile(dx, "DASH", "Space", cd <= 0, cd <= 0 and "READY" or string.format("%.1fs", cd), 1 - cd / (TW.DASH.cooldown * ((tw and tw.dashCdMul) or 1)), { 0.6, 0.9, 1 })
  local fx2 = dx + dashW + gap
  local fcd = tw and tw.fleeCd or 0
  tile(fx2, "FLEE", "F", fcd <= 0 and not (tw and tw.fleeT), (tw and tw.fleeT) and "JUMPING" or (fcd <= 0 and "READY" or string.format("%d:%02d", math.floor(fcd / 60), math.floor(fcd % 60))),
    1 - fcd / ((tw and tw.fleeMax) or TW.FLEE.cooldown), { 0.7, 1, 0.6 })
  local nx = fx2 + dashW + gap
  local n = w:nukesReady(c)
  local nlabel, nfrac
  if not c.nukeReady then nlabel, nfrac = "Lv 5", (c.clevel or 0) / 5
  elseif n > 0 then nlabel, nfrac = n > 1 and ("READY x" .. n) or "READY", 1
  else
    -- (one more each level from 5 on)
    nlabel, nfrac = "Lv " .. ((c.clevel or 0) + 1), R.cmdXP and select(1, R.cmdXP(c)) or 0
  end
  if nx + nukeW <= W - 8 then tile(nx, "NUKE", "N", n > 0, nlabel, nfrac, { 1, 0.4, 0.25 }) end
  -- the keys not already on a tile above (guns, dash, flee and nuke show theirs): a compact keycap
  -- panel to the right. A gamepad shows its own hint bar instead (src/pad.lua)
  if not require("src.pad").active then
    local px = math.min(nx + nukeW + gap, W)
    local avail = W - 10 - px
    local function keycap(k, label, kx, ky)
      lg.setFont(font(10))
      local kw = font(10):getWidth(k) + 10
      lg.setColor(0.24, 0.28, 0.34)
      lg.rectangle("fill", kx, ky, kw, 16, 3)
      lg.setColor(0.42, 0.48, 0.56)
      lg.rectangle("line", kx + 0.5, ky + 0.5, kw - 1, 15, 3)
      lg.setColor(0.95, 0.97, 1)
      lg.print(k, kx + 5, ky + 2)
      lg.setFont(font(11))
      lg.setColor(0.68, 0.74, 0.82)
      lg.print(label, kx + kw + 6, ky + 1)
    end
    if avail >= 130 then
      -- (most needed first: the army keys are the ones nobody remembers. F1 always closes the list;
      -- WASD and the mouse go only when there's room - they're the obvious ones)
      local hints = { { "Alt", "send here" }, { "Tab", "standing orders" }, { "G", "guard me" }, { "H", "guard base" }, { "1-4", "groups" },
        { "RMB", "look ahead" }, { "Z X", "upgrades" }, { "WASD", "move" }, { "Mouse", "aim + fire" } }
      local wmax = 0
      for _, h in ipairs(hints) do wmax = math.max(wmax, font(10):getWidth(h[1]) + 16 + font(11):getWidth(h[2])) end
      wmax = math.max(wmax, font(10):getWidth("F1") + 16 + font(11):getWidth("all controls"))
      local rowH = 19
      local rows = math.max(1, math.floor((L.panelY + UI.PANEL_H - 8 - (y0 + 26)) / rowH))
      local cols = (wmax * 2 + 14 <= avail) and 2 or 1
      local slots = rows * cols - 1 -- (one for F1)
      lg.setFont(font(13))
      lg.setColor(0.6, 0.66, 0.74)
      lg.print("KEYS", px, y0 + 4)
      local shown = math.min(#hints, slots)
      for i = 1, shown + 1 do
        local h = i <= shown and hints[i] or { "F1", "all controls" }
        local col, row = math.floor((i - 1) / rows), (i - 1) % rows
        keycap(h[1], h[2], px + col * (wmax + 14), y0 + 26 + row * rowH)
      end
    elseif avail >= 100 then
      keycap("F1", "controls", px, y0 + 26)
    end
  end
end

return TW
