-- Commander Arena pings and callouts: how you talk to your computer allies.
--
--   Alt (tap) / Alt+click / D-pad up (tap)  a ping at the pointer. What's under it decides what
--       it means: an enemy hero or tower = attack it, one of ours = defend it, open ground = go there
--   Hold Tab / hold D-pad up                the callout wheel (the game slows while it's open):
--       point at a callout (mouse, or either stick) and let go to send it
--
-- Allied computer heroes hear a ping after a moment's reaction time and weigh it against their
-- own judgement: they won't dive a tower without creeps, or walk into a fight they can't win,
-- and they say so. A ping is an errand: they do it for a while, then go back to their lane.
local U = require("src.util")
local Map = require("src.map")
local ICONS = require("src.icons")

local P = {}

local COL = {
  attack = { 1, 0.38, 0.3 }, defend = { 0.4, 1, 0.5 }, move = { 0.5, 0.78, 1 },
  gather = { 1, 0.85, 0.35 }, push = { 1, 0.6, 0.25 }, objective = { 0.85, 0.5, 1 },
  defendbase = { 0.4, 1, 0.5 }, retreat = { 1, 0.9, 0.3 }, missing = { 1, 0.45, 0.8 },
  omw = { 0.55, 0.85, 1 }, help = { 1, 0.5, 0.4 },
}
P.COL = COL

local LABEL = {
  attack = "Attack", defend = "Defend", move = "Go here", gather = "Gather", push = "Push this lane",
  objective = "Objective", defendbase = "Defend the base", retreat = "Retreat", missing = "Missing enemy",
  omw = "On my way", help = "Help me",
}

-- the wheel, clockwise from the top
P.CALLOUTS = {
  { key = "gather", name = "Gather", desc = "Everyone comes to you and sticks together for half a minute" },
  { key = "push", name = "Push this lane", desc = "Allies join the lane nearest the pointer and push it for a minute" },
  { key = "objective", name = "Take the objective", desc = "The Colossus if it's awake, else the shrine nearest the pointer" },
  { key = "defendbase", name = "Defend the base", desc = "Allies head back to guard the Core" },
  { key = "retreat", name = "Retreat", desc = "Allies near you back off to their towers" },
  { key = "missing", name = "Missing enemy", desc = "Allies in the lane nearest the pointer play safe for a while" },
  { key = "omw", name = "On my way", desc = "Tell your allies you're coming (marks the pointer)" },
  { key = "help", name = "Help me", desc = "Allies close by come to fight beside you" },
}

local ERRAND = { attack = 15, defend = 20, move = 12, gather = 30, help = 15, defendbase = 25, objective = 40, retreat = 8 }

local function arenaOf(game) return game and game.arena and game.world.arena end

local function laneNear(w, x, y)
  local best, bd
  for _, L in ipairs(w.map.lanes) do
    for f = 0, 1, 0.05 do
      local px, py = Map.polyAt(L.pts, f)
      local wx, wy = w.map:center(px, py)
      local d = U.dist2(wx, wy, x, y)
      if not bd or d < bd then best, bd = L, d end
    end
  end
  return best
end

---------------------------------------------------------------------------
-- Sending

-- a ping or callout from team 1 (the player). kind "auto" reads what's under (x, y)
function P.send(game, kind, x, y)
  local w = game.world
  local st = arenaOf(game)
  if not st or w.over then return end
  local c = w.teams[1].commander
  local tgt
  if kind == "auto" then
    local function ok(o)
      return o.alive and o.team and not o.neutral and (o.key == "commander" or o.def.building or o.creep or o.summon)
        and (not w:hostile(o.team, 1) or o.def.building or w:isVisible(o)) -- (towers and Cores are known)
    end
    tgt = w:entityAt(x, y, ok)
    if not tgt then
      local bd
      w:query(x, y, 70, function(o)
        if ok(o) then
          local d = U.dist2(x, y, o.x, o.y)
          if d < (o.def.radius + 22) ^ 2 and (not bd or d < bd) then tgt, bd = o, d end
        end
      end)
    end
    -- (a jungle camp or the Colossus under the pointer: attack it too)
    if not tgt then
      w:query(x, y, 50, function(o)
        if o.alive and o.neutral and U.dist2(x, y, o.x, o.y) < (o.def.radius + 16) ^ 2 then tgt = o end
      end)
    end
    if tgt and (tgt.neutral or w:hostile(tgt.team, 1)) then kind = "attack"
    elseif tgt then kind = "defend"
    else kind = "move" end
    if tgt == c then kind, tgt = "help", nil end
  end
  local side = st.teamSide[1]
  if (kind == "gather" or kind == "help" or kind == "retreat") and c and c.alive then x, y = c.x, c.y end
  if kind == "defendbase" then local core = st["core" .. side]; if core then x, y = core.x, core.y end end
  local lane
  if kind == "push" or kind == "missing" then lane = laneNear(w, x, y) end
  if kind == "objective" then
    local j = st.jungle
    if j and j.boss and j.boss.alive then tgt = j.boss
    elseif j and j.shrines and #j.shrines > 0 then
      local bd
      for _, sh in ipairs(j.shrines) do
        local d = U.dist2(x, y, sh.x, sh.y)
        if not bd or d < bd then tgt, bd = nil, d; x, y = sh.x, sh.y end
      end
    else
      game:notice("No jungle objective on this map", 1.6)
      return
    end
  end
  if tgt then x, y = tgt.x, tgt.y end
  st.pings = st.pings or {}
  st.pingN = (st.pingN or 0) + 1
  local p = { id = st.pingN, side = side, from = 1, kind = kind, x = x, y = y, target = tgt, lane = lane,
    t = w.time, untilT = w.time + (ERRAND[kind] or 15), heard = {} }
  -- (a fresh ping of the same kind replaces the last one: no stacking up markers)
  for i = #st.pings, 1, -1 do
    local q = st.pings[i]
    if q.side == side and (q.kind == kind or w.time - q.t > 60) then table.remove(st.pings, i) end
  end
  st.pings[#st.pings + 1] = p
  local col = COL[kind] or COL.move
  w.effects[#w.effects + 1] = { kind = "ping", x = x, y = y, t = 0, life = 1.2, r = col[1], g = col[2], b = col[3] }
  game:minimapPing(x, y, col)
  require("src.sfx").play("ready", 0.45, 0)
  local what = LABEL[kind] or kind
  if lane and kind == "push" then what = "Push " .. (lane.name or "this lane") end
  if lane and kind == "missing" then what = "Missing enemy, " .. (lane.name or "this lane") end
  -- who hears it
  local n = 0
  for _, t in ipairs(st.sideTeams[side]) do
    if t ~= 1 and not (w.humanTeams or {})[t] and w.teams[t].commander then n = n + 1 end
  end
  if n == 0 then game:notice(what .. "  (no allies to hear it)", 1.6)
  else game:notice("You: " .. what, 1.6) end
  return p
end

---------------------------------------------------------------------------
-- The wheel (opened and closed from the input code; slows the game while open)

local function padJoy()
  for _, j in ipairs(love.joystick and love.joystick.getJoysticks() or {}) do
    if j:isGamepad() and j:isConnected() then return j end
  end
end

local function wheelCenter()
  local W, H = love.graphics.getDimensions()
  return W / 2, H / 2 - 40
end

local function wheelPick(game)
  local wh = game.pingWheel
  local dx, dy
  if wh.pad then
    local j = wh.fakeAxes and { getGamepadAxis = function(_, a) return wh.fakeAxes[a] or 0 end } or padJoy()
    if not j then return wh.lastPick end
    -- either stick picks (whichever is tilted further)
    local rx, ry = j:getGamepadAxis("rightx"), j:getGamepadAxis("righty")
    local lx, ly = j:getGamepadAxis("leftx"), j:getGamepadAxis("lefty")
    if lx * lx + ly * ly > rx * rx + ry * ry then rx, ry = lx, ly end
    if rx * rx + ry * ry < 0.25 then return wh.lastPick end
    dx, dy = rx, ry
  else
    local cx, cy = wheelCenter()
    local mx, my = love.mouse.getPosition()
    dx, dy = mx - cx, my - cy
    if dx * dx + dy * dy < 45 * 45 then wh.lastPick = nil; return nil end
  end
  local n = #P.CALLOUTS
  local a = math.atan2(dy, dx) + math.pi / 2 -- (0 = straight up)
  local i = math.floor((a / (2 * math.pi)) * n + 0.5) % n + 1
  wh.lastPick = i
  return i
end

function P.openWheel(game, pad, wx, wy)
  if game.pingWheel or not arenaOf(game) or game.world.over then return end
  if not wx then wx, wy = game:screenToWorld(love.mouse.getPosition()) end
  game.pingWheel = { pad = pad, wx = wx, wy = wy }
  if not pad then
    -- (the pointer starts in the middle: no callout until you point at one)
    local cx, cy = wheelCenter()
    game.pingWheelMouse = { love.mouse.getPosition() }
    love.mouse.setPosition(math.floor(cx), math.floor(cy))
  end
end

function P.closeWheel(game, apply)
  local wh = game.pingWheel
  if not wh then return end
  local i = apply and wheelPick(game)
  game.pingWheel = nil
  if game.pingWheelMouse then
    love.mouse.setPosition(game.pingWheelMouse[1], game.pingWheelMouse[2])
    game.pingWheelMouse = nil
  end
  if i then P.send(game, P.CALLOUTS[i].key, wh.wx, wh.wy) end
end

function P.drawWheel(game)
  local wh = game.pingWheel
  if not wh then return end
  local lg = love.graphics
  local font = require("src.render").font
  local W, H = lg.getDimensions()
  local cx, cy = wheelCenter()
  local pick = wheelPick(game)
  lg.setColor(0, 0, 0, 0.35)
  lg.rectangle("fill", 0, 0, W, H)
  local n = #P.CALLOUTS
  local r0, r1 = 60, 190
  for i, d in ipairs(P.CALLOUTS) do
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
    local col = COL[d.key]
    lg.setColor(on and 0.2 or 0.07, on and 0.3 or 0.09, on and 0.22 or 0.12, 0.95)
    lg.polygon("fill", pts)
    lg.setColor(on and 1 or 0.4, on and 0.85 or 0.48, on and 0.4 or 0.56, 0.9)
    lg.setLineWidth(on and 2 or 1)
    lg.polygon("line", pts)
    local am = (a0 + a1) / 2
    local tx, ty = cx + math.cos(am) * (r0 + r1) / 2, cy + math.sin(am) * (r0 + r1) / 2
    local f = font(14)
    local _, lines = f:getWrap(d.name, 92)
    -- the callout's symbol in its colour, the name under it
    lg.setColor(col[1], col[2], col[3], on and 1 or 0.75)
    local ih = on and 34 or 30
    if not ICONS.draw("call_" .. d.key, tx, ty - 14 - (#lines - 1) * f:getHeight() / 2, ih) then
      lg.circle("fill", tx, ty - 26, 4)
    end
    lg.setFont(f)
    lg.setColor(1, 1, 1, on and 1 or 0.8)
    lg.printf(d.name, tx - 46, ty + 8 - (#lines - 1) * f:getHeight() / 2, 92, "center")
  end
  lg.setLineWidth(1)
  lg.setFont(font(13))
  lg.setColor(1, 0.85, 0.4)
  lg.printf("Callouts", cx - 160, cy - r1 - 34, 320, "center")
  lg.setFont(font(12))
  lg.setColor(0.8, 0.86, 0.94)
  lg.printf(pick and P.CALLOUTS[pick].desc or (wh.pad and "Tilt a stick at a callout, let go of the D-pad" or "Point at a callout and let go of Tab (centre: cancel)"),
    cx - 220, cy + r1 + 14, 440, "center")
end

---------------------------------------------------------------------------
-- Input glue (called from game.lua)

-- each frame: let go of Tab sends the callout; an Alt tap (with nothing else done) pings
function P.update(game)
  if not arenaOf(game) then return end
  local kd = love.keyboard.isDown
  local wh = game.pingWheel
  if wh and not wh.pad and not kd("tab") then P.closeWheel(game, true) end
  if game.altPing then
    if not kd("lalt", "ralt") then
      local a = game.altPing
      game.altPing = nil
      if not a.used and love.timer.getTime() - a.t < 0.6 then
        local wx, wy = game:screenToWorld(love.mouse.getPosition())
        P.send(game, "auto", wx, wy)
      end
    end
  end
  -- your allies' answers (shown over their heads too)
  local st = game.world.arena
  for _, rp in ipairs(st.pingReplies or {}) do
    if not rp.shown then
      rp.shown = true
      if st.teamSide[rp.team] == st.teamSide[1] then
        local cls = require("src.arena").byClass[game.world.teams[rp.team].commander.class]
        game:notice((cls and cls.name or "Ally") .. ": " .. rp.text, 2)
      end
    end
  end
  -- forget pings long past
  if st.pings and #st.pings > 0 then
    for i = #st.pings, 1, -1 do
      if game.world.time - st.pings[i].t > 70 then table.remove(st.pings, i) end
    end
  end
end

-- a key was pressed in the Arena: true if it was ours
function P.keypressed(game, key)
  if not arenaOf(game) then return false end
  if game.altPing and key ~= "lalt" and key ~= "ralt" then game.altPing.used = true end
  if key == "lalt" or key == "ralt" then game.altPing = { t = love.timer.getTime() }; return true end
  if key == "tab" then P.openWheel(game, false); return true end
  if game.pingWheel and key == "escape" then P.closeWheel(game, false); return true end
  return false
end

-- Alt+click: ping where you clicked
function P.mousepressed(game, x, y, button)
  if not arenaOf(game) or button ~= 1 or not love.keyboard.isDown("lalt", "ralt") then return false end
  if game.altPing then game.altPing.used = true end
  local wx, wy = game:screenToWorld(x, y)
  P.send(game, "auto", wx, wy)
  return true
end

---------------------------------------------------------------------------
-- Drawing in the world: the markers, your allies' answers and where they're headed

function P.drawWorld(game)
  local st = arenaOf(game)
  if not st then return end
  local w = game.world
  local lg = love.graphics
  local font = require("src.render").font
  local side = st.teamSide[1]
  local z = game.cam.zoom
  local now = love.timer.getTime()
  for _, p in ipairs(st.pings or {}) do
    local age = w.time - p.t
    if p.side == side and age < 7 then
      local x, y = p.x, p.y
      if p.target and p.target.alive then x, y = p.target.x, p.target.y end
      local col = COL[p.kind] or COL.move
      local fade = age < 6 and 1 or (7 - age)
      local r = (p.target and p.target.def.radius or 10) + 14
      lg.setLineWidth(2 / z)
      for k = 0, 1 do
        local f = (now * 0.9 + k * 0.5) % 1
        lg.setColor(col[1], col[2], col[3], (1 - f) * 0.8 * fade)
        lg.circle("line", x, y, r + f * 30)
      end
      lg.setColor(col[1], col[2], col[3], 0.9 * fade)
      lg.setLineWidth(3 / z)
      lg.circle("line", x, y, r)
      -- a little flag on a pole, and what it says
      local bob = math.sin(now * 5) * 3
      lg.setLineWidth(2 / z)
      lg.line(x, y - r, x, y - r - 30 + bob)
      lg.polygon("fill", x, y - r - 30 + bob, x + 14, y - r - 25 + bob, x, y - r - 20 + bob)
      lg.push()
      lg.translate(x, y - r - 34 + bob)
      lg.scale(1 / z)
      local f = font(13)
      lg.setFont(f)
      local lbl = LABEL[p.kind] or p.kind
      if p.kind == "push" and p.lane then lbl = "Push " .. (p.lane.name or "") end
      lg.setColor(0, 0, 0, 0.6 * fade)
      lg.rectangle("fill", -f:getWidth(lbl) / 2 - 5, -18, f:getWidth(lbl) + 10, 18, 4)
      lg.setColor(1, 1, 1, fade)
      lg.print(lbl, -f:getWidth(lbl) / 2, -17)
      lg.pop()
    end
  end
  -- allies on a ping's errand: a faint dotted line to where they're going
  for _, ai in ipairs(game.ais or {}) do
    local e = ai.errand
    local c = ai.world.teams[ai.team].commander
    if e and c and c.alive and ai.side == side and w.time < e.untilT and e.gx then
      local col = COL[e.p.kind] or COL.move
      local d = U.dist(c.x, c.y, e.gx, e.gy)
      if d > 60 then
        lg.setColor(col[1], col[2], col[3], 0.45)
        lg.setPointSize(math.max(2, 3 * z))
        local steps = math.min(40, math.floor(d / 40))
        local off = (now * 1.5) % 1
        local pts = {}
        for k = 0, steps - 1 do
          local f = (k + off) / steps
          pts[#pts + 1] = c.x + (e.gx - c.x) * f; pts[#pts + 1] = c.y + (e.gy - c.y) * f
        end
        if #pts > 0 then lg.points(pts) end
      end
    end
  end
  lg.setPointSize(1)
  -- what they said, over their heads
  for _, rp in ipairs(st.pingReplies or {}) do
    local age = w.time - rp.t
    local c = w.teams[rp.team].commander
    if age < 2.6 and c and c.alive and st.teamSide[rp.team] == side then
      local a = age < 2 and 1 or (2.6 - age) / 0.6
      lg.push()
      lg.translate(c.x, c.y - c.def.radius - 30)
      lg.scale(1 / z)
      local f = font(12)
      lg.setFont(f)
      local tw = f:getWidth(rp.text) + 12
      lg.setColor(0.06, 0.08, 0.1, 0.8 * a)
      lg.rectangle("fill", -tw / 2, -20, tw, 20, 6)
      lg.polygon("fill", -5, 0, 5, 0, 0, 6)
      lg.setColor(rp.ok and 0.75 or 1, rp.ok and 1 or 0.75, rp.ok and 0.8 or 0.55, a)
      lg.print(rp.text, -tw / 2 + 6, -18)
      lg.pop()
    end
  end
end

---------------------------------------------------------------------------
-- The computer allies' side (called from ArenaAI:update)

local function reply(ai, text, ok)
  local w = ai.world
  local st = w.arena
  st.pingReplies = st.pingReplies or {}
  for i = #st.pingReplies, 1, -1 do
    if st.pingReplies[i].team == ai.team or w.time - st.pingReplies[i].t > 3 then table.remove(st.pingReplies, i) end
  end
  st.pingReplies[#st.pingReplies + 1] = { team = ai.team, text = text, ok = ok, t = w.time }
  ai:note("ping", text)
end

-- would going for this put him under an enemy tower with nothing to soak it?
local function towerTrap(ai, x, y)
  local tw = ai:towerThreat(x, y)
  if tw and ai:creepsNear(tw.x, tw.y, tw.def.weapon.range, false) < 2 then return tw end
end

-- decide on a ping once the reaction time is up. Returns an errand or nil, and says why
local function judge(ai, c, p, hpf)
  local w = ai.world
  local st = w.arena
  local k = p.kind
  local d = U.dist(c.x, c.y, p.x, p.y)
  if k == "omw" then return nil end
  if k == "missing" then
    if (p.lane and p.lane.id == ai.lane) or d < 2500 then
      ai.cautionUntil = w.time + 18
      reply(ai, "Careful, got it", true)
    end
    return nil
  end
  if k == "retreat" then
    if d > 2600 then return nil end
    ai.cautionUntil = w.time + 10
    reply(ai, "Backing off", true)
    return { kind = "retreat" }
  end
  if hpf < 0.4 then reply(ai, "Too hurt - healing first", false); return nil end
  if k == "push" then
    if not p.lane then return nil end
    if ai.role == "jungle" and ai.rng:random() < 0.4 then reply(ai, "Farming - later", false); return nil end
    if p.lane.id ~= ai.lane then
      ai.homeLane = ai.homeLane or ai.laneObj
      ai.laneObj, ai.lane = p.lane, p.lane.id
      ai.reinforceUntil = w.time + 60
    end
    ai.pushUntil = w.time + 60
    reply(ai, "Pushing " .. (p.lane.name or "it"), true)
    return nil -- (the lane logic does the rest)
  end
  if k == "defendbase" then
    if d > 7000 then reply(ai, "Too far away", false); return nil end
    reply(ai, "Heading home", true)
    return { kind = "guard" }
  end
  if k == "gather" then
    reply(ai, "Coming", true)
    return { kind = "follow" }
  end
  if k == "help" then
    if d > 2800 then reply(ai, "Too far - hold on", false); return nil end
    reply(ai, "On my way", true)
    return { kind = "follow" }
  end
  if k == "objective" then
    local boss = p.target
    if boss and boss.alive then
      local lv, n = 0, 0
      for _, t in ipairs(st.sideTeams[ai.side]) do
        local a = w.teams[t].commander
        if a and a.alive then lv = lv + (a.clevel or 0); n = n + 1 end
      end
      if lv < 10 and ai.rng:random() < 0.3 + 0.07 * ai.level then reply(ai, "Too strong for us yet", false); return nil end
      if d > 6000 then reply(ai, "Too far away", false); return nil end
      if st.jungle and st.jungle.bossCall then st.jungle.bossCall[ai.side] = w.time end
      reply(ai, "Going for the Colossus", true)
      return { kind = "attack", target = boss }
    end
    if d > 4500 then reply(ai, "Too far away", false); return nil end
    reply(ai, "Taking the shrine", true)
    return { kind = "go", stay = 30 }
  end
  if k == "attack" then
    local o = p.target
    if not o or not o.alive then return nil end
    if d > 3600 then reply(ai, "Too far away", false); return nil end
    if o.def.building then
      if o.protected then reply(ai, "It's shielded", false); return nil end
      reply(ai, towerTrap(ai, o.x, o.y) and "With the next wave" or "On it", true)
      return { kind = "siege", target = o }
    end
    if o.key == "commander" then
      local theirs = ai:strength(o.x, o.y, 600, true)
      local mine = ai:strength(o.x, o.y, 600, false) + c.hp / 100 * 2.2
      local ohp = o.hp / o.maxhp
      if towerTrap(ai, o.x, o.y) and ohp > 0.25 then reply(ai, "Not under their tower", false); return nil end
      if theirs > mine * 1.6 and ohp > 0.3 then reply(ai, "Too many of them", false); return nil end
    end
    reply(ai, "On it", true)
    return { kind = "attack", target = o }
  end
  if k == "defend" then
    if d > 4000 then reply(ai, "Too far away", false); return nil end
    reply(ai, "On my way", true)
    return { kind = "guard", target = p.target }
  end
  if k == "move" then
    if d > 4500 then reply(ai, "Too far away", false); return nil end
    if towerTrap(ai, p.x, p.y) then reply(ai, "That's under their tower", false); return nil end
    reply(ai, "On my way", true)
    return { kind = "go", stay = 8 }
  end
end

-- each think: hear new pings (after a moment), then carry out the errand. True if busy with it
function P.think(ai, c, hpf)
  local w = ai.world
  local st = w.arena
  local t = w.time
  local pings = st.pings
  if pings and #pings > 0 then
    for _, p in ipairs(pings) do
      if p.side == ai.side and p.from ~= ai.team and not p.heard[ai.team] and t - p.t < 20 then
        -- reaction time: better players are quicker; now and then one finishes what he's doing first
        local delay = 0.3 + ai.rng:random() * (1.7 - 0.12 * ai.level)
        if ai.rng:random() < 0.12 then delay = delay + 2 + ai.rng:random() * 3 end
        p.heard[ai.team] = { at = t + delay }
      end
    end
    for _, p in ipairs(pings) do
      local h = p.side == ai.side and p.heard[ai.team]
      if h and not h.done and t >= h.at then
        h.done = true
        local e = judge(ai, c, p, hpf)
        if e then
          e.p = p
          e.untilT = t + (ERRAND[p.kind] or 15)
          -- (nobody stands exactly where he was told)
          e.ox, e.oy = ai.rng:random(-70, 70), ai.rng:random(-70, 70)
          ai.errand = e
        end
      end
    end
  end
  local e = ai.errand
  if not e then return false end
  if t > e.untilT or hpf < 0.35 then ai.errand = nil; return false end
  local p = e.p
  local function go(x, y, kind, arrive)
    e.gx, e.gy = x, y
    local o = c.orders[1]
    if not (o and o.type == kind and o.x and U.dist(o.x, o.y, x, y) < 120) then
      w:issue(c, { type = kind, x = x, y = y, arrive = arrive or 80 })
    end
  end
  ai.mode = "ping"
  if e.kind == "retreat" then
    local f = ai:ownTowerFront()
    local x, y
    if f then x, y = ai:lanePoint(f - 0.03) else local core = st["core" .. ai.side]; x, y = core.x, core.y end
    go(x, y, "move", 60)
    return true
  elseif e.kind == "follow" then
    local me = w.teams[p.from].commander
    if not me or not me.alive then ai.errand = nil; return false end
    e.gx, e.gy = me.x, me.y
    -- close enough: fight alongside (the normal logic, kept near him)
    if U.dist(c.x, c.y, me.x, me.y) < 320 then
      if #c.orders == 0 then
        local best, bd
        w:query(me.x, me.y, 450, function(o)
          if o.alive and o.team and w:hostile(o.team, ai.team) and not o.def.building and not o.neutral then
            local dd = U.dist2(me.x, me.y, o.x, o.y)
            if not bd or dd < bd then best, bd = o, dd end
          end
        end)
        if best and not towerTrap(ai, best.x, best.y) then w:issue(c, { type = "attack", target = best }) end
      end
      return true
    end
    go(me.x + e.ox, me.y + e.oy, "amove", 100)
    return true
  elseif e.kind == "guard" then
    local x, y = p.x, p.y
    if e.target then
      if not e.target.alive then ai.errand = nil; return false end
      x, y = e.target.x, e.target.y
    end
    if U.dist(c.x, c.y, x, y) > 260 then go(x + e.ox, y + e.oy, "amove", 100) else e.gx, e.gy = x, y end
    return true
  elseif e.kind == "go" then
    if U.dist(c.x, c.y, p.x, p.y) > 140 then
      go(p.x + e.ox * 0.5, p.y + e.oy * 0.5, "amove", 50)
    else
      e.gx, e.gy = p.x, p.y
      e.arrived = e.arrived or t
      if t - e.arrived > (e.stay or 8) then ai.errand = nil; return false end
    end
    return true
  elseif e.kind == "attack" or e.kind == "siege" then
    local o = e.target
    if not o or not o.alive then ai.errand = nil; return false end
    e.gx, e.gy = o.x, o.y
    -- never dive a tower with nothing to soak it (unless the target is nearly dead)
    local trap = towerTrap(ai, o.x, o.y)
    local low = o.hp / o.maxhp < (o.def.building and 0.15 or 0.2)
    if trap and not low and not (e.kind == "siege" and o == trap and (o.hp / o.maxhp < 0.25)) then
      -- wait just outside its reach
      local dx, dy = c.x - trap.x, c.y - trap.y
      local dd = math.max(1, math.sqrt(dx * dx + dy * dy))
      local r = trap.def.weapon.range + 90
      go(trap.x + dx / dd * r, trap.y + dy / dd * r, "move", 40)
      return true
    end
    if o.fadeUntil and t < o.fadeUntil then ai.errand = nil; return false end
    if not (c.orders[1] and c.orders[1].type == "attack" and c.orders[1].target == o) then
      w:issue(c, { type = "attack", target = o })
    end
    return true
  end
  return false
end

-- for the tests: how many allies are on an errand from a ping
function P.busy(game)
  local n = 0
  for _, ai in ipairs(game.ais or {}) do if ai.errand then n = n + 1 end end
  return n
end

return P
